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
  + Rust Core
  + Native Automation Adapters
  + Model Router
  + Remote Command Plane
```

架构原则：

- UI 跨端，核心逻辑不绑死 Flutter。
- agent core 写在 Rust，便于嵌入桌面和移动端。
- 自动化能力按平台拆 adapter。
- 模型调用统一通过 Model Router。
- 远程指挥只传命令，不直接暴露本机端口。
- 高风险动作必须经过本地 Policy Engine。

### 2.2 技术栈表

| 层 | 选型 | 说明 |
|---|---|---|
| UI | Flutter | 覆盖 macOS、Windows、Linux、iOS、Android、Web |
| UI 组件 | shadcn_flutter + Mix + Widgetbook | 现代、token 化、AI 友好、便于组件验收 |
| Core | Rust | agent runtime、policy、tool registry、model router、storage |
| Flutter/Rust 通信 | flutter_rust_bridge | Flutter 场景优先；必要时补 C ABI |
| Async runtime | tokio | 远程连接、模型流式输出、任务队列 |
| 序列化 | serde | 统一 JSON schema |
| 日志 | tracing | 所有 tool/model/remote command 写结构化日志 |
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
        | CommandEnvelope, StreamEvent
        v
Zora Node
Flutter shell + Rust core on each device
        |
        +-- Agent Runtime
        +-- Model Router
        +-- Policy Engine
        +-- Tool Registry
        +-- Memory Store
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
  -> Rust Core 规划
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

职责：

- 维护任务状态。
- 调用 Model Router。
- 选择工具。
- 处理 tool result。
- 支持暂停、恢复、取消。
- 生成用户可读的计划和结果。

核心状态：

```rust
pub enum RunStatus {
    Pending,
    Running,
    WaitingForApproval,
    WaitingForUserInput,
    Completed,
    Failed,
    Cancelled,
}

pub struct AgentRun {
    pub id: String,
    pub user_id: String,
    pub device_id: String,
    pub input: Vec<ContentPart>,
    pub status: RunStatus,
    pub created_at: i64,
    pub updated_at: i64,
}
```

### 5.2 Model Router

职责：

- 统一本地、局域网、云端模型调用。
- 根据隐私、网络、电量、模型能力选择 backend。
- 支持流式 token。
- 支持 tool calling。
- 支持多模态输入。

模型请求结构：

```rust
pub enum ContentPart {
    Text { text: String },
    Image { uri: String, mime: String },
    Audio { uri: String, mime: String },
    File { uri: String, mime: String },
    Screen { display_id: Option<String> },
}

pub struct ModelRequest {
    pub run_id: String,
    pub messages: Vec<ModelMessage>,
    pub tools: Vec<ToolSpec>,
    pub privacy_mode: PrivacyMode,
    pub required_capabilities: Vec<ModelCapability>,
    pub stream: bool,
}

