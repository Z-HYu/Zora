# Zora Skill 系统方案

日期：2026-05-29  
状态：v0.1，可交给 coding agent 分阶段实现

> 当前实现、第三方包导入、版本管理和首版验收见 [技能接入与管理方案](skills-management.md)。本文保留总体架构和长期规划。两份方案有差异时，首版按接入与管理方案实施。

## 1. 目标

Zora Skill 是一种可安装、可检索、可授权、可审计的 agent 能力包。它让 Zora 可以针对特定任务领域获得稳定的方法、工具、UI 和验收样例，而不是每次都只靠模型临场发挥。

一句话定义：

```text
Skill = Instructions + Tools + Resources + UI + Policy + Tests
```

Skill 不等于 prompt。一个合格的 skill 至少应该回答：

- 什么场景应该触发它。
- agent 应该如何完成任务。
- 需要哪些工具和权限。
- 输入输出应该符合什么 schema。
- 执行过程如何展示给用户。
- 如何测试它是否工作。

## 2. 设计原则

- 按需加载：默认只索引 skill metadata，命中后再加载 `SKILL.md` 和资源。
- 权限先行：skill 不能绕过 Policy Engine。
- 工具隔离：skill 只能声明工具需求，不能直接执行危险动作。
- UI 受控：skill 只能请求渲染已注册组件或受限 A2UI schema。
- 可审计：skill 激活、加载、工具调用、审批、结果都写 audit log。
- 可移植：skill 包结构与平台无关，平台能力通过 adapters 降级。
- 可测试：每个高价值 skill 应提供样例输入和预期输出。

## 3. 总体架构

```text
User Intent
  |
  v
Skill Index
  |
  v
Skill Matcher
  |
  v
Skill Loader
  |
  +-- skill.json
  +-- SKILL.md
  +-- schemas/
  +-- prompts/
  +-- ui/
  +-- tests/
  |
  v
Agent Runtime
  |
  +-- Model Router
  +-- Tool Registry
  +-- Policy Engine
  +-- AG-UI Event Stream
  +-- A2UI / GenUI Renderer
  +-- Audit Log
```

运行时模块：

| 模块 | 职责 |
|---|---|
| Skill Registry | 安装、卸载、启用、禁用、版本、来源、签名 |
| Skill Index | 建立 metadata、触发词、embedding、capability 索引 |
| Skill Matcher | 根据用户意图、文件类型、上下文、平台能力选择 skill |
| Skill Loader | 按需加载 `SKILL.md`、schema、prompt、examples |
| Skill Planner | 把 skill 指南转成当前 run 的执行计划 |
| Skill Executor | 协调 tool call、approval、UI event、结果结构化 |
| Policy Engine | 检查权限、风险、数据外传、远程执行限制 |
| Audit Log | 记录 skill 生命周期和副作用 |

## 4. Skill Pack 目录结构

推荐格式：

```text
skills/
  invoice-extractor/
    skill.json
    SKILL.md
    prompts/
      extract.md
      verify.md
    schemas/
      input.schema.json
      output.schema.json
      invoice.schema.json
    tools/
      pdf.parse.tool.json
      table.export.tool.json
    ui/
      invoice_review.a2ui.json
    assets/
      examples/
        sample_invoice.pdf
    tests/
      cases/
        sample_invoice.input.json
        sample_invoice.expected.json
```

最低要求：

```text
skill.json
SKILL.md
```

推荐要求：

```text
schemas/
tests/
```

## 5. skill.json

`skill.json` 是机器可读元数据。Zora 只通过它建立索引和做初步权限判断。

示例：

