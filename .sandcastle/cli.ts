// The factory's command-line dispatch, shared by `tsx .sandcastle/run.ts <job>`
// and the `software-factory <job>` command. Both entry points call `main`, so
// they run the same jobs from one table.
//
// The jobs come from the flow definitions in shared/flows.ts. This file loads
// the repository config from .factory/config.ts in the working directory and
// builds the real host with the credentials the job holds. A job reads its
// inputs from environment variables and artifact files, and writes its
// outputs. Jobs hand results to later jobs only through files in OUT_DIR,
// which the workflow uploads, and through the host.

import { mkdirSync } from "node:fs";
import { requireEnv, setOutput } from "./shared/env.ts";
import { jobTable, type JobIo } from "./shared/flows.ts";
import { AGENT_EMAIL, AGENT_NAME } from "./shared/identity.ts";
import { loadConfig } from "./shared/load-config.ts";
import { realHost } from "./shared/real-host.ts";

const JOBS: Record<string, (io: JobIo) => Promise<void>> = {
  ...jobTable(),

  // Not a flow job: the agent jobs read the agent's git identity in a step.
  async identity(io) {
    io.output("name", AGENT_NAME);
    io.output("email", AGENT_EMAIL);
  },
};

/** Runs the job that `argv` names, or throws an error that lists the valid jobs. Checks the name before it reads the environment. */
export async function main(argv: readonly string[]): Promise<void> {
  const name = argv[0] ?? "";
  const job = Object.hasOwn(JOBS, name) ? JOBS[name] : undefined;
  if (job === undefined) {
    throw new Error(`unknown job "${name}". Jobs: ${Object.keys(JOBS).join(", ")}`);
  }
  // Load the repository config from the checkout the job runs in, not from this file's location.
  const config = await loadConfig(process.cwd());
  await job({
    host: realHost({
      repository: requireEnv("GITHUB_REPOSITORY"),
      appSlug: process.env["FACTORY_APP_SLUG"] ?? "",
      dispatchRef: config.defaultBranch,
      ...(process.env["APP_TOKEN"] === undefined ? {} : { pushToken: process.env["APP_TOKEN"] }),
    }),
    config,
    env: requireEnv,
    optionalEnv: (key) => {
      const value = process.env[key];
      return value === undefined || value === "" ? undefined : value;
    },
    outDir: () => {
      const dir = requireEnv("OUT_DIR");
      mkdirSync(dir, { recursive: true });
      return dir;
    },
    cwd: process.cwd(),
    output: setOutput,
    log: (message) => console.log(message),
  });
}
