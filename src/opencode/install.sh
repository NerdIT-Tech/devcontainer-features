#!/usr/bin/env bash
set -euo pipefail

if ! command -v curl >/dev/null 2>&1; then
  echo "curl is required to install OpenCode" >&2
  exit 1
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "jq is required to install OpenCode" >&2
  exit 1
fi

install_dir="$(mktemp -d)"

VERSION="${VERSION:-latest}"

# OpenCode 1 and OpenCode 2 ship separate installers. The 1 installer rejects
# 2.x releases, so pick the installer from the major version being installed.
INSTALLER_V1_URL="https://opencode.ai/install"
INSTALLER_V2_URL="https://opencode.ai/v2/install"

# Prints the installer URL for a major version.
installer_url_for_major() {
  local major="$1"
  if [[ "$major" =~ ^[0-9]+$ ]] && [ "$major" -ge 2 ]; then
    echo "$INSTALLER_V2_URL"
  else
    echo "$INSTALLER_V1_URL"
  fi
}

# Prints the newest release version (without the leading "v") of a major
# version. The GitHub API returns releases newest first, 100 per page, so this
# reads page by page until it finds a match or a page holds fewer than 100
# releases (the last page).
resolve_major() {
  local major="$1" page=1 body match count
  while :; do
    if ! body=$(curl -fsSL "https://api.github.com/repos/anomalyco/opencode/releases?per_page=100&page=${page}"); then
      echo "Unable to read the OpenCode releases from GitHub (page ${page})" >&2
      return 1
    fi
    count=$(jq 'length' <<<"$body")
    match=$(jq -r --arg major "$major" \
      '[.[] | .tag_name | select(startswith("v" + $major + "."))] | first // empty | sub("^v"; "")' \
      <<<"$body")
    if [ -n "$match" ]; then
      echo "$match"
      return 0
    fi
    if [ "$count" -lt 100 ]; then
      return 0
    fi
    page=$((page + 1))
  done
}

# Runs an installer with HOME set to the temporary directory. An empty
# requested version clears VERSION, so the installer picks the newest release.
run_installer() {
  local url="$1" requested="$2"
  local -a run_env=(env)
  if [ -n "$requested" ]; then
    run_env+=(VERSION="$requested")
  else
    run_env+=(-u VERSION)
  fi
  run_env+=(HOME="$install_dir")
  curl -fsSL "$url" | "${run_env[@]}" bash -s -- --no-modify-path
}

if [ "$VERSION" = "latest" ] || [ -z "$VERSION" ]; then
  # The 2 installer installs the newest release overall.
  run_installer "$INSTALLER_V2_URL" ""
else
  VERSION_INPUT="${VERSION#v}"
  if [[ "$VERSION_INPUT" =~ ^[0-9]+$ ]]; then
    MAJOR="$VERSION_INPUT"
    RESOLVED_VERSION=$(resolve_major "$MAJOR")
    if [ -z "$RESOLVED_VERSION" ]; then
      echo "Unable to find a release for major version v${MAJOR}" >&2
      exit 1
    fi
  else
    RESOLVED_VERSION="${VERSION_INPUT}"
  fi
  run_installer "$(installer_url_for_major "${RESOLVED_VERSION%%.*}")" "$RESOLVED_VERSION"
fi

if [ -f "$install_dir/.opencode/bin/opencode" ]; then
  install -m 0755 "$install_dir/.opencode/bin/opencode" /usr/local/bin/opencode
else
  binary=$(find "$install_dir" -type f -name "opencode" -executable 2>/dev/null | head -n 1)
  if [ -z "$binary" ]; then
    echo "Could not find opencode binary in $install_dir" >&2
    exit 1
  fi
  install -m 0755 "$binary" /usr/local/bin/opencode
fi

rm -rf "$install_dir"
opencode --version