```json
{
  "schema_version": "zora.skill.v1",
  "id": "invoice-extractor",
  "name": "Invoice Extractor",
  "version": "0.1.0",
  "description": "Extract structured fields from invoices and let users review them.",
  "author": "zora",
  "license": "MIT",
  "triggers": ["invoice", "receipt", "发票", "报销", "PDF invoice"],
  "file_types": ["application/pdf", "image/png", "image/jpeg"],
  "capabilities": [
    "file.read",
    "pdf.parse",
    "ocr.read",
    "table.generate",
    "file.write"
  ],
  "permissions": [
    {
      "id": "read_user_files",
      "risk": "medium",
      "reason": "Read invoice files selected by the user."
    },
    {
      "id": "write_export_file",
      "risk": "medium",
      "reason": "Save reviewed invoice table."
    }
  ],
  "tools": [
    "file.read",
    "pdf.parse",
    "ocr.read",
    "table.export"
  ],
  "ui_components": [
    "InvoiceReviewPanel",
    "DataTable",
    "FileDiffView"
  ],
  "platforms": ["macos", "windows", "linux", "ios", "android"],
  "entry": "SKILL.md",
  "schemas": {
    "input": "schemas/input.schema.json",
    "output": "schemas/output.schema.json"
  },
  "tests": {
    "cases_dir": "tests/cases"
  }
}
```

字段说明：

| 字段 | 必填 | 说明 |
|---|---|---|
| `schema_version` | yes | 当前使用 `zora.skill.v1` |
| `id` | yes | 全局唯一，kebab-case |
| `name` | yes | 展示名称 |
| `version` | yes | semver |
| `description` | yes | 简短说明，用于检索 |
| `triggers` | yes | 触发词，不等于强制匹配 |
| `capabilities` | yes | skill 需要的能力 |
| `permissions` | yes | 权限声明和风险说明 |
| `tools` | no | 需要的工具名 |
| `ui_components` | no | 可请求渲染的 UI 组件 |
| `platforms` | yes | 支持平台 |
| `entry` | yes | 默认 `SKILL.md` |

## 6. SKILL.md

`SKILL.md` 是给 agent 的执行说明。它应该简短、具体、可执行。

推荐结构：

```text
# Invoice Extractor

## When To Use

Use this skill when the user asks to extract, verify, or export invoice data.

## Inputs

- PDF invoices
- Invoice screenshots
- A folder selected by the user

## Workflow

1. Confirm the file list.
2. Parse text from PDFs.
3. Use OCR for image-only pages.
4. Extract fields using `schemas/invoice.schema.json`.
5. Render `InvoiceReviewPanel` for user verification.
6. Export only after user approval.

## Required Tools

- file.read
- pdf.parse
- ocr.read
- table.export

## Safety

- Never upload invoice files when privacy mode is `LocalOnly`.
- Do not overwrite existing exports without approval.
- Ask the user before reading a folder recursively.

## Output

Return structured invoice records matching `schemas/output.schema.json`.
```

写作规则：

- 不要包含长篇背景知识。
- 不要要求 agent 绕过系统权限。
- 不要写“总是执行 shell”之类危险指令。
- 明确失败和降级路径。
- 明确什么时候需要用户确认。

## 7. Skill 生命周期

### 7.1 安装

```text
download/import skill pack
  -> validate directory structure
  -> validate skill.json
  -> verify signature if available
  -> copy to local skills directory
  -> write registry entry
  -> build metadata index
```

安装时只做静态校验，不执行 skill 内任何代码。

### 7.2 匹配

匹配信号：

- 用户文本意图。
- 当前 app/page/context。
- 附件类型。
- 文件名和 MIME type。
- 已启用工具。
- 当前平台。
- 用户显式指定的 skill。

推荐评分：

```text
score =
  trigger_score * 0.25
  + semantic_score * 0.35
  + file_type_score * 0.15
  + capability_score * 0.15
  + user_preference_score * 0.10
```

命中多个 skill 时：

- 高置信度单个 skill：自动加载。
- 多个相近 skill：让 agent 选择并说明。
- 涉及高风险权限：先展示权限预览。

### 7.3 加载

加载顺序：

```text
1. skill.json
2. SKILL.md
3. relevant schemas
4. selected prompts
5. small examples if needed
```

不要一次性加载整个 `assets/` 或 `tests/`。

### 7.4 执行

```text
Agent activates skill
  -> emits AG-UI activity event
  -> checks required permissions
  -> plans tool calls
  -> tool call enters Policy Engine
  -> if needed, approval requested
  -> tool executes
  -> result validated by schema
  -> optional A2UI/GenUI rendered
  -> final result written to audit log
```

### 7.5 禁用和卸载

禁用：

- skill 不再参与匹配。
- 历史 runs 和 audit events 保留。

卸载：

- 删除 skill pack 文件。
- 保留 registry tombstone 和历史 audit。
- 不删除用户产出的文件。

