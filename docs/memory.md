# Zora Memory 系统方案

日期：2026-07-18  
状态：v0.1，可交给 coding agent 分阶段实现

## 1. 目标

Zora Memory 是离线优先的本地记忆与检索层。它让 Agent 在多轮任务、跨 run 偏好和文件知识之间保持可检索的上下文，而不是把一切塞进当前 prompt。

一句话定义：

```text
Memory = Store + Index + Search + Inject + Forget
```

它必须做到：

- 区分 **run 内上下文** 与 **跨 run 记忆**，职责清晰。
- 支持文本优先检索（FTS），后续可升级向量检索（sqlite-vec）。
- 通过工具（`memory.search` / `memory.write` 等）接入 Agent Loop，不绕过 Policy。
- 由 Context Builder 按需注入，控制 token 预算。
- 尊重 `privacy_mode`：local-only 下不外传敏感记忆原文。
- 可审计、可删除、可过期。
- 跨端优先用 SQLite；桌面大规模 multimodal 可增强为 LanceDB。

## 2. 与 Context Builder 的边界

不要把 Memory 和 Context 混为一谈。

| 概念 | 生命周期 | 谁写入 | 谁读取 | 典型内容 |
|------|----------|--------|--------|----------|
| **Run Context** | 单次 run | Agent Loop、Tool、用户 | Context Builder | messages、observations、active skill、pending tools |
| **Memory** | 跨 run / 跨设备会话 | 用户确认、显式 write、索引 pipeline | Memory Search → Context Builder 或 tool result | 偏好、事实、文件 chunk、任务摘要 |

正确链路：

```text
User / File / Observation
  -> Memory Writer (policy + schema)
  -> Memory Store + Index
  -> memory.search / auto-recall
  -> MemoryHit[]
  -> Context Builder (relevant memory 段)
  -> Model
```

规则：

- Context Builder **不直接扫全库**；它只消费「本步检索结果」或「显式注入的 memory hits」。
- Observation 是 run 内短期证据，默认**不自动晋升**为长期记忆；晋升需要规则或用户确认。
- Tool 大输出先写 observation（截断/摘要），需要长期保留时再 `memory.write` 或进入 file index pipeline。

详见：[Agent Loop 实现方案](agent-loop.md) §7 Context Builder。

## 3. 设计原则

- **本地默认**：记忆落在设备 SQLite；云端只在策略允许时作为 embedding/rerank backend。
- **最小写入**：宁可不记，也不自动把整段对话无差别入库。
- **可遗忘**：用户可删单条、按 run、按 source、清空；TTL 到期自动失效。
- **检索先于塞 prompt**：先 search，再把 top-k 摘要注入 context。
- **隐私分层**：敏感字段可标记 `sensitive`；local-only + cloud model 时只注入 id/摘要，不注入原文。
- **工具化接入**：模型通过 tool call 检索/写入；自动 recall 是 Context Builder 的可选前置步骤，不是模型黑盒。
- **可审计**：write / search / delete / inject 写 event 与 audit（search 可采样，避免刷屏）。

## 4. 记忆分层

```text
Working (run-scoped)     ← observations, recent messages  （属于 RunState，不是 Memory Store）
    |
Episodic (run summary)   ← 任务结束后的结构化摘要
    |
Semantic / Knowledge     ← 文件 chunk、笔记、可检索事实
    |
Preference / Profile     ← 用户偏好、设备习惯、长期约束
```

| 层级 | kind | 默认保留 | MVP |
|------|------|----------|-----|
| Working | — | run 结束可丢 | 已在 agent-loop observations 设计 |
| Episodic | `episode` | 30–90 天 | phase M2 |
| Semantic | `fact` / `chunk` | 长期，可删 | phase M1–M3 |
| Preference | `preference` | 长期 | phase M2 |

MVP 先实现 **Semantic（chunk + fact）+ search**；Episodic 与 Preference 用同一张表的 `kind` 扩展，避免过早多表分裂。

## 5. 架构位置

