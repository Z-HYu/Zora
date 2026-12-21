import type { AgentMessage } from "./state";
import type { ContentPart } from "../events/protocol";
import { classifyTaskHeuristic } from "./task_router";
import { imageToolSchema, requestedImageSize } from "../models/parameterResolver";
import type { ImageEndpointConfig } from "../models/image";

export function isDirectImageRequest(message: AgentMessage, input: ContentPart[]): boolean {
  const textPart = input.find(part => part.type === "text");
  if (textPart?.intent === "image.generate") return true;
  const text = message.content.trim();
  // Explicit commands can contain arbitrary prompt text, including line breaks.
  if (/^(?:生成(?:一张)?图片|生图|文生图|图生图|image\.generate)\s*[:：]/i.test(text)) return true;
  const command = text.replace(/^(?:请(?:你)?|帮我|给我|please\s+|麻烦你?)\s*/i, "").replace(/^帮我\s*/, "");
  const route = classifyTaskHeuristic(text);
  if (["capability_query", "planning", "explanation", "history_help", "self_management"].includes(route.reason) ||
      /(?:不要|禁止|别)(?:再)?(?:画|生成|执行|出图)|只分析|只描述|只写|提示词|\bprompt\b|吗[?？]?$|[?？]$/i.test(command)) {
    return false;
  }
  if (/^(?:生成|绘制|画).*(?:图表|流程图|架构图|思维导图).*(?:代码|脚本|mermaid)|^(?:生图|图生图|生成图片)(?:功能|模型|任务|接口|流程|原理|怎么|如何|为什么)/i.test(command)) return false;
  if (route.reason === "image_intent") return true;
  if (/然后|接着|\band then\b/i.test(command)) return false;
  if (/^(?:生图|图生图|画一[张幅只个]|生成一幅)/.test(command)) return true;
  if (!message.attachments?.some(a => a.kind === "image")) return false;

  const edit = /^(?:重绘|改图|合成|融合|换背景|抠图|扩图|修图|(?:编辑|修改).{0,12}(?:图|照片|背景|颜色))|^(?:edit|redraw|combine|merge|restyle|transform)\b.*\b(?:images?|pictures?|photos?|these|this)\b/i;
  const reference = /^(?:参考|根据|基于|使用|结合|按照|用|将|把|以|仿照|给这|为这)/;
  const renderAction = /生成(?:一[张幅]|.*?(?:图|海报|头像|插画|壁纸|照片|封面))|绘制|重绘|画一|合成|融合|换成|改成|改为|变成|替换|修改|编辑|去掉|去除|换背景|图生图/;
  return edit.test(command) || (reference.test(command) && renderAction.test(command));
}

// Resolve only explicit render controls. The original prompt is never rewritten.
export function directImageInput(prompt: string, endpoint: ImageEndpointConfig | null) {
  const props = imageToolSchema(endpoint).properties;
  const options: Record<string, string | number> = { prompt };
  if ("count" in props) {
    const count = /(?:生成|绘制|画|出图)\s*([1-9]\d*|[一二两三四])\s*[张幅]|(?:generate|draw|create)\s+(\d+)\s+(?:images|pictures|photos)/i.exec(prompt);
    const n = count?.[1] ?? count?.[2];
    if (n) options["count"] = ({ 一: 1, 二: 2, 两: 2, 三: 3, 四: 4 } as Record<string, number>)[n] ?? Number(n);
  }
  if (!requestedImageSize(prompt)) {
    const ratio = /\b(1:1|2:3|3:2|3:4|4:3|4:5|5:4|9:16|16:9|21:9)\b/.exec(prompt)?.[1] ??
      (/竖版|竖屏|纵向/.test(prompt) ? "9:16" : /横版|横屏|横向/.test(prompt) ? "16:9" : undefined);
    if (ratio && "aspectRatio" in props) options["aspectRatio"] = ratio;
    if (ratio && "size" in props && /^gpt-image-/i.test(endpoint?.modelId ?? "")) {
      const [w, h] = ratio.split(":").map(Number);
      options["size"] = w === h ? "1024x1024" : w! > h! ? "1536x1024" : "1024x1536";
    }
  }
  return options;
}
