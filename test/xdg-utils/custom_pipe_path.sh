#!/usr/bin/env bash
set -euo pipefail

# Scenario test: scenarios.json sets containerBrowserPipePath, so the wrapper
# must use that pipe and ignore the default path.
# Injected by the devcontainer CLI at test time; not in the repo.
# shellcheck source=/dev/null
source dev-container-features-test-lib
# shellcheck source-path=SCRIPTDIR source=pipe-helpers.sh
source "$(dirname "$0")/pipe-helpers.sh"

mkdir -p /tmp/custom
mkfifo /tmp/custom/browser-pipe
check "xdg-open sends the URL to the custom pipe" pipe_receives /tmp/custom/browser-pipe "https://example.com/custom"
rm /tmp/custom/browser-pipe

# A write to a pipe with no reader blocks, so a wrapper that used the default
# path would time out here.
mkfifo /tmp/hostbrowserpipe
check "xdg-open ignores a pipe at the default path" env BROWSER=true timeout 10 xdg-open "https://example.com/default"

reportResults
