-- Turns on Google sign-in: the Google OAuth clients (web and Android) exist and the hosted
-- project's Google provider is set (2026-12-19, docs/setup/google-sign-in.md).
-- Owns only the google_sign_in feature flag row. Read by the app's account screen.

update public.feature_flags
set enabled = true,
    note = 'On since 2026-12-19: Google OAuth clients exist (web + Android debug key).'
where key = 'google_sign_in';
