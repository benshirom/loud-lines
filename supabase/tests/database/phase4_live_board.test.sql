-- Database checks for the Phase 4 live board (decision 0011): line style, the undo rule (UNDO-1),
-- clear to history (CLEAR-1), snapshots, invites and the join limit, leave and remove, view-only boards (PLAN-2).
-- Run with: supabase test db --workdir . (local stack). Joins, clears and inserts at once are checked in evals/board1.mjs.

begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- A owns a couple board, B is the friend, C a stranger, D a third person, P a plan-3 owner, Q a plan-1 owner
-- who got a second board by a GUEST-2 move.
insert into auth.users (id, instance_id, aud, role, email, is_anonymous, raw_user_meta_data, created_at)
values
  ('00000000-0000-0000-0000-0000000000a4', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'a4@example.test', false, '{"name":"Ada"}', now()),
  ('00000000-0000-0000-0000-0000000000b4', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'b4@example.test', false, '{"name":"Bo"}', now()),
  ('00000000-0000-0000-0000-0000000000c4', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'c4@example.test', false, '{}', now()),
  ('00000000-0000-0000-0000-0000000000d4', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'd4@example.test', false, '{}', now()),
  ('00000000-0000-0000-0000-0000000000e4', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p4@example.test', false, '{}', now()),
  ('00000000-0000-0000-0000-0000000000f4', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'q4@example.test', false, '{}', now());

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

create temp table ids (name text primary key, id uuid) on commit drop;
create temp table txt (name text primary key, value text) on commit drop;
grant all on ids, txt to authenticated;

/** The id stored under a name. */
create function pg_temp.id(p_name text) returns uuid language sql as $$
  select id from ids where name = p_name;
$$;
grant execute on function pg_temp.id(text) to authenticated;

-------------------------------------------------------------------------------
-- Line style: the person sets their own, only to a known style.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a4');
update public.profiles set line_style = 'marker' where id = '00000000-0000-0000-0000-0000000000a4';
select is((select line_style from public.profiles where id = '00000000-0000-0000-0000-0000000000a4'), 'marker',
  'a person saves their line style');
select throws_ok($$ update public.profiles set line_style = 'crayon' where id = '00000000-0000-0000-0000-0000000000a4' $$,
  '23514', null, 'an unknown line style is refused');

-------------------------------------------------------------------------------
-- Invites: make, join, already member, full board, wrong code, revoke.
-------------------------------------------------------------------------------
insert into ids values ('board', public.create_board('Ours', 'couple'));
insert into ids select 'page1', id from public.pages where board_id = pg_temp.id('board');
insert into txt select 'code', code from public.create_invite(pg_temp.id('board'));
select matches((select value from txt where name = 'code'), '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{8}$',
  'an invite code has 8 letters without look-alikes');

select pg_temp.act_as('00000000-0000-0000-0000-0000000000c4');
select throws_ok($$ select public.create_invite(pg_temp.id('board')) $$, '42501', 'not_member',
  'a stranger cannot make an invite');
select throws_ok($$ select * from public.invites $$, '42501', null, 'invites cannot be read directly');

select pg_temp.act_as('00000000-0000-0000-0000-0000000000b4');
select is(public.join_board((select value from txt where name = 'code')) ->> 'status', 'joined', 'the friend joins with the code');
select is(public.join_board(lower((select value from txt where name = 'code'))) ->> 'status', 'already_member',
  'joining twice changes nothing (code is not case sensitive)');
select is(public.revoke_invite((select value from txt where name = 'code')), false,
  'a member who did not make the invite and is not the owner cannot revoke it');

select pg_temp.act_as('00000000-0000-0000-0000-0000000000d4');
select is(public.join_board((select value from txt where name = 'code')) ->> 'status', 'board_full',
  'a third person cannot join a couple board');
select is(public.join_board('ZZZZZZZZ') ->> 'status', 'bad_code', 'a wrong code joins nothing');

select pg_temp.act_as('00000000-0000-0000-0000-0000000000a4');
select is(public.revoke_invite((select value from txt where name = 'code')), true, 'the owner revokes the invite');
select pg_temp.act_as_owner();
delete from public.board_members where board_id = pg_temp.id('board') and user_id = '00000000-0000-0000-0000-0000000000b4';
select pg_temp.act_as('00000000-0000-0000-0000-0000000000b4');
select is(public.join_board((select value from txt where name = 'code')) ->> 'status', 'bad_code',
  'a revoked code joins nothing');
select pg_temp.act_as_owner();
update public.invites set revoked_at = null, expires_at = now() - interval '1 minute'
where code = (select value from txt where name = 'code');
select pg_temp.act_as('00000000-0000-0000-0000-0000000000b4');
select is(public.join_board((select value from txt where name = 'code')) ->> 'status', 'bad_code',
  'an expired code joins nothing');

-- Join limit: 10 tries per user per 10 minutes, wrong tries count, then even a good code is refused.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a4');
insert into txt select 'code2', code from public.create_invite(pg_temp.id('board'));
select pg_temp.act_as('00000000-0000-0000-0000-0000000000c4');
select public.join_board('WRONG' || n) from generate_series(1, 10) n;
select is(public.join_board((select value from txt where name = 'code2')) ->> 'status', 'too_many_tries',
  'after 10 tries in 10 minutes even a good code is refused');
select pg_temp.act_as_owner();
select is((select count(*)::int from public.board_members where board_id = pg_temp.id('board')), 1,
  'the limited stranger did not join');

select pg_temp.act_as('00000000-0000-0000-0000-0000000000b4');
select is(public.join_board((select value from txt where name = 'code2')) ->> 'status', 'joined', 'the friend joins again');

-------------------------------------------------------------------------------
-- UNDO-1 on the server: an undo must target your own operation on the same page.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a4');
insert into ids values ('a_line', gen_random_uuid());
insert into public.operations (id, board_id, page_id, kind, payload)
values (pg_temp.id('a_line'), pg_temp.id('board'), pg_temp.id('page1'), 'stroke', '{"points":[[0.1,0.1,0]]}');

select pg_temp.act_as('00000000-0000-0000-0000-0000000000b4');
insert into ids values ('b_line', gen_random_uuid());
insert into public.operations (id, board_id, page_id, kind, payload)
values (pg_temp.id('b_line'), pg_temp.id('board'), pg_temp.id('page1'), 'stroke', '{"points":[[0.2,0.2,0]]}');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'undo',
          jsonb_build_object('target', pg_temp.id('a_line'))) $$,
  'P0001', 'undo_not_own', 'the friend cannot undo my line');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'undo', '{"target":"not a uuid"}') $$,
  'P0001', 'undo_not_own', 'an undo with no real target is refused');
