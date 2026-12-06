#!/usr/bin/env bash
# Check that every published GHCR package is public (issue #52).
#
# Usage: check-ghcr-public.sh [--root DIR]
#
# The packages are <repo> plus <repo>/<id> for each Feature under
# src/*/devcontainer-feature.json. For each package the script tries an
# anonymous pull, the way a devcontainer client does:
#
#   1. Request the manifest with no credentials. A 200 means public.
#   2. On a 401, request an anonymous pull token from the token endpoint at
#      a fixed URL, then request the manifest with that token. A 200 means
#      public. A 401, 403, or 404 means private.
#
# The script never reads a response header, so a change to the registry's
# challenge format can't change the result. Any other HTTP status and any
# failed request mean the visibility could not be determined, which the
# script reports apart from "private".
#
# GHCR can't make an existing org package public through the API, so the
# script only detects the problem. Change the visibility in the GitHub
# Packages web UI, then run the check again.
#
# Environment:
#   GITHUB_REPOSITORY_OWNER  The owner of the packages (required).
#   GITHUB_REPOSITORY        The <owner>/<repo> name (required).
#   GHCR_URL                 The registry base URL (default: https://ghcr.io).
#
# Exit status: 0 when every package is public, 1 when any package is
# private, 2 when no package is private but a check could not finish, 64
# when the arguments or a Feature manifest are invalid.
#
# --root DIR sets the repository root (default: current directory).
set -euo pipefail

usage() {
  sed -n '2,/^set -euo/{/^set -euo/d;s/^# \{0,1\}//;p}' "$0" >&2
  exit 64
}

root="."
while [ $# -gt 0 ]; do
  case "$1" in
    --root)
      [ $# -ge 2 ] || usage
      root="$2"
      shift 2
      ;;
    -h | --help) usage ;;
    *) usage ;;
  esac
done

owner="${GITHUB_REPOSITORY_OWNER:?GITHUB_REPOSITORY_OWNER is not set}"
repository="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is not set}"
repo="${repository##*/}"
base="${GHCR_URL:-https://ghcr.io}"
base="${base%/}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# list_packages: set the names array to every package, the repository first.
# Fail the script when a manifest has no id, so a bad manifest can't shorten
# the list and turn a failed listing into a passing check.
list_packages() {
  local manifest id
  names=("$repo")
  for manifest in "$root"/src/*/devcontainer-feature.json; do
    [ -f "$manifest" ] || continue
    if ! id="$(jq -er '.id' "$manifest")"; then
      echo "::error::Cannot read the Feature id from $manifest"
      exit 64
    fi
    names+=("$repo/$id")
  done
}

# http_status <outfile> <curl args...>: print the HTTP status code and save
# the response body to <outfile>. Fail when the request itself fails.
http_status() {
  local out="$1"
  shift
  curl --silent --show-error --max-time 30 --output "$out" \
    --write-out '%{http_code}' "$@"
}

# check_package <name>: print "public", "private", or "unknown <reason>".
check_package() {
  local name="$1" status token
  local manifest_url="$base/v2/$owner/$name/manifests/latest"
  local accept='application/vnd.oci.image.index.v1+json,application/vnd.oci.image.manifest.v1+json'

  if ! status="$(http_status "$work/manifest" --header "Accept: $accept" "$manifest_url")"; then
    echo "unknown the manifest request failed"
    return
  fi
  case "$status" in
    200)
      echo public
      return
      ;;
    401) ;;
    *)
      echo "unknown the manifest request returned HTTP $status"
      return
      ;;
  esac

  if ! status="$(http_status "$work/token" --get \
    --data-urlencode "scope=repository:$owner/$name:pull" "$base/token")"; then
    echo "unknown the token request failed"
    return
  fi
  if [ "$status" != 200 ]; then
    echo "unknown the token request returned HTTP $status"
    return
  fi
  if ! token="$(jq -er '.token // .access_token' "$work/token")"; then
    echo "unknown the token response has no token"
    return
  fi

  if ! status="$(http_status "$work/manifest" --header "Accept: $accept" \
    --header "Authorization: Bearer $token" "$manifest_url")"; then
    echo "unknown the manifest request with a token failed"
    return
  fi
  case "$status" in
    200) echo public ;;
    401 | 403 | 404) echo private ;;
    *) echo "unknown the manifest request with a token returned HTTP $status" ;;
  esac
}

names=()
list_packages
private=0
unknown=0
for name in "${names[@]}"; do
  result="$(check_package "$name")"
  case "$result" in
    public) echo "OK      $owner/$name is public" ;;
    private)
      echo "ERROR   $owner/$name is private - set it to Public in the GitHub Packages UI"
      private=$((private + 1))
      ;;
    *)
      echo "UNKNOWN $owner/$name could not be checked: ${result#unknown }"
      unknown=$((unknown + 1))
      ;;
  esac
done

if [ "$private" -gt 0 ]; then
  echo "::error::$private GHCR package(s) are private. Make them public in the GitHub Packages web UI, then re-run this workflow."
  exit 1
fi
if [ "$unknown" -gt 0 ]; then
  echo "::error::Could not check $unknown GHCR package(s). This is a network or registry error, not a visibility problem. Re-run the check."
  exit 2
fi
