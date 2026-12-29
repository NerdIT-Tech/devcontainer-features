#!/usr/bin/env bash
set -euo pipefail

# Scenario test: scenarios.json sets XDG_CACHE_HOME and GOPATH, so the symlinks
# must follow them instead of the default locations.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "build cache follows XDG_CACHE_HOME" test "$(readlink /home/vscode/custom-cache/go-build)" = "/mnt/go-build"
check "module cache follows GOPATH" test "$(readlink /home/vscode/custom-gopath/pkg)" = "/mnt/go-pkg"
check "nothing is created at the default build cache path" test ! -e "$HOME/.cache/go-build"
check "nothing is created at the default GOPATH" test ! -e "$HOME/go"

reportResults
