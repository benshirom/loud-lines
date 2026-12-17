#!/usr/bin/env bash
# Installs the pinned Flutter version in CI, without a third-party action.
# Used by .github/workflows/ci.yml. Reads FLUTTER_VERSION and FLUTTER_COMMIT from the environment.
set -euo pipefail

dest="${RUNNER_TEMP}/flutter"
git clone --depth 1 --branch "${FLUTTER_VERSION}" https://github.com/flutter/flutter.git "$dest"

# A tag can be moved; the commit cannot. Stop if the tag no longer points at the pinned commit.
actual="$(git -C "$dest" rev-parse HEAD)"
if [ "$actual" != "${FLUTTER_COMMIT}" ]; then
  echo "Flutter tag ${FLUTTER_VERSION} points at $actual, expected ${FLUTTER_COMMIT}" >&2
  exit 1
fi

# Make flutter and dart available to the next steps of the job.
echo "$dest/bin" >> "$GITHUB_PATH"

"$dest/bin/flutter" --disable-analytics
"$dest/bin/flutter" --version
