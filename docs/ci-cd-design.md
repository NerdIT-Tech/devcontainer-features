# CI/CD pipeline design

Status: proposal, Dec 29, 2026. #121 implements the workflow and title changes in rollout step 2. The rulesets and every other step are still to do.

## Summary

The test half of the pipeline is fast and well built. Keep it. The weak parts are what surrounds it: nothing makes the tests mandatory, and nothing checks what the registry serves after a release.

The design makes four changes:

1. **Enforce.** Require the checks that already exist before a merge.
2. **Reconcile.** Make each release run publish whatever is released but missing from the registry, so that a cancelled or repeated run does no harm.
3. **Verify.** After each release, check the registry as an anonymous user.
4. **Watch.** Test `main` every day, because the Features install software that changes without a commit here.

It also deletes two redundant workflows and one redundant release step.

## What the pipeline must do

| Need                                       | Why it applies here                                                                                 |
| ------------------------------------------ | --------------------------------------------------------------------------------------------------- |
| Publish correct tags                       | Users consume `<id>:<major>` from GHCR. A wrong tag breaks container builds in other repositories.  |
| Never lose or leak a release               | Six Features version independently, so releases often arrive close together.                        |
| Block bad merges without a person watching | Agents and Dependabot open many of the pull requests, and one person maintains the repository.      |
| Detect upstream changes                    | `opencode`, `podman-remote`, and `xdg-utils` install from the network at build time.                |
| Stay small                                 | Six Features and one maintainer don't justify a merge queue, self-hosted runners, or a build cache. |

## Current state

```text
Pull request ─┬─ test.yml           schema + mise run check          ~0.5 min
              ├─ test-features.yml  container tests, scoped by path  ~2 min
              ├─ actionlint.yml     repeats mise run check
              ├─ yaml-lint.yml      repeats mise run check
              ├─ zizmor.yml         workflow audit (path-filtered)
              ├─ conventional-commits.yml
              └─ factory-pr-review.yml
Merge to main ── release-please.yml ── release PR ── merge ── tag <id>/vX.Y.Z ─┐
                                                     └─ moves tag <id>/vX ─────┤
                                                     release.yml runs per tag ─┘
```

The durations are medians from 300 workflow runs between Dec 6 and Dec 29, 2026.

### Keep these parts

- Features are discovered, not listed (R-CI-001).
- `mise run check` is one definition for people, agents, and CI (R-FACTORY-002).
- Container tests run only for the Features that a change touches.
- Actions are pinned by commit, tokens have narrow scopes, and `zizmor` audits the workflows.
- Release-please handles versions and changelogs for each Feature.

### Findings

Severity: **P1** affects users or lets a defect through, **P2** is a reliability or security gap, and **P3** is waste.

