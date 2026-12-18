-- Database checks for the Phase 3 foundation: RLS on every table, ACCESS-1 on tables, plan and
-- member limits (PLAN-1, one request at a time), account deletion, export and GUEST-2 moves.
-- Run with: supabase test db --workdir . (local stack). Concurrency is checked in evals/plan1.mjs.

begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- Test users: A owns boards, B is a friend, C is a stranger, G is a guest, H is an account for G.
insert into auth.users (id, instance_id, aud, role, email, is_anonymous, raw_user_meta_data, created_at)
values
  ('00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'a@example.test', false, '{"name":"Ada"}', now() - interval '3 days'),
  ('00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'b@example.test', false, '{"name":"Bo"}', now()),
  ('00000000-0000-0000-0000-00000000000c', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'c@example.test', false, '{}', now()),
  ('00000000-0000-0000-0000-00000000000d', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'd@example.test', false, '{"name":"Di"}', now()),
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', null, true, '{"name":"Guest Gil"}', now()),
  ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'h@example.test', false, '{"name":"Hen"}', now()),
  ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', null, true, '{}', now() - interval '40 days'),
  -- For the clean-up: an old account, an old guest on a board, an old guest who still uses the app.
  ('00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'old@example.test', false, '{}', now() - interval '40 days'),
  ('00000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', null, true, '{}', now() - interval '40 days'),
  ('00000000-0000-0000-0000-000000000006', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', null, true, '{}', now() - interval '40 days'),
  -- More guests for GUEST-2 cases, and a plan-3 owner for the heir order.
  ('00000000-0000-0000-0000-000000000007', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', null, true, '{}', now()),
  ('00000000-0000-0000-0000-000000000008', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', null, true, '{}', now()),
  ('00000000-0000-0000-0000-000000000009', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p3@example.test', false, '{}', now());
-- A token refresh moves updated_at (not last_sign_in_at): guest 6 opened the app today.
update auth.users set updated_at = now() where id = '00000000-0000-0000-0000-000000000006';
update auth.users set updated_at = created_at
where id in ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000005');

/** Acts as the given user for the following statements (like a request with their token). */
create function pg_temp.act_as(p_user uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  set local role authenticated;
$$;

/** Goes back to the database owner, outside RLS. */
create function pg_temp.act_as_owner() returns void language sql as $$
  reset role;
  select set_config('request.jwt.claims', '', true);
$$;

-------------------------------------------------------------------------------
-- RLS on every table in public (CLAUDE.md rule).
-------------------------------------------------------------------------------
select is(
  (select count(*)::int from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity),
  0, 'every table in public has RLS on');

select is(
  (select display_name from public.profiles where id = '00000000-0000-0000-0000-000000000001'),
  'Guest Gil', 'a new user gets a profile with the name from sign-up');
select is(
  (select display_name from public.profiles where id = '00000000-0000-0000-0000-00000000000c'),
  'Guest', 'a user with no name gets the default name');

-------------------------------------------------------------------------------
-- Plan 1: one couple board with 2 people.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-00000000000a');
create temp table ids (name text primary key, id uuid) on commit drop;
grant all on ids to authenticated;
insert into ids values ('board_a', public.create_board('Our board', 'couple'));
select isnt((select id from ids where name = 'board_a'), null, 'plan 1 user creates a couple board');
select is((select count(*)::int from public.pages where board_id = (select id from ids where name = 'board_a')), 1,
  'a new board has one live page');
select throws_ok($$ select public.create_board('Second', 'couple') $$, 'P0001', 'plan_limit_kind',
  'plan 1 user cannot create a second couple board');
select throws_ok($$ select public.create_board('Group', 'group') $$, 'P0001', 'plan_kind_not_allowed',
  'plan 1 user cannot create a group board');

-- Direct writes are refused: no insert grant on boards, members or pages.
select throws_ok($$ insert into public.boards (owner_id, kind, name, member_limit)
  values ('00000000-0000-0000-0000-00000000000a', 'open', 'x', 50) $$, '42501', null,
  'a board cannot be inserted directly');
select throws_ok($$ insert into public.board_members (board_id, user_id)
  values ((select id from ids where name = 'board_a'), '00000000-0000-0000-0000-00000000000c') $$, '42501', null,
  'a member cannot be added directly');
select throws_ok($$ update public.boards set member_limit = 50 $$, '42501', null,
  'member_limit cannot be changed from the app');
select throws_ok($$ insert into public.plan_assignments (user_id, plan_id)
  values ('00000000-0000-0000-0000-00000000000a', 3) $$, '42501', null,
  'a user cannot give themself a plan');

-- Owner draws on the live page.
insert into public.operations (id, board_id, page_id, kind, payload)
select gen_random_uuid(), p.board_id, p.id, 'stroke', '{"points":[1,2]}'
from public.pages p where p.board_id = (select id from ids where name = 'board_a');
select is((select count(*)::int from public.operations), 1, 'a member adds an operation');
select throws_ok($$ update public.operations set kind = 'erase' $$, '42501', null,
  'operations cannot be changed');
select throws_ok($$ delete from public.operations $$, '42501', null, 'operations cannot be deleted');
select throws_ok($$ insert into public.operations (id, board_id, page_id, author_id, kind)
  select gen_random_uuid(), p.board_id, p.id, '00000000-0000-0000-0000-00000000000b', 'stroke'
  from public.pages p where p.board_id = (select id from ids where name = 'board_a') $$, '42501', null,
  'a member cannot write an operation in another person''s name');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, created_at)
  select gen_random_uuid(), p.board_id, p.id, 'stroke', now() - interval '1 year'
  from public.pages p where p.board_id = (select id from ids where name = 'board_a') $$, '42501', null,
  'the app cannot set the time of an operation');

-------------------------------------------------------------------------------
-- Member limit (2 on a couple board), checked whoever inserts.
-------------------------------------------------------------------------------
select pg_temp.act_as_owner();
insert into public.board_members (board_id, user_id)
values ((select id from ids where name = 'board_a'), '00000000-0000-0000-0000-00000000000b');
select throws_ok($$ insert into public.board_members (board_id, user_id)
  values ((select id from ids where name = 'board_a'), '00000000-0000-0000-0000-00000000000d') $$, 'P0001', 'board_full',
  'a third person cannot join a couple board');

-------------------------------------------------------------------------------
-- ACCESS-1 on tables: the stranger sees and writes nothing; the friend sees the board.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-00000000000c');
select is((select count(*)::int from public.boards), 0, 'stranger sees no board');
select is((select count(*)::int from public.board_members), 0, 'stranger sees no membership');
select is((select count(*)::int from public.pages), 0, 'stranger sees no page');
select is((select count(*)::int from public.operations), 0, 'stranger sees no operation');
select is((select count(*)::int from public.profiles), 1, 'stranger sees only their own profile');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind)
  select gen_random_uuid(), (select id from ids where name = 'board_a'), (select id from ids where name = 'board_a'), 'stroke' $$,
  '42501', null, 'stranger cannot write to the board');
update public.boards set name = 'hacked';
select pg_temp.act_as_owner();
select is((select name from public.boards where id = (select id from ids where name = 'board_a')), 'Our board',
  'stranger cannot rename the board');

select pg_temp.act_as('00000000-0000-0000-0000-00000000000b');
select is((select count(*)::int from public.boards), 1, 'friend sees the shared board');
select is((select count(*)::int from public.operations), 1, 'friend sees the line');
select is((select count(*)::int from public.profiles), 2, 'friend sees own and the owner''s profile');
update public.boards set name = 'friend rename';
select pg_temp.act_as_owner();
select is((select name from public.boards where id = (select id from ids where name = 'board_a')), 'Our board',
  'only the owner renames the board');

-------------------------------------------------------------------------------
-- Plan 2 and 3 from the plans table (no release needed to change a limit).
-------------------------------------------------------------------------------
insert into public.plan_assignments (user_id, plan_id) values ('00000000-0000-0000-0000-00000000000d', 2);
select pg_temp.act_as('00000000-0000-0000-0000-00000000000d');
select isnt(public.create_board('Us', 'couple'), null, 'plan 2: couple board');
select isnt(public.create_board('Friends', 'group'), null, 'plan 2: group board');
select throws_ok($$ select public.create_board('More', 'group') $$, 'P0001', 'plan_limit_kind',
  'plan 2: no second group board');
select pg_temp.act_as_owner();
select is((select member_limit from public.boards where name = 'Friends'), 5, 'plan 2 group board holds 5');

-------------------------------------------------------------------------------
-- Feature flags: readable before sign-in, never writable from the app.
-------------------------------------------------------------------------------
set local role anon;
select is((select enabled from public.feature_flags where key = 'apple_sign_in'), false,
  'apple sign-in flag is readable and off');
select throws_ok($$ update public.feature_flags set enabled = true $$, '42501', null, 'flags cannot be changed');
select throws_ok($$ select public.create_board('x', 'couple') $$, '42501', null, 'anon cannot create a board');
reset role;

-------------------------------------------------------------------------------
-- Export: own data only.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-00000000000b');
select is(jsonb_array_length(public.export_my_data() -> 'boards'), 1, 'export lists the friend''s board');
select is(jsonb_array_length(public.export_my_data() -> 'my_operations'), 0,
  'export does not include other people''s operations');
select is(public.export_my_data() -> 'account' ->> 'email', 'b@example.test', 'export has the account');

-------------------------------------------------------------------------------
-- GUEST-2: the guest moves their board to an existing account in one step.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-000000000001');
insert into ids values ('board_g', public.create_board('Guest board', 'couple'));
insert into public.operations (id, board_id, page_id, kind)
select gen_random_uuid(), p.board_id, p.id, 'stroke' from public.pages p where p.board_id = (select id from ids where name = 'board_g');
insert into ids values ('token', null);
create temp table tokens (t text) on commit drop;
grant all on tokens to authenticated;
insert into tokens select public.start_guest_transfer();

select pg_temp.act_as('00000000-0000-0000-0000-00000000000c');
select throws_ok($$ select public.claim_guest_transfer('wrong') $$, 'P0001', 'transfer_code_invalid',
  'a wrong transfer code is refused');

select pg_temp.act_as('00000000-0000-0000-0000-000000000002');
select throws_ok($$ select public.start_guest_transfer() $$, 'P0001', 'only_guests',
  'an account cannot start a guest transfer');
select is(public.claim_guest_transfer((select t from tokens)), 1, 'the account claims the guest''s board');
select is((select owner_id from public.boards where id = (select id from ids where name = 'board_g')),
  '00000000-0000-0000-0000-000000000002'::uuid, 'the account now owns the guest''s board');
select is((select count(*)::int from public.operations where board_id = (select id from ids where name = 'board_g')
  and author_id = '00000000-0000-0000-0000-000000000002'), 1, 'the guest''s lines now belong to the account');
select throws_ok($$ select public.claim_guest_transfer((select t from tokens)) $$, 'P0001', 'transfer_code_invalid',
  'a transfer code works only once');
select pg_temp.act_as_owner();
select is((select count(*)::int from auth.users where id = '00000000-0000-0000-0000-000000000001'), 0,
  'the empty guest is removed after the move');

-- The account is already on the guest's board: one row stays, and the account becomes owner.
select pg_temp.act_as('00000000-0000-0000-0000-000000000007');
insert into ids values ('board_g7', public.create_board('Shared guest board', 'couple'));
select pg_temp.act_as_owner();
insert into public.board_members (board_id, user_id)
values ((select id from ids where name = 'board_g7'), '00000000-0000-0000-0000-00000000000d');
select pg_temp.act_as('00000000-0000-0000-0000-000000000007');
delete from tokens;
insert into tokens select public.start_guest_transfer();
select pg_temp.act_as('00000000-0000-0000-0000-00000000000d');
select is(public.claim_guest_transfer((select t from tokens)), 1, 'claim works when the account is already a member');
select pg_temp.act_as_owner();
select is((select count(*)::int from public.board_members where board_id = (select id from ids where name = 'board_g7')), 1,
  'the guest''s row is dropped, not doubled');
select is((select role from public.board_members where board_id = (select id from ids where name = 'board_g7')
  and user_id = '00000000-0000-0000-0000-00000000000d'), 'owner', 'the account keeps the stronger role (owner)');

-- An expired transfer code is refused, and the guest keeps the board.
select pg_temp.act_as('00000000-0000-0000-0000-000000000008');
insert into ids values ('board_g8', public.create_board('Late guest board', 'couple'));
delete from tokens;
insert into tokens select public.start_guest_transfer();
select pg_temp.act_as_owner();
update public.guest_transfers set expires_at = now() - interval '1 minute'
where guest_id = '00000000-0000-0000-0000-000000000008';
select pg_temp.act_as('00000000-0000-0000-0000-00000000000d');
select throws_ok($$ select public.claim_guest_transfer((select t from tokens)) $$, 'P0001', 'transfer_code_invalid',
  'an expired transfer code is refused');
select pg_temp.act_as_owner();
select is((select owner_id from public.boards where id = (select id from ids where name = 'board_g8')),
  '00000000-0000-0000-0000-000000000008'::uuid, 'after a refused claim the guest still owns the board');

-------------------------------------------------------------------------------
-- Account deletion: the board goes to the longest-standing member; a lone board is deleted.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-00000000000a');
select lives_ok($$ select public.delete_my_account() $$, 'the owner deletes their account');
select pg_temp.act_as_owner();
select is((select owner_id from public.boards where id = (select id from ids where name = 'board_a')),
  '00000000-0000-0000-0000-00000000000b'::uuid, 'the shared board now belongs to the friend');
select is((select count(*)::int from public.operations where board_id = (select id from ids where name = 'board_a')), 1,
  'the deleted user''s line stays on the shared board');
select is((select count(*)::int from public.profiles where id = '00000000-0000-0000-0000-00000000000a'), 0,
  'the deleted user''s profile is gone');

select pg_temp.act_as('00000000-0000-0000-0000-000000000002');
select lives_ok($$ select public.delete_my_account() $$, 'a lone owner deletes their account');
select pg_temp.act_as_owner();
select is((select count(*)::int from public.boards where id = (select id from ids where name = 'board_g')), 0,
  'a board with no other member is deleted with its owner');

-- With several members, the board goes to the one who joined first.
insert into public.plan_assignments (user_id, plan_id) values ('00000000-0000-0000-0000-000000000009', 3);
select pg_temp.act_as('00000000-0000-0000-0000-000000000009');
insert into ids values ('board_p3', public.create_board('Open board', 'open'));
select pg_temp.act_as_owner();
insert into public.board_members (board_id, user_id, joined_at) values
  ((select id from ids where name = 'board_p3'), '00000000-0000-0000-0000-00000000000b', now() + interval '1 hour'),
  ((select id from ids where name = 'board_p3'), '00000000-0000-0000-0000-00000000000c', now() + interval '2 hours'),
  ((select id from ids where name = 'board_p3'), '00000000-0000-0000-0000-00000000000d', now() + interval '30 minutes');
select pg_temp.act_as('00000000-0000-0000-0000-000000000009');
select lives_ok($$ select public.delete_my_account() $$, 'an owner with three members deletes their account');
select pg_temp.act_as_owner();
select is((select owner_id from public.boards where id = (select id from ids where name = 'board_p3')),
  '00000000-0000-0000-0000-00000000000d'::uuid, 'the longest-standing member becomes the owner');
select is((select count(*)::int from public.board_members where board_id = (select id from ids where name = 'board_p3')
  and role = 'owner'), 1, 'the board has exactly one owner');

-------------------------------------------------------------------------------
-- Abandoned guests: only the server cleans up, and only empty, old guests.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-00000000000b');
select throws_ok($$ select public.cleanup_abandoned_guests(30) $$, '42501', null, 'users cannot run the clean-up');
select pg_temp.act_as_owner();
-- Guest 5 is on a board (it joined one; guests cannot be pulled off by the clean-up).
insert into public.board_members (board_id, user_id)
values ((select id from ids where name = 'board_p3'), '00000000-0000-0000-0000-000000000005');
select is(public.cleanup_abandoned_guests(30), 1, 'one old empty guest is removed');
select is((select count(*)::int from auth.users where id = '00000000-0000-0000-0000-000000000003'), 0,
  'the old, empty, unseen guest is the one removed');
select is((select count(*)::int from auth.users where id in (
  '00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-000000000006')), 3,
  'an old account, an old guest on a board and a guest who used the app today all stay');
select is((select schedule from cron.job where jobname = 'cleanup-abandoned-guests'), '17 3 * * *',
  'the clean-up runs every night');

-------------------------------------------------------------------------------
-- No server function is open to anon except reading flags.
-------------------------------------------------------------------------------
select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname in ('public', 'private') and has_function_privilege('anon', p.oid, 'execute')),
  0, 'anon may execute no function in public or private');

select * from finish();
rollback;
