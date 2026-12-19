# Loud Lines: rules for Claude

The full plan is `docs/PLAN.md`. Read the current phase there before working.

## Every session
- Start: read `docs/STATE.md`, `docs/ATTEMPTS.md` and the current phase in `docs/PLAN.md`.
- End: update `docs/STATE.md`.
- Talk to Ben in Hebrew. Code, comments, commits and file names in simple English.

## Language with Ben (always)
- Every reply, progress note, interim message, summary and explanation to Ben is in plain, easy Hebrew,
  from the first line of the session to the last. This includes short notes between tool calls and
  task list steps. Never drift back to English mid-session.
- Code, identifiers, file paths, commands, commit messages and PR text stay in English, as the repo does.
- Any sub-session or agent that writes to Ben gets this rule in its brief.
- Never claim something works without running it. Write "not verified" otherwise.

## Gates (stop and ask Ben)
A after Phase 1 spike. B before any payment. C before anything reaches other people.
D before deleting or migrating real user data. Details: `docs/PLAN.md` section 3.

## Code
- Every file starts with 2-3 lines: what it does, what it owns, who uses it.
- Every class and function: one short plain sentence. Comment only hard parts inside.
- Clear names, short functions, no clever tricks.
- Database changes only as versioned migrations in `supabase/migrations`, tested locally first.
- RLS on every table. Limits enforced on the server, never only in the app.

## Secrets
- Never ask Ben to paste a secret in chat. Never print one.
- Secrets live in GitHub Secrets, Supabase secrets or ignored local files.
- Workflows started by outside pull requests never get secrets.

## Fix loop (`docs/PLAN.md` section 7)
Reproduce with a failing check -> explain cause -> smallest fix -> compare -> keep or revert -> log in `docs/ATTEMPTS.md`.
After 3 failed attempts: stop, write two alternative designs, choose one.
Never delete, skip or weaken a check to make it pass.

## Models (`docs/PLAN.md` section 7A)
- Lead (main session) writes core areas: sync, RLS, auth, invites, plans, migrations,
  drawing and rendering, Windows pane, widget update path, visual direction.
- Delegate with a full task packet to `builder`, `runner`, `scout`. `reviewer` closes every phase.
- `expert` only under the expert rule. Do not override agent models per call.
- Log delegated work in `docs/MODEL_LOG.md`.

## Local machine (Windows)
- Repo: `C:\dev\loud-lines`. Flutter SDK: `C:\dev\flutter`. Supabase CLI: `C:\dev\tools\supabase`.
- `PUB_CACHE=C:\dev\pub-cache` and `GRADLE_USER_HOME=C:\dev\gradle`, because the Windows
  user folder has a Hebrew name, which breaks some Android build tools.

## Links
- State: `docs/STATE.md` | Attempts: `docs/ATTEMPTS.md` | Model log: `docs/MODEL_LOG.md`
- Decisions: `docs/decisions/` | Map: `docs/PROJECT_MAP.md` | Evals: `docs/EVAL_REPORT.md`
