-- pgTAP: the Google sign-in switch is on, Apple stays off, and nobody can flip switches.
-- Owns checks of migration 20261219100000_google_sign_in_on.sql.
-- Run with: supabase test db
begin;
select plan(4);

select is((select enabled from public.feature_flags where key = 'google_sign_in'), true,
  'google sign-in is on');
select is((select enabled from public.feature_flags where key = 'apple_sign_in'), false,
  'apple sign-in stays off');
set local role authenticated;
select throws_ok($$ update public.feature_flags set enabled = false where key = 'google_sign_in' $$,
  '42501', null, 'a signed-in user cannot turn it off');
reset role;
set local role anon;
select throws_ok($$ update public.feature_flags set enabled = false where key = 'google_sign_in' $$,
  '42501', null, 'nobody signed out can turn it off');

select * from finish();
rollback;
