-- Phase 4 live board: view-only boards (PLAN-2), the undo rule (UNDO-1), clear to history (CLEAR-1),
-- page snapshots, invites with a join limit, leaving and removing members, and the saved line style.
-- Owns the server rules of decision 0011. Used by the app's sync service and board screens.

-------------------------------------------------------------------------------
-- Line style: the person's recognizable line (decision 0009). The person sets it.
-------------------------------------------------------------------------------
alter table public.profiles
  add column line_style text not null default 'brush'
  check (line_style in ('brush', 'fineLiner', 'marker'));
grant update (line_style) on public.profiles to authenticated;

-------------------------------------------------------------------------------
-- View-only boards (PLAN-2). The owner's plan has slots: per kind a number of boards, and a total cap.
-- The owner's boards take slots in this order: boards the owner picked (newest pick first), then the
-- most recently used (docs/PLAN.md section 2: "the user chooses which board stays editable; the
-- default is the most recently used one"), then the newest. A board takes the smallest kind slot that
-- still has room and holds its member limit, so a couple board fits an open slot after an upgrade.
-- Boards with no slot (after a downgrade or a GUEST-2 move) stay readable; nothing is deleted.
-------------------------------------------------------------------------------
alter table public.boards add column owner_pick timestamptz;
-- When the page last got an operation; the board's last use is its live page's.
alter table public.pages add column last_op_at timestamptz;

/** The ids of the owner's boards that their plan covers, chosen as described above. */
create function private.writable_boards(p_owner uuid)
returns setof uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_plan smallint := private.plan_of(p_owner);
  v_left_total int;
  v_left jsonb := '{}'::jsonb;  -- kind -> slots left
  v_board record;
  v_kind record;
begin
  select p.max_boards_total into v_left_total from public.plans p where p.id = v_plan;
  for v_kind in select k.kind, k.max_boards from public.plan_board_kinds k where k.plan_id = v_plan loop
    v_left := v_left || jsonb_build_object(v_kind.kind, v_kind.max_boards);
  end loop;

  for v_board in
    select b.id, b.member_limit
    from public.boards b
    left join public.pages lp on lp.board_id = b.id and lp.cleared_at is null
    where b.owner_id = p_owner
    order by b.owner_pick desc nulls last, coalesce(lp.last_op_at, b.created_at) desc, b.created_at desc, b.id
  loop
    exit when v_left_total <= 0;
    -- The smallest kind with room that holds this board's members.
    select k.kind into v_kind
    from public.plan_board_kinds k
    where k.plan_id = v_plan and k.max_members >= v_board.member_limit and (v_left ->> k.kind)::int > 0
    order by k.max_members, k.kind
    limit 1;
    if found then
      v_left := jsonb_set(v_left, array[v_kind.kind], to_jsonb((v_left ->> v_kind.kind)::int - 1));
      v_left_total := v_left_total - 1;
      return next v_board.id;
    end if;
  end loop;
end;
$$;
revoke all on function private.writable_boards(uuid) from public;

/** True when the board's owner's plan covers this board, so members may add to it. */
create function private.board_is_writable(p_board_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.boards b
    where b.id = p_board_id and p_board_id in (select private.writable_boards(b.owner_id))
  );
$$;

/**
 * The owner picks a board to stay editable (after a downgrade). The newest pick comes first.
 * Raises 'not_owner' for anyone else.
 */
create function public.pick_editable_board(p_board_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.boards b set owner_pick = now() where b.id = p_board_id and b.owner_id = auth.uid();
  if not found then
    raise exception 'not_owner' using errcode = '42501';
  end if;
end;
$$;
revoke all on function public.pick_editable_board(uuid) from public, anon;
grant execute on function public.pick_editable_board(uuid) to authenticated;

revoke all on function private.board_is_writable(uuid) from public;
grant execute on function private.board_is_writable(uuid) to authenticated, service_role;

/** For the app: true when the signed-in user may add to the board (member and not view-only). */
create function public.can_write_board(p_board_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.is_board_member(p_board_id) and private.board_is_writable(p_board_id);
$$;
revoke all on function public.can_write_board(uuid) from public, anon;
grant execute on function public.can_write_board(uuid) to authenticated;

-- Operations: the Phase 3 rule plus "the board is writable".
drop policy "operations: members add own to the live page" on public.operations;
create policy "operations: members add own to a writable live page" on public.operations
  for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and private.is_board_member(board_id)
    and private.board_is_writable(board_id)
    and exists (
      select 1 from public.pages p
      where p.id = page_id and p.board_id = operations.board_id and p.cleared_at is null
    )
  );

-- Files: the Phase 3 rule plus "the board is writable".
drop policy "board files: members add" on storage.objects;
create policy "board files: members add to a writable board" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'board-files'
    and private.is_board_member(private.try_uuid((storage.foldername(name))[1]))
    and private.board_is_writable(private.try_uuid((storage.foldername(name))[1]))
  );

-------------------------------------------------------------------------------
-- Operation rules the policy cannot express (decision 0011):
-- - "clear" is not inserted by the app; clear_page() closes the page instead.
-- - an undo must target an operation on the same page by the same author (UNDO-1);
-- - a photo must point inside its own board's folder.
-------------------------------------------------------------------------------

/** Refuses operations that break the rules above. Runs for every insert, whoever inserts. */
create function private.check_operation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_target_author uuid;
  v_target_page uuid;
  v_target_kind text;
begin
  -- Triggers run before the insert policy. Refuse a non-member first, with the policy's error, so the
  -- answers below never tell a stranger whether a page or an operation exists (reviewer, Phase 4).
  -- auth.uid() is null for the server's own inserts, which the policy does not cover either.
  if auth.uid() is not null and not private.is_board_member(new.board_id) then
    raise exception 'not_member' using errcode = '42501';
  end if;

  if new.kind = 'clear' then
    raise exception 'clear_through_function' using errcode = 'P0001';
  end if;

  if new.kind = 'undo' then
    select o.author_id, o.page_id, o.kind into v_target_author, v_target_page, v_target_kind
    from public.operations o
    where o.id = private.try_uuid(new.payload ->> 'target');
    -- No undo of an undo (decision 0011): what is visible must not depend on arrival order.
    if v_target_page is distinct from new.page_id
       or v_target_kind = 'undo'
       or v_target_author is null
       or v_target_author is distinct from new.author_id then
      raise exception 'undo_not_own' using errcode = 'P0001';
    end if;
  end if;

  if new.kind = 'photo' and coalesce(new.payload ->> 'path', '') not like new.board_id::text || '/%' then
    raise exception 'photo_outside_board' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
revoke all on function private.check_operation() from public;

create trigger operations_check
  before insert on public.operations
  for each row execute function private.check_operation();

-------------------------------------------------------------------------------
-- Order within a page: page_seq 1, 2, 3 ... with no gaps, given out under the page row lock.
-- The global seq is an identity value taken before the insert commits, so two inserts can commit
-- out of seq order, and a device that asks for "everything after seq N" could miss one forever.
-- page_seq is taken while holding the page row until commit, so on one page the numbers commit in
-- order; catch-up uses page_seq, and a missing number tells a device it missed something.
-- The same lock orders inserts against clear_page: an insert waiting behind a clear sees the
-- closed page and is refused, so nothing lands on a page after it was cleared.
-------------------------------------------------------------------------------
alter table public.pages add column op_count bigint not null default 0;
alter table public.operations add column page_seq bigint;

-- Number any operations that exist already (none are expected yet), in seq order per page.
update public.operations o set page_seq = n.rn
from (select id, row_number() over (partition by page_id order by seq) as rn from public.operations) n
where n.id = o.id;
update public.pages p set op_count = coalesce((select max(o.page_seq) from public.operations o where o.page_id = p.id), 0);
alter table public.operations alter column page_seq set not null;
create unique index operations_page_order_idx on public.operations (page_id, page_seq);

/** Gives a new operation the next page_seq of its page. Refuses when the page is closed. */
create function private.number_operation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Take the page row first. Waiting for it re-reads the row, so a clear that committed first is seen.
  perform 1 from public.pages p
  where p.id = new.page_id and p.board_id = new.board_id and p.cleared_at is null
  for no key update;
  if not found then
    if exists (select 1 from public.pages p where p.id = new.page_id and p.board_id = new.board_id) then
      raise exception 'page_closed' using errcode = 'P0001';
    end if;
    raise exception 'no_such_page' using errcode = '42501';
  end if;

  -- A resent id is refused here, before a number is used. Otherwise an insert that is later skipped
  -- ("on conflict do nothing") would leave a hole in page_seq, which devices read as "I missed something".
  -- Under the page lock, a same-id insert that committed first is visible to this check.
  if exists (select 1 from public.operations o where o.id = new.id) then
    raise exception 'duplicate key value violates unique constraint "operations_pkey"' using errcode = '23505';
  end if;

  -- No undo of an operation that a snapshot already holds: a device that opened from the snapshot has
  -- only the result, so it could not take the operation back and would show something else (decision
  -- 0011). Checked under the page lock, which save_snapshot also takes, so the two never cross.
  if new.kind = 'undo' and exists (
    select 1
    from public.operations t
    join public.page_snapshots s on s.page_id = new.page_id
    where t.id = private.try_uuid(new.payload ->> 'target') and t.page_seq <= s.upto_seq
  ) then
    raise exception 'undo_too_old' using errcode = 'P0001';
  end if;

  update public.pages p set op_count = p.op_count + 1, last_op_at = now()
  where p.id = new.page_id
  returning p.op_count into new.page_seq;
  return new;
end;
$$;
revoke all on function private.number_operation() from public;

-- Triggers of the same kind run in name order: operations_check, then operations_number.
create trigger operations_number
  before insert on public.operations
  for each row execute function private.number_operation();

-------------------------------------------------------------------------------
-- Clear: close the live page and open the next one (CLEAR-1). Two clears at once make one new page.
-------------------------------------------------------------------------------

/**
 * Closes p_page_id if it is still the board's live page and opens the next page.
 * Returns the live page id afterwards. Raises 'not_member' or 'board_view_only'.
 */
create function public.clear_page(p_board_id uuid, p_page_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_live uuid;
  v_number int;
begin
  if not private.is_board_member(p_board_id) then
    raise exception 'not_member' using errcode = '42501';
  end if;
  if not private.board_is_writable(p_board_id) then
    raise exception 'board_view_only' using errcode = 'P0001';
  end if;

  -- One clear at a time per board. "No key update" does not block the foreign key check of an
  -- operation insert, which holds the page row: a full "for update" here made a deadlock (BOARD-1).
  perform 1 from public.boards b where b.id = p_board_id for no key update;

  select p.id, p.number into v_live, v_number
  from public.pages p
  where p.board_id = p_board_id and p.cleared_at is null;

  if v_live is distinct from p_page_id then
    return v_live;  -- someone else cleared first: keep their new page
  end if;

  update public.pages p set cleared_at = now() where p.id = v_live;
  insert into public.pages (board_id, number) values (p_board_id, v_number + 1) returning id into v_live;
  return v_live;
end;
$$;
revoke all on function public.clear_page(uuid, uuid) from public, anon;
grant execute on function public.clear_page(uuid, uuid) to authenticated;

-------------------------------------------------------------------------------
-- Page snapshots (sync rule 10): the visible items of a page up to a page_seq.
-- Written by a member's device through save_snapshot(); members read.
-------------------------------------------------------------------------------
create table public.page_snapshots (
  page_id uuid not null references public.pages (id) on delete cascade,
  board_id uuid not null references public.boards (id) on delete cascade,
  upto_seq bigint not null check (upto_seq >= 0),
  items jsonb not null check (octet_length(items::text) <= 8388608),
  made_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (page_id, upto_seq)
);
create index page_snapshots_board_idx on public.page_snapshots (board_id);

revoke all on public.page_snapshots from anon, authenticated;
grant select on public.page_snapshots to authenticated;
alter table public.page_snapshots enable row level security;
create policy "page_snapshots: members read" on public.page_snapshots
  for select to authenticated
  using (private.is_board_member(board_id));

/**
 * Stores a snapshot of p_page_id up to page_seq p_upto_seq. Kept only when it is newer than the newest
 * snapshot and not past the page's newest operation; keeps the two newest. Returns true when kept.
 */
create function public.save_snapshot(p_page_id uuid, p_upto_seq bigint, p_items jsonb)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_board uuid;
  v_cleared timestamptz;
begin
  select p.board_id, p.cleared_at into v_board, v_cleared from public.pages p where p.id = p_page_id;
  if v_board is null or not private.is_board_member(v_board) then
    raise exception 'not_member' using errcode = '42501';
  end if;
  -- History never changes (CLEAR-1): a cleared page keeps the snapshots it had.
  if v_cleared is not null then
    raise exception 'page_closed' using errcode = 'P0001';
  end if;
  if not private.board_is_writable(v_board) then
    raise exception 'board_view_only' using errcode = 'P0001';
  end if;
  if jsonb_typeof(p_items) is distinct from 'array' then
    raise exception 'snapshot_not_a_list' using errcode = '22023';
  end if;

  -- The page row lock: one snapshot write at a time, and never at the same moment as an insert, so
  -- the undo check in number_operation and the check below always see each other (decision 0011).
  perform 1 from public.pages p where p.id = p_page_id and p.cleared_at is null for no key update;
  if not found then
    raise exception 'page_closed' using errcode = 'P0001';
  end if;

  -- An undo stored after p_upto_seq of an operation at or before it: the snapshot would hold the
  -- operation the undo takes back, so devices opening from it would still show it.
  if exists (
    select 1
    from public.operations u
    join public.operations t on t.id = private.try_uuid(u.payload ->> 'target')
    where u.page_id = p_page_id and u.kind = 'undo' and u.page_seq > p_upto_seq
      and t.page_seq <= p_upto_seq
  ) then
    return false;
  end if;

  if p_upto_seq <= coalesce((select max(s.upto_seq) from public.page_snapshots s where s.page_id = p_page_id), 0)
     or p_upto_seq > (select p.op_count from public.pages p where p.id = p_page_id) then
    return false;
  end if;

  insert into public.page_snapshots (page_id, board_id, upto_seq, items, made_by)
  values (p_page_id, v_board, p_upto_seq, p_items, auth.uid());

  delete from public.page_snapshots s
  where s.page_id = p_page_id
    and s.upto_seq < (select min(k.upto_seq) from (
      select s2.upto_seq from public.page_snapshots s2
      where s2.page_id = p_page_id order by s2.upto_seq desc limit 2) k);
  return true;
end;
$$;
revoke all on function public.save_snapshot(uuid, bigint, jsonb) from public, anon;
grant execute on function public.save_snapshot(uuid, bigint, jsonb) to authenticated;

-------------------------------------------------------------------------------
-- Invites (decision 0011): 8-letter codes without look-alikes, 7 days, revocable.
-- Only the functions below touch these tables.
-------------------------------------------------------------------------------
create table public.invites (
  code text primary key check (code ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{8}$'),
  board_id uuid not null references public.boards (id) on delete cascade,
  made_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  revoked_at timestamptz
);
create index invites_board_idx on public.invites (board_id);

-- Every join try, right or wrong, for the limit of 10 per user per 10 minutes.
create table public.join_attempts (
  user_id uuid not null references auth.users (id) on delete cascade,
  tried_at timestamptz not null default now()
);
create index join_attempts_user_idx on public.join_attempts (user_id, tried_at);

revoke all on public.invites, public.join_attempts from anon, authenticated;
alter table public.invites enable row level security;
alter table public.join_attempts enable row level security;

/** A random invite code: 8 letters from 31 without look-alikes (no I, L, O, 0, 1). */
create function private.new_invite_code()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_letters constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_bytes bytea := extensions.gen_random_bytes(8);
  v_code text := '';
begin
  -- 256 is not a multiple of 31, so a byte maps with a small bias (at most 1 in 8 more often); fine for 40 bits.
  for i in 0..7 loop
    v_code := v_code || substr(v_letters, (get_byte(v_bytes, i) % 31) + 1, 1);
  end loop;
  return v_code;
end;
$$;
revoke all on function private.new_invite_code() from public;

/**
 * Makes an invite for a board the signed-in user belongs to. Returns the code and its end time.
 * Raises 'not_member', 'board_view_only' or 'too_many_invites' (20 open per board).
 */
create function public.create_invite(p_board_id uuid)
returns table (code text, expires_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_code text;
begin
  if not private.is_board_member(p_board_id) then
    raise exception 'not_member' using errcode = '42501';
  end if;
  if not private.board_is_writable(p_board_id) then
    raise exception 'board_view_only' using errcode = 'P0001';
  end if;
  perform 1 from public.boards b where b.id = p_board_id for no key update;
  if (select count(*) from public.invites i
      where i.board_id = p_board_id and i.revoked_at is null and i.expires_at > now()) >= 20 then
    raise exception 'too_many_invites' using errcode = 'P0001';
  end if;

  loop
    v_code := private.new_invite_code();
    exit when not exists (select 1 from public.invites i where i.code = v_code);
  end loop;

  return query
  insert into public.invites as i (code, board_id, made_by, expires_at)
  values (v_code, p_board_id, auth.uid(), now() + interval '7 days')
  returning i.code, i.expires_at;
end;
$$;
revoke all on function public.create_invite(uuid) from public, anon;
grant execute on function public.create_invite(uuid) to authenticated;

/** Revokes an invite. Allowed for the person who made it and for the board owner. Returns true when revoked. */
create function public.revoke_invite(p_code text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.invites i set revoked_at = now()
  where i.code = upper(btrim(p_code))
    and i.revoked_at is null
    and (i.made_by = auth.uid()
         or exists (select 1 from public.boards b where b.id = i.board_id and b.owner_id = auth.uid()));
  return found;
end;
$$;
revoke all on function public.revoke_invite(text) from public, anon;
grant execute on function public.revoke_invite(text) to authenticated;

/**
 * Joins the board behind an invite code. Never raises for a wrong code, so the try is counted.
 * Returns {status, board_id}; status is joined, already_member, bad_code, board_full,
 * board_view_only or too_many_tries.
 */
create function public.join_board(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_board uuid;
begin
  if v_user is null then
    raise exception 'not_signed_in' using errcode = '28000';
  end if;

  -- Limit: 10 tries per user per 10 minutes. One join at a time per user, so tries at once are counted.
  perform pg_advisory_xact_lock(hashtextextended('join_board:' || v_user::text, 0));
  delete from public.join_attempts a where a.user_id = v_user and a.tried_at < now() - interval '1 day';
  if (select count(*) from public.join_attempts a
      where a.user_id = v_user and a.tried_at > now() - interval '10 minutes') >= 10 then
    return jsonb_build_object('status', 'too_many_tries');
  end if;
  insert into public.join_attempts (user_id) values (v_user);

  select i.board_id into v_board
  from public.invites i
  where i.code = upper(btrim(coalesce(p_code, ''))) and i.revoked_at is null and i.expires_at > now();
  if v_board is null then
    return jsonb_build_object('status', 'bad_code');
  end if;

  if exists (select 1 from public.board_members m where m.board_id = v_board and m.user_id = v_user) then
    return jsonb_build_object('status', 'already_member', 'board_id', v_board);
  end if;
  if not private.board_is_writable(v_board) then
    return jsonb_build_object('status', 'board_view_only');
  end if;

  begin
    insert into public.board_members (board_id, user_id, role) values (v_board, v_user, 'member');
  exception
    when raise_exception then
      if sqlerrm = 'board_full' then
        return jsonb_build_object('status', 'board_full');
      end if;
      raise;
    when foreign_key_violation then
      return jsonb_build_object('status', 'bad_code');  -- the board was deleted at this moment
  end;
  return jsonb_build_object('status', 'joined', 'board_id', v_board);
end;
$$;
revoke all on function public.join_board(text) from public, anon;
grant execute on function public.join_board(text) to authenticated;

-------------------------------------------------------------------------------
-- Leaving and removing members.
-------------------------------------------------------------------------------

/**
 * Removes the signed-in user from a board. An owner hands the board to the longest-standing
 * other member first (as delete_my_account does); the last member leaving deletes the board.
 */
create function public.leave_board(p_board_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_owner uuid;
  v_heir uuid;
begin
  select b.owner_id into v_owner from public.boards b where b.id = p_board_id for no key update;
  if v_owner is null or not private.is_board_member(p_board_id) then
    raise exception 'not_member' using errcode = '42501';
  end if;

  if v_owner = v_user then
    select m.user_id into v_heir
    from public.board_members m
    where m.board_id = p_board_id and m.user_id <> v_user
    order by m.joined_at, m.user_id
    limit 1;
    if v_heir is null then
      delete from public.boards b where b.id = p_board_id;
      return;
    end if;
    update public.boards b set owner_id = v_heir where b.id = p_board_id;
    update public.board_members m set role = 'owner' where m.board_id = p_board_id and m.user_id = v_heir;
  end if;

  delete from public.board_members m where m.board_id = p_board_id and m.user_id = v_user;
  -- Invites I made for this board stop working when I leave.
  update public.invites i set revoked_at = now()
  where i.board_id = p_board_id and i.made_by = v_user and i.revoked_at is null;
end;
$$;
revoke all on function public.leave_board(uuid) from public, anon;
grant execute on function public.leave_board(uuid) to authenticated;

/**
 * The owner removes another member. Their lines stay on the board. Every open invite of the board
 * is revoked too, so the removed person cannot come back with a code they made or saw; the owner
 * makes a new invite when needed (reviewer, Phase 4). Raises 'not_owner' for anyone else.
 */
create function public.remove_member(p_board_id uuid, p_user_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_removed boolean;
begin
  -- Same lock as leave_board, so a hand-over and a removal cannot cross.
  perform 1 from public.boards b where b.id = p_board_id and b.owner_id = auth.uid() for no key update;
  if not found then
    raise exception 'not_owner' using errcode = '42501';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'use_leave_board' using errcode = 'P0001';
  end if;
  delete from public.board_members m where m.board_id = p_board_id and m.user_id = p_user_id;
  v_removed := found;
  if v_removed then
    update public.invites i set revoked_at = now() where i.board_id = p_board_id and i.revoked_at is null;
  end if;
  return v_removed;
end;
$$;
revoke all on function public.remove_member(uuid, uuid) from public, anon;
grant execute on function public.remove_member(uuid, uuid) to authenticated;
