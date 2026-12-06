// The command-line entry point that every factory workflow job runs:
//
//   tsx .sandcastle/run.ts <job>
//
// The job table lives in cli.ts, which the `software-factory` command shares.

import { main } from "./cli.ts";

await main(process.argv.slice(2));
