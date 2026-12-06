---
id: R-FACTORY-001
applies_to: [".sandcastle/**", "src/*/devcontainer-feature.json", "src/*/*.sh"]
status: accepted
---

# Door rules for Features

MUST: Label a pull request `door: one-way` when it changes an existing Feature's published surface: renames or removes the Feature `id` or an option, changes an option's type or default, renames a volume or changes a mount target, or moves a path that `install.sh` or `onCreate.sh` installs into.
MUST: Label every pull request that adds a new Feature `door: one-way`.
MUST: Label a pull request `door: one-way` when it adds a volume (a new `mounts` source) to an existing Feature.
MUST: Label a pull request `door: one-way` when it touches a human-review path, which `tiers.humanReview` in `.sandcastle/repo/config.ts` lists.
MUST: Decide the published-surface and new-Feature rules with deterministic door rules (`doorRules` in `.sandcastle/repo/config.ts`) that diff each changed Feature's `devcontainer-feature.json` and the `/usr/local/` and `/opt/` paths its scripts name, between the base and head. `.sandcastle/pr-review/door.ts` applies them. The reviewer may raise the door; nothing lowers it.
MUST: Spell the door labels only in `.sandcastle/shared/labels.ts`; other code uses `LABELS.doorOneWay` and `LABELS.doorTwoWay`.
MUST NOT: Run the addresser on a one-way door.
SHOULD: Label everything else `door: two-way`.

## Why

The SDK factory raises the door with Go `apidiff`. Features have no compiled API, so the manifest is the published surface. Volume names are the easy one to miss: renaming one quietly cuts users off from their cached data. A new Feature, or a new volume on an existing Feature, changes nothing that exists yet, but its first release locks in the `id` and the volume names, so a person approves those names.

## Verify

    rg -n "door: one-way" .sandcastle/ --glob '!shared/labels.ts' --glob '!node_modules' && echo "FAIL: door label spelled outside shared/labels.ts"
    rg -q "doorRules: \[newFeature, publishedSurface\]" .sandcastle/repo/config.ts || echo "FAIL: door rules not wired"
    npm run --prefix .sandcastle --silent test
