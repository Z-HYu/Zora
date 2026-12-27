import { t } from "../../i18n/locale";
import type { DispatchResult } from "../../tools/dispatcher";
import {
  isArtifactPath,
  offloadLargeToolOutput,
  readArtifactSourceMeta
} from "../../artifacts";
import { truncateTextToTokens } from "../context/compactor";
import type { ToolCallRequest, ToolMessageStatus } from "../run/state";
import { fileReadPage, toolEvidence } from "./tool-evidence";

export interface ToolOutcome {
  status: ToolMessageStatus;
  result: unknown;
  summary: string;
  reason?: string;
  userDenied?: boolean;
  observationData?: unknown;
}

export function deniedOutcome(reason: string, userDenied = false): ToolOutcome {
  const message = reason === "kill_switch_engaged" ? t("tool.killSwitch")
    : reason === "tool_denied" ? t("tool.unavailable") : reason;
  return {
    status: "denied",
    result: { error: reason },
    reason,
    userDenied,
    summary: t("tool.errorSummary", message)
  };
}

export function dispatchOutcome(
  call: ToolCallRequest,
  dispatch: DispatchResult
): ToolOutcome {
  if (!dispatch.ok) {
    const error = dispatch.error ?? t("tool.failure");
    return {
      status: "failed",
      result: { error, timedOut: dispatch.timedOut },
      summary: t("tool.errorSummary", error)
    };
  }

  const result = dispatch.result;
  const failed =
    call.toolName === "shell.run" &&
    !!result &&
    typeof result === "object" &&
    "exitCode" in result &&
    typeof result.exitCode === "number" &&
    result.exitCode !== 0;
  const path =
    call.toolName === "file.read" &&
    call.input &&
    typeof call.input === "object" &&
    "path" in call.input &&
    typeof call.input.path === "string"
      ? call.input.path
      : undefined;

  const readingArtifact = Boolean(path && isArtifactPath(path));
  const page =
    call.toolName === "file.read" ? fileReadPage(result, path) : undefined;

  // Reading an artifact must not create another artifact for the same page.
  const offload = readingArtifact
    ? undefined
    : offloadLargeToolOutput(
        call.runId,
        call.id,
        call.toolName,
        result,
        undefined,
        page?.source
      );

  let summary: string;
  let observationData = result;
  if (offload?.offloaded) {
    observationData = {
      offloaded: true,
      path: offload.artifactRelPath,
      lines: offload.totalLines,
      ...(page && { source: page.source })
    };
    summary = page?.header
      ? `[source ${page.header}]\n${offload.summary}`
      : offload.summary;
    if (call.toolName === "shell.run" || call.toolName === "memory.search") {
      summary =
        truncateTextToTokens(toolEvidence(call.toolName, result), 192) +
        "\n" +
        summary;
    }
  } else {
    const evidence = toolEvidence(call.toolName, result, path);
    const originalSource =
      readingArtifact && path ? readArtifactSourceMeta(path) : undefined;
    if (originalSource) {
      const origHeader = Object.entries(originalSource)
        .map(([k, v]) => `${k}=${v}`)
        .join(" ");
      summary = truncateTextToTokens(
        `[source ${origHeader}]\n${evidence}`,
        4096
      );
      observationData = {
        ...(result && typeof result === "object" && !Array.isArray(result)
          ? (result as Record<string, unknown>)
          : { value: result }),
        source: originalSource
      };
    } else {
      summary = truncateTextToTokens(evidence, 4096);
    }
  }

  return {
    status: failed ? "failed" : "completed",
    result,
    summary,
    observationData
  };
}
