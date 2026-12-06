#!/usr/bin/env bash
set -euo pipefail

# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "opencode binary exists" command -v opencode
check "opencode binary is executable" test -x "$(command -v opencode)"
check "opencode --version works" opencode --version
check "version starts with 2" sh -c 'opencode --version | grep -Eq "^(opencode )?v?2\."'

reportResults
