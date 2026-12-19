-- Database checks for blocks (Phase 6 step 5, decision 0016): a board block makes the board view-only for all,
-- an account block stops that person writing anywhere, and a person block removes them from my boards and
-- stops them joining again. Nothing is deleted.
-- Run with: supabase test db --workdir . (local stack).

begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- Ada: admin. Bo owns a board; Cy is a member; Di has her own board and an invite to Bo's.
insert into auth.users (id, instance_id, aud, role, email, is_anonymous, raw_user_meta_data, created_at)
values
  ('00000000-0000-0000-0000-0000000008a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'blk-ada@example.test', false, '{"name":"Ada"}', now()),
  ('00000000-0000-0000-0000-0000000008b1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'blk-bo@example.test', false, '{"name":"Bo"}', now()),
  ('00000000-0000-0000-0000-0000000008c1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'blk-cy@example.test', false, '{"name":"Cy"}', now()),
  ('00000000-0000-0000-0000-0000000008d1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'blk-di@example.test', false, '{"name":"Di"}', now());
insert into public.admin_users (user_id) values ('00000000-0000-0000-0000-0000000008a1');
-- Bo gets plan 2 so he can have a group board too.
insert into public.plan_assignments (user_id, plan_id) values ('00000000-0000-0000-0000-0000000008b1', 2);

create function pg_temp.act_as(p_user uuid, p_aal text default 'aal1') returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)::text, true);
  set local role authenticated;
$$;
create function pg_temp.act_as_owner() returns void language sql as $$
  reset role;
$$;

create temp table ids (name text primary key, id uuid, code text) on commit drop;
grant all on ids to authenticated;
create function pg_temp.id(p_name text) returns uuid language sql as $$
  select id from ids where name = p_name;
$$;
create function pg_temp.code(p_name text) returns text language sql as $$
  select code from ids where name = p_name;
$$;
grant execute on function pg_temp.id(text), pg_temp.code(text) to authenticated;

/** The live page of a board. */
create function pg_temp.live(p_board uuid) returns uuid language sql security definer as $$
  select p.id from public.pages p where p.board_id = p_board and p.cleared_at is null;
$$;
grant execute on function pg_temp.live(uuid) to authenticated;

/** Adds one stroke as the current caller; true when it was stored. */
create function pg_temp.draw(p_board uuid) returns boolean language plpgsql as $$
begin
  insert into public.operations (id, board_id, page_id, kind, payload)
  values (gen_random_uuid(), p_board, pg_temp.live(p_board), 'stroke', '{"points":[1,2]}');
  return true;
exception when others then
  return false;
end;
$$;
grant execute on function pg_temp.draw(uuid) to authenticated;

/** Adds one file under the board's folder as the current caller; true when it was stored. */
create function pg_temp.upload(p_board uuid) returns boolean language plpgsql as $$
begin
  insert into storage.objects (bucket_id, name) values ('board-files', p_board::text || '/photos/' || gen_random_uuid() || '.png');
  return true;
exception when others then
  return false;
end;
$$;
grant execute on function pg_temp.upload(uuid) to authenticated;

-- Setup.
select pg_temp.act_as('00000000-0000-0000-0000-0000000008b1');
insert into ids (name, id) select 'board', public.create_board('Bo couple', 'couple');
insert into ids (name, id) select 'group', public.create_board('Bo group', 'group');
insert into ids (name, code) select 'invite', c.code from public.create_invite(pg_temp.id('board')) c;
insert into ids (name, code) select 'group_invite', c.code from public.create_invite(pg_temp.id('group')) c;
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000008c1');
select is((select public.join_board(pg_temp.code('invite')) ->> 'status'), 'joined', 'Cy joins Bo''s couple board');
select is((select public.join_board(pg_temp.code('group_invite')) ->> 'status'), 'joined', 'Cy joins Bo''s group board');
select ok(pg_temp.draw(pg_temp.id('board')), 'before any block Cy draws');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000008d1');
insert into ids (name, id) select 'di_board', public.create_board('Di', 'couple');
select pg_temp.act_as_owner();

-------------------------------------------------------------------------------
-- Board block: view-only for everyone, nothing deleted.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000008a1', 'aal2');
select public.admin_block_board(pg_temp.id('board'), 'reported');
select pg_temp.act_as_owner();

select pg_temp.act_as('00000000-0000-0000-0000-0000000008b1');
select is((select public.can_write_board(pg_temp.id('board'))), false, 'blocked board: the owner may not write');
select ok(not pg_temp.draw(pg_temp.id('board')), 'blocked board: the owner cannot draw');
select ok(not pg_temp.upload(pg_temp.id('board')), 'blocked board: no photo upload');
select throws_ok($$ select public.clear_page(pg_temp.id('board'), pg_temp.live(pg_temp.id('board'))) $$, 'P0001', 'board_view_only',
  'blocked board: no clear');
select throws_ok($$ select * from public.create_invite(pg_temp.id('board')) $$, 'P0001', 'board_view_only',
  'blocked board: no new invite');
select is((select count(*) from public.operations where board_id = pg_temp.id('board')), 1::bigint,
  'blocked board: the members still read it');
select ok(pg_temp.draw(pg_temp.id('group')), 'Bo''s other board is not blocked');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000008d1');
select is((select public.join_board(pg_temp.code('invite')) ->> 'status'), 'board_view_only', 'blocked board: nobody joins');
select pg_temp.act_as_owner();

select pg_temp.act_as('00000000-0000-0000-0000-0000000008a1', 'aal2');
select public.admin_unblock_board(pg_temp.id('board'), 'resolved');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000008b1');
select ok(pg_temp.draw(pg_temp.id('board')), 'after unblock the owner draws again');
select pg_temp.act_as_owner();

-------------------------------------------------------------------------------
-- Account block: Cy writes nowhere, makes no board, joins nothing. Others are not affected.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000008a1', 'aal2');
select public.admin_block_user('00000000-0000-0000-0000-0000000008c1', 'spam');
select pg_temp.act_as_owner();

select pg_temp.act_as('00000000-0000-0000-0000-0000000008c1');
select is((select public.can_write_board(pg_temp.id('board'))), false, 'blocked account: may not write');
select ok(not pg_temp.draw(pg_temp.id('board')), 'blocked account: cannot draw');
select ok(not pg_temp.upload(pg_temp.id('board')), 'blocked account: no photo upload');
select throws_ok($$ select public.create_board('mine', 'couple') $$, 'P0001', 'account_blocked',
  'blocked account: no new board');
select throws_ok($$ select * from public.create_invite(pg_temp.id('board')) $$, 'P0001', 'board_view_only',
  'blocked account: no invite');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000008d1');
insert into ids (name, code) select 'di_invite', c.code from public.create_invite(pg_temp.id('di_board')) c;
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000008c1');
select is((select public.join_board(pg_temp.code('di_invite')) ->> 'status'), 'board_view_only',
  'blocked account: cannot join another board');
select pg_temp.act_as_owner();
select throws_ok($$ insert into public.board_members (board_id, user_id) values (pg_temp.id('di_board'), '00000000-0000-0000-0000-0000000008c1') $$,
  'P0001', 'account_blocked', 'blocked account: not even a direct member insert');
select pg_temp.act_as('00000000-0000-0000-0000-0000000008b1');
select ok(pg_temp.draw(pg_temp.id('board')), 'blocked account: Bo on the same board still draws');
select pg_temp.act_as_owner();

select pg_temp.act_as('00000000-0000-0000-0000-0000000008a1', 'aal2');
select public.admin_unblock_user('00000000-0000-0000-0000-0000000008c1', 'mistake');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000008c1');
select ok(pg_temp.draw(pg_temp.id('board')), 'after unblock Cy draws again');
select pg_temp.act_as_owner();

-------------------------------------------------------------------------------
-- Person block: Bo blocks Cy.
-------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000008b1');
select throws_ok($$ select public.block_person('00000000-0000-0000-0000-0000000008b1') $$, 'P0001', 'cannot_block_self',
  'nobody blocks themself');
select throws_ok($$ select public.block_person('00000000-0000-0000-0000-0000000008d1') $$, 'P0001', 'not_on_my_boards',
  'only someone who shares a board can be blocked');
select is((select public.block_person('00000000-0000-0000-0000-0000000008c1')), 2, 'Bo blocks Cy: Cy leaves both of Bo''s boards');
select is((select count(*) from public.person_blocks), 1::bigint, 'Bo sees his block');
select results_eq($$ select user_id, display_name from public.my_blocked_people() $$,
  $$ values ('00000000-0000-0000-0000-0000000008c1'::uuid, 'Cy') $$, 'Bo''s blocked list shows Cy by name');
insert into ids (name, code) select 'new_invite', c.code from public.create_invite(pg_temp.id('board')) c;
select pg_temp.act_as_owner();
select is((select count(*) from public.operations where board_id = pg_temp.id('board')
           and author_id = '00000000-0000-0000-0000-0000000008c1'), 2::bigint, 'Cy''s lines stay on the board');

select pg_temp.act_as('00000000-0000-0000-0000-0000000008c1');
select is((select count(*) from public.person_blocks), 0::bigint, 'Cy does not see that Bo blocked her');
select is((select count(*) from public.my_blocked_people()), 0::bigint, 'Cy''s blocked list is empty');
select ok(not pg_temp.draw(pg_temp.id('board')), 'Cy no longer draws on Bo''s board');
select throws_ok($$ select public.join_board(pg_temp.code('new_invite')) $$, 'P0001', 'join_not_allowed',
  'Cy cannot join Bo''s board again, even with a new invite');
select pg_temp.act_as_owner();

select pg_temp.act_as('00000000-0000-0000-0000-0000000008b1');
select is((select public.unblock_person('00000000-0000-0000-0000-0000000008c1')), true, 'Bo unblocks Cy');
select is((select count(*) from public.my_blocked_people()), 0::bigint, 'after unblock the list is empty');
select is((select public.unblock_person('00000000-0000-0000-0000-0000000008c1')), false, 'unblocking again changes nothing');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000008c1');
select is((select public.join_board(pg_temp.code('new_invite')) ->> 'status'), 'joined', 'after unblock Cy can join again');
select pg_temp.act_as_owner();

select is((select count(*) from public.boards where id in (pg_temp.id('board'), pg_temp.id('group'), pg_temp.id('di_board'))), 3::bigint,
  'no block deleted a board');

-------------------------------------------------------------------------------
-- Review fixes (20261220150000).
-------------------------------------------------------------------------------

-- M2: no rename of a blocked board; a blocked account edits no profile.
select pg_temp.act_as('00000000-0000-0000-0000-0000000008a1', 'aal2');
select public.admin_block_board(pg_temp.id('board'), 'rename test');
select public.admin_block_user('00000000-0000-0000-0000-0000000008d1', 'profile test');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000008b1');
select throws_ok($$ update public.boards set name = 'renamed' where id = pg_temp.id('board') $$, '42501', null,
  'a blocked board cannot be renamed');
select lives_ok($$ update public.boards set name = 'group renamed' where id = pg_temp.id('group') $$,
  'the owner still renames a board that is not blocked');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000008d1');
select throws_ok($$ update public.profiles set display_name = 'X' where id = '00000000-0000-0000-0000-0000000008d1' $$,
  '42501', null, 'a blocked account cannot change its name');
select throws_ok($$ update public.boards set name = 'Di new' where id = pg_temp.id('di_board') $$, '42501', null,
  'a blocked account cannot rename its own board');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000008a1', 'aal2');
select public.admin_unblock_board(pg_temp.id('board'), 'done');
select public.admin_unblock_user('00000000-0000-0000-0000-0000000008d1', 'done');
select pg_temp.act_as_owner();

-- M3: Bo blocks Cy again; Cy joins Bo's group as a guest and moves the guest into her account.
select pg_temp.act_as('00000000-0000-0000-0000-0000000008b1');
select public.block_person('00000000-0000-0000-0000-0000000008c1');
select pg_temp.act_as_owner();
insert into auth.users (id, instance_id, aud, role, is_anonymous, raw_user_meta_data, created_at)
values ('00000000-0000-0000-0000-0000000008e1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', true, '{"name":"Cy guest"}', now());
insert into public.board_members (board_id, user_id) values (pg_temp.id('group'), '00000000-0000-0000-0000-0000000008e1');
select pg_temp.act_as('00000000-0000-0000-0000-0000000008e1');
insert into ids (name, code) select 'transfer', public.start_guest_transfer();
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000008c1');
select lives_ok($$ select public.claim_guest_transfer(pg_temp.code('transfer')) $$, 'the guest transfer still finishes');
select pg_temp.act_as_owner();
select is((select count(*) from public.board_members where board_id = pg_temp.id('group')
           and user_id in ('00000000-0000-0000-0000-0000000008c1', '00000000-0000-0000-0000-0000000008e1')), 0::bigint,
  'a person Bo blocked does not reach his board through a guest transfer');

-- M1: a consent ends when the owner changes.
select pg_temp.act_as('00000000-0000-0000-0000-0000000008d1');
select public.give_content_consent(pg_temp.id('di_board'));
select pg_temp.act_as_owner();
select is((select count(*) from public.content_consents where board_id = pg_temp.id('di_board')), 1::bigint, 'the owner consented');
insert into public.board_members (board_id, user_id) values (pg_temp.id('di_board'), '00000000-0000-0000-0000-0000000008b1');
update public.boards set owner_id = '00000000-0000-0000-0000-0000000008b1' where id = pg_temp.id('di_board');
select is((select count(*) from public.content_consents where board_id = pg_temp.id('di_board')), 0::bigint,
  'the old owner''s consent ends when the owner changes');

-- m1: a sign-in ban repair is checked against the block and logged.
select pg_temp.act_as('00000000-0000-0000-0000-0000000008a1', 'aal2');
select throws_ok($$ select public.admin_record_ban_sync('00000000-0000-0000-0000-0000000008d1', true, 'x') $$, 'P0001',
  'block_state_differs', 'a ban repair needs the block to exist');
select lives_ok($$ select public.admin_record_ban_sync('00000000-0000-0000-0000-0000000008d1', false, 'lift old ban') $$,
  'lifting a ban for an unblocked account is allowed');
select pg_temp.act_as_owner();
select is((select count(*) from public.admin_audit_log where action = 'sync_ban' and target_id = '00000000-0000-0000-0000-0000000008d1'
           and reason = 'lift old ban'), 1::bigint, 'the repair is logged');

-- m3: a reporter reads the report but not the admin's id or note.
select pg_temp.act_as('00000000-0000-0000-0000-0000000008b1');
select public.report_content(pg_temp.id('group'), null, null, 'test');
select lives_ok($$ select id, status, note from public.reports $$, 'the reporter reads their report');
select throws_ok($$ select closed_by from public.reports $$, '42501', null, 'but not who closed it');
select throws_ok($$ select admin_note from public.support_tickets $$, '42501', null, 'nor the admin note on a ticket');
select pg_temp.act_as_owner();

select ok(not has_function_privilege('anon', 'public.my_blocked_people()', 'execute'), 'anon cannot read a blocked list');

select * from finish();
rollback;
