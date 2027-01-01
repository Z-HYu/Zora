# Zora Event Protocol 方案

The Runtime and Flutter use AG-UI events on WebSocket connections. Commands and the SQLite event journal retain their domain schemas. See sections 5, 8.6, 9 and 11 for the transport contract.

> 下一版通信方案见 [Gateway 网关设计](gateway.md)。业务调用计划切换到 JSON-RPC 2.0 over HTTP，`error.code` 保留整数，`error.data.code` 提供语义字符串。持久化事件的信封和 Replay V2 序号语义保持不变。

## 1. 目标

Zora Event Protocol 定义 Agent Runtime、Flutter 前端、Web 控制台、远程设备和聊天入口之间如何交换命令、状态、流式文本、工具调用、审批、动态 UI 和错误。

一句话定义：

```text
Zora Event Protocol = AG-UI-compatible profile + Zora custom events + transport adapters
```

它解决的问题：

- Flutter 如何实时显示 agent run timeline。
- 模型 token 如何流式输出到前端。
- 工具调用、审批、结果如何同步。
- Skill 激活和执行过程如何展示。
- **模型推理摘要（Reasoning）如何按事件展示（禁止客户端伪造「思考中」）**。
- A2UI/GenUI 动态 UI 如何安全传递。
- 手机/Web 如何远程指挥桌面节点。
- 断线重连后如何回放事件。
- 审计日志如何和 UI 事件对齐。

## 2. 总体结论

采用分层协议：

```text
Event Semantics:
  AG-UI-compatible events
  + Zora custom events

Local Transport:
  local WebSocket / IPC typed command API
  + Stream<AG-UI Event>

Remote Transport:
  JSON-RPC 2.0 over WebSocket
  + encrypted CommandEnvelope

Model Streaming Adapter:
  SSE / provider-native streaming
  -> normalized into ZoraEvent

Tool Schema:
  MCP-like tool schema
  -> tool events exposed through AG-UI profile
```

原则：

- 前端发 command，Agent 回 event stream。
- Event 是 UI 状态同步和审计的事实来源之一。
- 本机和远程使用同一套 event schema，不同 transport。
- AG-UI 负责 agent/frontend 事件语义。
- MCP-like schema 负责 agent/tool 交互。
- A2UI/GenUI payload 只通过受控 custom event 传递。
- 高风险动作不能只靠事件确认，必须进入 Policy Engine。

## 3. 架构位置

macOS 内置翻译插件已接入[受限 SDK](../packages/plugin-sdk/README.md)。Flutter 通过现有本机 WebSocket 发送 `plugin.open`、`plugin.start`、`plugin.cancel`。Bun 仅向原连接发送 `plugin.reply`（按 `payload.command_id` 关联）和 `plugin.stream`（按 `payload.task_id` 与 `seq` 排序）。临时翻译任务不创建 run，也不写入聊天回放。断线或事件缺失时报告中断，用户可以重新发起。

