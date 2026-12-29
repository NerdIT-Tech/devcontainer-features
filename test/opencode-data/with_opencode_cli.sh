#!/usr/bin/env bash
set -euo pipefail

# Scenario test: install the opencode Feature next to opencode-data. The CLI
# itself must use the linked directories, so that its state reaches the volume.
# The version is pinned to keep the output of "debug paths" stable.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

# reports_path <name> <path>: succeed if "debug paths" prints that path.
reports_path() {
  opencode debug paths | grep -Eq "^$1 +$2\$"
}

check "the data volume starts empty" test -z "$(ls -A /mnt/opencode-data)"
check "opencode runs" opencode debug paths
check "opencode reports the linked data directory" reports_path data "$HOME/.local/share/opencode"
check "opencode reports the linked config directory" reports_path config "$HOME/.config/opencode"
check "opencode writes its state to the data volume" test -n "$(ls -A /mnt/opencode-data)"
check "the data directory is still a symlink" test -L "$HOME/.local/share/opencode"

reportResults