select lives_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'undo',
          jsonb_build_object('target', pg_temp.id('b_line'))) $$,
  'the friend undoes their own line');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'undo',
          jsonb_build_object('target', (select id from public.operations where kind = 'undo' limit 1))) $$,
  'P0001', 'undo_not_own', 'an undo of an undo is refused');
select is((select array_agg(page_seq order by seq) from public.operations where page_id = pg_temp.id('page1')),
  array[1, 2, 3]::bigint[], 'operations on a page are numbered 1, 2, 3 in order');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, page_seq)
  values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'stroke', 99) $$,
  '42501', null, 'the app cannot set page_seq');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind)
  values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'clear') $$,
  'P0001', 'clear_through_function', 'clear is not an operation the app inserts');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'photo', '{"path":"other-board/x.png"}') $$,
  'P0001', 'photo_outside_board', 'a photo must be in its own board''s folder');

-------------------------------------------------------------------------------
-- Snapshots: newer only, not past the newest operation, the two newest kept, members only.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a4');
insert into txt select 'max_seq', max(page_seq)::text from public.operations where page_id = pg_temp.id('page1');
select is(public.save_snapshot(pg_temp.id('page1'), 1, '[]'), true,
  'a member saves a snapshot');
select is(public.save_snapshot(pg_temp.id('page1'), 1, '[]'), false,
  'a snapshot that is not newer is not kept');
