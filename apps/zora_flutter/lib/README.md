# Zora Flutter `lib/` 架构说明

> 更完整的规则见仓库根目录 `docs/flutter-architecture-rules.md`。  
> 本文描述**当前落地结构**、各目录职责，以及**以后该怎么扩展**。

## 1. 一句话原则

```text
Flutter 只负责 UI、交互与状态展示。
Agent 编排 / Tool / Policy / Loop 全部在 Bun Runtime（core/zora_agent）。
```

依赖只能向下：

```text
Widget (View)
  → Riverpod Notifier / Actions
    → Repository
      → AgentClient  →  WebSocket  →  Bun Agent
           ↑
      EventReducer（运行事件和会话投影的归约规则）
```

## 2. 目录地图

```text
lib/
├── main.dart                 # 进程入口，首帧前恢复主题并挂载应用
├── app/
│   ├── app_bootstrap.dart    # 根容器与连接生命周期
│   ├── app_providers.dart    # 偏好存储和传输层依赖
│   ├── runtime_events.dart   # 每个根容器只订阅一次传输层事件和连接状态
│   ├── connection_provider.dart  # 两种顶栏和设置页共享的连接地址与状态
│   └── theme_provider.dart   # ThemeSettingsNotifier 管理主题偏好与异步图片取色
├── theme.dart                # 默认色板与 Material / Shad 主题构建
├── main.widgetbook.dart      # 组件目录（Widgetbook）
│
├── sidecar/                  # 桌面 Bun Agent 拉起 / 复用 lock（手机不走）
│   ├── agent_sidecar.dart
│   ├── sidecar_paths.dart    # 与 core/zora_agent/src/host/paths.ts 对齐
│   ├── sidecar_lock.dart
│   └── sidecar_process.dart
│
├── agent_client/             # ★ Runtime 通信边界（禁止在 Widget 里再造一套）
│   ├── models.dart           # ZoraEvent 等协议模型
│   ├── event_reducer.dart    # Event → TimelineState / WorkspaceState
│   ├── run_accumulator.dart  # 单次运行的增量归约与只读历史前缀
│   ├── agent_endpoint.dart   # 默认 URL（桌面 loopback / Android 模拟器 10.0.2.2）
│   ├── command_envelope.dart # HMAC CommandEnvelope（与 Agent Runtime 对齐）
│   └── agent_client.dart     # WebSocket 连接、发 command、收 event 流
│
├── features/                 # ★ 按业务域拆分（优先往这里加功能）
│   ├── runs/                 # 运行 / 对话主工作区
│   │   ├── state/            # RunProjection、RunEventCoordinator 和 RunsSnapshot
│   │   ├── run_actions.dart  # 无状态用户命令入口
│   │   └── run_providers.dart # 每个会话的时间线及命令依赖
│   ├── approvals/            # 审批 UI（数据由 RunsSnapshot 提供）
│   ├── devices/              # 本机 Node、6 位配对、已配对 Control
│   ├── skills/               # 技能管理与输入区共享 SkillCatalog
│   └── settings/             # 模型目录、表单探测和安全设置
│
├── ui/                       # ★ 壳层与无业务共享组件
│   ├── shell_layout.dart     # 断点（compact 840 / inspector 1100）
│   ├── app_shell.dart        # 宽屏三栏；窄屏交给 CompactChrome
│   ├── compact_chrome.dart   # 手机 Control：底栏 助手/会话/审批/技能/设置
│   ├── pages/pages.dart      # 欢迎页等轻量静态页
│   ├── components/           # Zora Sage 基础控件、语义配色与交互样例
│   └── widgets/              # 仅 chrome / 通用控件（含 app_toast.dart）
│                             # 业务组件（带 runId 等）勿再往这塞
│
└── src/rust/                 # flutter_rust_bridge 生成代码（禁止手改）
```

### Zora Sage 基础组件

业务页面从 `package:zora_flutter/ui/components/components.dart` 引入通用控件。颜色跟随应用主题，页面只传入内容、状态和回调。

| 用途 | 组件 |
| --- | --- |
| 操作 | `ZoraButton`、`ZoraIconButton` |
| 输入、搜索和多行文本 | `ZoraField`、`ZoraSelect` |
| 选择 | `ZoraSwitch`、`ZoraCheckbox`、`ZoraRadio`（配合 Flutter 的 `RadioGroup`） |
| 状态和筛选 | `ZoraBadge`、`ZoraFilterChip`、`ZoraRemovableChip` |
| 分段和分页 | `ZoraSegments`、`ZoraTabs` |
| 提示、进度和浮层 | `ZoraAlert`、`ZoraProgress`、`ZoraPopover`、`ZoraMenuTrigger` |

在 Flutter 项目目录运行 `flutter run -t lib/main.widgetbook.dart`，打开「Zora Sage 基础组件」的「交互样例」。也可以在 Flutter Widget Preview 中查看 `ui/components/gallery.dart` 的桌面和紧凑深色预览。样例使用独立的本地状态。

