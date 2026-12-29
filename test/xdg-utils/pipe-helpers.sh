#!/usr/bin/env bash
set -euo pipefail

# Helpers for the xdg-utils tests. The devcontainer CLI copies this directory
# into the container, so test.sh and the scenario scripts can source this file.

# pipe_receives <pipe> <url>: succeed if xdg-open writes exactly the URL to the
# pipe. The timeouts stop a blocked read or write from hanging the test.
pipe_receives() {
  local pipe="$1" url="$2" received
  timeout 10 xdg-open "$url" &
  received="$(timeout 10 cat "$pipe")" || true
  wait "$!" || return 1
  echo "received: $received"
  [ "$received" = "$url" ]
}
