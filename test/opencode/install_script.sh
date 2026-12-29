#!/usr/bin/env bash
set -euo pipefail

# Scenario test: check what a default install leaves behind, then run install.sh
# again with a stub curl to cover the paths a successful build can't reach:
# failures, the choice of release, and the choice of installer.
#
# The devcontainer CLI copies the Feature's source to .devcontainer/<id> in the
# workspace, which is the directory this script runs in.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib

installer="$PWD/.devcontainer/opencode/install.sh"
opencode_path=/usr/local/bin/opencode

check "opencode resolves to $opencode_path" test "$(command -v opencode)" = "$opencode_path"
check "opencode belongs to root and has mode 755" test "$(stat -c %u:%g:%a "$opencode_path")" = "0:0:755"
check "the installer leaves nothing in the home directory" test ! -e "$HOME/.opencode"
check "the installer leaves the shell startup files alone" \
  bash -c '! grep -qs opencode ~/.bashrc ~/.profile ~/.zshrc ~/.zprofile'

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/empty" "$work/stubs"

# The stub curl logs each URL and never uses the network. The tag list comes from
# $work/refs; if that file is missing, the stub fails like an HTTP error. An
# installer URL returns a script that installs a fake opencode, which prints its
# version.
cat > "$work/stubs/curl" <<EOF
#!/usr/bin/env bash
set -euo pipefail
url="\${*: -1}"
echo "\$url" >> "$work/urls"
case "\$url" in
  https://github.com/anomalyco/opencode.git/info/refs*) cat "$work/refs" 2>/dev/null || exit 22 ;;
  https://opencode.ai/*) cat "$work/fake-installer.sh" ;;
  *) exit 6 ;;
esac
EOF
cat > "$work/fake-installer.sh" <<'EOF'
mkdir -p "$HOME/.opencode/bin"
printf '#!/bin/sh\necho "fake %s"\n' "${VERSION:-newest}" > "$HOME/.opencode/bin/opencode"
chmod +x "$HOME/.opencode/bin/opencode"
EOF
chmod +x "$work/stubs/curl"

# run_install <version> [PATH]: run install.sh as root, as the build does.
run_install() {
  : > "$work/urls"
  # shellcheck disable=SC2024  # the log belongs to the test user, not root
  sudo env PATH="${2:-$work/stubs:$PATH}" VERSION="$1" /bin/bash "$installer" > "$work/output" 2>&1
}

# fails_with <message> <version> [PATH]: succeed if install.sh fails and prints
# the message.
fails_with() {
  local message="$1"
  shift
  if run_install "$@"; then
    echo "install.sh succeeded, but a failure was expected" >&2
    return 1
  fi
  cat "$work/output"
  grep -qF "$message" "$work/output"
}

# installs <version> <installed> <installer-url>: succeed if install.sh installs
# the expected version from the expected installer.
installs() {
  run_install "$1" || { cat "$work/output"; return 1; }
  cat "$work/urls"
  [ "$(opencode --version)" = "fake $2" ] && [ "$(tail -n 1 "$work/urls")" = "$3" ]
}

v1_url="https://opencode.ai/install"
v2_url="https://opencode.ai/v2/install"
checksum="$(sha256sum "$opencode_path")"

check "a missing curl fails with a clear message" \
  fails_with "curl is required to install OpenCode" latest "$work/empty"
check "a failed tag download fails with a clear message" \
  fails_with "Unable to read the OpenCode tags from GitHub" 2

# write_refs <tag...>: write a tag list in the format that git servers return.
# The first line holds a NUL byte before the server's capabilities.
write_refs() {
  local sha=0123456789abcdef0123456789abcdef01234567 tag
  printf '0032%s HEAD\0multi_ack\n' "$sha" > "$work/refs"
  for tag in "$@"; do
    printf '003f%s refs/tags/%s\n' "$sha" "$tag" >> "$work/refs"
  done
}

# None of these tags is a stable 1.x release.
write_refs v12.0.0 cli-rs-v1.0.0 v1.0.0-beta.1
check "a major version with no release fails with a clear message" \
  fails_with "Unable to find a release for major version v1" 1
check "a failed install keeps the existing binary" test "$(sha256sum "$opencode_path")" = "$checksum"

# From here on, install.sh replaces the real binary with the fake one.
# The highest version isn't last in the list, and it sorts below 2.9.1 as text.
write_refs v1.20.3 v1.9.9 v2.10.0 v2.11.0-beta.1 v2.9.1 'v2.9.1^{}' v20.0.0 cli-rs-v2.99.0
check "major 2 resolves to its highest stable release" installs 2 2.10.0 "$v2_url"
check "major 1 resolves to its highest stable release" installs 1 1.20.3 "$v1_url"
check "a major version accepts a v prefix" installs v2 2.10.0 "$v2_url"
check "an exact 1.x version uses the OpenCode 1 installer" installs 1.18.34 1.18.34 "$v1_url"
check "an exact 2.x version uses the OpenCode 2 installer" installs v2.6.1 2.6.1 "$v2_url"
check "latest leaves the version choice to the OpenCode 2 installer" installs latest newest "$v2_url"
check "an empty version means latest" installs "" newest "$v2_url"

reportResults
