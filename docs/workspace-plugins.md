# Zora 可插拔工作区与 UI 插件完整方案

更新于 2026-12-19

版本 v0.4 · 本机插件通信与权限隔离

本文是分阶段设计。macOS 已接入[可信内置翻译页、JS Bridge 和 SDK v1](../packages/plugin-sdk/README.md)。本机 Plugin Gateway 仅处理该页面的临时翻译任务。下文的通用接口、独立安装、文档服务和插件直连仍是规划。

**桌面版由用户本机的 Bun Agent Runtime 担任服务端。** 插件网关（Plugin Gateway）运行在这个进程内，无需另起服务或部署云服务器。首版由 Flutter 转发插件请求。只有性能测试证明有必要且平台通过隔离验收后，才允许插件通过专用 WebSocket 直接访问网关。使用云模型仍需联网，并受隐私策略约束。

## 1. 产品目标

让任务直接进入适合它的工作界面：翻译进入双栏编辑器，图片生成进入候选图工作区，PPT 制作进入幻灯片编辑器，画板进入可操作画布。文本流继续用于进度和辅助沟通，成果以可编辑文档或媒体呈现。

核心决策：引入 Workspace Plugin（任务工作区插件），插件可以贡献完整主视图、工具栏、属性检查器、资源列表、文档类型和任务动作。聊天作为默认插件，同时可作为其它工作区的可收起助手面板。

主界面围绕 workspace/document，而不只围绕 run。一份文档可以经过多次 agent run；关闭视图不等于取消任务，暂停 agent 不禁止用户编辑。

### 首版产品目标

- 默认创作入口是对话：用户说“开发插件”，立即新增草稿入口；主区域展示界面，右侧对话持续修改，不要求进入独立 IDE。
- 用户可从本地文件、下载地址或插件目录独立安装插件，不需要重新编译主 App。
- 插件可启用、禁用、卸载，安装通常不需要重启；活动工作区升级采用关闭后切换版本。
- 普通用户可通过声明式布局配置创建工作区；开发者可使用 React/Vue/原生 HTML 编写完整界面。
- Flutter 内置插件承载默认 chat 与宿主体验；Web 插件是开放、自定义 UI 的主要交付形式。
- 首个 MVP 必须通过对话创建、预览、测试和启用一个翻译 Web 插件，并可独立打包安装，完成保存恢复和卸载保留数据的闭环。

不把“代码组织成插件目录”视为独立插件完成，也不把远程网站 URL 直接等同于已安装插件。

## 2. 当前代码与改造入口

编写时观察到的现状：

| 文件 | 当前行为 | 目标改造 |
|---|---|---|
| `lib/ui/app_shell.dart` | 主区域在 SkillsPage 和 RunPage 间切换 | 主区域委托 WorkspaceHost，宿主保留全局导航和审批 |
| `lib/features/runs/run_page.dart` | 固定欢迎页/详情和 RunComposer | 包装为 chat 工作区，composer 不再是所有任务的固定组件 |
| `lib/features/runs/widgets/run_detail_pane.dart` | 固定 RunTimeline、模型菜单、暂停按钮 | timeline 可复用到助手面板，模型/暂停控制由宿主统一提供 |
| `lib/features/runs/run_view_model.dart` | 管理 run 和事件订阅 | 保留执行状态，避免再承载所有编辑器文档状态 |
| `lib/agent_client/event_reducer.dart` | 消费 agent 事件 | 分发 workspace/document/job 事件到独立 repository |
| `apps/zora_flutter/packages/zora_web_host/` | 管理可信 HTML、可见性与内存快照，支持显式绑定实例级 Bridge | 保留可信页面适配器，另行验证插件来源、存储和网络隔离 |
| `core/zora_agent/src/devices/presence.ts`、`core/zora_agent/src/devices/access.ts` | 按本机地址识别 `local_ui`，按宿主或配对设备身份授权 | 宿主连接独立认证，插件会话单独登记，不继承本机管理员或配对设备权限 |
| `core/zora_agent/src/index.ts` | 普通 run 事件向已授权连接广播，plugin.* 由受限网关单独校验和单播 | 明确区分连接类型，插件请求和事件均走专用网关 |
| `core/zora_agent/src/agent/routing/task-router.ts` | 已有任务路由入口 | 经独立插件匹配服务选择可用工作区 |
| `docs/skills.md` | skill 可声明 UI 需求 | UI 声明引用已注册插件能力，不负责加载任意代码 |

现有 AppShell 和宿主启动相关文件有其它工作区改动。实现时先复查 diff，增量接入，禁止整文件覆盖已有布局与生命周期修复。

## 3. 层次与责任

```text
Zora Shell：全局导航 / 工作区 tabs / 审批 / 连接状态
  WorkspaceHost
    Registry + Resolver + Lifecycle + Host SDK
    主视图 / 工具栏 / inspector / 资源面板 / 可选助手
      Chat | Translation | Image Studio | Slides | Whiteboard
  WorkspaceRepository / DocumentRepository / ArtifactRepository
    AgentClient：commands + events + snapshots
      本机 Bun Agent Runtime
        Plugin Gateway（验证插件实例、逐请求授权、按范围推送事件）
        Plugin Registry / Action Dispatcher / Document Service / Job Service
        Agent Loop / Skills / Model Router / Tools / Policy / Audit
```

| 概念 | 负责什么 | 不应承担什么 |
|---|---|---|
| Workspace Plugin | 任务 UI、领域文档 schema、动作与能力声明 | 自行掌控全局账号、密钥和审批 |
| Skill | 提供任务方法、指令和资源 | 安装或执行 UI 代码 |
| Tool / MCP | 执行转换、检索、生成等动作 | 决定全局布局和文档版本 |
| AG-UI | Agent 交互事件的边界适配 | 替代文档存储、插件安装协议 |
| A2UI / GenUI | 注册组件的声明式组合和交互 | 自动提供完整 PPT/画板编辑引擎 |
| Artifact | 可持久化成果，如图片、文档、导出文件 | 仅存在于聊天文本的临时链接 |

生成式 UI 是插件的一种表达方式。复杂编辑器由确定性的领域引擎维护交互与文档，模型产生受校验的操作提案。

## 4. 三种 UI 扩展方式

| 类型 | 用途 | 分发方式 | 本方案采用阶段 |
|---|---|---|---|
| 内置 Flutter | chat、可信宿主工具栏 | 跟随应用编译发布，不开放任意 Dart 热加载 | P1 |
| Web 工作区 | 用户自定义界面、翻译、图片、PPT、画板 | 独立 .zoraplug 静态资源包，WebView/iframe 挂载 | P2-P4，MVP 必须完成 |
| 声明式 Surface | 普通用户组合表单、参数面板、列表和简单布局 | 独立 .zoraplug 数据/布局包 | P5 |