```text
Flutter UI (Memory 页 / Run Inspector)
        |
        | command / event
        v
Event Protocol
        |
        v
Bun/TS Agent Runtime
        |
        +-- Agent Loop
        |     +-- Context Builder  <-- inject MemoryHit[]
        |     +-- Observation Writer
        |
        +-- Memory System
        |     +-- Memory Store
        |     +-- Memory Index (FTS / vec)
        |     +-- Memory Search
        |     +-- Memory Writer
        |     +-- Ingest Pipeline (file/pdf)
        |
        +-- Tool Registry
        |     memory.search
        |     memory.write
        |     memory.delete
        |
        +-- Policy Engine
        +-- Audit Log
        +-- Model Router (可选 local embedding)
```

推荐目录：

```text
core/zora_agent/src/
  memory/
    types.ts          # MemoryItem, MemoryHit, SearchQuery
    store.ts          # CRUD
    index.ts          # FTS / vector index 适配
    search.ts         # 检索编排（keyword → hybrid）
    writer.ts         # 写入校验、去重、TTL
    ingest.ts         # 文件 chunk + 索引
    inject.ts         # 给 Context Builder 的格式化
  tools/
    memorySearch.ts
    memoryWrite.ts
    memoryDelete.ts
```

测试：

```text
core/zora_agent/test/
  memory_store.test.ts
  memory_search.test.ts
  memory_inject.test.ts
  memory_privacy.test.ts
```

## 6. 核心类型

```ts
export type MemoryKind =
  | "fact"
  | "chunk"
  | "episode"
  | "preference"
  | "note";

export type MemorySource =
  | "user"
  | "agent"
  | "file"
  | "tool"
  | "system";

export type MemoryScope = "device" | "user" | "run" | "skill";

export interface MemoryItem {
  id: string;
  kind: MemoryKind;
  source: MemorySource;
  scope: MemoryScope;
  /** 可检索正文（已清洗） */
  content: string;
  /** 注入模型时优先用摘要，缺省回退 content 截断 */
  summary?: string;
  /** 结构化附属信息 */
  metadata: {
    title?: string;
    path?: string;
    mime?: string;
    language?: string;
    tags?: string[];
    skillId?: string;
    runId?: string;
    threadId?: string;
    chunkIndex?: number;
    charStart?: number;
    charEnd?: number;
    sensitive?: boolean;
    privacyClass?: "public" | "private" | "secret";
  };
  scoreBoost?: number;
  ttlMs?: number;
  expiresAt?: number | null;
  createdAt: number;
  updatedAt: number;
  deletedAt?: number | null;
}

export interface MemorySearchQuery {
  text: string;
  kinds?: MemoryKind[];
  tags?: string[];
  runId?: string;
  skillId?: string;
  pathPrefix?: string;
  limit?: number;          // 默认 5
  minScore?: number;
  includeSensitive?: boolean; // 默认 false；true 需 policy
}

export interface MemoryHit {
  item: MemoryItem;
  score: number;
  /** 高亮或短摘录，供 UI 与 prompt */
  snippet: string;
  matchReason: "fts" | "vector" | "exact" | "tag" | "hybrid";
}

export interface MemoryWriteRequest {
  kind: MemoryKind;
  content: string;
  summary?: string;
  source: MemorySource;
  scope?: MemoryScope;
  metadata?: MemoryItem["metadata"];
  ttlMs?: number;
  /** 是否需要用户确认后才持久化 */
  requiresConfirmation?: boolean;
}
```

Context Builder 消费形状：

```ts
// 注入到 messages 中的 relevant memory 段（短、结构化）
export interface MemoryContextBlock {
  hits: Array<{
    id: string;
    kind: MemoryKind;
    snippet: string;
    path?: string;
    score: number;
  }>;
  tokenBudget: number;
  truncated: boolean;
}
```

## 7. 数据模型（SQLite MVP）

