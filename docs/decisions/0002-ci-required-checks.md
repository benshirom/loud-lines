# 0002: Required CI checks on main

Date: 2026-12-18. Status: accepted.

## Decision
`main` requires a pull request and these checks: `secret scan`, `format, analyze, test`,
`build android`, `build windows`. Admins are included, force pushes and deletion are blocked,
history stays linear.

`build ios (no signing)` runs on every pull request but is **not required**.

## Why
On the first run GitHub could not give us a macOS runner for 15 minutes
("not acquired ... capacity constraints") and cancelled the job. That was not our code.
If the iOS check were required, a GitHub capacity problem would block all work on Android and Windows,
which the plan puts first.

## Guard
iOS must still pass before the Apple payment (plan section 3) and before Phase 7.
A red or cancelled iOS job is checked in every phase report. If it fails because of our code,
it is treated as Major.

## Also set
- Secret scanning and push protection on. Push protection test: a correctly formatted fake GitHub token
  was rejected on push with GH013 (2026-12-18).
- Private vulnerability reporting and Dependabot alerts on.
- GitHub's generic secret patterns ("non-provider patterns") could not be enabled on this repo
  (the setting stays disabled). Our own `.gitleaks.toml` rules cover Supabase secrets instead,
  proven by `evals/sec1_secret_rules.sh` in CI.
- Only GitHub-owned actions are allowed, and the repo requires actions pinned by full commit SHA.
  Checkout runs with `persist-credentials: false`. Flutter in CI is checked against the tag's commit.
- Workflow token is read-only by default. Pull requests from all outside contributors need approval
  before their workflows run. CI uses `pull_request`, never `pull_request_target`, and uses no secrets.
