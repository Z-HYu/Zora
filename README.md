# Zora

Zora 是一款跨端、离线优先的自动化 AI Agent。它使用 Flutter 构建 UI 层，使用 Bun/TypeScript 实现 Agent Runtime，并通过薄 Native Kernel 承接系统自动化、本地推理绑定与硬安全边界。

## 项目结构 (Monorepo)

- [client/](client/) 是 Flutter 跨平台客户端，负责界面、交互和状态展示。
- [agent/](agent/) 是 Bun/TypeScript Runtime，负责事件协议、模型路由、工具、Skill 和审批。
- [native/](native/) 包含 Rust 库、Flutter Rust Bridge 接口和平台能力说明。
- [i18n/](i18n/) 统一维护客户端和 Runtime 的中英文资源。
- [packages/](packages/) 存放 WebView 宿主和内置页面插件 SDK。
- [skills/](skills/) 存放随 Runtime 一起打包的内置技能。
- [scripts/](scripts/) 存放构建、启动和资源生成脚本。
- [docs/](docs/) 包含架构文档与系统设计说明。

## 文档

- [架构与实现计划](docs/architecture.md)
- [Agent Loop 实现方案](docs/agent-loop.md)
- [Memory 系统方案](docs/memory.md)
- [Flutter 架构规则](docs/flutter-architecture-rules.md)
- [Pub Workspaces 与共享翻译方案](docs/pub-workspaces.md)
- [Gateway 网关设计（JSON-RPC 2.0、WebSocket 事件与语义错误码）](docs/gateway.md)
- [事件协议方案](docs/event-protocol.md)
- [可观测性架构与开发计划](docs/observability.md)
- [可插拔工作区与 UI 插件完整方案（对话开发、实时预览、独立下载、SDK）](docs/workspace-plugins.md)
- [技能接入与管理](docs/skills-management.md) · [可导入的会议纪要示例](examples/skills/meeting-notes) · [Skill 系统方案](docs/skills.md)

## 对话与本机命令

普通对话由当前聊天模型识别意图、选择技能并提出本轮需要的工具。模型分类和正式回复分别计入调用预算。Runtime 校验权限、参数和审批，分类失败时不会改用关键词执行。模拟模型只提供演示回复和显式演示命令。

在本机桌面端启用「Zora 自管理」后，无需聊天模型也可使用 `/status` 和 `/history help`。例如 `/history preview 2 month` 统计两个月前的对话，`/history delete 2 month` 请求预览和审批。详见[技能接入与管理](docs/skills-management.md)。

## 生图直连

在「设置 → 模型 → 图片生成」启用生图模型。在对话输入框点击「生成图片」，或在编辑菜单里选择同名操作。看到「生图直连」后，输入提示词并按顺序添加参考图。发送后自动退出该模式。

直连只把本轮提示词和参考图发给生图模型，保留提示词原文，不调用聊天模型。普通对话中，聊天模型会收到本轮文本和附件类型来识别意图。若判定为单步生图且没有指定技能，Runtime 会将原文与参考图交给生图模型。需要确保跳过聊天模型时，请使用「生图直连」。

参考图支持本机 PNG、JPEG、WebP 文件，每张最多 10 MB，每次最多 4 张。Gemini 原生生图和 GPT Image 编辑接口支持多图。通义图片编辑按模型限制为 1 至 3 张。不支持参考图、附件读取失败或隐私策略阻止请求时，任务会报错，不会自动删除参考图重试。

## 界面和任务语言

在 **设置 → 常规 → 语言** 中选择跟随系统、简体中文或 English。首次使用时按系统语言列表匹配，找不到支持的语言时使用英文。切换后界面立即更新，设置保存在本机。新任务使用切换后的语言，已有任务、审批和历史消息保留原文。模型优先遵循用户的语言要求。

