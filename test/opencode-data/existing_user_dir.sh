#!/usr/bin/env bash
set -euo pipefail

# Scenario test: the image already has content at the path that onCreate.sh
# links (see existing_user_dir/Dockerfile). The content must survive in a
# "-old" directory, and the path must still become a symlink into the volume.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "data directory is a symlink" test -L "$HOME/.local/share/opencode"
check "data directory symlinks to /mnt/opencode-data" test "$(readlink "$HOME/.local/share/opencode")" = "/mnt/opencode-data"
check "data directory content from the image moves to the -old directory" grep -qx from-image "$HOME/.local/share/opencode-old/state.json"
check "data directory content from the image stays out of the volume" test ! -e "/mnt/opencode-data/state.json"

check "config directory is a symlink" test -L "$HOME/.config/opencode"
check "config directory symlinks to /mnt/opencode-config" test "$(readlink "$HOME/.config/opencode")" = "/mnt/opencode-config"
check "config directory content from the image moves to the -old directory" grep -qx from-image "$HOME/.config/opencode-old/opencode.json"
check "config directory content from the image stays out of the volume" test ! -e "/mnt/opencode-config/opencode.json"

reportResults
