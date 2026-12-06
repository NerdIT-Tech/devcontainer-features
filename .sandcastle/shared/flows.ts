// The factory's flows, each declared once. A flow is one workflow file. For
// each job it records:
//
//   - the job's name in the workflow file, and the `run.ts` job it runs
//   - the jobs it needs and the condition that decides whether it runs
//   - the artifacts it reads and the artifacts it writes
//   - the code it runs, given a JobIo
//
// `run.ts` builds its job table from these definitions, and the flow tests walk
// them against a fake host, so the code and the tests follow one description.
// The workflow files keep credentials and environments. A static test in
// test/workflows.test.ts holds their job names, `needs` lists, and artifact
// names to this file.

import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { ADDRESS_REF, addressAgent, addressPrepare, addressPublish, type AddressInput } from "../address-review/jobs.ts";
import { closeout } from "../closeout/jobs.ts";
import { implementAgent, implementClaim, implementNext, implementPublish, implementRecover, type RunResult } from "../implement/jobs.ts";
import { reviewAgent, reviewPrepare, reviewPublish, type PrInfo } from "../pr-review/jobs.ts";
import { ReviewSchema } from "../pr-review/review-output.ts";
import { specAgent, specApply, specBlocked, specFetch, type SpecResult } from "../spec/jobs.ts";
import type { RepoConfig } from "./config.ts";
import type { FactoryHost } from "./host.ts";
import { isFlow, startsFlow } from "./lifecycle.ts";
import type { Issue } from "./issue.ts";
import { WORKFLOW_FILES } from "./workflows.ts";

export type FlowName = keyof typeof WORKFLOW_FILES;

/** What a job reaches while it runs: the host, the repository config, its environment, and its output directory. */
export interface JobIo {
  readonly host: FactoryHost;
  readonly config: RepoConfig;
  /** Returns the environment variable `name`. Throws when it is unset or empty. */
  env(name: string): string;
  /** Returns the environment variable `name`, or undefined when it is unset or empty. */
  optionalEnv(name: string): string | undefined;
  /** Returns the directory (OUT_DIR) that holds the job's artifact files, creating it when needed. */
  outDir(): string;
  /** The checkout that the job runs in. Undefined in tests. */
  readonly cwd?: string;
  /** Sets a job output for later jobs. */
  output(name: string, value: string): void;
  log(message: string): void;
}

/** One artifact: its name in the workflow run and the files in it. */
export interface Artifact {
  readonly name: string;
  readonly files: readonly string[];
}

export type JobResult = "success" | "failure" | "cancelled" | "skipped";

/** What a job that another job needs left behind. */
export interface NeedResult {
  readonly result: JobResult;
  readonly outputs: Readonly<Record<string, string>>;
}

export type Needs = Readonly<Record<string, NeedResult>>;

export interface JobDefinition {
  /** The job's key in the workflow file. */
  readonly name: string;
  /** The job that the workflow passes to `run.ts`. */
  readonly run: string;
  /** The jobs that must finish first. */
  readonly needs: readonly string[];
  /** Runs the job even when a job it needs failed or was cancelled, like `always()`. */
  readonly always?: boolean;
  /**
   * The job's own condition, on top of `needs` and `always`. `env` reads the
   * variables that the event gives the workflow.
   */
  readonly when?: (context: { readonly needs: Needs; readonly env: (name: string) => string | undefined }) => boolean;
  /** The artifacts the job downloads from its own run. */
  readonly reads: readonly Artifact[];
  /** The artifacts the job uploads. */
  readonly writes: readonly Artifact[];
  /** The artifacts the job's code downloads through the host from another run. */
  readonly downloads?: readonly Artifact[];
  /** The variables that the workflow sets for this job from the jobs it needs. */
  readonly env?: (needs: Needs) => Record<string, string>;
  /** The workflow's "Bundle the commits" step: after the job, `git bundle create` writes the branch's commits to `file` when it has any. */
  readonly bundle?: { readonly file: string; readonly branch: (env: (name: string) => string) => string };
  readonly execute: (io: JobIo) => Promise<void>;
}

export interface FlowDefinition {
  readonly workflow: string;
  /** The jobs in an order where each one follows the jobs it needs. */
  readonly jobs: readonly JobDefinition[];
}

// ---------------------------------------------------------------------------
// Artifacts
// ---------------------------------------------------------------------------

const BRANCH_BUNDLE = "branch.bundle";
const ADDRESS_BUNDLE = "address.bundle";

