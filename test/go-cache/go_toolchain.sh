#!/usr/bin/env bash
set -euo pipefail

# Scenario test: use the real Go toolchain. The Go image sets GOPATH=/go, which
# is outside the home directory. Go itself must report cache paths that resolve
# into the volumes, and a build and a module download must fill them.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cat > "$work/go.mod" <<'EOF'
module example.com/cachetest

go 1.21
EOF
cat > "$work/main.go" <<'EOF'
package main

func main() {}
EOF

check "GOCACHE resolves to /mnt/go-build" test "$(readlink -f "$(go env GOCACHE)")" = "/mnt/go-build"
check "go build succeeds" go -C "$work" build -o app .
check "go build fills the build-cache volume" test -n "$(find /mnt/go-build -type f -name '*-d' -print -quit)"

check "GOMODCACHE resolves into /mnt/go-pkg" test "$(readlink -m "$(go env GOMODCACHE)")" = "/mnt/go-pkg/mod"
check "go mod download succeeds" go -C "$work" mod download golang.org/x/sync@v0.7.0
check "go mod download fills the module-cache volume" test -d /mnt/go-pkg/mod/golang.org/x/sync@v0.7.0

reportResults
