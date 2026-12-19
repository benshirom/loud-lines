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

## 2. Ben as the first admin
1. Ben signs in once in the app with his email (so the account exists).
2. `node apps/admin/scripts/make_admin.mjs --url https://lryqzlblhmaixhgjjmyd.supabase.co --key-file C:\dev\secrets\<server key file> --email <Ben's email>`
3. Ben opens the site, signs in with the email code, scans the QR code with an authenticator app, types the code.
   Do this right away: until the authenticator is connected, anyone who can read Ben's email could connect theirs first.

## 3. Netlify (free plan)
1. New site from apps/admin: build `npm ci && npm run build`, publish `dist`.
2. Environment: `VITE_SUPABASE_URL=https://lryqzlblhmaixhgjjmyd.supabase.co`, `VITE_SUPABASE_KEY=<publishable key>`
   (both public; the same values ship in the app).
3. The site address stays private (noindex headers in public/_headers). Only Ben uses it, so Gate C is not reached.
