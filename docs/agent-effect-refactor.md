# Zora Agent 全面迁移 Effect 的重构方案

**状态**　设计提案，尚未实施。以 Zora 工作树（基于 `d68fab1`，包含尚未提交的改动）和 OpenCode [`025fb2c`](https://github.com/anomalyco/opencode/tree/025fb2c0892292cbdd2687652da7d69e25a1858a) 为对照。实施清单见第 7 节。

## 1. 决策摘要

建议用 **Effect 管理异步工作，用 SQLite 保存跨进程事实，用一个运行协调器决定谁能推进每一轮执行**。先迁移会话执行和资源管理，再逐项收回分散在模块顶层的服务实例。首个验收目标是让一轮文本回复经历「开始 → 流式输出 → 暂停 → 恢复 → 完成」，在旧请求迟到、客户端断线和监听器重入时仍只有一条正确的回复。

全面迁移的完成标准如下。

- 从命令入口到推理、工具、审批、恢复和后台任务，异步编排统一返回 `Effect` 或 `Stream`。长期资源都有明确的创建者和释放者。只有 Bun 回调、第三方 SDK、旧接口适配器和测试需要跨越 Promise 边界。
- 业务模块通过 `Context.Service` 声明依赖，组合入口用 `Layer` 装配实现。解析器、预算计算、策略判定、消息格式化和状态转换等纯函数保留普通 TypeScript。保留 Bun、Drizzle、Zod 和现有数据库格式。
- 本地和配对入口共用执行协调器。保持 [命令回执、AG-UI、Replay V2](event-protocol.md) 与 [Flutter 单一事件归约路径](state-management-refactor.md) 兼容。首次迁移无需修改 Flutter、原生协议或数据库表结构。

### 从 OpenCode 借鉴哪些做法

| OpenCode 的实现 | Zora 的选择 |
| --- | --- |
| [SessionExecution](https://github.com/anomalyco/opencode/blob/025fb2c0892292cbdd2687652da7d69e25a1858a/packages/core/src/session/execution.ts#L95-L104) 通过 Layer 获取数据库、事件总线和会话服务 | 在 Bun 进程内创建一个共享 Runtime。每个测试可注入独立的数据库、模型和时钟 |
| [SessionRunCoordinator](https://github.com/anomalyco/opencode/blob/025fb2c0892292cbdd2687652da7d69e25a1858a/packages/core/src/session/run-coordinator.ts#L61-L118) 按会话管理 Fiber、等待者和退出清理 | 按 `threadId` 限制活跃 Run，按 `runId` 标识一轮，按执行代次隔离旧回调 |
| [输入先入队，再唤醒执行](https://github.com/anomalyco/opencode/blob/025fb2c0892292cbdd2687652da7d69e25a1858a/packages/core/src/session/session.ts#L173-L213) | 保留 Zora 的 `THREAD_BUSY`。输入排队会改变回执、取消和消息顺序，留给单独的产品设计 |
| [Permission.assert](https://github.com/anomalyco/opencode/blob/025fb2c0892292cbdd2687652da7d69e25a1858a/packages/core/src/permission.ts#L378-L432) 用 Deferred 等待决定 | Zora 把审批持久化后结束本段执行。批准或拒绝后按原 ID 继续。Deferred 只用于进程内等候提交和清理 |
| [启动后恢复已登记的执行](https://github.com/anomalyco/opencode/blob/025fb2c0892292cbdd2687652da7d69e25a1858a/specs/v2/session.md#L53-L74) | 保留 Zora 的保守恢复规则。未知结果的外部操作不得重新派发 |

## 2. 依赖与状态归属

```mermaid
flowchart TD
    Host["Bun 进程 · ManagedRuntime"] --> Local["本地命令"]
    Host --> Remote["配对命令 · 验签、去重"]
    Local --> Commands["RunCommands · 受理与回执"]
    Remote --> Commands
    Commands --> Coordinator["RunCoordinator · 按 threadId 协调"]
    Recovery["RunRecovery · 启动恢复"] --> Coordinator
    Coordinator --> Loop["RunLoop · 当前执行代次"]
    Loop --> Model["ModelStream · 路由、上下文、推理"]
    Loop --> Tools["ToolExecution · 策略、审批、派发"]
    Coordinator --> Commit["RunCommit · 检查并提交"]
    Model --> Commit
    Tools --> Commit
    Commit --> DB["SQLite · 业务表、事件、审计"]
    Commit --> Memory["RunRegistry · 更新已提交状态"]
    Commit --> Delivery["EventDelivery · 提交后通知"]
    Delivery --> WS["已授权的 WebSocket 订阅者"]
    DB --> Replay["Replay V2 与历史查询"]
```

图中箭头表示调用关系。所有执行分支都经过同一个提交入口。表中路径相对 `agent/src/`，右侧为拟新增或拆分的模块。

| 当前职责 | 目标模块 | 作用域与约束 |
| --- | --- | --- |
| [index.ts](../agent/src/index.ts) 创建单例、启动服务、解析与路由命令 | `runtime/app-layer.ts`、`host/agent-server.ts`、`agent/run/commands.ts` | 进程仅装配一次。连接断开只释放对应订阅和连接资源 |
| [database/db.ts](../agent/src/database/db.ts) 导入时打开数据库并迁移，[repository.ts](../agent/src/database/repository.ts) 直接导入连接 | `database/service.ts` 与注入同一连接的仓库工厂 | 每个 Runtime 持有一个数据库实例。过渡期复用原连接，最后移除导入副作用。同步事务中只调用同步仓库方法 |
| [events/bus.ts](../agent/src/events/bus.ts) 生成事件、写库、应用内存、通知 | `events/commit.ts`、`events/delivery.ts`，迁移期保留 EventBus 外观 | 提交路径只执行一次。监听器故障不回滚，不触发业务重试 |
| [run/store.ts](../agent/src/agent/run/store.ts) 同时创建、缓存、查询和恢复 | `agent/run/registry.ts`、`agent/run/commit.ts`、`agent/run/recovery.ts` | Registry 私有 Map 管理已加载的运行对象。数据库负责跨重启状态。会话历史仍由仓库查询 |
| [runner.ts](../agent/src/agent/runner.ts)、[runner-context.ts](../agent/src/agent/run/runner-context.ts) 处理命令、中断与临时状态 | `agent/run/coordinator.ts`、`agent/run/execution.ts` | 协调器管理执行权，执行对象持有 Fiber、取消信号和结束通知。路由、技能与待审请求保存在本轮上下文中 |
| [prepare-turn.ts](../agent/src/agent/loop/prepare-turn.ts)、[agent-loop.ts](../agent/src/agent/loop/agent-loop.ts) | 同目录内的 `RunLoop`，按需注入路由、上下文、模型和工具服务 | 一次启动或继续对应一段可中断执行。循环返回明确的停止原因，协调器统一处理退出 |
| [stream-assistant.ts](../agent/src/agent/inference/stream-assistant.ts)、[dispatcher.ts](../agent/src/tools/dispatcher.ts) | `models/stream.ts`、`tools/dispatcher.ts` 和各自的适配器 | 一次请求一个 Scope。持有 reader、定时器、子进程以及本次操作的中断资源 |

**装配顺序**　仓库与外部适配器 → 提交、投递与执行服务 → RunLoop → 协调器 → 命令和宿主。由最外层解释循环结果。工具与审批模块返回结果或提交决定，不反向调用 Runner。这样可以取消 [resolveApproval 的 continueRun 回调](../agent/src/agent/execution/approval.ts)，避免服务互相依赖。

### 如何接入现有 Bun 入口

生产入口用 `ManagedRuntime.make(AppLayer)` 绑定服务，测试传入带假模型和独立数据库的 Layer。Bun 的 `message` 回调只负责解码、调用共享 Runtime 并处理命令结果。协调器在自己的 Scope 内创建 `FiberSet`，负责启动和回收各轮任务。命令 Fiber 只等受理结果，不能让长任务随命令返回而结束。

迁移期间保留 `AgentRunner` 作为兼容入口。先将纯同步的创建与撤销写入权提取为共享函数，让原同步入口和 Effect 服务共同调用。只在外部异步边界执行 `runtime.runPromise`，内部通过 `yield*` 组合服务。不要把整个旧 Runner 包进一次 `Effect.tryPromise` 就视作迁移完成。旧模型、工具 SDK 等适配器需要明确传递取消信号并注册真实的清理动作。

协调器对外分开提供「命令已受理」「当前执行段结束」「后台资源已清理」三种等待方式。旧 `startRun()` 仍可在等待审批或暂停时返回，调用方通过状态判断是否终结。兼容接口与新命令服务共用一次调度，禁止两边分别启动循环。

### 作用域与数据模型

| 生命周期 | 拥有的数据 | 释放时机 |
| --- | --- | --- |
| 进程 | SQLite、服务端、进程锁、订阅、模型目录、技能注册表、执行 Fiber 集合 | 停止接单，处理在途执行，关闭资源后释放自有锁 |
| 连接或命令 | 已授权主体、浏览器来源、命令 ID、回复通道、命令语言 | 回复或连接关闭。已受理的运行继续 |
| Run | `runId`、`threadId`、`runSeq`、原始语言、路由、预算、历史、技能引用及待决请求 | 跨暂停与审批保留。终态释放技能等资源，按现有规则淘汰缓存 |
| 执行代次 | `generation`、owner Fiber、AbortController、完成通知 | 暂停、等待审批、结束或被替换时失去写权限。退出时只清理本代资源 |
| 模型或工具调用 | 网络流、子进程、超时、调用 ID 与临时文件句柄 | 成功、失败、超时、中断均须释放 |

先保留 [RunState](../agent/src/agent/run/state.ts) 的对象身份。现有执行路径比较对象引用，`WeakMap` 缓存路由，`WeakSet` 记录已批的请求对象。直接把整棵状态换成不可变快照会让合法执行失效。目标是只在 Registry 内保留可变对象，对外提供只读查询和受控更新。若之后移除对象身份检查，先让所有异步写入携带 `runId + generation`，并为工具保留原请求与参数绑定。无需再维护一份可写的全量 `Ref<RunState>`。

## 3. 一轮执行如何推进

### 并发与中断

1. **创建。** 在 [RunStore.create](../agent/src/agent/run/store.ts) 的同一同步事务里检查重号、忙碌状态和删除标记，分配 `runSeq`，写入 `pending`。受理后由进程作用域托管工作 Fiber。不同会话可以并行，同一会话的暂停和待审任务仍占用名额。
2. **启动。** 在短小的同步区间登记执行代次，再允许 Fiber 开始。首次 `run.started` 与用户输入同事务提交。输入事件未发完时，暂停后立即恢复应复用原先的输入发布路径，禁止第二次写入用户消息或开启第二个推理循环。
3. **推进。** 每次模型分片、工具结果、失败或终态提交前，在同一同步提交区间检查当前 Run、代次和允许的状态。恢复沿用 `runId`、未完成的助手消息 ID、路由与工具范围。正常恢复新建执行代次，旧分片、旧错误和旧终结器均无权改动新执行。
4. **暂停或审批。** 工具正在派发时拒绝暂停。暂停提交后中断本代模型请求。等待审批时持久化待决工具与审批后退出当前循环，保留 Run 级技能引用。暂停和待审时间沿用现有预算扣除规则，恢复不会重复消耗同一次工具请求配额。
5. **取消。** 调用入口同步使旧代次失效并触发 AbortSignal，随后请求 Fiber 中断。控制命令在独立于被取消任务的执行上下文中提交取消、审批关闭及可见回复。保持 [cancelRun](../agent/src/agent/run/lifecycle.ts) 的回执时点，另设内部 `awaitIdle` 等待物理清理。中断与资源回收不能各发一次终态。
6. **退出。** 只有当前代次有权提交业务终态。使用 `Effect.onExit` 处理意外退出与清理，区分正常完成、主动暂停、取消、宿主关闭和真实故障。旧代次退出时按所有者身份删除记录，不能误删刚恢复的 Fiber。

建议内部接口区分以下结果。此处为设计草图，现有协议不增加字段。

```ts
type ExecutionKey = { readonly runId: string; readonly generation: number }

type LoopStop =
  | { readonly _tag: 'Completed'; readonly text: string }
  | { readonly _tag: 'Paused' }
  | { readonly _tag: 'WaitingForApproval'; readonly approvalId: string }

type RunLoop = (key: ExecutionKey) =>
  Effect.Effect<LoopStop, RunFailure, ModelService | ToolExecution | RunCommit>
```

`Paused` 和 `WaitingForApproval` 表示相应业务变更已经提交。Fiber 被中断时也可能没有返回值，协调器应结合已记录的中断原因与当前代次判定结果。`RunFailure` 只承载预期运行错误，业务拒绝沿命令错误通道返回，未知缺陷记录脱敏诊断。迁移中旧函数若已写终态，适配器只报告已处理，直到终态写入权整体移交。

### 监听器重入必须可行

[现有回归用例](../agent/test/approval-recovery.test.ts#L178-L194) 在收到 `approval.resolved` 后立即调用暂停，并在同一个监听器里等待恢复完成。同时 EventBus 会等待监听器返回。若在调用监听器时仍持有会话锁，或让恢复等待正在通知它的旧任务退出，就会互相等待。

将串行范围限定在「校验 → 同步提交 → 更新内存及执行权」。通知前释放锁。审批回调内的暂停应立刻撤销旧执行权，让恢复接管。原调用返回后必须重查代次。等待旧资源释放放在独立收尾路径，禁止在重入链路等待自身。即使两个 Fiber 短暂共存，也只能有一个有效写入者。

## 4. 数据提交与客户端契约

### 把一次状态变更拆为提交和投递

[EventBus.publish](../agent/src/events/bus.ts#L37-L93) 已经定义了大部分顺序。迁移时先抽取原同步逻辑，再使用 `Effect.try` 把可预期的数据库错误映射为有类型的错误。保持以下顺序。

1. 在同步临界区内核实执行权、状态和目标，拒绝外层事务中的嵌套发布。用同一个 `bun:sqlite` 连接开启 `transaction(...).immediate()`。
2. 在事务内分配位置，构造并验证 AG-UI 帧，执行该事件对应的业务更新，追加持久化事件和必要的脱敏审计。事务内禁止 `await`、`yield*`、网络请求和监听器回调。回滚不得消耗序号。
3. 提交后在同一个同步调用栈应用内存变更并登记已提交结果，再允许中断和异步通知。内存更新只做确定性的赋值。若数据库已提交但内存同步意外失败，隔离对应 Run，从数据库核对后再开放写入。不能把这个错误当作未提交重试。
4. 在锁外按原顺序投递，沿用已编码帧、授权检查和监听器异常隔离。首版保留等待监听器的语义。可用 `PubSub` 做额外的进程内观测，不承担持久化、补发或客户端确认。

注意区分现状和后续加固。[取消](../agent/src/agent/run/lifecycle.ts#L19-L61) 目前先关闭待决审批与工具，再发布其他事件和取消终态。[切换模型](../agent/src/index.ts#L598-L614) 也先更新再发事件。首版复制既有提交点，单独测试中途失败。若要把多次写入合为一次提交，先设计「同一事务构造多个有序帧，提交后统一应用并逐一通知」的接口，不能在外层事务里循环调用原 `publish`。

### 命令何时算受理

| 命令 | 保留的完成条件 | 特别要防止的错误 |
| --- | --- | --- |
| `run.create` | 本地创建提交并安排后台执行后回执。客户端以 `run.started` 和用户消息核实 | 把 Fiber 创建成功当成数据库写入成功，或等模型输出完才发回执 |
| `device.command` | [设备入口](../agent/src/devices/commands.ts#L176-L265) 验签并检查缓存，成功创建后缓存原目标，先发 `command.ack` 再发兼容事件 | 把同步 `createRemoteRun` 换成无人等待的 Promise。若异步化，必须一并迁移调用方并按签名主体和命令 ID 合并在途重复请求 |
| `run.resume`、`approval.resolve` | 首次确认状态的事务提交并更新内存后回执一次，然后继续执行 | 将后续工具失败变成第二次命令拒绝，或让新的请求目标覆盖回执 |
| `run.pause`、`run.cancel`、`run.model.set` | 等待相应业务事件发布后回执 | 改为刚收到命令即回执，或等所有外部资源完全退出才确认取消 |
| `thread.delete`、历史清理 | 先撤销旧执行的写入权，保持取消、审批清理、历史删除和删除标记的顺序 | 删除后迟到写入复活旧会话，或持锁等待触发删除的工具本身 |

保持 `command.ack` 单播、`seq = 0`、不入日志。持久化事件每个 Run 从 1 连续编号，`runSeq` 只表示会话内轮次。客户端允许业务事件先于回执。判断不清时保留 `COMMAND_OUTCOME_UNKNOWN` 并依靠查询或固定高水位的 [Replay V2](../agent/src/events/replay.ts) 核对。禁止把历史快照当作已消费的事件。

## 5. 模型流、工具与审批

### 推理流

- **分两次迁移。** 先在 [ModelBackend](../agent/src/models/types.ts) 外适配现有异步迭代器，保留 [输出解析器](../agent/src/agent/inference/output-parser.ts) 的工具识别与前缀去重。后续让模型服务返回 `Stream.Stream<ModelStreamEvent, ModelError>`，把解析状态移入单次推理作用域。每个增量按顺序处理，上一条提交完成后再消费下一条。普通文本、推理摘要、工具参数各自保留原有事件顺序。
- **中断必须传到底层。** 现有 [120 秒流式计时](../agent/src/agent/inference/stream-assistant.ts#L127-L179) 使用 `Promise.race`，超时分支本身不取消仍在读取的流。[OpenAI 适配器](../agent/src/models/openai.ts#L384-L428) 另有收到响应头之前的 90 秒超时。保留这两个计时边界，为单次请求合并执行信号与超时信号，传入 fetch。Scope 关闭时取消读取、释放 reader 和定时器，防止超时后仍有增量写入。
- **默认不开启新重试。** 路由分类、语义压缩和模型请求沿用预算计数。若后续增加重试，只在尚未输出、没有触发工具且明确可重试的错误上使用有上限的策略，并计入预算。已经可见的前缀必须走续写流程。工具调用后的新回答使用新的助手消息 ID。

### 审批与工具只推进一次

| 阶段 | 数据与执行规则 |
| --- | --- |
| 请求 | [tool-call.ts](../agent/src/agent/execution/tool-call.ts) 先检查本轮允许的工具、技能、策略和来源。需要审批时，在 `tool.requested` 的事务内保存工具、审批和等待状态。保留参数事件、状态事件、`approval.requested` 的顺序，每次可能重入后重查待决 ID |
| 决定 | 核对 `runId + approvalId + toolCallId`、用户来源和当前状态。批准后只授权原请求。拒绝时按现有事务保存拒绝结果及工具消息，继续模型循环。审批提交成功不能推导出工具已经执行 |
| 派发 | 再查技能有效性、策略、隐私、紧急停止及批准对象。建议把 [markToolCallRunning](../agent/src/database/repository.ts#L512-L518) 改为带 Run、调用 ID 和 `requested` 前置条件的更新，只有实际变更一行的执行者能调用外部工具。保持现有工具事件顺序和派发前落库约束 |
| 执行 | 合并 Run、紧急停止和工具超时信号。保留 [dispatcher](../agent/src/tools/dispatcher.ts) 的清理等待。将 Promise 包进 Effect 时仍需保存实际结束通知，Scope 收尾应等子进程或请求退出，不能只停止等待 Promise |
| 落库 | [record-outcome.ts](../agent/src/agent/execution/record-outcome.ts) 保留工具结果、消息和终态事件的事务边界。若外部操作已发生而写库失败，停止本轮，记录可核对的调用 ID，不自动再次派发 |

条件更新用于防止并发重复派发，不能保证进程崩溃时外部副作用恰好一次。写文件、执行命令、生图、清理历史都禁止对整个执行链使用 `Effect.retry`。重启时对已标记 `running` 的工具保守处理。

## 6. 启停、恢复与异常归属

**启动。** 从实际入口 [index.ts](../agent/src/index.ts) 组装一个 `ManagedRuntime`，[server.ts](../agent/src/server.ts) 只是独立健康检查。先检查已有实例，初始化数据库与订阅，执行过期审批清理和恢复，再放行命令。若需要先绑定端口，恢复前不对外宣告就绪。技能扫描由进程作用域管理，保留原有失败日志和可用性策略。

**跨请求隔离。** 命令入口解析并保留授权主体、浏览器来源和命令语言。执行、恢复、取消和审批绑定原 Run 的语言。迁移 [AsyncLocalStorage](../agent/src/i18n/scope.ts) 时显式向 Fiber 提供语言，在实际调用旧代码处绑定 `withLocale`，只包住创建 Effect 的表达式无法覆盖后续执行。日志沿用脱敏，只关联 `threadId / runId / generation / toolCallId` 等必要标识。

**恢复。** 沿用 [recoverInterruptedRuns](../agent/src/agent/run/recovery.ts) 与 [hydrateFromDb](../agent/src/agent/run/store.ts#L235-L288)。先修复消息帧，再读取历史、未结束回复和审批。重建内存对象时沿用现有默认预算和计数器初始化规则。若要跨重启累计用量，需要独立的持久化设计。

| 重启时的记录 | 处理 |
| --- | --- |
| 有用户输入与开始事件，未绑定活动技能，非直接生图，状态为 `paused` | 还原暂停。收到恢复命令后继续原回复。已批且仍为 `requested` 的原工具可重新核验后执行 |
| 同样满足上述前提，状态为 `waiting_for_approval` 且有可匹配的待决工具 | 恢复审批及原始请求，不重新请求审批，不调用模型或工具 |
| 其他尚未结束的记录，含执行中、缺少恢复依据或活动技能 | 按现有规则关闭遗留技能，发布原因是 `interrupted` 的取消，保留可见文本与会话排序 |

**关闭。** 将当前信号处理中的直接退出改为幂等关闭流程。停止接单，撤销在途代次，等待受管任务与投递收尾，保留符合恢复要求的暂停与待审记录，再关闭服务、数据库和自有锁。给关闭过程设上限，未能确认的结果交给原恢复路径。不要把宿主关闭解释成用户主动取消所有待审任务。

**失败分流。** 校验拒绝只返回关联命令错误。模型失败、预算耗尽按当前代次产生一次运行失败。普通工具失败按工具结果交给循环。监听器异常只记录，事务回滚不发布成功事件，提交状态不明先核对。任何资源终结器异常都不能覆盖已提交的用户决定或再发一次终态。

## 7. 实施清单

每项是一个可单独验证、可回退的改动。S 预计涉及 1–2 个文件，M 约 3–5 个，含对应测试。主要源码路径相对 `agent/src/`。测试名省略 `agent/test/` 与 `.test.ts`，标有「新增」的用例在该任务中编写。检查点至少运行本组涉及的测试和类型检查，命令见第 8 节。

### A. 固定行为，验证 Effect 能在 Bun 下交付

- [ ] **01 · 固定行为基线**（S，无依赖）。新增 `run-contract` 测试，复用现有 mock 模型。记录原执行的事件类型、相对顺序、消息归属、回执与终态。归一化随机 ID 与时间，保留 ID 间的关联。跑第 8 节基线组，复查审批重试用例。
- [ ] **02 · 一个宿主只创建一个 Runtime**（M，依赖 01）。在 `agent/package.json` 与根锁文件加入与 Bun、TypeScript 兼容的 Effect v4，新增 `runtime/app-layer.ts`，用只读健康查询验证宿主调用。运行 `health`、类型检查与构建。重复查询不重新创建服务。
- [ ] **03 · 隔离服务和语言**（M，依赖 02）。在组合入口为旧数据库连接、EventBus 和原语言上下文提供适配层。用新增 `runtime-scope` 和 `locale` 验证测试实例互不串事件、并发命令不会串语言、关闭两次只释放一次。此时不重开数据库。
- [ ] **检查点 A**　原有调用方仍可使用 AgentRunner。打包产物能启动，健康检查通过，数据库只初始化一次。

### B. 先打通提交与回执

- [ ] **04 · 拆分事件提交和通知**（M，依赖 03）。从 `events/bus.ts` 抽出 `commit.ts` 与 `delivery.ts`，保留原发布接口。运行 `event_persistence`、`agui_projection`，注入事件表或审计表写入失败，验证无序号空洞、无通知、无内存先行。
- [ ] **05 · 明确一次受理的边界**（M，依赖 04）。将 `index.ts` 中的 Run 命令回执移入 `agent/run/commands.ts`，继续调用旧 Runner。新增 `command-receipt` 覆盖审批提交后执行失败、无法确认的提交和回执晚于业务事件，断言单次回执和原目标 ID。
- [ ] **06 · 隔离已加载的状态**（M，依赖 04）。从 `agent/run/store.ts` 抽取 `registry.ts` 与 `commit.ts`，仅一处能替换 Run 对象。跑 `agent-loop`、`approval-recovery`，验证同会话忙碌、已删除 ID 和重建后旧引用失效。
- [ ] **检查点 B**　运行 `replay_v2` 与 `agui_e2e`。故意让监听器失败，数据库、审计和回放仍一致。05 与 06 在接口确定后可并行。

### C. 用一轮文本回复验证执行权

- [ ] **07 · 加入执行协调器**（M，依赖 05、06）。在 `agent/run/coordinator.ts`、`execution.ts` 和 `agent/runner.ts` 托管旧循环。新增 `run-coordinator` 验证不同会话并行、同会话拒绝新任务、旧代次退出不会删除新代次。避免未受管的后台 Promise。
- [ ] **08 · 迁移暂停、恢复和取消**（M，依赖 07）。修改 `run/lifecycle.ts`、`run/runner-context.ts`、`loop/prepare-turn.ts` 的执行权交接，兼容同步中断入口。运行 `approval-recovery`、`interrupted-reply`，验证输入发布期间暂停，以及审批监听器重入时无死锁、无第二次工具执行。
- [ ] **09 · 接通受管的模型流**（M，依赖 08）。新增 `models/stream.ts`，适配 `models/openai.ts`、`agent/inference/stream-assistant.ts`。新增 `model-stream-cancel` 模拟响应头已到、正文永久停顿，断言超时后底层请求已中止、reader 已释放。跑 `resume-reply` 核对旧分片隔离。
- [ ] **检查点 C**　对同一脚本分别运行旧版与新版本的隔离测试，比较 01 的事件记录。验证暂停前后只创建一个助手消息，取消后保留准确文本，连接断开不终止后台 Run。此处可以独立评估是否继续扩大迁移。

### D. 迁移推理与决策

- [ ] **10 · 把循环改成显式结果**（M，依赖 09）。迁移 `agent/loop/agent-loop.ts`、`prepare-turn.ts`、`agent/runner.ts`，使用 `Effect.gen` 与第 3 节的结果类型。跑 `agent-loop`、`run-contract`，覆盖预算耗尽、模型失败和正常完成，终态各只有一次。
- [ ] **11 · 注入路由和模型服务**（M，依赖 10）。迁移 `models/router.ts`、`agent/routing/classify-task.ts`、`task-router.ts`、`agent/inference/model-access.ts`。跑 `model-routing`、`task-router`、`prompt-policy`，确认恢复不重分类、隐私与工具范围不扩张。
- [ ] **12 · 收拢模型上下文与解析**（M，依赖 10）。迁移 `agent/context/context-assembly.ts`、`llm-compactor.ts`、`agent/inference/output-parser.ts`、`stream-assistant.ts`。纯预算和解析规则不依赖 Runtime。跑 `context-r5`、`thinking_adapter`、`resume-reply`，核对调用次数、推理事件与续写前缀。
- [ ] **检查点 D**　通过 `context_memory_e2e`、`multimodal_input`、`trace`。检查路由、压缩、模型调用的预算与追踪关联。11 与 12 可分别在固定服务接口后进行。

### E. 迁移审批与有副作用的工具

- [ ] **13 · 审批改为持久化后交还执行权**（M，依赖 10）。迁移 `agent/execution/approval.ts`、`tool-call.ts`、`agent/run/commands.ts`。在 `approval-recovery` 中补两个决定同时到达的测试，验证只提交一次，审计回滚后仍可安全重试，拒绝路径不会执行工具。
- [ ] **14 · 工具派发前有条件地取得执行权**（M，依赖 13）。修改 `database/repository.ts`、`agent/execution/tool-call.ts`、`record-outcome.ts`。在 `tool-outcome` 注入工具成功但结果落库失败，确认同一调用不会再次派发。运行 `security` 检查批准后的策略变化。
- [ ] **15 · 等待真实资源退出**（M，依赖 14）。迁移 `tools/dispatcher.ts`、`types.ts`、`shellRun.ts` 和 `security/kill.ts` 的资源边界。运行 `tools`、`security`，检查取消后子进程停止、超时与用户取消可区分、监听器已释放。
- [ ] **检查点 E**　批准、拒绝、立即暂停恢复、紧急停止和结果写入失败均走真实控制流。用记录调用次数的假工具验证外部执行次数为 0 或 1，不用真实写入工具做新旧双跑。

### F. 覆盖特殊任务与恢复

- [ ] **16 · 保留技能和本地处理器的生命周期**（M，依赖 11、15）。迁移 `agent/routing/skill-bootstrap.ts`、`agent/handlers/local-reply.ts`、`self-management.ts` 及 `skills/registry.ts`。跑 `skills`、`skill_management`、`self_management`，确认暂停不释放活动技能，结束只释放一次，历史删除不被旧回调复活。
- [ ] **17 · 接入生图和桌面工具**（M，依赖 15）。在 `agent/handlers/direct-image.ts`、`tools/imageGenerate.ts`、`models/image/index.ts` 和 `automation/adapter.ts` 接入受管执行和现有平台适配器。跑 `direct-image`、`image_generation`、`automation`，验证取消无二次生图、远程来源不获得本地附件权限。
- [ ] **18 · 启动时恢复已提交状态**（M，依赖 12、16、17）。迁移 `agent/run/recovery.ts`、`store.ts`、`index.ts` 的恢复顺序。跑 `approval-recovery`、`resume-reply`、`agui_e2e`，硬重启后原 ID、可见文本与工具范围保持，未知结果不会重放。
- [ ] **检查点 F**　用旧版本写出的隔离数据库启动新版本，分别验证暂停、待审、在途工具与历史清理。检查旧版本仍能读回新版本写出的数据。

### G. 统一入口和宿主资源

- [ ] **19 · 合并本地与配对执行入口**（M，依赖 18）。修改 `index.ts`、`devices/commands.ts`、`agent/run/commands.ts`。在 `devices` 中增加同一签名命令并发到达的用例。跑 `access`、`devices`、`security`，核对原回执目标、兼容事件与授权边界。
- [ ] **20 · 迁移外围命令服务**（M，依赖 18）。将 `memory/commands.ts`、`memory/store.ts`、`security/commands.ts`、`skills/commands.ts` 注入宿主，保持查询、投递和脱敏规则。跑 `context_memory`、`security`、`skill_management`。
- [ ] **21 · 统一连接与插件生命周期**（M，依赖 19、20）。从 `index.ts` 提取 `host/agent-server.ts`，注入 `plugins/gateway.ts` 和设备订阅管理。新增 `runtime-shutdown`，验证断线只清理该连接、插件消息保留单播、SIGTERM 后可重启。跑 `plugin_gateway`、`lock`、`health`。
- [ ] **检查点 G**　验证两个不同语言的连接、一个恢复中的 Run 和一个待审 Run。进程退出后无遗留服务器、子进程、订阅与错误的锁删除。

### H. 移除过渡层

- [ ] **22a · 收回模型和记忆实例**（M，依赖 11、12、20）。清理 `models/router.ts`、`memory/store.ts`、`memory/inject.ts` 的全局依赖。跑 `model_registry`、`context_memory` 与 `runtime-scope`，两个测试实例读到各自的模型配置和记忆。
- [ ] **22b · 收回工具与技能注册表**（M，依赖 16、17、20）。移除 `tools/registry.ts` 与 `skills/registry.ts` 的进程全局实例，改由组合层注入。跑 `skills`、`tools`、`automation`，替换一个测试的工具不会污染另一个实例。
- [ ] **22c · 数据库归宿主管理**（M，依赖 21、22a、22b）。移除 `database/db.ts` 的顶层初始化，`database/service.ts` 管理连接和迁移，`database/repository.ts` 接收已打开的连接。跑 `db`、`test_home`、`runtime-scope`，验证导入无写入，双实例数据库互相隔离。
- [ ] **23 · 关闭兼容执行路径**（M，依赖 22c）。从 `agent/runner.ts`、`agent/run/runner-context.ts`、`runtime/app-layer.ts` 和 `index.ts` 移除临时桥接。检查 `runPromise`、`runFork`、定时器、未等待的 Promise 及直接导入的全局服务，每处剩余边界都有明确的所有者和原因。
- [ ] **检查点 H**　执行第 8 节完整验证。比较冷启动、首个可见增量耗时、取消到物理退出耗时及重复暂停恢复后的资源数量。记录环境和实测差异，再决定发布。

## 8. 验证与回退

### 迁移前记录

以下命令从仓库根目录执行。使用 `agent/` 中的 [Bun 测试预加载](../agent/test/preload.ts) 创建隔离目录。

```sh
pnpm exec tsc --noEmit -p agent/tsconfig.json
(
  cd agent &&
  bun test test/agent-loop.test.ts test/approval-recovery.test.ts \
    test/resume-reply.test.ts test/interrupted-reply.test.ts \
    test/event_persistence.test.ts test/agui_projection.test.ts
)
```

编写方案时，当前工作树的类型检查通过。Bun 1.3.14 首轮 49 项通过、1 项失败。[审计写入失败后安全重试](../agent/test/approval-recovery.test.ts#L51-L84) 在第 79 行预期 `completed`，实际得到 `failed`。该用例单独复跑通过，未修改源码的整组复跑 50 项全部通过。原因还未确认。迁移前用可控时钟和模拟模型补测审批等待及预算，保留原断言。这些结果仅说明迁移前的行为。

### 各阶段验证命令

单项验证示例和最终检查命令如下。新增用例采用 `kebab-case.test.ts`。真实网络和桌面工具在测试里使用受控的本地服务或假实现。

```sh
(cd agent && bun test test/approval-recovery.test.ts -t "audit write failure")
(cd agent && bun test test/replay_v2.test.ts test/agui_e2e.test.ts)
pnpm exec tsc --noEmit -p agent/tsconfig.json
pnpm lint
make test-agent
pnpm --filter ./agent run build
(
  cd client &&
  flutter test --no-pub test/agent_client/replay_protocol_test.dart \
    test/features/runs/run_event_coordinator_test.dart \
    test/features/runs/pending_run_operations_test.dart \
    test/features/runs/agui_runtime_e2e_test.dart
)
```

重点对照下列场景，采用受控的暂停点触发竞态，避免靠固定睡眠猜测顺序。

| 故障或操作 | 必须观察到的结果 |
| --- | --- |
| 事件表、审计表分别写入失败 | 状态与序号不变，无成功通知。确认回滚后同一待审请求可以重新处理 |
| 审批监听器内暂停并立即恢复 | 调用链能结束。同一工具只派发一次，只有一个运行终态 |
| 已批准但尚未调用时暂停并重启 | 原请求身份可核对，恢复后重新检查权限。已进入运行中的工具不会因重启被重复执行 |
| 恢复后旧模型继续输出或抛错 | 旧代次不追加文本、不写失败终态、不移除新任务。续写复用原消息 |
| 流式输出中断线并跨页回放 | 新增事件不移动本次回放高水位，历史与实时增量不重叠、不漏字 |
| 终态与删除竞争、跨语言审批、配对重复命令 | 已删除 ID 仍不可用，原 Run 语言不变，相同签名主体与命令 ID 不创建第二轮 |

### 何时回退

每个检查点保留可构建版本。若出现重复工具执行、回执早于提交、回放序号缺口、旧代次覆盖新回复或持续资源泄漏，停在上一个通过的检查点。用同一份脱敏输入和隔离数据库副本比较前后行为，不让两套运行器同时写生产库。

回退时先停止新命令、让已执行外部操作完成收尾并核对持久化状态，再停进程并切回上一个兼容版本。正常重启沿用第 6 节恢复规则。禁止通过直接重发命令、重跑整轮或用旧数据库覆盖新记录来回退。若未来引入持久化输入队列、跨重启预算或批量事件事务，另行设计兼容性、迁移及回退验证。

## 9. 实现参考

OpenCode 在该提交的 [依赖清单](https://github.com/anomalyco/opencode/blob/025fb2c0892292cbdd2687652da7d69e25a1858a/package.json#L78) 固定了 Effect 4.1.0。Zora 的具体版本由任务 02 的兼容性验证决定。对照 [Effect 类型与依赖](https://effect.website/docs/v4/getting-started/the-effect-type)、[ManagedRuntime 的宿主集成](https://effect.website/docs/v4/runtime)、[Fiber 中断](https://effect.website/docs/v4/concurrency/fibers) 和 [Scope 资源释放](https://effect.website/docs/v4/resource-management/scope) 实现。调度测试可参考 [OpenCode 的协调器测试](https://github.com/anomalyco/opencode/blob/025fb2c0892292cbdd2687652da7d69e25a1858a/packages/core/test/session-run-coordinator.test.ts#L8-L189)，预期行为以 Zora 的协议和测试为准。