Flutter release 使用编译产物，因此本方案不承诺下载任意 Dart 源码后即时加载为 Widget。内置模式通过 rendererId 映射编译期 registry。声明式插件只能组合已支持 catalog；新底层 Widget 仍需要宿主升级。[Flutter 架构](https://docs.flutter.dev/resources/architectural-overview)

Flutter GenUI 可将 JSON 描述映射到既有 widget catalog；选用时验证并锁定 SDK 版本，宿主 SDK 不直接绑定其内部类型。[Flutter GenUI](https://docs.flutter.dev/ai/genui)

Web 编辑器宿主分平台选型；必须实际验证 Windows/macOS/Linux/移动端的加载、输入、剪贴板和隔离能力。不把某个 WebView 包等同于全平台支持。未通过验证的平台降级为只读预览/导出，不静默加载其它任务 UI。

MVP 插件包不含可下载执行的 Bun/TS 后端脚本。需要后端能力时调用宿主注册工具或已配置 MCP。后续第三方执行插件需独立进程和实际 OS 隔离；Bun Worker 不能被当作权限沙箱。

## 5. 工作区布局与用户定制

宿主定义槽位：`primary`、`toolbar`、`inspector`、`navigator`、`assistant`、`status`。插件声明需要的槽位，宿主控制尺寸、焦点、键盘快捷键和响应式降级。

Web 插件首版仅挂载一个 primary WebView，插件内部可实现自己的导航、工具栏和属性区；宿主 toolbar/status 使用结构化 contribution，不创建多个共享状态的 WebView。后续真有需要再扩展多 Surface。设计 token、语言、字体偏好和可用尺寸通过 SDK 下发，插件自行响应尺寸变化。

- 用户可以选择默认插件、切换兼容视图、调整面板宽度、隐藏助手、保存每种任务的布局。
- 全局审批、设备连接和可信操作提示由宿主绘制，插件不能覆盖。
- 工作区只占主内容区域；设置和 Skills 管理仍为宿主页面。
- 宽屏支持 navigator + 主编辑区 + inspector；窄屏显示主编辑区，次要面板通过 drawer/sheet 进入。
- 工具栏使用图标、tooltip 和快捷键；编辑器主画布不套装饰性卡片。
- 插件切换不转换文档格式。仅同一文档类型且 schema 兼容的 renderer 可以直接切换；转换必须创建新 artifact。

当前模型菜单改为当前工作区/当前任务可用能力列表。图片生成模型与文字模型分别配置；不能假设现有文本 generateStream 接口支持图片输出。

### 5.1 对话即开发入口

不新增顶层“插件开发工作区”产品。插件页面有使用态和编辑态；编辑态沿用现有 Shell、主区域和助手面板，不默认显示文件树、终端或代码编辑器。

| 用户动作 | 页面响应 | 后台动作 |
|---|---|---|
| 说“开发插件” | 导航立即新增“未命名插件”，主区域空白，右侧开始需求对话 | 幂等创建草稿与开发会话，不等待模型或构建 |
| 说“做一个双栏翻译工具” | 原页面出现可操作界面，宿主显示生成/构建状态 | 生成源码、校验、构建、加载候选预览 |
| 说“右边加复制按钮” | 对话继续，旧界面保持可用，成功后切换新版 | 增量修改草稿，仅接受当前 revision 的构建结果 |
| 说“测试一下” | 助手汇报通过、失败和未覆盖项 | 在隔离测试文档上执行契约与交互测试 |
| 点击“启用插件” | 同一导航入口从草稿变为可用插件 | 校验并安装当前确认的构建包，按需请求权限 |
| 已启用后选择“编辑插件” | 主区域进入草稿预览，显示“应用更新” | 从已安装版本创建可恢复草稿，不改活动实例 |

仅说“开发插件”时不擅自决定插件用途；先创建空白入口，助手询问需求。有完整需求时直接开始生成。首版没有预览时用宿主状态区反馈进度，不伪装成已生成的页面。

编辑态默认只保留名称、状态、主预览、右侧对话及启用/更新操作；停止生成复用现有 run 控件。查看源码、构建日志、版本、导出源码和插件包放在更多菜单。窄屏将对话收为可切换面板，仍保留同一开发会话。

日常使用态的“翻译这段话”执行插件任务；只有显式创建/编辑意图进入源码修改流程。编辑态同时允许试用预览，预览中的业务动作与右侧开发对话分属不同会话和权限范围。

“实时展示”指短反馈周期下逐版展示可运行界面，不是每个 token 都执行代码。默认以完整构建成功后替换预览实现；HMR 是后续优化，不作为 MVP 前提。

## 6. Manifest 与插件包

下例为 Zora 自定义格式，不是 Flutter package、MCP 或 A2UI 标准：

```json
{
  "schema_version": "zora.workspace-plugin.v1",
  "id": "zora.translation",
  "version": "0.1.0",
  "name": "翻译",
  "host_api": "^1.0.0",
  "task_types": ["translation"],
  "document_types": ["zora.translation.v1"],
  "ui": {
    "kind": "web",
    "entry": "ui/index.html",
    "slots": ["primary", "assistant"]
  },
  "capabilities": {
    "required": ["document.read", "document.edit", "document.propose"],
    "optional": ["agent.task", "artifact.export"]
  },
  "actions": [
    {
      "id": "translation.translate_selection",
      "input_schema": "schemas/translate-selection.json",
      "handler_id": "host.agent_task.v1",
      "config": "actions/translate.json"
    }
  ],
  "skills": ["translation-review"],
  "platforms": ["macos", "windows", "linux", "ios", "android"],
  "offline": {"editing": true, "generation": "requires_local_text_model"}
}
```

required 能力不满足时禁止执行相关功能；optional 缺失只禁用相应动作。platforms 是声明，不能替代实测认证。renderer_id/handler_id 只在可信注册表查找，不从字符串动态 import 源文件。

`host.agent_task.v1` 为通用宿主 handler，读取受 schema 校验的指令模板、模型能力与输出 schema 配置，不执行 JS。用户新增翻译类任务不需要改宿主 handler 注册表。`actions/translate.json` 通过受限变量替换绑定选区与语言，禁止 eval/任意模板代码。`model.text` 是任务所需模型能力，与 `agent.task` 这类权限分别校验。

对自定义文档类型，宿主支持有限 JSON 数据树和受校验的 set/insert/remove 操作，存储 schema、revision 和操作日志。复杂语义在插件编辑引擎处理；宿主仍校验文档边界、大小、基线和授权。需要自定义导出时，Web 插件可使用打包的纯 JS/WASM 序列化库产生 blob，经 artifact API 保存；不能借导出启动任意宿主程序。需要新的原生工具则属于独立执行扩展，超出 UI 插件安装权限。

包目录建议为 `manifest.json`、`schemas/`、`assets/`、可选 `ui/` 与 `tests/`。签名/内容摘要由安装元数据记录。安装只校验结构、路径、容量、版本和来源，不运行包内代码；拒绝路径穿越和包外软链接。

插件包可引用已有 Skill Pack，安装器不默默安装 MCP server 或授予 skill 权限。插件 action 的权限由宿主最终裁决，manifest 只提出需求。

### 6.1 独立安装包

`.zoraplug` 是本项目定义的 ZIP 容器，发布包只含运行所需资源：

```text
manifest.json
ui/index.html + assets/     # Web 模式；包含离线字体和运行依赖
surfaces/                  # 声明式模式，与 Web entry 二选一
schemas/                   # 文档、动作输入和输出 schema
actions/                   # 受限配置，不是后端脚本
skills/                    # 可选 Skill Pack；单独登记需求
LICENSES/                  # 依赖许可和来源
integrity.json             # 所有 payload 文件的路径、大小、SHA-256
signature.json             # 可选发布者签名
```

integrity 清单不包含自身和 signature；签名签署规范化清单字节，清单覆盖 manifest 和全部可加载资源。ZIP 整包摘要由下载索引记录，安装时重新验证。内容摘要校验与发布者信任是不同判断；未知签名不能显示为已验证发布者。沿用成熟签名库，不自写密码算法。

首版依赖全部随包构建，不在安装时运行 npm/bun install、postinstall 或下载 CDN 脚本。拒绝清单外文件、重复/大小写冲突路径、软链接和压缩炸弹；配置压缩/解压字节数、单文件大小与文件数上限。

### 6.2 来源、目录与安装事务

来源包括本地导入、HTTPS 下载、以后可选的公开/私有 Registry。默认不要求账户；文件导入支持完全离线。下载地址及重定向只允许已支持协议，私有网络源由用户显式配置，不能通过下载器任意探测本机服务。

Registry 索引提供 plugin_id/version、manifest 摘要、下载地址、包摘要、发布者、host API、平台和 capability 信息，不作为执行命令。手动导入的未知来源包可在独立确认来源后安装；已可信插件升级不得无提示换发布者。

安装流程：下载到 staging -> 校验包/来源/兼容性 -> 展示能力变化 -> 原子登记不可变版本目录 -> enabled -> 新建工作区时加载。中途失败删除 staging，旧安装继续可用；无需重启主 App。启动恢复未完成事务，安装任务以 operation_id 幂等处理。

建议复用平台 data 目录保存 `plugins/<plugin_id>/<version>/<digest>/`；数据库记录 selected_version 和安装状态。加载只能读取已验证版本，避免校验后资源被替换。仓库里的 plugins/ 是示例源码，用户安装目录不是源码仓库。

## 7. Host SDK 与生命周期

宿主提供受限 SDK：读取 workspace/document snapshot、订阅当前范围事件、提交 action/文档操作、请求模型任务、创建/读取 artifact、保存视图状态、请求导出。

```ts
// 边界草案；Flutter 生成等价 Dart contract，Web 使用桥接 SDK。
interface WorkspaceHostApi {
  getSnapshot(): Promise<WorkspaceSnapshot>;
  dispatch(action: WorkspaceAction): Promise<CommandAck>;
  subscribe(listener: (event: WorkspaceEvent) => void): () => void;
  getArtifact(ref: ArtifactRef): Promise<ArtifactDescriptor>;
  saveViewState(state: unknown): Promise<void>;
}

interface WorkspaceAction {
  commandId: string;
  workspaceId: string;
  documentId?: string;
  baseRevision?: number;
  actionId: string;
  input: unknown;
}
```

边界 schema 统一管理，wire JSON 沿用 snake_case。主体身份、plugin ID、权限由已认证连接/插件实例注入；不能信任 UI 自报的 actor。ACK 仅表示受理，持久化结果由事件或 snapshot 确认。

生命周期为 discover -> validate -> register -> create/open -> activate -> suspend -> dispose。suspend 保存视图和已提交文档状态，释放高频监听。恢复时重新拉取 snapshot/revision。dispose 撤销实例会话、订阅和临时资源访问权。

关闭 UI 不默认取消后台 job；用户可选择关闭视图或取消任务。未保存 draft 在关闭前提交或保留本地恢复副本。插件崩溃时展示宿主错误视图，保留文档和重新加载入口，不影响其它工作区。

### 7.1 Bridge 会话与公开 API

加载完成后执行 `hello -> negotiate -> ready`：交换 SDK/host API 范围、支持的方法、文档 schema 和资源限额。宿主创建绑定安装摘要、workspace、实例和过期时间的桥接会话。导航、reload、关闭或权限撤销后旧会话失效。

请求包含 request_id、method、params、协议版本；响应携带 request_id 和 result 或 typed error。请求设置 timeout，订阅返回 unsubscribe；模型生成/导出通过 job_id 观察，不保持一个永不结束的 RPC。并发重复请求按 command_id 幂等，事件使用 stream_id/seq 回放。

| SDK 模块 | 主要方法 | 用途 |
|---|---|---|
| workspace | getContext、saveViewState、onVisibilityChanged | 当前工作区与界面生命周期 |
| documents | getSnapshot、applyOperations、propose、acceptProposal、subscribe | 用户编辑和 AI 提案，保留 revision |
| agent | startTask、pause、resume、cancel、subscribe | 运行已有 agent，支持结构化输入/输出 |
| models | listCapabilities、selectForTask | 选择可用能力，不暴露密钥或任意 endpoint |
| artifacts | createUpload、writeChunk、commitUpload、read、export | 带配额的 blob 上传与受限读取 |
| jobs | get、subscribe、cancel | 图片生成、转换和导出进度 |
| host | pickFile、showToast、openExternal | 受控文件选择与外链 |

同一 `createUpload` 得到的 opaque handle 绑定实例/workspace，提交前校验长度、MIME 与摘要；不能用它写任意路径。大文件分块或受限资源通道传输，不用巨型 JSON/base64 消息。

模型结果通过结构化 schema 校验，插件按 task_id/job_id 消费；不强迫把结果转换成聊天文本。局部 token 预览可选，文档最终提交使用明确 revision 操作。

统一错误码建议：API_INCOMPATIBLE、CAPABILITY_DENIED、DOCUMENT_CONFLICT、PLUGIN_DISABLED、HOST_DISCONNECTED、MODEL_UNAVAILABLE、QUOTA_EXCEEDED、ACTION_UNSUPPORTED。所有错误有可恢复标志，UI 展示宿主给出的用户消息，不泄露内部秘密。

### 7.2 插拔操作的明确语义

| 操作 | 活动工作区/任务的处理 | 数据处理 |
|---|---|---|
| 安装/启用 | 更新 registry，新工作区即刻可用 | 不改旧文档 |
| 暂挂视图 | 保存 draft/视图状态，取消非必要监听；后台任务可继续 | 保留文档和恢复副本 |
| 禁用 | 先保存或显式放弃 draft，再卸载 UI。撤销该插件全部实例会话，禁止新动作。独立后台 job 由宿主接管 | 保留安装与成果 |
| 卸载 | 先完成禁用，取消需要该插件执行环境的任务；独立宿主 job 可继续 | 删除未被引用的安装版本，保留文档/成果 |
| 升级 | 下载并校验新版本，新工作区使用新版本；活动工作区固定旧版本直到关闭 | 数据迁移另走事务 |
| 回滚 | 新打开的工作区改用旧插件版本 | 已迁移文档需兼容检查或恢复迁移前副本 |

插件 UI 热插拔不等于活动代码热替换。禁用撤销能力时，已派发的外部副作用不能保证撤回，宿主展示其真实状态。坏插件无法响应保存时，保留最后一次已确认文档和已有 draft 副本，不承诺恢复未上报的内存内容。

### 7.3 桌面端通信路径

插件只调用第 7.1 节的 SDK。Flutter 负责展示授权、审批与文件选择界面。Bun 负责核实身份、裁决权限、执行任务和保存数据。SDK 下的传输适配器由宿主选择，插件无权指定 Runtime 地址或切换为管理连接。

```text
默认    WebView SDK → JS Bridge → Flutter Repository → AgentClient → 本机 Bun Plugin Gateway
可选    WebView SDK ─────────────── 专用 WebSocket ────────────────→ 同一个 Plugin Gateway
资源    WebView SDK → 当前实例获准使用的资源通道 → Artifact Service
```

| 场景 | 首版实现 | 可选优化 |
|---|---|---|
| 初始化、主题、可见性、文件选择、审批 | Flutter 通过 JS Bridge 传递必要的状态和结果，审批决定经可信宿主通道提交 | 即使启用直连，这些交互仍由宿主管理 |
| 动作、文档操作、AI 增量、任务进度 | Bridge 转发 JSON 请求、响应和事件，复用 AgentClient 的 WebSocket | 通过插件专用 WebSocket 收发相同消息，省去 Flutter 的逐条转发 |
| 图片、音视频、导入导出 | 消息只携带 artifact 引用或上传句柄，内容按需分块传输 | 可由宿主拦截资源请求或提供受限的本机 HTTP 资源接口，每次读取均校验授权 |
| 光标、拖拽、笔迹采样 | 在 Web 编辑器内处理，按操作批次提交文档变更 | 无需跨进程逐帧同步 |

#### 可信页面如何收发消息

Flutter 在加载页面前通过 [addJavaScriptChannel](https://pub.dev/documentation/webview_flutter/latest/webview_flutter/WebViewController/addJavaScriptChannel.html) 注册 `ZoraBridge`。页面调用 `window.ZoraBridge.postMessage(JSON.stringify(request))` 发送请求。Flutter 用 [runJavaScript](https://pub.dev/documentation/webview_flutter/latest/webview_flutter/WebViewController/runJavaScript.html) 调用 SDK 固定接收函数，参数按 JSON 安全编码，禁止把消息内容拼成可执行脚本。SDK 按 `request_id` 完成 Promise，按 `stream_id` 分发事件，超时或页面销毁时清理等待项。开放第三方页面前还须验证消息来源和主框架身份，见第 11 节。

以翻译为例，用户点击「翻译选段」后，SDK 提交 `translation.translate_selection`、段落 ID、目标语言与基线 revision。即使经宿主连接转发，Bun 也使用绑定的插件会话校验选区和权限。受理后返回任务 ID，进度和译文提案只发给获准订阅该任务的实例。用户接受提案时再次校验文档权限和 revision。

#### 何时值得启用直连

先测默认路径。首段文本立即投递，后续可尝试每 16–33 ms 合并同一任务的连续文本增量，结束或报错前送完剩余内容。批量发送时保留原事件顺序和游标，不延迟审批或取消。该窗口是待测参数。

在同一设备和构建模式下回放固定事件流，对比两条路径的往返延迟、首段显示延迟、队列积压、掉帧和峰值内存。只有在优化后仍存在可复现的转发瓶颈且直连有实测收益时，才考虑按平台启用直连。

### 7.4 实例会话与可选 WebSocket 直连

1. **创建会话。** Flutter 经独立认证的宿主连接请求打开插件。Bun 核验正式版的启用状态和安装摘要，开发预览则核验开发会话和候选构建摘要。每个实例单独绑定本机用户、插件 ID、版本、摘要、来源、工作区、授权范围、有效期及运行环境。默认路径由宿主把请求关联到对应会话，无需向页面发放网络凭证。
2. **协商直连。** 仅当平台已通过第 11 节隔离要求、宿主选用直连且页面来源和主框架均已验证时，Bun 才签发短时、一次性、不透明的 Ticket。Flutter 经该实例的 Bridge 交付。Ticket 仅在内存中短暂使用，不进入 URL、日志、持久存储或插件包。页面永远拿不到宿主凭证。
3. **绑定连接。** 桌面插件入口仅在回环地址接受连接。升级时精确校验目标地址、路径和允许的 Origin，拒绝未知或 `null` 来源。首帧仅允许提交 Ticket。网关核验来源、用途、有效期和会话状态，原子消费 Ticket 后将身份绑定到该连接。认证前不处理业务、不订阅事件，失败或超时即关闭。Origin 和本机地址均不能替代认证。
4. **中断与撤销。** 断线后由宿主重新确认实例并按需签发新 Ticket。恢复使用原有游标，未确认写入沿用 `command_id` 查询或幂等重试。认证或授权失败不得换通道重试。导航、重载、关闭、过期、撤权或禁用时，Bun 立即使相关会话、未用 Ticket 和资源句柄失效，停止投递并断开对应连接。后台任务按第 7.2 节处理。

## 8. 文档、成果和事件

### 8.1 状态所有权

| 状态 | 所有者 | 持久化 |
|---|---|---|
| 文档内容、节点、页、段落 | Document Service | 快照 + 已提交操作日志 |
| 临时输入、选择、缩放、拖拽 | 编辑器 ViewModel/引擎 | 可选视图状态和 draft 恢复 |
| 任务执行、暂停、模型选择 | Agent Runtime | 现有 run/execution 状态 |
| UI 面板布局与插件偏好 | Workspace Host | 用户级偏好 |
| 图片、缩略图、导出文件 | Artifact Service | 不可变 blob + 元数据/引用 |

桌面由 Bun 的 Document Service 作为持久化权威。移动端远程编辑通过同一协议访问设备；独立离线编辑需要本地 DocumentStore adapter，先限制单设备编辑，重连产生显式冲突或副本。不能因移动端不跑 Bun 而承诺自动获得完整离线插件能力。

### 8.2 数据模型

- `plugin_installations`：以 plugin_id/version/digest 标识不可变安装，记录来源、发布者、验证状态和 host_api；支持多版本并存。
- `plugin_preferences`：plugin_id、selected_version/digest、enabled、更新策略与任务默认项。
- `plugin_grants`：安装版本、能力、workspace/资源范围、到期时间和撤销状态。
- `workspaces`：id、plugin_id/version、task_type、title、document_id、view_state、created_at/updated_at。
- `documents`：id、workspace_id、document_type、schema_version、revision、snapshot_ref。
- `document_operations`：operation_id、command_id、document_id、base_revision、new_revision、actor、操作、inverse/revert 信息。
- `artifacts`：id、kind、mime、blob_ref、digest、size、revision、provenance、privacy；资源访问经宿主处理。
- `workspace_runs`：workspace_id、run_id、关联文档 revision、来源 action；一工作区允许多次 run。
- `plugin_jobs`：job_id、workspace_id、run_id（可空）、operation、进度、状态、result_artifact_id。

这些是新增逻辑实体，最终 SQL 复用现有 migrations。不要把 document snapshot 塞入每一条事件，或用 run_id 同时代表 workspace/document。旧会话按需包装成 chat workspace，保留原 run ID。

### 8.3 并发、撤销与 Agent 编辑

提交使用 `command_id/operation_id + base_revision`。Document Service 校验 schema、权限和基线，在事务内提交操作与新 revision 后发布事件；重复 command 返回原结果。

用户编辑先即时本地显示，按操作批次持久化；确认前显示未保存状态。Agent 请求绑定文档 revision 和选区，结果默认作为 proposal。过期结果不覆盖用户新内容；显示差异，支持重新应用到新 revision。

Undo/redo 使用领域编辑器原生操作历史与宿主提交协议联动。不能回退整个旧 snapshot 覆盖新改动；冲突时拒绝或生成补偿操作。单用户 MVP 使用乐观并发；多人协作后续选成熟 CRDT/OT 引擎，不自写同步算法。

### 8.4 Command 和 Event

建议命令：`workspace.create/open`、`workspace.action`、`document.get_snapshot/apply_operations`、`document.proposal.accept/reject`、`artifact.export`、`job.cancel`。

建议事件：`workspace.created`、`document.updated`、`document.proposal_created`、`artifact.created`、`job.progress/completed/failed`。携带 workspace_id、document_id/revision、operation_id、job_id 及可选 run_id/trace_id。

现有 EventBus 要求 runId，但用户手工编辑不一定有 run。新增独立 workspace stream（stream_id + seq），保留原 run stream 兼容；聚合 UI 用 event_id 去重。不能伪造 run 来保存每次画笔操作。断线按 stream cursor 补拉；历史被压缩时用带游标的 snapshot 重新接续。

AG-UI 边界可用 CUSTOM 事件承载插件事件；已有 `message.delta` 继续进入助手面板。文档更新采用领域操作，不能当作文本增量。大图和二进制通过 artifact 引用获取，事件只传元数据。

## 9. 四类任务插件设计

| 插件 | 主界面 | 文档/成果 | Agent 交互 |
|---|---|---|---|
| Translation | 原文/译文双栏、语言菜单、段落对齐 | 有稳定段落 ID 的 translation document | 翻译选段、术语统一、改写，返回按段 proposal |
| Image Studio | 提示词/参考图、候选图、选图放大、版本列表 | 图片 artifact + 生成参数/来源 | 生成候选、变体、局部编辑，返回 job 进度和图片 |
| Slides | 页缩略图、主画布、元素属性、备注 | deck/pages/elements/assets | 先提纲，再分页生成，修改当前页/选中元素 |
| Whiteboard | 全幅画布、工具栏、图层、可选助手 | scene/nodes/edges/strokes | 生成流程、整理布局、改写节点，返回场景操作提案 |

### 9.1 翻译流程

输入或导入文本 -> 自动分段并保留 ID -> 选择语言/术语 -> 请求翻译 -> 分段预览 -> 用户编辑或接受 -> 保存/导出。每段携带 source_revision，用户改原文后旧翻译标记过期。取消保留已完成段落，不能把部分完成展示为全文完成。离线编辑始终可用，本地模型满足能力时才能离线翻译。

### 9.2 图片生成流程

设置尺寸/数量/参考图 -> 能力检查 -> 创建 generation job -> 候选 artifact 逐个出现 -> 选中/变体/导出。没有进度 API 时显示不确定进度，不伪造百分比；暂停依模型服务能力显示“停止等待/取消请求”，不承诺供应商任务已停止。图片参数变更创建新版本，原图保留。

### 9.3 PPT 制作流程

选择模板/输入资料 -> 审核提纲 -> 生成页面结构 -> 用户编辑文字和布局 -> 单页修订 -> 预览 -> 导出。用稳定 page/element ID 定位操作；LLM 不输出可执行 UI 代码。PPTX 导出独立 job，按文档 revision 锁定输入，使用成熟序列化/渲染工具并核验字体、溢出和图像。PPTX 导入/完整往返编辑不属于首版承诺；不支持的格式特性显式提示。

### 9.4 画板流程

用户自由绘制和编辑 -> 选择区域/节点 -> 下达布局或内容指令 -> 查看 proposal -> 接受或撤销。指针移动、缩放与笔迹采样在本地编辑引擎处理，不逐帧发送 LLM 或写审计。按笔划/拖拽结束提交批次；默认仅把选区必要结构送给 agent。

Slides/Whiteboard 在 P7 中选择成熟编辑引擎，不从零实现富文本排版、选区、画布命中和 undo。P2 先验证基础 Web Host。验证离线资源、许可证、输入法、触控、导出保真、平台兼容后再固定编辑引擎依赖。

## 10. 任务路由与模型能力

优先级：用户显式选择 > 已打开 workspace/document 类型 > 文件类型和明确任务 > 模型分类建议 > chat fallback。

task_router 返回 task_type、plugin_id 候选、置信度、所需能力和原因。Registry 再过滤已启用、版本兼容、平台支持和隐私允许的候选。模型不能返回任意 URL 或代码作为 renderer。

用户已在编辑文档时，不因一条含糊消息自动替换工作区。建议其它插件时提供“在新工作区打开”，带受控 artifact 引用；保留当前 draft。缺少插件时提供安装/查看结果的宿主入口，不静默下载执行。

能力检测分离 UI 与生成：翻译需要 text，图片需要 image generation/editing，PPT 可组合 text+image+export。离线时仍可操作已有文档；缺模型只禁用生成动作，不禁用编辑器。隐私检查覆盖正文、选区、截图、artifact 和遥测。

## 11. 插件信任、版本与平台限制

### 11.1 本机 Plugin Gateway 的授权边界

同一 Bun 进程内分别处理 Flutter 宿主、已配对设备和插件三类请求。宿主通过受保护的本机 IPC 或宿主专用凭证认证，设备沿用配对认证。插件只使用第 7.4 节的实例会话。仅凭回环地址、WebSocket 路径或客户端自报的 `actor_id` 都不能取得宿主权限。插件不加入宿主和设备的广播集合，也不能调用配对、授权审批、模型配置或安全策略管理接口。

**有效权限取清单声明、用户授权、当前系统策略和实例资源范围的交集。** 默认拒绝未登记的动作。Bridge 转发与专用 WebSocket 共用同一套校验，即使插件绕过 SDK 发送消息，Bun 仍执行以下检查。

| 检查点 | 网关及底层服务必须执行的检查 |
|---|---|
| 请求入口 | 每次检查会话有效性、版本和启用状态。限制连接数、帧大小、频率和并发量。按已验证的安装清单解析动作和输入 schema，禁止透传任意 Runtime 命令 |
| 文档和成果 | 用户、插件实例、工作区和预览环境由会话确定。对每个目标文档、选区、job、artifact 校验归属与具体操作权限，提交时复核授权和 revision。资源 URL 和下载请求遵循相同范围 |
| 模型与工具 | `agent.task` 只允许发起获准的任务。`model.text` 等模型能力另行匹配。沿用隐私策略、预算、工具白名单和 Policy/Approval，禁止借 Agent 调用扩大插件权限或取得密钥 |
| 订阅和恢复 | 建立订阅、实时推送、历史回放、快照和幂等结果返回均按当前授权筛选，只返回该实例获准看到的字段。慢消费者使用有界队列，超限后按游标恢复 |
| 撤权与审计 | 撤权后停止推送，排队中的写入及外部操作在执行前复核。记录动作、授权结果和错误码，日志不包含凭证、消息正文或完整文档 |

例如同一个翻译插件同时打开 A、B 两份文档时，A 实例即使持有 B 的文档 ID 或任务 ID，也不能读取 B 的快照、订阅译文、取消任务或下载成果。开发预览与正式实例遵循同样的隔离规则。

### 11.2 WebView 隔离

内置 Flutter renderer 作为受审查的宿主代码运行。声明式 Surface 限制组件、属性、动作和大小。第三方 Web UI 不能获得宿主或设备的 Runtime 连接、原始文件路径、API key 或完整用户会话。

为插件实例分配可验证的独立来源，隔离 Cookie、缓存和持久存储。预览与生产分区。禁止任意导航、子框架取用桥接能力、直接访问文件或通用原生接口。外链由宿主处理。默认禁止外联，仅按协商结果允许当前网关和受控资源通道。Web iframe 使用 sandbox 与 CSP，原生 WebView 还须通过平台机制验证实际网络限制。

现有 `LocalWebView.load` 通过 `controller.loadHtmlString` 加载可信页面。不能为了直连而放行所有本机端口、通配来源或 `null` 来源。若只有直连条件不满足，保留已通过验证的 Bridge 路径。若平台无法隔离不可信页面，则不执行第三方插件代码，仅由宿主提供可用的只读查看或导出。

### 11.3 版本与平台支持

远程手机的 UI 插件资产从自身可信安装来源获得，远端节点只能发送数据与兼容能力描述，不能随事件注入执行脚本。每端 renderer 的功能可以降级；后台执行器按实际目标设备做权限裁决。

plugin version、host API version、document schema version 分别管理。打开旧文档时选兼容版本；迁移先备份再原子提交，失败保留旧版本可读。运行中的 workspace 固定插件版本，升级不热替换活动编辑器。卸载插件保留文档/成果，以只读 fallback 提供恢复或导出入口。

UI 插件升级不运行包内 migration script。首版迁移仅支持宿主受限数据操作计划；复杂转换可由新版 UI 在隔离环境读取快照并提出新文档，宿主校验后创建副本。回滚安装不自动回滚用户的新内容。未知文档至少可导出原始结构和 assets，无法承诺无 renderer 时完整可视化预览。

平台交付矩阵：

| 平台 | 目标交付 | 发布前门槛 |
|---|---|---|
| macOS/Windows | Flutter 壳 + 独立 Web 插件 + 本机 Bun 服务 | 两平台分别通过本地资源、桥接、隔离与输入测试 |
| Linux | 同一插件格式，独立 Web Host adapter | 验证可用 WebView 后才声明支持 |
| Android/iOS | 移动 Web Host + 远程服务；离线文档 adapter 按需提供 | 平台包能力和分发渠道要求单独核对，不默认继承桌面安装策略 |
| Web 控制台 | 独立来源 iframe + SDK + 远程 Runtime | 来源隔离、认证、资源存储与离线缓存验证 |

首版至少在当前 macOS 开发环境跑通，Windows 是桌面发布必测目标；不能以 macOS 测试代替其余平台认证。

正常用户安装包不含任意联网权限，资源依赖随包提供；需要网络的工具请求通过 Runtime。开发预览仅开发模式可连接用户指定 localhost dev server，显示开发标记、使用临时能力且不提供生产 secrets。两种模式必须可区分，生产不能悄悄回落到开发地址。

## 12. 代码结构与现有协议衔接

```text
apps/zora_flutter/lib/
  workspace_host/       # registry、host、lifecycle、SDK、surface/web adapters
  features/workspaces/ # workspace list/repository/view model
  features/artifacts/  # 文档与成果预览、版本、导出
  plugins/
    chat/              # 包装已有 Runs UI
core/zora_agent/src/
  plugins/             # manifest、registry、resolver、actions
    gateway/           # 进程内插件会话、授权、请求分发、事件过滤和可选直连入口
    development/       # 草稿、受控构建、预览候选、测试与启用编排
  workspaces/          # workspace service
  documents/           # schema、operations、revision、proposals
  artifacts/           # blob storage、引用、导出
  jobs/                # 生成/转换生命周期
packages/
  plugin-sdk/          # 框架无关的 Web SDK，封装 Bridge、资源通道和可选 WebSocket
  plugin-testkit/      # mock host、协议 fixtures 与契约测试
  plugin-cli/          # 可选高级入口；复用开发服务的校验与打包逻辑
plugins/
  translation/         # 独立 Web 插件源码与 manifest
  image-studio/
  slides/
  whiteboard/
  form-surface/        # 声明式示例；不与 .codex-plugin 混用
schemas/plugins/       # wire contracts 与 fixtures
```

目录是目标，优先复用现有同责模块。SDK 不依赖具体 RunViewModel；chat adapter 可以复用它。Shell 不新增每个插件一条 if/else 分支，所有 renderer 通过注册表解析。

`docs/skills.md`、`event-protocol.md` 中旧 `zora.ui.a2ui` 示例是 Zora 自定义 UI 描述，不视为已符合 A2UI wire specification。本方案将其作为 legacy adapter 输入；真正采用 A2UI 时选定版本、进行 catalog 能力协商及兼容测试。GenUI 若使用，仅作为受控 renderer/交互 adapter，不另开一个绕过 Runtime policy 的 agent loop。

可观测性沿用 [observability.md](observability.md)：增加 plugin_id/version、workspace_id、document_revision 和 job_id 关联。插件加载、bridge 错误、proposal 冲突、导出失败可定位；不将画板轨迹和文档正文写通用日志。

### 12.1 默认流程：原位对话开发

用户路径固定为：创建空白入口 -> 描述需求 -> 预览与对话迭代 -> 测试 -> 启用。不要要求用户先配置工程、打开终端、选择框架或执行 CLI。复用现有 Agent Loop、模型路由、暂停和审批，在开发上下文中提供限域文件与构建工具，不再建立第二套 agent 执行引擎。

后台新增轻量 Development Service，负责以下对象，不引入独立 IDE 服务：

| 对象 | 最小字段与约束 |
|---|---|
| DevelopmentSession | id、plugin_id、navigation_entry_id、conversation_id、base_version、source_revision、generation、last_good_build_id、状态 |
| SourceRevision | session_id、revision、parent_revision、source_digest、源码快照；提交后不可变 |
| PreviewBuild | id、session_id、revision、generation、bundle_digest、状态、检查/测试报告；产物不可变 |
| InstalledVersion | 沿用安装器记录；只有显式启用/更新才改变默认版本，活动 workspace 继续固定版本 |

数据与事件必须持久化。草稿源码放宿主管理的数据目录，构建临时目录放 cache；删除缓存不删除草稿。开发会话引用现有对话存储，源码、文档内容和对话正文不写通用日志。增加 dev_session_id、source_revision、build_id 作为 trace 关联字段。

实现顺序与并发约束：

1. `development.create` 带 request_id，事务写入会话和导航入口；重复提交返回同一结果。后续模型不可用、构建失败或停止任务均不删除入口。
2. 同一草稿源码写入串行化，修改以 base_revision 为前提；一次提交生成不可变源码快照。新需求可以排队，或停止旧生成后继续，不能让两个 run 同时覆盖文件。
3. 构建绑定 revision + generation。新请求、停止或关闭开发执行递增 generation；过时结果仅保留报告，不得激活预览。可合并待执行构建，但不能丢用户的对话请求。
4. 静态检查、打包、manifest/资源/权限验证通过后，在隔离候选容器加载，完成 bridge 握手及基础 smoke，再原子替换预览指针。正式启用另需第 12.3 节测试，不把握手成功当作完整功能验证。
5. 失败保留 last_good_build；首次构建失败保留空白页与错误状态。自动修复每次请求默认最多两轮，仍失败时说明原因并等待继续；停止会取消构建进程树并撤销候选 bridge。
6. 切换预览前保存测试文档及 SDK 支持的视图状态。表单/选区等仅在插件提供状态恢复且 schema 兼容时恢复，不承诺保留任意 JS 内存；不兼容时保留原测试文档并提示新建测试副本。
7. 重启恢复入口、会话、源码和 last_good_build；中断任务标记 interrupted，不自动恢复任意 shell 或依赖安装。用户继续后从最近提交的 revision 开始。

用户可返回上一可用预览，再从其源码创建新 revision；不能倒减 revision，也不自动回滚已安装版本或业务数据。放弃未提交修改、删除草稿、卸载插件、删除业务数据为不同操作，分别确认影响。

### 12.2 开发隔离与事件边界

开发服务不是安全沙箱。生成代码、依赖安装和构建脚本都属于不可信执行：只对草稿根目录授权，限制网络、超时、输出体积和子进程，沿用 Policy/Approval。仅设置 cwd 或使用 Bun Worker 不等于文件隔离；目标平台没有可验证的 OS 隔离时，只支持受信任模板的固定构建流程，其它脚本需显式审批并展示风险。

MVP 使用随应用准备的单一 Web 模板和锁定依赖；禁止自动运行新依赖的安装脚本。缺失依赖时解释需要下载的内容并请求许可，离线则保留草稿。全离线生成还要求端侧模型与工具链可用，不能仅凭预览能打开就宣称离线开发可用。

预览使用独立 preview_workspace_id、测试 DocumentStore 命名空间和短期能力，不继承生产文件、账号或 secrets。复制真实文档测试需明确授权；生成、付费 API、外部发送等有副作用动作仍走审批，默认 mock。生产文档不会因预览替换、修复或回滚被改动。

以下为待冻结的 Zora 内部命令，不是 AG-UI 标准事件：

| 命令 | 结果/事件 |
|---|---|
| development.create / resume | session.created / snapshot |
| development.request_change / cancel | source.committed / execution.status |
| development.test | test.started / test.completed |
| development.activate | activation.started / activation.completed / activation.failed |
| 后台构建与预览 | build.started / build.completed / build.failed / preview.ready |

复用现有 command ACK、事件 envelope、持久化与重连机制；开发流带 session_id、seq、revision、generation、build_id（适用时），命令带 request_id，修改命令带 expected_revision。源码和 bundle 通过受控存储引用传递，事件只放引用/摘要，不用文本流传可执行脚本。preview.ready 只有宿主确认候选加载成功才发出；客户端按 snapshot + seq 恢复，不能按事件到达顺序盲目切换界面。开发 run 的 token/tool 仍走原 run stream，构建/安装事件不伪造 run。

桌面首版执行本地开发服务。移动/Web 客户端后续可连接已配对桌面或服务端开发执行器，使用认证连接、显式授权和产物摘要校验；无执行器时保留草稿/已缓存预览并显示不可构建状态，不承诺手机运行 Bun。发布包仍走原平台能力与分发限制检查。

### 12.3 自测与启用

“测试一下”复用 plugin-testkit，从当前不可变 build 开始：静态/契约检查 -> mock 数据交互 -> 真实宿主的加载、文档保存恢复、权限拒绝和主操作 smoke。报告显示测试对应 revision/build、执行环境、通过/失败/跳过项；云端或端侧模型未配置时，模型调用标记未验证。针对翻译、PPT 等具体任务逐步追加领域验收，不能把通用 smoke 宣称为完整自测。

启用使用当前用户确认的 bundle_digest，复用现有 staging/校验/权限/原子安装流程，不另建宽松安装通道，也不在确认后重新构建另一份代码。最低必需检查失败时禁用启用；未覆盖的模型/平台能力明确展示。源码在测试后变化则检查与报告失效，需对新 build 重新验证。

第一次启用后原 navigation_entry_id 关联正式插件，保留开发历史，不重复生成侧栏入口。“应用更新”更新新开工作区的默认版本；已有业务实例继续使用旧版本，关闭后切换。安装失败保持旧版本及草稿，draft/preview/installed 三个状态分别保存。

### 12.4 可选高级开发流程

以下 CLI 是待实现接口，不是当前可运行命令：

```text
zora-plugin init my-workspace --template react
zora-plugin dev
zora-plugin check
zora-plugin test
zora-plugin pack
zora-plugin install ./dist/my-workspace.zoraplug
```

模板先提供 vanilla-ts 和 React；Vue 使用同一框架无关 SDK 接入。init 生成 manifest、文档 schema、SDK 示例和契约测试；dev 使用 mock host 或指定的 Zora 开发实例；check 验证入口、资源完整性、权限、host API 和离线依赖；pack 产出自包含包与摘要。发行可直接分享文件或自托管下载地址，不以 marketplace 上线为前提。

模拟宿主只用于开发 UI，交付必须在真实宿主验证权限、持久化、断线与重连。用户构建工具可在其自己的源码目录运行，但 Zora 安装器不自动执行这些工具。

### 12.5 声明式与外部开发扩展

无代码路径：选择模板 -> 组合 catalog 组件 -> 绑定字段和宿主动作 -> 预览 -> 导出声明式包 -> 安装。模板和配置本身可独立分享。

开发者路径：编写完整 Web UI -> 调 SDK -> 测试打包 -> 安装。布局、快捷键、图层和编辑器可自由实现，实际宿主操作仍通过 SDK。

普通用户默认走第 12.1 节对话路径，无代码可视化 Builder 延后到 P5，外部开发者保留 CLI/源码路径。任务中的 LLM 不能把任意生成代码通过业务事件直接注入生产工作区；明确的插件编辑态与日常任务分开。

### 12.6 插件管理页面

提供已安装、导入文件、从地址安装、开发中四个入口。详情显示来源、发布者验证、版本、能力、平台、离线支持、依赖缺失与关联工作区。用户能启停、检查升级、切换版本、卸载和选择任务默认插件。

“开发中”是草稿索引，点击回到同一插件页面与右侧对话，不进入第二套开发 UI。日常创建不必先打开管理页。草稿可重命名、归档或显式删除，未完成开发不会阻止使用其它插件。

默认只检查更新，不在活动编辑器中自动替换版本。新增权限、来源或发布者变化单独显示；授权仍由宿主保存。禁用不会删除工作区，卸载不会删除成果，“删除数据”作为单独显式操作。

## 13. 分阶段实现计划

| 阶段 | 交付 | 验收 |
|---|---|---|
| P0 Contract | manifest/schema、文档/事件/SDK fixtures、实例会话与授权范围、开发会话/构建/安装状态机 | 三种 manifest 可校验，旧 run 事件可读，授权、revision、generation 与幂等规则可测试 |
| P1 Workspace Host | 主区域槽位、chat adapter、workspace/document/artifact 服务 | 旧聊天/暂停/换模型正常；手工编辑不依赖 run；重启可恢复 |
| P2 Web Host + SDK | 平台适配器、单 primary WebView、桥接协商、宿主认证、本机 Plugin Gateway、通用动作和 mock testkit | 独立 Web UI 经 Bridge 读写文档并调用 mock agent，验证输入法、来源、实例隔离和撤权，记录性能基线 |
| P3 对话开发闭环 | P3a 安装器；P3b 草稿入口与助手；P3c 受控构建/候选预览；P3d 自测/启用 | 空白入口立即出现；旧预览不中断；过时构建被拒绝；安装失败可恢复；不要求操作 CLI |
| P4 Translation 端到端样例 | 对话生成独立 Web 源码/包、分段编辑、真实文字模型 adapter、proposal、undo、导出 | 在 Zora 内创建、修改、测试、启用并导出包；另一干净 App 导入后可用；无模型时明确未验证 |
| P5 Declarative Builder | catalog、模板、布局/动作配置、预览和打包 | 普通用户生成并分享新表单工作区；不写代码，能力缺失可降级 |
| P6 Image Studio | 图片模型 adapter、异步 job、候选 artifact、版本和取消 | 独立图片插件可安装；无伪进度；失败保留已有结果；离线可查看 |
| P7 Slides / Whiteboard | 评估成熟引擎，分别交付页编辑/画布操作/undo/持久化/导出 | 每个编辑器独立安装；选区 AI 修改可拒绝/接受；PPT 导出渲染验收 |
| P8 发布与跨端扩展 | 升级迁移/回滚、Registry 索引、签名运营、移动/其他桌面/Web adapters | 老文档可读；发布者更换被识别；只宣称通过测试的平台 |

主架构落点：5.10 Workspace Plugin System、7.3 工作区 UI、Phase 6.7。从已有 Runtime/Event/Tool/Policy/Skill 接入 P0-P4；P6 接多模态阶段，P8 接平台和远程能力。不重新初始化已有项目。

第一版范围为 P0-P4：内置 chat + 原位对话开发 + 可独立安装的 translation Web 插件。交付必须包含空白入口、右侧开发对话、受控预览、自测报告、启用/更新、.zoraplug 导入导出、源码、SDK/testkit、禁用/卸载和数据恢复。单纯内置两个 Flutter 页面或只提供 CLI 不满足本版 MVP。独立 IDE、文件树、终端面板、可视化拖拽 Builder、marketplace、多人协作和多模板选择不进入首版。

执行顺序与交接：P0 冻结协议 fixtures 后，P1 文档服务与 P2 Web adapter 可以并行；P3 依赖两者；P4 是端到端验收。每阶段保留 smoke app 和安装测试 fixture，后续 agent 不需要修改 AppShell 来接新插件。

P3 的内部步骤不可颠倒：先复用安全安装/打包核心，再持久化草稿与对话入口，然后接现有 agent 的限域代码工具、构建与候选预览，最后接自测及启用事务。先用固定模板打通该链路，再让模型修改模板；不靠模型一次生成完整复杂编辑器来验证基础设施。CLI 可在共享核心稳定后补充，不阻塞对话闭环。

## 14. 测试与交接要求

必须验证：

1. 旧 run 在 chat workspace 打开，历史、审批、暂停和模型选择无回归。
2. 未内置翻译源码的 App 从 .zoraplug 安装新翻译插件，无需重启/重编译/修改 Shell，主区域真实变为编辑器。
3. 两个 workspace 的事件、artifact 和权限不串；切换/关闭不导致重复订阅。
4. 用户编辑后到达旧 AI proposal 时出现 revision 冲突；拒绝/接受/撤销均可恢复。
5. event 重复、断线补拉、snapshot 接续不会重复应用文档操作。
6. 生成暂停/取消不破坏已提交成果，手动编辑不受暂停状态阻止。
7. 插件升级失败、插件缺失/卸载、WebView 崩溃时旧文档可恢复。
8. local-only 下 generation、资源加载和 telemetry 均不外传。
9. Web bridge 伪造身份、越权资源、非法路径和导航被拒绝；按平台实际验证。
10. 桌面、窄屏、中文输入法、键盘/触控、长文档和大图正常；PPT 导出渲染核对。
11. 本地离线包导入和 HTTPS 下载均可安装；校验失败、路径穿越、压缩炸弹和中断安装无半安装状态。
12. 未知来源提示准确；可信插件不能被同 ID 的不同发布者无提示覆盖；版本/API 不兼容可解释。
13. 同时打开旧版和新版 workspace，各自代码和 schema 固定；迁移失败保留旧文档，不因回滚代码丢新内容。
14. 用户通过模板开发新的独立 UI，仅使用 SDK 与通用 handler，即可打包运行，无需修改 runtime 核心。
15. dev server、开发能力和测试凭据不会混入发布包，所有发布运行依赖可离线解析。
16. 说“开发插件”后无需等待模型即得到唯一空白入口；重复命令不重复创建，模型不可用时草稿仍可恢复。
17. A 构建晚于 B 完成、取消后构建返回、重复 preview.ready 均不能把当前界面替换为旧版本。
18. 新构建失败时上一预览仍能操作；首次失败可继续对话修复；超过重试预算停止自动修复。
19. 重启后入口、对话、源码 revision 和上次可用预览恢复；不自动重跑构建脚本；表单恢复限制明确。
20. 预览无法修改生产文档或读取生产密钥；测试副作用需审批；路径逃逸和构建进程遗留有测试。
21. 启用安装的摘要与测试/用户确认的 build 一致；期间新增源码使旧确认失效，活动正式实例不被热替换。
22. 完全通过对话完成翻译插件创建、至少两轮 UI 修改、自测、启用和导出；不需要终端/文件树。窄屏可在预览与对话间切换且不丢状态。
23. 同一插件的两个实例和开发预览之间不能交叉读取、写入、回放、订阅、取消任务或下载资源。未经宿主认证的本机连接没有管理权限，也收不到全局广播。
24. 撤权后旧实例收不到后续事件，失效句柄不可读取，排队操作不能越权提交。重连不得重复写入或重复计费。

**专用 WebSocket 默认关闭，不阻塞 P0–P4。** 各平台启用前须额外通过以下验收。

- 对照第 7.3 节记录两条路径的性能和资源占用。使用相同契约用例验证授权、错误、取消、恢复和幂等行为一致。
- 来源不符、Ticket 过期或重复使用时拒绝连接认证，并发兑换至多成功一次。认证前无业务数据，认证失败不回退到宿主权限。撤权或重载后旧连接、订阅和资源句柄全部失效。

交给实现 agent 的提示：

```text
依据 docs/workspace-plugins.md 实现当前指定阶段，先读现有 Flutter 架构规则和 Event/Skill 文档。
按 v0.4 完成当前阶段，P0-P4 交付 chat adapter、Web Host/SDK、安装器、原位对话开发和 translation .zoraplug。
先经 Bridge 和 AgentClient 转发到本机 Bun Plugin Gateway。插件按实例授权，禁止复用管理权限或全局广播。
用户说开发插件即创建持久化空白入口；主区域预览、右侧对话，不创建独立 IDE 或默认文件树/终端。
按 P3a-P3d 接安装核心、草稿/对话、受控构建、测试/启用；复用 Agent Loop，不复制执行引擎。
草稿 revision、可用 preview build、installed version 分离；拒绝过时构建，失败保留旧预览，启用固定摘要。
复用 EventBus/AgentClient/权限与审批流程；引入独立 workspace/document 标识和 revision。
不要用聊天卡片代替主编辑区，不动态执行下载的 Dart/Bun 代码，不用模型直接覆盖当前文档。
每阶段交付可运行路径、行为测试、界面截图和剩余限制。翻译必须独立分发，不能编译进宿主冒充可下载插件。
CLI 命令在完成实现前只属于设计；按实际完成情况更新 README，不写不存在的使用入口。
P5-P8 按依赖逐阶段实施，版本与平台能力通过测试后再声明支持。
```

## 15. 外部参考

- [OWASP WebSocket 安全指南](https://cheatsheetseries.owasp.org/cheatsheets/WebSocket_Security_Cheat_Sheet.html) 涵盖来源校验、会话、逐消息授权和资源限制。
- [Android WebView 原生桥接](https://developer.android.com/develop/ui/views/layout/webapps/native-api-access-jsbridge) 与 [Apple WebKit 消息回复](https://developer.apple.com/documentation/webkit/wkscriptmessagehandlerwithreply) 可用于评估平台适配器。
- [Flutter 架构概览](https://docs.flutter.dev/resources/architectural-overview)：编译模式与平台嵌入。
- [Flutter GenUI](https://docs.flutter.dev/ai/genui)：组件目录与生成式交互。
- [A2UI](https://a2ui.org/)：声明式界面参考；实现前锁定具体协议与 renderer 版本。

插件 manifest、Workspace SDK、文档操作和权限模型均为本项目设计，不宣称是以上项目的标准接口。