const SPEC_ISSUE: Artifact = { name: "spec-issue", files: ["issue.json"] };
const SPEC_RESULT: Artifact = { name: "spec-result", files: ["result.json"] };
const IMPLEMENT_ISSUE: Artifact = { name: "implement-issue", files: ["issue.json"] };
const IMPLEMENT_RESULT: Artifact = { name: "implement-result", files: ["result.json", "notes.md", BRANCH_BUNDLE] };
const REVIEW_INPUT: Artifact = { name: "review-input", files: ["pr.json", "diff.patch"] };
const REVIEW_RESULT: Artifact = { name: "review-result", files: ["pr.json", "review.json"] };
const ADDRESS_INPUT: Artifact = { name: "address-input", files: ["address.json"] };
const ADDRESS_RESULT: Artifact = { name: "address-result", files: ["address-result.json", ADDRESS_BUNDLE] };

// ---------------------------------------------------------------------------
// Job helpers
// ---------------------------------------------------------------------------

const readJson = <T>(io: JobIo, name: string): T => JSON.parse(readFileSync(join(io.outDir(), name), "utf8")) as T;
const writeJson = (io: JobIo, name: string, value: unknown): void => writeFileSync(join(io.outDir(), name), JSON.stringify(value, null, 2));
const numberFrom = (io: JobIo, name: string): number => {
  const value = Number(io.env(name));
  if (!Number.isInteger(value) || value <= 0) throw new Error(`${name} must be a positive integer`);
  return value;
};

/** Returns output `name` of job `job`, or "" when the job is skipped or didn't set it, as GitHub does. */
const out = (needs: Needs, job: string, name: string): string => needs[job]?.outputs[name] ?? "";
const resultOf = (needs: Needs, job: string): JobResult => needs[job]?.result ?? "skipped";

/** The `gate` job of the spec and implement flows. The workflow sets FLOW. */
async function gate(io: JobIo): Promise<void> {
  const flow = io.env("FLOW");
  if (!isFlow(flow)) throw new Error(`FLOW must be spec or implement, not "${flow}"`);
  io.output("go", String(startsFlow(flow, io.env("EVENT_NAME"), io.optionalEnv("EVENT_LABEL"))));
}

// ---------------------------------------------------------------------------
// The flows
// ---------------------------------------------------------------------------

const spec: FlowDefinition = {
  workflow: WORKFLOW_FILES.spec,
  jobs: [
    { name: "gate", run: "gate", needs: [], reads: [], writes: [], env: () => ({ FLOW: "spec" }), execute: gate },
    {
      name: "fetch",
      run: "spec:fetch",
      needs: ["gate"],
      when: ({ needs }) => out(needs, "gate", "go") === "true",
      reads: [],
      writes: [SPEC_ISSUE],
      async execute(io) {
        const result = await specFetch(io.host, { issueNumber: numberFrom(io, "ISSUE_NUMBER") });
        if (result.go) writeJson(io, "issue.json", result.issue);
        else io.log(`Skipping: ${result.reason}.`);
        io.output("go", String(result.go));
      },
    },
    {
      name: "agent",
      run: "spec:agent",
      needs: ["fetch"],
      when: ({ needs }) => out(needs, "fetch", "go") === "true",
      reads: [SPEC_ISSUE],
      writes: [SPEC_RESULT],
      async execute(io) {
        const result = await specAgent(io.host, io.config, { issue: readJson<Issue>(io, "issue.json"), ...(io.cwd === undefined ? {} : { cwd: io.cwd }) });
        writeJson(io, "result.json", result);
      },
    },
    {
      name: "apply",
      run: "spec:apply",
      needs: ["fetch", "agent"],
      always: true,
      when: ({ needs }) => out(needs, "fetch", "go") === "true" && resultOf(needs, "agent") === "success",
      reads: [SPEC_ISSUE, SPEC_RESULT],
      writes: [],
      async execute(io) {
        const specBase = io.optionalEnv("SPEC_BASE");
        await specApply(io.host, {
          issue: readJson<Issue>(io, "issue.json"),
          result: readJson<SpecResult>(io, "result.json"),
          ...(specBase === undefined ? {} : { specBase }),
        });
      },
    },
    {
      name: "blocked",
      run: "spec:blocked",
      needs: ["fetch", "agent"],
      always: true,
      when: ({ needs }) => out(needs, "fetch", "go") === "true" && ["failure", "cancelled"].includes(resultOf(needs, "agent")),
      reads: [],
      writes: [],
      async execute(io) {
        await specBlocked(io.host, { issueNumber: numberFrom(io, "ISSUE_NUMBER"), runUrl: io.env("RUN_URL") });
      },
    },
  ],
};

