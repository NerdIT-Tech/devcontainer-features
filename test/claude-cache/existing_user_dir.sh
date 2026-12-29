#!/usr/bin/env bash
set -euo pipefail

# Scenario test: the image already has content at the path that onCreate.sh
# links (see existing_user_dir/Dockerfile). The content must survive in a
# "-old" directory, and the path must still become a symlink into the volume.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "Claude Code directory is a symlink" test -L "$HOME/.claude"
check "Claude Code directory symlinks to /mnt/claude-cache" test "$(readlink "$HOME/.claude")" = "/mnt/claude-cache"
check "Claude Code directory content from the image moves to the -old directory" grep -qx from-image "$HOME/.claude-old/settings.json"
check "Claude Code directory content from the image stays out of the volume" test ! -e "/mnt/claude-cache/settings.json"

reportResults
