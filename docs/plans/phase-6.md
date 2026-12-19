# Phase 6 plan: admin site

Written 2026-12-19 at the start of Phase 6 (docs/PLAN.md section 11). Branch `phase-6/admin-site`, from main at 1cb50e1.
Exit: ADMIN-1, and proof that a normal user calling the admin functions directly is refused.
Builds on: decision 0010 (schema, RLS, plans, account deletion hand-over), 0011 (operations), 0015 (devices).
Who does what: PLAN.md section 7A. Permissions, audit log and server functions are core areas: the Lead writes them.
The builder makes the site's tables, forms, filters and charts from task packets.
Status: approved by Ben 2026-12-19 (Netlify, plain TypeScript site, block a person as assumed). Design: decision 0016.

## Shape (to be fixed in decision 0016, step 1)
- **All power lives in the database and in Edge Functions.** The site holds only the public project URL and the
  public key, like the app. A stolen copy of the site, or a normal user calling the API, gets nothing.
- **Admin = a row in `admin_users` AND a two-step session.** Admins sign in with an email code (no passwords, as in
  the app) and then a code from an authenticator app (Supabase Auth TOTP). Every admin function checks on the server
  `private.is_admin()`: the caller is in `admin_users`, is not disabled, and the token says `aal = 'aal2'`.
  An admin with only the email step is refused like a stranger.
- **Every admin action is one server function that writes its audit row in the same transaction.** If the audit
  write fails, the action does not happen. Reading lists is logged too when it shows personal data.
- **The audit log cannot be edited:** no update or delete grant for anyone, plus a trigger that refuses update,
  delete and truncate even for the service role. Only the admin functions add rows.
- **Actions that need the service role** (ban a sign-in, delete an auth user) go through one Edge Function `admin`,
  which first checks the caller's own token with `is_admin()`, then acts, then writes the audit row.
- **Privacy:** board content (lines, photos, history) opens only through `admin_open_board(board, reason)`, which
  needs an open report on that board or the owner's recorded consent. Each opening is logged with the reason.
  All other lists show names, counts and dates, never drawings.

## New tables (migrations)
`admin_users`, `admin_audit_log`, `reports`, `support_tickets`, `account_blocks` (an admin blocks a user),
`person_blocks` (a user blocks another user), `board_blocks` (an admin blocks a board), `content_consents`,
`app_config` (minimum app version per platform). RLS on all. Existing `feature_flags` and `plans` get admin edit
functions; the app's read paths do not change.

## Steps

