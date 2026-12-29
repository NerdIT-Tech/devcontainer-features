#!/usr/bin/env bash
set -euo pipefail

# Scenario test: scenarios.json sets XDG_DATA_HOME and XDG_CONFIG_HOME, so the
# symlinks must follow them instead of the default locations.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "data directory follows XDG_DATA_HOME" test "$(readlink /home/vscode/custom-data/opencode)" = "/mnt/opencode-data"
check "config directory follows XDG_CONFIG_HOME" test "$(readlink /home/vscode/custom-config/opencode)" = "/mnt/opencode-config"
check "nothing is created at the default data path" test ! -e "$HOME/.local/share/opencode"
check "nothing is created at the default config path" test ! -e "$HOME/.config/opencode"

reportResults
