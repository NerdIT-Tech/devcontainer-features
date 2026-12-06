// The first job of the spec and implement flows. It answers one question: does
// this event start the flow? Workflow YAML never names a label, so the answer
// comes from lifecycle.ts.

import { FLOWS, startsFlow, type Flow } from "./lifecycle.ts";

export function isFlow(value: string): value is Flow {
  return (FLOWS as readonly string[]).includes(value);
}

/** Reports whether a workflow event starts `flow`. An empty label counts as none. */
export function gate(flow: Flow, eventName: string, eventLabel: string | undefined): boolean {
  return startsFlow(flow, eventName, eventLabel === "" ? undefined : eventLabel);
}