select is(public.save_snapshot(pg_temp.id('page1'), (select value from txt where name = 'max_seq')::bigint + 5, '[]'), false,
  'a snapshot past the newest operation is not kept');
select throws_ok($$ select public.save_snapshot(pg_temp.id('page1'), 1, '{}') $$, '22023', 'snapshot_not_a_list',
  'a snapshot must be a list of items');
select is(public.save_snapshot(pg_temp.id('page1'), (select value from txt where name = 'max_seq')::bigint, '[{"id":"x"}]'), true,
  'a newer snapshot is kept');
select throws_ok($$ insert into public.page_snapshots (page_id, board_id, upto_seq, items)
  values (pg_temp.id('page1'), pg_temp.id('board'), 999, '[]') $$, '42501', null, 'snapshots cannot be inserted directly');

-- A third snapshot drops the oldest.
insert into public.operations (id, board_id, page_id, kind, payload)
values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'stroke', '{"points":[[0.3,0.3,0]]}');
select is(public.save_snapshot(pg_temp.id('page1'),
  (select max(page_seq) from public.operations where page_id = pg_temp.id('page1')), '[]'), true, 'a third snapshot is kept');
select is((select count(*)::int from public.page_snapshots where page_id = pg_temp.id('page1')), 2,
  'only the two newest snapshots stay');

-- No undo across a snapshot (decision 0011): a device that opened from the snapshot could not follow it.
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'undo',
          jsonb_build_object('target', pg_temp.id('a_line'))) $$,
  'P0001', 'undo_too_old', 'an operation a snapshot holds cannot be undone');
insert into ids values ('a_late', gen_random_uuid());
insert into public.operations (id, board_id, page_id, kind, payload)
values (pg_temp.id('a_late'), pg_temp.id('board'), pg_temp.id('page1'), 'stroke', '{"points":[[0.4,0.4,0]]}');
insert into txt select 'late_seq', page_seq::text from public.operations where id = pg_temp.id('a_late');
select lives_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'undo',
          jsonb_build_object('target', pg_temp.id('a_late'))) $$,
  'an operation after the newest snapshot can still be undone');
select is(public.save_snapshot(pg_temp.id('page1'), (select value from txt where name = 'late_seq')::bigint, '[]'), false,
  'a snapshot is not kept when a later undo takes back an operation it would hold');
select is(public.save_snapshot(pg_temp.id('page1'),
  (select max(page_seq) from public.operations where page_id = pg_temp.id('page1')), '[]'), true,
  'a snapshot that includes the undo too is kept');

select pg_temp.act_as('00000000-0000-0000-0000-0000000000c4');
select is((select count(*)::int from public.page_snapshots), 0, 'a stranger sees no snapshot');
select throws_ok($$ select public.save_snapshot(pg_temp.id('page1'), 1, '[]') $$, '42501', 'not_member',
  'a stranger cannot save a snapshot');

-------------------------------------------------------------------------------
-- CLEAR-1 on the server: clear opens a new page, the old one stays readable and closed.
-------------------------------------------------------------------------------
select throws_ok($$ select public.clear_page(pg_temp.id('board'), pg_temp.id('page1')) $$, '42501', 'not_member',
  'a stranger cannot clear the board');

select pg_temp.act_as('00000000-0000-0000-0000-0000000000b4');
insert into ids values ('page2', public.clear_page(pg_temp.id('board'), pg_temp.id('page1')));
select isnt(pg_temp.id('page2'), pg_temp.id('page1'), 'clear opens a new page');
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a4');
select is(public.clear_page(pg_temp.id('board'), pg_temp.id('page1')), pg_temp.id('page2'),
  'a second clear of the same page keeps the new page (two clears make one page)');