Flutter 和 Agent Runtime 共用 [i18n/arb](i18n/arb) 下的英文和简体中文资源。更新后在仓库根目录运行 `make i18n`，用 `make check-i18n` 校验。目录分工、参数规则及生成步骤见 [Pub Workspaces 方案](docs/pub-workspaces.md)。客户端未提供语言时，Runtime 可用环境变量 `ZORA_LOCALE=en` 指定英文，默认中文。详见[命令协议](docs/event-protocol.md#6-command-envelope)。

## 内置翻译插件（macOS）

同时更新并重启桌面端和本机 Agent，在系统设置中启用聊天模型。点击左侧「翻译」图标，窄窗口使用顶栏入口。输入原文、选择目标语言，点击「翻译」或按 ⌘ + Enter。支持流式显示、停止与复制。原文会发送给当前聊天模型，关闭后不保存。详见 [Plugin SDK 与验证方法](packages/plugin-sdk/README.md)。

## Roadmap

近期优先打通“任务工作区 -> 独立插件 -> 对话开发”闭环，复用现有 Agent Runtime。以下是交付计划，不代表能力已实现；完成状态以代码核验和验收证据为准。

| 里程碑 | 状态 | 交付与验收目标 |
|---|---|---|
| M0：现状与基线 | 待核验 | 盘点已实现、部分实现和仅设计能力；确认聊天、暂停、会话内换模型、审批及事件恢复的回归基线 |
| M1：工作区基础 | 计划中 | 接入 WorkspaceHost 与文档持久化，包装现有聊天；切换和重启可恢复，原会话行为无回归 |
| M2：独立插件闭环 | 计划中 | Web Host、受控 SDK、打包与安装可用；无需重编译即可加载新 UI，禁用/卸载保留用户文档 |
| M3：对话开发闭环 | 计划中 | 说“开发插件”即新增空白入口；右侧对话、主区域预览、自测和启用；失败保留上一版，草稿可恢复 |
| M4：翻译插件验收 | 计划中 | 在 Zora 内完成创建、两轮 UI 修改、自测和启用；导出的独立包可在另一实例安装，真实翻译与保存恢复通过验证 |
| M5：任务与平台扩展 | 后续 | 按需逐项交付图片、PPT、画板、声明式 Builder，以及升级分发和跨端认证；每项单独验收 |

M0-M4 按依赖推进；首版不建设独立 IDE、默认文件树/终端、插件市场或多人协作。权限隔离、事件恢复和可观测性随各阶段交付，不留到最后补齐。端侧推理、远程控制与系统自动化沿总架构的独立阶段推进，不因 UI 插件上线而视为完成。

详细开发步骤与验收用例见 [插件方案 P0-P4](docs/workspace-plugins.md#13-分阶段实现计划)；整体能力规划见 [总架构](docs/architecture.md)。此处 M 编号表示产品里程碑，不替代详细方案中的 P 阶段编号。完成里程碑时同步更新本表，并附对应测试、演示或发布记录。

## 本地开发指南

### 前期准备

1. **Bun**：
   确保您的系统已安装 Bun，用于运行 TypeScript Agent Runtime。
   ```bash
   bun --version
   ```

2. **Flutter SDK**：
   在仓库根目录运行 `flutter pub get` 解析工作区依赖，使用 `dart pub workspace list` 检查成员。各成员共用根目录的 `pubspec.lock`。

3. **Native 工具链**：
   安装 Rust 和目标平台的构建工具。Rust 工程位于 `native/`，使用 `make test-rust` 运行原生测试。修改桥接接口时，按 [Native Kernel 说明](native/README.md) 重新生成绑定。

### 快捷开发指令 (Makefile)

我们在根目录下配置了 `Makefile` 便于快速管理项目：

- **启动 Agent Runtime**：
  ```bash
  make dev-agent
  ```

- **运行 Agent、Flutter、共享包和 Rust 测试**：
  ```bash
  make test
  ```

- **运行 Agent Runtime 测试**：
  ```bash
  make test-agent
  ```

- **运行 Flutter Dart 界面与单元测试**：
  ```bash
  make test-dart
  ```

- **格式化 Agent 和 Dart 代码**
  ```bash
  make format
  ```

  Zed 保存 JavaScript 和 TypeScript 文件时会运行 ESLint。格式规则由 [ESLint Stylistic](eslint.config.mjs) 提供，保留联合类型和三元表达式的手动换行。

  在仓库根目录运行 `pnpm format agent` 可单独格式化 Agent，也可以将 `agent` 换成具体文件路径。运行 `pnpm format:check agent` 可检查错误和格式警告，不修改文件。`pnpm lint` 只报告全仓的 ESLint 错误。

- **清理所有编译缓存**：
  ```bash
  make clean
  ```

## 运行应用程序

在仓库根目录执行 `pnpm install --frozen-lockfile` 和 `flutter pub get`，再用 `pnpm dev` 或 `make dev` 联合启动 `client` 和 `agent`。macOS 可以直接运行 `make dev DEVICE=macos`。启动器优先复用健康的 Agent。若本机没有 Agent，启动器会开启 Bun 热重载，在 Flutter 退出时停止该进程。

桌面端 Flutter 会在本机没有 Agent 时自动拉起 Bun sidecar。也可以继续手动启动以便热重载 TypeScript：

```bash
make dev-agent
make run
```

只开 UI（sidecar 随进程退出）：

```bash
make run
```

Windows：

```powershell
./scripts/dev.ps1
```

如果想指定运行的设备平台（例如 macOS / windows），可以传入 `DEVICE` 参数：

```bash
make run DEVICE=macos
make run DEVICE=windows
```

Agent Runtime 默认只监听 `127.0.0.1:8080`。局域网调试需要显式打开：

```bash
ZORA_BIND_LAN=1 make dev-agent
```

工作区沙箱默认是仓库根目录（开发）或 `%LOCALAPPDATA%/Zora/workspace`（安装后）。可用 `ZORA_WORKSPACE` 覆盖。Flutter 客户端的连接地址在设置 → 常规 → Agent Runtime 地址。

### 移动端 Control

手机和模拟器不内嵌 Bun，只作为 Control：时间线、审批、技能、设置。窗口宽度小于 840 时走底栏五个 tab。

| 客户端 | 默认 Agent 地址 |
|--------|-----------------|
| Android 模拟器 | `ws://10.0.2.2:8080` |
| iOS 模拟器 | `ws://127.0.0.1:8080` |
| 真机（同一 Wi-Fi） | 设置里填 `ws://<桌面局域网 IP>:8080`，桌面需 `ZORA_BIND_LAN=1` |

先在桌面启动 Agent（模拟器可只绑 loopback；真机必须 LAN），再 `make run DEVICE=android` 或 `DEVICE=ios`。

### 设备配对

桌面 Node 在 **设置 → 设备** 生成 6 位配对码和二维码。手机在同一页输入配对码（P3 不扫码）。配对后手机发签名的 `CommandEnvelope`（`device.command`），桌面 Node 创建 remote run 并走审批；审批事件会广播到所有已连接客户端。

局域网二维码里的地址来自 Agent 的 advertised URL。桌面需要：

```bash
ZORA_BIND_LAN=1 make dev-agent
```

P3 的 relay 就是 Agent 自己的 WebSocket，没有单独进程，也还没有 E2E 加密（P4）。
