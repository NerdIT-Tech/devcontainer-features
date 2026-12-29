#!/usr/bin/env bash
set -euo pipefail

# Scenario test: a container rebuild runs onCreate.sh again on a volume that
# already holds data. Write through each symlink, run onCreate.sh a second time,
# and check that the data and the links are unchanged.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

uid_gid="$(id -u):$(id -g)"

check "/mnt/claude-cache is a mount, not a directory in the image" mountpoint -q "/mnt/claude-cache"
check "/mnt/claude-cache belongs to the remote user" test "$(stat -c %u:%g "/mnt/claude-cache")" = "$uid_gid"
echo persisted > "$HOME/.claude/marker"
check "a write to the Claude Code directory lands in the volume" grep -qx persisted "/mnt/claude-cache/marker"

check "onCreate.sh succeeds on a second run" /usr/local/share/claude-cache/onCreate.sh

check "Claude Code directory still symlinks to /mnt/claude-cache" test "$(readlink "$HOME/.claude")" = "/mnt/claude-cache"
check "Claude Code directory keeps its data" grep -qx persisted "$HOME/.claude/marker"
check "no nested symlink appears in /mnt/claude-cache" test ! -e "/mnt/claude-cache/$(basename "/mnt/claude-cache")"
check "no -old directory appears for the Claude Code directory" test ! -e "$HOME/.claude-old"

reportResults
