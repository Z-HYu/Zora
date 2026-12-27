# Zora 可观测性架构与开发计划

日期：2026-11-24

状态：设计方案，尚未实现；供 coding agent 分阶段开发

## 1. 目标与架构落点

采用本地优先的可观测性架构，回答一次任务做了什么、为什么失败、耗时在哪里、使用了哪个模型，以及暂停和恢复是否真正生效。

本方案属于 [总架构](architecture.md) 的横向基础设施，连接 [Agent Loop](agent-loop.md)、[事件协议](event-protocol.md)、[Skill 系统](skills.md) 和 Flutter 运行详情页。

第一阶段不要求用户安装监控服务器。任务可以离线执行、诊断和回放；服务端导出为后续可选能力。本文件只定义方案，不表示相关字段、命令和 UI 已经可用。

## 2. 当前代码基础

以下为编写时检查到的事实，实现前应重新确认：

| 位置 | 已有能力 | 待补齐 |
|---|---|---|
| `core/zora_agent/src/events/bus.ts` | EventBus 持久化、审计和订阅分发 | 追踪上下文、真实 actor、监听器故障隔离 |
| `core/zora_agent/src/events/protocol.ts` | 可选 `trace_id`、`parent_event_id` | execution/span/command 关联字段 |
| `core/zora_agent/src/database/schema.ts`、`repository.ts` | event_log、audit_events | 事件追踪字段的写入和读取；当前未保存 trace_id |
| `core/zora_agent/src/agent/loop/agent-loop.ts` | 模型流、工具调度、暂停检查 | 调用级 span、时间和模型快照、恢复关联 |
| `core/zora_agent/src/index.ts` | 暂停与模型切换 command | 请求与生效分离；替换原始 command 日志 |
| `core/zora_agent/src/host/paths.ts` | 平台标准 data/log/cache 目录 | 复用路径，增加配额和保留策略 |

当前 package.json 未声明 OpenTelemetry SDK。不得假设接入已完成，也不要把现有 run 直接当作永久会话；先核对 UI 的会话与后端 run 的真实关系。

## 3. 五类数据的职责

| 数据 | 用途 | 存储与保证 |
|---|---|---|
| 业务事件 | UI 状态、时间线、断线回放 | 现有 event_log；关键状态事件不采样 |
| Trace / Span | 调用因果、耗时、错误定位 | 新增本地诊断库；可采样、可导出 |
| Metrics | 成功率、延迟分布、资源趋势 | 有界内存聚合和本地时间桶 |
| Logs | 脱敏错误与运行诊断 | 轮转 JSONL |
| Audit | 谁提出、批准并执行了什么 | 现有 audit_events；不随遥测采样删除 |

业务数据库是任务状态来源；监控存储不参与权限裁决。UI 回放不依赖遥测是否启用。普通 SQLite 审计表不等于防篡改或不可否认记录，不作此类承诺。

```text
Flutter command -> Runtime / Model Router / Tool Dispatcher / Native helper
                         |
                         +-> 业务状态 + event_log + 关键 audit -> UI timeline
                         |
                         +-> 脱敏遥测 -> 有界队列 -> 本地 spans / JSONL / 指标
                                                   |
                                                   +-> 可选 OTLP exporter
                                                       -> 私有或云端 collector
```

遥测出口不能作为 EventBus 中被逐个 await 的慢监听器。关键业务提交与可丢弃遥测分开实现。

## 4. 关联模型与追踪生命周期

### 4.1 标识

| 字段 | 语义 |
|---|---|
| thread_id | 会话标识，跨轮保持一致。持久化执行事件必填 |
| run_id | 单轮执行标识。新输入生成新 ID，恢复执行保留原值 |
| execution_id | 每次实际启动或恢复执行的标识 |
| command_id | 用户命令及幂等关联 |
| trace_id / span_id | 诊断追踪标识，与业务 ID 分开 |
| model_call_id / tool_call_id | 每次模型尝试或工具调用的稳定标识 |
| approval_id | 审批记录标识 |

TypeScript 内部沿用 camelCase，wire JSON/数据库沿用 snake_case，统一 codec 转换并测试。trace/span ID 使用标准库生成，便于后续 OpenTelemetry 导出。协议新增字段先设为可选，旧事件可正常回放。

### 4.2 一个 execution 对应一个 trace

```text
run
  execution A / trace A
    context.build
    skill.match
    model.generate / attempt 1
    policy.evaluate
    tool.execute
  等待审批或用户暂停：记录持久化状态，结束本次 execution
  execution B / trace B
    link -> trace A，保留同一 run_id
    tool.execute 或 model.generate
```