## 8. 与 MCP / AG-UI / A2UI 的关系

完整任务工作区、插件安装和 UI 生命周期见 [工作区插件方案](workspace-plugins.md)。Skill 的 UI 声明引用已注册 renderer/catalog/action，不在加载 SKILL.md 时执行插件代码。下文旧 `zora.ui.a2ui` 示例属于 Zora 自定义描述；正式 A2UI 兼容通过版本化 adapter 实现。

```text
Skill
  描述“如何完成某类任务”

MCP
  提供 skill 可调用的外部工具和数据源

AG-UI
  把 skill 执行过程同步给前端

A2UI / GenUI
  渲染 skill 需要的交互界面
```

### 8.1 MCP

skill 可以声明依赖某些 MCP tool：

```json
{
  "mcp_dependencies": [
    {
      "server": "filesystem",
      "tools": ["read_file", "list_directory"]
    },
    {
      "server": "calendar",
      "tools": ["create_event"]
    }
  ]
}
```

但实际调用仍然必须走：

```text
Skill -> Tool Call Request -> Tool Registry -> Policy Engine -> Executor
```

### 8.2 AG-UI

skill 执行过程应该发 AG-UI-compatible events：

```text
RUN_STARTED
ACTIVITY_SNAPSHOT
TOOL_CALL_START
TOOL_CALL_ARGS
CUSTOM zora.skill.activated
CUSTOM zora.approval.requested
TOOL_CALL_RESULT
RUN_FINISHED
```

Zora 自定义事件建议：

```text
zora.skill.activated
zora.skill.loaded
zora.skill.permission_required
zora.skill.failed_validation
zora.approval.requested
zora.approval.resolved
zora.audit.created
```

### 8.3 A2UI / GenUI

skill 可以请求渲染受控 UI：

```json
{
  "type": "zora.ui.a2ui",
  "schema_version": "0.1",
  "component": "InvoiceReviewPanel",
  "props": {
    "records": "$state.invoices",
    "sourceFiles": "$state.files"
  },
  "actions": [
    { "id": "approve_export", "label": "Export" },
    { "id": "request_fix", "label": "Fix" }
  ]
}
```

安全规则：

- agent 不能生成 Flutter/Dart/JS 代码。
- 只能使用已注册的 Zora UI Catalog。
- props 必须通过 schema 校验。
- actions 必须映射到受控的 frontend action 或 backend command。
- 高风险 action 仍然走 approval。

## 9. 权限模型

Skill 权限分三层：

```text
Declared Permissions
  skill.json 声明需要什么

Session Grants
  用户在一次 run 或 session 中授权

Tool Policy
  每次具体 tool call 的最终裁决
```

风险等级：

| 等级 | 例子 | 默认策略 |
|---|---|---|
| low | 读取 skill metadata、搜索本地索引 | 允许 |
| medium | 读取用户选择的文件、截图、生成导出文件 | 可能需要确认 |
| high | shell、删除文件、发送消息、提交表单、远程设备执行 | 必须审批 |
| critical | 支付、授权、修改安全设置、批量删除 | 默认拒绝或强确认 |

远程指挥规则：

- 远程触发的 skill 默认风险提升一级。
- 远程命令不能永久授权高风险权限。
- 远程审批必须绑定 command id、device id、actor id。
- relay 不得看到 skill payload 明文。

## 10. 数据模型

新增 SQLite 表建议：

```sql
CREATE TABLE skills (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  version TEXT NOT NULL,
  description TEXT NOT NULL,
  path TEXT NOT NULL,
  enabled INTEGER NOT NULL,
  source TEXT,
  signature TEXT,
  metadata_json TEXT NOT NULL,
  installed_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE skill_activations (
  id TEXT PRIMARY KEY,
  skill_id TEXT NOT NULL,
  run_id TEXT NOT NULL,
  match_score REAL NOT NULL,
  reason TEXT,
  status TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  completed_at INTEGER
);

CREATE TABLE skill_permissions (
  id TEXT PRIMARY KEY,
  skill_id TEXT NOT NULL,
  permission_id TEXT NOT NULL,
  grant_scope TEXT NOT NULL,
  status TEXT NOT NULL,
  expires_at INTEGER,
  created_at INTEGER NOT NULL
);
```