select is((select count(*)::int from public.pages where board_id = pg_temp.id('board')), 2, 'still two pages');
select isnt((select cleared_at from public.pages where id = pg_temp.id('page1')), null, 'the old page is closed');
select ok((select count(*) from public.operations where page_id = pg_temp.id('page1')) >= 3,
  'the old page''s lines can still be read');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'stroke', '{}') $$,
  'P0001', 'page_closed', 'nothing can be added to a cleared page');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page2'), 'undo',
          jsonb_build_object('target', pg_temp.id('a_line'))) $$,
  'P0001', 'undo_not_own', 'an undo cannot reach a line on a cleared page');

-------------------------------------------------------------------------------
-- Remove and leave: lines stay; an owner who leaves hands the board over; the last one deletes it.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000000b4');
insert into txt select 'b_code', code from public.create_invite(pg_temp.id('board'));
select throws_ok($$ select public.remove_member(pg_temp.id('board'), '00000000-0000-0000-0000-0000000000a4') $$,
  '42501', 'not_owner', 'a member cannot remove the owner');
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a4');
select is(public.remove_member(pg_temp.id('board'), '00000000-0000-0000-0000-0000000000b4'), true,
  'the owner removes a member');
select is((select count(*)::int from public.operations where id = pg_temp.id('b_line')), 1,
  'the removed member''s line stays on the board');
select pg_temp.act_as('00000000-0000-0000-0000-0000000000b4');
select is((select count(*)::int from public.boards where id = pg_temp.id('board')), 0,
  'a removed member no longer sees the board');

-- A removed member cannot come back with a code they made or one they saw (reviewer, Critical).
select pg_temp.act_as('00000000-0000-0000-0000-0000000000b4');
select is(public.join_board((select value from txt where name = 'b_code')) ->> 'status', 'bad_code',
  'a removed member cannot rejoin with the invite they made');
select is(public.join_board((select value from txt where name = 'code2')) ->> 'status', 'bad_code',
  'a removed member cannot rejoin with the owner''s old invite');

-- Only a new invite brings them back.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a4');
insert into txt select 'code3', code from public.create_invite(pg_temp.id('board'));
select pg_temp.act_as('00000000-0000-0000-0000-0000000000b4');
select is(public.join_board((select value from txt where name = 'code3')) ->> 'status', 'joined',
  'a new invite brings the friend back');
insert into txt select 'b_code2', code from public.create_invite(pg_temp.id('board'));
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a4');
select public.leave_board(pg_temp.id('board'));
select pg_temp.act_as_owner();
select is((select owner_id from public.boards where id = pg_temp.id('board')), '00000000-0000-0000-0000-0000000000b4'::uuid,
  'an owner who leaves hands the board to the other member');
select is((select role from public.board_members where board_id = pg_temp.id('board')
           and user_id = '00000000-0000-0000-0000-0000000000b4'), 'owner', 'the heir gets the owner role');
select pg_temp.act_as_owner();
select is((select count(*)::int from public.invites where code = (select value from txt where name = 'code3') and revoked_at is not null), 1,
  'invites made by a member who leaves stop working');
select is((select count(*)::int from public.invites where code = (select value from txt where name = 'b_code2') and revoked_at is null), 1,
  'invites made by others keep working when someone leaves');
select pg_temp.act_as('00000000-0000-0000-0000-0000000000b4');
select public.leave_board(pg_temp.id('board'));
select pg_temp.act_as_owner();
select is((select count(*)::int from public.boards where id = pg_temp.id('board')), 0,
  'the last member leaving deletes the board');

