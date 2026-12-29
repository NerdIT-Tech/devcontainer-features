#!/usr/bin/env bash
set -euo pipefail

# Scenario test: the image already has content at the path that onCreate.sh
# links (see existing_user_dir/Dockerfile). The content must survive in a
# "-old" directory, and the path must still become a symlink into the volume.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "build cache is a symlink" test -L "$HOME/.cache/go-build"
check "build cache symlinks to /mnt/go-build" test "$(readlink "$HOME/.cache/go-build")" = "/mnt/go-build"
check "build cache content from the image moves to the -old directory" grep -qx from-image "$HOME/.cache/go-build-old/entry"
check "build cache content from the image stays out of the volume" test ! -e "/mnt/go-build/entry"

check "module cache is a symlink" test -L "$HOME/go/pkg"
check "module cache symlinks to /mnt/go-pkg" test "$(readlink "$HOME/go/pkg")" = "/mnt/go-pkg"
check "module cache content from the image moves to the -old directory" grep -qx from-image "$HOME/go/pkg-old/entry"
check "module cache content from the image stays out of the volume" test ! -e "/mnt/go-pkg/entry"

reportResults
