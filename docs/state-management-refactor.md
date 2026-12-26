# Zora 状态管理重构与 Riverpod 迁移设计（RFC）

- **版本**：v2.1 / Riverpod 注解与 lint / 待评审
- **日期**：2026-12-24
- **源码基线**：[c4e68f140c86f64f2907998ff858ff482af13691](https://github.com/Z-HYu/Zora/commit/c4e68f140c86f64f2907998ff858ff482af13691)（main）
- **建议落盘路径**：`docs/state-management-refactor.md`
- **范围**：Flutter 客户端应用级状态（Runs / Timeline / Models / Settings / Devices / Skills / Theme / Workspace）及 Bun Runtime 事件同步契约。
- **来源**：用户提供的《Zora 当前状态管理方案分析》（基于 761a514），v1.0 已在云端更新到 c4e68f1，v2.0 在同一固定源码基线重新核对迁移路径。两提交之间的改动为 Skill 格式标准化，未改变本 RFC 所分析的状态管理路径。
- **验证口径**：R0 已落地根容器、DI、注解生成、lint 和旧 ViewModel 单写者桥接。R1.1 已迁移主题，R1.2 已统一连接状态展示，R1.3 已落地 Runtime 持久化序号约束、能力协商与 Replay V2 契约。R2 已在 Flutter 接入单一 Runs 投影与同步协调器。R3 已接入写命令回执、独立的发送状态和工作区组件订阅，见 §9。R4–R6 的实现和验证记录见 §9。§2 的问题表仅描述迁移前基线。

## 1. 结论与决策

Zora 已经拥有适合 Agent 产品的 Feature-first MVVM、Repository、EventReducer、WebSocket 事件流及 Runtime SQLite 事件日志。问题不在于缺少一个状态管理框架，而在于 **事件是否完整可信、状态所有权是否唯一、投影是否增量更新、订阅是否精确**。

**已决定迁移至 Riverpod 3.x。** 保留 Feature-first MVVM 的业务分层、Repository 及 EventReducer 的领域语义，以 Riverpod 的 Provider / Notifier / AsyncNotifier 统一依赖注入、状态发布、派生订阅和生命周期；同时修复 Replay、状态权威及事件增量归约。最终删除应用/feature 级 ChangeNotifier ViewModel 和全局 ValueNotifier，局部 Flutter 控件的 Controller 则保留。

| 决策 | 选择 | 原因 |
|---|---|---|
| 状态框架 | Riverpod 3.x（唯一应用级状态框架） | 统一 DI、细粒度订阅和可测试生命周期；协议与增量算法仍需显式设计 |
| 服务端权威 | Runtime 持久化业务状态及事件日志 | 保留现有执行、审批及安全语义 |
| 客户端权威 | 单一规范化 Run 投影；UI 状态独立 | 同一运行状态不允许两份可独立变更的副本 |
| 同步策略 | 带高水位的分段 Replay + 实时缓冲 | 快照/实时交错、断线尾部丢失都可判定 |
| 性能策略 | 增量投影 + 有界缓存 + 精细订阅 | 降低计算量，而非隐藏或丢弃事件 |
| 交付策略 | ProviderScope 先建立，按领域迁移，单写者切换 | 不以一次全栈替换作为前置条件 |

### 非目标

- 不修改 Agent Loop 的工具调度、模型推理、审批策略或隐私规则。
- 不将全部 UI 局部状态全局化；输入、Hover、展开、焦点、滚动继续由组件负责。
- 不宣布完整 Event Sourcing，也不以事件日志替代 Runtime 所有业务表。
- 不引入通用 DSL、Redux 仿制框架、单个巨型 AppState/Notifier 或无实际消费者的抽象层；不依赖 Riverpod 实验性 Mutations / Offline persistence 代替 Runtime。
- 不把服务端执行状态或配对密钥交由 Riverpod 持久化。Riverpod 是客户端投影和应用状态容器，不是执行引擎。
- 不改变页面视觉设计；不能以重构为理由破坏本地/远程、图片、附件、Skill、A2UI、审批与重试等既有行为。

## 2. 现状和问题证据

| 优先级 | 问题 | 当前证据 | 风险 |
|---|---|---|---|
| P0 | 重连及首次加载不保证历史完整 | RunViewModel.start 仅刷新 run/approval/model；_ensureTimelineLoaded 以 events.isNotEmpty 跳过历史；replayRun 的 from_seq 固定 0 | 缺字、错误终态、晚到历史覆盖 |
| P0 | Replay 无结束确认 | Runtime index.ts 的 events.replay 逐条发送 is_replay=true，未返回请求关联 ID、高水位或 replay 完成标记 | 空历史、尾部丢失、超时均无法可靠判定 |
| P0 | 运行状态双来源 | WorkspaceEventState.runs 与 RunTimelineState.runStatus/isTerminal；发送失败仅更新 Timeline | 列表显示 running 而详情失败，重试资格与按钮冲突 |
| P0 | 错误响应不进入业务层 | AgentClient._handleMessage 对 type=error 打日志后 return；sendCommand 返回 true 只意味着送入 socket | 发送成功被误认为 Runtime 已接受，超时/拒绝无法可靠关联 |
| P1 | 乐观更新粗粒度清理 | _applyTimelineEvent 在真实 user 事件到来时剔除本 run 所有 opt_；Replay 分支也会调用它 | 历史中的 user 事件或并发回执可能误清新消息；需复现 |
| P1 | 全量拷贝与全量转换 | EventReducer 每事件复制 events、seen、四个 Map；TimelineBuilder 每次 _splitTurns + _buildTurn | 列表复制累计 N(N-1)/2，非实测耗时 |
| P1 | 全局通知过粗 | Shell 顶栏、工作区和 RunTimeline 都订阅 RunViewModel；微任务合并不等于每帧一次 | 非当前会话更新也可能引起重建 |
| P1 | 模型目录重复 | Runs、Settings 分别维护 models，并订阅 model.list_response | 冷启动、更新和筛选逻辑不一致 |
| P2 | 缓存、类型与分层 | 879 行 RunViewModel 直接 import widgets/timeline_builder.dart；Run/Approval 使用 dynamic，_timelines 无淘汰 | 大会话内存风险、协议字段漂移 |

迁移前源码核对（固定至 c4e68f1，非 R0 完成后的现状）：`main.dart` 现在持有五个全局主题 ValueNotifier，并在 runApp 前恢复配对和连接；`app_shell.dart` 实例化、启动、释放 RunViewModel；Settings、Devices、Skills 页面拥有各自 ChangeNotifier，Composer 还会按需创建 summaryOnly SkillsViewModel。AgentClient 当前为 factory 单例，SkillsRepository/SettingsRepository 多处直接取该单例，不能仅替换 Widget 订阅而不收敛 DI。`pubspec.yaml` Dart `^3.12.0`，lockfile Flutter `>=3.44.0`，目前无 flutter_riverpod 依赖。

源码锚点（固定到本次基线）：

- [RunViewModel 订阅/重连及分发](https://github.com/Z-HYu/Zora/blob/c4e68f1/apps/zora_flutter/lib/features/runs/run_view_model.dart#L77-L237)；[历史加载](https://github.com/Z-HYu/Zora/blob/c4e68f1/apps/zora_flutter/lib/features/runs/run_view_model.dart#L319-L349)；[乐观与发送失败](https://github.com/Z-HYu/Zora/blob/c4e68f1/apps/zora_flutter/lib/features/runs/run_view_model.dart#L386-L619)。
- [EventReducer](https://github.com/Z-HYu/Zora/blob/c4e68f1/apps/zora_flutter/lib/agent_client/event_reducer.dart#L27-L217)；[AgentClient 错误处理和 sendCommand](https://github.com/Z-HYu/Zora/blob/c4e68f1/apps/zora_flutter/lib/agent_client/agent_client.dart#L194-L259)；[Replay 调用](https://github.com/Z-HYu/Zora/blob/c4e68f1/apps/zora_flutter/lib/agent_client/agent_client.dart#L418-L425)。
- [Runtime Replay handler](https://github.com/Z-HYu/Zora/blob/c4e68f1/core/zora_agent/src/index.ts#L497-L504)；[SQLite 事件查询（>= fromSeq）](https://github.com/Z-HYu/Zora/blob/c4e68f1/core/zora_agent/src/database/repository.ts#L248-L284)；[EventBus](https://github.com/Z-HYu/Zora/blob/c4e68f1/core/zora_agent/src/agent/events.ts#L21-L106)；[event_log schema](https://github.com/Z-HYu/Zora/blob/c4e68f1/core/zora_agent/src/database/schema.ts#L48-L63)。
- [RunTimeline 监听](https://github.com/Z-HYu/Zora/blob/c4e68f1/apps/zora_flutter/lib/features/runs/widgets/run_timeline.dart#L92-L125)；[TimelineBuilder 全量投影](https://github.com/Z-HYu/Zora/blob/c4e68f1/apps/zora_flutter/lib/features/runs/widgets/timeline_builder.dart#L426-L458)；[Shell 订阅](https://github.com/Z-HYu/Zora/blob/c4e68f1/apps/zora_flutter/lib/ui/app_shell.dart#L237-L290)；[详情状态](https://github.com/Z-HYu/Zora/blob/c4e68f1/apps/zora_flutter/lib/features/runs/widgets/run_detail_pane.dart#L35-L73)。
- 原规范 [Flutter Architecture Rules](https://github.com/Z-HYu/Zora/blob/c4e68f1/docs/flutter-architecture-rules.md#L280-L317) 已明确要求 seq 排序与补偿；[Event Protocol](https://github.com/Z-HYu/Zora/blob/c4e68f1/docs/event-protocol.md#L586-L588) 给出 Replay 目标。

## 3. 目标架构：Riverpod + Feature-first MVVM


```mermaid
flowchart TD
    Runtime["Runtime / SQLite / EventBus"] --> Client["AgentClient（DI）"]
    Client --> Repo["Repositories / typed wire adapters"]
    Repo --> Coord["RunEventCoordinator（单一事件入口）"]
    Coord --> Runs["RunProjectionNotifier（confirmed + pending）"]
    Runs --> Selectors["Provider.family + select（只读派生）"]
    Selectors --> Timeline["RunTimeline / RunList / Header / Approvals"]
    Actions["UI actions: ref.read(...notifier)"] --> Runs
    Runs --> Service["RunActionService / command tracker"]
    Service --> Repo
    Repo --> Models["ModelCatalogNotifier"]
    Models --> Settings["Settings / Composer"]
    Repo --> Devices["Device / Security / Skill Notifiers"]
    Theme["ThemeSettingsNotifier"] --> App["ShadApp"]
    Workspace["WorkspaceNotifier"] --> Timeline
    Scope["Root ProviderScope / app bootstrap"] -. owns .-> Client
    Scope -. owns .-> Runs
    Scope -. owns .-> Models
    Scope -. owns .-> Workspace
```

### 3.1 状态所有权

| 状态域 | 唯一所有者 | 生命周期 / 消费者 |
|---|---|---|
| 执行、审批、工具结果 | Runtime RunStore / DB | 服务端权威，客户端不直接写入 |
| 客户端 confirmed run、pending 操作、同步摘要 | RunProjectionNotifier | 应用级，不随页面 dispose；单写者，UI 只读派生 |
| 事件缓冲、cursor、重连与 replay | RunEventCoordinator（纯 Dart service） | 由 RunProjectionNotifier 唯一持有；不能由 Widget/每个 family 创建 |
| 增量事件和 Timeline 内部 buffer | Coordinator 持有的每 run accumulator/cache | 不可变 snapshot 交给 Notifier，缓存预算见 §7；不独立更新 UI 状态 |
| 模型目录/active flag | ModelCatalogNotifier | 应用级；Settings / Composer 共享 |
| Skills 列表/变化 | SkillCatalogNotifier | 应用级共享；页面筛选、选择、详情分开 |
| 配对与连接 | ConnectionNotifier、DeviceNotifier | 应用级；签名/Token 仍由 Repository 和 transport 持有 |
| 安全状态、设置与探测 | SecurityNotifier、ModelProbeNotifier | 安全全局；探测按操作控制，表单可局部化 |
| workspace 选择、面板导航 | WorkspaceNotifier | 应用/未来窗口级，不复制 RunProjection |
| 主题 | ThemeSettingsNotifier | 应用级；SharedPreferences 同现有键 |
| 输入、焦点、展开、滚动、动画、手势 | Widget / Flutter controllers | 局部；不因迁移强行进入 Provider |

### 3.2 Riverpod 版本、依赖与规范

截至本次方案核对，pub.dev 的 [flutter_riverpod 版本表](https://pub.dev/packages/flutter_riverpod/versions) 列出 3.5.0（最低 Dart 3.12）；Zora 当前 SDK 声明满足其 Dart 最低要求。**首选 3.5.0 作为候选锁定版本**，先执行 `flutter pub get` 并检查 Flutter SDK、transitive dependency、现有插件/lockfile 和 CI，再确定版本；不能仅凭 SDK 下限声称依赖已解析。若出现真实约束冲突，在稳定 3.x 中选择兼容版本，并按该版 API 验证。按后续用户决策，R0 采用 riverpod_annotation、riverpod_generator、build_runner、riverpod_lint，新 Provider 统一使用 `@riverpod`；应用级依赖使用 `@Riverpod(keepAlive: true)`。Flutter 3.50.4 内置 Dart 3.14.4，独立 Dart 3.14.5 不替换内置 SDK。配置 analyzer `plugins: riverpod_lint: 3.2.0`，用 `dart run build_runner build` 生成代码并提交锁文件。不要引入 hooks 或 Freezed。

| Provider 类型 | Zora 用法 |
|---|---|
| Provider<T> | AgentClient、Repository、clock、scheduler、snapshot reader 等依赖；派生只读 selector |
| NotifierProvider | Workspace、RunProjection、连接、设备、安全、需要同步归约或响应命令/事件的状态 |
| AsyncNotifierProvider | 真正有可等待初始化结果的 Catalog/Theme 等；请求若为 sendCommand + event response，先封装可关联的 Future 或用 Notifier + 明确 loading/error，不假装同步 bool 是成功 |
| Provider.autoDispose.family | RunKey、TurnKey、TimelineItemKey、Skills 详情的派生值；只管理读者，不拥有全局连接/业务游标 |
| FutureProvider.autoDispose.family | 只读单次可等待请求；取消、超时和 scope 防串 |
| StreamProvider | 可选连接/只读状态适配；不能在每 run 启动 socket/event reducer，不拿最后一个 stream event 冒充完整状态 |

使用 `ref.watch` 做渲染依赖、`ref.watch(provider.select(...))` 做小粒度订阅，`ref.read(provider.notifier)` 发显式用户操作，`ref.listen` 处理一次性 UI 副作用。构造函数不访问 ref；Provider build 只做初始化/依赖组织，不在 Widget build 触发命令，不在派生 provider 中反向写状态。不要使用 legacy StateNotifierProvider / ChangeNotifierProvider 作为最终架构（必要时只作过渡桥）。状态不可变，`==` / hashCode 必须稳定；select 返回等价标量或具结构相等的值，不能每帧重新创建非等价 List。

### 3.3 根容器、连接和生命周期（重点）

1. 在 `main.dart` 保留 Flutter binding、SharedPreferences、sidecar URL 恢复、配对身份恢复顺序。建议使用应用拥有的单一 ProviderContainer + UncontrolledProviderScope，或等价的 ProviderScope + app bootstrap；二者只选一种。容器通过 overrides 注入 prefs、transport factory、clock / frame scheduler 等。生产过渡期可将现有 AgentClient() 单例只从 DI provider 暴露；最终改为显式实例/接口注入，禁止 Repository/Widget 内重新获取单例。
2. 推荐由 bootstrap 持有容器及长期订阅：先初始化依赖和 RunProjectionNotifier，再显式 start coordinator、绑定 connection/event handler，恢复配对后发起 connect（订阅先于可能的首次事件）；统一关闭时取消订阅、定时器、socket，再释放容器；预防热重载/多次 start 重复监听。现有单例 dispose 会关闭 stream controller，桥接期不得由多个 Provider 各自 dispose。
3. Riverpod 3 的 [迁移说明](https://riverpod.dev/docs/3.0_migration) 涉及未显示消费者可能被暂停、Provider 自动重试、ref 生命周期和相等性。应用主连接和 Coordinator 使用显式应用级 service subscription，不依赖页面可见性、`StreamProvider.autoDispose` 或 `ref.watch` 是否被暂停；应用容器持有必要长期订阅。页面销毁只释放该页面读取层和临时任务；后台仍接收运行结果和待审批，回前台后校准。作用域切换显式 bump generation，清空旧身份投影，不能重建另一个仍活跃的连接。
4. 根容器关闭通用 provider 自动重试（`retry: (_, __) => null`）。读取或同步失败后，由用户点击重试。副作用操作绝不能置于 build 或通用 retry；命令状态由 §5 tracker 管理。`ref.onDispose` 只做资源清理；异步完成前检查 `ref.mounted`、scope 与 operation generation，服务回调不得向已释放 Notifier 发布。
5. [Family 与 autoDispose](https://riverpod.dev/docs/concepts2/family) 负责派生订阅隔离；[自动释放](https://riverpod.dev/docs/concepts2/auto_dispose) 不是业务缓存策略，更不保证依赖重算时保留状态。RunKey 必须包含授权数据集 scope + runId，值相等稳定。active/waiting/current 的业务缓存由 coordinator pin，非活跃投影进入 LRU；family dispose 不丢 cursor 或 pending。重新计算 Provider 不能重新创建 socket 或重发命令。

### 3.4 数据流与 Riverpod 接口契约

选择**规范化单写者 Notifier + 每 run 只读派生 family**，而不是每个 RunNotifier 独自监听 socket，也不是把 RunViewModel 换名字搬到 Notifier。内部 accumulator 仅维护增量工作数据；可见 confirmed/pending/sync 状态统一在不可变快照中原子发布。列表索引、approval count、每 run summary/timeline 等可单独复用旧引用；每批仅更换改变的 slice 与必要的 map 索引（避免按每事件复制历史 Map/List），多 run 大索引必要时做结构共享。一个事件影响 run 与 approval 时一次提交，避免多个通知来源引起瞬时不一致。低频 catalog/设备/主题独立 Notifier。

以下为**拟实现的 API 示意**（类型和方法待实现/编译，不是现有代码）。先将 RunRepository 的 client 参数改为 AgentTransport 接口，AgentClient 实现该接口；接口只暴露当前 feature 必须的方法/事件。

```dart
@Riverpod(keepAlive: true)
AgentTransport agentTransport(Ref ref) =>
    throw StateError('AgentTransport must be injected at bootstrap');

@Riverpod(keepAlive: true)
RunRepository runRepository(Ref ref) =>
    RunRepository(client: ref.watch(agentTransportProvider));

@Riverpod(keepAlive: true)
class RunProjection extends _$RunProjection {
  @override
  RunsSnapshot build() => RunsSnapshot.empty();
}

@riverpod
TimelineSnapshot? runTimeline(Ref ref, RunKey key) =>
    ref.watch(runProjectionProvider.select((s) => s.byKey[key]?.timeline));

@riverpod
RunSummary? runSummary(Ref ref, RunKey key) =>
    ref.watch(runProjectionProvider.select((s) => s.byKey[key]?.effectiveSummary));

@riverpod
int pendingApprovalCount(Ref ref) =>
    ref.watch(runProjectionProvider.select((s) => s.approvalCount));
```

RunProjectionNotifier 的 build 返回初始空快照、构造/注册唯一 Coordinator 和清理；由 bootstrap 显式调用 start，Coordinator 接收/归约事务并投递可见 patch，Notifier 同一发布点合并 state。命令方法（submit/retry/pause/resume/resolveApproval/delete）进入统一 tracker，再由 Repository 发出。接收事件从来不自动执行用户命令。根生命周期独立于页面，不因每次 select run 重新创建 run store。

Frame batching：Coordinator 对每条真实事件立即验证/归约、推进内部 cursor；按 dirty run/条目聚合 snapshot，帧触发后一次 state 更新，关键状态可提前 flush。若尚未 flush 就发生终态、审批、切换 scope，先处理当前事务并执行必要 flush/清理。未发布增量不允许丢失；测试允许替换 frame scheduler。所有 UI family 消费已发布的同一快照；缓存驱逐要同步清理索引和 cursor，不能在 provider dispose 中跨 provider 写状态。

参考：[Riverpod providers](https://riverpod.dev/docs/concepts2/providers)、[Provider overrides](https://riverpod.dev/docs/concepts2/overrides)、[ChangeNotifier 迁移](https://riverpod.dev/docs/migration/from_change_notifier)。


## 4. P0：事件一致性与协议升级

### 4.1 核心不变量

1. 在同一个已授权 Runtime/数据集内，事件键为 (run_id, seq)，seq 从 1 开始，持久化流单调且连续；event_id 唯一。多轮共享 thread_id，每轮使用新的 run_id，首个事件序号为 1。
2. seq=0 的 management response、客户端乐观状态，以及不持久化的控制消息，不能污染游标。现有插件临时任务流使用自身 task_id/seq，不纳入聊天 Replay。
3. 对真实事件只归约连续前缀。重复的 eventId 或相同 seq/相同 eventId 忽略；同 seq 不同 ID 或同 ID 不同 seq 视为协议异常，记录诊断并重新同步，禁止悄悄覆盖。
4. 只有明确的 Replay 完成边界且前缀连续，才认为历史已加载；不能用列表非空、timeout 或看到 run.completed 代替。
5. 断线、切换 endpoint/配对设备/身份、删除会话后到达的旧数据，必须基于 scope + generation + commandId 失效。重连同源可补拉；切换数据源须清空或隔离缓存。
6. EventBus 在 SQLite 写事务内分配持久化事件序号，提交后通知订阅者。`persist: false` 的临时事件不占用持久化序号。

### 4.2 Replay V2 逻辑契约

Runtime 和 Flutter 只使用 Replay V2。历史消息按 `thread_id` 翻页，断线后按每个 Run 的连续序号补拉。

建议请求（现有 command envelope 沿用）：

```json
{
  "type": "events.replay",
  "command_id": "cmd_replay_01",
  "payload": {
    "run_id": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
    "from_seq": 102,
    "limit": 500,
    "through_seq": null,
    "replay_version": 2
  }
}
```

- from_seq 为**含起点**（兼容现有 gte 查询）；选定游标 lastContiguousSeq 后请求 lastContiguousSeq + 1。
- 服务端在同一读快照确定 high_watermark（该 run 已提交的最高序号），首段将 through_seq 绑定至该值；后续分页固定该上限，避免无限追赶实时尾部。
- 每页返回已按 seq 排序的真实事件，完整原始 envelope 保留 event_id/seq/created_at，传输元数据可附 command_id、is_replay。每页新增 seq=0 的管理回执，例如 events.replay_response：
```json
{
  "type": "events.replay_response",
  "seq": 0,
  "payload": {
    "command_id": "cmd_replay_01",
    "run_id": "0a5f6fe6-612a-4182-bc1f-13df86a1a97f",
    "from_seq": 102,
    "high_watermark": 150,
    "last_returned_seq": 150,
    "next_from_seq": 151,
    "has_more": false,
    "ok": true
  }
}
```
- 对空记录也返回确认；不存在/无权限/被删除返回明确错误，不当作空的成功历史；限制 limit，校验 from_seq / through_seq。
- 新事件类型同步更新 `core/zora_agent/src/events/protocol.ts`、Flutter 的管理响应解析、`docs/event-protocol.md` 与其他共享协议消费者。沿用现有授权边界，禁止因 Replay/多端适配而放宽身份校验。
- 推荐先做分页 + 完成回执；历史存储不连续则返回可诊断的 HISTORY_GAP。未设计快照格式前不可直接跳过缺口。高水位之外的 live 事件可以缓冲，不阻塞接收。

### 4.3 Coordinator 状态机

```mermaid
stateDiagram-v2
    [*] --> Unloaded
    Unloaded --> Replaying: select / live-before-history
    Replaying --> Ready: confirmed watermark + contiguous prefix
    Replaying --> Stale: disconnected / timeout / gap
    Ready --> Replaying: seq gap / reconnect
    Ready --> Stale: disconnect
    Stale --> Replaying: reconnect / retry
    Replaying --> Error: forbidden / irreparable history
    Error --> Replaying: explicit retry
```

每个 run 的 SyncState 至少包括 scopeKey、lastContiguousSeq、historyLoaded、phase、replayGeneration、highWatermark、inFlightCommandId、pendingBySeq（有界）、lastError；初始游标为 0。连接态单独暴露，可显示“离线/同步中”，继续保留最后已确认内容，避免清空 UI 闪烁。

归并算法（伪代码）：

```text
onRunEvent(e, scope, generation):
  verify current scope and generation
  if e.seq == 0: route control separately; return
  if known identity: verify consistent; return
  if e.seq <= cursor: verify known seq if available; return
  if e.seq > cursor + 1:
      buffer e (bounded); requestReplayOnce(cursor + 1); return
  apply e atomically to projection; cursor++
  drain contiguous buffered events; publish affected selectors

onReplayResponse(response):
  validate commandId, runId, scope, generation and expected range
  if not ok: mark stale/error; preserve confirmed prefix
  if hasMore: request next page using fixed watermark
  else if cursor >= watermark and no unresolved gap through watermark:
      historyLoaded = true; drain live; Ready
  else: preserve the cursor and wait for an explicit retry
```

用户点击「重新连接」并成功建连后，已知活跃 Run 从最后连续接收的 `seq + 1` 开始回放。每个 Run 同时只发起一次回放，按回执继续分页。同源重连后，客户端根据 `thread.list` 确认已打开的会话仍存在，再为每个会话请求不带 `before_id` 的 `thread.messages`。新页通过校验后，客户端用它整体替换原历史列表和翻页游标。用户点击「加载更早的消息」时，才以新游标向前翻页。消息分页与 Run 事件回放各自维护游标。历史加载或回放失败后，用户点击「重试同步」才会再次请求。

### 4.4 示例：重连时补齐且不重复

```mermaid
sequenceDiagram
    participant C as Client Coordinator
    participant R as Runtime
    Note over C: cursor=101
    R-->>C: live seq=104
    Note over C: buffer 104, do not apply
    C->>R: replay from 102 (command A)
    R-->>C: replay 102
    R-->>C: replay 103
    R-->>C: replay 104
    R-->>C: response watermark=104, has_more=false
    Note over C: apply 102,103,104 once; cursor=104
    R-->>C: live 105 terminal
    Note over C: render full text and terminal
```

另一个必要场景：重连后没有 live（断开期间 Runtime 已完成），仍须主动请求 102..高水位；只检测收到下一条的 gap 会永久漏掉最后一段。首次打开时若已收到 live 40，也不能跳过 1..39。

## 5. P0：统一状态来源与命令回执

### 5.1 强类型先于 UI 拆分

在 wire adapter 做 JSON 校验/兼容转换（如 isActive 的 int/bool），在领域层引入 RunSummary、ApprovalSummary、ModelConfig、RunStatus、RunKey、ConnectionState、RunSyncState。RunStatus 枚举以 Runtime state.ts 与实际数据库状态为准，保留 unknown 解析分支，不能强行把未知状态映射成 completed。

单一规范化实体：
```text
RunProjection {
  RunSummary confirmedSummary
  RunSyncState sync
  TimelineProjection timeline
  PendingRunOperation? pending
}
effectiveStatus = resolve(confirmedSummary, pending, sync)
```

- run list、详情标题、暂停/继续、重试资格从同一个 effectiveStatus selector 读取；isTerminal 是衍生值，不再是可独立写入字段。
- 本地发送失败只意味着 command failed，并不意味着 Runtime run.failed；对既有 run 保留最后 Runtime 状态，独立呈现可重试的用户消息/失败提示；新 run 未确认只显示本地待发送/失败实体。确认接收但执行失败时才用 Runtime 的终态。
- list_response 是摘要快照，不是无条件覆盖。需有 request generation 或每 run revision / last_event_seq（Runtime 拟提供），旧快照不得逆转更高 seq 的状态；新摘要可提示 Timeline 待补拉但不可凭空填正文。删除后使用 tombstone 忽略滞后 response/replay；重连时通过已授权快照校准。
- list/approval 现有全量刷新先保留作为校准，之后再做合并/增量；不能单靠客户端猜测缺失审批。

### 5.2 Command lifecycle

```text
idle -> submitting -> awaitingAck -> accepted -> confirmedByEvent
                     |              |
                     +-> rejected   +-> unknown (timeout/disconnect)
```

为 create/retry/pause/resume/delete/model change 等操作生成稳定 operationId / commandId，上传与本地 pending 关联。Runtime 返回 ack 或 error，真实 user message / run event 带可关联的 commandId 或 client_turn_id；远程已签名 envelope 内保留同一标识，不绕开签名。

目前 sendCommand 返回 bool，并且远程发送会生成内部 commandId。既有的 false 意味本地未送达；true 不意味着 Runtime 已接收。将 run 命令的返回值改成明确 transport outcome；`AgentClient._handleMessage` 将结构化 error 路由至 command tracker（不进入 Timeline reducer）。类型未支持、断开、超时、拒绝分别处理；不能自动重试可能已执行的命令。用户点击消息的「重试」后才创建新一轮执行。

乐观消息作为独立 overlay，而不是伪 seq=0 Runtime 事件插入真历史；匹配确认后原子替换本地占位并保留稳定 UI key。历史 user replay 不能清除独立 pending；操作失败仅更新该操作，晚到/重复 ack 不能影响后续 turn。删除可先保留 tombstone/pendingDelete，确认后释放，明确拒绝则恢复；超时先校准。

## 6. P1：流式性能与状态拆分

### 6.1 事件存储与增量投影

当前复制 N 次历史列表，累计复制 N(N-1)/2 个历史元素；5,000 事件约 12,497,500 次，10,000 事件约 49,995,000 次。其算法风险已核对；实际耗时、分配和掉帧待基准采集。

建议：
- 私有 append-only event buffer（或分段只读 buffer）+ seq/eventId 索引。禁止向 Widget 暴露可变 List/Map 引用；raw debug export 按需生成不可变快照，不在每个 delta 时复制全部事件。
- Message/Reasoning/Tool 以 ID 定位；按批聚合 delta 写入 StringBuffer/分段文本，画面刷新时 materialize 必要内容，完成后冻结。避免逐 token 重复 join 全文。
- Domain Reducer 继续作为业务唯一归约入口，分离纯状态更新规则和拥有 buffer 的 accumulator；为 batch 提供等价归约测试。变更以 dirty keys 输出，不产生不相关 Map 的拷贝。
- TimelineProjection 以稳定 turn/message/toolCall ID 构造条目；保留完成轮次不可变 projection，只重算 active turn/受影响条目，历史补偿可重建受影响 suffix。首次加载一次性 build；不得把 full scan 转移到每帧其他组件。
- 迁移期 `buildTimelineItems` 作为行为 oracle，测试同一事件流得到等价可见条目；生产不要同时运行两套昂贵投影。消息、推理、工具/审批、图片和附件、A2UI 均保留。
- 批处理按渲染帧发布（典型 60Hz 一帧约 16.7ms，120Hz 更短，以实际 vsync 为准）；事件接收/归约和 UI 刷新分离。生命周期/审批等低频关键状态及时可见，不能因节流丢失 event。终态、切换 run、后台恢复、dispose 必须处理未 flush batch。
- Scroll 维持 stable key 与用户阅读锚点：只有用户在底部时跟随流式输出；阅读历史时保持当前可见 item 和 offset。回放与实时来源分别保留，历史条目不重新触发入场动画/自动切换媒体或重复 terminal 回调。

目标是使事件处理随新事件及实际受影响数据增长，避免历史列表累计 O(N²)；长活动 Markdown 自身解析/布局仍可能昂贵，需单独 profile，不能承诺总耗时严格 O(N)。

### 6.2 精确订阅

| 消费者 | 订阅项 | 不应受影响 |
|---|---|---|
| TopHeader | approvalCount | 普通消息 delta |
| ThreadListSidebar | 有序 Thread 列表或变更行 | 其他 Timeline 内容 |
| RunDetailPane | selected run 的标题/status | 其他 run 的 delta |
| RunTimeline(threadId) | 该会话的 timeline revision / item selector | 模型列表与其他会话 |
| Composer | model catalog + 当前 run 操作状态 | 历史 replay 的普通文本 |
| RightSidebar | 当前 run 的 relevant event / panel state | 历史回放造成重复媒体跳转 |

使用 ConsumerWidget / ConsumerStatefulWidget、Provider.family 和 select 替换整个 RunViewModel 的 ListenableBuilder。Shell 不 watch runProjectionProvider 全量对象；Header watch pendingApprovalCountProvider，RunList 先 watch 稳定的有序 RunKey 列表，行内 watch runSummaryProvider(key)，Timeline 按 runKey 和 item key 订阅。Composer watch 独立模型目录与当前 run 操作状态；点击用 ref.read 调 action。ref.listen 仅针对 selected run 或 live-only UI effect，带 effectId 去重；回放不触发 side effect。迁移期旧 Widget 若依赖 ViewModel Facade，仅桥接相同 projection 的只读快照及方法，不能保留独立 reducer 或全局广播。

### 6.3 共享模型目录和主题

ModelCatalogNotifier 唯一维护 ModelConfig 列表、加载/错误状态，通过 chatModelsProvider / imageModelsProvider / activeModelProvider 派生；支持 active flag 和选中模型失效后的明确回退。Settings 的模型增删、测试分别落到 ModelCatalogNotifier 的命令入口与 ModelProbeNotifier / Repository，安全设置独立 SecurityNotifier；成功后通过统一 Catalog 同步，失败/拒绝保留最后确认值。API key 不进入 UI 通用调试导出或共享目录。

主题状态由 [ThemeSettingsNotifier](../apps/zora_flutter/lib/app/theme_provider.dart) 统一发布。应用在首帧前恢复 `theme_mode`、`use_material_you` 和 `user_image_path`。图片路径与浅色、深色配色同时生效。图片失效时保留已有偏好并回退到系统或默认配色。新选择、清除图片、关闭动态配色或容器销毁都会使未完成的旧取色请求失效。设置页和顶栏分别订阅需要的字段。

## 7. P2：有界缓存与生命周期

- 当前/运行中/等待审批：由应用级 Coordinator/cache pin 必要投影、pending 与 cursor，而非依靠 family 是否有消费者；后台与多 run 正确性优先。
- 最近完成 run：LRU + 按总事件数/估算字节数双重预算。初始实验可采用 8 个完成会话或 20,000 个缓存事件的软预算，再用 profile 校准，非产品承诺。
- 冷会话：仅 RunSummary、访问时间；清除 raw events、seenEventIds、冻结投影、附件临时缓存（不删除服务端持久化文件）。重开必须从 Replay/有效快照恢复，不能保留 cursor 却丢失其对应状态。
- 删除/清空历史/切换设备：取消待处理 replay，清理 session scoped pending、buffer、selector subscriptions；禁止晚到事件复活已删除实体。
- 运行中单 run 超大仍会增长；分段 raw event、磁盘/Runtime 分页加载和历史窗口属于后续优化，而不是静默丢弃。资源紧张时先释放非活跃缓存，保持审批与执行状态可见。


## 8. 代码组织与迁移落点

以下路径为建议（新增文件为设计名；仓库原路径保留）。按 Feature-first 组织，Provider 放在同领域，避免所有 providers 塞进一个全局文件。

```text
apps/zora_flutter/
  pubspec.yaml / pubspec.lock       # 新增 flutter_riverpod，锁定经解析的 3.x
  lib/
    main.dart                        # bootstrap + 根 scope；移除主题全局 notifier
    app/
      app_bootstrap.dart             # prefs / sidecar / restore / start / dispose
      dependencies.dart              # transport/repo/clock/scheduler providers
      connection_provider.dart       # Notifier，连接/已授权 scope
      theme_provider.dart            # ThemeSettings + Notifier
    agent_client/
      agent_client.dart              # 显式 transport DI、typed command/replay/error adapter
      models.dart                    # wire envelope
      event_reducer.dart             # 纯 Dart 领域归约规则
      replay_protocol.dart           # 请求/回执、能力和校验
    features/runs/
      run_repository.dart            # 只做数据访问；注入 client
      run_view_model.dart            # 旧：短期只读桥，最终删除
      domain/
        run_models.dart              # RunKey/RunSummary/RunStatus
        timeline_models.dart         # 领域 / snapshot 类型
      state/
        run_event_coordinator.dart   # 纯 Dart，唯一事件入口
        run_sync_state.dart
        run_projection_notifier.dart # 唯一 confirmed/pending 快照发布
        run_providers.dart           # family / select，read-only
        pending_run_operations.dart
        timeline_accumulator.dart
        timeline_projection.dart
        timeline_cache.dart
        run_action_service.dart
      widgets/                       # Consumer 局部订阅
    features/models/
      model_catalog_notifier.dart    # Settings/Composer 共享
      model_providers.dart
      model_config.dart
    features/settings/
      settings_repository.dart       # 注入 client，移除单例直取
      state/model_probe_notifier.dart
      state/security_notifier.dart
      settings_view_model.dart       # 旧：逐项迁移后删除
    features/devices/
      devices_repository.dart
      state/device_notifier.dart
      devices_view_model.dart        # 旧：删除，配对仍在 repo
    features/skills/
      skills_repository.dart
      state/skill_catalog_notifier.dart
      state/skill_detail_provider.dart
      skills_view_model.dart         # 旧：删除，共享 catalog + 派生筛选
    features/approvals/
      approvals_sheet.dart           # 从 run projection 读，action 写统一 tracker
    ui/
      app_shell.dart                 # ConsumerState，布局/导航
      workspace_provider.dart        # selection/workspace
      right_sidebar_provider.dart    # 面板状态，live-only event selectors
      compact_chrome.dart
    workspace_host/
      plugin_repository.dart        # 注入共享 transport；独立插件流契约
core/zora_agent/src/
  events/protocol.ts
  agent/events.ts
  database/repository.ts
  database/schema.ts
  index.ts
docs/
  event-protocol.md
  flutter-architecture-rules.md      # §7 明确 Riverpod 唯一框架、纯 reducer、DI
  state-management-refactor.md
```

### 8.1 现有类到目标状态的迁移映射

| 当前具体位置 | 目标 | 迁移注意 |
|---|---|---|
| `lib/main.dart` 五个主题 ValueNotifier / `ui/widgets/top_header.dart` | ThemeSettingsNotifier + selector | 复用现有 theme prefs 键；保留本机动态配色 |
| `ui/app_shell.dart` _runVm / selection listener | app bootstrap + workspaceProvider + ref.listen | 移除 Shell 对 run 生命周期的所有权；Settings/Skills 打开关闭行为不变 |
| `features/runs/run_view_model.dart` 879 行 | Coordinator + RunProjectionNotifier + runActionService | 不是直接改继承；先抽离纯规则、命令和快照发布；每次只有一条事件消费链 |
| `features/runs/widgets/run_timeline.dart` / timeline_builder.dart | timelineProvider family + item selector/accumulator | 保留滚动、图片、A2UI、重试和 stable key |
| `features/runs/widgets/run_composer.dart` | Catalog + pending selectors；保留 text/controller | 复用 Skills 数据，保留草稿、附件、privacyMode、模型和 Skill 选择 |
| `features/approvals/approvals_sheet.dart` | approvals read-only provider / runProjection action | 审批不是页面私有状态，后台仍同步，操作拒绝不乐观放行 |
| `features/settings/settings_view_model.dart` | Catalog + ModelProbe + Security + Connection providers | 保留 probe ID、参数校验/提交、kill switch、审计导出；不把密钥写入 ProviderObserver |
| `features/devices/devices_view_model.dart` | DeviceNotifier / ConnectionNotifier | 配对 token、签名/加密不改安全边界；异步切换 endpoint 后 scope 清理 |
| `features/skills/skills_view_model.dart`（SkillsPage / Composer） | SkillCatalogNotifier + SkillDetail family + 局部 filter | 同一目录请求单飞；详情按 ID/revision，过期响应不覆盖；保留 summaryOnly 行为、远程管理约束 |
| `ui/right_sidebar_controller.dart` | Workspace/rightSidebar Notifier + live effect listener | 面板扩展仍由 Widget 注入，保持 pin/自动收起和媒体打开语义 |
| `ui/widgets/connection_status_label.dart` | connectionProvider | 去除直接 AgentClient getter 与 stream 监听 |
| `workspace_host/plugin_repository.dart` / translation page | 共享 transport DI，独立 plugin task selector | 不将 plugin task_id/seq 纳入 Runs Replay；不重写 WebView 生命周期 |

所有增加的 Provider 均有明确所有者。页面级表单、AnimationController、ScrollController、TextEditingController、图片矩阵 ValueNotifier 等原生 Flutter 局部状态不需要迁移。现有 `TimelineUserMessage` 参与重试，提取后保留用户消息、附件、privacyMode、skillSelection、directImage、remote 标识。

### 8.2 Widget 改造样例

```dart
// 仅展示边界，具体组件构造函数在迁移时对齐。
class RunTimelineHost extends ConsumerWidget {
  const RunTimelineHost({super.key, required this.runKey});
  final RunKey runKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(runTimelineProvider(runKey));
    if (snapshot == null) return const SizedBox.shrink();
    return TimelineContent(snapshot: snapshot);
  }
}
```

`RunTimeline` 原有 scroll state 仍用 ConsumerStatefulWidget，不从 provider 读取 ScrollController；用户发送/审批按钮只通过 `ref.read(runProjectionProvider.notifier)` 调命令方法。选中会话通过 workspace notifier 的显式 selectRun 动作请求历史，UI build 只是读取。需要自动启动只读加载时，根协调器管理请求单飞。



## 9. 实施路线与可独立合并的任务

| 阶段 | 主要改动 | 退出条件 |
|---|---|---|
| R0 基准/依赖 | 事件 fixture、性能基线、SDK/lockfile 解析；引入 Riverpod 根容器和 DI；保持现有行为 | 测试通过（现有失败单独记录）；root scope、composition/overrides 可测；没有新增 socket |
| R1 低风险 Riverpod 试点 & Runtime 契约 | ThemeSettings、连接读状态先迁移；统一 Thread、Run、持久化序号与 V2 回执 | 主题持久化语义一致；客户端与 Runtime 契约测试通过 |
| R2 Run core | 抽离 Coordinator/纯 reducer、scope、cursor、缓冲与历史状态；建立 RunProjectionNotifier，现有页面只读桥接 | 每条 Run 事件仅归约一次；重连、首次加载、空历史和 tail recovery 成立 |
| R3 Single source + UI | 命令 tracker/pending、RunList/Header/Detail/Composer/Approvals/Compact Chrome 逐块 Consumer 化；workspace selection | 状态一致；拒绝、超时、旧回执不串；不再由 Shell 创建/dispose RunViewModel |
| R4 性能与生命周期 | accumulator、增量 timeline、family/select、frame batching、cache pin/LRU | 对照测试、滚动和 profile 门槛；后台仍收事件，离屏不影响审批 |
| R5 其余领域迁移 | ModelCatalog/Settings/Device/Security/Skills/RightSidebar 等 Notifiers；Repository 统一注入、清除直接单例访问 | Settings/Composer 共用目录；配对隔离；功能保持；无旧 feature ViewModel 写者 |
| R6 收尾/发布 | 删除旧 ChangeNotifier/ValueNotifier bridge、兼容 UI 入口；文档、lint、最终回归、平台测试 | 所有应用/feature 共享状态使用 Riverpod；只有局部原生控制器例外；旧生产订阅路径为 0 |

依赖：R0 → R1（Theme/connection 与 Runtime 契约为分开的 PR）→ R2 → R3 → R4；R5 可分小 PR 提前完成低耦合领域；模型/Skill 目录共用须先保证两端不重复订阅。每阶段可独立回滚，禁止 big bang。兼容层不运行第二条 reducer：R2 切换权威前由旧 ViewModel 单写，新层仅作只读桥；切换后停止旧订阅，旧组件由新快照适配。若需要切回旧版本，重新构建目标 scope 并 Replay，而不是混合两套 state。

**首批可实施 PR：R0**（依赖锁定 + ProviderScope/DI + fake transport test + 事件 fixture）；第二批以主题为迁移试点（不改变业务协议），并独立增加 Replay V2 的最小纵向切片。先保证框架落地和 P0 正确性，再按运行链路迁移；禁止一个 PR 改所有 ViewModel。


### R0 验证记录（2026-12-24）

- 根容器通过独立 transport、Repository、RunBinding 单写者接入；在 connect 前预启动 Runs 订阅，退出时先释放容器再关闭 transport。原 EventReducer、业务行为和 Runtime 协议未改变。英文接口契约、Provider 生命周期及项目 Skill 位于 `.agents/skills/zora-code-style/SKILL.md`。
- Flutter 3.50.4 / Dart 3.14.4：依赖解析和 Riverpod 代码生成通过，锁定 flutter_riverpod 3.5.0、riverpod_annotation 4.0.8、riverpod_generator 4.0.10、build_runner 2.17.2；启用 riverpod_lint 3.2.0。
- 云端 Linux 全量 Flutter 单元与 Widget 测试：182 通过、1 平台相关用例跳过、0 失败。新增首事件、容器隔离、启动失败清理、根生命周期及命令参数转发测试。尚未验证 macOS/Windows/移动端 Native 集成和 profile 性能。

### R1.2 连接状态

桌面顶栏、紧凑顶栏和设置页共享 [connectionProvider](../apps/zora_flutter/lib/app/connection_provider.dart)。它从应用注入的传输层读取当前地址与连接阶段，首次读取时订阅状态变化，随容器释放。它不创建 WebSocket，也不订阅业务事件。启动或应用新地址时尝试连接一次。握手失败或连接断开后显示「未连接」，等待用户点击「重新连接」。新对话在连接成功后可发送首条消息。已有会话须等历史页面加载和事件回放完成，且没有活跃 Run，才能发送或重试消息。

设置页保留未提交的地址草稿。应用地址后，保存成功只会触发连接尝试。重连后的模型列表由 Runs 协调器请求一次，安全页打开时额外刷新安全状态。旧布尔流继续服务 Runs、Skills 和插件，事件归约和 Runtime 协议保持不变。

### R1.3 Thread、单轮执行与 Replay V2

Flutter 用 `selectedThreadId` 选择会话并拉取历史。每次发送创建独立 Run，`activeRunId` 仅对应当前活跃执行。停止和恢复按 Run 寻址，审批还需匹配工具调用。消息按 `message_id` 汇合，事件按 `event_id` 去重。

- [会话表](../core/zora_agent/src/database/db.ts) 使用外键级联删除。`uq_event_log_run_seq(run_id, seq)` 在每个 Run 内约束序号唯一。
- `EventBus.publish` 在 SQLite 写事务中按 `MAX(seq) + 1` 分配序号，原子提交 `transition.persist()`、`event_log` 与 `audit_events`，提交后通知订阅者。`persist: false` 和 `run.create` 失败回执使用 `seq = 0`。
- 新增能力协商（`system.capabilities` 建连推送与查询、`/health`、`device.paired`、`device.hello_ok`）与 Replay V2 分页回放（[replay.ts](../core/zora_agent/src/events/replay.ts)）：固定 `through_seq` 高水位快照、前缀连续性校验、`events.replay_response` 显式回执与 `INVALID_INPUT` / `UNSUPPORTED_REPLAY_VERSION` / `FORBIDDEN` / `RUN_NOT_FOUND` / `CURSOR_AHEAD` / `HISTORY_GAP` / `INTERNAL_ERROR` 错误码。

### R2 Runs 事件协调与快照（2026-12-25）

- [AppBootstrap](../apps/zora_flutter/lib/app/app_bootstrap.dart) 在连接前启动 [RunProjection](../apps/zora_flutter/lib/features/runs/state/run_projection.dart)。它在根容器中持有唯一的 [RunEventCoordinator](../apps/zora_flutter/lib/features/runs/state/run_event_coordinator.dart)，把每次连续归约后的工作区、会话时间线和同步状态合并为不可变的 `RunsSnapshot`。旧 `RunViewModel` 仅读取快照、转发命令和通知现有 Widget。
- [threadTimelineProvider](../apps/zora_flutter/lib/features/runs/run_providers.dart) 按 `(scope, threadId)` 读取时间线。释放读者不影响后台事件、审批和游标。切换地址、身份或配对后清空原作用域，已认证的连接在解除配对时关闭，等待手动重连。
- 同源重连从已知活跃 Run 的第一个缺失序号补齐，即使没有后续实时事件。每个 Run 同时最多一页回放。只有命令、范围、分页水位和本地连续前缀均通过校验才确认该页。历史页与回放页分别关联请求，单页超时 30 秒。单 Run 最多暂存 1,000 条乱序事件。发生冲突、溢出或读取失败后保留已归约前缀，等待用户重试同步，禁止重发输入。
- [协调器测试](../apps/zora_flutter/test/features/runs/run_event_coordinator_test.dart)、[投影测试](../apps/zora_flutter/test/features/runs/run_projection_provider_test.dart) 和 [本地 WebSocket 断线测试](../apps/zora_flutter/test/features/runs/run_reconnect_test.dart) 覆盖乱序、空回放、离线终态、迟到回执、切换作用域、读者释放与请求超时。WebSocket 测试使用模拟服务端。
- 本次 Flutter 全量回归通过 257 项，代码生成成功。`dart analyze` 无错误或警告，保留 105 条 info。尚未验证真实 Bun 双端联调、各平台原生构建和 profile 性能。
- 本阶段的乱序上限仅约束缺口等待队列。历史复制、帧级发布和完成会话缓存预算留给 R4。

### R3 命令确认与工作区订阅（2026-12-25）

- [RunCommands](../apps/zora_flutter/lib/features/runs/state/run_commands.dart) 在发出写命令前分配唯一 ID。[RunOperationTracker](../apps/zora_flutter/lib/features/runs/state/run_operation_tracker.dart) 跟踪本地派发、等待回执、受理、确认、拒绝和结果未知。配对创建保留签名内外一致的 ID。[命令回执协议](event-protocol.md#71-命令回执与状态确认) 允许业务事件先到。超过 30 秒未确认、断线或收到 `COMMAND_OUTCOME_UNKNOWN` 时只做读取校准。只有用户再次操作才会创建新的写请求。
- 发送中的用户消息独立于 Runtime 事件和历史正文。确认前后按本轮 `run_id` 保持气泡标识稳定。发送失败保留上一轮的真实状态，用户可在失败提示旁重试。启动后立即停止导致用户正文事件缺失时，客户端重新读取已保存的消息。重连时单独核对本机待确认的执行和服务端当前执行。即使最新轮次未变，重连后也会重新读取已打开会话的最新消息页。
- 会话摘要按 `latest_run_seq` 和 `latest_event_seq` 比较版本。暂停、恢复、切换模型等命令记录发出时已知的事件序号，旧回放不能确认新请求。审批面板和时间线按同一个审批 ID 禁止重复提交，已解决或过期的审批不会被旧列表恢复。
- [工作区选择器](../apps/zora_flutter/lib/features/runs/workspace_providers.dart) 和按会话读取的时间线驱动桌面与紧凑布局。Shell 借用根容器的命令适配器。会话选择、草稿模型和数据源代次在同一投影中，选择文件、粘贴或校验技能的异步结果须匹配原会话与代次。收到 `THREAD_DELETED` 后，客户端清除原会话的待处理命令和回放游标。
- [RunDrafts](../apps/zora_flutter/lib/features/runs/state/run_drafts.dart) 在应用的 Riverpod 容器中按会话 ID 保存未发送文字和选区，`null` 对应首页。打开设置或技能页后仍可恢复草稿。当前会话被删除时，未发送的文字转到首页。多次恢复时先显示最近一份，发送后再点「新对话」可取回上一份。后台任务不会接管正在编辑的草稿。草稿只存在内存中，切换数据源或身份后清空。
- 设备页从客户端读取当前配对凭据，连接状态另行显示。解除配对会关闭已认证的连接，用户在设备页手动重连后可以重新输入配对码。连接或身份变化后不会自动转发原先的配对码。
- [命令测试](../apps/zora_flutter/test/features/runs/pending_run_operations_test.dart) 和 [布局测试](../apps/zora_flutter/test/ui/workspace_rebuild_test.dart) 覆盖命令乱序、连续相同输入、双击重试、审批、断线和后台输出。安装 Bun 及 Runtime 依赖后，在 `apps/zora_flutter` 运行 `flutter test --no-pub tool/run_commands_smoke_test.dart`，可用独立的本地 Runtime 和模拟模型验证两轮发送、拒绝、删除以及删除后迟到的发送请求。该测试使用临时用户目录和回环端口，独立于 Flutter 常规套件。
- R3 保留 `RunViewModel` 兼容接口和现有传输层的布尔派发结果。客户端在命令层区分派发和执行。运行中消息的增量计算、缓存回收、实机性能测试与其他领域迁移仍按 R4–R6 计划推进。

### R4–R6 实施与验证（2026-12-26）

- R4 按运行追加事件，使用事件 ID 索引、不可变前缀和文本缓冲区。时间线和追踪面板复用未变化的轮次。普通增量按帧发布，生命周期、用户输入确认、审批和缺口状态立即发布。重连时重新拉取并替换最近消息页，仅主动加载更早的消息时向上插入并保留滚动锚点。
- 当前、活跃、有待确认操作、待审批及同步中的会话保持驻留。其余会话按最近访问顺序淘汰，软上限为 8 个会话、20,000 条事件或估算 16 MiB。淘汰时同时释放事件与游标，保留侧栏摘要。100 个已完成会话的测试验证了驻留数量和冷启动补拉。
- R5 通过 `runtimeEventsProvider` 共享传输订阅。模型目录、配对身份、安全状态与技能目录分别管理。打开模型设置时复用在途请求。探测和保存按 `command_id` 关联，请先升级 Runtime。配对码随面板释放或到期清除，配对响应继续由应用级会话处理。侧栏只响应当前会话的实时生图事件。
- R6 删除应用级和功能级 ChangeNotifier 桥接。无状态的 `RunActions` 转发操作，仓库通过根容器注入。每个 WebView 单独释放插件网关。

[CPU 基准](../apps/zora_flutter/tool/timeline_projection_benchmark_test.dart) 每个会话包含 4 轮，每批 50 个事件。预热后测量 5 次，核对游标、展示条目摘要、终态及审批结果。该测试不包含组件布局、光栅化和网络耗时。

| Events per thread | One thread median / p95 (ms) | Three threads median / p95 (ms) |
| --- | --- | --- |
| 1,000 | 6.37 / 9.23 | 3.21 / 4.86 |
| 5,000 | 10.98 / 15.76 | 18.41 / 19.35 |
| 10,000 | 14.08 / 18.27 | 40.19 / 46.14 |
| 50,000 | 72.51 / 74.55 | 219.84 / 256.11 |

从 1 万增至 5 万事件，单会话和三会话并发的中位耗时分别为原来的 5.15 倍和 5.47 倍。另有[混合历史测试](../apps/zora_flutter/test/features/runs/timeline_projection_test.dart)覆盖部分回放中带推理、工具和活动卡片的历史页。同一轮 1,000 条事件分 40 批投影时，索引处理次数从 20,667 降至 1,004，逐批结果与完整投影一致。

[macOS Profile 对照](../tasks/plan.md#验证与回退)使用相同的模拟输入和 60 Hz 桌面窗口。R3 和本轮各采集 505 帧，均无超预算帧。当前 UI 和光栅化 P95 中位数为 5.359 ms 与 3.237 ms，R3 为 5.104 ms 与 3.171 ms。进程峰值 RSS 从 203.30 MiB 变为 215.45 MiB。该数据只描述本次模拟，未测量回收后的保留堆，也没有覆盖真实模型输出或移动端原生渲染。

本轮 Flutter 全量测试通过 359 项，Bun Runtime 通过 303 项，插件 SDK 通过 2 项。代码生成、真实 Bun 命令联调、macOS 调试构建、首帧主题恢复和桌面 Profile 通过。原生 WKWebView 翻译测试使用隔离数据库和模拟模型，确认一次调用且无聊天任务写入。静态分析无错误或警告，保留 92 条提示。尚未验证 Windows、Linux、Android 或 iOS 的原生构建。

## 10. 测试与验收

### 10.1 确定性测试矩阵

| ID | 场景/输入 | 必须断言 |
|---|---|---|
| SYNC-01 | seq 1,2,4,3,4（live+replay） | 依次归约 1..4；重复 4 无影响；请求范围正确 |
| SYNC-02 | 首次 live 40，已有历史 1..39 | 完整文本、工具和审批；historyLoaded 不提前 |
| SYNC-03 | 断线后 Runtime 完成且无后续 live | 主动 replay 尾部；列表和详情同时正确终态 |
| SYNC-04 | 空历史 / 不存在 / 无权限 / timeout | 仅空历史确认 Ready，其他明确 stale/error |
| SYNC-05 | 多页固定 watermark、页内交错 live、重复回执 | 无漏/重复；分页终止；请求 ID 不串 |
| SYNC-06 | 相同 seq 不同 ID；持久化失败；历史断层 | 诊断及有界恢复；不能声称完整 |
| SYNC-07 | endpoint/配对切换、删除时 late replay | 旧 scope/generation 不污染；删除不会复活 |
| CMD-01 | 本地发送 false / Runtime error / ack timeout | 三种结果不同；统一可见状态，不伪造运行失败 |
| CMD-02 | 两个相同文本的 turn；旧 user replay 与新 pending 交错 | 精确匹配 operationId；新 pending 不丢 |
| CMD-03 | 快速双击 retry；接受后断线；旧 ack 晚到 | 防重复执行；未知状态只校准不自动重发 |
| CMD-04 | run 终态后继续一轮；审批等待/拒绝/过期 | seq 连续，终态可重开；审批状态一致 |
| UI-01 | A/B 同时流式输出，查看 A，B 更新 | A Timeline/header 无无关通知；两 run 正确 |
| UI-02 | 用户阅读历史，live + replay + 终态 | stable item/offset、底部跟随语义、完成回调一次 |
| UI-03 | image、tool、reasoning、A2UI、附件、远程、Skill retry | 与基线投影行为一致，无功能丢失 |
| CACHE-01 | 大量历史切换；LRU 后重新打开；后台待审批 | 缓存有界、可恢复完整历史，未驱逐必要状态 |
| MODEL-01 | Settings 更新 active model，composer 即时读取 | 两处同一 Catalog；purpose/失效回退正确 |
| RP-01 | 独立 ProviderContainer + override fake transport，各创建两次 | 无真实 socket；各容器独立，资源只释放一次 |
| RP-02 | A/B 同时运行，A 页卸载、隐藏、切换 Settings；B 收 terminal/approval | 唯一 Coordinator 持续归约；回到页面立即读正确状态；无需重新执行任务 |
| RP-03 | family dispose 后重新打开完成 run，LRU 已逐出；active run 离屏 | 冷 run Replay cursor 重置；active/waiting 状态不丢；订阅数受控 |
| RP-04 | 旧连接 late async response，scope 切换、容器销毁 | 不污染新 provider；无 disposed ref/state 写入异常 |
| RP-05 | Runtime command rejected/timeout、provider build failure | 不自动发第二次命令；只允许明确的读重试 |
| RP-06 | 10k 条 B delta，A timeline、Header、ModelCatalog subscription 探针 | 无无关通知；同一帧普通 timeline 批量发布；最终摘要/文本一致 |
| RP-07 | 主题 restore、连续两次取色、设置/顶栏切换；技能 picker 和管理页 | 持久化键不变、旧取色不覆盖；单一 skill catalog；远程管理受限 |
| RP-08 | 旧 UI bridge 与 Consumer 并存，再移除 bridge | 单一订阅/单写者；一次事件确认和一次命令；移除后所有入口可用 |

测试入口：
- 新增 `apps/zora_flutter/test/app/app_bootstrap_test.dart`、`test/app/theme_provider_test.dart`、`test/features/runs/run_projection_provider_test.dart`、`test/features/models/model_catalog_provider_test.dart`、`test/features/skills/skill_catalog_provider_test.dart`。使用 [ProviderContainer 独立测试及 override](https://riverpod.dev/docs/concepts2/containers)，widget test 外层注入 ProviderScope；fake transport 提供订阅计数、事件/回执、断线和命令发送记录，fake scheduler 决定 flush 时机。断言 Provider 监听结果、真实渲染、销毁资源三条线而非仅查看 state。
- 新增 `apps/zora_flutter/test/features/runs/run_event_coordinator_test.dart`、`pending_run_operations_test.dart`、`timeline_accumulator_test.dart`、`timeline_cache_test.dart`。
- 复用现有 `test/features/runs/event_reducer_test.dart`、`run_view_model_test.dart`、`timeline_builder_test.dart`、`turn_retry_test.dart`、`run_timeline_scroll_test.dart`，以及 `test/agent_client/agent_client_connect_test.dart`、`test/features/settings/settings_view_model_test.dart`。
- 现有某些 run 测试用 seq=0 伪造事件；切换到严格同步前更新 fixture 为真实 seq>=1；管理响应和本地操作仍保持独立控制流。
- Runtime 新增 replay 契约、持久化失败、权限隔离、分页/空历史、拒绝旧协议测试；使用测试 SQLite，不触碰用户数据。
- 增加基于 fake WebSocket/fake repository 的端到端断线测试（收 1/2 → 断 → 3/4 → 重连 → 5），再做双端集成运行。有输入/输出/事件 ID/状态断言，不能只看绿色单测或日志。

建议运行命令（仓库已有 Makefile targets）：
```bash
make test-agent
make test-dart
bun scripts/test_translation.ts
cd apps/zora_flutter
flutter analyze
flutter test test/features/runs test/agent_client test/features/settings
flutter test tool/run_commands_smoke_test.dart
flutter test tool/timeline_projection_benchmark_test.dart
flutter drive --profile -d macos --driver=test_driver/integration_test.dart \
  --target=integration_test/stream_profile_test.dart \
  --dart-define=INTEGRATION_TEST_SHOULD_REPORT_RESULTS_TO_NATIVE=false
```
原方案的云端环境未检测到 Flutter CLI，云端验证需准备 Flutter SDK 与 Linux 桌面测试依赖。原生插件和移动设备行为需在对应平台验证。禁止使用用户本地 Mac 作为云端环境的 fallback。

### 10.2 性能基准（目标，不是已测结果）

建立固定 seeded fixture，1k/5k/10k/50k events，多轮长 Markdown、reasoning、tool delta、审批与图片结果，另设 3 个并发 run。固定设备、build mode（profile）、窗口、主题、模型主动输出速度与数据集；每组预热后至少 5 次，记录 median/p95、Flutter frame timings、分配/峰值和保留内存、重建计数。使用相同语义输出 hash、条目 IDs 与末状态验证，防止通过少处理事件造出性能提升。

| 指标 | 初始验收门槛（基线后校准） |
|---|---|
| 正确性 | 事件前缀、消息拼接、审批与终态 100% 等价；无丢/重 |
| 归约工作量 | 非必要全历史拷贝为 0；10k→50k 固定平均 payload 时处理耗时增长接近线性，目标 ≤ 7×；单独记录 Markdown 解析 |
| 订阅 | 纯 delta 不触发 Header/RunList rebuild；B 更新不重建 A 的 Timeline subtree（隔离 fixture） |
| 流式刷新 | 普通 active Timeline 每帧最多一次计划刷新；终态/审批及时发布，不晚于下一可渲染帧（非后台） |
| 帧性能 | 在选定 60Hz profile 设备，UI/raster 分别记录 p95；目标各低于 16.7ms，若基线无法满足则先达到有测量的改善且不回退 |
| 缓存 | 完成 run 的缓存受预算约束；逐次切换 100 个会话后，完成会话 retained heap 不按会话数持续线性增长 |
| 恢复 | Replay 请求链单飞；无永久 pending；错误可见；正常网络下能收敛至服务端高水位，不以固定时长冒充同步正确 |

记录结构化指标：runId（脱敏）、connection generation、cursor、水位、buffer size、replay duration/pages、duplicate/gap、dropped stale response、batch size、notification count、projection dirty count；不记录会话正文、附件内容、API key 或工具敏感参数。开发环境支持导出诊断 trace，正式环境限流。

## 11. 风险和 Riverpod 迁移约束

- **部署版本**　Flutter 和 Runtime 需要同步更新。开发版会重建旧会话表，Replay 返回的数据必须与实时事件属于同一授权范围。
- **缓存并发**：LRU 不能释放 active/waiting 或被选中的 run；重连/切换设备统一取消旧请求。回放不要引发 live-only UI side effects。
- **命令幂等**：超时不等于未执行；涉及工具副作用的重复执行风险高。先做 correlation + unknown + reconcile，再考虑自动重发。
- **性能假阳性**：只减少 rebuild 不代表减少历史复制；虚拟列表不代表增量投影；指标必须分层。不要为优化改掉可见信息。
- **Provider 生命周期误用**：不要让活动 run、socket 或命令 tracker 随 family 自动释放或离屏暂停；保持应用级 service subscription，provider 派生重算不得触发重复副作用。只读层生命周期和业务缓存生命周期分离。
- **不可变快照过度复制**：使用稳定引用、结构相等和 frame batch，select 仅减少通知，无法修复 O(N²) 历史拷贝；禁止将 mutable List 直接作为 Provider state；使用分段内存与独立基准。
- **依赖注入表面迁移**：一个 global AgentClient factory 加多套 ProviderScope 并不等于可隔离 DI；单元测试 fake transport 必须独立，生产只有一个实例所有者。重构不改变签名或授权边界。
- **迁移残留**：临时 bridge 只能单向读取当前权威；在 R6 删除。PR gate 检查 feature/application 层 `extends ChangeNotifier`、全局 `ValueNotifier`、UI `AgentClient()`、旧 ViewModel 透传；允许局部动画、滚动等 Flutter 原生控制器。
- **隐私**：ProviderObserver 只记录 provider 名、脱敏 scope/runKey、revision、通知次数和异常类型，不记录 state 全量、token、API key、配对私钥或正文。

## 12. 合并前检查清单

- [ ] 最新 main 与本 RFC 的基线差异已确认；变更前保留现有数据并补充 fixture。
- [ ] Runtime 序号持久化与授权契约有测试，Replay 有明确边界/错误。
- [ ] 所有 UI 状态由一处确认投影衍生，客户端 pending 不冒充 Runtime 状态。
- [ ] 每 run 严格顺序、去重、尾部补偿和 scope 隔离可确定性复现。
- [ ] 单 run delta 不影响无关订阅；所有已有事件类型及交互保持。
- [ ] 测试、编译、实际 profile 数据与基线对比记录完整；未验证的平台明确标注。
- [ ] 修改范围、兼容性、迁移与回滚步骤明确；日志不包含敏感数据。
- [ ] 根 ProviderContainer 唯一、真实 transport 唯一、资源取消正确；后台与离屏验收。
- [ ] `runProjectionProvider` 单写者，family/select 只读，禁止自动重试非幂等命令。
- [ ] 旧 feature ChangeNotifier、全局主题 ValueNotifier 和旧生产订阅路径全部删除；局部原生 UI controller 例外。
- [ ] 依赖版本通过 pub get、lockfile 与目标平台验证；测试使用容器 overrides。
- [ ] 架构文档与协议文档同步更新。

**最终目标：Riverpod 统一应用状态与依赖注入，纯 Dart Coordinator/EventReducer 保证流式事件正确性，Runtime 仍是执行权威。** 首个 PR 落地根容器与 DI、补齐基线测试；接下来以低风险主题迁移和独立 Replay 契约修复建立可验证路径，随后逐步替换 Runs 和其余领域，而非把 879 行 RunViewModel 原样搬入一个 Notifier。
