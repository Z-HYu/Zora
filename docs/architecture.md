# Zora 架构与实现计划

日期：2026-05-28  
状态：v0.1，可交给 coding agent 分阶段实现

## 1. 产品定义

Zora 是一款跨端、离线优先的自动化 agent。它可以在用户授权下理解任务、调用模型、读取上下文、控制本机或远程设备，并在高风险动作前请求用户确认。

一句话目标：

```text
让用户可以从桌面、手机、Web 或聊天入口，安全地指挥自己的设备完成真实任务。
```

Zora 不是普通聊天机器人。它的核心能力是：

- 跨端 UI：桌面、移动端、Web 后台能力逐步支持。
- 端侧 AI：本地模型、离线推理、隐私优先。
- 服务端推理：支持自建 GPU 服务和第三方云模型。
- 多模态：文本、截图、图片、音频、文件、屏幕帧。
- 操作系统自动化：桌面端控制 app、浏览器、文件、shell。
- 远程指挥：手机或聊天软件远程下令，本地设备裁决并执行。
- 安全审计：权限、确认、日志、回放、撤销提示。

## 2. 最终技术选型

### 2.1 总体结论

最终方案采用：

```text
Flutter UI
  + Bun/TypeScript Agent Runtime
  + Native Kernel / Native Adapters
  + Native Automation Adapters
  + Model Router
  + Remote Command Plane
```

架构原则：

- UI 跨端，核心逻辑不绑死 Flutter。
- agent runtime 写在 Bun/TypeScript，优先获得 AI SDK、MCP、AG-UI、LangGraph/工作流生态和快速迭代能力。
- Native Kernel 保持薄层，只负责硬权限、安全边界、系统自动化、本地推理绑定和平台能力。
- 自动化能力按平台拆 adapter。
- 模型调用统一通过 Model Router。
- 远程指挥只传命令，不直接暴露本机端口。
- 高风险动作必须经过本地 Policy Engine。

### 2.2 技术栈表

| 层 | 选型 | 说明 |
|---|---|---|
| UI | Flutter | 覆盖 macOS、Windows、Linux、iOS、Android、Web |
| UI 组件 | shadcn_flutter + Mix + Widgetbook | 现代、token 化、AI 友好、便于组件验收 |
| Agent Runtime | Bun + TypeScript | agent runtime、event protocol、skill system、model router、tool registry |
| Desktop Transport | Local WebSocket / Unix domain socket / named pipe | Flutter 与 Bun sidecar 通信 |
| Native Kernel | Rust / Swift / Kotlin / C++ 薄层 | OS 自动化、系统权限、本地推理绑定、平台安全能力 |
| Native 通信 | Platform Channels / FFI / local helper IPC | Flutter、Bun sidecar 与 native adapters 通信 |
| Async runtime | Bun runtime | 远程连接、模型流式输出、任务队列 |
| 序列化 | JSON Schema + Zod | 统一 command/event/tool schema |
| 日志 | pino / OpenTelemetry | 所有 tool/model/remote command 写结构化日志 |
| 本地数据库 | SQLite | 会话、任务、审批、审计、设置 |
| 向量检索 | sqlite-vec 优先，LanceDB 作为桌面增强 | 跨端优先用 SQLite 扩展；桌面大规模 multimodal 可接 LanceDB |
| 本地 LLM | llama.cpp / GGUF | 默认离线 LLM backend |
| 通用模型 | ONNX Runtime | embedding、rerank、classifier、OCR 辅助模型 |
| Apple 加速 | Core ML，可选 MLX | iOS/macOS 端侧优化 |
| Android 加速 | LiteRT / ExecuTorch / NNAPI | Android 端侧优化 |
| 服务端推理 | OpenAI-compatible API | 可接 vLLM、SGLang、云模型 |
| 浏览器自动化 | Playwright/CDP adapter | 浏览器任务不要靠纯视觉点击 |
| 远程中继 | Zora Relay | 只转发加密命令，不拥有执行权限 |

## 3. 总体架构

```text
Zora Control
Flutter desktop / mobile / web / chat channels
        |
        | CommandEnvelope, ZoraEvent, AG-UI-compatible stream
        v
Zora Node
Flutter shell + Bun/TS runtime + Native Kernel on supported devices
        |
        +-- Event Protocol
        +-- Workspace Plugin System (UI host + documents + artifacts)
        +-- Observability (local-first traces, metrics, logs)
        +-- Bun/TS Agent Runtime
        +-- Model Router
        +-- Skill System
        +-- Policy Engine
        +-- Tool Registry
        +-- Memory Store  （详见 docs/memory.md）
        +-- Audit Log
        |
        +-- Local Model Backends
        |     llama.cpp / ONNX / Core ML / LiteRT
        |
        +-- Server Model Backends
        |     OpenAI-compatible / vLLM / SGLang
        |
        +-- Native Automation Adapters
              macOS / Windows / Linux / iOS / Android

Zora Relay
Remote command relay, pairing, encrypted transport, device presence
```

### 3.1 运行形态

本地模式：

```text
用户在桌面 app 输入任务
  -> Bun/TS Agent Runtime 规划
  -> 本地或服务端模型推理
  -> Tool 调用
  -> UI 审批
  -> 本机执行
```

远程模式：

```text
用户从手机/聊天入口下令
  -> Zora Relay 转发密文
  -> 目标设备 Zora Node 解密
  -> 本地 Policy Engine 判断风险
  -> 需要时手机确认
  -> 目标设备本地执行
  -> 结果和审计事件回传
```

离线模式：

```text
无网络
  -> 禁用 cloud backend 和 relay
  -> 使用本地 llama.cpp / ONNX / Core ML / LiteRT
  -> 本地工具和本地文件仍可用
```

## 4. 平台能力边界

### 4.1 桌面端

桌面端是完整自动化能力的主战场。

| 平台 | 自动化能力 |
|---|---|
| macOS | AXUIElement、ScreenCaptureKit、CGEvent、AppleScript/JXA、Shortcuts/App Intents |
| Windows | UI Automation、SendInput、PowerShell、Win32 API |
| Linux | AT-SPI、XDG Desktop Portal、xdotool/ydotool 兼容层，能力按桌面环境降级 |

