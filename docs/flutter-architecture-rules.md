# Zora Flutter 架构规则

更新于 2026-12-26
状态：v0.1，供 coding agent 实现 Flutter 代码时遵守

## 1. 目标

这份文档规定 Zora Flutter 客户端的文件结构、分层边界、命名规则、测试规则和禁止项。它的目标是让不同 coding agent 新增页面、组件、状态和 Agent Runtime 通信代码时，不会破坏架构边界。

**落地结构速查（含扩展指引）：** [`client/lib/README.md`](../client/lib/README.md)。
各关键源文件顶部有「本文件包含 / 未来扩展」注释，改代码前请先读文件头。

一句话原则：

```text
Flutter 只负责 UI、用户交互和状态展示；agent 编排、工具调用、权限判断、审批执行必须在 Bun/TS Agent Runtime 或 Native Kernel 中完成。
```

## 2. 架构分层

Zora Flutter 使用 feature-first + MVVM 风格。

```text
View
  只渲染 UI，把用户操作转交对应的 Notifier 或 Actions

Provider / Notifier
  管理 UI state，消费 EventReducer 的状态，调用 Repository

Repository
  包装 AgentClient 或本地平台数据源

Service / Client
  WebSocket、HTTP、local IPC、platform channel
```

依赖方向只能向下：

```text
View -> Provider / Notifier -> Repository -> AgentTransport / Service
```

禁止反向依赖：

```text
AgentClient -> Widget
Repository -> Widget
Feature A -> Feature B internal widget
```

## 3. 推荐目录结构

任务工作区扩展遵循 [Workspace Plugin 方案](workspace-plugins.md)：WorkspaceHost 负责注册和挂载，插件主视图可替代聊天时间线；新增 `workspace_host/`、`plugins/` 与 workspace/artifact features 按需落地。编辑器可在本地处理输入、选区、拖拽与 undo，通过 Document Service 提交持久化操作；Agent 编排与工具权限仍由 Runtime 管理。

目标结构：

```text
client/lib/
  main.dart
  main.widgetbook.dart
  app/
    zora_app.dart
    router.dart
    app_state.dart
  agent_client/
    agent_client.dart
    agent_commands.dart
    agent_events.dart
    event_reducer.dart
    models.dart
  ui/
    app_shell.dart
    theme/
      theme.dart
      tokens.dart
    widgets/
      status_badge.dart
      empty_state.dart
      risk_badge.dart
      command_button.dart
  features/
    runs/
      run_page.dart
      run_actions.dart
      run_providers.dart
      run_repository.dart
      widgets/
        run_timeline.dart
        message_bubble.dart
        tool_call_card.dart
    approvals/
      approvals_page.dart
      approvals_sheet.dart
      approvals_repository.dart
      widgets/
        approval_card.dart
        approval_diff_preview.dart
    devices/
    models/
    skills/
    settings/
```

当前项目已有一些文件仍在 `ui/pages/pages.dart` 和 `ui/widgets/`。后续新增复杂功能时，优先放入 `features/<feature>/`；不要继续扩大巨型聚合文件。

### 已落地（2026-12-26）

```text
agent_client/
  models.dart
  event_reducer.dart      # 统一 reduce timeline + workspace lists
  agent_client.dart       # 仅 transport + commands
features/runs/
  run_repository.dart
  thread_timeline.dart    # 合并会话历史和各轮有序事件
  state/run_event_coordinator.dart # 唯一处理 Runs 事件与回放的入口
  state/run_projection.dart  # 发布不可变工作区快照
  run_actions.dart        # 转发用户命令
  run_page.dart           # 中栏 home / detail + composer
  widgets/
    run_timeline.dart
    run_detail_pane.dart
    run_composer.dart
    thread_list_sidebar.dart
features/approvals/
  approvals_repository.dart
  approvals_sheet.dart
  widgets/
    approvals_badge.dart
    approvals_panel.dart
ui/app_shell.dart         # 仅 chrome：header / rail / 布局 / 导航
ui/widgets/pulsing_dot.dart
```

会话列表和历史消息使用 `threadId`。停止和恢复使用 `activeRunId`，审批再核对 `toolCallId` 和 `approvalId`。

`app_shell` 不应再增长业务逻辑；新 runs/approvals UI 放对应 feature 目录。

## 4. 文件放置规则

### 4.1 Page

页面放在 feature 目录：

```text
features/runs/run_page.dart
features/skills/skills_page.dart
```

规则：

- Page 负责布局和组合 widget。
- Page 不直接创建 WebSocket。
- Page 不直接解析 `ZoraEvent`。
- Page 不直接执行 agent command。

### 4.2 Provider 和 Notifier

共享状态与派生订阅放在同一 feature 下。

```text
features/runs/state/run_projection.dart
features/runs/run_providers.dart
```

职责：

- 暴露页面需要的 UI state。
- 调用 repository。
- 处理用户 action。
- 不包含 widget。
- 不包含 agent loop、tool policy、prompt 拼接逻辑。

### 4.3 Repository

Repository 放在 feature 下：

