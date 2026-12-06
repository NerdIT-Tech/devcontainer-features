#!/usr/bin/env bash
set -euo pipefail

# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "opencode binary exists" command -v opencode
check "opencode binary is executable" test -x "$(command -v opencode)"
check "opencode --version works" opencode --version
check "major version is at least 2" sh -c 'major="$(opencode --version | cut -d. -f1)"; [ "$major" -ge 2 ]'

reportResults
