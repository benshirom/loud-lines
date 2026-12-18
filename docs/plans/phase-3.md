# Phase 3 plan: foundation

Written 2026-12-18 at the start of Phase 3 (docs/PLAN.md section 11). Branch `phase-3/foundation`.
Exit: ACCESS-1, PLAN-1, GUEST-1, GUEST-2. Who does what follows docs/PLAN.md section 7A.

| # | Step | Who | Check | Status |
|---|---|---|---|---|
| 1 | Merge Phase 2 (PR #12) after the required checks pass | Lead | 4 required checks green | done (squash 8ec61b1) |
| 2 | Local auth settings from decision 0007: guests on, "confirm email" on, codes live 10 min, every email template code-only, manual linking on, Google and Apple entries off | Lead | GUEST-1 eval reads the emails: code, no link | done |
| 3 | Migrations: profiles, boards, members, pages, operations; plans and limits; live channel and file policies; feature flags; account functions | Lead | `supabase db reset` applies cleanly | done |
| 4 | Database tests (pgTAP) and HTTP evals ACCESS-1, PLAN-1 (requests at once), GUEST-1, GUEST-2, plus mutation runs that must fail | Lead (writes), runner (re-runs) | `supabase test db`, `node evals/*.mjs` | done (65 db tests) |
| 5 | CI job "database tests": local stack in GitHub Actions, pgTAP tests and the four evals | Lead | the job is green on the PR | done |
| 6 | App: Supabase client with saved session, auth service (guest, email code, link email, GUEST-2 move, Google native, Apple behind the flag), account deletion and export calls | Lead | Dart tests against the local stack | done (4/4), plus a Windows end-to-end test |
| 7 | App screens: welcome (name), email code, account (link, sign out, delete, export) in direction A | builder (packet), Lead reviews | widget tests, layout and touch size on the new screens | done (32 tests) |
| 8 | Error tracking without drawing content or personal text: code ready, off until a DSN exists | Lead | test that a report carries no text or drawing data | done; real sending not verified (no DSN) |
| 9 | Hosted project: same auth settings and the migrations, after a printed diff | Lead | settings read back from the hosted project | settings done; templates refused (needs SMTP); migrations wait for the merge |
| 10 | Close: reviewer, EVAL_REPORT, learning note, STATE.md, PR | reviewer, Lead | reviewer 0 Critical / 0 Major open | done: 0 Critical, 2 Major fixed, 9 Minor fixed or written down |

Needs Ben (not a gate, but only he can do it):
- Google sign-in: steps in docs/setup/google-sign-in.md. Create the OAuth clients (web, Android with the debug and release SHA-1, iOS) in the
  Google Cloud project behind Firebase "loud-lines-app", then put the ids in Supabase. Until then
  Google sign-in is built but **not verified**, and the `google_sign_in` flag stays off.
- Apple sign-in: waits for the paid Apple account (Gate B, Phase 7). Built behind the `apple_sign_in` flag.

Known limits carried to later phases:
- PLAN-2 (Phase 4): a GUEST-2 move or a downgrade can leave a user with more boards than the plan allows.
  Nothing is deleted; Phase 4 makes the extra boards view-only.
- Files of a deleted board stay in storage until the Phase 4 clean-up job (the database cannot delete them).
- Abandoned-guest clean-up runs nightly (pg_cron); first real run happens on the hosted project.
