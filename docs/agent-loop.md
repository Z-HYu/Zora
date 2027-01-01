# Zora Agent Loop 实现方案

日期：2026-06-24  
状态：v0.2，核心 loop 已落地（L1–L5 级别 MVP，见 `agent/src/agent/`）

## 1. 目标

Zora Agent Loop 是 Bun/TypeScript Agent Runtime 的核心执行循环。它负责把用户意图转成可审计、可暂停、可恢复的任务执行过程。

一句话定义：

```text
Agent Loop = Run State Machine + Model Call + Tool Call + Policy Approval + Observation + Event Stream
```

它必须做到：

- 支持流式模型输出。
- 支持 tool calling。
- 高风险工具调用前进入审批。
- 审批期间可暂停，审批后可恢复。
- 每一步写入 event log 和 audit log。
- 可取消、可超时、可限制步数。
- 崩溃或重启后可以从持久化状态恢复。
- Skill、Memory、Model Router、Tool Registry、Policy Engine 都通过清晰接口接入。

## 2. 架构位置

```text
Flutter / Web / Mobile
        |
        | command
        v
Event Protocol
        |
        v
Bun/TS Agent Runtime
        |
        +-- Agent Loop
        |     +-- Run Store
        |     +-- Context Builder
        |     +-- Model Router
        |     +-- Tool Dispatcher
        |     +-- Approval Gate
        |     +-- Observation Writer
        |
        +-- Skill System
        +-- Tool Registry
        +-- Policy Engine
        +-- Event Bus
        +-- Audit Log
```

正确执行链路：

```text
User Input
  -> run.create (thread_id, new run_id)
  -> run.started (seq 1)
  -> message.started / message.delta / message.completed (user)
  -> context build (thread summary + recent messages)
  -> model infer
  -> text delta 或 tool call
  -> policy check
  -> approval if needed
  -> tool execute
  -> observation append
  -> next loop step
  -> final answer
```

模型不能直接执行工具。所有工具调用必须走：

```text
Tool Call Request -> Tool Registry -> Policy Engine -> Approval -> Executor -> Audit Log
```

## 3. 代码结构

从 [AgentRunner](../agent/src/agent/runner.ts) 进入 [agentLoop](../agent/src/agent/loop/agent-loop.ts)。每次启动或恢复时，[prepareTurn](../agent/src/agent/loop/prepare-turn.ts) 先处理输入、待执行的已批准工具和路由。直接生图、本地回复和自管理请求在准备阶段完成或暂停。需要模型推理的任务进入主循环。

```text
agent/src/
  agent/
    runner.ts             # 对外命令入口
    loop/
      agent-loop.ts       # 预算检查、上下文组装、模型推理和工具调用
      prepare-turn.ts     # 初始化、恢复和路由
      budgets.ts          # 步数、工具调用次数和运行时间限制
    run/                  # 状态、存储、生命周期和重启恢复
    routing/              # 显式命令、模型意图识别、结果校验和技能激活
    context/              # 提示词、上下文构建和历史压缩
    inference/            # 流式推理、输出解析和消息提交
    execution/
      tool-batch.ts       # 批次队列与恢复
      tool-scheduler.ts   # 连续读取分组与并发上限
      tool-call.ts        # 单项请求、审批和执行
      record-outcome.ts   # 独立保存结果与观察记录
    handlers/             # 直接生图、自管理和本地回复
  artifacts/              # 工具产物存储和读取
  events/bus.ts           # 事件持久化、审计和订阅分发
  models/                 # 模型后端和推理策略
  policies/               # 权限策略
  tools/                  # 工具注册、分发和实现
```

[RunnerContext](../agent/src/agent/run/runner-context.ts) 由每个 AgentRunner 独立持有，管理中断信号、审批凭据和本轮路由。[runStore](../agent/src/agent/run/store.ts) 管理运行状态。审批决定提交后，[审批处理函数](../agent/src/agent/execution/approval.ts) 通过 AgentRunner 继续执行同一个 run。

### 3.1 意图识别与本轮权限