```text
features/runs/run_repository.dart
```

职责：

- 包装 `AgentClient`。
- 将 agent command 转成 feature 语义。
- 不持有 Flutter widget context。
- 不直接改全局 app state。

### 4.4 Agent Client

Agent Runtime 通信只允许集中在：

```text
agent_client/
```

职责：

- 建立 local WebSocket / HTTP / IPC 连接。
- 发送 command。
- 接收 `ZoraEvent` stream。
- 做 JSON serialization/deserialization。
- 把事件交给 `EventReducer`。

禁止：

```text
Widget 直接创建 WebSocket
Widget 直接 switch ZoraEvent JSON
Feature repository 直接拼接 socket payload
```

### 4.5 Shared UI

可复用、无业务状态组件放：

```text
ui/widgets/
```

例子：

```text
StatusBadge
RiskBadge
EmptyState
LoadingPane
CommandButton
```

业务组件放 feature 内：

```text
features/runs/widgets/run_timeline.dart
features/approvals/widgets/approval_card.dart
```

如果一个组件需要知道 `runId`、`approvalId`、`toolCallId`，默认它属于 feature，不属于 shared UI。

## 5. Agent 边界规则

Flutter 只能发送 command 和消费 event。

允许：

```text
thread.create
thread.list
thread.rename
thread.delete
thread.messages
run.list
run.create
run.cancel
run.pause
run.resume
approval.resolve
skill.list
skill.toggle
events.replay
```

禁止 Flutter 实现：

```text
Agent Loop
Tool Registry
Policy Engine
Skill Matcher
Model Router
prompt construction
shell/file/browser tool execution
high-risk permission decision
```

正确链路：

```text
Widget
  -> Notifier / Actions
  -> Repository
  -> AgentClient
  -> Bun/TS Agent Runtime
  -> ZoraEvent
  -> EventReducer
  -> Riverpod snapshot
  -> Widget
```

## 6. Event Reducer 规则

所有 `ZoraEvent` 必须经过统一 reducer。

```text
ZoraEvent stream
  -> RunEventCoordinator / ThreadTimeline
  -> EventReducer
  -> RunProjection / RunsSnapshot
  -> Riverpod selectors
  -> Widget
```

Runs 协调器负责订阅、回放请求及作用域隔离。ThreadTimeline 按 Run 校验事件身份、缓冲乱序事件，只把连续前缀交给纯 Dart EventReducer。归约器负责以下工作。

- 拼接 `message.delta`。
- 更新 run status。
- 更新 tool call 状态。
- 更新 approval 状态。
- 记录 skill activation。
- 产生 timeline item。

禁止：

```text
RunTimeline 直接解析原始 WebSocket JSON
ApprovalCard 直接监听 socket
多个页面各自维护一套 event reducer
```

## 7. 状态管理规则

采用 Riverpod 3.x 作为应用级共享状态与依赖注入的目标框架（见 [状态管理重构 RFC](state-management-refactor.md)）。新 Provider 统一采用 `@riverpod` 注解及生成代码；应用级连接、Repository 和长期状态使用 `@Riverpod(keepAlive: true)`，短期派生 family 默认 autoDispose。遵循 feature-first 分层：View → Provider/Notifier → Repository → Transport；保留纯 Dart EventReducer。

- R2 起，Runs 的唯一快照发布者是根容器持有的 `runProjectionProvider`。`RunActions` 只做同步校验和命令转发，禁止重新订阅或重复归约。
- R3 起，写命令由同一投影下的 `RunCommands` 发起，使用 `command_id` 关联回执。用户输入的回显和派发错误单独保存在 `pendingTurn`，不能伪造执行事件。断线或超时后只读取状态，不自动重发。
- 工作区使用 `selectedThreadSummaryProvider`、`threadTimelineProvider` 和 `approvalCountProvider` 等精确订阅。异步操作返回后须检查当前数据源和目标会话。
- 悬停、页签、焦点、滚动和输入法编辑状态由组件持有。会话文本草稿由 `runDraftsProvider` 按身份作用域和会话 ID 隔离，首页使用空 ID。
- `runtimeEventsProvider` 集中订阅传输层。设备配对和撤销回执由应用级会话处理，模型目录由设置和输入区共享，技能目录在两个入口间复用。页面只读所需切片。
- 流式增量按帧发布，生命周期和审批等关键变化即时发布。淘汰完成会话时同时释放事件前缀及游标。重连采用最新消息页替换历史窗口。
- `ref.watch/select` 读取渲染状态，`ref.read(...notifier)` 显式触发用户动作，禁止在 Widget build 中发起 agent command。
- 应用生命周期负责唯一 transport 和事件订阅，不随页面切换或 family dispose 释放。
- 提交生成的 `*.g.dart`，开启兼容版本 `riverpod_lint` 并执行 codegen、分析与测试。中文注释规范见 [zora-code-style](../.agents/skills/zora-code-style/SKILL.md)。

## 8. UI 组件规则

Zora UI 使用：

```text
shadcn_flutter / shadcn_ui
Mix
Widgetbook
```