桌面端可以支持：

- 屏幕理解和截图。
- app 窗口枚举。
- UI tree 读取。
- 鼠标键盘输入。
- 浏览器自动化。
- 文件读写。
- shell 命令。
- 本地模型运行。
- 远程被指挥。

### 4.2 移动端

移动端不承诺任意系统控制。

Bun/TS Agent Runtime 第一阶段不嵌入 iOS/Android。移动端优先作为 Zora Control、审批入口和轻量本地能力入口；需要完整 agent 编排时，远程指挥桌面节点或服务端 Bun runtime。移动端本机能力由 Flutter + Native Kernel/平台能力提供。

| 平台 | 能力边界 |
|---|---|
| iOS | App Intents、Shortcuts、Share Extension、Zora app 内自动化、远程控制桌面 |
| Android | AccessibilityService、Intents、Share Sheet、通知、Zora app 内自动化、远程控制桌面 |

移动端优先做：

- 控制台。
- 远程指挥桌面节点。
- 本地轻量 AI。
- 拍照/截图/文件输入给 agent。
- 用户审批入口。

## 5. 模块设计

### 5.1 Agent Runtime

详细方案见：[Zora Agent Loop 实现方案](agent-loop.md)。

Agent Runtime 使用 Bun/TypeScript 实现。它是 Zora 的高层编排层，负责理解任务、维护 run 状态、调用模型、选择工具、驱动 skill、发布事件和处理审批结果。

职责：

- 维护任务状态。
- 调用 Model Router。
- 选择工具。
- 处理 tool result。
- 支持暂停、恢复、取消。
- 生成用户可读的计划和结果。

核心状态：

```ts
export type RunStatus =
  | "pending"
  | "running"
  | "waiting_for_approval"
  | "waiting_for_user_input"
  | "completed"
  | "failed"
  | "cancelled";

export interface AgentRun {
  id: string;
  userId: string;
  deviceId: string;
  input: ContentPart[];
  status: RunStatus;
  createdAt: number;
  updatedAt: number;
}
```

### 5.2 Event Protocol

详细方案见：[Zora Event Protocol 方案](event-protocol.md)。

Event Protocol 是 Bun/TS Agent Runtime 与 Flutter/Web/移动端控制台之间的事件交互层。它采用 AG-UI-compatible profile，Zora 自定义扩展审批、设备、Skill、A2UI 和安全事件。

核心职责：

- 接收前端 command。
- 向前端发布 `ZoraEvent` stream。
- 将模型 token、tool call、approval、skill activation、A2UI payload 统一成事件。
- 支持本机 Flutter 与 Bun sidecar 的 local WebSocket/IPC event stream。
- 支持远程 Web/手机的 JSON-RPC over WebSocket。
- 支持 event replay、断线恢复和 UI timeline。
- 将关键事件写入 `event_log`，将安全事件同步写入 `audit_events`。

协议分工：

```text
AG-UI-compatible events
  Agent <-> Frontend lifecycle/message/tool/state/custom events

Zora custom events
  approval/device/skill/policy/audit/A2UI events

JSON-RPC over WebSocket
  remote command request/response

Local WebSocket / IPC
  local Flutter <-> Bun sidecar event stream

MCP-like Tool Schema
  Agent <-> Tools, not UI protocol
```

所有事件都必须有：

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

核心规则：

- 前端发 command，Agent 回 event。
- 前端不能直接修改 run 内部状态。
- 每个 run 内 `seq` 必须单调递增。
- UI 通过 reducer 消费事件。
- 远程 command 必须签名和加密。
- A2UI/GenUI payload 只能渲染已注册组件，不能执行代码。

### 5.3 Model Router

职责：

- 统一本地、局域网、云端模型调用。
- 根据隐私、网络、电量、模型能力选择 backend。
- 支持流式 token。
- 支持 tool calling。
- 支持多模态输入。

模型请求结构：

```ts
export type ContentPart =
  | { type: "text"; text: string }
  | { type: "image"; uri: string; mime: string }
  | { type: "audio"; uri: string; mime: string }
  | { type: "file"; uri: string; mime: string }
  | { type: "screen"; displayId?: string };

export type PrivacyMode = "local_only" | "allow_lan" | "allow_cloud";

export interface ModelRequest {
  runId: string;
  messages: ModelMessage[];
  tools: ToolSpec[];
  privacyMode: PrivacyMode;
  requiredCapabilities: ModelCapability[];
  stream: boolean;
}
```

Backend 选择策略：

```text
1. privacy_mode = LocalOnly
   -> 只允许 local backend

2. 输入包含敏感文件
   -> 默认 LocalOnly，除非用户显式允许上传

3. 手机低电量或模型过大
   -> 优先 LAN 或 cloud backend

4. 多模态但本地模型不支持
   -> 如果策略允许，走服务端 VLM

5. 离线
   -> 禁用 LAN/cloud
```

ModelBackend 接口：

```ts
export interface ModelBackend {
  id: string;
  capabilities(): ModelCapability[];
  infer(request: ModelRequest): AsyncIterable<ModelStreamEvent>;
}
```

### 5.4 Tool Registry

职责：

- 注册工具。
- 描述输入输出 schema。
- 风险分级。
- 调用前进入 Policy Engine。
- 记录审计日志。

工具分类：

| 工具 | 风险 | MVP |
|---|---|---|
| memory.search | low | yes |
| file.read | low/medium | yes |
| file.write | medium/high | yes |
| shell.run | high | yes, approval required |
| browser.open | low | yes |
| browser.automate | medium/high | phase 2 |
| screen.capture | medium | yes |
| os.click/type | high | phase 2 |
| app.intent | medium | phase 3 |
| network.fetch | medium | yes |
| message.send | high | later |

ToolSpec 示例：

```ts
export interface ToolSpec {
  name: string;
  description: string;
  inputSchema: unknown;
  risk: RiskLevel;
  requiresApproval: boolean;
}
```

### 5.5 Policy Engine

职责：