```sql
CREATE TABLE memories (
  id TEXT PRIMARY KEY,
  kind TEXT NOT NULL,
  source TEXT NOT NULL,
  scope TEXT NOT NULL DEFAULT 'device',
  content TEXT NOT NULL,
  summary TEXT,
  metadata_json TEXT NOT NULL,
  score_boost REAL NOT NULL DEFAULT 0,
  ttl_ms INTEGER,
  expires_at INTEGER,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
);

CREATE INDEX idx_memories_kind ON memories(kind);
CREATE INDEX idx_memories_source ON memories(source);
CREATE INDEX idx_memories_expires ON memories(expires_at);
CREATE INDEX idx_memories_run ON memories(json_extract(metadata_json, '$.runId'));

-- FTS5：MVP 全文检索
CREATE VIRTUAL TABLE memories_fts USING fts5(
  content,
  summary,
  tags,
  path,
  content='memories',
  content_rowid='rowid'
);

-- 可选：向量表（phase M3，sqlite-vec）
-- CREATE VIRTUAL TABLE memory_embeddings USING vec0(
--   memory_id TEXT PRIMARY KEY,
--   embedding float[384]
-- );
```

软删除：`deleted_at` 非空即对 search 不可见；物理清理后台任务处理。

TTL：写入时算 `expires_at = created_at + ttl_ms`；search 过滤过期项。

## 8. 检索策略

### 8.1 MVP：FTS keyword

```text
query
  -> normalize / tokenize
  -> FTS5 MATCH
  -> filter kind / tag / path / expired / deleted / sensitive
  -> rank (bm25 + score_boost + recency)
  -> top-k
  -> snippet
```

### 8.2 Phase：Hybrid

```text
query
  -> FTS top-n
  -> embedding 向量 top-n
  -> RRF / 加权融合
  -> 可选 local rerank (ONNX)
  -> top-k
```

选型对齐 [architecture.md](architecture.md)：

- 向量：sqlite-vec 优先，LanceDB 桌面增强。
- embedding / rerank：ONNX Runtime 接口预留；无本地 embedding 时 FTS-only 仍可用。

### 8.3 Auto-recall vs Tool search

| 模式 | 触发 | 用途 |
|------|------|------|
| **Auto-recall** | Context Builder 每步（或每 run 首步） | 低成本、小 top-k（默认 3），注入 relevant memory |
| **memory.search** | 模型 tool call | 明确查文件/事实时用，可更大 limit、更严 filter |

Auto-recall 规则（MVP）：

- 仅对 `preference` + 近期 `fact` 做自动检索。
- `chunk` 默认不 auto-recall，避免噪音；由模型 `memory.search` 拉取。
- 单步注入硬限制：`maxHits=5`，`maxChars=2000`。

## 9. 写入策略

### 9.1 允许的写入来源

| 来源 | 方式 | 默认 |
|------|------|------|
| 用户显式 | UI / command `memory.write` | 立即写入 |
| 模型 | tool `memory.write` | kind=`fact`/`note`；高敏需确认 |
| 文件索引 | ingest pipeline | kind=`chunk` |
| Run 结束 | summarizer | kind=`episode`（M2） |
| Preference | 设置页或模型提议 | kind=`preference`；改写需确认 |

### 9.2 禁止 / 慎写

- 不把完整 tool stdout、密钥、cookie、密码写进 memory。
- 不把 local-only 敏感文件全文在 allow_cloud 场景同步到远端 store（当前无远端 store，预留）。
- 拒绝写入空 content、超长未截断 content（默认 max 8k chars / item；chunk 按窗口切）。

### 9.3 去重

- 同一 `path + chunkIndex` 覆盖更新。
- `fact` / `preference` 可按规范化 content hash 合并。
- 重复 write 更新 `updated_at` 与 `score_boost`，不无限插入。

## 10. 文件 Ingest Pipeline

对齐 architecture Phase 9：

```text
file / PDF
  -> 本地解析文本
  -> chunk (默认 800–1200 chars，overlap 100)
  -> 写 memories (kind=chunk, source=file, metadata.path)
  -> FTS 索引
  -> (M3) embedding 入 vec 表
```

命令建议：

```text
memory.ingest { path, recursive?, tags? }
memory.reindex { path? | all }
```

事件：

```text
memory.ingested
memory.indexed
memory.failed
```

## 11. 与 Agent Loop / Tools 集成

### 11.1 Tool 规格

| 工具 | 风险 | 说明 |
|------|------|------|
| `memory.search` | low | 检索；MVP 必做 |
| `memory.write` | medium | 写入 fact/note；可 requiresConfirmation |
| `memory.delete` | medium/high | 删除；建议审批或二次确认 |
| `memory.ingest` | medium | 读本地文件并索引；path 校验 |

