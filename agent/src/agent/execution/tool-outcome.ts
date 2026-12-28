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

/** 一次工具请求的最终结果，供事件发布、消息持久化和后续推理使用。 */
export interface ToolOutcome {
  /** 区分完成、失败和拒绝。即使调度成功，Shell 返回非零退出码也算失败。 */
  status: ToolMessageStatus;
  /** 写入工具事件和调用记录的返回值或错误对象。大输出转存后仍保留原始结果。 */
  result: unknown;
  /** 作为工具消息传给模型的文本，可包含截断后的证据或转存文件路径。 */
  summary: string;
  /** 拒绝调用时记录的策略原因码或用户拒绝提示。 */
  reason?: string;
  /** 仅当用户明确拒绝审批时为真，用于区分用户拒绝与系统拦截。 */
  userDenied?: boolean;
  /** 写入观察记录的数据，可用文件引用替代大输出。为 `null` 或 `undefined` 时使用 `result`。 */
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
    call.toolName === "shell_run" &&
    !!result &&
    typeof result === "object" &&
    "exitCode" in result &&
    typeof result.exitCode === "number" &&
    result.exitCode !== 0;
  const path =
    call.toolName === "file_read" &&
    call.input &&
    typeof call.input === "object" &&
    "path" in call.input &&
    typeof call.input.path === "string"
      ? call.input.path
      : undefined;

  const readingArtifact = Boolean(path && isArtifactPath(path));
  const page =
    call.toolName === "file_read" ? fileReadPage(result, path) : undefined;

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
    if (call.toolName === "shell_run" || call.toolName === "memory_search") {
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