- 判断 tool call 是否允许。
- 给出风险等级。
- 生成审批请求。
- 应用 allowlist/denylist。
- 检查 remote actor 权限。
- 检查当前 device/session 权限。

基础策略：

```text
只读工具默认允许。
文件写入必须限制到用户授权目录。
shell 默认需要审批。
删除、覆盖、发送、支付、提交表单必须审批。
远程命令默认比本地命令高一级风险。
local-only 数据不得上传。
工具执行必须有 timeout。
所有高风险动作必须写 audit log。
```

Policy 配置文件建议：

```yaml
default_remote_policy: require_approval
tools:
  file.read:
    allow: true
    roots:
      - "$HOME/Documents"
      - "$HOME/Desktop"
  file.write:
    allow: approval
    roots:
      - "$HOME/Documents/Zora"
  shell.run:
    allow: approval
    denied_patterns:
      - "rm -rf /"
      - "sudo"
      - "curl * | sh"
  model.cloud:
    allow: approval_for_sensitive
```

### 5.6 Skill System

详细方案见：[Skill 系统方案](skills.md)。

Skill System 是 Zora Core 的能力层，位置在 Agent Runtime 和 Tool Registry/Policy Engine 之间。它负责把某类任务的稳定执行方法、工具需求、schema、UI 和测试样例打包成可安装能力。

核心职责：

- 扫描和管理本地 skill pack。
- 根据用户意图、附件类型、当前上下文匹配 skill。
- 按需加载 `SKILL.md`、schemas、prompts 和少量 examples。
- 把 skill 指南注入当前 run 的 planning context。
- 将 skill 需要的工具调用转交 Tool Registry。
- 将 skill 权限请求转交 Policy Engine。
- 通过 AG-UI custom events 同步 skill 激活、加载、失败和完成状态。
- 通过 A2UI/GenUI 渲染受控的 skill 交互界面。
- 把 skill activation、tool call、approval、validation error 写入 audit log。

Skill 不能直接执行工具，也不能绕过审批。正确链路是：

```text
Skill -> Tool Call Request -> Tool Registry -> Policy Engine -> Approval -> Executor -> Audit Log
```

Skill 和周边协议的关系：

```text
Skill
  描述“如何完成某类任务”

MCP-like Tool Schema
  提供 skill 可调用的工具和外部数据源

AG-UI
  将 skill 执行过程同步给 Flutter/Web 前端

A2UI / GenUI
  渲染 skill 需要的动态表格、审批面板、预览面板
```

MVP 只实现：

- 本地 skill pack 扫描。
- `skill.json` 校验。
- `SKILL.md` 按需加载。
- 规则匹配。
- run timeline 展示 skill activation。
- tool call 关联 `skill_id`。
- 权限预览。

第一版不实现：

- 在线 skill marketplace。
- 任意脚本执行。
- 动态下载依赖。
- 开放式 UI 代码生成。
- 自动安装 MCP server。

### 5.7 Remote Command Plane

组件：

- Zora Control：手机、Web、桌面、聊天 channel。
- Zora Relay：中继服务，只负责路由和 presence。
- Zora Node：设备执行端。

CommandEnvelope：

```ts
export interface CommandEnvelope {
  commandId: string;
  actorId: string;
  targetDeviceId: string;
  intent: string;
  content: ContentPart[];
  requestedPrivacy: PrivacyMode;
  expiresAt: number;
  signature: string;
}
```

远程安全要求：

- 设备配对使用二维码。
- 每个 device 生成长期密钥。
- relay 只看 metadata，不看正文。
- command envelope 必须签名。
- 高风险远程动作必须二次确认。
- 远程 session 可随时 revoke。
- 本地 Node 不开放公网端口。

### 5.8 Multimodal Pipeline

统一输入：

```text
text
image
audio
video frames
screen capture
PDF/page
file
```

MVP 优先级：

1. 文本。
2. 截图/图片。
3. 文件/PDF 文本提取。
4. 音频转文字。
5. 视频抽帧。

处理策略：

```text
图片/截图
  -> 本地 OCR 或 VLM
  -> 若本地无能力且策略允许，走服务端 VLM

PDF/文件
  -> 本地解析文本
  -> chunk
  -> embedding
  -> SQLite + vector index

音频
  -> whisper.cpp 或服务端 ASR
  -> 文本进入 agent

视频
  -> 抽关键帧
  -> VLM 描述
  -> 时间轴摘要
```

### 5.9 Observability

详细方案见：[可观测性架构与开发计划](observability.md)。这是连接 Runtime、模型、工具、事件协议和 Flutter 运行详情的横向基础设施。

- 沿用 event_log 作为业务事件记录、audit_events 作为审计记录；性能遥测独立存储和清理。
- 每次实际启动/恢复执行分配 execution_id 和 trace，通过 run_id 与 span links 关联历史。
- 记录暂停请求与实际生效、模型选择更新与每次调用实际模型快照。
- trace/span/command 关联字段贯穿 EventBus、持久化、回放与结构化日志。
- 本地优先；遥测有界批量写入，可选远程导出服从隐私策略。
- UI 回放和业务执行不依赖监控服务；必要审计失败不能被遥测容错吞掉。

具体字段、迁移、采样、脱敏、指标、查询接口及验收以该子文档为准，均为待实现设计。

### 5.10 Workspace Plugin System

详细方案见：[任务工作区插件架构](workspace-plugins.md)。支持翻译、图片生成、PPT 和画板等任务的完整主界面扩展。

