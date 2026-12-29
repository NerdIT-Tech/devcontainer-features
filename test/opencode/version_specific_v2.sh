#!/usr/bin/env bash
set -euo pipefail

# Scenario test: an exact 2.x version, without a "v" prefix, must install
# exactly that release. install_script.sh covers the choice of installer.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "version is exactly 2.6.1" test "$(opencode --version | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1)" = "2.6.1"

reportResults
