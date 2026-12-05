#!/usr/bin/env bash
set -euo pipefail

# Negative test for an invalid `version` option.
#
# The devcontainer CLI cannot assert that a build fails: a scenario whose
# install.sh exits non-zero just fails the whole run. So this scenario builds
# with the default options, then checks the contract install.sh relies on to
# reject a bad version: it passes any non-numeric version straight to the
# upstream installer, under `set -euo pipefail`, so the build fails only if
# that installer exits non-zero and installs nothing for an unknown version.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

check "upstream installer exits non-zero for an invalid version" \
  bash -c "! (curl -fsSL https://opencode.ai/install | HOME='$scratch' VERSION=invalid-version-xyz bash -s -- --no-modify-path)"
check "upstream installer installs no binary for an invalid version" \
  test ! -e "$scratch/.opencode/bin/opencode"
check "default install still works" opencode --version

reportResults