- Flutter WorkspaceHost 挂载插件主视图、工具栏、资源导航与属性面板；聊天作为默认插件和可选助手面板。
- Bun 侧注册插件能力、路由动作、管理文档 revision、artifact 和异步 job；工具执行复用已有 Policy/Approval。
- 桌面端的 Plugin Gateway 在现有本机 Bun 进程内运行。首版通过 JS Bridge 和 AgentClient 转发，网关按实例授权并过滤事件。仅在性能和隔离验收通过后开放[插件专用 WebSocket](workspace-plugins.md#73-桌面端通信路径)，插件始终无权使用宿主管理连接。
- workspace/document 与 run 分离，一份文档可经历多次任务；Agent 以基于 revision 的 proposal 修改文档。
- UI 分为内置 Flutter、受控声明式 Surface、隔离 Web 编辑器三种；不承诺任意下载 Dart 代码直接加载。
- Web 工作区是开放 UI 的主要扩展方式，支持 .zoraplug 独立下载/导入、启停和卸载；用户通过框架无关 SDK 编写界面，无需修改宿主核心。
- 默认开发方式为原位对话：说“开发插件”即新增持久化空白入口，主区域预览、右侧描述需求；不引入独立 IDE。Development Service 复用 Agent Loop，编排草稿、受控构建、自测和启用。
- draft revision、last-good preview 和 installed version 分离；仅当前 revision/generation 的成功候选可切换预览，失败保留上一版。预览用隔离测试文档，启用复用安装器并固定产物摘要。
- MVP 必须交付可独立安装的翻译 Web 插件、SDK 和安装器；活动工作区固定版本，升级不热替换正在编辑的代码，卸载保留成果。
- 用户编辑也产生 workspace/document 事件，不伪造 run；保留现有 run stream 与 AG-UI 边界兼容。
- Plugin 是任务产品/UI 能力包，Skill 是任务方法。Skill 只能引用已注册插件能力。

目标目录、SDK、版本迁移、跨端降级与阶段验收以子文档为准，均为待实现设计。

## 6. 推荐仓库结构

```text
Zora/
  README.md
  LICENSE
  docs/
    architecture.md
    event-protocol.md
    observability.md
    workspace-plugins.md
    flutter-architecture-rules.md
    skills.md
    security.md
    api.md
    agent-tasks.md
  apps/
    zora_flutter/
      lib/
        app/
        ui/
        features/
        agent_client/
      widgetbook/
  core/
    zora_agent/
      package.json
      bunfig.toml
      src/
        agent/
        events/
        observability/
        model/
        policy/
        skills/
        tools/
        memory/
        remote/
        audit/
        server/
  native/
    zora_kernel/
      README.md
      rust/
      apple/
      android/
      windows/
  adapters/
    macos_automation/
    windows_automation/
    linux_automation/
    ios_intents/
    android_accessibility/
  runtimes/
    llama_cpp/
    onnx/
    coreml/
    litert/
  relay/
    zora_relay/
  skills/
    file-organizer/
      skill.json
      SKILL.md
  schemas/
    zora-event.schema.json
    command-envelope.schema.json
    tool-call.schema.json
    model-request.schema.json
```

## 7. UI 方案

Flutter 客户端文件结构、分层边界、AgentClient 约束、EventReducer 规则和测试要求见：[Flutter 架构规则](flutter-architecture-rules.md)。

### 7.1 UI 库选择

MVP 使用：

```text
shadcn_flutter
Mix
Widgetbook
```

理由：

- shadcn_flutter 组件多，支持多平台，并提供 LLM 友好的 reference。
- Mix 适合建立 Zora 自己的 design tokens 和 variants。
- Widgetbook 可以让 agent 逐个实现和验收 UI 状态。

### 7.2 Zora UI 页面

MVP 页面：

- Home：设备状态、最近任务、快速输入。
- Chat/Run：任务对话、流式输出、tool trace。
- Approvals：待审批操作。
- Devices：本机和远程设备。
- Models：本地/服务端模型配置。
- Skills：已安装 skill、权限、触发规则、测试样例。
- Permissions：权限规则。
- Audit：审计日志。
- Settings：账号、relay、隐私、外观。

桌面优先布局：

```text
Sidebar
  Home
  Runs
  Approvals
  Devices
  Models
  Skills
  Memory
  Audit
  Settings

Main Pane
  current page

Right Inspector
  selected run/tool/model details
```

移动端优先布局：

```text
Bottom tabs
  Control
  Runs
  Approvals
  Devices
  Skills
  Settings
```

### 7.3 任务工作区与 UI 扩展

主区域逐步由固定 RunTimeline 改为 WorkspaceHost：翻译双栏、图片候选与版本、PPT 页编辑器、画板画布。保留聊天工作区，助手面板按任务需要开启。全局审批、连接、模型和暂停控制归宿主所有。

用户可配置默认插件、面板位置/宽度和助手可见性；具体槽位、文档状态、撤销和响应式规则见 [工作区插件方案](workspace-plugins.md)。复杂编辑器使用成熟引擎，A2UI/GenUI 用于受控组件组合。

开放自定义默认路径：对话创建空白插件入口，在同一页面右侧提出需求、主区域逐版预览，通过对话自测后点击启用。已启用插件可进入编辑态，更新不替换活动业务实例。代码/日志/导出置于更多菜单；窄屏切换预览与对话。详细状态与权限边界见 [对话开发流程](workspace-plugins.md#121-默认流程原位对话开发)。

高级路径保留 React/Vue/HTML + Host SDK 与可选 CLI；声明式可视化 Builder 延后实现。插件可独立分享，不依赖 marketplace 上线。移动端未配置开发执行器时只保留草稿/可用预览，不宣称本机 Bun 构建。

## 8. 数据模型

SQLite 表 MVP：

```sql
CREATE TABLE devices (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  platform TEXT NOT NULL,
  public_key TEXT NOT NULL,
  last_seen_at INTEGER,
  created_at INTEGER NOT NULL
);

CREATE TABLE runs (
  id TEXT PRIMARY KEY,
  device_id TEXT NOT NULL,
  status TEXT NOT NULL,
  title TEXT,
  input_json TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE messages (
  id TEXT PRIMARY KEY,
  run_id TEXT NOT NULL,
  role TEXT NOT NULL,
  content_json TEXT NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE tool_calls (
  id TEXT PRIMARY KEY,
  run_id TEXT NOT NULL,
  tool_name TEXT NOT NULL,
  input_json TEXT NOT NULL,
  output_json TEXT,
  risk TEXT NOT NULL,
  status TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  completed_at INTEGER
);

CREATE TABLE approvals (
  id TEXT PRIMARY KEY,
  run_id TEXT NOT NULL,
  tool_call_id TEXT,
  summary TEXT NOT NULL,
  details_json TEXT NOT NULL,
  status TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  resolved_at INTEGER
);

CREATE TABLE audit_events (
  id TEXT PRIMARY KEY,
  run_id TEXT,
  actor_id TEXT,
  event_type TEXT NOT NULL,
  payload_json TEXT NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE event_log (
  id TEXT PRIMARY KEY,
  run_id TEXT,
  thread_id TEXT,
  seq INTEGER NOT NULL,
  type TEXT NOT NULL,
  source TEXT NOT NULL,
  scope TEXT NOT NULL,
  payload_json TEXT NOT NULL,
  trace_id TEXT,
  parent_event_id TEXT,
  created_at INTEGER NOT NULL
);

CREATE INDEX idx_event_log_run_seq ON event_log(run_id, seq);

CREATE TABLE model_backends (
  id TEXT PRIMARY KEY,
  kind TEXT NOT NULL,
  display_name TEXT NOT NULL,
  endpoint TEXT,
  config_json TEXT NOT NULL,
  enabled INTEGER NOT NULL
);

CREATE TABLE skills (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  version TEXT NOT NULL,
  description TEXT NOT NULL,
  path TEXT NOT NULL,
  enabled INTEGER NOT NULL,
  metadata_json TEXT NOT NULL,
  installed_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE skill_activations (
  id TEXT PRIMARY KEY,
  skill_id TEXT NOT NULL,
  run_id TEXT NOT NULL,
  match_score REAL NOT NULL,
  reason TEXT,
  status TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  completed_at INTEGER
);
```

完整 Event 数据模型见：[Zora Event Protocol 方案](event-protocol.md)。

完整 Skill 数据模型见：[Skill 系统方案](skills.md)。

## 9. 分阶段实现计划

### Phase 0：项目骨架

目标：

- 建立 monorepo。
- 创建 Flutter app。
- 创建 Bun/TypeScript agent runtime。
- 预留 Native Kernel 目录。
- 打通基础 CI 和格式化。

任务：

- 初始化 `apps/zora_flutter`。
- 初始化 `core/zora_agent`。
- 接入 Bun、TypeScript、Zod、基础测试。
- 创建 `native/zora_kernel` 占位目录。
- 定义 Flutter 与 Bun sidecar 的本地 transport 方案。
- 添加 `justfile` 或 `Makefile`。
- 添加 README 开发说明。

验收：

- `flutter run` 能启动空壳。
- `bun test` 能运行。
- `bun run dev` 能启动 agent runtime health endpoint。
- Flutter 能调用 agent runtime `version` 或 `health`。
- TypeScript 和 Dart formatter 可运行。

Agent prompt：

```text
请在当前仓库初始化 Zora monorepo。创建 Flutter app apps/zora_flutter，创建 Bun/TypeScript runtime core/zora_agent，并提供 health/version endpoint。Flutter 通过本地 WebSocket 或 HTTP IPC 调用 health/version。创建 native/zora_kernel 占位目录但不要实现 native 能力。更新 README，加入本地开发命令。完成后运行 formatter 和最小 smoke test。
```

### Phase 1：UI 壳和设计系统

目标：

- 建立 Zora UI 基础布局。
- 引入 shadcn_flutter、Mix、Widgetbook。
- 做桌面和移动端自适应导航。

任务：

- 创建 app shell。
- 创建 design tokens。
- 创建基础组件：Button、Card、StatusBadge、TraceList、ApprovalCard。
- 创建 Home、Runs、Approvals、Devices、Models、Settings 占位页面。
- 建立 Widgetbook stories。

验收：

- 桌面宽屏显示 sidebar + main + inspector。
- 手机显示 bottom tabs。
- Widgetbook 能查看基础组件状态。

Agent prompt：

```text
请实现 Zora Flutter UI 壳。使用 shadcn_flutter 作为基础组件，Mix 管理 design tokens，Widgetbook 记录核心组件。需要桌面 sidebar 布局和移动 bottom tabs 布局。先做静态假数据，不接后端。确保所有文字在移动和桌面不溢出。
```

### Phase 2：Bun/TS Agent Runtime 基础运行时

目标：

- 建立 agent run 状态机。
- 支持创建 run、追加消息、流式事件。
- Flutter 可以订阅 run event。

任务：

- 实现 `AgentRun`、`RunStatus`、`RunEvent`。
- 实现 in-memory run store。
- 实现 command API：create_run、send_user_message、cancel_run、subscribe_events。
- UI 显示 run timeline。

验收：

- 用户输入后创建 run。
- Bun/TS runtime 返回模拟 streaming events。
- UI timeline 实时更新。

Agent prompt：

```text
请实现 Zora Bun/TypeScript Agent Runtime 的最小状态机。参考 docs/agent-loop.md 的 Phase L1-L2。先不调用真实模型，只做 in-memory run store 和模拟 stream event。通过本地 WebSocket/HTTP command API 暴露 createRun/sendUserMessage/cancelRun/subscribeEvents，并让 Flutter Runs 页面显示 timeline。
```

### Phase 2.5：Event Protocol MVP

目标：

- 定义 `ZoraEvent` envelope。
- 建立本机 Flutter 与 Bun/TS Agent Runtime 的事件流。
- 采用 AG-UI-compatible profile。
- Flutter 使用 reducer 消费事件。

为什么放在 Phase 2 之后：

```text
Phase 2 先建立 run 状态机。
Phase 2.5 再把 run/message/tool/approval 等状态变化统一成事件协议。
Phase 3 再把事件和审计持久化。
```

任务：

- 创建 `core/zora_agent/src/events/`。
- 定义 `ZoraEvent`、`EventBus`、`EventSource`、`EventScope`。
- 实现 `subscribeEvents(runId?, fromSeq?)` 本地 stream API。
- 实现 `run.started`、`message.delta`、`run.completed`。
- Flutter 增加统一 event reducer。
- timeline 从 event reducer 渲染，不直接读取零散 callback。

验收：

- 创建 run 后产生 `run.started`。
- 模拟回复产生连续 `message.delta`。
- 每个 run 内 `seq` 单调递增。
- Flutter timeline 能按事件顺序渲染。
- 重复 `event_id` 不会重复渲染。

Agent prompt：

```text
请实现 Zora Event Protocol MVP。依据 docs/event-protocol.md，在 core/zora_agent 中新增 events 模块，定义 ZoraEvent、EventBus、EventSource、EventScope，并通过本地 WebSocket/IPC 暴露 subscribeEvents。Agent Runtime 发布 run.started、message.delta、run.completed。Flutter 使用统一 reducer 消费事件并渲染 timeline。
```

### Phase 3：本地存储、事件回放和审计日志

目标：

- 用 SQLite 持久化 runs、messages、tool_calls、approvals、audit_events。
- 用 SQLite 持久化 event_log。
- 所有状态重启后可恢复。
- 支持从 `fromSeq` 回放事件。

任务：

- 引入 SQLite。
- 创建 migration。
- 实现 repository。
- 实现 `event_log` 写入和 `replayEvents(runId, fromSeq)`。
- 每次 run event 写 audit log。
- UI Audit 页面读取日志。

验收：

- app 重启后能看到旧 runs。
- app 重启后能回放旧 run timeline。
- 审计日志包含 run created、message added、tool requested、tool completed。
- Flutter 检测 seq 缺口时可以补拉事件。

Agent prompt：

```text
请为 Zora Bun/TS Agent Runtime 加入 SQLite 持久化。实现 migrations、repositories，并把 runs/messages/event_log/audit_events 落库。实现 replayEvents(runId, fromSeq)。Flutter 启动后从 agent runtime 加载历史 runs 并回放 timeline。不要改变 Phase 2.5 的事件协议。
```

### Phase 3.5：可观测性基础与后续接入

实施步骤见 [可观测性方案第 11 节](observability.md#11-分阶段开发步骤)。

- Phase 2.5 定义可选关联字段，Phase 3 后执行 O1：贯穿事件/回放、版本化迁移、脱敏结构化日志。
- Phase 4/6 接入 O2：模型和工具调用 span；暂停恢复及模型选择接入 O3。
- O4/O5 实现本地诊断存储、指标和 Flutter 运行详情，构成本地 MVP。
- Phase 8 接入 O6 可选远程遥测；断网和 local-only 下仍可本地诊断。

验收重点：并发不串链路、历史模型归属准确、暂停请求与生效可区分、遥测故障不阻塞执行、审计保证不退化。

Agent prompt：

```text
依据 docs/observability.md，从 O1 开始增量接入现有代码。
不要重建 EventBus 或业务存储；新增关联字段必须覆盖迁移、写入和回放。
后续按 O2-O6 接模型/工具/暂停恢复、详情 UI 和可选导出，每阶段完成行为测试并报告结果。
```

### Phase 4：Model Router

目标：

- 实现统一模型接口。
- 支持 local mock、OpenAI-compatible remote backend。
- 后续可接 llama.cpp、vLLM、SGLang。

任务：

- 定义 `ModelBackend` trait。
- 定义 `ModelRequest`、`ContentPart`、`ModelStreamEvent`。
- 实现 `MockBackend`。
- 实现 `OpenAICompatibleBackend`。
- UI Models 页面配置 endpoint、api key、model id。

验收：

- mock backend 可流式回复。
- OpenAI-compatible endpoint 配置后可流式回复。
- privacy mode = LocalOnly 时禁止 cloud backend。

Agent prompt：

```text
请实现 Zora Model Router。定义统一 ModelBackend trait 和 ModelRequest/ContentPart。先实现 MockBackend 和 OpenAICompatibleBackend，支持 streaming。Models 页面可以添加和启用一个 OpenAI-compatible endpoint。Policy 中 local-only 模式必须禁止 remote backend。
```

### Phase 5：本地离线推理

目标：

- 接入 llama.cpp 作为本地 LLM。
- 接入 ONNX Runtime 或先保留接口用于 embedding。

MVP 取舍：

- 桌面端先用 llama.cpp server/sidecar，降低 native 绑定难度。
- 后续如需更深集成，再通过 Native Kernel 或 Node-API/稳定 native addon 接 direct C API。
- 移动端先保留 LocalLlamaBackend 接口，等模型体积和性能策略明确后接入。

任务：

- 增加 LocalLlamaBackend。
- 支持配置 llama.cpp server endpoint。
- 支持 model discovery 或手动配置。
- 支持本地模型健康检查。
- 增加 local-only smoke test。

验收：

- 断网时 mock/local backend 仍可运行。
- 如果本机 llama.cpp server 可用，Zora 能流式回复。
- cloud backend 不可用时 UI 有清晰状态。

Agent prompt：

```text
请为 Model Router 增加 LocalLlamaBackend。第一版通过 OpenAI-compatible llama.cpp server endpoint 调用，不做 C API。Models 页面增加本地模型配置和健康检查。保证 local-only 模式只使用本地 backend。
```

### Phase 6：Tool Registry 和审批

目标：

- agent 可以请求工具。
- Policy Engine 决定是否审批。
- UI Approvals 页面能确认/拒绝。

任务：

- 实现 ToolRegistry。
- 实现 file.read、file.write、shell.run 三个工具。
- 实现 Policy Engine。
- 实现 ApprovalRequest。
- UI Approvals 页面显示 diff/preview。

验收：

- file.read 在授权目录内可直接执行。
- file.write 需要审批。
- shell.run 默认需要审批。
- 拒绝审批后 run 正确收到 denied result。

Agent prompt：

```text
请实现 Tool Registry、Policy Engine 和审批流。先支持 file.read、file.write、shell.run。高风险工具必须进入 Approvals 页面等待用户确认。所有工具调用和审批结果写入 audit_events。
```

### Phase 6.5：Skill System MVP

目标：

- 实现本地 skill pack 扫描和管理。
- 支持根据用户输入匹配 skill。
- 命中后按需加载 `SKILL.md`。
- skill 请求工具时复用 Tool Registry、Policy Engine 和审批流。

为什么放在 Phase 6 之后：

```text
Skill 本身不直接执行动作。
它依赖 Tool Registry、Policy Engine、Approval flow、Audit Log。
所以必须先完成 Phase 6，再实现 Skill System MVP。
```

任务：

- 创建 `core/zora_agent/src/skills/`。
- 定义 `SkillMetadata`、`SkillMatch`、`LoadedSkill`。
- 实现 `SkillRegistry`。
- 读取根目录 `skills/*/skill.json` 和 `SKILL.md`。
- 实现规则匹配：triggers、description、file_types、capabilities。
- Flutter 增加 Skills 页面。
- run timeline 显示 `zora.skill.activated`。
- tool call 写入可选 `skill_id`。

验收：

- 本地 `skills/file-organizer/skill.json` 能被扫描。
- Skills 页面能展示已安装 skill。
- 用户输入“整理 Downloads”能匹配 file-organizer。
- 命中 skill 后只按需读取 `SKILL.md`。
- skill 发起 file.write/shell.run 时仍然必须审批。
- audit log 记录 skill activation 和带 `skill_id` 的 tool call。

Agent prompt：

```text
请实现 Zora Skill System MVP。依据 docs/skills.md 和 docs/architecture.md 的 Phase 6.5，在 core/zora_agent 中新增 skills 模块，支持扫描本地 skills/*/skill.json、读取 SKILL.md、规则匹配、启用/禁用、run timeline 中发送 zora.skill.activated 事件。Flutter 增加 Skills 页面。Skill 不能直接执行工具，所有工具调用必须走现有 Tool Registry、Policy Engine 和 Approval flow。
```

### Phase 6.7：任务工作区插件 MVP

依赖现有 Runtime、事件流和 Policy/Approval。按 [工作区插件 P0-P4](workspace-plugins.md#13-分阶段实现计划) 实施：

- P0 定义 manifest、Host SDK、workspace/document/artifact 标识、文档操作及开发会话 revision/generation 协议。
- P1 引入 WorkspaceHost、registry 和文档服务，将现有聊天包装为默认插件，兼容历史 run。
- P2 实现 Web Host、桥接 SDK 和通用任务/文档 API；P3a 安装核心，P3b 空白草稿与右侧对话，P3c 受控构建/预览，P3d 自测/启用。CLI 为可选高级入口。
- P4 通过对话创建并发布独立翻译 Web 包，完成两轮 UI 修改、自测、启用、导出，以及保存恢复、局部生成、proposal、revision 冲突和撤销。
- P5 声明式界面构建；P6 图片；P7 PPT/画板；P8 完善分发升级与平台认证。

验收：无需重编译 App 即可安装新翻译工作区；禁用/卸载保留成果；切换或重启不丢文档；Agent 不覆盖并发用户编辑；原暂停/换模型/审批行为正常。

开发体验验收：无需独立 IDE/终端；入口先于生成出现；失败保留可操作旧预览；过时构建不能抢占；草稿可恢复；预览隔离生产数据；启用产物与已确认测试版本一致。

Agent prompt：

```text
按 docs/workspace-plugins.md v0.4 完成 P0-P4，复用已有 RunPage 和 AgentClient。
引入 WorkspaceHost、Web Host/SDK、安装器与带 revision 的 Document Service。
默认交付原位对话开发：空白入口、右侧对话、主区域预览、自测和启用，不先做独立 IDE。
Development Service 复用 Agent Loop；隔离草稿/预览/正式版本和数据，拒绝过时构建，失败保留旧预览。
交付内置 chat 和独立 translation .zoraplug，通过安装/卸载、文档冲突、恢复和旧会话回归测试。
```

### Phase 7：桌面自动化 MVP

目标：

- 能截图。
- 能枚举窗口或基础 app 信息。
- 能执行受控点击/输入。

任务：

- 创建 automation adapter trait。
- macOS 实现 screen.capture。
- Windows/Linux 先提供 stub。
- 增加 automation tool specs。
- UI 显示截图预览和操作预览。

验收：

- macOS 可以捕获当前屏幕。
- 点击/输入工具在 MVP 默认需要审批。
- 非 macOS 平台返回明确的 unsupported。

Agent prompt：

```text
请实现桌面自动化 adapter 基础层。定义 cross-platform AutomationAdapter trait。macOS 先实现 screen.capture；Windows/Linux 返回 unsupported。将 screen.capture 注册为 tool，并在 UI 中显示截图结果。不要实现无审批的点击或输入。
```

### Phase 8：远程指挥

目标：

- 手机/Web/另一个客户端可以向设备发送命令。
- 本机 Node 负责最终裁决和执行。

任务：

- 实现 Device identity。
- 实现 pairing flow。
- 实现 CommandEnvelope。
- 实现 relay client。
- 先用本地 WebSocket relay 做开发。
- 手机/桌面 UI 显示远程设备和 pending approvals。

验收：

- 两个 Zora 客户端可以配对。
- A 设备发命令给 B 设备。
- B 设备本地执行 policy 判断。
- 高风险审批可回传给 A 设备确认。

Agent prompt：

```text
请实现 Zora 远程指挥 MVP。增加 device identity、pairing、CommandEnvelope 和本地 WebSocket relay。两个本地客户端可以配对，A 发命令给 B，B 本地创建 run 并执行审批流。relay 不保存明文正文。
```

### Phase 9：多模态

目标：

- 支持图片/截图输入模型。
- 支持文件文本提取和本地检索。

任务：

- 扩展 ContentPart。
- UI 支持添加图片、文件、当前屏幕。
- Model Router 识别 VLM backend。
- 没有本地 VLM 时按策略询问是否使用服务端。
- 文件进入 memory pipeline。

验收：

- 用户可把截图发给 agent。
- 支持服务端 VLM 处理图片。
- local-only 且无本地 VLM 时给出明确能力不足提示。
- 文件可被索引并搜索。

Agent prompt：

```text
请实现多模态输入 MVP。Flutter 支持图片、文件和当前屏幕作为 ContentPart。Model Router 能识别 backend 是否支持 vision。local-only 无本地 VLM 时不要上传，返回能力不足。文件文本进入 SQLite FTS 检索。
```

### Phase 10：移动端控制台

目标：

- iOS/Android 成为 Zora Control。
- 支持远程命令、审批、查看结果。

任务：

- 调整 Flutter mobile layout。
- 实现 device list。
- 实现 remote run create。
- 实现 approval push/poll。
- 接入系统分享入口。

验收：

- 手机可以指挥桌面节点。
- 手机可以确认/拒绝桌面节点审批。
- 手机可以查看 run result。

Agent prompt：

```text
请实现移动端控制台体验。复用 Flutter UI，移动端以 Control/Runs/Approvals/Devices/Settings 五个 tab 为主。手机可以向已配对桌面设备发送命令，并处理审批。
```

### Phase 11：安全加固

目标：

- 让系统默认安全。
- 防止远程命令、prompt injection、工具滥用造成损害。

任务：

- 加命令签名。
- 加 E2E 加密。
- 加 allowlist/denylist。
- 加 prompt injection 检测提示。
- 加 tool timeout。
- 加 kill switch。
- 加 audit export。
- 加 sensitive content redaction。

验收：

- relay 无法读取命令正文。
- 未签名命令被拒绝。
- 高风险工具没有审批无法执行。
- 用户可暂停所有 automation。

Agent prompt：

```text
请加固 Zora 安全边界。实现 CommandEnvelope 签名校验、relay 密文转发、tool timeout、全局 kill switch、audit export 和敏感内容 redaction。不要改变已有业务 API，补充测试覆盖。
```

## 10. MVP 推荐切片

第一版不要同时做完整跨端和完整自动化。推荐 MVP：

```text
Flutter desktop app
Bun/TypeScript agent runtime
Native Kernel placeholder
SQLite storage
Event Protocol: ZoraEvent + AG-UI-compatible profile + local stream
Model Router: mock + OpenAI-compatible + local llama.cpp endpoint
Tool Registry: file.read / file.write / shell.run
Policy + Approvals
Skill System: local skill scan + match + activation timeline
Audit Log
Remote command local relay demo
```

MVP 成功标准：

- 用户可以在 Zora 桌面端发起任务。
- Flutter 通过事件流显示 run timeline。
- agent 可以调用模型并产生流式响应。
- agent 可以提出工具调用。
- 高风险工具会等待用户审批。
- 本地 skill 可以被扫描、匹配，并且不能绕过审批。
- 执行过程可审计。
- 断网时可切换到本地模型。
- 另一台设备或本地第二客户端可以远程发命令。

## 11. Coding Agent 通用规则

给 coding agent 的全局约束：

```text
你正在实现 Zora，一个跨端、离线优先、可远程指挥的自动化 agent。

必须遵守：
1. 不要让模型直接执行工具，所有工具调用必须经过 Tool Registry 和 Policy Engine。
2. 高风险工具必须进入 Approval flow。
3. 所有 run、tool call、approval、remote command 必须写 audit log。
4. Model Router 必须支持 local-only 模式。
5. 前端必须通过 command/event 与 Agent Runtime 交互，不要直接改 run 内部状态。
6. 每个 run 内事件 `seq` 必须单调递增。
7. Skill 不能直接执行工具，必须经过 Tool Registry、Policy Engine 和 Approval flow。
8. 不要把云模型 endpoint 写死。
9. 不要把 API key 写入代码或日志。
10. Flutter UI 必须同时考虑桌面和移动端。
11. Bun/TS Agent Runtime 是编排事实来源，Flutter 只做 UI 和系统入口；Native Kernel 只处理平台能力和硬安全边界。
12. 每个阶段只实现该阶段目标，不做无关重构。
13. 新功能必须有最小 smoke test 或可手动验证路径。
```

## 12. 关键风险

| 风险 | 处理 |
|---|---|
| 移动端无法任意控制系统 | 明确移动端主要是控制台和本 app 内自动化 |
| Linux 自动化碎片化 | 做 adapter 降级，先 macOS/Windows |
| 本地模型性能不稳定 | Model Router 支持 local/LAN/cloud fallback |
| 远程控制安全风险 | 本地裁决、签名、加密、审批、审计 |
| UI 库成熟度 | shadcn_flutter 起步，沉淀 zora_ui 自有组件 |
| vector store 跨端难度 | SQLite 优先，LanceDB 作为桌面增强 |
| 多模态模型体积大 | 本地轻量、服务端增强、隐私策略控制上传 |

## 13. 外部参考

- Flutter desktop: https://docs.flutter.dev/platform-integration/desktop
- shadcn_flutter: https://pub.dev/packages/shadcn_flutter
- shadcn_ui: https://pub.dev/packages/shadcn_ui
- Forui: https://forui.dev/docs
- Mix: https://pub.dev/packages/mix
- Widgetbook: https://pub.dev/packages/widgetbook
- llama.cpp: https://github.com/ggml-org/llama.cpp
- llama.cpp multimodal: https://github.com/ggml-org/llama.cpp/blob/master/docs/multimodal.md
- ONNX Runtime: https://onnxruntime.ai/docs/
- Core ML: https://developer.apple.com/machine-learning/core-ml/
- LiteRT: https://ai.google.dev/edge/litert/overview
- ExecuTorch: https://docs.pytorch.org/executorch/stable/index.html
- vLLM OpenAI-compatible server: https://docs.vllm.ai/en/latest/serving/openai_compatible_server.html
- SGLang: https://docs.sglang.io/index.html
- Microsoft UI Automation: https://learn.microsoft.com/en-us/windows/win32/winauto/entry-uiautocore-overview
- Apple AXUIElement: https://developer.apple.com/documentation/applicationservices/axuielement_h
- Apple ScreenCaptureKit: https://developer.apple.com/documentation/ScreenCaptureKit
- Android AccessibilityService: https://developer.android.com/reference/android/accessibilityservice/AccessibilityService
- Apple App Intents: https://developer.apple.com/documentation/AppIntents/app-intents
- sqlite-vec: https://github.com/asg017/sqlite-vec
- LanceDB: https://docs.lancedb.com/quickstart