const implement: FlowDefinition = {
  workflow: WORKFLOW_FILES.implement,
  jobs: [
    { name: "gate", run: "gate", needs: [], reads: [], writes: [], env: () => ({ FLOW: "implement" }), execute: gate },
    {
      name: "claim",
      run: "implement:claim",
      needs: ["gate"],
      when: ({ needs }) => out(needs, "gate", "go") === "true",
      reads: [],
      writes: [IMPLEMENT_ISSUE],
      async execute(io) {
        const result = await implementClaim(io.host, io.config);
        if (result.picked) writeJson(io, "issue.json", result.issue);
        io.output("picked", result.picked ? String(result.issue.number) : "");
        io.output("branch", result.picked ? result.branch : "");
      },
    },
    {
      name: "agent",
      run: "implement:agent",
      needs: ["claim"],
      when: ({ needs }) => out(needs, "claim", "picked") !== "",
      reads: [IMPLEMENT_ISSUE],
      writes: [IMPLEMENT_RESULT],
      env: (needs) => ({ BRANCH: out(needs, "claim", "branch") }),
      bundle: { file: BRANCH_BUNDLE, branch: (env) => env("BRANCH") },
      async execute(io) {
        const result = await implementAgent(io.host, io.config, {
          issue: readJson<Issue>(io, "issue.json"),
          notesFile: join(io.outDir(), "notes.md"),
          ...(io.cwd === undefined ? {} : { cwd: io.cwd }),
        });
        writeJson(io, "result.json", result);
        io.output("commits", String(result.commits));
      },
    },
    {
      name: "publish",
      run: "implement:publish",
      needs: ["claim", "agent"],
      always: true,
      when: ({ needs }) => out(needs, "claim", "picked") !== "" && resultOf(needs, "agent") === "success",
      reads: [IMPLEMENT_ISSUE, IMPLEMENT_RESULT],
      writes: [],
      env: (needs) => ({ BRANCH: out(needs, "claim", "branch") }),
      async execute(io) {
        const issue = readJson<Issue>(io, "issue.json");
        const result = readJson<RunResult>(io, "result.json");
        const bundle = join(io.outDir(), BRANCH_BUNDLE);
        const bundled = existsSync(bundle);
        if (bundled) await io.host.git.importBundle(bundle, io.env("BRANCH"));
        const notesPath = join(io.outDir(), "notes.md");
        const notes = existsSync(notesPath) ? readFileSync(notesPath, "utf8") : "";
        await implementPublish(io.host, io.config, { issue, result: bundled ? result : { ...result, commits: 0 }, notes, runUrl: io.env("RUN_URL") });
      },
    },
    {
      name: "recover",
      run: "implement:recover",
      needs: ["claim", "agent"],
      always: true,
      when: ({ needs }) => out(needs, "claim", "picked") !== "" && ["failure", "cancelled"].includes(resultOf(needs, "agent")),
      reads: [],
      writes: [],
      env: (needs) => ({ ISSUE_NUMBER: out(needs, "claim", "picked") }),
      async execute(io) {
        await implementRecover(io.host, { issueNumber: numberFrom(io, "ISSUE_NUMBER"), runUrl: io.env("RUN_URL") });
      },
    },
    {
      name: "next",
      run: "implement:next",
      needs: ["claim", "publish", "recover"],
      always: true,
      when: ({ needs }) => resultOf(needs, "claim") === "success",
      reads: [],
      writes: [],
      async execute(io) {
        io.output("queued", String(await implementNext(io.host, io.config)));
      },
    },
  ],
};

const review: FlowDefinition = {
  workflow: WORKFLOW_FILES.review,
  jobs: [
    {
      name: "prepare",
      run: "review:prepare",
      needs: [],
      reads: [],
      writes: [REVIEW_INPUT],
      async execute(io) {
        // Without the slug, the factory's own pull requests look like another bot's and go unreviewed.
        io.env("FACTORY_APP_SLUG");
        const result = await reviewPrepare(io.host, io.config, { prNumber: numberFrom(io, "PR_NUMBER") });
        if (!result.go) {
          io.log(`Skipping: ${result.reason}.`);
          io.output("go", "false");
          return;
        }
        writeJson(io, "pr.json", result.info);
        writeFileSync(join(io.outDir(), "diff.patch"), result.diff);
        io.output("go", "true");
        io.output("head_sha", result.info.headSha);
      },
    },
    {
      name: "agent",
      run: "review:agent",
      needs: ["prepare"],
      when: ({ needs }) => out(needs, "prepare", "go") === "true",
      reads: [REVIEW_INPUT],
      writes: [REVIEW_RESULT],
      async execute(io) {
        const dir = io.outDir();
        const review = await reviewAgent(io.host, io.config, {
          info: readJson<PrInfo>(io, "pr.json"),
          diffFile: join(dir, "diff.patch"),
          headDir: io.env("HEAD_DIR"),
          outDir: dir,
          ...(io.cwd === undefined ? {} : { cwd: io.cwd }),
        });
        writeJson(io, "review.json", review);
      },
    },
    {
      name: "publish",
      run: "review:publish",
      needs: ["prepare", "agent"],
      when: ({ needs }) => resultOf(needs, "agent") === "success",
      reads: [REVIEW_INPUT, REVIEW_RESULT],
      writes: [],
      async execute(io) {
        await reviewPublish(io.host, io.config, {
          info: readJson<PrInfo>(io, "pr.json"),
          review: ReviewSchema.parse(readJson<unknown>(io, "review.json")),
          diff: readFileSync(join(io.outDir(), "diff.patch"), "utf8"),
          runId: io.env("GITHUB_RUN_ID"),
        });
      },
    },
  ],
};

