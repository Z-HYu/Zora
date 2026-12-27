# Zora Flutter 渐进迁移 Riverpod

本文保留迁移前的四阶段拆分和[执行清单](todo.md)。实际实施采用 [Riverpod 重构方案第 9 节](../docs/state-management-refactor.md#9-实施路线与可独立合并的任务) 的 R0–R6 划分。下文提到的旧 ViewModel、单例和过渡接口描述原始基线，当前状态归属见 [Flutter 架构说明](../client/lib/README.md)。

## 迁移目标

保留 MVVM、Repository、AgentClient 和 EventReducer。用 Riverpod 组织依赖、管理共享状态的生命周期，让每个视图只订阅其显示的数据。优先保证事件完整、命令不重复、切换会话不丢消息，再比较构建次数和帧耗时。

| 阶段 | 交付结果 | 可以停下来的条件 |
| --- | --- | --- |
| 1 · 依赖注入 | 根作用域、可替换的 Repository、连接状态，以及迁移前基线 | 旧 ViewModel 仍能工作，应用只发起一次初始连接 |
| 2 · 独立功能 | 主题、设置、Skills、Devices 分别迁移 | 每个功能可单独回退，Runs 的消息处理保持原样 |
| 3 · 工作区 | 先隔离审批角标更新，再迁移模型、会话、审批和选择状态 | 纯文本增量不会重建角标或会话列表，旧时间线仍可用 |
| 4 · 时间线 | 单一事件入口、按 runId 订阅、移除过渡层 | 事件对照、后台接收、重连、滚动和性能检查全部通过 |

## 代码现状与迁移边界

- [启动入口](../client/lib/main.dart) 在首帧前恢复主题、准备桌面 sidecar、恢复配对，再调用连接。[AgentClient](../client/lib/agent_client/agent_client.dart) 是进程单例，事件与连接状态都是广播流。保留这条启动路径，将同一实例注入根作用域。不要在 Provider 重算、页面进入或组件构建时再次连接。连接视图读取初始快照，再跟踪连接变化与地址切换。
- 原 RunViewModel 的职责已拆分到 [事件协调器](../client/lib/features/runs/state/run_event_coordinator.dart)、[运行投影](../client/lib/features/runs/state/run_projection.dart)和[命令处理](../client/lib/features/runs/state/run_commands.dart)，涵盖历史删除、状态补丁、自动选中、刷新命令、乐观消息和重放。[EventReducer](../client/lib/agent_client/event_reducer.dart) 负责纯归约。拆分前先把这些行为写成测试，保留现有事件顺序和通知合并语义。
- “唯一订阅”限定在 **Runs 工作区的事件归约**。Skills 按 command_id 匹配请求，Devices、Settings 和插件也有自己的响应流。保留这些通道的职责和取消逻辑。禁止在每个时间线、审批面板或派生 Provider 里再订阅原始事件。
- 原 SettingsViewModel 和 Runs 的模型目录与重连刷新由[共享模型目录](../client/lib/features/settings/model_catalog.dart)统一管理。设置页保留探测、参数校验、保存结果和安全操作，聊天页保留草稿模型选择。
- [AppShell](../client/lib/ui/app_shell.dart) 除了刷新还会响应选中变化、驱动右侧栏。[CompactChrome](../client/lib/ui/compact_chrome.dart) 有独立的列表和审批入口。两种布局都要迁移。输入草稿、悬停、动画、滚动和侧栏开合继续由组件及现有控制器管理。

## 目标结构

建议采用与项目 SDK 兼容的 `flutter_riverpod` 3.x，先手写 Provider，提交应用锁文件。沿用 feature 目录，新增的 `lib/app/` 只放启动依赖、主题及跨功能连接状态。Repository 保持普通 Dart 类，接收显式依赖。业务 ViewModel 可用 `Notifier` 表达，独立异步加载按需使用 `AsyncNotifier`。下列名称为建议。

| 作用域 | 状态所有者与只读视图 | 生命周期 |
| --- | --- | --- |
| 应用 | `agentClientProvider`、各 Repository、`connectionProvider`、`themeProvider` | 根作用域共享，页面退出不得关闭连接。启动时注入已恢复的主题 |
| 功能页面 | 设置表单与探测、设备面板、技能详情及筛选 | 无消费者时释放页面状态，取消订阅，忽略关闭页面后到达的旧响应 |
| 跨页面 | 技能目录、`modelsProvider` 及聊天／生图模型视图 | 技能管理页和选择器共享目录，详情按需加载。模型目录在工作区运行期间保持可用 |
| 工作区 | `runCoordinatorProvider` 持有 Runs 订阅，调用工作区、选择、模型及时间线各自的更新逻辑 | 由持续挂载的应用根节点启动，切换 Tab、进入设置或覆盖路由都不应中断事件处理 |
| 工作区只读视图 | `runsProvider`、`selectedRunIdProvider`、`approvalsProvider`、`approvalCountProvider` | 列表内容与长度分开订阅。同数量替换审批时，面板更新，角标保持不变 |
| 单会话 | 工作区持有按 runId 索引的时间线缓存，`timelineProvider(runId)` 仅暴露对应快照 | 允许释放无人订阅的 family 视图。保留后台会话缓存，按原有删除、历史清理和工作区销毁语义移除 |

### 如何从旧 ViewModel 过渡

1. **先换依赖。** 在根 `ProviderScope` 注入启动实例。旧 ViewModel 通过构造函数接收 Repository，创建方负责释放。交由 Provider 托管时同步删除 Widget 内对应的手动释放。测试可覆盖 Repository，避免真实网络及全局单例污染。
2. **先切一个读者。** 针对审批角标，用临时适配器监听旧 VM 的通知并只发布数量变化。也可短期使用 Riverpod 3 的 legacy `ChangeNotifierProvider` 配合 `select`。普通 `Provider<RunViewModel>` 只暴露对象，无法自动跟踪其内部通知。过渡期间旧 VM 仍是唯一写入者。
3. **一次移交事件入口。** 先把 `start`、重连刷新与事件分发移入协调器，旧处理函数作为下游继续执行。切换时移除旧订阅。逐域迁移写入逻辑，未改造的 Widget 通过只读适配器及转发方法访问新状态。新旧实现只在测试中对照运行，生产环境不双写、不双发命令。
4. **最后替换时间线。** 工作区持续接收事件，按 runId 更新对应快照。family 不订阅 WebSocket，也不因首次读取而强制重放。只在明确的选择、加载、重试或强制刷新动作中触发相应命令。删除过渡接口前，逐个替换时间线、输入区、右侧栏和调试面板的读写入口。

### 事件与刷新约束

- 对实时事件保留现有顺序。一次输入可同时影响工作区与时间线，各自只归约一次。重放只影响对应时间线，不能自动切换会话、清理工作区或重复发出刷新命令。重连恢复会话、审批和模型列表。新增断点续传、乱序修复或缓存淘汰策略另行设计。
- 保存不可变快照，未变化的列表保持引用稳定。当前模型 getter 每次过滤都会新建列表，先按目录变更缓存派生结果，再让模型选择器订阅。避免在 `select` 中临时生成 List、Map，或原地修改已发布集合。详见 [Riverpod 的 select 指南](https://riverpod.dev/docs/how_to/select)。
- 不把一次性命令放进可能重算或重试的初始化逻辑。保留现有微任务合并效果，逐条处理事件，仅合并展示通知。订阅由创建方取消，异步回写校验生命周期和请求身份。Riverpod 3 会暂停不可见消费者的监听，根事件入口需在遮挡路由时继续工作。参见 [迁移说明](https://riverpod.dev/docs/3.0_migration) 和 [自动释放规则](https://riverpod.dev/docs/concepts2/auto_dispose)。

## 验证与回退

**正确性优先。** 用同一组模拟事件和命令记录比较迁移前后结果。分别验证初始已连接、稍后连接、断开再连接、两个会话交错、重复 eventId、重放混入实时流、乐观消息替换、发送失败、重试、审批和删除。比较状态快照和命令次数，忽略随机 ID 与本地时间差异。测试使用独立容器和依赖覆盖，见 [官方测试指南](https://riverpod.dev/docs/how_to/testing)。

**测量方式。** 建议固定同一设备、布局和数据，预热后让 A 会话分 100 帧输入 100 条不同 ID 的纯文本增量，B 同时有监听者。先记录旧实现，再在阶段 3、4 复测。Widget 测试中记录角标、列表、模型选择器和 B 时间线由该输入引起的额外构建次数，目标均为 0。A 最终文本必须完整。另做一次同帧突发输入，检查消息不丢失。使用 profile 模式重复相同场景 3 次，记录构建和光栅化耗时 P95、超出设备帧预算的帧数及峰值内存。结果出现可重复退化时先定位原因，不能仅凭构建次数宣称提速。

**2026-12-26 实测。** 选用 R3 提交 `72d3154` 作为本轮对照。更早的迁移前数据和原计划阶段 3 数据没有单独采集。Widget 测试让两个会话各输入 100 帧，桌面和紧凑布局均通过。macOS Profile 使用相同的模拟传输，预热一组后测量五组，每组前台和后台各发送 100 条增量。表内 P95 取五组各自 P95 的中位数。

| 记录项 | R3 对照 | R4–R6 工作区 |
| --- | --- | --- |
| 设备与逻辑窗口 | macOS，60 Hz，1393 × 838 | 相同 |
| 角标、会话列表、模型选择器额外构建，后台时间线额外通知 | 均为 0 | 均为 0 |
| 前后台最终文本 | 各 100 段，完整 | 各 100 段，完整 |
| UI 构建 / 光栅化 P95 | 5.104 / 3.171 ms | 5.359 / 3.237 ms |
| 超预算帧 / 采集帧 | 0 / 505 | 0 / 505 |
| 进程峰值 RSS | 203.30 MiB | 215.45 MiB |

测量使用 [stream_profile_test.dart](../client/integration_test/stream_profile_test.dart) 与 [workspace_rebuild_test.dart](../client/test/ui/workspace_rebuild_test.dart)。两次运行均满足帧预算。当前版本的两项 P95 和进程峰值略高，这组结果不足以说明整体提速或持续内存增长。长历史归约和缓存测试见[实施记录](../docs/state-management-refactor.md#9-实施路线与可独立合并的任务)。

**回退单位。** 依赖注入或功能页失败时只退对应接线。工作区或时间线出现漏事件、重复命令、错误选中或后台停止更新时，按依赖倒序退回最近通过检查的版本，连同该域的读写与释放逻辑一起恢复。保留基线测试。

**与原计划的差异。** 模型设置页关闭后，旧探测结果仍可能迟到。为区分不同表单提交的请求，Bun 在模型管理响应中回传已有的 `command_id`，见[协议说明](../docs/event-protocol.md)。先升级 Runtime，再升级 Flutter。回退时顺序相反。偏好存储键保持不变。
