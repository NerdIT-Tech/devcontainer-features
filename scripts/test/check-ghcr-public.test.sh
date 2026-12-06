#!/usr/bin/env bash
# Fixture-based tests for scripts/check-ghcr-public.sh (issue #52).
# Each case builds a throwaway repository tree, points the script at a fake
# registry on localhost through GHCR_URL, and checks only the script's stdout
# and exit status. The tests need no network access.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
check="$here/../check-ghcr-public.sh"

work="$(mktemp -d)"
server_pid=""
cleanup() {
  if [ -n "$server_pid" ]; then kill "$server_pid" 2>/dev/null || true; fi
  rm -rf "$work"
}
trap cleanup EXIT

failures=0
pass() { printf 'ok   - %s\n' "$1"; }
fail() { printf 'FAIL - %s\n' "$1"; failures=$((failures + 1)); }

# --- fake registry -----------------------------------------------------------
# The server reads $work/behaviors.json on every request. The file maps a
# repository name to one of:
#   anonymous  the manifest answers 200 with no challenge
#   public     the manifest needs the bearer token that /token issues
#   private    /token issues a token, but the manifest still answers 401
#   error      the manifest answers 500
# A repository that is not in the file answers 404.
cat >"$work/registry.py" <<'PY'
import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlparse

behaviors_path, port_path = sys.argv[1], sys.argv[2]


class Handler(BaseHTTPRequestHandler):
    def reply(self, status, body=b"", headers=None):
        self.send_response(status)
        for key, value in (headers or {}).items():
            self.send_header(key, value)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def behavior(self, repo):
        with open(behaviors_path) as handle:
            return json.load(handle).get(repo)

    def do_GET(self):
        url = urlparse(self.path)
        if url.path == "/token":
            scope = parse_qs(url.query).get("scope", [""])[0]
            repo = scope.removeprefix("repository:").removesuffix(":pull")
            if self.behavior(repo) is None:
                return self.reply(404)
            body = json.dumps({"token": "token-for-" + repo}).encode()
            return self.reply(200, body)
        parts = url.path.split("/manifests/")
        if not url.path.startswith("/v2/") or len(parts) != 2:
            return self.reply(404)
        repo = parts[0][len("/v2/"):]
        mode = self.behavior(repo)
        challenge = {"WWW-Authenticate": "Bearer garbled-challenge-format"}
        if mode == "anonymous":
            return self.reply(200, b"{}")
        if mode == "error":
            return self.reply(500)
        if mode == "public":
            if self.headers.get("Authorization") == "Bearer token-for-" + repo:
                return self.reply(200, b"{}")
            return self.reply(401, headers=challenge)
        if mode == "private":
            return self.reply(401, headers=challenge)
        return self.reply(404)

    def log_message(self, *_):
        pass


server = HTTPServer(("127.0.0.1", 0), Handler)
with open(port_path, "w") as handle:
    handle.write(str(server.server_port))
server.serve_forever()
PY

printf '{}\n' >"$work/behaviors.json"
python3 -I "$work/registry.py" "$work/behaviors.json" "$work/port" &
server_pid=$!
for _ in $(seq 1 100); do
  [ -s "$work/port" ] && break
  sleep 0.1
done
if [ ! -s "$work/port" ]; then
  echo "the fake registry did not start" >&2
  exit 1
fi
port="$(cat "$work/port")"
export GHCR_URL="http://127.0.0.1:$port"
export GITHUB_REPOSITORY_OWNER=acme
export GITHUB_REPOSITORY=acme/features

# --- helpers -----------------------------------------------------------------

# new_repo <name>: create an empty fixture repository and print its path.
new_repo() {
  local root="$work/$1"
  mkdir -p "$root/src"
  printf '%s\n' "$root"
}

# add_feature <root> <id>
add_feature() {
  mkdir -p "$1/src/$2"
  printf '{"id": "%s"}\n' "$2" >"$1/src/$2/devcontainer-feature.json"
}

# set_behaviors <json>: set the fake registry's behavior for each package.
set_behaviors() {
  printf '%s\n' "$1" >"$work/behaviors.json"
}