| #   | Severity | Finding                                                                                                                                                                                                                   | Evidence                                                                                                      |
| --- | -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| 1   | P1       | `latest` serves an abandoned 1.0.0 for `go-cache`, `podman-remote`, and `xdg-utils`, and it can't recover. The CLI moves `latest` only when a version is higher than every published version, so no 0.x release moves it. | Registry digests. CLI source, `getSemanticTags`.                                                              |
| 2   | P1       | No status check is required. A pull request can merge with failing tests.                                                                                                                                                 | The `main` ruleset has no `required_status_checks` rule. Static checks failed on `main` three times on Dec 6. |
| 3   | P1       | Fixes sit unreleased. The `opencode` fix for resolving version 2 and `latest` (#85) merged on Dec 5, and users still get 0.1.1.                                                                                           | Release PRs #45, #80, #81, and #82 are open.                                                                  |
| 4   | P2       | A release can publish an unreleased Feature. Each run publishes all of `src/`, so a new Feature ships with the next release of any other Feature.                                                                         | Five Features have a `0.0.0` tag in the registry.                                                             |
| 5   | P2       | A burst of releases can cancel a pending release.                                                                                                                                                                         | `release-features` keeps one pending run. The `claude-cache/v0` run was cancelled on Sep 4.                   |
| 6   | P2       | A push to `main` can cancel the previous push's tests. Each run tests only its own diff, so the first change is never tested on `main`.                                                                                   | `cancel-in-progress: true` in `test-features.yml`.                                                            |
| 7   | P2       | The release credentials have no environment. Anyone with write access can run `release.yml` from any branch and publish unmerged code.                                                                                    | `release.yml` and `release-please.yml` declare no `environment`.                                              |
| 8   | P2       | `CODEOWNERS` is not enforced, although its header says that these paths need the maintainer's approval.                                                                                                                   | `require_code_owner_review` is `false`.                                                                       |
| 9   | P2       | Nothing tests `main` on a schedule. `opencode` scenarios failed twice in 43 runs, on changes that didn't touch `opencode`.                                                                                                | Dependency bumps #63 and #116. The logs need a sign-in, so the cause is not confirmed.                        |
| 10  | P2       | The release runs an untested inline copy of the visibility check.                                                                                                                                                         | Issue #96.                                                                                                    |
| 11  | P2       | Tests cover one base image on one architecture.                                                                                                                                                                           | `base:ubuntu` on x86-64 only.                                                                                 |
| 12  | P3       | Each release can run `release.yml` twice, because the floating Git tag also matches `*/v*`. Dev container clients resolve registry tags, not Git tags.                                                                    | Paired runs on Sep 4.                                                                                         |
| 13  | P3       | `actionlint.yml` and `yaml-lint.yml` repeat sub-tasks of `mise run check`.                                                                                                                                                | `.mise.toml`, `tasks.check`.                                                                                  |
| 14  | P3       | Documentation-only changes and release PRs run every Feature's tests.                                                                                                                                                     | `changed_scope` in `discover-features.sh`.                                                                    |
| 15  | P3       | `uv` is unpinned, no `mise.lock` exists, and Dependabot has no npm entry.                                                                                                                                                 | `.mise.toml` and `dependabot.yml`.                                                                            |
| 16  | P3       | Jobs outside the factory use the default 6-hour timeout.                                                                                                                                                                  | No `timeout-minutes`.                                                                                         |

Finding 1 does little harm today, because 1.0.0 and 0.1.0 differ only in version metadata. The gap opens with the next `go-cache` release (#80).

## Target design

```text
Pull request ─┬─ Validate feature manifests   schema + mise run check  ┐
              ├─ Feature tests passed         gate over the matrix     │ required
              ├─ Audit workflows              zizmor, every PR         │
              ├─ Lint PR title                                         ┘
              └─ factory-pr-review            advisory

Merge to main ── release-please ── release PR ── merge ── tag <id>/vX.Y.Z
                                                              │
                                                  release.yml │ environment: release
                     stage released source ── publish what is missing ── verify anonymously

Every day ── canary.yml ── all Features × {ubuntu, debian} × {x86-64, arm64} ── issue on failure
```

### 1. Merge gate

Add a `Feature tests passed` job to `test-features.yml` that always reports. The matrix job names vary with each change, so you can't require them directly. GitHub also reports a job that is skipped because its dependency failed as passing, so the gate needs `always()`. See [troubleshooting required status checks](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks).

Remove the `paths` filter from the `pull_request` trigger in `zizmor.yml`. A required workflow that a path filter skips stays pending and blocks the merge.

Use two rulesets on `main`. Terraform manages them, and NerdIT-Tech/infra-terraform#314 tracks the change:

- **Checks**: the four required checks, with no bypass.
- **Review**: one approval and code owner review, with a bypass for the maintainer. One person can't approve their own pull request, so this bypass is needed.

Splitting them matters. With one ruleset, a bypass of the review also bypasses the tests. The current ruleset lets organization admins bypass every rule, and #118 and #120 merged with no recorded approval.

**Fix the title rule first.** The lint requires a subject that starts with an issue number, such as `#123`. Dependabot and factory titles don't have one: the lint failed on #66 and #67, and `prTitle` in `.sandcastle/implement/pr-body.ts` adds no number. Before you require the check, make these changes:

- Add the `no-issue-required` label to Dependabot pull requests in `dependabot.yml`.
- Add the issue number to factory titles.
- Set the default squash commit title to the pull request title, so that release-please reads the linted title. The repository already allows squash merges only, but a pull request with one commit uses that commit's message.

### 2. Test scope

| Change                                                                          | Container tests                                           |
| ------------------------------------------------------------------------------- | --------------------------------------------------------- |
| `src/<id>/` or `test/<id>/`                                                     | That Feature                                              |
| Factory paths                                                                   | None                                                      |
| `docs/`, root `*.md`, `LICENSE`, `.github/CODEOWNERS`, `.github/dependabot.yml` | None (new)                                                |
| Release-please config and manifest                                              | Ignored, so a release PR tests only its own Feature (new) |
| Anything else, including `.mise.toml` and `test-features.yml`                   | All                                                       |

In `test-features.yml`, cancel superseded runs only for pull requests. Give each push to `main` its own concurrency group.

### 3. Release

Keep the tag trigger (R-CI-001). Change what a run does:

1. Check out `main` with all tags.
2. For each Feature, extract the source from its newest release tag. Ignore tags above the version in `.release-please-manifest.json`, which excludes the abandoned `v1.0.0` tags. Skip a Feature that has no release tag.
3. Publish that staged directory. The CLI skips versions that already exist.
4. Verify as an anonymous user that each package is public, and that `<major>` and `latest` point to the released version.

Every run therefore produces the same result for the same tags. This fixes findings 4 and 5 together, and it makes `workflow_dispatch` a safe repair button.

Publish the whole staged directory, not one Feature. The CLI rewrites the collection index on every publish, so publishing one Feature removes the others from the index.

Also make these changes:

- Call the CLI that `mise` pins instead of `devcontainers/action`, which also generates READMEs that the run then discards.
- Delete the floating-tag step in `release-please.yml` and the archive upload in `release.yml`.
- Create a `release` environment that allows only `main` and `*/v*` tags. Move `RELEASER_PRIVATE_KEY` into it. Don't add a reviewer: merging the release PR is the approval.

### 4. Daily canary

`canary.yml` runs every Feature's tests on Ubuntu and Debian, on x86-64 and arm64. Scenario tests name their own image, so they vary only by architecture. Standard arm64 runners are [free for public repositories](https://github.blog/changelog/2025-08-07-arm64-hosted-runners-for-public-repositories-are-now-generally-available/).

A failure opens one issue, and later failures comment on it. The wide matrix stays out of pull requests, so an upstream outage doesn't block unrelated work.

Expect the first run to find gaps, because arm64 and Debian have never been tested here.

To reduce flaky failures at the source, add `--retry 3` to the `curl` calls in `src/opencode/install.sh`. This also helps users.

### 5. Dependencies

Pin `uv`, commit a `mise.lock`, and add Dependabot entries for npm in `.sandcastle` and `.factory`. Group minor and patch updates into one pull request for each ecosystem.

Dependabot's list of supported ecosystems doesn't include mise, so bump those tools by hand. [Renovate supports mise](https://docs.renovatebot.com/modules/manager/mise/), but it isn't worth a second bot for seven tools.

## Alternatives rejected

| Alternative                              | Reason                                                                                                                                                                                              |
| ---------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Merge every check into one `ci.yml`      | The factory config and three ADRs name `test-features.yml` or its workflow. Requiring four checks gives the same protection without that churn while the factory is being extracted (#108 to #111). |
| `queue: max` on the release group        | GitHub supports it, but the pinned `actionlint` 1.7.12 rejects the key. Idempotent runs don't need it.                                                                                              |
| Publish from the release-please workflow | It breaks R-CI-001 and removes the independent retry.                                                                                                                                               |
| Merge queue                              | It solves conflicts between concurrent merges, which are rare here.                                                                                                                                 |
| Container layer cache                    | The slowest job takes about 90 seconds, and a cache can hide upstream breakage.                                                                                                                     |
| Signed provenance for each Feature       | It is a reasonable later step with `actions/attest`. No evidence shows that dev container clients verify it, so it comes after the correctness work.                                              |

## Rollout

Each step is a separate pull request or settings change. Agents can't edit workflows, so a person does steps 1, 2, 4, and 5.

1. **Repair the registry.**
   1. In the GHCR web UI, delete version 1.0.0 of `go-cache`, `podman-remote`, and `xdg-utils`. This also removes the `1`, `1.0`, and `latest` tags, and it breaks anyone who pins `:1`. The READMEs document only `:0`.
   2. Point `latest` at 0.1.0 for each of the three, for example with `oras tag`.
   3. Delete the matching `v1` and `v1.0.0` Git tags.
2. **Enforce.** Fix the titles, add the gate job, remove the `zizmor` path filter, and fix the push concurrency. After those merge, create the two rulesets. When the first npm security update arrives, confirm that it has the `no-issue-required` label.
3. **Add the release scripts.** Add `stage-release.sh` and `check-ghcr-tags.sh` with fixture tests in `mise run check`. Finish the script half of #96.
4. **Switch the release.** Create the environment and replace `release.yml`. Run it with `workflow_dispatch`: it must publish nothing and pass verification.
5. **Add the canary.** Fix what it finds.
6. **Clean up.** Delete `actionlint.yml` and `yaml-lint.yml`, narrow the test scope, add timeouts, and pin the dependencies.

Merge the open release PRs after step 1. They don't depend on the later steps.

### Rules to update

- **R-CI-001 (ADR 0009)**: state that `release.yml` publishes from release tags through `stage-release.sh`.
- **New ADR**: release runs are idempotent, and each release is verified anonymously.
- **`AGENTS.md`**: update the "CI scoping" sentence to match the test scope table.
- **`docs/architecture.md` and `README.md`**: remove the statements that a release generates READMEs and uploads archives.

## How to tell that it works

- No pull request merges with a failing required check.
- `check-ghcr-tags.sh` passes after every release. Today it fails for three Features.
- An upstream break appears as a canary issue within a day, not as a failure on an unrelated pull request.
- Release PRs don't stay open for more than a week.

## Tested drafts

Drafts of `stage-release.sh`, `check-ghcr-tags.sh`, `release.yml`, and `canary.yml` are in [an earlier revision of this document](https://github.com/NerdIT-Tech/devcontainer-features/blob/31d4ce7cb877d718282952f12e9a39f4658c50ab/docs/ci-cd-design.md#appendix-tested-drafts). They stay out of this version so that they can't drift from the real files. Start from them in rollout steps 3 to 5.

What was tested:

- The workflows pass `actionlint`, `yamllint`, and `zizmor` in offline mode. They have not run on GitHub.
- The scripts pass `shellcheck`.
- `stage-release.sh` stages the correct six versions from this repository. In a clone, it skipped an unreleased Feature and handled a version bump with no tag yet.
- `check-ghcr-tags.sh` ran against the live registry and reported the three stale `latest` tags.
