#!/usr/bin/env bash
# Check that every src/*/volume-mount.sh matches lib/volume-mount.sh (issue #53).
#
# Usage: check-lib-sync.sh [ROOT]
#
# ROOT is the repository root (default: the parent of this script's directory).
# The script prints each drifted file and a fix hint to stderr.
#
# Exit status: 0 when every copy matches, 1 when a copy differs or
# lib/volume-mount.sh is missing.
set -euo pipefail

root="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
lib="$root/lib/volume-mount.sh"

if [ ! -f "$lib" ]; then
  echo "Missing lib/volume-mount.sh." >&2
  exit 1
fi

drifted=false
for copy in "$root"/src/*/volume-mount.sh; do
  [ -e "$copy" ] || continue
  if ! cmp -s "$lib" "$copy"; then
    echo "Differs from lib/volume-mount.sh: ${copy#"$root"/}" >&2
    drifted=true
  fi
done

if [ "$drifted" = true ]; then
  echo "Run 'mise run sync-lib' to copy lib/volume-mount.sh into each Feature." >&2
  exit 1
fi
