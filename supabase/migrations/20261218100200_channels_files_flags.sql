-- Phase 3 foundation: who may use a board's live channel and files, plus app feature flags.
-- Owns the realtime.messages policies, the private "board-files" bucket policies and feature_flags.
-- Used by the live channel (Phase 4), photos and snapshots (Phase 4) and the sign-in screen (flags).

-------------------------------------------------------------------------------
-- Live channel: private topics named "board:<board id>". Only members join, send or receive
-- (docs/PLAN.md section 5, sync rule 9; ACCESS-1).
-------------------------------------------------------------------------------

/** The board id in a topic like "board:<uuid>", or null for any other topic. */
create function private.board_id_from_topic(p_topic text)
returns uuid
language sql
immutable
set search_path = ''
as $$
  select case when p_topic like 'board:%' then private.try_uuid(substr(p_topic, 7)) end;
$$;
revoke all on function private.board_id_from_topic(text) from public;
grant execute on function private.board_id_from_topic(text) to authenticated, service_role;

create policy "board channel: members receive" on realtime.messages
  for select to authenticated
  using (
    realtime.messages.extension in ('broadcast', 'presence')
    and private.is_board_member(private.board_id_from_topic((select realtime.topic())))
  );

create policy "board channel: members send" on realtime.messages
  for insert to authenticated
  with check (
    realtime.messages.extension in ('broadcast', 'presence')
    and private.is_board_member(private.board_id_from_topic((select realtime.topic())))
  );

-------------------------------------------------------------------------------
-- Files: photos and page snapshots in one private bucket, under "<board id>/...".
-- Members read and add. Nobody edits or removes through the API; clean-up is a server job.
-------------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('board-files', 'board-files', false, 10485760, array['image/png', 'image/jpeg', 'image/webp'])
on conflict (id) do nothing;

create policy "board files: members read" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'board-files'
    and private.is_board_member(private.try_uuid((storage.foldername(name))[1]))
  );

create policy "board files: members add" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'board-files'
    and private.is_board_member(private.try_uuid((storage.foldername(name))[1]))
  );

-------------------------------------------------------------------------------
-- feature_flags: switches the app reads, also before sign-in (for example "apple_sign_in").
-- Never put a secret here: everyone can read it.
-------------------------------------------------------------------------------
create table public.feature_flags (
  key text primary key check (key ~ '^[a-z0-9_]{1,40}$'),
  enabled boolean not null default false,
  note text check (char_length(note) <= 200)
);

insert into public.feature_flags (key, enabled, note) values
  ('apple_sign_in', false, 'Turn on after the paid Apple account (Gate B, Phase 7).'),
  ('google_sign_in', false, 'Turn on after the Google OAuth clients exist on the hosted project.');

revoke all on public.feature_flags from anon, authenticated;
grant select on public.feature_flags to anon, authenticated;
alter table public.feature_flags enable row level security;
create policy "feature_flags: everyone reads" on public.feature_flags
  for select to anon, authenticated using (true);