1. 用户显式指定的生图模式、带分隔符的生图命令以及本机 `/status`、`/history` 命令不需要自然语言识别。模拟后端保留显式演示命令，其余输入仅模拟回答。
2. [classifyTask](../agent/src/agent/routing/classify-task.ts) 在隐私、紧急停止和预算允许时调用当前聊天模型一次。分类阶段禁用工具，只提供当前消息文本、附件类型、工具名和候选技能摘要。正式回复的模型调用另计入预算。分类失败、输出截断或请求范围不明确时停止并提示用户。
3. [任务路由](../agent/src/agent/routing/task-router.ts) 严格校验结构化结果。咨询、规划和普通回答没有工具权限。单步操作提供 `tool`，多步操作提供 `tools` 数组。Runtime 只保留声明范围与技能清单、当前策略的交集。模型返回的说明文字不能改变执行路径。
4. 自动选择仅接受本轮候选目录内的有效技能。手动选择限定技能，关闭技能时不提供候选。触发词仅用于设置页预览。自管理使用[独立的参数校验](../agent/src/agent/routing/management-route.ts)并在本机执行，详见[审批范围](skills-management.md)。
5. 按 `runId` 保留本轮决策。审批、工具结果和可恢复的暂停沿用同一范围，下一轮重新分类。追踪事件用 `purpose=routing` 区分分类请求，用 `route_model_calls` 记录此次路由的调用次数。

## 4. 核心状态模型

会话通过 `threadId` 跨轮保留上下文。每次输入生成新的 `runId`，只有暂停恢复与审批操作沿用当前执行。SQLite 约束每个会话最多同时存在一个活跃 Run。重启后，Runtime 恢复可继续的暂停状态和待审批操作，中断的执行会标记为取消。

### 4.1 RunStatus

```ts
export type RunStatus =
  | "pending"
  | "running"
  | "waiting_for_approval"
  | "waiting_for_user_input"
  | "paused"
  | "completed"
  | "failed"
  | "cancelled";
```

### 4.2 RunState

```ts
export interface RunState {
  id: string;
  threadId: string;
  userId: string;
  deviceId: string;
  status: RunStatus;
  input: ContentPart[];
  messages: AgentMessage[];
  observations: Observation[];
  activeSkillId?: string;
  pendingApprovalId?: string;
  pendingBatch?: ToolCallBatch;
  executingToolCallIds?: Set<string>;
  privacyMode: PrivacyMode;
  budgets: RunBudgets;
  counters: RunCounters;
  createdAt: number;
  updatedAt: number;
}
```

### 4.3 Budgets

```ts
export interface RunBudgets {
  maxSteps: number;          // MVP 默认 20
  maxToolCalls: number;      // MVP 默认 10
  maxRuntimeMs: number;      // MVP 默认 5 * 60 * 1000
  maxModelCalls: number;     // MVP 默认 20
  toolTimeoutMs: number;     // MVP 默认 30 * 1000
}

export interface RunCounters {
  steps: number;
  toolCalls: number;
  modelCalls: number;
  startedAt: number;
}
```

预算失败必须进入 `run.failed`，不要静默停止。

## 5. 模型输出协议

Agent Loop 只接受三类归一化模型结果：

```ts
export type AgentModelResult =
  | { type: "message_delta"; messageId: string; delta: string }
  | { type: "tool_call"; text: string; toolCalls: ToolCallRequest[] }
  | { type: "final"; messageId: string; text: string };
```

ToolCallRequest：

```ts
export interface ToolCallRequest {
  id: string;
  runId: string;
  toolName: string;
  input: unknown;
  skillId?: string;
  riskHint?: RiskLevel;
  createdAt: number;
}
```

在对话模型参数中选择「工具调用协议」。未设置时沿用 `prompt`，确认端点支持原生工具后可选择 `native`。当本轮没有可用工具时，运行时自动使用 `none`。

| 协议 | 如何处理模型输出 |
| --- | --- |
| `prompt` | [提示词协议](../agent/src/agent/tool-calling/prompt/) 读取连续的 `<<<tool_call>>>…<<<end>>>` 调用块，也支持单块内的调用数组。Markdown 代码示例保留原文。 |
| `native` | [协议适配器](../agent/src/models/adapters/tool-calling/registry.ts) 编码工具定义、合并流式参数，并在下一步回传原生调用和工具结果。正文中的协议标记只作为文本展示。 |
| `none` | 不向模型提供工具，本轮不执行工具。 |

