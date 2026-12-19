-- Database checks for the admin core (Phase 6 step 2, decision 0016): admin_users, the append-only audit log,
-- the two-step admin check, and the first admin action (feature switch) writing its audit row.
-- Run with: supabase test db --workdir . (local stack).

begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

-- The audit log keeps rows from earlier runs on this database (it cannot be emptied): count only new rows.
create temp table audit_start on commit drop as select coalesce(max(id), 0) as id from public.admin_audit_log;
grant select on audit_start to authenticated;

insert into auth.users (id, instance_id, aud, role, email, is_anonymous, raw_user_meta_data, created_at)
values
  ('00000000-0000-0000-0000-0000000006a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'adm-a@example.test', false, '{"name":"Admin"}', now()),
  ('00000000-0000-0000-0000-0000000006b1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'adm-u@example.test', false, '{"name":"User"}', now()),
  ('00000000-0000-0000-0000-0000000006c1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'adm-d@example.test', false, '{"name":"Off"}', now());

insert into public.admin_users (user_id, note) values
  ('00000000-0000-0000-0000-0000000006a1', 'test admin');
insert into public.admin_users (user_id, disabled_at, note) values
  ('00000000-0000-0000-0000-0000000006c1', now(), 'disabled test admin');

/** Acts as the given user with the given sign-in level (aal1 = email only, aal2 = both steps). */
create function pg_temp.act_as(p_user uuid, p_aal text) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)::text, true);
  set local role authenticated;
$$;

/** Sets only the token claims (role stays the test owner). */
create function pg_temp.claims(p_user uuid, p_aal text) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)::text, true);
$$;

/** Acts as a caller with no sign-in. */
create function pg_temp.act_as_anon() returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  set local role anon;
$$;

/** Back to the test owner (postgres). */
create function pg_temp.act_as_owner() returns void language sql as $$
  reset role;
$$;

-- Tables are locked down.
select is((select relrowsecurity from pg_class where oid = 'public.admin_users'::regclass), true, 'admin_users has RLS');
select is((select relrowsecurity from pg_class where oid = 'public.admin_audit_log'::regclass), true, 'admin_audit_log has RLS');
select ok(not has_table_privilege('authenticated', 'public.admin_users', 'select'), 'users cannot read admin_users');
select ok(not has_table_privilege('anon', 'public.admin_users', 'select'), 'anon cannot read admin_users');
select ok(not has_table_privilege(r, 'public.admin_audit_log', p), format('%s has no %s on the audit log', r, p))
  from unnest(array['anon', 'authenticated', 'service_role']) r,
       unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE']) p;
select ok(not has_function_privilege(r, 'private.audit(text, text, text, text, jsonb)', 'execute'),
  format('%s cannot call private.audit', r))
  from unnest(array['anon', 'authenticated', 'service_role']) r;
select ok(not has_function_privilege('anon', f, 'execute'), format('anon cannot call %s', f))
  from unnest(array['public.admin_whoami()', 'public.admin_list_audit(bigint, int)',
                    'public.admin_set_feature_flag(text, boolean, text)']) f;