-------------------------------------------------------------------------------
-- PLAN-2: after a downgrade, boards the plan does not cover are view-only; nothing is deleted.
-------------------------------------------------------------------------------
insert into public.plan_assignments (user_id, plan_id) values ('00000000-0000-0000-0000-0000000000e4', 3);
select pg_temp.act_as('00000000-0000-0000-0000-0000000000e4');
insert into ids values ('open1', public.create_board('Open one', 'open'));
insert into ids values ('open2', public.create_board('Open two', 'open'));
insert into ids select 'open1_page', id from public.pages where board_id = pg_temp.id('open1');
insert into public.operations (id, board_id, page_id, kind, payload)
values (gen_random_uuid(), pg_temp.id('open1'), pg_temp.id('open1_page'), 'stroke', '{}');
select ok(public.can_write_board(pg_temp.id('open1')), 'on plan 3 an open board is writable');

select pg_temp.act_as_owner();
update public.plan_assignments set plan_id = 2 where user_id = '00000000-0000-0000-0000-0000000000e4';
select pg_temp.act_as('00000000-0000-0000-0000-0000000000e4');
select is(public.can_write_board(pg_temp.id('open1')), false, 'after a downgrade to plan 2 the open board is view-only');
select is((select count(*)::int from public.boards), 2, 'after a downgrade every board is still there');
select is((select count(*)::int from public.operations where board_id = pg_temp.id('open1')), 1,
  'after a downgrade every line is still readable');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), pg_temp.id('open1'), pg_temp.id('open1_page'), 'stroke', '{}') $$,
  '42501', null, 'nothing can be drawn on a view-only board');
select throws_ok($$ select public.clear_page(pg_temp.id('open1'), pg_temp.id('open1_page')) $$,
  'P0001', 'board_view_only', 'a view-only board cannot be cleared');
select throws_ok($$ select public.create_invite(pg_temp.id('open1')) $$,
  'P0001', 'board_view_only', 'no invites for a view-only board');
select throws_ok($$ select public.save_snapshot(pg_temp.id('open1_page'), 1, '[]') $$,
  'P0001', 'board_view_only', 'no snapshots for a view-only board');
select throws_ok($$ insert into storage.objects (bucket_id, name, owner_id)
  values ('board-files', pg_temp.id('open1')::text || '/photo.png', '00000000-0000-0000-0000-0000000000e4') $$,
  '42501', null, 'no files for a view-only board');

select pg_temp.act_as_owner();
update public.plan_assignments set plan_id = 3 where user_id = '00000000-0000-0000-0000-0000000000e4';
select pg_temp.act_as('00000000-0000-0000-0000-0000000000e4');
select ok(public.can_write_board(pg_temp.id('open1')), 'moving back up makes the board writable again');
select lives_ok($$ insert into storage.objects (bucket_id, name, owner_id)
  values ('board-files', pg_temp.id('open1')::text || '/photo.png', '00000000-0000-0000-0000-0000000000e4') $$,
  'a member adds a file to a writable board');

-- A plan-1 owner with two couple boards (the second arrived by a GUEST-2 move). docs/PLAN.md section 2:
-- the owner chooses which board stays editable; the default is the most recently used one.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000f4');
insert into ids values ('q_old', public.create_board('Mine', 'couple'));
insert into ids select 'q_old_page', id from public.pages where board_id = pg_temp.id('q_old');
select pg_temp.act_as_owner();
-- Made two days ago and never drawn on.
update public.boards set created_at = now() - interval '2 days' where id = pg_temp.id('q_old');
insert into public.boards (id, owner_id, kind, name, member_limit, created_at)
values (gen_random_uuid(), '00000000-0000-0000-0000-0000000000f4', 'couple', 'Moved', 2, now() - interval '3 days')
returning id as q_new \gset
insert into ids values ('q_new', :'q_new');
insert into public.board_members (board_id, user_id, role) values (pg_temp.id('q_new'), '00000000-0000-0000-0000-0000000000f4', 'owner');
insert into public.pages (board_id, number) values (pg_temp.id('q_new'), 1);
update public.pages set last_op_at = now() - interval '1 hour' where board_id = pg_temp.id('q_new');
select pg_temp.act_as('00000000-0000-0000-0000-0000000000f4');
select ok(public.can_write_board(pg_temp.id('q_new')), 'the most recently used board stays editable');
select is(public.can_write_board(pg_temp.id('q_old')), false, 'the other board is view-only');
select public.pick_editable_board(pg_temp.id('q_old'));
select ok(public.can_write_board(pg_temp.id('q_old')), 'the owner picks the board that stays editable');
select is(public.can_write_board(pg_temp.id('q_new')), false, 'then the other one is view-only');
select pg_temp.act_as('00000000-0000-0000-0000-0000000000c4');
select is(public.can_write_board(pg_temp.id('q_old')), false, 'a stranger can write no board');
select throws_ok($$ select public.pick_editable_board(pg_temp.id('q_old')) $$, '42501', 'not_owner',
  'only the owner picks the editable board');