审批后恢复也创建新 execution。恢复前重新读取状态，沿用已有并发锁/去重约束；监控模块不自行重启任务。进程异常退出后，未关闭 execution 标记 interrupted，恢复创建新 trace，不能伪造原 span 正常结束。

普通日志和短子任务显式传递上下文；禁止使用全局 mutable currentRunId/currentTraceId。Bun 异步上下文与 SDK 兼容性通过并发、stream、timer 测试确认后才启用自动传播。

持久化时间使用 Unix 毫秒；同一进程内耗时使用单调时钟。跨设备时钟差异不能直接当作网络延迟。

## 5. 暂停、恢复与模型切换

### 5.1 暂停分成请求与实际生效

新增业务事件建议：`run.pause_requested`、`run.execution_paused`、`run.execution_resumed`。保持已有事件兼容，避免发两套互相矛盾的状态。

1. 收到暂停命令，记录 command_id、请求时间和当前 execution。
2. 执行器发出 abort 或等待已声明不可中断的操作收尾。
3. 确认不会继续推进下一步后记录暂停生效，关闭 execution。
4. 暂停不能确认时显示“正在暂停”，记录未结束的 operation，不伪报已停止。
5. 模型和工具调用分别以 completed、cancelled、timeout、error 等结果关闭。

用户暂停和取消不计入系统错误率；超时、网络失败单列。现有代码在 delta 回调中检查暂停，不能据此认定上游请求已取消。验收必须观察请求终止与副作用状态。

### 5.2 切换模型分成偏好更新与调用生效

保留 `run.model_changed` 表示所选模型更新，payload 补 previous_model、requested_model、selection_revision、command_id。每次模型调用开始时快照记录：

- 实际 provider、backend ID、请求模型 ID、供应商响应模型 ID（若有）。
- local/lan/cloud 位置、脱敏配置版本、selection_revision。
- model_call_id、attempt、重试原因和 fallback 原因。

下一次调用选中后，通过 `model.started` 关联该 revision 与 model_call_id。当前进行中的调用仍归属启动时的模型；如产品选择立即切换，应先终止旧调用再创建新调用。历史统计禁止读取 runs 当前 model_id 反推历史模型。

## 6. 埋点和指标规范

| 位置 | 记录内容 |
|---|---|
| command handler | 验证结果、接收/确认时间、可信 actor、command_id |
| runner | execution 起止、checkpoint、step、预算结束原因 |
| context / skill | 构建耗时、截断量、skill ID/版本，不记录正文 |
| model adapter | 请求时间、首可见文本时间、总耗时、usage、重试 |
| tool dispatcher | 工具名、policy 结果、审批关联、耗时、执行结果 |
| event store / transport | 提交耗时、发送失败、回放、消费者落后 |
| Flutter | 命令到 ACK、事件收到至首帧、重连、去重和 seq 缺口 |
| native / inference | 冷启动、模型加载、内存和可获取的 GPU 指标 |

记录模型首 chunk 与首用户可见文本的不同时间，避免把 reasoning chunk 当作可见首 token。按 provider usage 记录 token；不可获得时为 null，不以字符数冒充。费用注明 estimated 和价格表版本；本地调用费用未知不代表运行无成本。

建议首批指标：

- model.duration、model.time_to_first_text、model.tokens、model.retries。
- tool.duration、tool.failures、tool.timeouts。
- run.active_duration、run.approval_wait、run.pause_latency、run.outcome。
- transport.disconnects、events.replay_count、events.consumer_lag。
- telemetry.queue_depth、telemetry.dropped、telemetry.export_failures。

耗时按 histogram 聚合，指标名和单位由统一 registry 定义。上述为 Zora 逻辑名，不宣称是 OpenTelemetry 标准名称。

标签仅使用有界维度，如操作类型、已注册 backend、工具名、结果类别。run_id、用户输入、路径、错误全文和任意模型字符串不得成为指标标签。用户自定义值需限制种类或归为 other。

任务完成率仅说明 runtime 进入 completed，不等于任务质量正确。用户反馈与 verifier 结果独立统计。首版先建立基线，后续再设 p95 延迟和错误率阈值；用户等待不算活跃执行耗时。

## 7. 模块和接口

推荐新增位置（已有等价模块则复用）：

```text
core/zora_agent/src/observability/
  context.ts          # 标识和上下文
  tracer.ts           # span 生命周期，统一 finally 收尾
  logger.ts           # 结构化日志
  metrics.ts          # 有界聚合
  redaction.ts        # 字段白名单、错误净化
  queue.ts            # 批处理、限额、丢弃计数
  repository.ts       # 本地诊断库与版本迁移
  exporter.ts         # 可选出口、隐私检查、重试
  query.ts            # 运行详情和诊断包查询
```

