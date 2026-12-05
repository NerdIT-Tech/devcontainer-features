---
id: R-FACTORY-001
applies_to: [".sandcastle/**", "src/*/devcontainer-feature.json"]
status: accepted
---

# Door rules for Features

MUST: Label a pull request `door: one-way` when it changes an existing Feature's published surface: renames or removes the Feature `id` or an option, changes an option's type or default, renames a volume or changes a mount target, or moves a path that `install.sh` or `onCreate.sh` installs into.
MUST: Label every pull request that adds a new Feature `door: one-way`.
MUST: Label a pull request `door: one-way` when it touches a human-review path in `.sandcastle/shared/protected.ts`.
MUST: Decide the published-surface rules with a script that diffs `devcontainer-feature.json` between the base and head. The reviewer may raise the door; nothing lowers it.
MUST NOT: Run the addresser on a one-way door.
SHOULD: Label everything else `door: two-way`.

## Why

The SDK factory raises the door with Go `apidiff`. Features have no compiled API, so the manifest is the published surface. Volume names are the easy one to miss: renaming one quietly cuts users off from their cached data. A new Feature changes nothing that exists yet, but its first release locks in the `id` and the volume names, so a person approves those names.

## Verify

    rg -n "door: one-way" .sandcastle/pr-review/
