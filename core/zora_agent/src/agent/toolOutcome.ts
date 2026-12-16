import type { DispatchResult } from "../tools/dispatcher";
import { isArtifactPath, offloadLargeToolOutput } from "./artifacts";
import { truncateTextToTokens } from "./compactor";
import type { ToolCallRequest, ToolMessageStatus } from "./state";
import { fileReadPage, toolEvidence } from "./toolEvidence";

export interface ToolOutcome {
  status: ToolMessageStatus;
  result: unknown;
  summary: string;
  reason?: string;
  userDenied?: boolean;
  observationData?: unknown;
}

export function deniedOutcome(reason: string, userDenied = false): ToolOutcome {
  return {
    status: "denied",
    result: { error: reason },
    reason,
    userDenied,
    summary: `ERROR: ${reason}`
  };
}

export function dispatchOutcome(call: ToolCallRequest, dispatch: DispatchResult): ToolOutcome {
  if (!dispatch.ok) {
    const error = dispatch.error ?? "Tool failed";
    return {
      status: "failed",
      result: { error, timedOut: dispatch.timedOut },
      summary: `ERROR: ${error}`
    };
  }

  const result = dispatch.result;
  const failed = call.toolName === "shell.run" && !!result && typeof result === "object" &&
    "exitCode" in result && typeof result.exitCode === "number" && result.exitCode !== 0;
  const path = call.toolName === "file.read" && call.input && typeof call.input === "object" &&
    "path" in call.input && typeof call.input.path === "string" ? call.input.path : undefined;

  // Reading an artifact must not create another artifact for the same page.
  const offload = path && isArtifactPath(path) ? undefined :
    offloadLargeToolOutput(call.runId, call.id, call.toolName, result);
  let summary: string;
  let observationData = result;
  if (offload?.offloaded) {
    const page = call.toolName === "file.read" ? fileReadPage(result, path) : undefined;
    observationData = {
      offloaded: true, path: offload.artifactRelPath, lines: offload.totalLines,
      ...(page && { source: page.source })
    };
    summary = page?.header ? `[source ${page.header}]\n${offload.summary}` : offload.summary;
    if (call.toolName === "shell.run" || call.toolName === "memory.search") {
      summary = truncateTextToTokens(toolEvidence(call.toolName, result), 192) + "\n" + summary;
    }
  } else {
    summary = truncateTextToTokens(toolEvidence(call.toolName, result, path), 4096);
  }
  return {
    status: failed ? "failed" : "completed",
    result, summary, observationData
  };
}
