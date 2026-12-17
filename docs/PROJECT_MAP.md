# Project map

## Folders
- `apps/client` - Flutter app for Android, iOS and Windows. Entry: `lib/main.dart`.
- `apps/admin` - admin website (Phase 6, not created yet).
- `packages/core` - shared models (created when first needed).
- `supabase/` - Supabase CLI config now; migrations, RLS policies, Edge Functions in Phase 3.
- `evals/` - runnable checks from docs/PLAN.md section 7. Now: `sec1_secret_rules.sh` (SEC-1).
- `.gitleaks.toml` - secret scanner rules (defaults plus Supabase rules).
- `docs/` - plan, state, attempts, model log, decisions, learning notes.
- `.github/` - CI workflow and its scripts.
- `.githooks/` - local git hooks (secret check before commit).
- `.claude/agents/` - subagents: builder, reviewer, runner, scout, expert.

## The journey of one line
To be written in Phase 4, when the line actually travels:
finger -> input -> smoothing -> local render -> outbox -> live channel -> friend's screen.