`memory.search` 伪代码：

```ts
async function memorySearch(input: MemorySearchQuery, ctx: ToolContext): Promise<MemoryHit[]> {
  const q = validate(input);
  if (q.includeSensitive) {
    await ctx.policy.assert("memory.read_sensitive");
  }
  const hits = await memorySearchService.search(q);
  await ctx.audit.record("memory.searched", { query: q.text, count: hits.length });
  return hits.map(h => ({
    ...h,
    // tool result 进 observation 前截断
    item: { ...h.item, content: h.snippet }
  }));
}
```

### 11.2 Context Builder 注入顺序（完整版）

```text
system policy
developer instructions
active skill instructions
relevant memory          <-- MemoryContextBlock
recent conversation
tool observations
current user request
available tool specs
```

注入格式示例（给模型的 system/tool 段，保持短）：

```text
## Relevant memory
- [preference] 用户偏好中文回复 (id=mem_abc)
- [fact] 项目根目录为 /Users/a1111/workspace/Zora (id=mem_def)
- [chunk] README: Zora 是离线优先 agent… (path=README.md, id=mem_ghi)
```

### 11.3 Observation 关系

```text
tool.completed(memory.search)
  -> observation { type: "memory_hits", hits: [...] }
  -> 下一轮 Context Builder 放入 tool observations
```

不要把 search 结果再完整复制进 Memory Store（避免自激循环）。

## 12. 隐私与安全

- `privacy_mode = local_only`：
  - 禁止用 cloud embedding API。
  - 注入 cloud model 时：`sensitive=true` 的 item **不注入原文**，可注入 `id + kind + "redacted"`。
- path 必须经与 `file.read` 相同的路径沙箱校验。
- `memory.delete` 默认需确认；批量清空需高风险审批。
- audit 必记：`memory.written`、`memory.deleted`、`memory.ingested`；`memory.searched` 可采样或仅记 count。
- UI Memory 页必须能浏览、搜索、删除；不得对用户隐藏自动写入项。

## 13. 事件与 Command

### Commands（建议）

```text
memory.search
memory.write
memory.delete
memory.list
memory.ingest
memory.reindex
```

### Events

```text
memory.written
memory.deleted
memory.searched      # 可选，调试用
memory.ingested
memory.indexed
memory.injected      # Context Builder 注入时，payload 仅 id 列表
memory.failed
```

事件 envelope 遵循 [event-protocol.md](event-protocol.md)。

## 14. Flutter UI

Sidebar 已预留 **Memory** 页（见 architecture UI 方案）。

MVP 页面能力：

- 列表：kind 过滤、搜索框、时间排序。
- 详情：content / metadata / source / 关联 run。
- 操作：新建 note、删除、从文件 ingest。
- Run Inspector：展示本 run 注入过的 memory id（来自 `memory.injected`）。

不在 Flutter 内实现检索算法；一律走 AgentClient → Runtime。

## 15. 非目标（MVP 不做）

- 多用户云端同步记忆。
- 自动把每轮对话完整向量化入库。
- 跨设备实时 memory replication。
- 复杂知识图谱 / GraphRAG。
- 替代 Skill Index（skill 检索仍归 Skill 系统）。

## 16. 分阶段实现

### Phase M0：类型与空 Store

目标：

- 定类型、SQLite 表、repository，不接 loop。

任务：

- 新增 `src/memory/types.ts`、`store.ts`。
- drizzle schema 增加 `memories`。
- CRUD + soft delete + TTL 过滤。

验收：

- 单测可写入/读取/软删 fact。

Agent prompt：

```text
请实现 Zora Memory Phase M0。在 core/zora_agent 新增 memory/types.ts 与 store.ts，SQLite memories 表支持 fact/chunk/preference，含 soft delete 与 expires_at 过滤。先不要接 FTS、Agent Loop 或 UI。
```

### Phase M1：FTS + memory.search

目标：

- 可检索；模型可通过工具查记忆。

任务：

- FTS5 索引与 `search.ts`。
- 注册 `memory.search` 工具（risk=low）。
- mock model 或手工 command 验证。
- tool result 写入 observation，并在下一轮 context 可见（依赖 agent-loop L3）。

验收：