Audit event payload 示例：

```json
{
  "event_type": "zora.skill.activated",
  "run_id": "run_123",
  "payload": {
    "skill_id": "invoice-extractor",
    "skill_version": "0.1.0",
    "match_score": 0.91,
    "reason": "User attached invoice PDFs and requested extraction."
  }
}
```

## 11. TypeScript Runtime 接口草案

```ts
export interface SkillMetadata {
  id: string;
  name: string;
  version: string;
  description: string;
  triggers: string[];
  capabilities: string[];
  permissions: SkillPermission[];
  enabled: boolean;
}

export interface SkillMatch {
  skillId: string;
  score: number;
  reason: string;
}

export interface LoadedSkill {
  metadata: SkillMetadata;
  instructions: string;
  schemas: unknown;
}

export interface SkillRegistry {
  listSkills(): Promise<SkillMetadata[]>;
  matchSkills(input: SkillMatchInput): Promise<SkillMatch[]>;
  loadSkill(skillId: string): Promise<LoadedSkill>;
  setEnabled(skillId: string, enabled: boolean): Promise<void>;
}
```

Flutter command API：

```text
listSkills() -> List<SkillMetadata>
enableSkill(skillId)
disableSkill(skillId)
matchSkills(input) -> List<SkillMatch>
getSkillDetails(skillId) -> SkillDetails
```

## 12. UI 设计

新增页面：

- Skills：已安装 skill 列表。
- Skill Details：说明、权限、工具、平台、版本、测试样例。
- Skill Activation：当前 run 中使用了哪些 skill。
- Skill Permissions：授权和撤销。

Run timeline 中展示：

```text
Skill activated: Invoice Extractor
Permission requested: read selected files
Tool requested: pdf.parse
UI rendered: InvoiceReviewPanel
Skill completed
```

移动端重点：

- 查看 skill 使用原因。
- 确认远程 skill 权限。
- 审批高风险工具调用。

## 13. 分阶段实现计划

### Phase S1：Skill Registry MVP

目标：

- 支持本地 skill pack。
- 读取 `skill.json` 和 `SKILL.md`。
- UI 展示已安装 skill。

验收：

- `skills/` 目录下的 skill 能被扫描。
- 无效 `skill.json` 会显示错误。
- Flutter Skills 页面能列出 skill。

Agent prompt：

```text
请实现 Zora Skill Registry MVP。新增 docs/skills.md 中定义的 skill.json 解析、目录扫描、启用/禁用状态。Bun/TS Agent Runtime 暴露 listSkills/getSkillDetails command API，Flutter 增加 Skills 页面展示本地 skill。不要执行 skill，也不要调用工具。
```

### Phase S2：Skill Match 和按需加载

目标：

- 根据用户输入匹配 skill。
- 命中后按需加载 `SKILL.md`。

验收：

- 输入“整理发票”能匹配 invoice skill。
- 只在命中后读取 `SKILL.md`。
- run timeline 展示 skill activated。

Agent prompt：

```text
请实现 Skill Matcher。基于 triggers、description、file_types、capabilities 做初版规则评分。命中后加载 SKILL.md 并把 zora.skill.activated 作为 AG-UI custom event 发给前端。不要一次性加载 assets 或 tests。
```

### Phase S3：Skill + Tool Registry

目标：

- skill 可以声明需要的工具。
- 工具调用仍然走 Policy Engine。

验收：

- skill 请求 file.read 时进入 Tool Registry。
- file.write/shell.run 仍然需要审批。
- audit log 记录 skill_id。

Agent prompt：

```text
请把 Skill Executor 接入 Tool Registry。skill 只能提出 tool call request，不能直接执行工具。每个 tool_call 记录 skill_id。高风险工具必须复用现有审批流。
```

### Phase S4：Skill UI 与 A2UI

目标：

- skill 可以请求渲染受控 UI。
- Flutter 根据 Zora UI Catalog 渲染。

验收：

- 支持一个 `InvoiceReviewPanel` 或 `GenericDataTable` 示例。
- A2UI payload 通过 schema 校验。
- 未注册 component 被拒绝并记录 audit。

Agent prompt：