[输出解析器](../agent/src/agent/inference/output-parser.ts) 收齐一条回复中的所有调用，为每项生成独立的本地 UUID。分片损坏、厂商 ID 重复、调用超出本轮授权范围或整批超过剩余额度时，不执行其中任何一项。通过校验后，运行时分别检查策略和审批。

### 5.1 原生工具协议

[端点解析器](../agent/src/models/adapters/request-style.ts) 优先识别明确的接口路径，再按厂商配置选择协议。声明工具、解析模型输出和回传执行结果共用同一适配器。

| 接口 | 端点示例 | 模型输出及结果回传 |
| --- | --- | --- |
| Chat Completions | OpenAI、DeepSeek、智谱、千问、Kimi、MiniMax、LM Studio、Gemini 的 `/openai`、Ollama 的 `/v1` 及自定义兼容网关 | 合并 `delta.tool_calls`，回传助手的 `tool_calls` 与包含 `tool_call_id` 的 `tool` 消息。 |
| Messages | Anthropic、DeepSeek 和 MiniMax 的 `/anthropic` 接口 | 按内容块索引还原 `tool_use`，下一条用户消息携带 `tool_result`。 |
| Gemini 原生 | `:streamGenerateContent` | 读取完整的 `functionCall`，保留所在片段的签名，并用 `functionResponse` 回传结果。不启用 `partialArgs` 增量参数模式。 |
| Ollama 原生 | `/api/chat` | 从 NDJSON 读取对象参数，通过 `tool_name` 关联结果。 |

本地调用 ID 用于执行、审批和审计。厂商调用 ID 仅用于回传，厂商省略时使用本地 ID。调用参数、签名和工具声明计入输入预算。上下文裁剪时，调用与结果一起保留或一起移除。

暂停和等待审批期间，SQLite 的 `tool_calls.native_call_json` 暂存厂商调用 ID、来源标识和必要的签名或推理字段。只有同一轮、同一端点且模型配置匹配时才会恢复原生消息对。其他历史只保留可见文本和工具结果摘要。任务结束后清空这些回传字段。

### 5.2 同一回复的多个工具调用

一次模型回复对应一条助手消息。所有调用的 `tool_calls.message_id` 都指向这条消息，`call_index` 从 0 开始记录声明顺序。每条结果有独立的消息 ID，通过本地 `tool_call_id` 关联。相同工具可以在一条回复中出现多次。

[批次调度器](../agent/src/agent/execution/tool-scheduler.ts) 从队首选择连续的、显式声明 `executionMode: 'parallel'` 且通过低风险检查的工具。当前仅 `file_read` 和 `memory_search` 可并行，每组最多 4 项。其他工具按顺序执行，后续读取等待前面的写入或审批结束。依赖前一个工具返回值的操作应由模型在下一次回复中发起。

例如模型先读两个文件，再运行一条命令，最后读取产物。

```text
assistant A
  0  file_read(a)       ┐
  1  file_read(b)       ┘ 同组执行，逐项提交结果
  2  shell_run(command)   等待审批，批准后执行或记录拒绝
  3  file_read(output)    前一项结束后执行
assistant B               收到 A 的全部结果后生成
```

工具执行失败或用户拒绝时，该调用产生独立结果，后续请求仍须通过策略检查。拒绝技能发起的审批时，原有技能权限收回规则仍生效。可见事件按实际完成时间发布，模型按照调用声明顺序接收结果。上下文压缩会整体保留或移除该批次。

## 6. Agent Loop 伪代码

[消息提交](../agent/src/agent/inference/assistant-message.ts) 将整批调用与助手回复在同一事务提交。调用进入 `queued` 后即占用工具额度，审批和恢复不会重复计数。额度恰好用尽时仍允许模型读取最后一批结果并回答，但不再声明工具。

```ts
while (running()) {
  if (state.pendingBatch) {
    await executeToolBatch(runtime, state, policy, signal);
    continue;
  }

  checkBudgets(state);
  const context = await assembleContext(state, policy);
  const result = await streamAssistant(runtime, state.id, context, policy, backend);
  if (result.kind === 'final') {
    await completeRun(runtime, state.id, result.text);
    return;
  }
  if (result.kind !== 'tool_call') return;
}
```

[批次执行器](../agent/src/agent/execution/tool-batch.ts) 先按声明顺序逐个发布工具名称和参数，再启动同组执行。需要用户决定时，仅当前一项转入审批，剩余调用保存在队列。审批通过后先执行该项，拒绝后记录结果，再从剩余队列继续。各项结果持久化完成前不会发起下一次推理。

