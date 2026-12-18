-- Spike S6 only (separate local stack in spikes/s6, never deployed).
-- A minimal board table with RLS, to prove a guest's data stays theirs after linking an email.

create table public.spike_boards (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now()
);

alter table public.spike_boards enable row level security;

-- A user sees and creates only their own boards.
create policy "own boards: read" on public.spike_boards
  for select to authenticated using (owner_id = auth.uid());

create policy "own boards: create" on public.spike_boards
  for insert to authenticated with check (owner_id = auth.uid());

grant select, insert on public.spike_boards to authenticated;