```text
请实现 Skill 的受控 GenUI 渲染。支持 zora.ui.a2ui custom event，Flutter 端只允许渲染已注册的 Zora UI Catalog 组件。先实现 GenericDataTable 和 ApprovalPanel 两个组件。未注册组件必须拒绝。
```

### Phase S5：Skill 权限与远程安全

目标：

- skill 权限可审查、授权、撤销。
- 远程触发 skill 受更严格策略控制。

验收：

- Skill Details 页面展示权限。
- 用户可以禁用 skill。
- 远程触发高风险 skill 必须二次确认。

Agent prompt：

```text
请实现 Skill 权限管理。skill.json 中 permissions 必须进入 Policy Engine。Flutter Skill Details 页面展示权限和风险。远程 CommandEnvelope 触发的 skill 默认提升风险等级，高风险动作必须二次确认。
```

### Phase S6：Skill 测试与发布

目标：

- skill pack 可以自测。
- 支持版本、签名、来源记录。

验收：

- 可以运行 skill tests。
- registry 记录来源和版本。
- 安装时校验 schema 和签名。

Agent prompt：

```text
请实现 Skill Pack 测试和安装校验。支持读取 tests/cases 中的输入和 expected 输出，提供 runSkillTest API。安装时校验 skill.json schema、版本和可选签名。不要执行任意脚本。
```

## 14. 示例 Skill：文件整理

```text
skills/file-organizer/
  skill.json
  SKILL.md
  schemas/
    plan.schema.json
```

`skill.json`：

```json
{
  "schema_version": "zora.skill.v1",
  "id": "file-organizer",
  "name": "File Organizer",
  "version": "0.1.0",
  "description": "Organize local files into folders with user approval.",
  "triggers": ["organize files", "整理文件", "清理 Downloads"],
  "capabilities": ["file.read", "file.write", "file.move"],
  "permissions": [
    {
      "id": "read_target_folder",
      "risk": "medium",
      "reason": "Read files in the folder selected by the user."
    },
    {
      "id": "move_files",
      "risk": "high",
      "reason": "Move files after the user approves the plan."
    }
  ],
  "tools": ["file.list", "file.move"],
  "ui_components": ["FileMovePlan", "ApprovalPanel"],
  "platforms": ["macos", "windows", "linux"],
  "entry": "SKILL.md"
}
```

`SKILL.md`：

```text
# File Organizer

Use this skill when the user asks to organize or clean up local files.

Workflow:
1. Ask for or infer the target folder.
2. List files without moving anything.
3. Propose a move plan grouped by file type, date, or user intent.
4. Render FileMovePlan for review.
5. Move files only after explicit approval.

Safety:
- Never delete files.
- Never move files outside the selected folder unless the user confirms.
- Always provide a reversible move plan.
```

## 15. MVP 范围

Skill 系统第一版只做：

```text
本地安装
metadata 扫描
规则匹配
按需加载 SKILL.md
run timeline 展示
tool call 关联 skill_id
权限预览
```

第一版不做：

```text
在线 skill marketplace
任意脚本执行
动态下载依赖
开放式 UI 代码生成
复杂 embedding 检索
自动安装 MCP server
```

## 16. Coding Agent 全局规则

给后续 coding agent 的约束：

```text
你正在实现 Zora Skill Pack v1。

必须遵守：
1. Skill 不是可执行脚本，安装和加载时不要执行 skill 包内代码。
2. Skill 不能绕过 Tool Registry、Policy Engine、Approval flow。
3. 只按需加载 SKILL.md 和相关 schema，不要把全部 skill 资源塞进模型上下文。
4. 所有 skill activation、tool call、approval、validation error 必须写 audit log。
5. A2UI/GenUI 只能渲染已注册组件，不能执行 agent 生成的代码。
6. 远程触发的 skill 默认风险更高。
7. local-only 模式下，skill 不得上传本地文件或截图到云模型。
8. 新增 API 需要提供最小测试或手动验收路径。
```

## 17. 与主架构的关系

Skill 系统是 Zora Core 的能力层，依赖以下模块：

- Agent Runtime
- Model Router
- Tool Registry
- Policy Engine
- AG-UI Event Stream
- A2UI / GenUI Renderer
- Audit Log
- SQLite Store

它不替代这些模块，只是把某类任务的执行经验、工具需求和 UI 表达打包起来。
