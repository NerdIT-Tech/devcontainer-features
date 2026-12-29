#!/usr/bin/env bash
set -euo pipefail

# Scenario test: a container rebuild runs onCreate.sh again on a volume that
# already holds data. Write through each symlink, run onCreate.sh a second time,
# and check that the data and the links are unchanged.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

uid_gid="$(id -u):$(id -g)"

check "/mnt/opencode-data is a mount, not a directory in the image" mountpoint -q "/mnt/opencode-data"
check "/mnt/opencode-data belongs to the remote user" test "$(stat -c %u:%g "/mnt/opencode-data")" = "$uid_gid"
echo persisted > "$HOME/.local/share/opencode/marker"
check "a write to the data directory lands in the volume" grep -qx persisted "/mnt/opencode-data/marker"

check "/mnt/opencode-config is a mount, not a directory in the image" mountpoint -q "/mnt/opencode-config"
check "/mnt/opencode-config belongs to the remote user" test "$(stat -c %u:%g "/mnt/opencode-config")" = "$uid_gid"
echo persisted > "$HOME/.config/opencode/marker"
check "a write to the config directory lands in the volume" grep -qx persisted "/mnt/opencode-config/marker"

check "onCreate.sh succeeds on a second run" /usr/local/share/opencode-data/onCreate.sh

check "data directory still symlinks to /mnt/opencode-data" test "$(readlink "$HOME/.local/share/opencode")" = "/mnt/opencode-data"
check "data directory keeps its data" grep -qx persisted "$HOME/.local/share/opencode/marker"
check "no nested symlink appears in /mnt/opencode-data" test ! -e "/mnt/opencode-data/$(basename "/mnt/opencode-data")"
check "no -old directory appears for the data directory" test ! -e "$HOME/.local/share/opencode-old"

check "config directory still symlinks to /mnt/opencode-config" test "$(readlink "$HOME/.config/opencode")" = "/mnt/opencode-config"
check "config directory keeps its data" grep -qx persisted "$HOME/.config/opencode/marker"
check "no nested symlink appears in /mnt/opencode-config" test ! -e "/mnt/opencode-config/$(basename "/mnt/opencode-config")"
check "no -old directory appears for the config directory" test ! -e "$HOME/.config/opencode-old"

reportResults