```ts
interface ObservationContext {
  runId: string;
  executionId: string;
  traceId: string;
  spanId?: string;
  commandId?: string;
}

type Outcome = 'ok' | 'error' | 'cancelled' | 'paused' | 'timeout' | 'interrupted';

interface SpanHandle {
  context: ObservationContext;
  end(outcome: Outcome, attributes?: Record<string, string | number | boolean>): void;
}
```

接口为设计草案。end 必须幂等；attributes 必须经过白名单和大小校验。使用自定义 outcome 表达暂停等业务结果，再在 exporter 中映射标准 span status。不把所有非 ok 状态映射为错误。

## 8. 存储、迁移与故障策略

### 8.1 持久化模型

| 表或文件 | 建议字段/内容 |
|---|---|
| event_log 扩展 | trace_id、span_id、execution_id、command_id；写入和 replay 都保留 |
| audit_events 扩展 | 可信 actor、上述关联字段；只记录必要操作摘要 |
| run_executions（业务库） | id、run_id、trace_id、previous_execution_id、checkpoint_ref、status、started_at、ended_at |
| spans（独立诊断库） | trace_id、span_id、parent_span_id、links_json、run_id、execution_id、name、outcome、时间、脱敏 attributes |
| model_calls（诊断库） | 调用 ID、span ID、attempt、模型快照、usage、首文本延迟、费用估算 |
| metric_buckets（诊断库） | bucket_start、name、labels、聚合值、unit |
| runtime JSONL | timestamp、level、operation、关联 ID、脱敏 error_code/message |

主键建议 spans 使用 `(trace_id, span_id)`；按 run_id/execution_id/时间建查询索引。运行元数据属于恢复所需业务状态，不随短期遥测清理。大型输入输出仅保留受访问控制的业务内容引用。

复用 `zoraPaths.data/log/cache`，诊断库使用独立 SQLite 文件，避免每 token 的诊断写入阻塞业务库。所有迁移版本化，旧字段允许 null；不伪造历史 trace。event_log 的关联字段需要同步更新 schema、迁移、repository 和回放测试。

### 8.2 写入和采样

- 状态转换和对应关键业务事件尽量在同一事务提交，再通知 UI；需要审计的动作沿用权限层规定的提交顺序。
- 遥测异步批量写入，队列建议初值 4096 条并限制总字节数；满时优先丢 debug/低优先级 span，记录丢弃数量。
- 遥测写盘失败不阻塞业务执行；必要审计写入失败不能被遥测容错吞掉，应由原权限策略决定是否停止危险操作。
- 不为每 token 创建 span。业务文本增量可按既有协议合并，但必须确保回放结果完整。
- MVP 小规模本地 span 全采集并受配额限制。后续按整个 trace 做确定性采样；若要求保留所有失败 trace，需要有界尾部采样，不能承诺丢掉后还能补回。
- 建议日志保留 7 天/50 MiB，spans 保留 14 天/100 MiB，先到上限先清理最旧遥测。这些是可配置初值；业务事件和审计不走此清理策略。
- 正常退出有界 flush；崩溃可能丢失队列尾部，诊断页必须允许显示不完整 trace。

## 9. 脱敏与可选远程导出

默认只收集元数据，替换 `Received raw command` 等原始日志。API key、Authorization、cookie、prompt、reasoning、截图、完整工具参数和输出不进入通用遥测。错误堆栈和 URL 也需净化。内容调试单独显式启用、限定时间且默认不导出。

远程导出默认关闭。`local_only` 禁止导出对应 run 的遥测，`allow_lan` 仅允许已配置可信私有目的地；不能仅凭 endpoint 标签推断可信。混合来源指标若无法证明全部可导出，则留在本地。

导出建议使用 OpenTelemetry/OTLP，便于后续接监控平台。先验证 Bun 下显式 span、上下文隔离、HTTP 导出和进程关闭行为，再决定 SDK/日志库；锁定依赖与语义约定版本。不要将 Node 自动埋点可用性当作 Bun 兼容性证明。

断网使用有界重试队列、指数退避和过期清理；发送前再次检查授权和隐私模式。撤销导出后清除待发副本。重试可能重复，接收端按 trace/span ID 去重或 upsert。导出命令不能改变模型或执行工具。

## 10. Flutter 运行详情与查询接口

沿用 feature-first，运行详情放在 `features/runs/` 内，经 Repository/AgentClient 查询，Widget 不直接读取数据库。

首版 UI 展示：任务结果、活跃/等待耗时、execution 分段、模型调用及历史模型、工具结果、错误摘要、诊断导出。暂停显示“请求中/已暂停”，模型显示“已选择/本次调用实际使用”。不把开发日志持续灌入主聊天流。

