#!/usr/bin/env bash
# Installs the pinned Flutter version in CI, without a third-party action.
# Used by .github/workflows/ci.yml. Reads FLUTTER_VERSION from the environment.
set -euo pipefail

dest="${RUNNER_TEMP}/flutter"
git clone --depth 1 --branch "${FLUTTER_VERSION}" https://github.com/flutter/flutter.git "$dest"

# Make flutter and dart available to the next steps of the job.
echo "$dest/bin" >> "$GITHUB_PATH"

"$dest/bin/flutter" --disable-analytics
"$dest/bin/flutter" --version
