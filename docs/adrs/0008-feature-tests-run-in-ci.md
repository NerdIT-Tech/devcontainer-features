---
id: R-FACTORY-002
applies_to: [".sandcastle/**", ".mise.toml"]
status: accepted
---

# Feature tests run in CI, not in the agent sandbox

MUST: The implementer and addresser verify their work with `mise run check` only (manifest validation, `bash -n`, shellcheck, yamllint, actionlint, and the factory's own typecheck and unit tests). It needs no Docker.
MUST: The PR workflow runs the same `mise run check`, so the agent, a person, and CI run one definition.
MUST: Every spec ends with two acceptance criteria: "`mise run check` passes" and "the `test-features` CI job passes for `<id>`".
MUST: The reviewer reads the `test-features` results for the pull request before it judges the spec axis.
MUST NOT: Give an agent sandbox access to a Docker daemon.

## Why

`devcontainer features test` needs Docker. Docker-in-Docker or a mounted socket in the agent sandbox would give a prompt-injected agent root on the runner. The cost is a slower loop: a failing Feature test shows up only after the push, and fixing it uses one of the pull request's two address rounds.

## Verify

    grep -n -i "docker" .sandcastle/shared/runner.ts .sandcastle/shared/permissions.ts .sandcastle/shared/real-host.ts; test $? -eq 1 && echo "OK" || echo "FAIL: docker referenced in the agent runner or sandbox config, or a file is missing"