- 写入 3 条 fact 后，search 返回正确 top-k 与 snippet。
- event/audit 有搜索计数或记录。

Agent prompt：

```text
请实现 Zora Memory Phase M1。为 memories 建立 FTS5 索引，实现 memory.search 服务与 ToolRegistry 工具。返回 MemoryHit[]（含 snippet/score）。不要做向量检索。补 memory_search.test.ts。
```

### Phase M2：Context 注入 + write + episode

目标：

- Context Builder 支持 relevant memory；可写 preference；run 结束可存 episode 摘要。

任务：

- `inject.ts`：`buildMemoryContextBlock(hits, budget)`。
- Agent Loop 首步 auto-recall（preference + fact，limit 3）。
- `memory.write` / `memory.delete` 工具与 command。
- 可选：run.completed 后写 `episode` 摘要（规则模板，不强制 LLM）。

验收：

- 存在 preference 时，新 run 的模型上下文含 memory 段。
- 用户可从 UI/command 删除记忆并立即不可搜。

Agent prompt：

```text
请实现 Zora Memory Phase M2。实现 inject.ts 与 Context Builder 的 relevant memory 段；run 开始时 auto-recall preference/fact（max 3, max 2000 chars）。增加 memory.write/memory.delete。local-only 下 sensitive 记忆不对 cloud backend 注入原文。
```

### Phase M3：文件 Ingest + 可选向量

目标：

- 文件可索引；检索可 hybrid。

任务：

- `ingest.ts`：读文件、chunk、写 chunk memories、FTS。
- 路径沙箱与 `file.read` 对齐。
- 可选 sqlite-vec + 本地 embedding 接口；无 embedding 时 FTS-only。
- Flutter Memory 页：列表、搜索、ingest、删除。

验收：

- ingest README 后 `memory.search "离线优先"` 能命中 chunk。
- architecture Phase 9 的「文件可被索引并搜索」打勾。

Agent prompt：

```text
请实现 Zora Memory Phase M3。实现文件 ingest pipeline（chunk 800–1200，overlap 100），写入 kind=chunk 并更新 FTS。提供 memory.ingest command 与 memory.ingested 事件。向量检索接口可先 no-op 或 mock。Flutter Memory 页可列表与删除。
```

### Phase M4：硬化

目标：

- 预算、隐私、清理、评测。

任务：

- 定期 purge expired / soft-deleted。
- search 延迟与 top-k 评测 fixture。
- 与 Policy Engine 统一 sensitive 读权限。
- 文档与 architecture / agent-loop 交叉链接保持同步。

## 17. 验收总清单

- [ ] memories 表与 FTS 可用。
- [ ] `memory.search` 工具可用且进 observation。
- [ ] Context Builder 能注入 relevant memory 且受 token 预算约束。
- [ ] preference / fact / chunk 分层可用。
- [ ] 文件 ingest 后可搜。
- [ ] 删除与 TTL 生效。
- [ ] local-only + sensitive 不向 cloud 泄露原文。
- [ ] Memory UI 可浏览删除。
- [ ] 关键写/删/ingest 有 audit。

## 18. 与现有文档的关系

| 文档 | 关系 |
|------|------|
| [architecture.md](architecture.md) | Memory Store 组件、sqlite-vec、UI Memory 页、Phase 9 文件 pipeline |
| [agent-loop.md](agent-loop.md) | Context Builder 输入含 memory results；L3 使用 memory.search |
| [event-protocol.md](event-protocol.md) | memory.* 事件 envelope |
| [skills.md](skills.md) | Skill 不替代 Memory；skill 资源按需加载，长期事实进 Memory |
| [flutter-architecture-rules.md](flutter-architecture-rules.md) | UI 不实现检索，只经 AgentClient |

## 19. 给实现 Agent 的总约束

你正在实现 Zora Memory。

必须遵守：

1. Memory 不替代 RunState.messages / observations。
2. 先 FTS，后向量；无 embedding 时系统仍完整可用。
3. 所有写入可审计、可删除。
4. 注入 context 必须截断与预算控制。
5. 工具调用仍走 Tool Registry → Policy Engine。
6. 不在 Flutter 中实现索引或 loop。
7. 默认不自动把整段对话写入长期记忆。
