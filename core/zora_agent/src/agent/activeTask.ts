import type { AgentMessage } from "./state";

export interface ActiveTaskContext {
  request: string;
  supplements: string[];
  constraints: string[];
  sourceMessageIds: string[];
  completed?: boolean;
}

// Checkpoints store constraints once, at the top level. Read both layouts so
// summaries written by earlier versions continue to work without migration.
export type TaskCheckpoint = Omit<ActiveTaskContext, "constraints"> & { constraints?: string[] };

interface TaskHistory {
  activeTask?: TaskCheckpoint;
  goal: string;
  currentRequest?: string;
  initialGoal?: string;
  constraints?: string[];
  constraintsOverflow?: boolean;
}

const confirmation = /^(?:继续|好的|好|行|可以|收到|明白|了解|没问题|确认|开始|开始吧|继续吧|下一步|go ahead|continue|proceed|go on|next|ok|okay|yes|yep|sure|got it|sounds good)$/i;
const explicitGoal = /^(?:请|现在)?(?:目标改为|目标改成|重新定义为|换个任务|改目标|新任务|change goal\b|new task\b)/i;
// "Change to" alone may be a change of language, ordering or output format.
// Require a replacement action before clearing the old subject and rules.
const replacement = /^(?:请|现在)?(?:改为|改成|换成|instead\b|switch to\b)[，,：:\s]*(?:只|仅|请)?(?:分析|研究|整理|核对|检查|修复|创建|生成|执行|审查|翻译|编写|总结|review\b|analyze\b|create\b|fix\b|write\b|summarize\b)/i;
const completed = /^(?:已完成|已经完成|任务完成|done\b|completed\b)/i;
// A generic action ("generate a report", "check again") does not identify
// a new subject. Only infer a transition after completion, with a new object.
const newSubject = /^(?:(?:接下来|现在|另外|请|帮我)[，,：:\s]*)*(?:分析|研究|整理|翻译|修复|analyze\b|research\b|translate\b|fix\b)\s*(?!以上|这|上述|上面|刚才|前面|结果|报告|一[下遍]|it\b|this\b|the results\b)\S{3,}/i;
const constraint = /不要|(?:^|[，,：:\s]|请|千万|务必|一定)别|禁止|只|仅|取消|撤销|必须|约束|不能|不得|不允许|\b(?:don't|do not|only|must|cancel|never|without|draft)\b/i;
const materialHeader = /^.{0,24}必须(?:参考|保留|包含|使用|阅读).{0,40}?(?:材料|资料|附录|附件|原文|文档)/;

export function isConfirmationOnly(text: string): boolean {
  const stripped = text.replace(/[。！!.,，？?\s]+$/g, "").trim();
  return !stripped || confirmation.test(stripped);
}

function splitRequirements(text: string) {
  const rules: string[] = [];
  const other: string[] = [];
  for (const raw of text.split(/[\n。；;!！?？]+|\.\s+/)) {
    const clause = raw.trim().replace(/\s+/g, " ");
    if (!clause) continue;
    if (!constraint.test(clause)) {
      other.push(clause);
      continue;
    }
    // Pasted material may follow the instruction without even a line break.
    // Keep the directive, and scan the remainder for additional restrictions.
    const header = clause.length > 128 && clause.match(materialHeader);
    if (header) {
      rules.push(header[0]);
      const rest = clause.slice(header[0].length);
      const next = rest.search(constraint);
      if (next !== 0) other.push(next < 0 ? rest : rest.slice(0, next));
      if (next >= 0) rules.push(rest.slice(next));
    } else {
      rules.push(clause);
    }
  }
  return { rules, supplement: rules.length ? other.join("\n") : text.trim().replace(/\s+/g, " ") };
}

// Only fold the supplied interval. The archived state and live view use the same
// reducer, but only the archived interval is written to the next checkpoint.
export function reduceTask(messages: AgentMessage[], history?: TaskHistory) {
  let goal = history?.goal ?? "";
  let initialGoal = history?.initialGoal ?? goal;
  const previous = history?.activeTask;
  let task: ActiveTaskContext = {
    request: previous?.request ?? (history?.currentRequest || goal),
    supplements: [...(previous?.supplements ?? [])],
    constraints: [],
    sourceMessageIds: [...(previous?.sourceMessageIds ?? [])],
    completed: previous?.completed
  };
  const stored = previous?.constraints ?? history?.constraints ?? [];
  const rules = new Set(stored.flatMap(rule =>
    rule.length > 128 && materialHeader.test(rule) ? splitRequirements(rule).rules : [rule]
  ));
  let constraintsOverflow = history?.constraintsOverflow ?? false;
  let continuesHistory = !!task.request;

  for (const msg of messages) {
    if (msg.role === "assistant") {
      task.completed = completed.test(msg.content.trimStart());
      continue;
    }
    if (msg.role !== "user" || task.sourceMessageIds.includes(msg.id)) continue;
    const text = msg.content.trim().replace(/\s+/g, " ");
    if (isConfirmationOnly(text)) continue;
    const revised = explicitGoal.test(text) || replacement.test(text);
    const implicit = task.completed && newSubject.test(text);
    const { rules: clauses, supplement } = splitRequirements(msg.content);
    if (!task.request || revised || implicit) {
      task = { request: text, supplements: [], constraints: [], sourceMessageIds: [] };
      continuesHistory = false;
      // An inferred topic change is not permission to lift a user restriction.
      if (revised) {
        rules.clear();
        constraintsOverflow = false;
      }
      if (!goal || revised) goal = text.slice(0, 180);
      if (!initialGoal) initialGoal = goal;
    } else if (text !== task.request && supplement && !task.supplements.includes(supplement)) {
      task.supplements.push(supplement);
    }
    task.completed = false;
    for (const clause of clauses) rules.add(clause);
    task.sourceMessageIds.push(msg.id);
  }
  task.constraints = [...rules];
  return { task, goal, initialGoal, continuesHistory, constraintsOverflow };
}

export function taskText(task: ActiveTaskContext, includeConstraints = true): string {
  const lines = [`Current goal: ${task.request}`];
  const extra = task.supplements.filter(s => !task.constraints.includes(s));
  if (extra.length) lines.push("Additional requirements:", ...extra.map(s => "- " + s));
  const constraints = task.constraints.filter(c => !task.request.includes(c));
  if (includeConstraints && constraints.length) lines.push("Constraints:", ...constraints.map(c => "- " + c));
  return lines.join("\n");
}