## 7. Context Builder

Context Builder 每一步动态构造模型上下文，避免把所有东西塞进 prompt。

输入：

```text
RunState
recent messages
observations
matched skill
memory results
available tools
privacy mode
```

输出：

```ts
export interface ModelContext {
  messages: ModelMessage[];
  tools: ToolSpec[];
  requiredCapabilities: ModelCapability[];
}
```

构造顺序：

```text
system policy
developer instructions
active skill instructions
recent conversation
relevant memory
tool observations
current user request
available tool specs
```

规则：

- Skill 只在匹配后加载。
- Tool specs 只暴露本 run 允许的工具。
- local-only 模式下，不把敏感文件原文放入 cloud backend context。
- observation 应简短、结构化，避免把工具大输出原样塞回模型。
- `relevant memory` 的来源、预算与隐私规则见 [Memory 系统方案](memory.md)。

## 8. Event 要求

Agent Loop 必须发布这些事件：

```text
run.started
run.status_changed
message.delta
message.completed
model.started
model.completed
tool.requested
tool.started
tool.completed
tool.failed
tool.denied
approval.requested
approval.resolved
skill.activated
run.completed
run.failed
run.cancelled
```

每个事件必须符合 `docs/event-protocol.md`：

```text
event_id
type
run_id
seq
created_at
source
scope
payload
```

关键安全事件还必须写 `audit_events`：

```text
tool.requested
tool.started
tool.completed
tool.failed
approval.requested
approval.resolved
policy.violation
remote.command_received
```

## 9. 持久化要求

MVP 必须持久化：

```text
runs
messages
observations
tool_calls
approvals
event_log
audit_events
skill_activations
```

恢复策略：

- 正常暂停和等待审批的模型任务可恢复待执行队列和已提交的审批决定。启动时会取消仍在运行、直接生图或需要重建技能锁定的中断任务。
- 通过 `call_index` 恢复顺序，跳过已完成或已开始执行的调用。副作用不明确时不自动重试。
- `completed`、`failed`、`cancelled` 不自动恢复。
- 恢复时先 replay event log 给前端，再等待用户明确 resume。

## 10. 取消、暂停、恢复

Command：

```text
run.pause
run.resume
run.cancel
approval.resolve
```

行为：

- 任一工具仍在执行时拒绝 `run.pause`。暂停成功后，恢复仅补发尚未提交的参数帧。
- `run.resume`：从最新持久化 state 继续执行。
- `run.cancel`：设置 cancellation flag，未开始的工具不再执行。
- 正在执行的工具如果支持 AbortSignal，立即 abort；否则等待 timeout。

## 11. 安全边界

必须遵守：

- 模型只能提出 tool call，不能直接执行。
- Tool input 必须 schema validate。
- Policy Engine 是工具执行前的硬门。
- shell/file write/delete/browser submit/message send 默认高风险。
- 远程触发 run 的风险等级默认提升一级。
- approval 必须绑定 `approvalId`、`runId`、`toolCallId`。
- local-only run 禁止上传敏感内容到 cloud model。
- 所有 tool 必须有 timeout。
- 所有 tool result 进入模型上下文前必须截断和摘要。

## 12. 分阶段开发步骤

### Phase L1：Run State Machine

目标：

- 实现 run 创建、状态流转、取消和基础事件。

任务：

- 创建 `agent/src/agent/run/state.ts`。
- 定义 `RunStatus`、`RunState`、`RunBudgets`。
- 实现 `RunStore` in-memory 版本。
- 实现 `createRun`、`cancelRun`、`getRun`。
- 发布 `run.started`、`run.status_changed`、`run.cancelled`。

验收：

- 创建 run 后状态为 `pending` 或 `running`。
- 取消 run 后不会继续执行下一步。
- event seq 单调递增。

Agent prompt：

```text
请实现 Zora Agent Loop Phase L1。新增 agent/src/agent/run/state.ts 和 runner.ts，定义 RunStatus/RunState/RunBudgets，实现 in-memory RunStore、createRun、cancelRun、getRun，并通过 EventBus 发布 run.started/run.status_changed/run.cancelled。不要接真实模型和工具。
```

### Phase L2：Mock Model Loop

