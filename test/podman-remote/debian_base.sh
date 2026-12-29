#!/usr/bin/env bash
set -euo pipefail

# Scenario test: the Feature installs from apt, so check it on Debian as well as
# on the Ubuntu image that test.sh uses.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "the base image is Debian" grep -qx "ID=debian" /etc/os-release
check "podman --version works" podman --version
check "CONTAINER_HOST points to /tmp/podman.sock" test "${CONTAINER_HOST:-}" = "unix:///tmp/podman.sock"
check "podman uses the host socket" sh -c 'timeout 30 podman ps 2>&1 | grep -q "unix:///tmp/podman.sock"'

reportResults
