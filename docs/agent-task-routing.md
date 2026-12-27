# 任务路由 × 思考开关 × 厂商适配 方案

> 本文保留早期分层路由的设计记录。当前实现已移除自然语言规则分类，统一使用聊天模型。执行范围、调用预算和恢复规则见 [Agent Loop §3.1](agent-loop.md#31-意图识别与本轮权限)。

日期：2026-07-19  
状态：设计稿 v0.1（在现有 Agent Loop / Model Router 上增量，不推翻 v0.2 loop）  
关联：`docs/agent-loop.md`、`docs/event-protocol.md`、`core/zora_agent/src/models/`

---

## 1. 目标

解决：

1. **闲聊（如 `hi`）不应出现「推理」卡**，也不应走完整 ReAct 工具环。  
2. **复杂任务**才进入 tool-calling ReAct，并按需开启思考。  
3. **新增模型**时登记能力：是否支持 API 关闭/调节思考。  
4. **不同厂商**请求体、字段名不同 → 统一适配层，Agent Loop 只认抽象能力。

一句话：

```text
Route(simple|complex) + ModelCapability(thinking) + VendorAdapter → 一次调用策略
```

---

## 2. 现状（基线）

| 模块 | 现状 |
|------|------|
| Agent Loop | 单一路径：`while` 内调模型 → final / tool；无 simple/complex 路由 |
| 模型配置 | `modelEndpoints`：name / endpoint / apiKey / modelId / isActive |
| 适配 | 几乎一律 `OpenAICompatibleBackend`（chat/completions + 少量 Anthropic 分支） |
| 思考 | 流里有 `reasoning` 就 `emit reasoning.*`；Mock 固定发 reasoning；请求侧**无**关思考参数 |
| 新增模型 UI/API | `model.add` 仅 name、endpoint、api_key、model_id |

---

## 3. 总体架构

```text
                    ┌─────────────────────────────────────┐
  run.create        │           Agent Runner              │
       │            │  1) TaskRouter → simple | complex   │
       ▼            │  2) 查 Active ModelCapability       │
  TaskRouter        │  3) 生成 InferencePolicy            │
       │            │  4) backend.generateStream(policy)  │
       ▼            └──────────────┬──────────────────────┘
  InferencePolicy                   │
  { mode, tools, thinking }         ▼
                          VendorAdapter (按 provider)
                          OpenAI | Anthropic | Gemini | Mock | Generic
                                   │
                                   ▼
                          HTTP body / stream parse
                                   │
                                   ▼
                          ModelStreamEvent { text?, reasoning?, toolCall? }
                                   │
                                   ▼
                          EventBus → Flutter
```

原则：

- **Runner 不写厂商 if/else**；只传 `InferencePolicy`。  
- **Adapter 不决定 simple/complex**；只落实「能不能关思考、怎么关」。  
- **Flutter 仍只消费事件**；simple 路径默认不产生 `reasoning.*`。

---

## 4. 模型能力字段（新增模型时保留）

### 4.1 概念字段

在「新增 / 编辑模型」时持久化（DB + `model.list_response` + Flutter 表单）：

| 字段 | 类型 | 说明 |
|------|------|------|
| `provider` | enum | 厂商/协议族，见 §5 |
| `supports_disable_thinking` | bool | **是否支持通过 API 关闭思考**（用户勾选或探测） |
| `supports_thinking` | bool | 是否具备思考/reasoning 能力（可与上一项独立） |
| `thinking_control` | enum | 控制方式：`none` \| `openai_effort` \| `anthropic_thinking` \| `ollama_think` \| `custom` |
| `thinking_off_value` | string? | 关闭时写入的取值，如 `"none"` / `"false"`（厂商相关） |
| `default_thinking` | enum | 默认：`off` \| `auto` \| `on`（未路由覆盖时） |

说明：

- `supports_disable_thinking = false`：无法在 API 层关掉（或未知）→ 见 §5.4：simple 时 **prompt 注入「无需思考」** + 解析层丢弃 reasoning 流。  
- `supports_thinking = false`：普通 chat，无 reasoning 字段 → 无需关、无需注入。  
- 不要假设「OpenAI 兼容」= 同一套 thinking 参数。

### 4.2 与现有表扩展（建议）

`model_endpoints` 增量列（名称可按 drizzle 风格调整）：

```text
provider                 TEXT NOT NULL DEFAULT 'openai_compatible'
supports_thinking        INTEGER NOT NULL DEFAULT 0
supports_disable_thinking INTEGER NOT NULL DEFAULT 0
thinking_control         TEXT NOT NULL DEFAULT 'none'
thinking_off_value       TEXT
default_thinking         TEXT NOT NULL DEFAULT 'off'
```

`model.add` / `model.update` payload 增加上述字段；旧客户端省略时用默认值。

**硬性规则：测试通过前不得写入 DB（`model.add` 拒绝未带有效 probe 结果的请求）。** 见 §4.4 / §8.3。

### 4.3 UI（新增模型）

```text
厂商/协议： [ OpenAI / Anthropic / Gemini / Ollama / 智谱 / DeepSeek / 通义 / Kimi / MiniMax / OpenAI 兼容 / Mock / 其他 ]
Endpoint：  [ https://... ]
API Key：   [ **** ]
模型 ID：   [ gpt-4o-mini / ... ]

思考能力（可先选手填默认，点「测试」后以嗅探结果为准并可覆盖）
  ☑ 模型支持思考/reasoning 输出
  ☑ 支持通过 API 关闭思考
  控制方式： [ 下拉：与厂商联动默认 ]
  关闭取值： [ 如 none / 自动填 ]
默认思考： ( ) 关  ( ) 自动  ( ) 开

              [ 测试连接与能力 ]     ← 必点
状态：未测试 | 测试中… | 通过 ✓ | 失败 ✗（原因）
嗅探摘要：连通 ✓ · 流式 ✓ · 思考输出 ? · 可关思考 ?

              [ 添加 ]  ← 仅「测试通过」后可点，否则 disabled
```

选择 `provider` 后 **预填** `thinking_control` / `thinking_off_value` / 两个 bool 的推荐值；**「测试」** 用真实请求嗅探并回填能力字段。

### 4.4 添加门禁：先 Test，通过才可 Add

```text
填写表单
  → 用户点「测试」
  → Runtime model.test / model.probe（不落库）
  → 展示结果 + 回填 supports_* / thinking_control
  → 全部必测项通过
  → 「添加」可点
  → model.add 携带 probe_token 或完整 probe 快照
  → 服务端校验 probe 有效且通过 → 才 insert
```

| 规则 | 说明 |
|------|------|
| 未测试 | 「添加」disabled；`model.add` 返回 `PROBE_REQUIRED` |
| 测试失败 | 「添加」disabled；展示错误（401/超时/模型不存在等） |
| 测试过期 | probe 结果超过 TTL（建议 10–30 min）或关键字段被用户改过 → 需重测 |
| 关键字段变更 | endpoint / api_key / model_id / provider 任一变更 → 状态回到「未测试」 |
| 能力勾选变更 | 仅改 supports_* 展示：建议提示「已改能力，建议重测」；**实现选严**：改 capability 也需重测 |

Mock 本地后端：测试恒通过，嗅探结果固定（如无云端思考开关）。

---

## 5. 厂商适配（Vendor Adapter）

### 5.1 Provider 枚举

```text
# 通用 / 国际
mock
openai              # OpenAI 官方
openai_compatible   # 通用 OpenAI 兼容网关
anthropic
gemini
ollama
custom

# 中国主流厂商（多为 OpenAI 兼容 HTTP，思考开关以各家文档为准）
zhipu               # 智谱 GLM
deepseek            # DeepSeek
qwen                # 通义千问 / 阿里云 DashScope
moonshot            # 月之暗面 Kimi
minimax             # MiniMax
```

### 5.2 统一请求策略（Runner → Adapter）

```ts
type TaskComplexity = "simple" | "complex";

type ThinkingMode = "off" | "on" | "auto";

interface InferencePolicy {
  complexity: TaskComplexity;
  /** 本轮是否允许工具协议（complex 默认 true） */
  allowTools: boolean;
  /** 本轮期望的思考：off | on | auto */
  thinking: ThinkingMode;
  /** 来自模型配置的能力快照 */
  capability: {
    provider: string;
    supportsThinking: boolean;
    supportsDisableThinking: boolean;
    thinkingControl: string;
    thinkingOffValue?: string;
  };
}
```

### 5.3 Adapter 职责

每个 Adapter 实现：

```text
buildRequest(messages, policy) → HTTP body + headers + url
parseStream(chunk) → ModelStreamEvent
```

| Provider | 关闭思考（policy.thinking=off） | 开启思考（on） |
|----------|--------------------------------|----------------|
| **openai** | `reasoning: { effort: "none" }` 等；不支持则降级 | `effort: low/medium/high` |
| **openai_compatible** | 自定义字段或丢弃 reasoning | 透传网关字段 |
| **anthropic** | 不传 `thinking` | `thinking: { type: "enabled", budget_tokens: N }` |
| **gemini** | 关闭 thinking config | 启用 thinking |
| **ollama** | `think: false` | `think: true` |
| **zhipu** | 按智谱文档关闭思维链/思考开关 | 开启思考 |
| **deepseek** | 用非 R1/普通 chat，或按 API 关闭 thinking（以文档为准） | DeepSeek-R1 等；流式可能带 `reasoning_content` |
| **qwen** | DashScope/兼容接口关闭 enable_thinking 类参数（以文档为准） | 开启思考模式 |
| **moonshot** | 按 Kimi 文档；多走兼容网关 | 思考模式若提供则开 |
| **minimax** | 按 MiniMax 文档关闭深度思考；无则丢弃 reasoning 流 | 有则开 |
| **mock** | 不 yield reasoning | 可 yield 短摘要 |
| **custom** | 用户映射 off | 用户映射 on |

> 国内厂商参数名变更快，实现时以**当前官方 API 文档**为准；枚举只保证产品侧可选与 Adapter 分发入口。

### 5.4 降级矩阵（能力不足时）

| 期望 thinking | complexity | supports_disable | supports_thinking | 行为 |
|---------------|------------|------------------|-------------------|------|
| off | simple | true | * | **API 关思考**；无需 prompt 注入 |
| off | simple | false | true | **无法 API 关** → ① **prompt 拼装「无需思考」类提示**（§5.5）；② 解析层仍 **丢弃 reasoning，不 emit**；日志 `thinking_prompt_suppress` |
| off | simple | * | false | 普通 chat：无操作 |
| off | complex | true | * | API 关思考 |
| off | complex | false | true | 可选同样 prompt 注入；+ 丢弃 reasoning 流 |
| on | * | * | false | 无法开 → 当普通 chat |
| on | * | * | true | 按厂商开思考 |
| auto | * | * | * | complex→倾向 on；simple→off（走 simple 行） |

**产品保证（simple 路径）：**

```text
1. 能 API 关 → 关
2. 不能 API 关 → system/user 侧注入「无需思考、直接回答」
3. 即使模型仍返回 reasoning → 不发布 reasoning.* → UI 无推理卡
```

### 5.5 simple + 无法关思考：Prompt 注入（方案修改）

**触发条件（同时满足）：**

```text
policy.complexity == "simple"
AND policy.thinking == "off"
AND capability.supportsThinking == true
AND capability.supportsDisableThinking == false
```

**不触发：** 已 API 关闭成功、或不支持思考的普通模型（避免多余噪音）。

**注入位置（推荐）：** `ContextBuilder.buildSimple()` 在 system 末尾追加独立段落（比塞进 user 更稳，且不污染用户原文）。

**标准文案（可 i18n / 配置）：**

```text
[Task mode: simple]
Do not use chain-of-thought, deep thinking, or internal reasoning modes.
Reply with the final answer only. Be brief. No planning monologue.
若你具备「深度思考 / 思维链」能力，请对本轮关闭或跳过；无需思考，直接给出简短最终回复。
```

中文精简版（二选一或并用中英，视主语言）：

```text
【简单任务】无需深度思考、无需推理过程，直接简短回答用户。不要输出思考步骤。
```

**实现要点：**

| 项 | 约定 |
|----|------|
| 谁拼装 | `ContextBuilder` / Runner 在组 `ModelRequest.messages` 时，**不是** VendorAdapter 私自改文案 |
| 与 API | 先尝试 Adapter 关思考；仅 `supports_disable_thinking=false` 时加本段 |
| 与丢弃流 | 注入是「劝模型少想」；丢弃 `reasoning.*` 是「展示兜底」；**两者都做** |
| complex | 默认不加此段；若 complex 且强制 thinking=off 且无法 API 关，可复用同一模板（可选） |
| 可观测 | policy 快照带 `prompt_suppress_thinking: true`，便于 Debug |

**示例（simple + DeepSeek-R1 类、无法关 API）：**

```text
system: <SIMPLE_SYSTEM>
        + 【简单任务】无需深度思考…直接简短回答
messages: …用户 hi
→ 期望：直接寒暄，无长 reasoning；若仍有 reasoning_content → 不 emit
```

---

## 6. 任务路由（simple / complex）

### 6.1 位置

在 `executeRun` 进入主 `while` **之前**（且非 resume 中途：无 pending tool、无未消化 observation 时）：

```text
route = TaskRouter.classify(state)
emit step.started/finished task_route（可选，便于 Debug）
policy = buildInferencePolicy(route, activeModel.capability)
if simple → executeDirectAnswer(policy)  // 单次模型，无 tool 环
if complex → existing ReAct while(true) with policy
```

### 6.2 分类策略（分层）

**L1 启发式（零成本，优先）**

| 信号 | 结果 |
|------|------|
| 寒暄/身份：`hi` `你好` `谢谢` `你是谁` 等 | simple |
| 工具形态：`read/write/run/file./shell.`、明确系统操作词 | complex |
| 已激活 skill / 已有 tool observation | complex |
| 空输入 | simple |

**L2 模型路由（可选，灰区）**

仅当 L1 返回 `unknown` 且配置 `route.use_model=true`：

```text
system: 只输出 {"complexity":"simple"|"complex","reason":"..."}
thinking: 强制 off（省钱）
```

失败则 **default = simple**（偏安全：少误调工具；真要工具会在直答失败后由用户重试或二次 escalate）。

**L3 运行时升级**

simple 路径中若模型仍吐出 **tool_call** → 升级为 complex，进入现有 `handleToolCall` + loop（安全网）。

### 6.3 与 InferencePolicy 绑定

| complexity | allowTools | thinking（默认） |
|------------|------------|------------------|
| **simple** | false | **off**（硬性） |
| **complex** | true | 模型 `default_thinking`；若 `auto` 则 on（支持时）否则 off |

用户全局设置（可选后续）：`complex_thinking: off | auto | on` 覆盖模型默认。

### 6.4 两条执行路径

**Direct（simple）**

```text
context: 无 tool 协议 system（纯助手）
  + 若 supports_disable_thinking=false 且 supports_thinking：追加「无需思考」段（§5.5）
generateStream(policy.thinking=off)  // 能 API 关则关
只接受 final 文本（忽略/升级 tool）；丢弃 reasoning 流
completeRun
```

**ReAct（complex）**

```text
现有 while 环
context: 带 tool 协议
thinking 按 policy
final → complete；tool → policy/approval → observation → continue
```

---

## 7. 事件与 UI 约定

| 路径 | reasoning.* | tool.* | 说明 |
|------|-------------|--------|------|
| simple | **不发**（即使解析到也丢弃） | 无（除非升级） | 解决 `hi` 出推理卡 |
| complex + thinking off | 不发 | 有 | 复杂但不想展示思考 |
| complex + thinking on | 有则发 | 有 | 完整 agent |

可选 Debug 事件（不进主时间线也可只打日志）：

```text
step.finished task_route { complexity, source, reason }
model.policy { thinking, allowTools, provider, degraded?: "drop_reasoning" }
```

Flutter：

- 无 `reasoning.*` → 无推理卡（已满足）。  
- 无需为 simple 特判文案；关键在 Runtime 不发。

---

## 8. API / 命令面变更

### 8.1 `model.add` / `model.update`

```json
{
  "name": "My Claude",
  "endpoint": "https://api.anthropic.com",
  "api_key": "...",
  "model_id": "claude-sonnet-4-...",
  "provider": "anthropic",
  "supports_thinking": true,
  "supports_disable_thinking": true,
  "thinking_control": "anthropic_thinking",
  "thinking_off_value": null,
  "default_thinking": "auto"
}
```

### 8.2 `model.list_response`

每项带回上述能力字段，供设置页展示「可关闭思考」「厂商」。

### 8.3 `model.test`（嗅探，必经；不落库）

新增模型流程的 **强制前置**。只探测、不写入 `model_endpoints`。

**请求示例：**

```json
{
  "command_id": "cmd_test_1",
  "type": "model.test",
  "payload": {
    "name": "My GLM",
    "provider": "zhipu",
    "endpoint": "https://open.bigmodel.cn/api/paas/v4",
    "api_key": "...",
    "model_id": "glm-4-flash",
    "thinking_control": "custom",
    "thinking_off_value": null
  }
}
```

**探测步骤（顺序，可并行部分）：**

| 步骤 | 做什么 | 通过条件 | 失败 |
|------|--------|----------|------|
| **T1 连通** | 按 provider 发最小 chat/completions（或 messages）非流或短流 | HTTP 2xx，能解析出助手文本 | 认证失败 / 404 模型 / 超时 / TLS |
| **T2 流式** | `stream: true` 收至少 1 个 delta | 能拼出非空 final 或 delta | 流中断、非 SSE 格式 |
| **T3 思考输出**（可选增强） | 默认参数下一句简单题，看是否出现 reasoning/thinking 字段 | 记录 `supports_thinking` 嗅探值 | 不因此失败（很多模型无思考） |
| **T4 关思考** | 若 provider 有关闭参数：带 off 再请求一次 | 请求被接受 **或** 明确 4xx unsupported | **不因「关不掉」而整体失败**；只把 `supports_disable_thinking=false` |
| **T5 简单任务模拟**（推荐） | 用 simple system +「无需思考」提示发 `hi` | 返回正常短文本 | 计入失败（连通类） |

**通过定义（产品）：**

```text
必过：T1 + T2（+ T5 若启用）
能力结果：T3/T4 只写 capability，不挡「测试通过」
  例外：用户强制勾选 supports_disable_thinking=true 但 T4 证明 API 拒绝关思考参数
        → 测试警告或失败（实现选：警告 + 自动改勾选为 false，仍可添加）
```

**响应示例：**

```json
{
  "type": "model.test_response",
  "payload": {
    "ok": true,
    "probe_id": "probe_01H...",
    "expires_at": 1720001800000,
    "latency_ms": 842,
    "checks": {
      "connectivity": { "ok": true },
      "streaming": { "ok": true },
      "sample_reply": "你好！…",
      "thinking_observed": false,
      "disable_thinking": {
        "ok": true,
        "supported": false,
        "detail": "no disable param accepted"
      }
    },
    "capability": {
      "provider": "zhipu",
      "supports_thinking": false,
      "supports_disable_thinking": false,
      "thinking_control": "none",
      "default_thinking": "off"
    }
  }
}
```

失败时 `ok: false`，`error: { code, message }`（如 `UNAUTHORIZED` / `MODEL_NOT_FOUND` / `TIMEOUT` / `STREAM_INVALID`）。

### 8.4 `model.add` 与 probe 绑定

```json
{
  "type": "model.add",
  "payload": {
    "name": "My GLM",
    "provider": "zhipu",
    "endpoint": "...",
    "api_key": "...",
    "model_id": "glm-4-flash",
    "probe_id": "probe_01H...",
    "capability": { "...与 test_response 一致或用户确认后的值..." }
  }
}
```

| 校验 | 结果 |
|------|------|
| 无 `probe_id` / 内存中无此 probe | `PROBE_REQUIRED` |
| probe 已过期 | `PROBE_EXPIRED`，需重测 |
| probe 时 endpoint/key/model_id 与 add 不一致 | `PROBE_MISMATCH` |
| probe.ok != true | `PROBE_FAILED` |
| 通过 | insert + 可选 activate |

Probe 仅存 Runtime 内存（或短 TTL redis）；**不要把 api_key 写进长期 probe 日志明文**。

### 8.5 `model.list_response`

每项带回 capability 字段，并可带 `last_probe_at`（若曾重测）。

编辑已有模型改 endpoint/key 时：同样要求 **重测通过** 再 `model.update`（与 add 同门禁）。

---

## 9. 类型草案（实现时）

```ts
// models/capability.ts
export type ModelProvider =
  | "mock" | "openai" | "openai_compatible"
  | "anthropic" | "gemini" | "ollama" | "custom"
  | "zhipu" | "deepseek" | "qwen" | "moonshot" | "minimax";

export type ThinkingControl =
  | "none" | "openai_effort" | "anthropic_thinking"
  | "ollama_think" | "custom";

export interface ModelCapability {
  provider: ModelProvider;
  supportsThinking: boolean;
  supportsDisableThinking: boolean;
  thinkingControl: ThinkingControl;
  thinkingOffValue?: string;
  defaultThinking: "off" | "auto" | "on";
}

// models/policy.ts
export interface InferencePolicy {
  complexity: "simple" | "complex";
  allowTools: boolean;
  thinking: "off" | "on" | "auto";
  capability: ModelCapability;
}

// models/types.ts — 扩展
export interface ModelRequest {
  model: string;
  messages: ModelMessage[];
  temperature?: number;
  stream?: boolean;
  policy?: InferencePolicy; // 新增：Adapter 读此字段拼 body
}
```

`ModelBackend.generateStream` 签名保持；从 `request.policy` 读策略。

---

## 10. 目录建议

```text
core/zora_agent/src/
  agent/
    loop/prepare-turn.ts        # 路由与技能激活
    routing/task-router.ts      # 规则分类
    context/context-builder.ts  # 构建模型上下文
  models/
    types.ts
    capability.ts      # 默认能力表 + 校验
    policy.ts          # buildInferencePolicy()
    adapters/
      types.ts         # VendorAdapter 接口
      openai.ts
      openai_compatible.ts
      anthropic.ts
      gemini.ts
      ollama.ts
      mock.ts
      index.ts         # provider → adapter
    router.ts          # 配置 CRUD + getActiveBackend(含 capability)
```

现有 `openai.ts` 可拆为「传输」+ 迁入 `adapters/`，避免大爆炸可分 PR。

---

## 11. 端到端示例

### 11.1 用户发 `hi`

```text
TaskRouter → simple (heuristic: chitchat)
Model: supports_thinking=true, supports_disable_thinking=true, anthropic
Policy: { complexity:simple, allowTools:false, thinking:off }
Adapter: 不传 thinking
Stream: 仅 text
Events: run.started → message.* → run.completed
UI: 无推理卡 ✓
```

### 11.2 用户发 `read ./a.txt`

```text
TaskRouter → complex (heuristic: tool_intent)
Policy: { complex, allowTools:true, thinking:auto→on if supported }
Adapter: 按厂商开思考（可选）
Loop: tool_call → execute → …
```

### 11.3 简单任务 + 模型不能关思考（如部分国产思考模型）

```text
Route: simple
Policy: thinking=off, allowTools=false
supports_thinking=true, supports_disable_thinking=false
Context: SIMPLE_SYSTEM + 【简单任务】无需深度思考…直接简短回答
Adapter: 无法写关闭参数
parseStream: 丢弃 reasoning 字段（若仍有）
Events: 无 reasoning.*；有助手短回复
日志: degraded=prompt_suppress_thinking + drop_reasoning
```

### 11.4 复杂任务 + 强制 thinking=off 且不能 API 关

```text
Policy: thinking=off
supports_disable_thinking=false
可选：同样 prompt 注入「本步无需长思考」
parseStream: 丢弃 reasoning
日志: degraded=drop_reasoning
```

---

## 12. 分阶段实现

| 阶段 | 内容 | 验收 |
|------|------|------|
| **R1** | DB/API/UI 能力字段 + **`model.test` 嗅探** + **仅 probe 通过可 add** | 无测试不能添加；失败有明确错误；通过后可落库 |
| **R2** | `TaskRouter` L1 + simple Direct；丢弃 reasoning；无法关思考时 prompt「无需思考」 | `hi` 无推理卡 |
| **R3** | `InferencePolicy` + 主流 Adapter off/on | mock/兼容网关行为正确 |
| **R4** | 智谱 / DeepSeek / 通义 / Kimi / MiniMax + 国际厂商专用参数 | ✅ `adapters/thinking.ts` 分厂商 body |
| **R5** | L2 模型路由 + simple 遇 tool 升级 | ✅ 灰区 L2；simple 遇 tool 升级已有 |
| **R6** | model.update 重测门禁 | ✅ `model.update` 需 probe（同 add） |

**不在本方案：** 多 agent、Plan-and-Execute 独立规划器（可后续叠在 complex 上）。

---

## 13. 测试要点

| 用例 | 期望 |
|------|------|
| 未点测试直接 add | UI 按钮灰；API `PROBE_REQUIRED` |
| 错误 api_key 点测试 | `ok:false`，不可 add |
| 测试通过后 add | 落库成功，capability 与 probe 一致 |
| 测试后改 endpoint 再 add | `PROBE_MISMATCH` 或 UI 要求重测 |
| 新增模型带嗅探后的 `supports_disable_thinking` | list 可见 |
| `hi` + 任意模型 | route=simple；无 `reasoning.*`；有助手回复 |
| `read x` | route=complex；可出现 tool 事件 |
| simple 但模型返回 reasoning 字段 | 不 emit reasoning.* |
| simple + supports_disable=false + supports_thinking | system 含「无需思考/直接回答」类提示 |
| Anthropic adapter thinking off | body 无 thinking 键 |
| OpenAI effort none（支持时） | body 含关闭配置 |
| Mock thinking off | 无 reasoning chunk |

---

## 14. Coding Agent 约束（实现时）

```text
1. 不推翻现有 ReAct while；只在前面加 Router + Direct 分支。
2. Runner 禁止堆厂商字段；一律 InferencePolicy + Adapter。
3. simple 路径 thinking 必须 off，且禁止发布 reasoning.*。
4. supports_disable_thinking=false 且 simple 时：必须 prompt 注入「无需思考」类提示，并丢弃 reasoning 流；不要假装已 API 关闭。
5. 新增模型字段要有默认值；**model.add 必须校验未过期的成功 probe**，禁止跳过测试落库。
6. model.test 不写 endpoints 表；日志脱敏 api_key。
7. 补单测：route、policy、adapter body、probe 门禁（required/expired/mismatch）。
```

---

## 15. 小结

| 问题 | 方案要点 |
|------|----------|
| 模型能否关思考 | 配置项 + 厂商 Adapter；**添加前 test 嗅探** |
| 厂商差异 | `provider` + `thinking_control` 适配表 |
| 简单/复杂 | `TaskRouter` → Direct vs ReAct |
| `hi` 出推理 | simple + API 关 / prompt「无需思考」+ 丢弃 reasoning |
| 乱配模型 | **Test 通过才可 Add**（`model.test` + probe 门禁） |

**推荐落地顺序：R1 字段+测试门禁 → R2 路由/simple → R3–R4 厂商适配。**
