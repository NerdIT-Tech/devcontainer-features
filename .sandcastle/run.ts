// The command-line entry point that every factory workflow job runs:
//
//   tsx .sandcastle/run.ts <job>
//
// It loads the repository config, builds the real host with the credentials
// the job holds, and runs the job from the flow definitions in
// shared/flows.ts. A job reads its inputs from environment variables and
// artifact files, and writes its outputs. Jobs hand results to later jobs only
// through files in OUT_DIR, which the workflow uploads, and through the host.

import { mkdirSync } from "node:fs";
import { config } from "./repo/config.ts";
import { requireEnv, setOutput } from "./shared/env.ts";
import { jobTable, type JobIo } from "./shared/flows.ts";
import { AGENT_EMAIL, AGENT_NAME } from "./shared/identity.ts";
import { realHost } from "./shared/real-host.ts";

const io: JobIo = {
  host: realHost({
    repository: requireEnv("GITHUB_REPOSITORY"),
    appSlug: process.env["FACTORY_APP_SLUG"] ?? "",
    dispatchRef: config.defaultBranch,
    ...(process.env["APP_TOKEN"] === undefined ? {} : { pushToken: process.env["APP_TOKEN"] }),
  }),
  config,
  env: (name) => requireEnv(name),
  optionalEnv: (name) => {
    const value = process.env[name];
    return value === undefined || value === "" ? undefined : value;
  },
  outDir: () => {
    const dir = requireEnv("OUT_DIR");
    mkdirSync(dir, { recursive: true });
    return dir;
  },
  cwd: process.cwd(),
  output: (name, value) => setOutput(name, value),
  log: (message) => console.log(message),
};

const JOBS: Record<string, () => Promise<void>> = {
  ...Object.fromEntries(Object.entries(jobTable()).map(([name, execute]) => [name, () => execute(io)])),

  // Not a flow job: the agent jobs read the agent's git identity in a step.
  async identity() {
    setOutput("name", AGENT_NAME);
    setOutput("email", AGENT_EMAIL);
  },
};

const name = process.argv[2] ?? "";
const job = JOBS[name];
if (job === undefined) {
  throw new Error(`unknown job "${name}". Jobs: ${Object.keys(JOBS).join(", ")}`);
}
await job();
