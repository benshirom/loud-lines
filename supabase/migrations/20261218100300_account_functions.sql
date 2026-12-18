-- Phase 3 foundation: account deletion, data export, moving a guest's boards to an existing
-- account (GUEST-2) and the clean-up of abandoned guests.
-- Owns guest_transfers and the account server functions. Used by the app's account screens.

-------------------------------------------------------------------------------
-- GUEST-2: a guest's email already has an account. The guest asks for a one-time transfer
-- code while still signed in as the guest, signs in to the account with the email code, then
-- claims the code. Holding the code is the proof of being that guest (decision 0010).
-------------------------------------------------------------------------------
create table public.guest_transfers (
  token_hash bytea primary key,
  guest_id uuid not null references auth.users (id) on delete cascade,
  expires_at timestamptz not null
);
create index guest_transfers_guest_idx on public.guest_transfers (guest_id);

-- No grants and no policies: only the functions below touch this table.
revoke all on public.guest_transfers from anon, authenticated;
alter table public.guest_transfers enable row level security;

/** True when the signed-in user is an anonymous (guest) user. */
create function private.is_guest(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select u.is_anonymous from auth.users u where u.id = p_user_id), false);
$$;
revoke all on function private.is_guest(uuid) from public;

/** Gives the signed-in guest a one-time code (10 minutes) to move their boards to an account. */
create function public.start_guest_transfer()
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_guest uuid := auth.uid();
  v_token text;
begin
  if v_guest is null or not private.is_guest(v_guest) then
    raise exception 'only_guests' using errcode = 'P0001';
  end if;
  delete from public.guest_transfers t where t.guest_id = v_guest;
  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  insert into public.guest_transfers (token_hash, guest_id, expires_at)
  values (extensions.digest(v_token, 'sha256'), v_guest, now() + interval '10 minutes');
  return v_token;
end;
$$;

/**
 * Moves everything of the guest who made the code to the signed-in account, in one transaction:
 * owned boards, memberships and the guest's own operations. Then the empty guest is removed.
 * Nothing is deleted from any board. Returns how many boards moved.
 */
create function public.claim_guest_transfer(p_token text)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_account uuid := auth.uid();
  v_guest uuid;
  v_member record;
  v_moved int := 0;
begin
  if v_account is null or private.is_guest(v_account) then
    raise exception 'only_accounts' using errcode = 'P0001';
  end if;

  delete from public.guest_transfers t
  where t.token_hash = extensions.digest(coalesce(p_token, ''), 'sha256') and t.expires_at > now()
  returning t.guest_id into v_guest;
  if v_guest is null or v_guest = v_account or not private.is_guest(v_guest) then
    raise exception 'transfer_code_invalid' using errcode = 'P0001';
  end if;

  for v_member in
    select m.board_id, m.role from public.board_members m where m.user_id = v_guest for update
  loop
    if exists (select 1 from public.board_members m where m.board_id = v_member.board_id and m.user_id = v_account) then
      -- The account is already on this board: drop the guest's row, keep the stronger role.
      delete from public.board_members m where m.board_id = v_member.board_id and m.user_id = v_guest;
      if v_member.role = 'owner' then
        update public.board_members m set role = 'owner'
        where m.board_id = v_member.board_id and m.user_id = v_account;
      end if;
    else
      update public.board_members m set user_id = v_account
      where m.board_id = v_member.board_id and m.user_id = v_guest;
    end if;
    v_moved := v_moved + 1;
  end loop;

  update public.boards b set owner_id = v_account where b.owner_id = v_guest;
  update public.operations o set author_id = v_account where o.author_id = v_guest;
  delete from auth.users u where u.id = v_guest;
  return v_moved;
end;
$$;

-------------------------------------------------------------------------------
-- Account deletion (docs/PLAN.md section 2): each owned board goes to the longest-standing
-- member; a board with no other member is deleted. Then the user is deleted.
-------------------------------------------------------------------------------

/** Deletes the signed-in user's account as described above. */
create function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_board record;
  v_heir uuid;
begin
  if v_user is null then
    raise exception 'not_signed_in' using errcode = '28000';
  end if;

  for v_board in select b.id from public.boards b where b.owner_id = v_user for update loop
    select m.user_id into v_heir
    from public.board_members m
    where m.board_id = v_board.id and m.user_id <> v_user
    order by m.joined_at, m.user_id
    limit 1;

    if v_heir is null then
      delete from public.boards b where b.id = v_board.id;
    else
      update public.boards b set owner_id = v_heir where b.id = v_board.id;
      update public.board_members m set role = 'owner' where m.board_id = v_board.id and m.user_id = v_heir;
    end if;
  end loop;

  delete from auth.users u where u.id = v_user;
end;
$$;

-------------------------------------------------------------------------------
-- Data export: everything stored about the signed-in user, as one JSON document.
-------------------------------------------------------------------------------

/** Returns the signed-in user's own data: account, profile, plan, boards and own operations. */
create function public.export_my_data()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'exported_at', now(),
    'account', (
      select jsonb_build_object('id', u.id, 'email', u.email, 'is_guest', u.is_anonymous, 'created_at', u.created_at)
      from auth.users u where u.id = auth.uid()
    ),
    'profile', (select to_jsonb(p) from public.profiles p where p.id = auth.uid()),
    'plan', private.plan_of(auth.uid()),
    'boards', coalesce((
      select jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'kind', b.kind, 'role', m.role, 'joined_at', m.joined_at))
      from public.board_members m join public.boards b on b.id = m.board_id
      where m.user_id = auth.uid()
    ), '[]'::jsonb),
    'my_operations', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', o.id, 'board_id', o.board_id, 'page_id', o.page_id, 'kind', o.kind,
        'payload', o.payload, 'created_at', o.created_at) order by o.seq)
      from public.operations o where o.author_id = auth.uid()
    ), '[]'::jsonb)
  )
  where auth.uid() is not null;
$$;

-------------------------------------------------------------------------------
-- Abandoned guests: a guest with no board membership, not seen for p_days days, is removed.
-- "Seen" is the latest of sign-in and user update: a token refresh updates updated_at but not
-- last_sign_in_at, so an app opened every day keeps its guest (reviewer, Phase 3).
-- Only the server runs it (service role); scheduling is decided in decision 0010.
-------------------------------------------------------------------------------

/** Deletes abandoned guests and returns how many were deleted. */
create function public.cleanup_abandoned_guests(p_days int default 30)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count int;
begin
  delete from auth.users u
  where u.is_anonymous
    and greatest(u.created_at, u.last_sign_in_at, u.updated_at) < now() - make_interval(days => greatest(p_days, 1))
    and not exists (select 1 from public.board_members m where m.user_id = u.id);
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.start_guest_transfer() from public, anon;
revoke all on function public.claim_guest_transfer(text) from public, anon;
revoke all on function public.delete_my_account() from public, anon;
revoke all on function public.export_my_data() from public, anon;
revoke all on function public.cleanup_abandoned_guests(int) from public, anon, authenticated;
grant execute on function public.start_guest_transfer() to authenticated;
grant execute on function public.claim_guest_transfer(text) to authenticated;
grant execute on function public.delete_my_account() to authenticated;
grant execute on function public.export_my_data() to authenticated;
grant execute on function public.cleanup_abandoned_guests(int) to service_role;
