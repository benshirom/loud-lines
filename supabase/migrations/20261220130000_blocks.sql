-- Phase 6 step 5 (decision 0016): the server enforces blocks.
-- Owns: board blocks and account blocks in the "may add to this board" check, the guards on new boards and new
-- members, and person blocks (person_blocks, block_person, unblock_person). Used by every write path of the app.
-- Known gap: live point previews (realtime broadcast, never saved) are not checked; a banned user's token works
-- for up to an hour, and nothing it draws in that time is stored.

-------------------------------------------------------------------------------
-- One check for every write on a board: the plan covers it (PLAN-2), no admin blocked it, and the caller's
-- account is not blocked. Used by the operations and files policies, clear_page, save_snapshot, invites,
-- join_board, current_invite, set_board_image and can_write_board.
-------------------------------------------------------------------------------

/** True when the caller may add to the board: the owner's plan covers it, and neither board nor caller is blocked. */
create or replace function private.board_is_writable(p_board_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.boards b
    where b.id = p_board_id and p_board_id in (select private.writable_boards(b.owner_id))
  )
  and not exists (select 1 from public.board_blocks k where k.board_id = p_board_id)
  and not exists (select 1 from public.account_blocks k where k.user_id = (select auth.uid()));
$$;

-------------------------------------------------------------------------------
-- A blocked account makes no new boards.
-------------------------------------------------------------------------------

/** Refuses a new board whose owner's account is blocked. */
create function private.refuse_blocked_owner()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (select 1 from public.account_blocks k where k.user_id = new.owner_id) then
    raise exception 'account_blocked' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
revoke all on function private.refuse_blocked_owner() from public;

create trigger boards_refuse_blocked_owner
  before insert on public.boards
  for each row execute function private.refuse_blocked_owner();

-------------------------------------------------------------------------------
-- Person blocks: I block someone. They leave the boards I own and cannot join them again.
-- On someone else's board nothing changes; I can leave or report.
-------------------------------------------------------------------------------
create table public.person_blocks (
  blocker_id uuid not null references auth.users (id) on delete cascade,
  blocked_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
create index person_blocks_blocked_idx on public.person_blocks (blocked_id);

revoke all on public.person_blocks from anon, authenticated;
grant select on public.person_blocks to authenticated;
alter table public.person_blocks enable row level security;
create policy "person_blocks: own" on public.person_blocks
  for select to authenticated using (blocker_id = (select auth.uid()));

/** Refuses a new member whose account is blocked, or whom the board's owner has blocked. */
create function private.refuse_blocked_member()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (select 1 from public.account_blocks k where k.user_id = new.user_id) then
    raise exception 'account_blocked' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.boards b join public.person_blocks p on p.blocker_id = b.owner_id
    where b.id = new.board_id and p.blocked_id = new.user_id
  ) then
    raise exception 'join_not_allowed' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
revoke all on function private.refuse_blocked_member() from public;

create trigger board_members_refuse_blocked
  before insert on public.board_members
  for each row execute function private.refuse_blocked_member();

/**
 * Blocks a person who is on one of my boards now. They are removed from every board I own.
 * Returns how many of my boards they left. Raises 'cannot_block_self' or 'not_on_my_boards'.
 */
create function public.block_person(p_user_id uuid)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_left int;
begin
  if v_me is null then
    raise exception 'not_signed_in' using errcode = '28000';
  end if;
  if p_user_id = v_me then
    raise exception 'cannot_block_self' using errcode = 'P0001';
  end if;
  -- Only someone I share a board with, so the function never tells whether an id exists.
  if not exists (
    select 1 from public.board_members mine join public.board_members theirs on theirs.board_id = mine.board_id
    where mine.user_id = v_me and theirs.user_id = p_user_id
  ) then
    raise exception 'not_on_my_boards' using errcode = 'P0001';
  end if;

  insert into public.person_blocks (blocker_id, blocked_id) values (v_me, p_user_id) on conflict do nothing;
  with gone as (
    delete from public.board_members m
    using public.boards b
    where b.id = m.board_id and b.owner_id = v_me and m.user_id = p_user_id
    returning 1
  )
  select count(*) into v_left from gone;
  -- Their open invites to my boards stop working.
  update public.invites i set revoked_at = now()
  from public.boards b
  where b.id = i.board_id and b.owner_id = v_me and i.made_by = p_user_id and i.revoked_at is null;
  return v_left;
end;
$$;

/** Removes my block of a person. True when there was one. They can join my boards again with a new invite. */
create function public.unblock_person(p_user_id uuid)
returns boolean
language sql
security definer
set search_path = ''
as $$
  with gone as (
    delete from public.person_blocks p
    where p.blocker_id = (select auth.uid()) and p.blocked_id = p_user_id returning 1
  )
  select exists (select 1 from gone);
$$;

revoke all on function public.block_person(uuid) from public, anon;
revoke all on function public.unblock_person(uuid) from public, anon;
grant execute on function public.block_person(uuid) to authenticated;
grant execute on function public.unblock_person(uuid) to authenticated;