-- An upgrade to a plan without couple boards keeps a couple board editable (it fits an open slot).
select pg_temp.act_as_owner();
insert into public.plan_assignments (user_id, plan_id) values ('00000000-0000-0000-0000-0000000000f4', 3);
select pg_temp.act_as('00000000-0000-0000-0000-0000000000f4');
select ok(public.can_write_board(pg_temp.id('q_old')) and public.can_write_board(pg_temp.id('q_new')),
  'after an upgrade to plan 3 both couple boards are editable');

-- The total cap counts too: a test plan with room for 3 couple boards but a cap of 2.
select pg_temp.act_as_owner();
insert into public.plans (id, name, max_boards_total) values (9, 'test_cap', 2);
insert into public.plan_board_kinds (plan_id, kind, max_boards, max_members) values (9, 'couple', 3, 2);
insert into public.boards (owner_id, kind, name, member_limit) values ('00000000-0000-0000-0000-0000000000f4', 'couple', 'Third', 2);
update public.plan_assignments set plan_id = 9 where user_id = '00000000-0000-0000-0000-0000000000f4';
select is((select count(*)::int from private.writable_boards('00000000-0000-0000-0000-0000000000f4')), 2,
  'the total cap limits editable boards even when the kind has room');

-- Reviewer fixes: history snapshots, resent ids, answers to strangers.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a4');
insert into ids values ('board_r', public.create_board('Again', 'couple'));
insert into ids select 'r_page1', id from public.pages where board_id = pg_temp.id('board_r');
insert into ids values ('r_line', gen_random_uuid());
insert into public.operations (id, board_id, page_id, kind, payload)
values (pg_temp.id('r_line'), pg_temp.id('board_r'), pg_temp.id('r_page1'), 'stroke', '{}');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (pg_temp.id('r_line'), pg_temp.id('board_r'), pg_temp.id('r_page1'), 'stroke', '{}')
  on conflict do nothing $$, '23505', null, 'a resent id is refused even with on conflict do nothing');
insert into public.operations (id, board_id, page_id, kind, payload)
values (gen_random_uuid(), pg_temp.id('board_r'), pg_temp.id('r_page1'), 'stroke', '{}');
select is((select array_agg(page_seq order by page_seq) from public.operations where page_id = pg_temp.id('r_page1')),
  array[1, 2]::bigint[], 'a resent id (even with on conflict do nothing) leaves no hole in page_seq');
select public.clear_page(pg_temp.id('board_r'), pg_temp.id('r_page1'));
select throws_ok($$ select public.save_snapshot(pg_temp.id('r_page1'), 2, '[{"forged":true}]') $$,
  'P0001', 'page_closed', 'no snapshot can be written for a cleared page (history never changes)');
select pg_temp.act_as('00000000-0000-0000-0000-0000000000c4');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), pg_temp.id('board_r'), pg_temp.id('r_page1'), 'stroke', '{}') $$,
  '42501', 'not_member', 'a stranger hears only "not a member", not whether the page is closed');
select throws_ok($$ insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), pg_temp.id('board_r'), pg_temp.id('r_page1'), 'undo',
          jsonb_build_object('target', pg_temp.id('r_line'))) $$,
  '42501', 'not_member', 'a stranger cannot learn who wrote an operation through undo');

select * from finish();
rollback;
