# Project map

## Folders
- `apps/client` - Flutter app for Android, iOS and Windows. Entry: `lib/main.dart`. Sign-in and account: `lib/account/`. Error reports: `lib/platform/error_reports.dart`. Tests against the local stack: `test_local/`.
- `apps/admin` - admin website (Phase 6, not created yet).
- `packages/core` - shared models (created when first needed).
- `supabase/` - local Supabase config, `migrations/` (schema, RLS, plan limits, account functions), `tests/database/` (pgTAP), `templates/` (code-only emails), `hosted/` (the few auth settings pushed to the hosted project).
- `evals/` - runnable checks from docs/PLAN.md section 7: SEC-1, the Phase 1 spikes, and Phase 3 `access1.mjs`, `plan1.mjs`, `guest1.mjs`, `guest2.mjs`, `account_client.ps1` (local stack; helpers in `evals/lib/`).
- `.gitleaks.toml` - secret scanner rules (defaults plus Supabase rules).
- `docs/` - plan, state, attempts, model log, decisions, learning notes, phase plans (`plans/`), setup steps for Ben (`setup/`).
- `.github/` - CI workflow and its scripts.
- `.githooks/` - local git hooks (secret check before commit).
- `.claude/agents/` - subagents: builder, reviewer, runner, scout, expert.

## The journey of one line
To be written in Phase 4, when the line actually travels:
finger -> input -> smoothing -> local render -> outbox -> live channel -> friend's screen.