# run_check <root>: run the script, set $out (stdout) and $status (exit code).
run_check() {
  status=0
  out="$("$check" --root "$1")" || status=$?
}

# expect_line <name> <fixed-string>: the last run printed a line with it.
expect_line() {
  if grep -qF -- "$2" <<<"$out"; then
    pass "$1"
  else
    fail "$1: expected [$2] in [$out]"
  fi
}

# expect_status <name> <code>: the last run exited with exactly that code.
expect_status() {
  if [ "$status" -eq "$2" ]; then
    pass "$1"
  else
    fail "$1: expected exit $2, got $status"
  fi
}

# expect_count <name> <count>: the last run printed that many result lines.
expect_count() {
  local count
  count="$(grep -c -E '^(OK|ERROR|UNKNOWN) ' <<<"$out" || true)"
  if [ "$count" -eq "$2" ]; then
    pass "$1"
  else
    fail "$1: expected $2 result lines, got $count in [$out]"
  fi
}

# --- all packages public -------------------------------------------------------

repo="$(new_repo public)"
add_feature "$repo" alpha
add_feature "$repo" beta
set_behaviors '{"acme/features":"public","acme/features/alpha":"public","acme/features/beta":"public"}'
run_check "$repo"
expect_status "all packages public: exits 0" 0
expect_count "all packages public: one result line per package (N+1)" 3
expect_line "all packages public: names the repository package" "OK      acme/features is public"
expect_line "all packages public: names a Feature package" "OK      acme/features/beta is public"

# --- one package private -----------------------------------------------------

set_behaviors '{"acme/features":"public","acme/features/alpha":"private","acme/features/beta":"public"}'
run_check "$repo"
expect_status "one package private: exits 1" 1
expect_count "one package private: still checks every package" 3
expect_line "one package private: reports the private package" "ERROR   acme/features/alpha is private"
expect_line "one package private: still reports public packages" "OK      acme/features/beta is public"
private_out="$out"

# --- anonymous 200 with no challenge -------------------------------------------

set_behaviors '{"acme/features":"anonymous","acme/features/alpha":"anonymous","acme/features/beta":"anonymous"}'
run_check "$repo"
expect_status "anonymous 200: exits 0" 0
expect_line "anonymous 200: reports the package as public" "OK      acme/features/alpha is public"

# --- server error -----------------------------------------------------------

set_behaviors '{"acme/features":"public","acme/features/alpha":"error","acme/features/beta":"public"}'
run_check "$repo"
expect_status "server error: exits 2" 2
expect_line "server error: reports the package as undetermined" "UNKNOWN acme/features/alpha"
if grep -qF "is private" <<<"$out"; then
  fail "server error: must not report the package as private"
else
  pass "server error: does not report the package as private"
fi
if [ "$out" = "$private_out" ]; then
  fail "server error: output differs from the private-package output"
else
  pass "server error: output differs from the private-package output"
fi

# --- unreachable registry ------------------------------------------------------

status=0
out="$(GHCR_URL="http://127.0.0.1:1" "$check" --root "$repo")" || status=$?
expect_status "unreachable registry: exits 2" 2
expect_line "unreachable registry: reports the package as undetermined" "UNKNOWN acme/features"

# --- a malformed manifest ----------------------------------------------------

broken="$(new_repo broken)"
add_feature "$broken" alpha
mkdir -p "$broken/src/bad"
printf '{}\n' >"$broken/src/bad/devcontainer-feature.json"
set_behaviors '{"acme/features":"public","acme/features/alpha":"public"}'
run_check "$broken"
expect_status "malformed manifest: exits 64, never a false pass" 64

# --- a new Feature needs no script change ----------------------------------------

add_feature "$repo" gamma
set_behaviors '{"acme/features":"public","acme/features/alpha":"public","acme/features/beta":"public","acme/features/gamma":"public"}'
run_check "$repo"
expect_status "added Feature: exits 0" 0
expect_count "added Feature: N+1 packages for N=3" 4
expect_line "added Feature: appears in the output" "OK      acme/features/gamma is public"

if [ "$failures" -gt 0 ]; then
  printf '%d test(s) failed\n' "$failures"
  exit 1
fi
printf 'all tests passed\n'
