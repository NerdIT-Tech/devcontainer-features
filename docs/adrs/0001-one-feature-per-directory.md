---
id: R-FEAT-001
applies_to: ["src/**"]
status: accepted
---

# One feature per directory

MUST: Each feature is a directory `src/<id>/` containing `devcontainer-feature.json`, `install.sh`, `version.txt`, and `CHANGELOG.md`.
MUST: In a software factory pull request, the implement publish job (which runs no model) writes a new Feature's `version.txt` (from the manifest's `version`) and `CHANGELOG.md` in a separate commit before it pushes. The never-edit check runs on the agent's own diff first, so an agent that writes either file is refused.
MUST NOT: Add files shared between features at the `src/` root; duplicate per-feature instead.

## Why

The devcontainer feature CLI and release-please config resolve each feature by its directory, and versioning is per-feature.

Agents never write `version.txt` or `CHANGELOG.md`, because release-please owns them. A new Feature still needs both before its first release, so a deterministic job adds them from the manifest instead of a model.

## Verify

    for d in src/*/; do test -f "$d/devcontainer-feature.json" && test -f "$d/install.sh" || echo "FAIL: $d"; done