工作区扩展见 [任务工作区插件方案](workspace-plugins.md#84-command-和-event)：增加 workspace/document/job 事件，文档操作采用 revision 与幂等 ID，手工编辑使用独立 workspace stream。本文原有 run stream 保留；禁止将文档更新编码成 message.delta，或为每次编辑伪造 run。

```text
Flutter UI / Web Control / Mobile Control
        |
        | Commands
        v
Event Gateway
        |
        | ZoraEvent Stream
        v
Bun/TS Agent Runtime
        |
        +-- Agent Runtime
        +-- Model Router
        +-- Skill System
        +-- Tool Registry
        +-- Policy Engine
        +-- Audit Log
```

Event Gateway 是逻辑模块，不一定是独立进程。

本机 Flutter：

```text
Flutter
  -> local WebSocket / IPC command
  -> Bun/TS Agent Runtime
  -> Stream<ZoraEvent>
  -> Flutter state store
```

远程控制：

```text
Mobile/Web/Chat
  -> JSON-RPC command
  -> Relay encrypted forward
  -> Target Zora Node
  -> Policy Engine
  -> ZoraEvent stream
  -> Control client
```

## 4. 协议分工

| 协议/格式 | 用途 | 是否核心 |
|---|---|---|
| AG-UI profile | Agent 到前端的 run、message、tool、state 事件 | yes |
| Zora custom events | approval、device、skill、A2UI、policy、audit | yes |
| JSON-RPC 2.0 | 远程/Web command request/response | yes |
| WebSocket | 双向远程事件流 | yes |
| Local WebSocket / IPC stream | 本机 Flutter 与 Bun sidecar 事件流 | yes |
| SSE | 模型 provider token stream adapter | adapter only |
| MCP-like tool schema | 工具描述和调用，不直接当 UI 协议 | yes, for tools |
| A2UI | Tool status surfaces | v1.0 basic catalog |

不要直接用 MCP 当 UI 事件协议。MCP 更适合 agent 和工具、资源、外部 context provider 之间通信；前端需要的是 run timeline、审批状态、token delta、UI patch、device 状态和错误恢复。

## 5. AG-UI WebSocket events

Every outgoing frame passes the `@ag-ui/core` 1.0.8 `EventSchema`. Runtime subscribers and SQLite use the domain event names described in section 8. Live WebSocket events, replay events and staged frames use the same projection. This is a breaking wire change. Upgrade the Runtime and Flutter together.

```json
{
  "type": "TEXT_MESSAGE_CONTENT",
  "timestamp": 1780000000000,
  "messageId": "6cd83ef4-65d5-4a19-a59b-7d02dfa15fe8",
  "delta": "你好",
  "metadata": {
    "eventId": "0b9b49f2-bbd6-4529-8481-08ef1c18d658",
    "runId": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
    "threadId": "f0bb30a4-bc3a-4acd-8617-515505902053",
    "runSeq": 2,
    "seq": 42,
    "source": "agent",
    "scope": "local",
    "role": "assistant",
    "traceId": "trace_abc",
    "parentEventId": "197b0fd6-48c3-4be1-903f-53eb163b18bc"
  }
}
```

Use top-level fields defined by the specific AG-UI event type. `RUN_STARTED` and `RUN_FINISHED` carry top-level `threadId` and `runId`. Other emitted events carry the run and thread identifiers in flat `metadata` when applicable. Use `metadata.eventId` for deduplication, `metadata.runSeq` for turn order, and contiguous `metadata.seq` for replay. The timestamp is in Unix milliseconds. Control events have sequence zero.

Domain-specific events use `CUSTOM` with the domain name in `name` and its data in `value`. This includes thread management, approvals, model telemetry, skills, plugins and device responses. Commands retain their current envelope. Examples with dotted event names and `payload` below describe the internal journal or reducer unless explicitly labeled as wire frames.

## 6. Command Envelope

前端到 agent 的操作使用 command。远程场景下 command 被放入加密的 `CommandEnvelope`。

命令顶层可选的 `locale` 指定系统提示、工具展示和错误消息的语言。Flutter 发送 `zh` 或 `en`，Runtime 也接受 `zh-CN`、`en-US` 等地区标签。缺少该字段时读取 `ZORA_LOCALE`，默认中文。配对控制端同样把 `locale` 放在 `device.command` 外层，保持已有签名和密文格式。该字段仅用于展示，不参与认证、授权或工具选择。

Runtime 在创建任务时将语言写入 `runs.locale`。审批、恢复和重启后的续执行使用创建时的语言。不同连接和并发命令相互隔离。事件广播、历史回放和待审批摘要保留原始内容。状态码、事件名、工具名与用户输入保持原值。

本地 command 示例：

```json
{
  "command_id": "cmd_001",
  "type": "run.create",
  "locale": "zh",
  "created_at": 1780000000000,
  "actor_id": "user_local",
  "target_device_id": "device_macbook",
  "payload": {
    "thread_id": "f0bb30a4-bc3a-4acd-8617-515505902053",
    "run_id": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
    "input": [
      { "type": "text", "text": "帮我整理 Downloads" }
    ],
    "privacy_mode": "local_only"
  }
}
```

配对设备通过 `device.command` 提交签名信封。加密信封的请求示例如下，密文承载输入内容。

```json
{
  "command_id": "cmd_002",
  "type": "device.command",
  "created_at": 1780000000000,
  "actor_id": "user_mobile",
  "target_device_id": "device_macbook",
  "payload": {
    "version": 2,
    "commandId": "cmd_002",
    "actorId": "user_mobile",
    "targetDeviceId": "device_macbook",
    "intent": "run.create",
    "runId": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
    "threadId": "f0bb30a4-bc3a-4acd-8617-515505902053",
    "requestedPrivacy": "local_only",
    "expiresAt": 1780000060000,
    "nonce": "...",
    "ciphertext": "...",
    "signature": "..."
  }
}
```

## 7. Core Commands

Thread 保存会话标题、历史消息和上下文摘要。每次输入在同一个 Thread 下创建新的 Run，每个 Run 有自己的状态、消息、工具调用、审批和事件序列。`thread_id`、`run_id`、`message_id`、`event_id`、`tool_call_id` 均使用 UUID v4。配对设备在签名的命令信封中将 `threadId` 放在 `runId` 后面。

| Command | 用途 |
|---|---|
| `thread.create` | 接受可选的 `thread_id` 和 `title`，广播 `thread.created` |
| `thread.list` | 返回 `thread.list_response`，按更新时间倒序排列，包含 `active_run_id`、`latest_run_id`、`latest_run_seq` 和 `latest_event_seq` |
| `thread.rename` | 按 `thread_id` 设置 `title`，广播 `thread.renamed` |
| `thread.delete` | 取消当前执行，级联删除会话记录并广播 `thread.deleted` |
| `thread.messages` | 按 `thread_id` 分页读取消息，可传 `before_id` 和 `limit`，默认 50 条，上限 500 条 |
| `run.create` | 传入 `thread_id` 和非空 `input` 数组。首次发送时可同时创建会话。省略 `run_id` 时由 Runtime 分配 |
| `run.list` | 传入 `thread_id`，返回该会话的 `run.list_response`，每条执行记录包含 `run_seq`，按该值降序排列 |
| `run.cancel` | 按 `run_id` 取消执行 |
| `run.pause` | 按 `run_id` 暂停执行。工具执行期间只允许取消，避免重复调用 |
| `run.resume` | 按 `run_id` 恢复已暂停的执行，沿用原序列 |
| `run.model.set` | 按 `run_id` 设置当前执行的 `model_id` |
| `approval.resolve` | 一起校验 `run_id`、`tool_call_id`、`approval_id`，提交 `approved` 或 `denied` |
| `events.replay` | 按 `run_id` 和 `from_seq` 回放，必须指定 `replay_version: 2` |
| `device.list` | 列设备 |
| `device.command` | 远程设备命令 |

同一会话只允许一个活跃 Run，暂停和等待审批也占用该位置。重复的执行 ID 返回 `RUN_ALREADY_EXISTS`，并发输入返回 `THREAD_BUSY`。拒绝命令时发送带 `command_id` 和 `command_type` 的 `error` 回执，序号为 0。已开始执行的 Run 通过事件流报告进度和结果。

`thread.delete` 或历史清理成功后，Runtime 在当前用户的本地数据库中记录删除标记。标记仅包含 `thread_id`，与会话删除在同一事务提交，重启后仍生效。迟到的本地或配对 `run.create` 和显式 `thread.create` 不能复用已标记的 ID，Runtime 返回 `THREAD_DELETED`，不会启动执行。客户端应同步会话列表，用户主动新建会话时使用新 ID。删除不存在的会话返回 `THREAD_NOT_FOUND`，不占用新 ID。升级前已删除的 ID 无法补记。

`thread.messages_response` 返回 `thread_id`、`messages`、`has_more` 和 `next_before_id`。首屏取最新一页，页内按 `run_seq` 升序排列，同轮消息按写入顺序排列。向前翻页时把 `next_before_id` 传给 `before_id`，游标对应的消息不重复返回。每条消息含 `id`、`thread_id`、`run_id`、`run_seq`、`role`、`content_json` 和 `created_at`。

SQLite stores `messages.content_json` as TEXT containing an array of final AG-UI Message objects. The history API returns that array as JSON. The first entry owns the row ID and role. Additional entries carry visible reasoning and activity snapshots. A tool call belongs to its triggering assistant message. Tool results have their own rows. Only the primary message supplies model context.

同一条助手消息可包含多个 `toolCalls`。各项的 `TOOL_CALL_START.parentMessageId` 相同，`toolCallId` 各自独立。每项的开始、参数、结束帧依次发布。多个结果可能乱序到达，客户端按调用 ID 关联结果和审批，按助手声明顺序展示，同名调用也要分别保留。

For each persisted event, one immediate transaction writes the journal and the validated AG-UI frame in `message_frames`, keyed by `(run_id, seq)`. For an associated message it advances `last_seq`, `frame_count` and `updated_at`. The assistant row starts with `[]`. History reads fold active frames on demand. Pauses and approvals keep staging intact. Completion, cancellation and failure fold the final arrays and clear staging in the same transaction. A missing stage is rebuilt from the contiguous journal. Invalid owners, missing journal entries and invalid activity patches fail the transaction. Publication follows commit.

Pausing an assistant stream leaves its message open. Resume keeps the same `runId` and `messageId` and appends only new `TEXT_MESSAGE_CONTENT` deltas. The stream has one `TEXT_MESSAGE_START` and, on completion, one `TEXT_MESSAGE_END`. Continuation instructions are private to the model request and never enter conversation history.

The run terminal event supplies `terminal` in history. A stop with visible text carries `metadata.interruptedMessageId` on `RUN_FINISHED` with `outcome.type = "cancelled"`. The journal stores the identifier as `interrupted_message_id`. The next turn receives the original text, including trailing whitespace. Saved messages never advance the replay cursor.

客户端按消息行的 `id` 匹配事件中的 `message_id`。已持久化的消息以数据库正文为准，即使回放尚未到达该消息的完成事件。未持久化的消息继续累积实时增量。历史快照和本地回显都不推进回放游标。当前执行由 `active_run_id` 确定，旧轮次的迟到事件只更新对应轮次。

### 7.1 命令回执与状态确认

以下写操作通过 `command.ack` 或 `error` 报告受理结果。回执使用 `seq = 0`，只发给请求连接，不写入 `event_log`，也不会被 Replay V2 回放。业务事件可能先于回执到达。迟到或重复的回执不能覆盖已确认状态。

| 命令 | 业务确认依据 |
|---|---|
| `thread.create`、`thread.rename`、`thread.delete` | 对应的 `thread.created`、`thread.renamed`、`thread.deleted` 或重新查询的会话快照 |
| `run.create` | `run.started` 和同一 Run 的用户消息事件。每次提交使用新的 `run_id`，相同文本也按不同轮次处理 |
| `run.pause`、`run.resume`、`run.cancel` | `run.paused`、状态为 `running` 的 `run.status_changed`、`run.cancelled` |
| `run.model.set` | 同一 Run 且 `model_id` 匹配的 `run.model_changed` |
| `approval.resolve` | 按 `run_id`、`approval_id` 和 `tool_call_id` 核对 `approval.resolved` 及其决定 |

以下是创建请求受理后的 `command.ack` 载荷示例。后续执行仍可能失败或等待审批。

```json
{
  "command_id": "cmd_001",
  "command_type": "run.create",
  "thread_id": "f0bb30a4-bc3a-4acd-8617-515505902053",
  "run_id": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f"
}
```

- 请求方在发送前分配 `command_id`，按当前数据源、命令 ID、命令类型和目标对象关联回执。审批回执额外携带 `approval_id`、`tool_call_id`。回放事件顶层的 `command_id` 专供分页请求使用。
- 配对创建使用外层 `device.command`，客户端使外层 ID 与签名内的 `commandId` 一致。Runtime 使用信封中的 ID 和 `command_type = run.create`，并保留 `device.command_accepted` 或 `device.command_rejected` 兼容响应。授权检查在信封解析之前失败时，`error` 对应外层命令。已缓存的配对成功响应按签名主体与命令 ID 返回原始目标，避免再次执行。
- 明确拒绝时，`error.payload` 带有可用关联字段、`code` 和 `message`。例如 `INVALID_RUN_STATE`、`APPROVAL_NOT_FOUND`、`FORBIDDEN`。命令被拒绝不会自行将已有 Run 标为执行失败。
- `COMMAND_OUTCOME_UNKNOWN`、超时或断线表示结果尚未核实。客户端先重新查询会话、审批或按原 Run 回放，不自动重发写命令。`thread.list_response`、`approval.list_response`、`thread.messages_response` 均带有请求的 `payload.command_id`。
- 会话摘要的 `latest_event_seq` 表示快照中 `latest_run_id` 的最大持久化事件序号，无事件或无 Run 时为 0。先比较轮次 `latest_run_seq`，再在同一 Run 内比较事件序号。旧摘要不能逆转更新的执行状态。摘要不推进回放游标。

### Model management replies

Model commands return control frames with the originating `payload.command_id`.
`model.test_response` reports the probe result. A successful add or update
returns `model.list_response` with `added_id` or `updated_id`. Validation
failures use `model.add_response`. Listing, activation and deletion return the
full catalog. The catalog consumes confirmed lists independently of the form.
A form must match its own request before accepting a probe or closing on save.
Deploy the matching Runtime with this client. Older uncorrelated replies
cannot confirm an in-flight form operation.

## 8. Event 类型

### 8.1 Run 生命周期

| Event | 用途 |
|---|---|
| `run.started` | 每轮仅发布一次，序号为 1 |
| `run.status_changed` | 状态变化，恢复执行时返回 `running` |
| `run.paused` | 暂停 |
| `run.cancelled` | 取消 |
| `thread.history_removed` | 批量清理提交后向已连接客户端广播。`payload.thread_ids` 仅包含已删除的对话 ID。无 `run_id`，`seq=0`，不持久化、不回放。客户端同步清除列表项、时间线和已删除的选中项。 |
| `run.completed` | 完成 |
| `run.failed` | 失败 |
| `step.started` | 可选：子步骤开始（对齐 AG-UI `STEP_STARTED`） |
| `step.finished` | 可选：子步骤结束（对齐 AG-UI `STEP_FINISHED`） |

示例：

```json
{
  "type": "run.status_changed",
  "run_id": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
  "thread_id": "f0bb30a4-bc3a-4acd-8617-515505902053",
  "run_seq": 2,
  "seq": 3,
  "payload": {
    "status": "waiting_for_approval"
  }
}
```

`step.*` payload 建议：`{ "step_name": "model_call", "step_id": "step_1" }`。复杂 loop 可选用；MVP 可不发。

### 8.2 Message 和模型流

| Event | 用途 |
|---|---|
| `message.started` | 开始一条 assistant/user/system 消息 |
| `message.delta` | 文本增量 |
| `message.completed` | 消息完成 |
| `model.started` | 模型调用开始 |
| `model.delta` | 模型 token 或 chunk |
| `model.completed` | 模型调用结束 |
| `model.failed` | 模型调用失败 |

示例：

```json
{
  "type": "message.delta",
  "run_id": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
  "thread_id": "f0bb30a4-bc3a-4acd-8617-515505902053",
  "run_seq": 2,
  "seq": 12,
  "payload": {
    "message_id": "3d70d5a7-8fea-4c24-a645-9436eaff9bdd",
    "role": "assistant",
    "delta": "我先检查 Downloads 目录。"
  }
}
```

UI 约定：`message.delta` 按 `message_id` 拼接；**尚无任何正文时不要渲染空的「生成中」气泡**。

### 8.2.1 Reasoning（推理可见性，对齐 AG-UI）

AG-UI 将原 `THINKING_*` **废弃**，统一为 `REASONING_*`。Zora 用点分名，边界层再映射 SCREAMING_SNAKE。

| Event | AG-UI | 用途 |
|---|---|---|
| `reasoning.started` | `REASONING_START` | 开始一段推理上下文 |
| `reasoning.message.started` | `REASONING_MESSAGE_START` | 开始可展示的推理消息 |
| `reasoning.message.delta` | `REASONING_MESSAGE_CONTENT` | 推理摘要文本增量（非 raw CoT） |
| `reasoning.message.completed` | `REASONING_MESSAGE_END` | 推理消息结束 |
| `reasoning.completed` | `REASONING_END` | 推理上下文结束 |
| `reasoning.encrypted` | `REASONING_ENCRYPTED_VALUE` | 加密推理态透传；**前端不解密、不展示明文** |

示例：

```json
{
  "type": "reasoning.message.delta",
  "run_id": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
  "thread_id": "f0bb30a4-bc3a-4acd-8617-515505902053",
  "run_seq": 2,
  "seq": 10,
  "payload": {
    "message_id": "d3e94b98-67c0-48fc-90e1-19c5b32a47db",
    "delta": "先确认用户意图，再决定是否调用工具。"
  }
}
```

**产品硬规则（相对 v0.1 明确化）：**

1. **只有** Runtime 发出 `reasoning.*` 时，UI 才展示推理区。
2. **禁止** Flutter 在无事件时合成「正在思考…」过程卡。
3. 模型不提供 reasoning stream 时：**不发** 这些事件，时间线保持安静（用户 → 已开始 → 助手 message / tool）。
4. 展示内容仅为可公开摘要；密文只走 `reasoning.encrypted`。

典型序列：

```text
reasoning.started
  → reasoning.message.started
  → reasoning.message.delta*
  → reasoning.message.completed
→ reasoning.completed
```

### 8.3 Tool events

| Event | 用途 |
|---|---|
| `tool.requested` | agent 请求调用工具 |
| `tool.approval_required` | 工具需要审批 |
| `tool.started` | 工具开始执行 |
| `tool.progress` | 工具进度 |
| `tool.completed` | 工具完成 |
| `tool.failed` | 工具失败 |
| `tool.denied` | 工具被拒绝 |

示例：

```json
{
  "type": "tool.requested",
  "run_id": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
  "thread_id": "f0bb30a4-bc3a-4acd-8617-515505902053",
  "run_seq": 2,
  "seq": 18,
  "payload": {
    "tool_call_id": "d8268570-302f-4708-9bad-536f3d85d755",
    "tool_name": "file_write",
    "risk": "medium",
    "requires_approval": true,
    "skill_id": "file-organizer",
    "preview": {
      "path": "/Users/a1111/Downloads/plan.json"
    }
  }
}
```

### 8.4 Approval events

| Event | 用途 |
|---|---|
| `approval.requested` | 请求用户审批 |
| `approval.updated` | 审批内容更新 |
| `approval.resolved` | 用户批准或拒绝 |
| `approval.expired` | 审批超时 |

示例：

```json
{
  "type": "approval.requested",
  "run_id": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
  "thread_id": "f0bb30a4-bc3a-4acd-8617-515505902053",
  "run_seq": 2,
  "seq": 20,
  "payload": {
    "approval_id": "28c8a6b3-48f6-4976-a356-421f54d76c99",
    "tool_call_id": "d8268570-302f-4708-9bad-536f3d85d755",
    "risk": "high",
    "summary": "Agent 想运行 shell 命令",
    "details": {
      "command": "ls ~/Downloads"
    }
  }
}
```

前端确认：

```json
{
  "command_id": "cmd_approve_001",
  "type": "approval.resolve",
  "created_at": 1780000000000,
  "actor_id": "user_local",
  "target_device_id": "device_macbook",
  "payload": {
    "thread_id": "f0bb30a4-bc3a-4acd-8617-515505902053",
    "run_id": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
    "tool_call_id": "d8268570-302f-4708-9bad-536f3d85d755",
    "approval_id": "28c8a6b3-48f6-4976-a356-421f54d76c99",
    "decision": "approved"
  }
}
```

### 8.5 Skill events

| Event | 用途 |
|---|---|
| `skill.matched` | 找到候选 skill |
| `skill.activated` | 当前 run 启用 skill |
| `skill.loaded` | 已加载 `SKILL.md` |
| `skill.permission_required` | 需要 skill 权限 |
| `skill.validation_failed` | 输入/输出 schema 校验失败 |
| `skill.completed` | skill 执行完成 |

这些事件对应 `docs/skills.md`，并映射为 AG-UI custom events。

### 8.6 A2UI tool surfaces

An executing tool emits `ACTIVITY_SNAPSHOT` with `replace: true`, `activityType: "a2ui-surface"`, and a stable `messageId` of `a2ui-surface-<toolCallId>`. The activity contains `content.a2ui_operations`, an array with an A2UI 1.0 `createSurface` message. The allowed basic catalog components are Card, Column and Text. The bound model is `dataModel.tool` with name and status fields.

An `ACTIVITY_DELTA` carries a JSON Patch in its top-level `patch`. The current renderer accepts string replacements of the tool name or status only. For example, the completed tool sends the following patch.

```json
[
  {"op":"replace","path":"/a2ui_operations/0/createSurface/dataModel/tool/status","value":"已完成"}
]
```

Flutter applies the patch to a copy and updates the native surface. History contains one final `activity` message per surface. Archived surfaces are read-only. Approvals continue through authenticated approval commands.

### 8.7 Remote 和 Device events

| Event | 用途 |
|---|---|
| `device.connected` | 设备上线 |
| `device.disconnected` | 设备离线 |
| `device.status_changed` | 设备状态变化 |
| `remote.command_received` | 目标设备收到远程命令 |
| `remote.command_rejected` | 远程命令被拒绝 |
| `remote.command_completed` | 远程命令完成 |

### 8.8 Policy 和 Audit events

| Event | 用途 |
|---|---|
| `policy.checked` | 完成策略检查 |
| `policy.violation` | 违反策略 |
| `audit.created` | 产生审计记录 |
| `error` | 通用错误 |

`audit.created` 是 UI 可见事件；真正审计记录仍写入 `audit_events` 表。

## 9. AG-UI Mapping

The following mapping applies at the socket boundary.

| Zora Event | AG-UI 对应 | 备注 |
|---|---|---|
| `run.started` | `RUN_STARTED` | 可选扩展 `parentRunId` / `input`（AG-UI draft） |
| `run.completed` / `run.cancelled` | `RUN_FINISHED` | `outcome.type` is `success` or `cancelled` |
| `run.failed` | `RUN_ERROR` | `message` / `code` |
| `step.started` | `STEP_STARTED` | 可选 |
| `step.finished` | `STEP_FINISHED` | 可选 |
| `message.started` | `TEXT_MESSAGE_START` | |
| `message.delta` | `TEXT_MESSAGE_CONTENT` | `delta` 非空 |
| `message.completed` | `TEXT_MESSAGE_END` | |
| `tool.requested` | `TOOL_CALL_START` | |
| `tool.args_delta` | `TOOL_CALL_ARGS` | JSON argument fragment |
| `tool.arguments_completed` | `TOOL_CALL_END` | Arguments complete |
| `tool.progress` | custom / activity | |
| `tool.completed` / `tool.failed` / `tool.denied` | `TOOL_CALL_RESULT` | `metadata.toolStatus` distinguishes outcomes |
| `reasoning.started` | `REASONING_START` | 见 §8.2.1；**勿用已废弃 THINKING_*** |
| `reasoning.message.started` | `REASONING_MESSAGE_START` | |
| `reasoning.message.delta` | `REASONING_MESSAGE_CONTENT` | |
| `reasoning.message.completed` | `REASONING_MESSAGE_END` | |
| `reasoning.completed` | `REASONING_END` | |
| `reasoning.encrypted` | `REASONING_ENCRYPTED_VALUE` | 客户端透传 |
| `state.snapshot`（可选） | `STATE_SNAPSHOT` | 后续；MVP 用 replay |
| `state.delta`（可选） | `STATE_DELTA` | JSON Patch |
| `activity.snapshot` / `activity.delta` | `ACTIVITY_SNAPSHOT` / `ACTIVITY_DELTA` | A2UI v1.0 |
| `skill.*` | AG-UI `CUSTOM` | `name` = zora 类型 |
| `approval.*` | `CUSTOM` | The existing run waits for a decision |
| `ui.render_requested` | AG-UI custom | GenUI |
| `device.*` | AG-UI custom | |

Live delivery and Replay V2 use the same encoder.

**过程卡 / 推理区展示原则（与 AG-UI 一致）：**

- 过程卡：来自 **真实** tool / skill / approval / step / activity 事件。
- 推理区：来自 **真实** `reasoning.*` 事件。
- 二者都 **不是** 客户端在 `run.started` 后自动填的占位。

## 10. 传输层

### 10.1 Local Flutter Transport

本机 Flutter 使用：

```text
local WebSocket / IPC
  command API
  Stream<ZoraEvent>
```

Local command API：

```text
createRun(input, options) -> RunId
sendMessage(runId, content) -> CommandAck
resolveApproval(approvalId, decision) -> CommandAck
cancelRun(runId) -> CommandAck
subscribeEvents(runId?, fromSeq?) -> Stream<ZoraEvent>
replayEvents(runId, fromSeq, limit) -> List<ZoraEvent>
```

### 10.2 Remote WebSocket Transport

远程控制使用：

```text
JSON-RPC 2.0 over WebSocket
```

原因：

- 双向。
- 适合手机/Web/桌面控制台。
- 可以承载 command response 和 event push。
- 比 SSE 更适合审批、取消、远程设备状态。

### 10.3 SSE Adapter

SSE 只用于模型 provider 或只读 Web 控制台：

```text
provider SSE
  -> Model Router
  -> model.delta events
  -> UI event stream
```

前端不要直接依赖 provider SSE 格式。

## 11. 状态同步和回放

Event Store 规则：

- 创建 Run 时，SQLite 在同一写事务内按 `thread_id` 取最大 `run_seq` 加一并插入记录。首轮为 1，唯一索引 `uq_runs_thread_seq` 约束 `(thread_id, run_seq)`。暂停与恢复沿用原轮次。
- 每个 run 的持久化事件按 `(run_id, seq)` 唯一且连续递增（`seq >= 1`），`event_log` 通过唯一索引 `uq_event_log_run_seq` 强制约束。
- 非持久化事件（`persist: false`）与管理响应（如 `system.capabilities`、`events.replay_response`）固定使用 `seq = 0`，不写入 `event_log`，不推进持久化序列。
- `EventBus.publish` 在单个 SQLite `immediate` 事务内分配 `seq` 并原子提交 `transition.persist()`、`event_log` 与 `audit_events`；以该运行已提交的最大序号加一作为下一序号，提交成功后才通知订阅者。
- 断线重连后，客户端可通过 `/health`、`device.paired`、`device.hello_ok`、建连推送的 `system.capabilities` 或显式 `system.capabilities` 命令协商回放能力：
  ```json
  {
    "replay_versions": [2],
    "default_replay_limit": 500,
    "max_replay_limit": 1000
  }
  ```
- 重复事件通过 `event_id` 去重。命令按 `command_id` 关联回执，普通写操作不保证可重复执行。

### 11.1 Replay V2 分页与高水位确认

版本缺失或不等于 2 时，仅返回带有 `UNSUPPORTED_REPLAY_VERSION` 的错误回执。

- **V2（`replay_version: 2`）**：
  - 请求 payload：`{ run_id, from_seq?: >=1 (默认 1), limit?: >=1 (默认 500，上限 1000), through_seq?: >=0 | null, replay_version: 2 }`。
  - 服务端在单个 SQLite 读快照内确定 `high_watermark`；首段 `through_seq` 为 `null` 时固定为当前 `high_watermark`，后续分页携带同一 `through_seq` 以避免无限追赶实时尾部。
  - Replay sends events in ascending order with `metadata.isReplay` and `metadata.commandId`. A control frame reports the verified cursor.
    ```json
    {
      "type": "CUSTOM",
      "name": "events.replay_response",
      "timestamp": 1780000000000,
      "metadata": {
        "eventId": "8c45673f-d9cc-47eb-b36c-29ebf2516598",
        "seq": 0,
        "source": "system",
        "scope": "local",
        "commandId": "cmd_replay_01"
      },
      "value": {
        "command_id": "cmd_replay_01",
        "run_id": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
        "from_seq": 1,
        "through_seq": 150,
        "high_watermark": 150,
        "last_returned_seq": 150,
        "next_from_seq": 151,
        "returned_count": 150,
        "has_more": false,
        "ok": true
      }
    }
    ```
  - 空历史返回 `ok: true`、`high_watermark: 0`、`through_seq: 0`、`last_returned_seq: null`、`next_from_seq: 1`、`returned_count: 0`、`has_more: false`。
  - 输入、权限和游标错误包括 `INVALID_INPUT`、`UNSUPPORTED_REPLAY_VERSION`、`FORBIDDEN`、`RUN_NOT_FOUND`、`CURSOR_AHEAD`。
  - 缺失或无法解码的事件触发 `HISTORY_GAP`。仅发送本页已验证的连续前缀，再返回一次关联 `command_id` 的失败回执。遇到损坏记录时，`expected_seq` 和 `actual_seq` 都指向该记录，游标不会越过它。
  - 意外的查询失败返回 `INTERNAL_ERROR`。所有失败回执均为 `ok: false`。

推荐表：

```sql
CREATE TABLE event_log (
  id TEXT PRIMARY KEY,
  run_id TEXT NOT NULL,
  thread_id TEXT NOT NULL,
  seq INTEGER NOT NULL CHECK (seq >= 1),
  type TEXT NOT NULL,
  source TEXT NOT NULL,
  scope TEXT NOT NULL,
  trace_id TEXT,
  parent_event_id TEXT,
  payload_json TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  FOREIGN KEY (thread_id, run_id) REFERENCES runs(thread_id, id) ON DELETE CASCADE
);

CREATE UNIQUE INDEX uq_event_log_run_seq ON event_log(run_id, seq);
```

开发阶段直接初始化当前 [SQLite 表结构](../agent/src/database/db.ts)。首次打开缺少 `runs.run_seq` 的旧库时会重建会话相关表，旧会话会丢失。没有备份、数据迁移或降级模式。

`event_log` 和 `audit_events` 的区别：

| 表 | 用途 |
|---|---|
| `event_log` | UI timeline、重连回放、运行状态恢复 |
| `audit_events` | 安全审计、合规、不可否认记录 |

部分事件会同时写两张表，例如 `tool.requested`、`approval.resolved`、`policy.violation`。

## 12. 错误模型

错误事件：

```json
{
  "type": "error",
  "run_id": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
  "thread_id": "f0bb30a4-bc3a-4acd-8617-515505902053",
  "run_seq": 2,
  "seq": 99,
  "payload": {
    "code": "POLICY_DENIED",
    "message": "shell_run requires approval",
    "recoverable": true,
    "details": {}
  }
}
```

错误 code 建议：

```text
INVALID_COMMAND
RUN_NOT_FOUND
POLICY_DENIED
APPROVAL_REQUIRED
APPROVAL_EXPIRED
TOOL_FAILED
MODEL_BACKEND_UNAVAILABLE
MODEL_PRIVACY_RESTRICTED
SKILL_NOT_FOUND
UI_COMPONENT_NOT_ALLOWED
REMOTE_DEVICE_OFFLINE
UNAUTHORIZED_REMOTE_ACTOR
```

## 13. 安全规则

事件协议不能绕过安全边界。

必须遵守：

- command 必须有 `actor_id` 和 `command_id`。
- 远程 command 必须签名并加密。
- relay 不得读取 command 明文。
- 前端收到 `ui.render_requested` 不得执行代码。
- approval 必须绑定 `approval_id`、`run_id`、`tool_call_id`。
- 高风险工具不能只靠 `ui.action` 批准，必须调用 `approval.resolve`。
- local-only run 的事件 payload 不得包含可上传到 cloud 的敏感原文。
- 日志中不得写 API key、token、私钥。
- 远程触发的 command 默认风险提升一级。

敏感信息处理：

```text
full content -> local store
event payload -> redacted preview
remote event -> stricter redaction
audit event -> structured summary + hash when needed
```

## 14. TypeScript Runtime 接口草案

```ts
export type EventSource = "user" | "agent" | "tool" | "model" | "system" | "remote";
export type EventScope = "local" | "remote" | "relay";

export interface ZoraEvent {
  schemaVersion: "zora.event.v1";
  eventId: string;
  type: string;
  runId?: string;
  threadId?: string;
  seq: number;
  createdAt: number;
  source: EventSource;
  scope: EventScope;
  traceId?: string;
  parentEventId?: string;
  payload: unknown;
}

export interface EventBus {
  publish(event: ZoraEvent): Promise<void>;
  subscribe(filter: EventFilter): AsyncIterable<ZoraEvent>;
  replay(runId: string, fromSeq: number, limit: number): Promise<ZoraEvent[]>;
}
```

Command handler：

```ts
export interface CommandHandler {
  handleCommand(command: ZoraCommand): Promise<CommandAck>;
}
```

## 15. Flutter State Store

Flutter 不应该把 event 当零散 callback 处理。推荐建立统一 store：

```text
EventStream
  -> EventReducer
  -> AppState
  -> UI widgets
```

Reducer 负责：

- 拼接 `message.delta`。
- 按 `run_id` 更新执行状态。每轮有独立的起始事件与终态。
- 更新 tool call 状态。
- 拼接 / 开关 `reasoning.*`（无事件则不展示推理 UI）。
- 显示 approval。
- 渲染 A2UI panel。
- 合并 device status。
- 对重复 `event_id` 去重。
- 检测 seq 缺口并触发 replay。

Timeline 构建约定：

```text
按 thread_id 读取会话消息，按 run_id 划分轮次
轮内：用户消息 → 已开始 →（过程卡：仅真实过程事件）→（推理区：仅 reasoning.*）→ 助手消息 → 完成/失败
禁止：无 reasoning 事件时合成「正在思考…」；禁止空助手气泡占位
```

## 16. 分阶段实现计划

### Phase E1：Event Envelope 和本地 Stream

目标：

- 定义 `ZoraEvent`。
- Bun/TS Agent Runtime 能发布事件。
- Flutter 能订阅事件流。

验收：

- 创建 run 后出现 `run.started`。
- 模拟回复产生 `message.delta`。
- Flutter 按 Thread 展示历史消息，每个 Run 独立跟踪连续序号。

Agent prompt：

```text
请实现 Zora Event Protocol 的本地 MVP。根据 docs/event-protocol.md 定义 ZoraEvent、EventBus、subscribeEvents 本地 WebSocket/IPC API。Agent Runtime 创建 run 时发布 run.started、message.delta、run.completed。Flutter 用统一 reducer 渲染 run timeline。
```

### Phase E2：Event Store 和 Replay

目标：

- 事件持久化。
- 支持断线重连回放。

验收：

- event_log 表保存 run events。
- `replayEvents(runId, fromSeq)` 可返回历史事件。
- Flutter 检测 seq 缺口后能补拉。

Agent prompt：

```text
请为 Zora Event Protocol 增加 event_log 持久化和 replay。每个 run 内 seq 单调递增。Flutter reducer 需要按 event_id 去重，并在 seq 缺口时调用 replayEvents。
```

### Phase E3：Tool / Approval / Skill Events

目标：

- Tool Registry、Approval flow、Skill System 全部发标准事件。

验收：

- tool.requested、approval.requested、approval.resolved 可显示在 timeline。
- skill.activated 可显示在 timeline。
- 高风险工具仍然必须走 approval。

Agent prompt：

```text
请把 Tool Registry、Approval flow 和 Skill System 接入 Zora Event Protocol。所有工具调用、审批请求、审批结果、skill activation 都必须发布 ZoraEvent，并写入 event_log。不要改变 Policy Engine 的安全决策。
```

### Phase E4：Remote WebSocket Transport

目标：

- Web/手机可以通过 WebSocket 收发 command/event。

验收：

- JSON-RPC `run.create` 可以在目标设备创建 run。
- 事件通过 WebSocket 推送回控制端。
- 远程 command 使用 CommandEnvelope 签名和加密。

Agent prompt：

```text
请实现 Zora Event Protocol 的远程 WebSocket transport。使用 JSON-RPC 2.0 承载 command，使用 ZoraEvent 推送事件。远程 command 必须放入签名加密的 CommandEnvelope。relay 不得读取明文 payload。
```

### Phase E5：AG-UI Compatibility Layer

目标：

- 支持 AG-UI-compatible event name 和 adapter。

验收：

- ZoraEvent 可以转换为 AG-UI lifecycle/text/tool/custom events。
- 前端仍然可以使用 Zora event reducer。
- skill、approval、A2UI 走 AG-UI custom events。

Agent prompt：

```text
请实现 AG-UI compatibility adapter。保留 ZoraEvent 作为内部事件格式，在边界层提供 AG-UI event mapping。run/message/tool 映射为标准 AG-UI 事件；reasoning 映射为 REASONING_*；skill/approval/ui/device 映射为 custom events。不要使用已废弃的 THINKING_*。
```

### Phase E6：Reasoning 事件（AG-UI REASONING_*）

目标：

- Runtime 在模型提供推理摘要时发出 `reasoning.*`。
- Flutter 仅依据这些事件渲染推理区。
- 删除/禁止任何客户端合成的 thinking 过程卡。

验收：

- 无 `reasoning.*` 时 timeline **没有**「正在思考…」卡片。
- 有 `reasoning.message.delta` 时出现可折叠推理摘要，结束后可收起。
- `reasoning.encrypted` 仅存储透传，不在 UI 展示明文。

Agent prompt：

```text
请按 docs/event-protocol.md §8.2.1 实现 reasoning 事件：Agent Runtime 在支持时发布 reasoning.started / reasoning.message.* / reasoning.completed；Flutter EventReducer 与 timeline 只消费真实 reasoning 事件。禁止客户端伪造 thinking 过程卡。映射 AG-UI 时使用 REASONING_*，不要使用 THINKING_*。
```

## 17. MVP 范围

第一版必须实现：

```text
ZoraEvent envelope
run/message/tool/approval event types
local WebSocket/IPC Stream<ZoraEvent>
event reducer
event_log persistence
replayEvents
basic AG-UI mapping
```

第一版不实现：

```text
完整 AG-UI SDK 依赖
复杂 CRDT 状态同步
多前端并发编辑
第三方动态 UI 代码执行
开放式 event plugin
强制所有模型都发 reasoning（无则安静）
```

## 18. Coding Agent 全局规则

给后续 coding agent 的约束：

```text
你正在实现 Zora Event Protocol。

必须遵守：
1. 前端发 command，Agent 回 event，不要让前端直接改 run 内部状态。
2. 每个事件必须有 event_id、type、seq、created_at、source、scope。
3. 每个 Run 内 seq 从 1 连续递增。下一轮使用新的 run_id。
4. 工具、审批、skill、policy 相关事件必须写 event_log，关键安全事件也要写 audit_events。
5. 远程 command 必须签名和加密。
6. A2UI/GenUI payload 只能渲染注册组件，不能执行代码。
7. local-only 模式不能通过事件 payload 泄露敏感数据。
8. Flutter 必须通过 reducer 消费事件，不能到处散落订阅逻辑。
9. 新事件类型需要补 schema、reducer 和最小验收路径。
10. 禁止客户端合成 thinking/reasoning UI；推理只展示 reasoning.* 事件内容。
11. AG-UI 对齐使用 REASONING_*，不要使用已废弃的 THINKING_*。
```

## 19. 外部参考

- AG-UI Overview: https://docs.ag-ui.com/
- AG-UI Events: https://docs.ag-ui.com/concepts/events
- AG-UI Reasoning（REASONING_* 取代 THINKING_*）: https://docs.ag-ui.com/concepts/events
- JSON-RPC 2.0: https://www.jsonrpc.org/specification
- WebSocket RFC 6455: https://www.rfc-editor.org/rfc/rfc6455
- Server-Sent Events: https://developer.mozilla.org/en-US/docs/Web/API/Server-sent_events
- Bun WebSocket: https://bun.com/docs/api/websockets

## 20. v0.1.1 修订摘要（相对 v0.1）

在 **不改变** 原文档架构、传输、表结构、E1–E5 阶段与示例的前提下，增量补充：

| 变更 | 说明 |
|---|---|
| §8.1 | 补充 `step.started` / `step.finished`；多轮 `run.started` 终态说明 |
| §8.2 | 空 message 不渲染气泡 |
| **§8.2.1** | 新增 Reasoning 事件与产品硬规则 |
| §9 | 扩展 AG-UI 映射（reasoning / step / state / activity）；过程卡展示原则 |
| §15 | reducer 多轮终态、reasoning、timeline 约定 |
| **§16 E6** | Reasoning 实现阶段 + agent prompt |
| §18 | 规则 10–11：禁止合成 thinking；用 REASONING_* |

**未改动：** envelope、command 列表、tool/approval/skill/ui/device、传输层、event_log SQL、E1–E5 目标与验收正文（仅 E5 prompt 补了 reasoning 一句）。
