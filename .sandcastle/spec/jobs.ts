// The spec flow's jobs. factory-spec.yml runs them in order:
//
//   fetch    default token, no model: may the flow run on this issue?
//   agent    agent credential, read-only: write and check the spec
//   apply    default token, no model: write the spec, or record the failure
//   blocked  default token, no model: the agent job itself died
//
// A failed spec retries once through a dispatch, then blocks the issue.

import type { RepoConfig } from "../shared/config.ts";
import type { FactoryHost } from "../shared/host.ts";
import { applyEvent, formatIssue, type Issue } from "../shared/issue.ts";
import { LABELS } from "../shared/labels.ts";
import { stageOf } from "../shared/lifecycle.ts";
import { loadPrompt, repoValues } from "../shared/prompt.ts";
import { agentRequest } from "../shared/runner.ts";
import { WORKFLOW_FILES } from "../shared/workflows.ts";
import { composeBody, originalNoteOf, specProblems } from "./spec-output.ts";

export type FetchResult = { readonly go: false; readonly reason: string } | { readonly go: true; readonly issue: Issue };

export interface SpecResult {
  readonly ok: boolean;
  readonly problems: readonly string[];
  /** The spec text, when the agent produced one. */
  readonly spec?: string;
}

/** The fetch job: reads the issue and decides whether the spec flow may run on it. */
export async function specFetch(host: FactoryHost, input: { readonly issueNumber: number }): Promise<FetchResult> {
  const issue = await host.issues.view(input.issueNumber);
  const stage = stageOf(issue.labels);
  if (stage !== "NeedsSpec" && stage !== "Respeccing") {
    return { go: false, reason: `issue #${issue.number} is at stage ${stage}` };
  }
  if (issue.labels.includes(LABELS.waiting)) {
    return { go: false, reason: `issue #${issue.number} is waiting for a usage limit to reset` };
  }
  return { go: true, issue };
}

/** The agent job: runs the specifier and checks its output. A runner error becomes a problem. */
export async function specAgent(host: FactoryHost, config: RepoConfig, input: { readonly issue: Issue; readonly cwd?: string }): Promise<SpecResult> {
  const { issue } = input;
  const prompt = loadPrompt("specifier", { ...repoValues(config), ISSUE_NUMBER: String(issue.number), ISSUE_CONTEXT: formatIssue(issue) });
  try {
    const run = await host.agent.runForText(
      agentRequest(config, { role: "specifier", access: "read-only", prompt, name: `spec-${issue.number}`, ...(input.cwd === undefined ? {} : { cwd: input.cwd }) }),
      "spec",
    );
    const problems = await specProblems(run.output, config, host.git.revision("HEAD"));
    return { ok: problems.length === 0, problems, spec: run.output };
  } catch (error) {
    return { ok: false, problems: [error instanceof Error ? error.message : String(error)] };
  }
}

/** The apply job: writes a good spec into the issue, or records the failure. */
export async function specApply(host: FactoryHost, input: { readonly issue: Issue; readonly result: SpecResult; readonly specBase?: string }): Promise<void> {
  const { issue, result } = input;
  if (result.ok && result.spec !== undefined) {
    await host.issues.setBody(issue.number, composeBody(result.spec, originalNoteOf(issue.body), input.specBase));
    await applyEvent(host, issue.number, "spec-finished");
    await host.issues.comment(issue.number, "The specifier wrote a spec into this issue. Review it. To start the implementer, add the implement label.");
    return;
  }
  await failSpec(host, issue.number, result.problems);
}

/** The blocked job: the agent job failed or was cancelled, so no result exists. */
export async function specBlocked(host: FactoryHost, input: { readonly issueNumber: number; readonly runUrl: string }): Promise<void> {
  await failSpec(host, input.issueNumber, [`The workflow run stopped before the specifier finished: ${input.runUrl}`]);
}

/**
 * Records a failed spec run. The first failure retries once through a
 * dispatch, because a label edit with the default token starts no workflow.
 * The second failure blocks the issue for a person.
 */
async function failSpec(host: FactoryHost, number: number, reasons: readonly string[]): Promise<void> {
  const planned = await applyEvent(host, number, "spec-failed");
  const list = reasons.map((reason) => `- ${reason}`).join("\n");
  if (planned.to === "Respeccing") {
    await host.issues.comment(number, `The specifier failed, so the factory retries once.\n\n${list}`);
    await host.dispatch(WORKFLOW_FILES.spec, { issue: String(number) });
    return;
  }
  await host.issues.comment(number, `The specifier failed twice, so a person must decide what happens next.\n\n${list}`);
}
