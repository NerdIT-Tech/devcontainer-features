// Runs a flow by walking its definition (shared/flows.ts) against one fake
// host. Each job gets its own empty output directory, like a runner of its
// own. Artifacts pass between jobs the way the workflow passes them: a job's
// uploaded files go to the host's store for the run, and a later job downloads
// them into its own directory. A test can force any job to fail or be
// cancelled, and the walk then evaluates later jobs' conditions as GitHub does.

import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { RepoConfig } from "../shared/config.ts";
import { FLOW_DEFINITIONS, runsAfter, type FlowName, type JobIo, type Needs, type NeedResult } from "../shared/flows.ts";
import type { FakeHost } from "./fake-host.ts";

/** Jobs that die, by job name in the flow's workflow file. A job that dies runs none of its code. */
export type ForcedResults = Readonly<Record<string, "failure" | "cancelled">>;

export interface IssueTrigger {
  readonly eventName: "issues" | "workflow_dispatch";
  readonly eventLabel?: string;
  readonly issue: number;
}

/**
 * Runs every job of `flow` that its conditions allow, in order. `env` holds the
 * variables that the workflow's trigger gives each job. Returns the run id.
 * Rethrows the first error that a job's code threw, after the walk ends.
 */
export async function runFlow(host: FakeHost, config: RepoConfig, flow: FlowName, input: { readonly env: Readonly<Record<string, string>>; readonly forced?: ForcedResults }): Promise<string> {
  const runId = host.nextRunId();
  const trigger: Record<string, string> = {
    RUN_URL: `https://example.invalid/run/${runId}`,
    GITHUB_RUN_ID: runId,
    HEAD_DIR: "pr-head",
    FACTORY_APP_SLUG: host.appSlug,
    ...input.env,
  };
  const results: Record<string, NeedResult> = {};
  const root = mkdtempSync(join(tmpdir(), "flow-"));
  let failure: { readonly error: unknown } | undefined;
  try {
    for (const job of FLOW_DEFINITIONS[flow].jobs) {
      const needs: Needs = results;
      if (!runsAfter(job, needs, (name) => trigger[name])) {
        results[job.name] = { result: "skipped", outputs: {} };
        continue;
      }
      const forced = input.forced?.[job.name];
      if (forced !== undefined) {
        results[job.name] = { result: forced, outputs: {} };
        continue;
      }
      const env = { ...trigger, ...job.env?.(needs) };
      const dir = join(root, job.name);
      mkdirSync(dir);
      for (const artifact of job.reads) {
        for (const [file, text] of Object.entries(host.uploadedArtifact(runId, artifact.name) ?? {})) writeFileSync(join(dir, file), text);
      }
      const outputs: Record<string, string> = {};
      const io: JobIo = {
        host,
        config,
        env: (name) => {
          const value = env[name];
          if (value === undefined || value === "") throw new Error(`the environment variable ${name} is required`);
          return value;
        },
        optionalEnv: (name) => (env[name] === "" ? undefined : env[name]),
        outDir: () => dir,
        output: (name, value) => {
          outputs[name] = value;
        },
        log: () => {},
      };
      try {
        await job.execute(io);
        if (job.bundle !== undefined) host.bundleCommits(job.bundle.branch(io.env), join(dir, job.bundle.file));
        for (const artifact of job.writes) {
          const files = Object.fromEntries(artifact.files.filter((file) => existsSync(join(dir, file))).map((file) => [file, readFileSync(join(dir, file), "utf8")]));
          if (Object.keys(files).length > 0) host.uploadArtifact(runId, artifact.name, files);
        }
        results[job.name] = { result: "success", outputs };
      } catch (error) {
        results[job.name] = { result: "failure", outputs };
        failure ??= { error };
      }
    }
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
  if (failure !== undefined) throw failure.error;
  return runId;
}

/** The implement flow. A trigger without an event label counts as a manual dispatch. */
export async function runImplement(host: FakeHost, config: RepoConfig, trigger: Omit<IssueTrigger, "issue">, forced: ForcedResults = {}): Promise<void> {
  await runFlow(host, config, "implement", { env: { EVENT_NAME: trigger.eventName, EVENT_LABEL: trigger.eventLabel ?? "" }, forced });
}

/** The spec flow. */
export async function runSpec(host: FakeHost, config: RepoConfig, trigger: IssueTrigger, forced: ForcedResults = {}): Promise<void> {
  await runFlow(host, config, "spec", { env: { EVENT_NAME: trigger.eventName, EVENT_LABEL: trigger.eventLabel ?? "", ISSUE_NUMBER: String(trigger.issue) }, forced });
}

/** The review flow. Returns the run id, which the address flow uses to download the review. */
export async function runReview(host: FakeHost, config: RepoConfig, prNumber: number, forced: ForcedResults = {}): Promise<string> {
  return runFlow(host, config, "review", { env: { PR_NUMBER: String(prNumber) }, forced });
}

/** The address flow. `reviewRun` names the review run whose result it downloads. */
export async function runAddress(host: FakeHost, config: RepoConfig, input: { readonly pr: number; readonly reviewRun: string }, forced: ForcedResults = {}): Promise<void> {
  await runFlow(host, config, "address", { env: { PR_NUMBER: String(input.pr), REVIEW_RUN: input.reviewRun }, forced });
}