pub enum PrivacyMode {
    LocalOnly,
    AllowLan,
    AllowCloud,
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

ModelBackend trait：

```rust
#[async_trait::async_trait]
pub trait ModelBackend: Send + Sync {
    fn id(&self) -> &str;
    fn capabilities(&self) -> Vec<ModelCapability>;
    async fn infer(&self, request: ModelRequest) -> anyhow::Result<ModelStream>;
}
```

### 5.3 Tool Registry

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

```rust
pub struct ToolSpec {
    pub name: String,
    pub description: String,
    pub input_schema_json: serde_json::Value,
    pub risk: RiskLevel,
    pub requires_approval: bool,
}
```

### 5.4 Policy Engine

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

### 5.5 Remote Command Plane

组件：

- Zora Control：手机、Web、桌面、聊天 channel。
- Zora Relay：中继服务，只负责路由和 presence。
- Zora Node：设备执行端。

CommandEnvelope：

```rust
pub struct CommandEnvelope {
    pub command_id: String,
    pub actor_id: String,
    pub target_device_id: String,
    pub intent: String,
    pub content: Vec<ContentPart>,
    pub requested_privacy: PrivacyMode,
    pub expires_at: i64,
    pub signature: String,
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

### 5.6 Multimodal Pipeline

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

## 6. 推荐仓库结构

```text
Zora/
  README.md
  LICENSE
  docs/
    architecture.md
    security.md
    api.md
    agent-tasks.md
  apps/
    zora_flutter/
      lib/
        app/
        ui/
        features/
        ffi/
      widgetbook/
  core/
    zora_core/
      Cargo.toml
      src/
        agent/
        model/
        policy/
        tools/
        memory/
        remote/
        audit/
        ffi/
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
  schemas/
    command-envelope.schema.json
    tool-call.schema.json
    model-request.schema.json
```

## 7. UI 方案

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
  Settings
```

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

CREATE TABLE model_backends (
  id TEXT PRIMARY KEY,
  kind TEXT NOT NULL,
  display_name TEXT NOT NULL,
  endpoint TEXT,
  config_json TEXT NOT NULL,
  enabled INTEGER NOT NULL
);
```

## 9. 分阶段实现计划

### Phase 0：项目骨架

目标：

- 建立 monorepo。
- 创建 Flutter app。
- 创建 Rust core crate。
- 打通基础 CI 和格式化。

任务：

- 初始化 `apps/zora_flutter`。
- 初始化 `core/zora_core`。
- 接入 `flutter_rust_bridge`。
- 添加 `justfile` 或 `Makefile`。
- 添加 README 开发说明。

验收：

- `flutter run` 能启动空壳。
- Flutter 能调用 Rust `zora_core_version()`。
- Rust 和 Dart formatter 可运行。

Agent prompt：

```text
请在当前仓库初始化 Zora monorepo。创建 Flutter app apps/zora_flutter，创建 Rust crate core/zora_core，并用 flutter_rust_bridge 打通一个 version() FFI 调用。不要实现业务逻辑。更新 README，加入本地开发命令。完成后运行 formatter 和最小 smoke test。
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

### Phase 2：Rust Core 基础运行时

目标：

- 建立 agent run 状态机。
- 支持创建 run、追加消息、流式事件。
- Flutter 可以订阅 run event。

任务：

- 实现 `AgentRun`、`RunStatus`、`RunEvent`。
- 实现 in-memory run store。
- 实现 FFI：create_run、send_user_message、cancel_run、subscribe_events。
- UI 显示 run timeline。

验收：

- 用户输入后创建 run。
- Rust 返回模拟 streaming events。
- UI timeline 实时更新。

Agent prompt：

```text
请实现 Zora Rust Core 的最小 agent runtime。先不调用真实模型，只做 in-memory run 状态机和模拟 stream event。通过 flutter_rust_bridge 暴露 create_run/send_user_message/cancel_run，并让 Flutter Runs 页面显示 timeline。
```

### Phase 3：本地存储和审计日志

目标：

- 用 SQLite 持久化 runs、messages、tool_calls、approvals、audit_events。
- 所有状态重启后可恢复。

任务：

- 引入 SQLite。
- 创建 migration。
- 实现 repository。
- 每次 run event 写 audit log。
- UI Audit 页面读取日志。

验收：

- app 重启后能看到旧 runs。
- 审计日志包含 run created、message added、tool requested、tool completed。

Agent prompt：

```text
请为 Zora Core 加入 SQLite 持久化。实现 migrations、repositories，并把 runs/messages/audit_events 落库。Flutter 启动后从 Rust Core 加载历史 runs。不要改变 Phase 2 的 UI 交互。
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

- 桌面端先用 llama.cpp server/sidecar，降低 FFI 难度。
- 后续再做 direct C API 绑定。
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
Rust core
SQLite storage
Model Router: mock + OpenAI-compatible + local llama.cpp endpoint
Tool Registry: file.read / file.write / shell.run
Policy + Approvals
Audit Log
Remote command local relay demo
```

MVP 成功标准：

- 用户可以在 Zora 桌面端发起任务。
- agent 可以调用模型并产生流式响应。
- agent 可以提出工具调用。
- 高风险工具会等待用户审批。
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
5. 不要把云模型 endpoint 写死。
6. 不要把 API key 写入代码或日志。
7. Flutter UI 必须同时考虑桌面和移动端。
8. Rust Core 是业务事实来源，Flutter 只做 UI 和系统入口。
9. 每个阶段只实现该阶段目标，不做无关重构。
10. 新功能必须有最小 smoke test 或可手动验证路径。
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
