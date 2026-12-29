---
id: R-TEST-001
applies_to: ["test/**", ".github/workflows/test-features.yml"]
status: accepted
---

# Feature scenarios under test/

MUST: Every feature has a scenario directory `test/<feature>/` with either `test.sh` or `scenarios.json` plus its scripts.
MUST NOT: List Feature ids in `.github/workflows/test-features.yml`; its matrix is discovered from `test/<feature>/` (R-CI-001), and a Feature with no tests fails CI.

## Why

Features run inside containers; only devcontainer-CLI scenario tests exercise the real mount/onCreate flow.

## Verify

    for d in src/*/; do f=$(basename $d); ls test/$f >/dev/null 2>&1 || echo "FAIL: no test dir for $f"; done
