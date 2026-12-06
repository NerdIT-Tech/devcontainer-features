#!/usr/bin/env bash
set -euo pipefail

# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "opencode binary exists" command -v opencode
check "opencode binary is executable" test -x "$(command -v opencode)"
check "opencode --version works" opencode --version
major_version_at_least_2() {
  local major
  major="$(opencode --version | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 | cut -d. -f1)"
  [ "$major" -ge 2 ]
}

check "major version is at least 2" major_version_at_least_2

reportResults