## 3. 扩展指南（按场景）

| 你想做… | 应该… | 不要… |
|---------|--------|--------|
| 新页面（如 Devices） | 在 `features/devices/` 内组合页面、Notifier 与 Repository | 在 `app_shell` 里堆 setState 业务 |
| 新事件类型进时间线 | 改 `EventReducer` + `RunTimeline` 渲染分支 | 在 Widget 里 `events.listen` 自己拼状态 |
| 新 Agent 命令 | `AgentClient` 加方法 → feature Repository 包装 | Widget 直接 `sendCommand` |
| 新审批交互 | `features/approvals/widgets/` | 在 timeline 里复制一套审批卡逻辑（可复用 panel） |
| 新共享按钮/徽章/Toast | `ui/widgets/`（无 runId/业务语义）；Toast 用 [AppToast] | 业务页直接 `ShadToast` / `SnackBar` 各写一套样式 |
| 改主题 / Toast 全局外观 | `theme.dart` 的 `primaryToastTheme`（未来可迁 `ui/theme/`） | 在业务页硬编码 ThemeData 或零散 toast 样式 |
| Native / FRB | 只通过 `src/rust` 生成 API | 手改 `frb_generated*.dart` |

## 4. 事件流（必读）

```text
Bun 发布 ZoraEvent
  → AgentClient.events
  → RuntimeEvents（应用级事件分发）
  → RunEventCoordinator（唯一 Runs 订阅）
  → ThreadTimeline / EventReducer（执行事件）或 RunOperationTracker（命令回执）
  → RunProjection 发布 RunsSnapshot
  → threadTimelineProvider / selectedThreadSummaryProvider / approvalCountProvider
  → RunTimeline / ThreadListSidebar / ApprovalsPanel 只读 state 渲染
```

写命令由 `RunCommands` 统一跟踪。派发成功后等待 Runtime 确认，断线和超时只触发状态校准。待发送消息和失败提示通过 `pendingTurn` 展示，不写入真实事件历史。

**禁止**：`RunTimeline`、Sidebar、多个 Page 各自 `AgentClient().events.listen`。

## 5. Feature 内部约定

```text
features/<name>/
  <name>_page.dart           # 布局组合
  state/                     # Riverpod Notifier、快照和协调逻辑
  <name>_providers.dart      # 注解生成的共享依赖和派生状态
  <name>_repository.dart     # 只谈 AgentClient / 本地存储
  widgets/                   # 本 feature 专用 UI
```

- Notifier 可依赖 Repository，禁止 import 其他 feature 的 widgets。
- Feature A 需要 B 的数据：通过上层 shell 注入，或使用 `app/` 提供的共享依赖。

## 6. 状态生命周期

- 应用根容器拥有连接、模型目录、配对身份、运行投影与会话草稿。进入设置时复用同一连接。打开模型页时可刷新其他设备的修改，已有在途请求时不重复发送。
- 配对码和二维码由设备面板持有，离开面板或到期后清除。配对结果由常驻会话处理，即使用户已离开面板也能保存凭据。
- 模型探测请求属于当前表单。收到对应请求的保存回执后才能确认成功。失效的探测结果不能再次用于提交。
- 审批操作在等待回执期间禁用重复点击，最终状态以 Runtime 为准。

## 7. Conversation and execution identity

The sidebar selects a thread. Its history comes from `thread.messages`, with
`before_id` pointing to the first message on the preceding request. Each send
creates a new run UUID in that thread. Only the active run accepts execution
controls. Approval decisions identify the run, tool call and approval.

`ThreadTimeline` orders runs by the server's one-based `run_seq`. It merges
saved and streaming messages by `message_id`, preferring committed text while
retaining live deltas for unsaved messages. The thread's `active_run_id`
selects the live segment independently of which pages are visible.

A reconnect replaces the saved message window with the newest page. Only
earlier-page requests prepend history. A live run retains its independent
journal and pending commands. Drafts belong to the Runtime scope and thread
ID, with a null thread ID reserved for the home editor.

Within each run, the shared reducer deduplicates events by `event_id`. Replay
starts at the next missing `seq`, initially 1. Each V2 receipt identifies its
request and fixes the upper bound for the next page. Message snapshots and
local echoes never advance this cursor.

## 8. Streaming and ownership

The root installs the model catalog, device session, security settings and
Runs consumers before connecting. Skill management and the picker share a
single lazy catalog. Form probes expire with their form and use command IDs
to reject stale responses. Only the plugin bridge owns a per-WebView gateway.

In the app, token batches publish on vsync. Lifecycle, approval, confirmation
and synchronization boundaries publish immediately. Only the selected
thread's live image requests may switch the inspector. Saved pages and replay
do not replay UI effects. Completed threads use soft budgets of 8 conversations,
20,000 events and 16 MiB of estimated retained data. Eviction drops the
corresponding cursors. Reopening a cold thread requests the saved window.
