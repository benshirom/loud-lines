# Admin site: putting it online (Phase 6 step 11)

Needs Ben's OK before each part that touches the hosted project or Netlify (CLAUDE.md, Gate rules).
Nothing here deletes data. Secrets stay in C:\dev\secrets and are never printed.

## 1. Hosted database and auth (project lryqzlblhmaixhgjjmyd)
1. `supabase db push --dry-run` must list exactly these six migrations:
   20261220100000_admin_core, 20261220110000_admin_actions, 20261220120000_admin_delete_user,
   20261220130000_blocks, 20261220140000_admin_stats, 20261220150000_review_fixes. They add tables and functions; they change
   board_is_writable, plan_of, delete_my_account, give_content_consent and two Phase 3 update policies (same
   behaviour plus blocks, plan end dates, ticket removal, owner-only consent).
2. `supabase db push`, then `supabase migration list` must match.
3. `supabase config diff --workdir supabase/hosted` must show only the new `mfa.totp` lines, then push.
4. `supabase functions deploy admin`.
5. Stranger probe: admin_* functions refused for a normal user (evals/admin1.mjs is local only; a short hosted probe
   like evals/access1_public_hosted.mjs).

## 2. Ben as the first admin (done 2026-12-19)
There is no server secret key on this machine, so the row was added with
`supabase db query --workdir . --remote=lryqzlblhmaixhgjjmyd` (database password from C:\dev\secrets):
`insert into public.admin_users (user_id, note) select id, '...' from auth.users where lower(email) = lower('<email>') and not is_anonymous`.
make_admin.mjs still works where a secret key file exists. Then Ben signs in on the site with the email code and
connects an authenticator app right away.

## 3. Netlify (done 2026-12-19)
Project ll-admin-d5d82c4f on Ben's free team: https://ll-admin-d5d82c4f.netlify.app (noindex, CSP headers live).
Deploy: copy package.json, package-lock.json, index.html, tsconfig.json, netlify.toml, src, public into an empty
folder, write .env.production there with VITE_SUPABASE_URL and VITE_SUPABASE_KEY (public values from
C:\dev\secrets\supabase-client.json), then run the deploy command the Netlify connector gives (it builds on Netlify).
Netlify injects its own small "hud" script; the CSP blocks it, which is fine.
