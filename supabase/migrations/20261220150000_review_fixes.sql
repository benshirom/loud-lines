-- Phase 6 close review fixes (reviewer 2026-12-19: M1, M2, M3, m1, m3).
-- Owns: owner-only content consent that ends with ownership or membership, block checks on renames and profile
-- edits, blocks on memberships moved by a guest transfer, the audited sign-in ban repair, and narrower reads of
-- the user's own reports and tickets. Used by the app, the admin site and the admin Edge Function.

-------------------------------------------------------------------------------
-- Block helpers.
-------------------------------------------------------------------------------

/** True when an admin blocked this account. */
create function private.account_blocked(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.account_blocks k where k.user_id = p_user_id);
$$;

/** True when an admin blocked this board. */
create function private.board_blocked(p_board_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.board_blocks k where k.board_id = p_board_id);
$$;
revoke all on function private.account_blocked(uuid) from public;
revoke all on function private.board_blocked(uuid) from public;
grant execute on function private.account_blocked(uuid), private.board_blocked(uuid) to authenticated, service_role;

-------------------------------------------------------------------------------
-- M2: a blocked board cannot be renamed; a blocked account renames nothing and edits no profile.
-------------------------------------------------------------------------------
alter policy "boards: owner renames" on public.boards
  using (owner_id = (select auth.uid()))
  with check (
    owner_id = (select auth.uid())
    and not private.board_blocked(id)
    and not private.account_blocked((select auth.uid()))
  );

alter policy "profiles: edit own" on public.profiles
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()) and not private.account_blocked((select auth.uid())));

-------------------------------------------------------------------------------
-- M3: a guest transfer moves memberships by UPDATE. A membership that the board's owner blocked, or that
-- goes to a blocked account, is not moved (it goes with the guest). The transfer itself still finishes, so
-- the person's own boards are never stuck. Owner rows always move (the board would lose its owner).
-------------------------------------------------------------------------------

/** Skips moving a membership to a person the owner blocked or to a blocked account. */
create function private.skip_blocked_move()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.user_id is distinct from old.user_id and new.role <> 'owner' and (
    private.account_blocked(new.user_id)
    or exists (
      select 1 from public.boards b join public.person_blocks p on p.blocker_id = b.owner_id
      where b.id = new.board_id and p.blocked_id = new.user_id
    )
  ) then
    return null;
  end if;
  return new;
end;
$$;
revoke all on function private.skip_blocked_move() from public;

create trigger board_members_skip_blocked_move
  before update of user_id on public.board_members
  for each row execute function private.skip_blocked_move();

-------------------------------------------------------------------------------
-- M1: only the board's owner consents (decision 0016), and the consent ends when the owner changes or the
-- person leaves. admin_open_board accepts any stored consent, so the rule lives in what can be stored.
-------------------------------------------------------------------------------
delete from public.content_consents c
where not exists (select 1 from public.boards b where b.id = c.board_id and b.owner_id = c.user_id);

/** The owner lets support open this board's content for 1 to 14 days. Giving it again moves the end. */
create or replace function public.give_content_consent(p_board_id uuid, p_days int default 7)
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_until timestamptz := now() + make_interval(days => least(greatest(coalesce(p_days, 7), 1), 14));
begin
  if auth.uid() is null or not exists (
    select 1 from public.boards b where b.id = p_board_id and b.owner_id = auth.uid()
  ) then
    raise exception 'not_owner' using errcode = '42501';
  end if;
  insert into public.content_consents (board_id, user_id, expires_at)
  values (p_board_id, auth.uid(), v_until)
  on conflict (board_id, user_id) do update set given_at = now(), expires_at = excluded.expires_at;
  return v_until;
end;
$$;

/** Removes consents that no longer come from the board's owner (owner changed or person left). */
create function private.drop_stale_consents()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_table_name = 'boards' then
    delete from public.content_consents c where c.board_id = new.id and c.user_id <> new.owner_id;
    return new;
  end if;
  delete from public.content_consents c where c.board_id = old.board_id and c.user_id = old.user_id;
  return old;
end;
$$;
revoke all on function private.drop_stale_consents() from public;

create trigger boards_drop_stale_consents
  after update of owner_id on public.boards
  for each row execute function private.drop_stale_consents();

create trigger board_members_drop_stale_consents
  after delete on public.board_members
  for each row execute function private.drop_stale_consents();

-------------------------------------------------------------------------------
-- m1: pressing "block" or "unblock" again repairs the sign-in ban; the repair is checked and logged here,
-- so the Edge Function never changes a ban without an admin check and an audit row.
-------------------------------------------------------------------------------

/**
 * Logs a sign-in ban repair: p_ban true needs the account block to exist, false needs it gone.
 * Raises 'block_state_differs' otherwise. Admins only.
 */
create function public.admin_record_ban_sync(p_user_id uuid, p_ban boolean, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.require_admin();
  if private.account_blocked(p_user_id) <> p_ban then
    raise exception 'block_state_differs' using errcode = 'P0001';
  end if;
  perform private.audit('sync_ban', 'user', p_user_id::text, p_reason, jsonb_build_object('ban', p_ban));
end;
$$;
revoke all on function public.admin_record_ban_sync(uuid, boolean, text) from public, anon;
grant execute on function public.admin_record_ban_sync(uuid, boolean, text) to authenticated;

-------------------------------------------------------------------------------
-- m3: people read their own reports and tickets, but not the admin's id or internal note.
-------------------------------------------------------------------------------
revoke select on public.reports, public.support_tickets from authenticated;
grant select (id, board_id, page_id, reported_user_id, note, status, created_at, closed_at) on public.reports to authenticated;
grant select (id, body, device_info, status, created_at, closed_at) on public.support_tickets to authenticated;
