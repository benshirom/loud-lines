-- Phase 3 foundation: profiles, boards, members, pages and operations, with RLS on every table.
-- Owns the core data model (docs/PLAN.md section 5) and the membership checks that every policy uses.
-- Used by the app through the Data API, and by the later migrations in this folder.

-- Helpers live in a schema that the Data API does not expose.
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated, service_role;

-------------------------------------------------------------------------------
-- profiles: one row per user, made by a trigger when the user is created.
-------------------------------------------------------------------------------
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 40),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-------------------------------------------------------------------------------
-- boards: a shared board. Made only by private create_board (next migration), never inserted directly.
-- owner_id uses "restrict": an owner is removed only through delete_my_account, which hands
-- the board to the longest-standing member first (docs/PLAN.md section 2).
-------------------------------------------------------------------------------
create table public.boards (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users (id) on delete restrict,
  kind text not null check (kind in ('couple', 'group', 'open')),
  name text not null check (char_length(name) between 1 and 60),
  member_limit int not null check (member_limit between 2 and 50),
  created_at timestamptz not null default now()
);
create index boards_owner_idx on public.boards (owner_id);

-------------------------------------------------------------------------------
-- board_members: who belongs to a board. The owner is a member too.
-------------------------------------------------------------------------------
create table public.board_members (
  board_id uuid not null references public.boards (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'member')),
  joined_at timestamptz not null default now(),
  primary key (board_id, user_id)
);
create index board_members_user_idx on public.board_members (user_id);

-------------------------------------------------------------------------------
-- pages: the live page has cleared_at null; "clear" closes it and opens a new one (history).
-------------------------------------------------------------------------------
create table public.pages (
  id uuid primary key default gen_random_uuid(),
  board_id uuid not null references public.boards (id) on delete cascade,
  number int not null check (number >= 1),
  created_at timestamptz not null default now(),
  cleared_at timestamptz,
  unique (board_id, number)
);
-- Exactly one live page per board.
create unique index pages_one_live_idx on public.pages (board_id) where cleared_at is null;

-------------------------------------------------------------------------------
-- operations: the board as a list of operations (docs/PLAN.md section 5, sync rules).
-- id is made on the device, so sending twice is harmless. seq is the server order.
-- Operations never change after they are saved: there is no update or delete grant.
-- author_id becomes null when an author deletes their account; the line stays on the shared board.
-------------------------------------------------------------------------------
create table public.operations (
  id uuid primary key,
  seq bigint generated always as identity unique,
  board_id uuid not null references public.boards (id) on delete cascade,
  page_id uuid not null references public.pages (id) on delete cascade,
  author_id uuid references auth.users (id) on delete set null default auth.uid(),
  kind text not null check (kind in ('stroke', 'erase', 'text', 'photo', 'undo', 'clear')),
  payload jsonb not null default '{}'::jsonb check (octet_length(payload::text) <= 65536),
  created_at timestamptz not null default now()
);
create index operations_page_seq_idx on public.operations (page_id, seq);
create index operations_author_idx on public.operations (author_id);

-------------------------------------------------------------------------------
-- Membership helpers. "security definer" so policies can read board_members without
-- running board_members' own policy again (that would loop).
-------------------------------------------------------------------------------

/** True when the signed-in user is a member of the board. */
create function private.is_board_member(p_board_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.board_members m
    where m.board_id = p_board_id and m.user_id = auth.uid()
  );
$$;

/** True when the signed-in user shares at least one board with the other user. */
create function private.shares_board_with(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.board_members mine
    join public.board_members theirs on theirs.board_id = mine.board_id
    where mine.user_id = auth.uid() and theirs.user_id = p_user_id
  );
$$;

/** Reads a uuid from text, or returns null when the text is not a uuid (never raises). */
create function private.try_uuid(p_text text)
returns uuid
language sql
immutable
set search_path = ''
as $$
  select case
    when p_text ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then p_text::uuid
  end;
$$;

revoke all on function private.is_board_member(uuid) from public;
revoke all on function private.shares_board_with(uuid) from public;
revoke all on function private.try_uuid(text) from public;
grant execute on function private.is_board_member(uuid) to authenticated, service_role;
grant execute on function private.shares_board_with(uuid) to authenticated, service_role;
grant execute on function private.try_uuid(text) to authenticated, service_role;

-------------------------------------------------------------------------------
-- New user -> profile. The guest's name comes from the sign-up metadata ("name").
-------------------------------------------------------------------------------

/** Makes the profile row for a new auth user, with a safe default name. */
create function private.make_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := btrim(coalesce(new.raw_user_meta_data ->> 'name', ''));
begin
  if v_name = '' then
    v_name := 'Guest';
  end if;
  insert into public.profiles (id, display_name) values (new.id, left(v_name, 40));
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.make_profile();

/** Keeps profiles.updated_at current. */
create function private.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger profiles_touch
  before update on public.profiles
  for each row execute function private.touch_updated_at();

-- Trigger functions are never called directly.
revoke all on function private.make_profile() from public;
revoke all on function private.touch_updated_at() from public;

-------------------------------------------------------------------------------
-- Privileges: start from nothing, then grant only what the app needs.
-- RLS then decides which rows.
-------------------------------------------------------------------------------
revoke all on public.profiles, public.boards, public.board_members, public.pages, public.operations
  from anon, authenticated;

grant select on public.profiles to authenticated;
grant update (display_name) on public.profiles to authenticated;
grant select on public.boards to authenticated;
grant update (name) on public.boards to authenticated;
grant select on public.board_members to authenticated;
grant select on public.pages to authenticated;
-- Insert only the columns the app owns: seq and created_at are the server's (no faked times).
grant select on public.operations to authenticated;
grant insert (id, board_id, page_id, author_id, kind, payload) on public.operations to authenticated;

alter table public.profiles enable row level security;
alter table public.boards enable row level security;
alter table public.board_members enable row level security;
alter table public.pages enable row level security;
alter table public.operations enable row level security;

-- profiles: you see yourself and the people you share a board with. You edit only your name.
create policy "profiles: read self and board mates" on public.profiles
  for select to authenticated
  using (id = (select auth.uid()) or private.shares_board_with(id));
create policy "profiles: edit own" on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- boards: members read; only the owner renames.
create policy "boards: members read" on public.boards
  for select to authenticated
  using (private.is_board_member(id));
create policy "boards: owner renames" on public.boards
  for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

-- board_members: members see who else is on the board. Changes go through server functions.
create policy "board_members: members read" on public.board_members
  for select to authenticated
  using (private.is_board_member(board_id));

-- pages: members read.
create policy "pages: members read" on public.pages
  for select to authenticated
  using (private.is_board_member(board_id));

-- operations: members read; a member adds their own operation to the board's live page.
create policy "operations: members read" on public.operations
  for select to authenticated
  using (private.is_board_member(board_id));
create policy "operations: members add own to the live page" on public.operations
  for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and private.is_board_member(board_id)
    and exists (
      select 1 from public.pages p
      where p.id = page_id and p.board_id = operations.board_id and p.cleared_at is null
    )
  );
