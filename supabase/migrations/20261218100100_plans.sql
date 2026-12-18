-- Phase 3 foundation: plans and their limits, enforced on the server (docs/PLAN.md section 2, PLAN-1).
-- Owns plans, plan_board_kinds, plan_assignments, create_board and the member limit trigger.
-- Used by the app (create_board, reading its own plan) and later by the admin site (Phase 6).

-------------------------------------------------------------------------------
-- plans and what each plan lets a user create. Limits are data, so they change without a release.
-------------------------------------------------------------------------------
create table public.plans (
  id smallint primary key,
  name text not null unique,
  -- Hidden cap on boards a user may create in total, against abuse.
  max_boards_total int not null check (max_boards_total >= 0)
);

create table public.plan_board_kinds (
  plan_id smallint not null references public.plans (id) on delete cascade,
  kind text not null check (kind in ('couple', 'group', 'open')),
  max_boards int not null check (max_boards >= 0),
  max_members int not null check (max_members between 2 and 50),
  primary key (plan_id, kind)
);

-- A user with no row here is on plan 1. Only the admin site (service role) writes it.
create table public.plan_assignments (
  user_id uuid primary key references auth.users (id) on delete cascade,
  plan_id smallint not null references public.plans (id),
  granted_at timestamptz not null default now(),
  note text check (char_length(note) <= 200)
);

insert into public.plans (id, name, max_boards_total) values
  (1, 'couple', 1),
  (2, 'couple_and_friends', 2),
  (3, 'open', 20);

insert into public.plan_board_kinds (plan_id, kind, max_boards, max_members) values
  (1, 'couple', 1, 2),
  (2, 'couple', 1, 2),
  (2, 'group', 1, 5),
  (3, 'open', 20, 10);

revoke all on public.plans, public.plan_board_kinds, public.plan_assignments from anon, authenticated;
grant select on public.plans, public.plan_board_kinds to authenticated;
grant select on public.plan_assignments to authenticated;

alter table public.plans enable row level security;
alter table public.plan_board_kinds enable row level security;
alter table public.plan_assignments enable row level security;

create policy "plans: everyone signed in reads" on public.plans
  for select to authenticated using (true);
create policy "plan_board_kinds: everyone signed in reads" on public.plan_board_kinds
  for select to authenticated using (true);
create policy "plan_assignments: read own" on public.plan_assignments
  for select to authenticated using (user_id = (select auth.uid()));

-------------------------------------------------------------------------------
-- create_board: the only way to make a board. Checks the plan inside one transaction.
-------------------------------------------------------------------------------

/** The plan id of a user: their assignment, or plan 1. */
create function private.plan_of(p_user_id uuid)
returns smallint
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select a.plan_id from public.plan_assignments a where a.user_id = p_user_id),
    1::smallint
  );
$$;
revoke all on function private.plan_of(uuid) from public;

/**
 * Makes a board of the given kind for the signed-in user, with the owner as member and a first page.
 * Raises 'plan_kind_not_allowed', 'plan_limit_kind' or 'plan_limit_total' when the plan says no.
 */
create function public.create_board(p_name text, p_kind text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_plan smallint;
  v_kind public.plan_board_kinds%rowtype;
  v_total_cap int;
  v_board uuid;
begin
  if v_user is null then
    raise exception 'not_signed_in' using errcode = '28000';
  end if;

  -- One create at a time per user, so two requests at once cannot both pass the count (PLAN-1).
  perform pg_advisory_xact_lock(hashtextextended('create_board:' || v_user::text, 0));

  v_plan := private.plan_of(v_user);
  select * into v_kind from public.plan_board_kinds k where k.plan_id = v_plan and k.kind = p_kind;
  if not found then
    raise exception 'plan_kind_not_allowed' using errcode = 'P0001';
  end if;
  select p.max_boards_total into v_total_cap from public.plans p where p.id = v_plan;

  if (select count(*) from public.boards b where b.owner_id = v_user and b.kind = p_kind) >= v_kind.max_boards then
    raise exception 'plan_limit_kind' using errcode = 'P0001';
  end if;
  if (select count(*) from public.boards b where b.owner_id = v_user) >= v_total_cap then
    raise exception 'plan_limit_total' using errcode = 'P0001';
  end if;

  insert into public.boards (owner_id, kind, name, member_limit)
  values (v_user, p_kind, btrim(p_name), v_kind.max_members)
  returning id into v_board;
  insert into public.board_members (board_id, user_id, role) values (v_board, v_user, 'owner');
  insert into public.pages (board_id, number) values (v_board, 1);
  return v_board;
end;
$$;

revoke all on function public.create_board(text, text) from public, anon;
grant execute on function public.create_board(text, text) to authenticated;

-------------------------------------------------------------------------------
-- Member limit: checked on every insert into board_members, whoever does the insert.
-------------------------------------------------------------------------------

/** Refuses a new member when the board is full. Locks the board row, so joins happen one by one. */
create function private.check_member_limit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_limit int;
begin
  select b.member_limit into v_limit from public.boards b where b.id = new.board_id for update;
  if (select count(*) from public.board_members m where m.board_id = new.board_id) >= v_limit then
    raise exception 'board_full' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger board_members_limit
  before insert on public.board_members
  for each row execute function private.check_member_limit();

-- A trigger function is never called directly.
revoke all on function private.check_member_limit() from public;
