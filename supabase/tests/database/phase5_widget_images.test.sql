-- Database checks for the widget update path (Phase 5, decision 0015): devices, widget_boards, board_images,
-- set_board_image (newer only, throttle, refusals) and the push targets the Edge Function reads.
-- Run with: supabase test db --workdir . (local stack).

begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

insert into auth.users (id, instance_id, aud, role, email, is_anonymous, raw_user_meta_data, created_at)
values
  ('00000000-0000-0000-0000-0000000001a5', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'w-a@example.test', false, '{"name":"Ada"}', now()),
  ('00000000-0000-0000-0000-0000000001b5', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'w-b@example.test', false, '{"name":"Bo"}', now()),
  ('00000000-0000-0000-0000-0000000001c5', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'w-c@example.test', false, '{"name":"Cy"}', now());

/** Acts as the given user for the following statements (like a request with their token). */
create function pg_temp.act_as(p_user uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  set local role authenticated;
$$;

/** Back to the test owner (postgres), for setup that no user may do. */
create function pg_temp.act_as_owner() returns void language sql as $$
  reset role;
$$;

create temp table ids (name text primary key, id uuid) on commit drop;
grant all on ids to authenticated, service_role;
create temp table codes (code text) on commit drop;
grant all on codes to authenticated;
create function pg_temp.id(p_name text) returns uuid language sql as $$
  select id from ids where name = p_name;
$$;
grant execute on function pg_temp.id(text) to authenticated, service_role;

/** Puts a file in board-files as the owner (storage upload stands in for the app). */
create function pg_temp.file(p_name text) returns text language sql as $$
  insert into storage.objects (bucket_id, name) values ('board-files', p_name) returning name;
$$;

/** Turns the clock of the throttle back, as if the last push was p_seconds ago. */
create function pg_temp.push_was(p_board uuid, p_seconds int) returns void language sql as $$
  update public.board_images set pushed_at = now() - make_interval(secs => p_seconds) where board_id = p_board;
$$;

-- Ada makes a board, Bo joins; Cy is a stranger.
select pg_temp.act_as('00000000-0000-0000-0000-0000000001a5');
insert into ids values ('board', public.create_board('Ours', 'couple'));
insert into ids select 'page1', id from public.pages where board_id = pg_temp.id('board');
insert into codes select code from public.current_invite(pg_temp.id('board'));
select pg_temp.act_as('00000000-0000-0000-0000-0000000001b5');
select is(public.join_board((select code from codes)) ->> 'status', 'joined', 'setup: Bo joins');

-------------------------------------------------------------------------------
-- devices
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000001b5');
insert into ids values ('bo_phone', public.register_device('bo-token-aaaaaaaaaaaaaaaaaaaa', 'android'));
select is(public.register_device('bo-token-aaaaaaaaaaaaaaaaaaaa', 'android'), pg_temp.id('bo_phone'),
  'the same token gives the same device');
select is((select count(*)::int from public.devices), 1, 'Bo sees his own device');
select throws_ok($$ select public.register_device('bo-token-aaaaaaaaaaaaaaaaaaaa', 'windows') $$,
  '22023', 'bad_platform', 'only android and ios');
select throws_ok($$ insert into public.devices (user_id, token, platform)
  values ('00000000-0000-0000-0000-0000000001b5', 'direct-token-aaaaaaaaaaaaaa', 'android') $$,
  '42501', null, 'devices are written only through register_device');

select pg_temp.act_as('00000000-0000-0000-0000-0000000001a5');
insert into ids values ('ada_phone', public.register_device('ada-token-aaaaaaaaaaaaaaaaaaa', 'android'));
select is((select count(*)::int from public.devices), 1, 'Ada never sees Bo''s device or token');

-------------------------------------------------------------------------------
-- widget_boards
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000001b5');
select is(public.set_widget_boards(pg_temp.id('bo_phone'), array[pg_temp.id('board'), gen_random_uuid()]), 1,
  'a board I am not a member of is dropped from my widget list');
select is((select count(*)::int from public.widget_boards), 1, 'Bo sees his widget board');
select throws_ok($$ select public.set_widget_boards(pg_temp.id('ada_phone'), array[pg_temp.id('board')]) $$,
  '42501', 'not_my_device', 'nobody sets widgets for someone else''s device');

select pg_temp.act_as('00000000-0000-0000-0000-0000000001a5');
select is(public.set_widget_boards(pg_temp.id('ada_phone'), array[pg_temp.id('board')]), 1, 'Ada has a widget too');

-------------------------------------------------------------------------------
-- set_board_image: refusals
-------------------------------------------------------------------------------
select pg_temp.act_as_owner();
select pg_temp.file(pg_temp.id('board')::text || '/widget/1-0.png');
select pg_temp.file(pg_temp.id('board')::text || '/photo-1.png');

select pg_temp.act_as('00000000-0000-0000-0000-0000000001c5');
select throws_ok($$ select public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 0,
  pg_temp.id('board')::text || '/widget/1-0.png') $$, '42501', 'not_member', 'a stranger cannot set the image');