建议只读命令：`observability.run_summary`、`observability.list_spans`、`observability.get_call`。分页、大小上限和当前 run 访问权限必须与其它 command 一致。诊断包导出是单独显式动作，默认不包含会话原文或环境秘密。

## 11. 分阶段开发步骤

每阶段完成代码、相应测试和交付说明后再进入下一阶段。以下不要求重新初始化已有模块。

| 阶段 | 工作项与代码落点 | 验收 |
|---|---|---|
| O1 关联与日志 | events/protocol、events/bus、database 和 observability/context/logger/redaction；关联字段贯穿；替换原始日志 | 旧事件可读、新事件回放不丢 ID；两个并发 run 不串上下文；秘密不进入日志 |
| O2 执行追踪 | runner、models、tools/dispatcher；execution 生命周期、模型快照、span finally 收尾 | 成功、错误、超时、取消各关闭一次；一轮多工具可分别关联 |
| O3 暂停和换模型 | index command handler 与 runner；请求/生效区分、恢复 link | 无 chunk 时暂停也能报告真实状态；切换期间旧调用保留旧模型；重启恢复可关联 |
| O4 本地存储与指标 | 诊断库、轮转日志、有界队列、聚合查询 | 断网仍可查；写盘失败/队列满不拖死 runtime；清理不删业务/审计 |
| O5 运行详情 UI | AgentClient、runs repository/view model、详情组件 | 历史模型、等待耗时、错误可查；分页和空状态可用；桌面/移动无溢出 |
| O6 可选导出 | exporter、设置、目的地与隐私检查 | local_only 零外传；重试受限；撤销后不再发送；Bun 兼容测试通过 |

与主计划关系：Phase 2.5 定义关联字段，Phase 3 后接 O1；Phase 4/6 接 O2；暂停恢复和模型选择流程接 O3；O4/O5 完成本地 MVP；Phase 8 远程能力接 O6。

可直接交给 coding agent 的任务提示：

```text
阅读 docs/observability.md、docs/event-protocol.md、docs/agent-loop.md，
检查当前代码与工作区改动，按 O1 到 O6 分阶段实现。优先完成 O1-O5 的本地 MVP。
沿用现有 EventBus、SQLite repositories 和 Flutter feature-first，不重建业务运行时。
先实现关联字段与脱敏，再埋点；显式区分业务事件、遥测和审计失败语义。
模型快照必须取调用开始时配置，暂停请求不能当作实际停止，恢复必须关联旧 execution。
每阶段报告改动、验证命令、结果和剩余限制；不得声称尚未验证的 Bun SDK 兼容性。
```

## 12. 验收场景与完成标准

必须通过以下行为测试，而非仅验证日志字符串：

1. 两个并发 run，包含 timer、流式回调和并发工具，各自 ID 始终正确。
2. 暂停正在流式输出或暂时无输出的模型，记录请求、生效、底层终止状态；取消不算系统故障。
3. 暂停后换模型再恢复，历史调用保留旧模型，新调用关联新 revision。
4. 同一命令重试不重复执行工具；遥测重发不产生额外业务事件或 UI 重复。
5. 审批跨重启后恢复，旧 execution 为等待/中断，新 trace 可关联，不重放已完成副作用。
6. event_log 迁移、旧记录读取、新记录 replay 均成功；事件 seq 不被 trace ID 替代。
7. 模型 usage 缺失显示未知；等待审批不抬高 active_duration。
8. 遥测存储失败、队列满、出口断网时 runtime 可继续，必要审计失败仍按策略处理。
9. 输入包含测试用密钥、路径和敏感正文时，日志、spans、诊断包和导出均满足脱敏规则。
10. 对比开启/关闭遥测的固定 mock workload，报告额外延迟、内存和写入量；发现明显退化再定优化阈值。

本地 MVP 完成条件：可以从一个 run 找到全部 execution、模型/工具耗时及错误归属，查看暂停和模型变更实际生效位置，并在无监控服务器时完成诊断。任务质量评估、长期中央监控和第三方 SDK 自动埋点不作为 MVP 前置条件。

## 13. 参考与实施核对

- [OpenTelemetry Traces](https://opentelemetry.io/docs/concepts/signals/traces/)：span、上下文和 links 概念。
- [OpenTelemetry JavaScript](https://opentelemetry.io/docs/languages/js/)：实施时核对 SDK 与 exporter；不代表 Bun 兼容认证。
- [OpenTelemetry Semantic Conventions](https://opentelemetry.io/docs/specs/semconv/)：实施时锁定 GenAI 等相关约定版本。

上述链接作为技术参考。本方案中的事件名、接口、表结构与保留配额是 Zora 的设计选择，不能直接当作外部标准。