规则：

- 优先复用既有 theme tokens。
- 新增颜色、间距、圆角前先检查 `ui/theme/`。
- 业务按钮必须有明确动词。
- 高风险动作必须使用 risk badge 或 approval UI。
- 文本在桌面和移动端都不能溢出。
- 长列表必须使用 lazy builder。
- timeline、日志、消息流必须考虑大量事件。

禁止：

```text
在页面内硬编码大量颜色
嵌套卡片套卡片
用 landing page 式 hero 做工作台
把说明性长文案塞进工具界面
```

## 9. 响应式规则

断点建议：

```text
compact: < 840   （底栏 Control tab，单列）
medium: 840 - 1100 （rail + 会话列表 + 主区；inspector 可钉住）
expanded: > 1100 （三栏，inspector 默认打开）
```

布局规则：

- compact：bottom tabs，单列内容。
- medium：navigation rail + main。
- expanded：sidebar + main + optional inspector。

页面必须在以下尺寸检查：

```text
390 x 844
768 x 1024
1280 x 800
1440 x 900
```

## 10. 命名规则

Dart 文件：

```text
snake_case.dart
```

类名：

```text
UpperCamelCase
```

变量和方法：

```text
lowerCamelCase
```

Feature 文件：

```text
<feature>_page.dart
<feature>_view_model.dart
<feature>_repository.dart
```

Widget 文件：

```text
approval_card.dart
run_timeline.dart
tool_call_card.dart
```

不要使用：

```text
common.dart
helpers.dart
utils.dart
misc.dart
new_page.dart
temp_widget.dart
```

除非文件职责非常明确，并且已有同类模式。

## 11. Import 边界

允许：

```text
features/runs -> agent_client
features/runs -> ui/widgets
features/runs -> ui/theme
ui/app_shell -> features/*
```

避免：

```text
features/runs -> features/approvals/widgets/*
agent_client -> ui/*
ui/widgets -> features/*
```

如果两个 feature 需要共享组件，先抽到：

```text
ui/widgets/
```

如果两个 feature 需要共享业务模型，放到：

```text
agent_client/models.dart
```

或创建明确的 shared domain 文件，不要互相 import feature internals。

## 12. 测试规则

新增 feature 至少补：

```text
test/features/<feature>/<feature>_view_model_test.dart
test/features/<feature>/<feature>_repository_test.dart
test/ui/widgets/<widget>_test.dart
```

事件相关必须测：

```text
event reducer dedupe
message.delta 拼接
approval.requested 状态更新
tool.completed 状态更新
seq gap detection
```

视觉组件建议加入 Widgetbook：

```text
main.widgetbook.dart
```

核心页面手动验收：

```text
desktop expanded
tablet medium
mobile compact
dark/light theme if supported
```

## 13. 新功能开发步骤

给 coding agent 的标准流程：

```text
1. 判断功能属于哪个 feature。
2. 如果是新 feature，创建 features/<feature>/。
3. 定义 page、view_model、repository。
4. 如果需要 Agent Runtime，先扩展 agent_client command/event model。
5. 将 ZoraEvent 处理加到 EventReducer。
6. 创建 feature widgets。
7. 如组件可复用，再抽到 ui/widgets。
8. 补 view model / reducer / widget tests。
9. 更新 Widgetbook story。
10. 跑 dart format 和 flutter test。
```

## 14. 禁止项

任何 coding agent 都不能做：

```text
不要把业务逻辑写进 Widget build()
不要在 Flutter 中实现 Agent Loop
不要在 Flutter 中执行工具
不要在 Flutter 中判断高风险权限
不要让页面直接持有 WebSocket
不要创建巨型 pages.dart
不要把 feature 组件放进全局 ui/widgets
不要绕过 EventReducer 直接改 timeline
不要在 Widget 中拼接 prompt
不要在 UI 中保存 API key 或 secret
不要在 Flutter log 中打印 token、API key、私钥
```

## 15. Coding Agent Checklist

提交前检查：

```text
[ ] 新文件在正确 feature 或 shared 目录
[ ] Widget 没有直接调用 socket / agent runtime
[ ] Agent 通信集中在 agent_client
[ ] ZoraEvent 经过 EventReducer
[ ] 高风险动作只触发 approval command，不在 UI 里执行
[ ] 没有新增巨型聚合文件
[ ] 文本在 compact/medium/expanded 下不溢出
[ ] 新组件有 Widgetbook 或 widget test
[ ] 已运行 dart format
[ ] 已运行 flutter test 或说明无法运行原因
```

## 16. 与主架构的关系

这份文档约束 Flutter 客户端。其它核心文档：

- [架构与实现计划](architecture.md)
- [Agent Loop 实现方案](agent-loop.md)
- [事件协议方案](event-protocol.md)
- [Skill 系统方案](skills.md)

Flutter 端所有架构选择必须服从这些文档中定义的系统边界。

## 17. 参考

- Flutter App Architecture Guide: https://docs.flutter.dev/app-architecture/guide
- Dart Effective Style: https://dart.dev/effective-dart/style
