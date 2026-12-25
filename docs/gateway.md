# Zora Gateway 网关设计

**设计稿，尚未实现。** Flutter 和内嵌 WebView 共用一个 Gateway。普通调用使用 JSON-RPC 2.0 over HTTP，WebSocket 推送执行事件和数据变更。网关与 Agent Runtime 共用 Bun 进程和监听端口。

例如，打开侧栏只需等待一次 `thread.list` 调用。发送消息时，`run.create` 返回已受理的执行标识，随后界面按 `runId` 展示流式内容。两种操作共用身份和权限校验。

## 1. 架构与职责

```mermaid
flowchart TB
    subgraph Flutter["Flutter 客户端"]
        UI["View / ViewModel / Riverpod"] --> Repo["业务 Repository"]
        Repo --> SDK["Dart Gateway SDK"]
        Bridge["宿主 JS Bridge"] -->|已授权的方法| SDK
        SDK -.->|按实例过滤事件| Bridge
        SDK -->|事件| Reducer["EventReducer"]
        Reducer --> UI
    end

    subgraph Web["内嵌 WebView"]
        Page["页面 / Store"] --> JS["TypeScript SDK"]
        JS -.-> Page
    end
    JS -->|请求| Bridge
    Bridge -.->|结果或事件| JS

    subgraph Bun["Bun 进程"]
        RPC["POST /api/rpc"] --> Dispatcher["身份认证、方法授权、参数校验"]
        Dispatcher --> Methods["按领域注册的方法"]
        Methods --> Stores["ThreadStore / RunStore"]
        Methods --> Runner["AgentRunner"]
        Runner --> Stores
        Runner --> Bus["EventBus"]
        Stores --> DB["Database Repository / SQLite"]
        Bus -->|持久化| DB
        Bus -->|提交后发布| WS["WebSocket /api/events"]
        Methods -.->|会话变更通知| WS
    end

    SDK -->|JSON-RPC 2.0| RPC
    RPC -.->|结果或错误| SDK
    WS -.->|实时推送| SDK
```

| 组件 | 职责 |
|---|---|
| Flutter Repository | 定义业务方法、请求参数和返回类型。ViewModel 管理列表分页、选中会话和活跃执行 |
| WebView SDK 与 JS Bridge | SDK 提供 Promise 和事件订阅。宿主按页面实例校验能力、转发请求、过滤事件 |
| Dart Gateway SDK | 管理目标设备、认证、HTTP 请求、错误解析、WebSocket 连接和重连 |
| Dispatcher | 按 `method` 查找注册项，校验调用权限和 `params`，统一封装结果或错误 |
| 领域方法 | 检查会话、执行和工具调用的归属，调用已有的 Store、Runner 或业务模块 |
| Agent Runtime | 负责执行、上下文、工具和审批。EventBus 分配 Run 内序号，事务提交后发布事件 |

每个方法只注册一次，注册项包含 `schema`、`permission` 和 `handler`。例如 `thread.list` 使用分页参数校验和 `thread.read` 权限，处理函数调用 `threadStore.list`。SDK 的通用传输接口无需为每个方法再声明一层转发函数。

## 2. 通信约定

| 入口 | 用途 |
|---|---|
| `POST /api/rpc` | JSON-RPC 2.0 请求与响应。用于查询、写入、执行控制和事件回放 |
| `WebSocket /api/events` | 认证后推送有权接收的 `ZoraEvent`。客户端通过同一设备的 HTTP 入口发送业务请求 |
| `GET /health`、`GET /version` | 保留现有运行状态和版本查询 |

### 2.1 请求与响应

