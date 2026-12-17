#!/usr/bin/env bash
# SEC-1 eval: proves the secret scanner catches this project's own kinds of secrets.
# Builds fake secrets at runtime (so none sit in the repo), runs gitleaks on each,
# and fails if any is missed. Used by CI (.github/workflows/ci.yml) and locally.
# Usage: evals/sec1_secret_rules.sh [path-to-gitleaks]
set -uo pipefail

gitleaks_bin="${1:-gitleaks}"
repo_root="$(cd "$(dirname "$0")/.." && pwd)"
config="$repo_root/.gitleaks.toml"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Random filler so the fakes look like real values (gitleaks skips low-entropy text).
rand() { LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c "$1"; }

# name|content. Each line must be detected.
# Every sample is split with "" so this file itself never contains a matching string
# (otherwise the pre-commit hook and CI would block this very file).
cases=(
  "supabase-db-url|DATABASE_URL=postgresql:/""/postgres.abcdefghijklmnopqrst:$(rand 24)@aws-0-eu-central-1.pooler.supabase.com:6543/postgres"
  "supabase-secret-key|SUPABASE_KEY=sb_""secret_$(rand 32)"
  "db-password-quoted|db_""password = \"$(rand 20)\""
  "db-password-env|SUPABASE_DB_""PASSWORD=$(rand 28)"
  # Low-entropy values: the default generic rule misses these, the project rules must not.
  "db-url-plain-password|postgresql:/""/postgres.x:PASS1234@h.pooler.supabase.com:6543/postgres"
  "secret-key-plain|sb_""secret_aaaaaaaaaaaaaaaaaaaa"
  "db-password-plain|db_""password = \"hunter22\""
)

failed=0
for case in "${cases[@]}"; do
  name="${case%%|*}"
  content="${case#*|}"
  dir="$work/$name"
  mkdir -p "$dir"
  printf '%s\n' "$content" > "$dir/sample.txt"
  if "$gitleaks_bin" dir "$dir" --config "$config" --no-banner --redact --exit-code 1 >/dev/null 2>&1; then
    echo "MISSED: $name"
    failed=1
  else
    echo "caught: $name"
  fi
done

if [ "$failed" -ne 0 ]; then
  echo "SEC-1 secret rules: FAIL"
  exit 1
fi
echo "SEC-1 secret rules: PASS (${#cases[@]} cases)"
