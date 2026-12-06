#!/usr/bin/env bash
# Fixture-based tests for scripts/check-lib-sync.sh (issue #53).
# Each case builds a throwaway repository tree and checks only the script's
# exit status and output.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
check="$here/../check-lib-sync.sh"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

failures=0
pass() { printf 'ok   - %s\n' "$1"; }
fail() { printf 'FAIL - %s\n' "$1"; failures=$((failures + 1)); }

# new_repo <name>: create a fixture repository with a shared library.
new_repo() {
  local root="$work/$1"
  mkdir -p "$root/lib" "$root/src"
  printf '# shared helpers\nlink_mount() { :; }\n' >"$root/lib/volume-mount.sh"
  printf '%s\n' "$root"
}

# add_copy <root> <id> [content]: add a Feature copy of the library. Without
# content, the copy matches lib/volume-mount.sh.
add_copy() {
  local root="$1" id="$2"
  mkdir -p "$root/src/$id"
  if [ "$#" -ge 3 ]; then
    printf '%s\n' "$3" >"$root/src/$id/volume-mount.sh"
  else
    cp "$root/lib/volume-mount.sh" "$root/src/$id/volume-mount.sh"
  fi
}

repo="$(new_repo matching)"
add_copy "$repo" alpha
add_copy "$repo" beta
if "$check" "$repo" >/dev/null 2>&1; then
  pass "matching copies exit 0"
else
  fail "matching copies exit 0"
fi

repo="$(new_repo drifted)"
add_copy "$repo" alpha
add_copy "$repo" beta 'link_mount() { echo edited; }'
if output="$("$check" "$repo" 2>&1)"; then
  fail "a drifted copy exits non-zero"
else
  pass "a drifted copy exits non-zero"
fi
if grep -qF "src/beta/volume-mount.sh" <<<"$output"; then
  pass "output names the drifted copy"
else
  fail "output names the drifted copy: $output"
fi
if grep -qF "src/alpha/volume-mount.sh" <<<"$output"; then
  fail "output omits the matching copy: $output"
else
  pass "output omits the matching copy"
fi
if grep -qF "mise run sync-lib" <<<"$output"; then
  pass "output tells the maintainer to run sync-lib"
else
  fail "output tells the maintainer to run sync-lib: $output"
fi

repo="$(new_repo missing-lib)"
add_copy "$repo" alpha
rm "$repo/lib/volume-mount.sh"
if "$check" "$repo" >/dev/null 2>&1; then
  fail "a missing lib/volume-mount.sh exits non-zero"
else
  pass "a missing lib/volume-mount.sh exits non-zero"
fi

repo="$(new_repo no-copies)"
mkdir -p "$repo/src/alpha"
if "$check" "$repo" >/dev/null 2>&1; then
  pass "no Feature copies exit 0"
else
  fail "no Feature copies exit 0"
fi

if [ "$failures" -gt 0 ]; then
  printf '%d test(s) failed\n' "$failures"
  exit 1
fi
printf 'all tests passed\n'
