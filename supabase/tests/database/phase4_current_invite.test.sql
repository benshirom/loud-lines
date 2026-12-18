-- Database checks for current_invite() (Phase 4 step 10, decision 0013): the same open code comes back,
-- a revoked or removed-member-revoked code is replaced, and the usual invite checks still hold.
-- Run with: supabase test db --workdir . (local stack).

begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

insert into auth.users (id, instance_id, aud, role, email, is_anonymous, raw_user_meta_data, created_at)
values
  ('00000000-0000-0000-0000-0000000001a4', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ci-a@example.test', false, '{"name":"Ada"}', now()),
  ('00000000-0000-0000-0000-0000000001b4', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ci-b@example.test', false, '{"name":"Bo"}', now()),
  ('00000000-0000-0000-0000-0000000001c4', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ci-c@example.test', false, '{}', now());

/** Acts as the given user for the following statements (like a request with their token). */
create function pg_temp.act_as(p_user uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  set local role authenticated;
$$;

create temp table ids (name text primary key, id uuid) on commit drop;
create temp table txt (name text primary key, value text) on commit drop;
grant all on ids, txt to authenticated;

create function pg_temp.id(p_name text) returns uuid language sql as $$
  select id from ids where name = p_name;
$$;
grant execute on function pg_temp.id(text) to authenticated;
create function pg_temp.txt(p_name text) returns text language sql as $$
  select value from txt where name = p_name;
$$;
grant execute on function pg_temp.txt(text) to authenticated;

select pg_temp.act_as('00000000-0000-0000-0000-0000000001a4');
insert into ids values ('board', public.create_board('Ours', 'couple'));
insert into txt select 'first', code from public.current_invite(pg_temp.id('board'));
select matches(pg_temp.txt('first'), '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{8}$', 'current_invite makes a code when there is none');
select is((select code from public.current_invite(pg_temp.id('board'))), pg_temp.txt('first'),
  'opening the invite page again gives the same code');
select is((select code from public.current_invite(pg_temp.id('board'))), pg_temp.txt('first'),
  'and again: no new invite is made');

select is(public.revoke_invite(pg_temp.txt('first')), true, 'New code: the shown code is revoked');
insert into txt select 'second', code from public.current_invite(pg_temp.id('board'));
select isnt(pg_temp.txt('second'), pg_temp.txt('first'), 'after a revoke a new code comes');

-- B joins; B's own current invite is B's, never A's code.
select pg_temp.act_as('00000000-0000-0000-0000-0000000001b4');
select is(public.join_board(pg_temp.txt('second')) ->> 'status', 'joined', 'the friend joins');
insert into txt select 'b_code', code from public.current_invite(pg_temp.id('board'));
select isnt(pg_temp.txt('b_code'), pg_temp.txt('second'), 'a member never gets a code someone else made');

-- The owner removes B: every open invite is revoked, so A's current invite is a fresh one.
select pg_temp.act_as('00000000-0000-0000-0000-0000000001a4');
select is(public.remove_member(pg_temp.id('board'), '00000000-0000-0000-0000-0000000001b4'), true, 'owner removes B');
insert into txt select 'third', code from public.current_invite(pg_temp.id('board'));
select isnt(pg_temp.txt('third'), pg_temp.txt('second'), 'after a removal the old code is not shown again');

-- Strangers and removed members get nothing.
select pg_temp.act_as('00000000-0000-0000-0000-0000000001c4');
select throws_ok($$ select * from public.current_invite(pg_temp.id('board')) $$, '42501', 'not_member',
  'a stranger gets no invite');
select pg_temp.act_as('00000000-0000-0000-0000-0000000001b4');
select throws_ok($$ select * from public.current_invite(pg_temp.id('board')) $$, '42501', 'not_member',
  'a removed member gets no invite');

-- anon may not call it.
set local role anon;
select throws_ok($$ select * from public.current_invite(gen_random_uuid()) $$, '42501', null, 'anon cannot call current_invite');

select * from finish();
rollback;