请求与响应遵循 [JSON-RPC 2.0](https://www.jsonrpc.org/specification)，使用 `Content-Type: application/json`。所有请求、成功响应和错误响应均包含 `"jsonrpc": "2.0"`。

- Zora SDK 为每次业务调用生成非空字符串 `id`。`method` 使用 `领域.动作` 命名。业务方法使用具名参数，`params` 为对象，无入参时可省略。
- 响应原样返回请求的 `id`，`result` 与 `error` 必须且只能出现一个。解析失败或无法确定请求 ID 时，错误响应使用 `id: null`。
- 省略 `id` 的有效请求属于 JSON-RPC 通知，服务端不发送 RPC 回执。Zora SDK 发起的业务调用均携带 `id`。WebSocket 的 `ZoraEvent` 使用单独的事件信封。
- RPC 业务字段使用 camelCase。SQLite 列名和现有 `ZoraEvent` 信封、事件载荷沿用 snake_case。`runId` 与事件中的 `run_id` 指向同一个 UUID。
- HTTP 状态码按第 3 节的网关约定映射。成功返回 200。SDK 在非成功状态下也解析 JSON-RPC 错误响应，保留协议错误码和业务错误码。

### 2.2 会话列表

请求第一页，每页一条，便于展示完整响应。

```json
{
  "jsonrpc": "2.0",
  "id": "req_list_01",
  "method": "thread.list",
  "params": { "page": 1, "pageSize": 1 }
}
```

```json
{
  "jsonrpc": "2.0",
  "id": "req_list_01",
  "result": {
    "threads": [
      {
        "id": "550e8400-e29b-41d4-a716-446655440000",
        "title": "整理下载目录",
        "createdAt": 1779990000000,
        "updatedAt": 1780000000000,
        "activeRunId": null,
        "latestRunId": "3d70d5a7-8fea-4c24-a645-9436eaff9bdd",
        "latestRunSeq": 2,
        "status": "completed",
        "modelId": "mock-backend"
      }
    ],
    "page": 1,
    "pageSize": 1,
    "hasMore": true
  }
}
```

| 字段 | 方向 | 约定 |
|---|---|---|
| `page` | 请求、响应 | 正整数，从 1 开始，默认 1 |
| `pageSize` | 请求、响应 | 1 至 100 的整数，默认 30。响应回显本次请求的页大小 |
| `hasMore` | 响应 | 还有下一页时为 `true`。空页返回空数组和 `false` |

会话按 `updated_at DESC, id DESC` 排序。查询跳过 `(page - 1) * pageSize` 条，读取 `pageSize + 1` 条。多出的一条只用于判断 `hasMore`。无需查询总条数或返回游标。

客户端在加载成功后更新页码。`hasMore` 为真且没有在途请求时才加载下一页。列表变动会改变分页位置，客户端按会话 ID 去重，刷新时从第一页重新获取。普通列表分页不提供跨页快照。

## 3. 协议错误码与业务错误码

按 [JSON-RPC 2.0 第 5.1 节](https://www.jsonrpc.org/specification#error_object)，`error.code` 必须是整数，`error.data` 可由服务端自定义。Zora 要求网关产生的每个错误都在 `error.data.code` 中附带稳定的语义字符串。

| 字段 | 类型 | 用途 |
|---|---|---|
| `error.code` | integer | JSON-RPC 错误类别，使用标准错误码或服务端定义的整数码 |
| `error.message` | string | 简短可读的错误说明，可本地化 |
| `error.data.code` | string | 业务错误码，使用大写英文单词和下划线，供客户端判断具体原因 |
| `error.data` 的其余字段 | 按错误定义 | 可选的处理上下文，例如 `activeRunId`、`field`、`expectedSeq` |

当同一会话已有活跃 Run，`run.create` 返回 HTTP 409。

```json
{
  "jsonrpc": "2.0",
  "id": "req_run_02",
  "error": {
    "code": -32004,
    "message": "当前会话已有正在执行的任务",
    "data": {
      "code": "THREAD_BUSY",
      "threadId": "550e8400-e29b-41d4-a716-446655440000",
      "activeRunId": "3d70d5a7-8fea-4c24-a645-9436eaff9bdd"
    }
  }
}
```

当 `pageSize` 为 0，`thread.list` 返回 HTTP 400。

```json
{
  "jsonrpc": "2.0",
  "id": "req_list_02",
  "error": {
    "code": -32602,
    "message": "每页数量应在 1 到 100 之间",
    "data": {
      "code": "INVALID_PARAMS",
      "field": "pageSize",
      "min": 1,
      "max": 100
    }
  }
}
```

### 3.1 错误映射

前五类使用标准 JSON-RPC 错误码。`-32001` 至 `-32004` 由 Zora 在规范预留的服务端错误范围内定义。HTTP 状态码只描述本次 HTTP 调用的结果。

| `error.code` | `error.data.code` | HTTP | 含义与处理 |
|---|---|---|---|
| -32700 | `INVALID_JSON` | 400 | 请求体无法解析为 JSON |
| -32600 | `INVALID_REQUEST` | 400 | 请求结构不符合规范，例如版本错误或 `method` 缺失 |
| -32601 | `METHOD_NOT_FOUND` | 404 | 方法未注册 |
| -32602 | `INVALID_PARAMS`、`UNSUPPORTED_REPLAY_VERSION` | 400 | 参数校验失败或回放版本不支持，`error.data.field` 指明字段 |
| -32603 | `INTERNAL_ERROR` | 500 | 服务端未预期错误，响应中隐藏堆栈、SQL 和凭据 |
| -32001 | `UNAUTHENTICATED` | 401 | 调用身份缺失或失效，需要重新认证 |
| -32002 | `FORBIDDEN` | 403 | 身份已确认，缺少方法或目标资源权限 |
| -32003 | `THREAD_NOT_FOUND`、`RUN_NOT_FOUND` | 404 | 指定的会话或执行不存在 |
| -32003 | `APPROVAL_NOT_FOUND` | 404 | 执行、工具调用与审批没有匹配的待处理记录 |
| -32004 | `THREAD_ALREADY_EXISTS`、`RUN_ALREADY_EXISTS` | 409 | 创建时传入的 ID 已存在。查询已有记录，避免重复执行 |
| -32004 | `THREAD_BUSY` | 409 | 同一会话已有活跃执行，包括暂停和等待审批 |
| -32004 | `INVALID_RUN_STATE` | 409 | 当前状态不允许所请求的控制操作 |
| -32004 | `CURSOR_AHEAD`、`HISTORY_GAP` | 409 | 回放起点超出可用范围或历史不连续，详见第 5 节 |

### 3.2 SDK 错误处理

Dart 与 TypeScript SDK 向业务层提供相同的异常字段。`rpcCode` 取自 `error.code`，`code` 取自 `error.data.code`，并保留 `message` 与 `data`。例如 `THREAD_BUSY` 和 `RUN_ALREADY_EXISTS` 都属于 `-32004`，前者可定位到正在执行的任务，后者应核对已创建的执行记录。

客户端优先按业务码处理。缺少业务码时按 `rpcCode` 处理，未知错误码按通用失败处理并保留原值。禁止解析 `message` 做业务判断。连接失败或请求超时时，SDK 使用 `CONNECTION_FAILED` 或 `TIMEOUT`，`rpcCode` 为 `null`。请求 ID 只用于关联，网络超时后不能据此断定写入失败或自动重发 `run.create`。

## 4. 业务方法

`threadId`、`runId`、`messageId`、`eventId`、`toolCallId` 使用 UUID v4。换轮时沿用 `threadId`，分配新的 `runId`。审批和恢复操作沿用当前执行的标识。

| 方法 | `params` | `result` |
|---|---|---|
| `thread.create` | `threadId?`、`title?` | 创建的 Thread |
| `thread.list` | `page?`、`pageSize?` | `threads` 及分页字段 |
| `thread.rename` | `threadId`、`title` | 更新后的 Thread |
| `thread.delete` | `threadId` | `threadId`、`deleted` |
| `thread.messages` | `threadId`、`page?`、`pageSize?` | `messages` 及分页字段。每条消息包含 `runSeq`。第一页取最新消息，页内按轮次升序、同轮按写入顺序展示 |
| `run.create` | `threadId`、`runId`、`input`、`modelId?`、`privacyMode?`、`skillSelection?` | `threadId`、`runId`、`runSeq`、`status`，表示已受理 |
| `run.list` | `threadId`、`page?`、`pageSize?` | `runs` 及分页字段，每条记录包含 `runSeq`，按该值降序排列 |
| `run.cancel`、`run.pause`、`run.resume` | `runId` | `runId`、`status` |
| `run.model.set` | `runId`、`modelId` | `runId`、`modelId` |
| `approval.list` | `page?`、`pageSize?` | `approvals` 及分页字段，仅包含待处理记录 |
| `approval.resolve` | `runId`、`toolCallId`、`approvalId`、`decision` | `approvalId`、`status` |
| `events.replay` | `runId`、`replayVersion`、`fromSeq?`、`throughSeq?`、`limit?` | 一页原始事件和回放进度 |

`run.create` 的 `input` 是非空内容数组。首次发送可由该请求同时创建会话。删除会话时先取消活跃执行，再由 SQLite 级联删除关联记录。工具已经开始执行时可取消，暂停请求返回 `INVALID_RUN_STATE`。

其余方法按 `model`、`skill`、`memory`、`device`、`security` 等领域注册。沿用现有工具审批和安全策略，网关不接管 Agent Loop。

## 5. 实时事件与回放

### 5.1 先订阅，再创建执行

```mermaid
sequenceDiagram
    participant UI as Flutter 或授权页面
    participant SDK as Dart Gateway SDK
    participant GW as Bun Gateway
    participant RT as Agent Runtime
    SDK->>GW: 建立并认证 /api/events
    GW-->>SDK: 订阅就绪
    UI->>SDK: run.create(threadId, runId, input)
    SDK->>GW: POST /api/rpc
    GW->>RT: 创建单轮执行并启动
    RT-->>GW: 已受理，返回 threadId、runId 和 runSeq
    par HTTP 结果
        GW-->>SDK: result
        SDK-->>UI: 此次提交已受理
    and WebSocket 事件
        RT-->>GW: EventBus 发布已提交事件
        GW-->>SDK: run.started / message.* / run.completed
        SDK-->>UI: 按 runId 分发，按 messageId 拼接
    end
```

客户端在提交前生成 `runId`，使先于 HTTP 响应到达的事件也能归入正确的执行。收到受理结果时保留已有事件和终态。若提交超时，按 `threadId` 查询 `run.list` 并核对原 `runId`，已有执行直接接续回放。

- **请求被拒绝**　HTTP 返回 `error`。例如 `THREAD_BUSY` 不会给已有执行追加 `run.failed`。
- **受理后执行失败**　Runtime 在对应执行上发布 `run.failed`，失败原因使用语义字符串 `payload.code`。客户端按执行终态结束生成状态。
- **执行事件**　`run.started` 的 `seq` 为 1。用户与助手各自发布 `message.started`、`message.delta`、`message.completed`。工具和审批使用 `tool.*`、`approval.*`，终态为 `run.completed`、`run.failed` 或 `run.cancelled`。
- **会话通知**　`thread.created`、`thread.renamed`、`thread.deleted`、`thread.history_removed` 使用 `seq = 0`，只在提交后推送给有权访问的客户端。此类通知不推进 Run 的回放进度，重连后刷新会话和待审批列表。

### 5.2 Replay V2

`events.replay` 通过 HTTP 返回一页结果，仅发给请求方。继续使用 [Replay V2 的连续序号和固定上界](event-protocol.md#111-replay-v2-分页与高水位确认)。这里的 `limit` 控制事件批量，`page` 和 `pageSize` 只用于普通列表。

```json
{
  "jsonrpc": "2.0",
  "id": "req_replay_01",
  "method": "events.replay",
  "params": {
    "runId": "3d70d5a7-8fea-4c24-a645-9436eaff9bdd",
    "replayVersion": 2,
    "fromSeq": 7,
    "limit": 1
  }
}
```

```json
{
  "jsonrpc": "2.0",
  "id": "req_replay_01",
  "result": {
    "runId": "3d70d5a7-8fea-4c24-a645-9436eaff9bdd",
    "events": [
      {
        "schema_version": "zora.event.v1",
        "event_id": "2339585a-9fb5-4103-b3ce-842428a201c9",
        "thread_id": "550e8400-e29b-41d4-a716-446655440000",
        "run_id": "3d70d5a7-8fea-4c24-a645-9436eaff9bdd",
        "run_seq": 2,
        "seq": 7,
        "type": "message.delta",
        "source": "agent",
        "scope": "local",
        "created_at": 1779999999000,
        "payload": {
          "message_id": "81d1fcc4-7a15-4f48-9c20-cde472c49831",
          "role": "assistant",
          "delta": "好"
        }
      }
    ],
    "fromSeq": 7,
    "throughSeq": 9,
    "highWatermark": 9,
    "lastReturnedSeq": 7,
    "nextFromSeq": 8,
    "returnedCount": 1,
    "hasMore": true
  }
}
```

1. 先恢复事件订阅，再从每个 Run 最后连续处理的 `seq + 1` 开始补拉。`fromSeq` 包含起点，默认 1。`limit` 默认 500，上限 1000。
2. 第一页省略 `throughSeq`，服务端在同一读快照内以当前最大已提交序号确定上界。后续请求始终携带首次返回的 `throughSeq`，并使用 `nextFromSeq`。上例下一次请求的范围是 8 到 9。
3. SDK 将回放页标记为历史来源，与实时流交给同一个 reducer。保留原 `event_id` 去重，按 `run_id + seq` 处理连续事件，按 `message_id` 拼接正文。合并历史消息时按 `run_seq` 排列轮次，已完成消息使用数据库正文，流式消息保留实时增量。当前执行由 `activeRunId` 确定。历史事件不重复触发实时提醒。
4. 空历史或已追平时返回 `events: []`、`returnedCount: 0`、`hasMore: false`。遇到缺口时返回 `HISTORY_GAP`，`error.data` 提供 `expectedSeq`、`actualSeq` 和本页已验证的连续 `events`。只处理该前缀，停止自动翻页，禁止越过缺口。

## 6. Flutter 与 WebView 接入

### Flutter

业务 Repository 提供类型化调用。Dart SDK 统一实现 `request` 并暴露 `Stream<ZoraEvent>`。列表查询由 ViewModel 等待结果，实时事件继续通过 EventReducer 归约。

```dart
Future<ThreadPage> list({int page = 1, int pageSize = 30}) {
  return gateway.request<ThreadPage>(
    'thread.list',
    params: {'page': page, 'pageSize': pageSize},
    decode: ThreadPage.fromJson,
  );
}
```

### WebView

以下示例面向获得会话读取权限的页面。宿主通过现有 [JS Bridge](../apps/zora_flutter/lib/workspace_host/plugin_bridge.dart) 转发请求，网页无需持有服务地址、设备密钥或原生连接。

```ts
const result = await zora.gateway.request("thread.list", {
  page: 1,
  pageSize: 30
});

const unsubscribe = zora.gateway.on("message.delta", event => {
  appendText(event.payload.message_id, event.payload.delta);
});
```

桥接层用页面实例和 `request_id` 关联 Promise，Dart SDK 为对应的 HTTP 请求分配独立 `id`。宿主只把结果或错误交还原实例。页面卸载时调用 `unsubscribe()`，释放订阅和待处理请求。

### 权限边界

- HTTP 请求和 WebSocket 握手分别认证，绑定同一调用身份与目标设备。即使连接来自本机，也要验证宿主凭据。身份由服务端确认，拒绝通过 `params` 自报管理权限。
- 已配对设备沿用[现有访问规则](../core/zora_agent/src/devices/access.ts)。远程发起执行仍由宿主构造签名的 `device.command` 信封，覆盖 `threadId` 和 `runId`。撤销配对后，拒绝新请求并关闭该设备的订阅。
- WebView 默认无权访问聊天数据。Bridge 按实例检查方法、资源和订阅范围，服务端按受限身份再次校验。`events.replay` 与实时订阅使用相同的数据权限。
- 保持[内置翻译插件](../packages/plugin-sdk/README.md)的动作白名单、一次性挑战和任务隔离。插件回调只投递到发起任务的实例。切换传输时，插件挑战和技能导入预览继续绑定发起者的已认证会话，断开后失效。

## 7. 从当前实现切换

| 现状 | 目标 |
|---|---|
| [Bun 入口](../core/zora_agent/src/index.ts) 通过 WebSocket 接收 `type + payload` 命令 | `src/gateway/` 负责 HTTP、事件连接、认证与分发，`methods/` 按领域注册 |
| [AgentClient](../apps/zora_flutter/lib/agent_client/agent_client.dart) 为每个方法提供发送函数 | Flutter `lib/gateway/` 负责通用传输，业务参数和解码留在各领域 Repository |
| `thread.list` 返回全部记录，`thread.messages` 使用 `before_id` | 普通列表统一使用 `page`、`pageSize` 和 `hasMore` |
| 列表通过 `thread.list_response` 等管理事件返回，回放逐帧发送后附回执 | HTTP 返回查询结果与回放页，移除对应的 WebSocket 响应事件 |
| [内置页面 SDK](../packages/plugin-sdk/zora.js) 只提供受限的翻译能力 | 在 `packages/plugin-sdk/` 增加受控的通用调用和订阅，按实例授权 |

在同一次破坏性更新中切换服务端、Flutter、WebView SDK 和相关测试，删除旧业务命令入口及响应分支。保留现有数据库、Thread 与 Run 模型和持久化事件，无需重建会话表。

### 验收清单

- [ ] Flutter 与授权 WebView 调用同一 `thread.list`，覆盖首页、末页和空页。单次查询只收到一条 HTTP 响应。
- [ ] 所有请求和响应包含 `"jsonrpc": "2.0"`。错误响应的 `error.code` 是整数，`error.data.code` 是语义字符串。成功与错误响应互斥。
- [ ] 无效页码返回 `-32602` 和 `INVALID_PARAMS`。同一 Thread 并发提交和重复 Run ID 均返回 `-32004`，SDK 分别识别 `THREAD_BUSY` 与 `RUN_ALREADY_EXISTS`。
- [ ] 交换 HTTP 受理结果与首个 WebSocket 事件的到达顺序，客户端仍正确关联执行，用户消息只显示一次。
- [ ] 断线时产生新事件，重连后跨页补拉。重复事件不重复渲染，缺口前的事件可用，游标不得越过缺口。
- [ ] 设备撤销后无法继续订阅。未授权插件无法查询、回放或收到其他会话事件。关闭 WebView 不影响 Flutter 自身的订阅。