目标：

- 实现最小 ReAct loop，但模型先用 mock。

任务：

- 创建 `context/context-builder.ts` 和 `inference/output-parser.ts`。
- 创建 `MockModelBackend`，返回 message delta 或 final。
- `executeRun()` 调用 mock model。
- Flutter timeline 能看到流式文本。

验收：

- 用户发消息后收到多段 `message.delta`。
- run 最终进入 `completed`。
- event log 可回放。

Agent prompt：

```text
请实现 Zora Agent Loop Phase L2。用 MockModelBackend 驱动 executeRun，支持 message.delta/message.completed/run.completed。ContextBuilder 先只放用户输入和历史消息。不要接工具，不要接真实模型。
```

### Phase L3：Tool Call Loop

目标：

- 模型可以请求工具，工具结果作为 observation 回到下一轮。

任务：

- 定义 `ToolCallRequest`。
- 实现 `ToolRegistry` 和 `ToolDispatcher`。
- 先接 `memory.search` 或 `file.read` mock 工具。
- output parser 支持 tool call。
- tool result 写入 observations。

验收：

- mock model 第一步请求工具。
- tool 执行后产生 `tool.completed`。
- 第二轮模型能看到 observation 并给 final。

Agent prompt：

```text
请实现 Zora Agent Loop Phase L3。让模型输出 tool_call 时进入 ToolRegistry 和 ToolDispatcher。先实现一个安全 mock 工具 memory.search。工具结果写入 observations，并在下一轮 ContextBuilder 中传回模型。发布 tool.requested/tool.started/tool.completed 事件。
```

### Phase L4：Policy 和 Approval Gate

目标：

- 高风险工具暂停 run，等待用户审批。

任务：

- 实现 `PolicyEngine.check(toolCall)`。
- 实现 `ApprovalStore`。
- `file.write`、`shell.run` 默认 `approval_required`。
- `resolveApproval()` 后恢复 run。

验收：

- 高风险工具不会直接执行。
- run 状态变成 `waiting_for_approval`。
- 用户拒绝后 observation 记录 denied，并继续/结束 run。
- 用户批准后工具执行，并继续下一轮。

Agent prompt：

```text
请实现 Zora Agent Loop Phase L4。接入 PolicyEngine 和 ApprovalStore。高风险工具调用必须创建 approval，run 进入 waiting_for_approval 并停止 loop。实现 approval.resolve command，批准后执行工具并恢复 executeRun，拒绝后写入 denied observation。所有审批事件写 event_log 和 audit_events。
```

### Phase L5：Budgets、Timeout 和 Abort

目标：

- 防止 agent 无限循环或工具卡死。

任务：

- 实现 `loop/budgets.ts`。
- 检查 `maxSteps`、`maxToolCalls`、`maxRuntimeMs`、`maxModelCalls`。
- ToolDispatcher 支持 timeout。
- `run.cancel` 使用 AbortSignal。

验收：

- 超过 maxSteps 后 `run.failed`。
- 工具超时后 `tool.failed`，observation 记录 timeout。
- 取消 run 后不会继续下一轮。

Agent prompt：

```text
请实现 Zora Agent Loop Phase L5。加入 RunBudgets 和 checkBudgets，限制 steps/toolCalls/runtime/modelCalls。ToolDispatcher 支持 timeout 和 AbortSignal。超限或超时必须发布 run.failed/tool.failed，并写 observation。
```

### Phase L6：Persistence 和 Resume

目标：

- run 可恢复，approval 可跨重启保留。

任务：

- 把 RunStore 从 in-memory 替换为 SQLite repository。
- 持久化 observations。
- 实现 `resumeRun(runId)`。
- 启动时扫描未完成 run。

验收：

- app 重启后能看到 waiting approval。
- 用户批准旧 approval 后 run 继续。
- running run 重启后不会自动乱跑，必须显式 resume。

Agent prompt：

```text
请实现 Zora Agent Loop Phase L6。将 runs/messages/observations/tool_calls/approvals 持久化到 SQLite。实现 resumeRun(runId)，waiting_for_approval 状态可跨重启保留。进程启动时取消执行中断的 Run，保留可恢复的暂停和待审批状态。
```

### Phase L7：Real Model Router

目标：

- 接入 OpenAI-compatible backend 和 local llama.cpp endpoint。

