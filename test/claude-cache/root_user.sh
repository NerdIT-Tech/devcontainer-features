#!/usr/bin/env bash
set -euo pipefail

# Scenario test: with root as the remote user, onCreate.sh takes the path that
# skips sudo, and the symlink belongs in root's home directory.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "the test runs as root" test "$(id -u)" -eq 0
check "root's .claude symlinks to /mnt/claude-cache" test "$(readlink /root/.claude)" = "/mnt/claude-cache"
check "/mnt/claude-cache belongs to root" test "$(stat -c %u:%g /mnt/claude-cache)" = "0:0"
check "the vscode user's home directory is untouched" test ! -e /home/vscode/.claude

reportResults
