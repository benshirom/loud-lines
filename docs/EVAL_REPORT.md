# Eval report

Thresholds and IDs: docs/PLAN.md section 7.

## Phase 0 (2026-12-18)

Only SEC-1 applies in Phase 0. All other evals start in later phases.

| ID | Result | Threshold | Evidence | Change since previous phase |
|---|---|---|---|---|
| SEC-1 (secrets) | pass | no secrets in repo or history | CI `secret scan` (gitleaks over full history with .gitleaks.toml); push protection rejected a fake GitHub token (GH013); local pre-commit hook blocked a fake AWS key | first run |
| SEC-1 (scanner coverage) | pass, 7 of 7 | every project secret kind is caught | `evals/sec1_secret_rules.sh`: Supabase DB URL with password, sb_secret_ key, DB password assignments, random and low-entropy values. Was 1 of 4 missed with default rules (reviewer finding, docs/ATTEMPTS.md) | new |
| SEC-1 (dependencies) | pass (trivial) | no high-severity issue without a written decision | app has no third-party runtime dependencies yet; Dependabot alerts on | first run |

## Phase 0 exit gate

| Item | Result | Evidence |
|---|---|---|
| Empty app runs on Android | pass (emulator, API 36) | docs/evidence/phase-0/android-empty-app.png |
| Empty app runs on Windows | pass | docs/evidence/phase-0/windows-empty-app.png |
| iOS compiles in CI | pass (simulator build, no signing) | CI run 50175464024, job `build ios (no signing)` |
| All checks green | pass | CI run 50175464024 |
| A test secret is blocked | pass | see SEC-1 |

Not verified in Phase 0: the app on Ben's real phone (Phase 1, spike S1).