select pg_temp.act_as('00000000-0000-0000-0000-0000000001a5');
select throws_ok($$ select public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 0,
  pg_temp.id('board')::text || '/photo-1.png') $$, '22023', 'bad_path', 'only files in the widget folder');
select throws_ok($$ select public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 0,
  pg_temp.id('board')::text || '/widget/1-9.png') $$, '22023', 'bad_path', 'only a file that was uploaded');
select throws_ok($$ select public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 0,
  gen_random_uuid()::text || '/widget/1-0.png') $$, '22023', 'bad_path', 'never another board''s folder');
select throws_ok($$ select public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 5,
  pg_temp.id('board')::text || '/widget/1-0.png') $$, '22023', 'seq_ahead', 'not past the page''s newest operation');
select throws_ok($$ select public.set_board_image(pg_temp.id('board'), gen_random_uuid(), 0,
  pg_temp.id('board')::text || '/widget/1-0.png') $$, 'P0001', 'page_closed', 'only the live page');
select throws_ok($$ insert into public.board_images (board_id, page_id, page_number, page_seq, path)
  values (pg_temp.id('board'), pg_temp.id('page1'), 1, 0, 'x') $$, '42501', null,
  'board_images are written only through set_board_image');

-------------------------------------------------------------------------------
-- set_board_image: newer only and the throttle
-------------------------------------------------------------------------------
select is(public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 0,
  pg_temp.id('board')::text || '/widget/1-0.png'),
  '{"status": "kept", "push": true, "retry_after": null}'::jsonb, 'the first image is kept and pushed');
select is(public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 0,
  pg_temp.id('board')::text || '/widget/1-0.png'),
  '{"status": "same", "push": false, "retry_after": null}'::jsonb, 'the same image again: nothing to push');

-- Two lines, then a newer image inside the 15 s window.
insert into public.operations (id, board_id, page_id, kind, payload)
values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'stroke', '{}'),
       (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page1'), 'stroke', '{}');
select pg_temp.act_as_owner();
select pg_temp.file(pg_temp.id('board')::text || '/widget/1-1.png');
select pg_temp.file(pg_temp.id('board')::text || '/widget/1-2.png');
select pg_temp.act_as('00000000-0000-0000-0000-0000000001a5');
select throws_ok($$ select public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 2,
  pg_temp.id('board')::text || '/widget/1-1.png') $$, '22023', 'bad_path',
  'the file name must be this image''s own page number and seq');
select is(public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 2,
  pg_temp.id('board')::text || '/widget/1-2.png') - 'retry_after',
  '{"status": "kept", "push": false}'::jsonb, 'a newer image inside 15 s is kept but not pushed yet');
select ok((public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 2,
  pg_temp.id('board')::text || '/widget/1-2.png') ->> 'retry_after')::int between 1 and 15,
  'it says when to try again');

select pg_temp.act_as('00000000-0000-0000-0000-0000000001b5');
select is(public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 1,
  pg_temp.id('board')::text || '/widget/1-1.png'),
  '{"status": "older", "push": false, "retry_after": null}'::jsonb, 'an older image never replaces a newer one');
select is((select page_seq from public.board_images where board_id = pg_temp.id('board')), 2::bigint,
  'members read the newest image: still seq 2');

select pg_temp.act_as_owner();
select pg_temp.push_was(pg_temp.id('board'), 16);
select pg_temp.act_as('00000000-0000-0000-0000-0000000001a5');
select is(public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 2,
  pg_temp.id('board')::text || '/widget/1-2.png'),
  '{"status": "same", "push": true, "retry_after": null}'::jsonb, 'the retry after the window pushes the last image');

