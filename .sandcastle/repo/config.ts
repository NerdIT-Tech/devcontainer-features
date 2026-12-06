// This repository's config for the factory base: the only module under
// .sandcastle/ that knows about this repository.
//
// PLACEHOLDER: it satisfies the RepoConfig type so the base typechecks and
// runs, but it has no door rules and no spec rules yet. Issue #74 replaces it
// with the real rules (the manifest-diff door rule, the PR scope from Feature
// ids, the new-Feature spec sections, and the prompt text).

import type { RepoConfig } from "../shared/config.ts";

export const config: RepoConfig = {
  defaultBranch: "main",
  tiers: {
    neverEdit: [".github/workflows/", "src/*/version.txt", "src/*/CHANGELOG.md"],
    humanReview: [
      ".github/",
      ".agents/",
      ".sandcastle/",
      ".claude/",
      "AGENTS.md",
      "CLAUDE.md",
      "docs/adrs/",
      ".release-please-config.json",
      ".release-please-manifest.json",
      ".mise.toml",
      ".devcontainer/",
    ],
  },
  doorRules: [],
  verifyCommands: ["mise run check"],
  prScope: () => ({ error: "the PR scope rule isn't configured yet (#74)" }),
  commitTypes: [
    ["bug", "fix"],
    ["documentation", "docs"],
    ["enhancement", "feat"],
  ],
  defaultCommitType: "feat",
  priorityLabels: [],
  reviewChecks: { workflows: ["Test Dev Container Features in Containers"], timeoutSeconds: 3600 },
  spec: {
    finalCriteria: (scope) => ["`mise run check` passes.", `The \`test-features\` CI job passes for \`${scope}\`.`],
    extraSections: () => [],
    extraProblems: () => [],
  },
  promptContext: {
    standards: "Read `AGENTS.md`, then every ADR in `docs/adrs/` whose `applies_to` matches a path you change, and cite rule ids.",
    testing: "Feature tests live in `test/<id>/` (`test.sh` or `scenarios.json`). Never run Docker or `devcontainer features test`; CI runs them.",
    breaking: "A change to a Feature's published surface, as `GLOSSARY.md` defines it.",
    door: "A change to a Feature's published surface, a new Feature, or a change to a human-review path is one-way.",
    specRules: "A Spec targets one Feature or the repository's tooling.",
  },
};
