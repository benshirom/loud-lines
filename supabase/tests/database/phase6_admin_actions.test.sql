-- Database checks for the admin actions (Phase 6 step 3, decision 0016): every admin function refuses anon,
-- normal users and one-step admins; each works for a two-step admin and writes exactly one audit row;
-- the user functions (report, support ticket, consent) keep to their rules; plan end dates fall back to plan 1.
-- Run with: supabase test db --workdir . (local stack).

begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- The audit log keeps rows from earlier runs on this database (it cannot be emptied): count only new rows.
create temp table audit_start on commit drop as select coalesce(max(id), 0) as id from public.admin_audit_log;
grant select on audit_start to authenticated;

-- Ada: admin. Bo and Cy: users sharing a couple board owned by Bo. Di: a stranger.
insert into auth.users (id, instance_id, aud, role, email, is_anonymous, raw_user_meta_data, created_at)
values
  ('00000000-0000-0000-0000-0000000007a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'act-ada@example.test', false, '{"name":"Ada"}', now()),
  ('00000000-0000-0000-0000-0000000007b1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'act-bo@example.test', false, '{"name":"Bo"}', now()),
  ('00000000-0000-0000-0000-0000000007c1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'act-cy@example.test', false, '{"name":"Cyqz Seven"}', now()),
  ('00000000-0000-0000-0000-0000000007d1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'act-di@example.test', false, '{"name":"Di"}', now());
insert into public.admin_users (user_id) values ('00000000-0000-0000-0000-0000000007a1');

/** Acts as the given user with the given sign-in level. */
create function pg_temp.act_as(p_user uuid, p_aal text default 'aal1') returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)::text, true);
  set local role authenticated;
$$;
create function pg_temp.act_as_anon() returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  set local role anon;
$$;
create function pg_temp.act_as_owner() returns void language sql as $$
  reset role;
$$;

create temp table ids (name text primary key, id uuid) on commit drop;
grant all on ids to authenticated, anon;
create function pg_temp.id(p_name text) returns uuid language sql as $$
  select id from ids where name = p_name;
$$;
grant execute on function pg_temp.id(text) to authenticated, anon;

create function pg_temp.audit_count() returns bigint language sql as $$
  select count(*) from public.admin_audit_log where id > (select id from audit_start);
$$;

-- Setup: Bo makes a board, Cy joins by invite.
select pg_temp.act_as('00000000-0000-0000-0000-0000000007b1');
insert into ids select 'board', public.create_board('Bo and Cy', 'couple');
select pg_temp.act_as_owner();
insert into public.board_members (board_id, user_id) values (pg_temp.id('board'), '00000000-0000-0000-0000-0000000007c1');
insert into ids select 'page', p.id from public.pages p where p.board_id = pg_temp.id('board') and p.cleared_at is null;
insert into public.operations (id, board_id, page_id, author_id, kind, payload)
values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page'), '00000000-0000-0000-0000-0000000007b1', 'stroke', '{"points":[1,2]}');

-- The list of admin calls, with arguments that would succeed for an admin.
create temp table admin_calls (name text primary key, call text) on commit drop;
grant select on admin_calls to authenticated, anon;
insert into admin_calls values
  ('search_users',     $$ select * from public.admin_search_users('example') $$),
  ('user_detail',      $$ select public.admin_user_detail('00000000-0000-0000-0000-0000000007c1') $$),
  ('block_user',       $$ select public.admin_block_user('00000000-0000-0000-0000-0000000007d1', 'r') $$),
  ('unblock_user',     $$ select public.admin_unblock_user('00000000-0000-0000-0000-0000000007d1', 'r') $$),
  ('set_plan',         $$ select public.admin_set_plan('00000000-0000-0000-0000-0000000007c1', 2::smallint, 'set', null, 'r') $$),
  ('list_plans',       $$ select public.admin_list_plans() $$),
  ('set_plan_limits',  $$ select public.admin_set_plan_limits(3::smallint, 20, '[{"kind":"open","max_boards":20,"max_members":10}]', 'r') $$),
  ('list_reports',     $$ select * from public.admin_list_reports() $$),
  ('close_report',     $$ select public.admin_close_report(gen_random_uuid(), 'dismissed', 'r') $$),
  ('block_board',      $$ select public.admin_block_board(pg_temp.id('board'), 'r') $$),
  ('unblock_board',    $$ select public.admin_unblock_board(pg_temp.id('board'), 'r') $$),
  ('open_board',       $$ select public.admin_open_board(pg_temp.id('board'), null, 'r') $$),
  ('list_tickets',     $$ select * from public.admin_list_tickets() $$),
  ('close_ticket',     $$ select public.admin_close_ticket(gen_random_uuid(), 'r') $$),
  ('set_min_version',  $$ select public.admin_set_min_version('android', '1.2.3', 'r') $$),
  ('set_feature_flag', $$ select public.admin_set_feature_flag('apple_sign_in', true, 'r') $$),
  ('list_audit',       $$ select * from public.admin_list_audit() $$),
  ('delete_user',      $$ select public.admin_delete_user('00000000-0000-0000-0000-0000000007d1', 'act-di@example.test', 'r') $$),
  ('system_stats',     $$ select public.admin_system_stats() $$),
  ('set_setting',      $$ select public.admin_set_setting('realtime_quota_month', 5000000, 'r') $$),
  ('record_ban_sync',  $$ select public.admin_record_ban_sync('00000000-0000-0000-0000-0000000007d1', false, 'r') $$);

-- Every admin function is refused for anon (no right to call), a normal user and a one-step admin.
select pg_temp.act_as_anon();
select throws_ok(c.call, '42501', null, 'anon is refused: ' || c.name) from admin_calls c order by c.name;
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000007b1', 'aal2');
select throws_ok(c.call, '42501', 'not_admin', 'a normal user with both steps is refused: ' || c.name)
  from admin_calls c order by c.name;
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal1');
select throws_ok(c.call, '42501', 'not_admin', 'an admin with only the email step is refused: ' || c.name)
  from admin_calls c order by c.name;
select pg_temp.act_as_owner();
select is(pg_temp.audit_count(), 0::bigint, 'refused calls left no audit rows');

-- Every admin function is covered by the list above (a new one must be added to it).
select is(
  (select array_agg(p.proname::text order by p.proname) from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname like 'admin\_%' and p.proname <> 'admin_whoami'),
  (select array_agg('admin_' || c.name order by 'admin_' || c.name) from admin_calls c),
  'the refusal list covers every admin function');

-- User functions.
select pg_temp.act_as('00000000-0000-0000-0000-0000000007d1');
select throws_ok($$ select public.report_content(pg_temp.id('board'), null, null, 'x') $$, '42501', 'not_member',
  'a stranger cannot report a board');
select throws_ok($$ select public.give_content_consent(pg_temp.id('board')) $$, '42501', 'not_owner',
  'a stranger cannot give consent for a board');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000007c1');
select throws_ok($$ select public.report_content(pg_temp.id('board'), gen_random_uuid(), null, 'x') $$, 'P0001',
  'page_not_on_board', 'a page from elsewhere is refused');
select throws_ok($$ select public.report_content(pg_temp.id('board'), null, '00000000-0000-0000-0000-0000000007d1', 'x') $$,
  'P0001', 'user_not_on_board', 'a person not on the board cannot be reported through it');
insert into ids select 'report', public.report_content(pg_temp.id('board'), pg_temp.id('page'),
  '00000000-0000-0000-0000-0000000007b1', 'rude drawing');
select is((select count(*) from public.reports), 1::bigint, 'the reporter sees their own report');
insert into ids select 'ticket', public.open_support_ticket('widget is empty', '{"app":"0.0.1","platform":"android"}');
select throws_ok($$ select public.open_support_ticket('', '{}') $$, '23514', null, 'an empty ticket is refused');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000007b1');
select is((select count(*) from public.reports), 0::bigint, 'the reported person does not see the report');
select is((select count(*) from public.support_tickets), 0::bigint, 'others do not see a ticket');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000007c1');
select lives_ok($$ select public.report_content(pg_temp.id('board'), null, null, null) from generate_series(1, 9) $$,
  'nine more reports in a day are allowed');
select throws_ok($$ select public.report_content(pg_temp.id('board'), null, null, null) $$, 'P0001', 'too_many_reports',
  'the eleventh report in a day is refused');
select lives_ok($$ select public.open_support_ticket('t', '{}') from generate_series(1, 4) $$, 'five tickets a day');
select throws_ok($$ select public.open_support_ticket('t', '{}') $$, 'P0001', 'too_many_tickets',
  'the sixth ticket in a day is refused');
select pg_temp.act_as_owner();
update public.reports set status = 'dismissed' where id <> pg_temp.id('report');
update public.support_tickets set status = 'closed' where id <> pg_temp.id('ticket');

select pg_temp.act_as_anon();
select is((select count(*) from public.app_config), 3::bigint, 'anyone reads the minimum app versions');
select throws_ok($$ select public.open_support_ticket('x', '{}') $$, '42501', null, 'anon cannot open a ticket');
select pg_temp.act_as_owner();

-- Admin actions, each with one audit row.
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal2');

select is((select count(*) from public.admin_search_users('act-')), 4::bigint, 'search by email part');
select is((select count(*) from public.admin_search_users('cyqz s')), 1::bigint, 'search by name part, any case');
select is((select count(*) from public.admin_search_users('00000000-0000-0000-0000-0000000007d1')), 1::bigint, 'search by id');
select is((select count(*) from public.admin_search_users('%')), 0::bigint, 'a percent sign is matched as text');
select pg_temp.act_as_owner();
select is(pg_temp.audit_count(), 4::bigint, 'each search is logged');
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal2');

select is((select public.admin_user_detail('00000000-0000-0000-0000-0000000007b1') -> 'boards' -> 0 ->> 'name'),
  'Bo and Cy', 'user detail lists the boards by name');
select is((select public.admin_user_detail('00000000-0000-0000-0000-0000000007b1')::text like '%points%'),
  false, 'user detail shows no drawing');
select throws_ok($$ select public.admin_user_detail(gen_random_uuid()) $$, 'P0002', 'unknown_user', 'unknown user');

select lives_ok($$ select public.admin_block_user('00000000-0000-0000-0000-0000000007d1', 'spam') $$, 'block a user');
select throws_ok($$ select public.admin_block_user('00000000-0000-0000-0000-0000000007d1', 'spam') $$, 'P0001',
  'already_blocked', 'blocking twice is refused');
select throws_ok($$ select public.admin_block_user('00000000-0000-0000-0000-0000000007a1', 'x') $$, 'P0001',
  'cannot_block_self', 'an admin cannot block themself');
select lives_ok($$ select public.admin_unblock_user('00000000-0000-0000-0000-0000000007d1', 'mistake') $$, 'unblock');
select throws_ok($$ select public.admin_unblock_user('00000000-0000-0000-0000-0000000007d1', 'x') $$, 'P0001',
  'not_blocked', 'unblocking a user who is not blocked is refused');

select pg_temp.act_as_owner();
create temp table counts (name text primary key, n bigint) on commit drop;
grant all on counts to authenticated;
insert into counts select 'before', pg_temp.audit_count();
insert into counts select 'plan3', count(*) from public.plan_assignments where plan_id = 3 and (ends_at is null or ends_at > now());
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal2');

select lives_ok($$ select public.admin_set_plan('00000000-0000-0000-0000-0000000007b1', 3::smallint, 'gift', now() + interval '30 days', 'friend') $$,
  'gift plan 3 for 30 days');
select throws_ok($$ select public.admin_set_plan('00000000-0000-0000-0000-0000000007b1', 2::smallint, 'gift', null, 'x') $$,
  'P0001', 'bad_end_date', 'a gift needs an end date');
select throws_ok($$ select public.admin_set_plan('00000000-0000-0000-0000-0000000007b1', 2::smallint, 'set', now() + interval '1 day', 'x') $$,
  'P0001', 'bad_end_date', 'a set plan has no end date');
select throws_ok($$ select public.admin_set_plan('00000000-0000-0000-0000-0000000007b1', 2::smallint, 'trial', now() - interval '1 day', 'x') $$,
  'P0001', 'bad_end_date', 'an end date in the past is refused');
select throws_ok($$ select public.admin_set_plan('00000000-0000-0000-0000-0000000007b1', 9::smallint, 'set', null, 'x') $$,
  'P0002', 'unknown_plan', 'an unknown plan is refused');
select is((select (public.admin_list_plans() -> 2 ->> 'users')::bigint), (select n + 1 from counts where name = 'plan3'), 'plan 3 has one more user');

select pg_temp.act_as_owner();
select is((select private.plan_of('00000000-0000-0000-0000-0000000007b1')), 3::smallint, 'the gift is in force');
update public.plan_assignments set ends_at = now() - interval '1 minute', granted_at = now() - interval '31 days'
  where user_id = '00000000-0000-0000-0000-0000000007b1';
select is((select private.plan_of('00000000-0000-0000-0000-0000000007b1')), 1::smallint, 'after the end the user is on plan 1');
select is((select count(*) from public.boards where owner_id = '00000000-0000-0000-0000-0000000007b1'), 1::bigint,
  'nothing was deleted when the gift ended');
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal2');

select lives_ok($$ select public.admin_set_plan('00000000-0000-0000-0000-0000000007b1', 1::smallint, 'set', null, 'back') $$,
  'set plan 1 again');
select pg_temp.act_as_owner();
select is((select count(*) from public.plan_assignments where user_id = '00000000-0000-0000-0000-0000000007b1'), 0::bigint,
  'plan 1 removes the assignment');
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal2');

select lives_ok($$ select public.admin_set_plan_limits(2::smallint, 3,
  '[{"kind":"couple","max_boards":1,"max_members":2},{"kind":"group","max_boards":2,"max_members":6}]', 'more groups') $$,
  'edit plan 2 limits');
select throws_ok($$ select public.admin_set_plan_limits(2::smallint, 3, '[{"kind":"group","max_boards":1,"max_members":99}]', 'x') $$,
  '23514', null, 'a member limit above 50 is refused');
select throws_ok($$ select public.admin_set_plan_limits(2::smallint, 3, '[]', 'x') $$, 'P0001', 'bad_limits',
  'an empty limit list is refused');
select pg_temp.act_as_owner();
select results_eq($$ select max_boards_total from public.plans where id = 2 $$, $$ values (3) $$, 'the total cap changed');
select results_eq($$ select max_members from public.plan_board_kinds where plan_id = 2 and kind = 'group' $$, $$ values (6) $$,
  'the group member limit changed, and the refused edit left it');
select is(pg_temp.audit_count() - (select n from counts where name = 'before'), 3::bigint,
  'three successful plan actions, three audit rows; refused ones none');
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal2');

-- Reports, board blocks and opening content.
select is((select count(*) from public.admin_list_reports('open')), 1::bigint, 'one open report');
select is((select reported_name from public.admin_list_reports('open')), 'Bo', 'the report names the reported person');
select lives_ok($$ select public.admin_open_board(pg_temp.id('board'), null, 'checking the report') $$,
  'with an open report the board opens');
select is((select jsonb_array_length(public.admin_open_board(pg_temp.id('board'), 1, 'page one') -> 'operations')), 1,
  'the opened page has its one line');
select throws_ok($$ select public.admin_open_board(pg_temp.id('board'), null, '') $$, 'P0001', 'reason_needed',
  'opening needs a reason');
select lives_ok($$ select public.admin_block_board(pg_temp.id('board'), 'reported') $$, 'block the board');
select lives_ok($$ select public.admin_close_report(pg_temp.id('report'), 'actioned', 'board blocked') $$, 'close the report');
select throws_ok($$ select public.admin_close_report(pg_temp.id('report'), 'actioned', 'x') $$, 'P0001', 'report_not_open',
  'closing twice is refused');
select throws_ok($$ select public.admin_open_board(pg_temp.id('board'), null, 'curious') $$, '42501', 'no_report_or_consent',
  'without an open report or consent the board does not open');
select lives_ok($$ select public.admin_unblock_board(pg_temp.id('board'), 'resolved') $$, 'unblock the board');
select pg_temp.act_as_owner();

select pg_temp.act_as('00000000-0000-0000-0000-0000000007c1');
select throws_ok($$ select public.give_content_consent(pg_temp.id('board')) $$, '42501', 'not_owner',
  'a member who is not the owner cannot consent (review M1)');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000007b1');
select ok((select public.give_content_consent(pg_temp.id('board'), 3)) > now(), 'the owner gives consent for 3 days');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal2');
select lives_ok($$ select public.admin_open_board(pg_temp.id('board'), null, 'support ticket') $$, 'with consent the board opens');
select pg_temp.act_as_owner();
update public.content_consents set expires_at = now() - interval '1 second';
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal2');
select throws_ok($$ select public.admin_open_board(pg_temp.id('board'), null, 'x') $$, '42501', 'no_report_or_consent',
  'an ended consent does not open the board');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000007b1');
select lives_ok($$ select public.give_content_consent(pg_temp.id('board')) $$, 'consent again');
select is((select public.revoke_content_consent(pg_temp.id('board'))), true, 'and take it back');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal2');
select throws_ok($$ select public.admin_open_board(pg_temp.id('board'), null, 'x') $$, '42501', 'no_report_or_consent',
  'a revoked consent does not open the board');

select is((select count(*) from public.admin_list_tickets('open')), 1::bigint, 'one open ticket');
select is((select device_info ->> 'platform' from public.admin_list_tickets('open')), 'android', 'the ticket has the device');
select lives_ok($$ select public.admin_close_ticket(pg_temp.id('ticket'), 'fixed in 0.0.2') $$, 'close the ticket');
select lives_ok($$ select public.admin_set_min_version('android', '0.0.2', 'old widget bug') $$, 'set a minimum version');
select throws_ok($$ select public.admin_set_min_version('android', 'latest', 'x') $$, '23514', null, 'a bad version is refused');
select throws_ok($$ select public.admin_set_min_version('linux', '1.0.0', 'x') $$, 'P0002', 'unknown_platform', 'unknown platform');

-- Delete on request. Bo owns the board with Cy: the board goes to Cy. Cy's ticket stays (Cy is not deleted).
select throws_ok($$ select public.admin_delete_user('00000000-0000-0000-0000-0000000007b1', 'someone@example.test', 'asked') $$,
  'P0001', 'email_does_not_match', 'a wrong confirm email is refused');
select throws_ok($$ select public.admin_delete_user('00000000-0000-0000-0000-0000000007a1', 'act-ada@example.test', 'x') $$,
  'P0001', 'cannot_delete_admin', 'an admin account cannot be deleted from the site');
select throws_ok($$ select public.admin_delete_user('00000000-0000-0000-0000-0000000007b1', 'act-bo@example.test', '') $$,
  'P0001', 'reason_needed', 'deleting needs a reason');
select is((select public.admin_delete_user('00000000-0000-0000-0000-0000000007b1', 'ACT-BO@example.test', 'user asked by email')),
  '{"boards_deleted": 0, "boards_handed_over": 1}'::jsonb, 'Bo is deleted; the board is handed over');
select pg_temp.act_as_owner();
select is((select count(*) from auth.users where id = '00000000-0000-0000-0000-0000000007b1'), 0::bigint, 'the auth user is gone');
select is((select owner_id from public.boards where id = pg_temp.id('board')), '00000000-0000-0000-0000-0000000007c1'::uuid,
  'Cy owns the board now');
select is((select count(*) from public.operations where board_id = pg_temp.id('board') and author_id is null), 1::bigint,
  'Bo''s line stays on the board without an author');
select is((select count(*) from public.admin_audit_log where id > (select id from audit_start) and action = 'delete_user' and details::text like '%act-bo%'), 0::bigint,
  'the audit row does not keep the email');
insert into public.support_tickets (user_id, body) values ('00000000-0000-0000-0000-0000000007d1', 'please delete me');
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal2');
select lives_ok($$ select public.admin_delete_user('00000000-0000-0000-0000-0000000007d1', 'act-di@example.test', 'asked') $$,
  'Di is deleted');
select pg_temp.act_as_owner();
select is((select count(*) from public.support_tickets where body = 'please delete me'), 0::bigint, 'Di''s tickets are deleted too');

-- The log: every opening has its basis; every row names the admin.
select results_eq($$ select details ->> 'report_id' is not null, details ->> 'consent_user_id' is not null
                     from public.admin_audit_log where id > (select id from audit_start) and action = 'open_board' order by id $$,
  $$ values (true, false), (true, false), (false, true) $$, 'each opening records its report or consent');
select is((select count(*) from public.admin_audit_log where id > (select id from audit_start) and admin_id <> '00000000-0000-0000-0000-0000000007a1'), 0::bigint,
  'every audit row names the admin');
select results_eq($$ select action from public.admin_audit_log where id > (select id from audit_start) order by id $$,
  $$ values ('search_users'), ('search_users'), ('search_users'), ('search_users'),
            ('view_user'), ('view_user'), ('block_user'), ('unblock_user'),
            ('set_plan'), ('set_plan'), ('set_plan_limits'),
            ('list_reports'), ('list_reports'), ('open_board'), ('open_board'), ('block_board'), ('close_report'),
            ('unblock_board'), ('open_board'), ('list_tickets'), ('list_tickets'), ('close_ticket'), ('set_min_version'),
            ('delete_user'), ('delete_user') $$,
  'exactly one audit row per successful action, in order');

-- System page numbers (step 9).
-- Bo was deleted above, so his line has no author and is not counted. Cy draws a fresh line; the estimate is
-- compared with the count before it, so old local data does not change the result (CI has none).
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal2');
create temp table stats_before on commit drop as
  select (public.admin_system_stats() -> 'realtime' ->> 'messages_30d_upper')::numeric as upper;
grant select on stats_before to authenticated;
select pg_temp.act_as_owner();
create temp table board_size on commit drop as
  select count(*) as members from public.board_members where board_id = pg_temp.id('board');
grant select on board_size to authenticated;
select pg_temp.act_as('00000000-0000-0000-0000-0000000007c1');
insert into public.operations (id, board_id, page_id, author_id, kind, payload)
values (gen_random_uuid(), pg_temp.id('board'), pg_temp.id('page'), '00000000-0000-0000-0000-0000000007c1', 'stroke', '{"points":[3,4]}');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000007a1', 'aal2');
select is((select jsonb_array_length(public.admin_system_stats() -> 'drawing_by_day')), 14, 'stats: 14 days of drawing');
select is((select (public.admin_system_stats() -> 'realtime' ->> 'messages_30d_upper')::numeric - upper from stats_before),
  (select 300::numeric * members from board_size),
  'stats: one new drawing minute adds 300 batches x members to the realtime estimate');
select lives_ok($$ select public.admin_set_setting('realtime_quota_month', 5000000, 'moved to Pro') $$, 'set a setting');
select throws_ok($$ select public.admin_set_setting('no_such', 1, 'x') $$, 'P0002', 'unknown_setting', 'unknown setting');
select throws_ok($$ select public.admin_set_setting('realtime_quota_month', -1, 'x') $$, '23514', null, 'a negative value is refused');
select is((select public.admin_system_stats() -> 'realtime' ->> 'quota_month'), '5000000', 'stats use the new quota');
select pg_temp.act_as_owner();
select is((select count(*) from public.admin_audit_log where id > (select id from audit_start) and action = 'set_setting'), 1::bigint,
  'one audit row for the setting; stats reads are not logged');

select * from finish();
rollback;
