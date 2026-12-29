#!/usr/bin/env bash
set -euo pipefail

# Scenario test: a container rebuild runs onCreate.sh again on a volume that
# already holds data. Write through each symlink, run onCreate.sh a second time,
# and check that the data and the links are unchanged.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

uid_gid="$(id -u):$(id -g)"

check "/mnt/go-build is a mount, not a directory in the image" mountpoint -q "/mnt/go-build"
check "/mnt/go-build belongs to the remote user" test "$(stat -c %u:%g "/mnt/go-build")" = "$uid_gid"
echo persisted > "$HOME/.cache/go-build/marker"
check "a write to the build cache lands in the volume" grep -qx persisted "/mnt/go-build/marker"

check "/mnt/go-pkg is a mount, not a directory in the image" mountpoint -q "/mnt/go-pkg"
check "/mnt/go-pkg belongs to the remote user" test "$(stat -c %u:%g "/mnt/go-pkg")" = "$uid_gid"
echo persisted > "$HOME/go/pkg/marker"
check "a write to the module cache lands in the volume" grep -qx persisted "/mnt/go-pkg/marker"

check "onCreate.sh succeeds on a second run" /usr/local/share/go-cache/onCreate.sh

check "build cache still symlinks to /mnt/go-build" test "$(readlink "$HOME/.cache/go-build")" = "/mnt/go-build"
check "build cache keeps its data" grep -qx persisted "$HOME/.cache/go-build/marker"
check "no nested symlink appears in /mnt/go-build" test ! -e "/mnt/go-build/$(basename "/mnt/go-build")"
check "no -old directory appears for the build cache" test ! -e "$HOME/.cache/go-build-old"

check "module cache still symlinks to /mnt/go-pkg" test "$(readlink "$HOME/go/pkg")" = "/mnt/go-pkg"
check "module cache keeps its data" grep -qx persisted "$HOME/go/pkg/marker"
check "no nested symlink appears in /mnt/go-pkg" test ! -e "/mnt/go-pkg/$(basename "/mnt/go-pkg")"
check "no -old directory appears for the module cache" test ! -e "$HOME/go/pkg-old"

reportResults