| # | Step | Who | Check | Status |
|---|---|---|---|---|
| 1 | Plan and decision 0016 (shape above, block meanings, what "usage" can really show) | Lead | - | done (decision 0016) |
| 2 | Migration: `admin_users`, `admin_audit_log` (append only), `private.is_admin()` with aal2, audit helper | Lead | pgTAP: audit update/delete/truncate refused for every role; is_admin false without aal2, disabled admin, or row | done: migration 20261220100000 (also admin_whoami, admin_list_audit, first action admin_set_feature_flag); pgTAP +26 (256 total); mutations "no aal2 check" (6 checks fail) and "update/delete trigger off" fail it. TOTP on in local config (decision 0016). Hosted: not yet (step 11) |
| 3 | Migration: admin functions for users (search, block, unblock, device and account status), plans (change, gift with end date, trial, edit limits), feature switches, minimum app version, reports and board block, support tickets, content opening with its rule | Lead | pgTAP per function: anon, normal user, admin aal1 refused; admin aal2 passes and adds exactly one audit row | done: migration 20261220110000 (tables account_blocks, board_blocks, reports, support_tickets, content_consents, app_config; plan end dates; 17 admin functions; user functions report_content, open_support_ticket, give/revoke_content_consent with daily limits); pgTAP +122 (378 total), including a check that the refusal list covers every admin_* function; mutations (open without report/consent, gift never ends, close_ticket without admin check) each fail it. Photos in admin_open_board: not yet (needs storage access, step 4). Hosted: not yet |
| 4 | Edge Function `admin`: ban and unban sign-in, delete a user on request (same hand-over as `delete_my_account`, then delete the auth user) | Lead | eval on the local stack; mutation runs (no aal2 check, no audit row) must fail | done: Edge Function supabase/functions/admin (ban_user, unban_user, open_board with 10-minute photo links); delete on request moved into the database (migration 20261220120000: private.remove_account shared with delete_my_account, admin_delete_user with email confirm; pgTAP 391). evals/admin_function.mjs ADMIN-FN PASS 20/20 (admin-fn-2026-12-19T18-47-51.json), in CI; mutation "ban without the database check" fails 5 checks. Hosted: not yet |
| 5 | Server enforcement of blocks: a blocked account cannot write (operations, joins, invites, uploads); a blocked board is view-only for all; a person block removes them from my owned boards and stops them joining again | Lead | pgTAP; ACCESS-1 extended | done: migration 20261220130000 (board and account blocks inside private.board_is_writable, which every write path uses; guards on new boards and new members; person_blocks with block_person / unblock_person); pgTAP phase6_blocks (423 total); mutations (no board block, no account block, no person block on join) each fail it. ACCESS-1 not extended (pgTAP covers it). Known gap: live point previews (never saved) are not checked; a banned token lives up to 1 h |
| 6 | ADMIN-1 eval (`evals/admin1.mjs`): call every admin function and the `admin` Edge Function as anon, normal user, admin aal1, admin aal2; check refusals, audit rows, and that the log cannot be changed | Lead | ADMIN-1 PASS; added to CI | done: evals/admin1.mjs ADMIN-1 PASS 105/105 (admin1-2026-12-19T18-52-29.json): 18 admin functions (list read from the API, so a new one fails the run) refused for no token, a normal user with a second step, a one-step admin and the server key; a two-step admin passes; one audit row per logged action; audit log and admin_users unchangeable through the API. In CI. Mutation "no aal2" fails 20 checks. The Edge Function part is ADMIN-FN |
| 7 | Admin site skeleton: sign-in (email code, then authenticator code, first-time QR enrolment), layout, Hebrew and English, own look from the design tokens (not a stock dashboard) | Lead (sign-in), builder (layout) | build; sign-in on the local stack | done: apps/admin (Vite 8 + TypeScript 7 + supabase-js, no framework); sign-in by email code then TOTP (QR setup on first visit); app inks and fonts; CSP and noindex headers for Netlify; scripts/make_admin.mjs is the only way to add an admin. Hand check on the local stack 2026-12-19: both sign-in steps, Hebrew and English. CI job "admin site build and test" |
| 8 | Site pages: Users, Plans, Reports, Support, System, Audit log (tables, forms, filters, charts) | builder, from packets | build; page tests against the local stack | done by the Lead (the builder was blocked by its old worktree, see MODEL_LOG): users, plans, reports (open board with photo links, block board, close), support (ticket, device, close, open user), system, log. Build strict, 5 unit tests. Hand check on the local stack: search, plan gift, block through the function, open a reported board (photo link loads), log shows the opening with its reason. Not covered by automatic page tests |
| 9 | System page data: our own counts (active users, boards, operations per day, live batches estimate vs. the Realtime quota, cost estimate); errors from Sentry if a read-only token is set; feature switches; minimum app version | Lead (server side), builder (page) | numbers match SQL counts on the local stack | done: migration 20261220140000 (admin_system_stats, admin_settings with Supabase quota numbers checked 2026-12-19: Free 2M, Pro 5M, 2.50 USD per million above; admin_set_setting). Realtime is an upper estimate (live batches are not stored). Errors: a pointer to Sentry, no Sentry API (needs a token). pgTAP 436 |
| 10 | In the app: report content (board or page, short note), block a person (from the members list), contact support (text plus device and app status attached), "please update" screen below the minimum version | builder (screens), Lead (calls and rules) | widget tests; RTL-1 and A11Y-1 on the new screens | done by the Lead: members page has Block and Report per person (anyone, not only the owner) and "Report this board", each with a confirm step that says what happens; account page has "Contact support" (message box, device type, OS, app version and language attached; 5 a day); "Update needed" page when app_config says this build is too old (a failed read never blocks). lib/app_version.dart with a test that it equals pubspec.yaml. App tests 565 pass, analyze and format clean; members layout and A11Y checks pass with the new buttons. NOT verified: these app calls end to end on the local stack (the server functions are covered by pgTAP), and on a real phone |
| 11 | Hosted: push migrations, deploy `admin`, publish the site, make Ben the first admin and enrol his authenticator | Lead, with Ben's OK | `migration list`; stranger probe on hosted; Ben signs in with both steps | done 2026-12-19 with Ben's OK ("לבצע"): dry run listed exactly the 6 Phase 6 migrations; pushed; migration list matches. Hosted TOTP was already on (config diff: 0 updates). admin function deployed. evals/admin1_hosted.mjs: 53/53 (no token and a guest refused by all 21 admin functions, the function and the admin tables). Netlify project ll-admin-d5d82c4f live with CSP and noindex. Ben added as the only admin. NOT verified: Ben's own sign-in and authenticator setup on the live site |
| 12 | Close: reviewer, EVAL_REPORT, STATE.md, PR | reviewer, Lead | 0 Critical / 0 Major open | review 2026-12-19: 0 Critical, 3 Major, 7 Minor; all Major fixed (migration 20261220150000, pgTAP 454, ADMIN-1 120/120, ADMIN-FN 20/20), Minors fixed except m6 parts (no unblock in the app, reports without note or page: written in decision 0016). EVAL_REPORT "Phase 6" written. No reviewer re-check of the fixes yet. PR not opened (waits for Ben) |

## Assumptions (Ben may change them)
- **Block a person (in the app):** the blocked person is removed from boards I own and cannot join them again.
  On someone else's board I cannot remove them; I can leave or report. Their lines are not hidden (the board stays
  the same for everyone).
- **Block a user (admin):** sign-in banned and all writes refused on the server; nothing is deleted. Unblock undoes it.
- **Delete on request:** same hand-over as the user's own delete (boards go to the longest-standing member).
  Running it on a real person's account is Gate D.
- **Gift and trial:** a plan with an end date; at the end the user goes back to plan 1 and extra boards become
  view-only (PLAN-2 rule), nothing deleted.
- **Usage numbers** come from our own tables. Supabase's own usage needs a personal access token; not in this phase
  unless Ben wants it.
- **Admins** are added only by a script run by Ben (never from the site), so a taken-over admin cannot add others.

## Needs Ben
- Answered 2026-12-19: Netlify, plain TypeScript (Vite + supabase-js).
- An authenticator app on his phone for the second step.
- OK before anything changes on the hosted project (step 11), and before the site goes online (step 11).

## Gates in this phase
- Gate C: the site is only for Ben, so it is not "reaching other people"; the in-app report and support screens
  reach others only in Phase 7.
- Gate D: deleting a real user's account from the site.
- Gate B: none expected (Netlify free plan, Supabase TOTP is free). Any paid add-on stops for Gate B.