-- A clear: the empty new page (seq 0) is newer than anything on page 1.
insert into ids values ('page2', public.clear_page(pg_temp.id('board'), pg_temp.id('page1')));
select pg_temp.act_as_owner();
select pg_temp.file(pg_temp.id('board')::text || '/widget/2-0.png');
select pg_temp.push_was(pg_temp.id('board'), 16);
select pg_temp.act_as('00000000-0000-0000-0000-0000000001b5');
select is(public.set_board_image(pg_temp.id('board'), pg_temp.id('page2'), 0,
  pg_temp.id('board')::text || '/widget/2-0.png') ->> 'status', 'kept', 'after a clear the empty page is newer');
select throws_ok($$ select public.set_board_image(pg_temp.id('board'), pg_temp.id('page1'), 2,
  pg_temp.id('board')::text || '/widget/1-2.png') $$, 'P0001', 'page_closed', 'a cleared page cannot come back');

-------------------------------------------------------------------------------
-- Push targets (service role only)
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000001a5');
select throws_ok($$ select * from public.widget_push_targets(pg_temp.id('board'), null) $$,
  '42501', null, 'a user cannot read push tokens');

select pg_temp.act_as_owner();
set local role service_role;
select is((select array_agg(device_id order by device_id) from public.widget_push_targets(pg_temp.id('board'), pg_temp.id('ada_phone'))),
  array[pg_temp.id('bo_phone')], 'the push goes to Bo''s widget, not to the caller''s own phone');

-- Bo leaves: his widget gets no more pushes.
select pg_temp.act_as('00000000-0000-0000-0000-0000000001b5');
select lives_ok($$ select public.leave_board(pg_temp.id('board')) $$, 'Bo leaves');
select pg_temp.act_as_owner();
set local role service_role;
select is((select count(*)::int from public.widget_push_targets(pg_temp.id('board'), pg_temp.id('ada_phone'))), 0,
  'a member who left gets no pushes');

-- Bo's phone moves to Cy's account: Bo's widget list goes with nothing.
select pg_temp.act_as('00000000-0000-0000-0000-0000000001c5');
select is(public.register_device('bo-token-aaaaaaaaaaaaaaaaaaaa', 'android'), pg_temp.id('bo_phone'),
  'a phone that changed account keeps its device row');
select is((select count(*)::int from public.widget_boards), 0, 'but loses the old account''s widget boards');

-- anon may not call any of it.
set local role anon;
select throws_ok($$ select public.register_device('anon-token-aaaaaaaaaaaaaaaaaa', 'android') $$, '42501', null,
  'anon cannot register a device');
select throws_ok($$ select public.set_board_image(gen_random_uuid(), gen_random_uuid(), 0, 'x') $$, '42501', null,
  'anon cannot set an image');

-- Review M1: a failed push is released, so the retry of the same image pushes again.
select pg_temp.act_as('00000000-0000-0000-0000-0000000001a5');
select throws_ok($$ select public.release_board_push(pg_temp.id('board'), 1, 0) $$, '42501', null,
  'members cannot release a push');
select pg_temp.act_as_owner();
set local role service_role;
select ok(public.release_board_push(pg_temp.id('board'),
  (select pushed_number from public.board_images where board_id = pg_temp.id('board')),
  (select pushed_seq from public.board_images where board_id = pg_temp.id('board'))), 'the function releases the pushed image');
select ok(not public.release_board_push(pg_temp.id('board'), 99, 99), 'another image is not touched');
select pg_temp.act_as_owner();
select pg_temp.push_was(pg_temp.id('board'), 20);
select pg_temp.act_as('00000000-0000-0000-0000-0000000001a5');
select is((public.set_board_image(pg_temp.id('board'),
  (select page_id from public.board_images where board_id = pg_temp.id('board')),
  (select page_seq from public.board_images where board_id = pg_temp.id('board')),
  (select path from public.board_images where board_id = pg_temp.id('board'))))->'push', 'true'::jsonb,
  'the same image reported again is pushed again');

-- Review Minor 1: sign-out removes only my own device.
select pg_temp.act_as('00000000-0000-0000-0000-0000000001a5');
select ok(not public.unregister_device(pg_temp.id('bo_phone')), 'nobody removes another person''s device');
select ok(public.unregister_device(pg_temp.id('ada_phone')), 'I remove my own device on sign-out');
select is((select count(*)::int from public.devices where id = pg_temp.id('ada_phone')), 0, 'and it is gone');

select * from finish();
rollback;
