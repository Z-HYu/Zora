import { t } from "../i18n/locale";
import jsonPatch, { type Operation } from "fast-json-patch";
import { z } from "zod";

const catalog = "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json";
const surfaceSchema = z.object({
  a2ui_operations: z.tuple([z.object({
    version: z.literal("1.0"),
    createSurface: z.object({
      surfaceId: z.string().min(1),
      catalogId: z.literal(catalog),
      components: z.array(z.object({ id: z.string(), component: z.enum(["Card", "Column", "Text"]) }).passthrough()),
      dataModel: z.object({ tool: z.object({ name: z.string(), status: z.string() }) })
    })
  })])
});
type Surface = z.infer<typeof surfaceSchema>;

/** A tool surface binds labels to data so updates do not replace the layout. */
export function toolSurface(toolCallId: string, name: string) {
  const message_id = "a2ui-surface-" + toolCallId;
  return {
    message_id, tool_call_id: toolCallId, activity_type: "a2ui-surface",
    content: surfaceSchema.parse({ a2ui_operations: [{
      version: "1.0",
      createSurface: {
        surfaceId: message_id, catalogId: catalog,
        components: [
          { id: "root", component: "Card", child: "body" },
          { id: "body", component: "Column", children: ["title", "state"] },
          { id: "title", component: "Text", text: { "@path": "/tool/name" } },
          { id: "state", component: "Text", text: { "@path": "/tool/status" } }
        ],
        dataModel: { tool: { name, status: t("tool.running") } }
      }
    }] })
  };
}

export function toolUpdate(toolCallId: string, status: "completed" | "denied" | "failed" | "cancelled") {
  const labels = { completed: t("tool.completed"), denied: t("tool.denied"), failed: t("tool.failed"), cancelled: t("tool.cancelled") };
  return {
    message_id: "a2ui-surface-" + toolCallId, tool_call_id: toolCallId, activity_type: "a2ui-surface",
    patch: [{ op: "replace", path: "/a2ui_operations/0/createSurface/dataModel/tool/status", value: labels[status] }]
  };
}

/** Apply a patch atomically to a copy. Layout, identity and catalog are immutable. */
export function reduceSurface(previous: Surface | undefined, frame: {
  type: string; messageId: string; activityType: string; content?: unknown; patch?: unknown[];
}): Surface {
  if (frame.activityType !== "a2ui-surface") throw new Error("Unsupported activity");
  let value = frame.content;
  if (frame.type === "ACTIVITY_DELTA") {
    if (!previous || !frame.patch?.length) throw new Error("Missing activity snapshot or patch");
    const patch = frame.patch as Operation[];
    for (const op of patch) {
      if (op.op !== "replace" || !/^\/a2ui_operations\/0\/createSurface\/dataModel\/tool\/(status|name)$/.test(op.path)) {
        throw new Error("Invalid surface update");
      }
    }
    value = jsonPatch.applyPatch(previous, patch, true, false, true).newDocument;
  }
  const result = surfaceSchema.parse(value);
  if (result.a2ui_operations[0].createSurface.surfaceId !== frame.messageId) throw new Error("Invalid surface ID");
  return result;
}