-- Who counts as an admin (checked as the owner with the caller's token claims; users may not call it).
select pg_temp.claims('00000000-0000-0000-0000-0000000006a1', 'aal2');
select is((select private.is_admin()), true, 'admin with both steps is an admin');
select pg_temp.claims('00000000-0000-0000-0000-0000000006a1', 'aal1');
select is((select private.is_admin()), false, 'admin with only the email step is not an admin');
select pg_temp.claims('00000000-0000-0000-0000-0000000006b1', 'aal2');
select is((select private.is_admin()), false, 'a normal user with both steps is not an admin');
select pg_temp.claims('00000000-0000-0000-0000-0000000006c1', 'aal2');
select is((select private.is_admin()), false, 'a disabled admin is not an admin');
select set_config('request.jwt.claims', '', true);
select is((select private.is_admin()), false, 'no token is not an admin');
select ok(not has_function_privilege(r, 'private.is_admin()', 'execute'), format('%s cannot call private.is_admin', r))
  from unnest(array['anon', 'authenticated']) r;

-- admin_whoami tells the site what to show.
select pg_temp.act_as('00000000-0000-0000-0000-0000000006a1', 'aal1');
select is((select public.admin_whoami()), '{"is_admin_user": true, "aal": "aal1"}'::jsonb, 'whoami: admin row, first step only');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000006b1', 'aal2');
select is((select public.admin_whoami()), '{"is_admin_user": false, "aal": "aal2"}'::jsonb, 'whoami: normal user');
select pg_temp.act_as_owner();

-- The feature switch action: refused for everyone but a two-step admin.
select pg_temp.act_as_anon();
select throws_ok($$ select public.admin_set_feature_flag('google_sign_in', false, 'x') $$, '42501', null,
  'anon cannot set a feature switch');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000006b1', 'aal2');
select throws_ok($$ select public.admin_set_feature_flag('google_sign_in', false, 'x') $$, '42501', 'not_admin',
  'a normal user cannot set a feature switch');
select throws_ok($$ select * from public.admin_list_audit() $$, '42501', 'not_admin',
  'a normal user cannot read the audit log');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000006a1', 'aal1');
select throws_ok($$ select public.admin_set_feature_flag('google_sign_in', false, 'x') $$, '42501', 'not_admin',
  'an admin with only the email step cannot set a feature switch');
select pg_temp.act_as_owner();
select pg_temp.act_as('00000000-0000-0000-0000-0000000006c1', 'aal2');
select throws_ok($$ select public.admin_set_feature_flag('google_sign_in', false, 'x') $$, '42501', 'not_admin',
  'a disabled admin cannot set a feature switch');
select pg_temp.act_as_owner();

select is((select count(*) from public.admin_audit_log where id > (select id from audit_start)), 0::bigint, 'refused calls left no audit rows');

select pg_temp.act_as('00000000-0000-0000-0000-0000000006a1', 'aal2');
select lives_ok($$ select public.admin_set_feature_flag('apple_sign_in', true, 'test turn on') $$,
  'a two-step admin sets a feature switch');
select throws_ok($$ select public.admin_set_feature_flag('no_such_flag', true, 'x') $$, 'P0002', 'unknown_flag',
  'an unknown switch is refused');
select is((select count(*) from public.admin_list_audit() where id > (select id from audit_start)), 1::bigint, 'the admin reads exactly one audit row');
select pg_temp.act_as_owner();

select is((select enabled from public.feature_flags where key = 'apple_sign_in'), true, 'the switch changed');
select results_eq(
  $$ select admin_id, action, target_kind, target_id, reason, details from public.admin_audit_log where id > (select id from audit_start) $$,
  $$ values ('00000000-0000-0000-0000-0000000006a1'::uuid, 'set_feature_flag', 'feature_flag', 'apple_sign_in',
             'test turn on', '{"old": false, "new": true}'::jsonb) $$,
  'one audit row with who, what, old and new');

-- The log cannot be changed, not even by the owner role through normal statements.
select throws_ok($$ update public.admin_audit_log set reason = 'changed' $$, '42501', 'admin_audit_log is append only',
  'update of an audit row is refused');
select throws_ok($$ delete from public.admin_audit_log $$, '42501', 'admin_audit_log is append only',
  'delete of an audit row is refused');
select throws_ok($$ truncate public.admin_audit_log $$, '42501', 'admin_audit_log is append only',
  'truncate of the audit log is refused');
set local role service_role;
select throws_ok($$ insert into public.admin_audit_log (admin_id, action) values (gen_random_uuid(), 'fake') $$,
  '42501', null, 'the service role cannot add a row directly');
select throws_ok($$ delete from public.admin_audit_log $$, '42501', null, 'the service role cannot delete rows');
reset role;
select is((select count(*) from public.admin_audit_log where id > (select id from audit_start)), 1::bigint, 'the audit row is still there');

select * from finish();
rollback;