const address: FlowDefinition = {
  workflow: WORKFLOW_FILES.address,
  jobs: [
    {
      name: "prepare",
      run: "address:prepare",
      needs: [],
      reads: [],
      downloads: [REVIEW_RESULT],
      writes: [ADDRESS_INPUT],
      async execute(io) {
        const reviewRun = io.env("REVIEW_RUN");
        if (!/^\d+$/.test(reviewRun)) throw new Error("REVIEW_RUN must be a run id");
        await io.host.artifacts.download(reviewRun, REVIEW_RESULT.name, io.outDir());
        const artifact = { info: readJson<PrInfo>(io, "pr.json"), review: ReviewSchema.parse(readJson<unknown>(io, "review.json")) };
        const result = await addressPrepare(io.host, io.config, { prNumber: numberFrom(io, "PR_NUMBER"), artifact });
        if (!result.go) {
          io.log(`Not addressing: ${result.reasons.join("; ")}.`);
          io.output("go", "false");
          return;
        }
        writeJson(io, "address.json", result.input);
        io.output("go", "true");
        io.output("head_sha", result.input.headSha);
      },
    },
    {
      name: "agent",
      run: "address:agent",
      needs: ["prepare"],
      when: ({ needs }) => out(needs, "prepare", "go") === "true",
      reads: [ADDRESS_INPUT],
      writes: [ADDRESS_RESULT],
      bundle: { file: ADDRESS_BUNDLE, branch: () => ADDRESS_REF },
      async execute(io) {
        const result = await addressAgent(io.host, io.config, {
          input: readJson<AddressInput>(io, "address.json"),
          headDir: io.env("HEAD_DIR"),
          ...(io.cwd === undefined ? {} : { cwd: io.cwd }),
        });
        writeJson(io, "address-result.json", result);
      },
    },
    {
      name: "publish",
      run: "address:publish",
      needs: ["prepare", "agent"],
      when: ({ needs }) => resultOf(needs, "agent") === "success",
      reads: [ADDRESS_INPUT, ADDRESS_RESULT],
      writes: [],
      async execute(io) {
        const bundle = join(io.outDir(), ADDRESS_BUNDLE);
        const committed = existsSync(bundle);
        if (committed) await io.host.git.importBundle(bundle, ADDRESS_REF);
        await addressPublish(io.host, io.config, {
          input: readJson<AddressInput>(io, "address.json"),
          stdout: readJson<{ stdout: string }>(io, "address-result.json").stdout,
          committed,
          runUrl: io.env("RUN_URL"),
        });
      },
    },
  ],
};

const closeoutFlow: FlowDefinition = {
  workflow: WORKFLOW_FILES.closeout,
  jobs: [
    {
      name: "closeout",
      run: "closeout",
      needs: [],
      reads: [],
      writes: [],
      async execute(io) {
        io.log(await closeout(io.host, { prNumber: numberFrom(io, "PR_NUMBER"), branch: io.env("PR_BRANCH"), merged: io.env("PR_MERGED") === "true" }));
      },
    },
  ],
};

export const FLOW_DEFINITIONS: Readonly<Record<FlowName, FlowDefinition>> = { spec, implement, review, address, closeout: closeoutFlow };

/**
 * Reports whether `job` runs, given the results of the jobs before it. Like
 * GitHub, a job without `always` runs only when every job it needs succeeded.
 */
export function runsAfter(job: JobDefinition, needs: Needs, env: (name: string) => string | undefined): boolean {
  if (job.always !== true && job.needs.some((name) => resultOf(needs, name) !== "success")) return false;
  return job.when === undefined || job.when({ needs, env });
}

/** Returns each job that `run.ts` accepts, by the name the workflows pass, from the flow definitions. */
export function jobTable(): Record<string, (io: JobIo) => Promise<void>> {
  const table: Record<string, (io: JobIo) => Promise<void>> = {};
  for (const flow of Object.values(FLOW_DEFINITIONS)) {
    for (const job of flow.jobs) {
      const existing = table[job.run];
      if (existing !== undefined && existing !== job.execute) throw new Error(`two flows define different code for the job "${job.run}"`);
      table[job.run] = job.execute;
    }
  }
  return table;
}