任务：

- Model Router 支持 provider streaming。
- output parser 兼容 text delta 和 tool call chunk。
- local-only 模式阻止 cloud backend。
- 模型错误转成 `model.failed`。

验收：

- mock、cloud、local endpoint 可切换。
- local-only 不会调用 cloud。
- provider streaming 能稳定转为 ZoraEvent。

Agent prompt：

```text
请实现 Zora Agent Loop Phase L7。把 executeRun 从 MockModelBackend 切到 ModelRouter。支持 OpenAI-compatible streaming 和 local llama.cpp endpoint。output parser 需要解析文本增量、final answer 和 tool call。local-only 模式必须禁止 cloud backend。
```

### Phase L8：Skill-aware Loop

目标：

- Skill 影响 context 和 tool call，但不能绕过安全链路。

任务：

- run 开始时调用 Skill Matcher。
- 命中后加载 `SKILL.md`。
- ContextBuilder 注入 active skill instructions。
- tool call 写入 `skillId`。
- skill activation 写入 event/audit。

验收：

- “整理 Downloads”命中 file-organizer。
- run timeline 显示 `skill.activated`。
- skill 发起高风险工具仍然需要 approval。

Agent prompt：

```text
请实现 Zora Agent Loop Phase L8。run 开始时调用 Skill Matcher，命中后加载 SKILL.md 并注入 ContextBuilder。发布 skill.activated，持久化 skill activation。所有由 skill 触发的 tool_call 带 skillId，但仍必须经过 Tool Registry、Policy Engine 和 Approval flow。
```

### Phase L9：Verification Pass

目标：

- 在 final 前增加可选验证步骤。

任务：

- 如果 run 使用了工具，final 前可调用 verifier。
- verifier 检查是否满足用户意图、是否有未处理审批、是否有工具失败。
- verifier 不执行工具，只给 continue/final/fail 建议。

验收：

- 工具失败时不会假装完成。
- 未完成审批时不会 final。
- verifier 结果写入 event log。

Agent prompt：

```text
请实现 Zora Agent Loop Phase L9。增加 final 前 verifier。verifier 读取 RunState、observations、tool_calls 和 approvals，只判断是否可以完成，不直接执行工具。未处理审批或关键工具失败时禁止 run.completed。
```

## 13. 测试计划

必须覆盖：

```text
create run
stream message delta
tool call happy path
policy denied
approval approved
approval denied
step budget exceeded
tool timeout
cancel run
resume waiting approval
local-only blocks cloud
skill activation cannot bypass approval
event seq monotonic
event replay
```

相关测试位于 `agent/test/`。

- [agent-loop.test.ts](../agent/test/agent-loop.test.ts) 覆盖主循环、预算检查和输出解析。
- [approval-recovery.test.ts](../agent/test/approval-recovery.test.ts) 覆盖审批、暂停恢复和重复执行保护。
- [resume-reply.test.ts](../agent/test/resume-reply.test.ts) 覆盖中断回复的续写。
- [prompt-policy.test.ts](../agent/test/prompt-policy.test.ts) 覆盖提示词与工具策略。

## 14. MVP Done Definition

MVP 完成标准：

- Flutter 能创建 run。
- Bun runtime 能执行单 agent loop。
- 模型可 mock，可替换为真实 backend。
- 工具调用必须经过 Policy Engine。
- 高风险工具会暂停并等待 approval。
- approval resolve 后能恢复 loop。
- 每一步都有 ZoraEvent。
- 关键安全事件写 audit log。
- step/tool/runtime timeout 生效。
- 至少 10 个核心测试通过。

## 15. Coding Agent 全局约束

给其它 coding agent 的规则：

```text
你正在实现 Zora Agent Loop。

必须遵守：
1. 不要让模型直接执行工具。
2. 所有工具调用必须经过 Tool Registry、Policy Engine、Approval Gate。
3. 每一步必须发布 ZoraEvent。
4. 工具、审批、policy、安全失败必须写 audit_events。
5. run 状态必须可持久化和恢复。
6. waiting_for_approval 期间 loop 必须停止。
7. approval.resolve 是恢复 loop 的唯一入口之一。
8. 所有工具必须有 timeout。
9. local-only 模式不得调用 cloud backend。
10. 新增功能必须补单元测试或手动验收步骤。
```
