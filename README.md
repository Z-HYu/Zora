# Zora

Zora 是一款跨端、离线优先的自动化 AI Agent。它使用 Flutter 构建 UI 层，使用 Bun/TypeScript 实现 Agent Runtime，并通过薄 Native Kernel 承接系统自动化、本地推理绑定与硬安全边界。

## 项目结构 (Monorepo)

- `apps/zora_flutter`: Flutter 跨平台客户端应用程序。
- `core/zora_agent`: Bun/TypeScript 编写的 Agent Runtime，负责事件协议、模型路由、工具注册、Skill 系统与审批编排。
- `native/zora_kernel`: 薄 Native Kernel，占位承接 OS 自动化、平台权限、本地推理绑定和安全能力。
- `docs/`: 包含架构文档与系统设计说明。

## 文档

- [架构与实现计划](docs/architecture.md)
- [Agent Loop 实现方案](docs/agent-loop.md)
- [Memory 系统方案](docs/memory.md)
- [Flutter 架构规则](docs/flutter-architecture-rules.md)
- [事件协议方案](docs/event-protocol.md)
- [可观测性架构与开发计划](docs/observability.md)
- [可插拔工作区与 UI 插件完整方案（对话开发、实时预览、独立下载、SDK）](docs/workspace-plugins.md)
- [Skill 系统方案](docs/skills.md)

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
   项目目前使用 Homebrew 预装的 Flutter SDK，位于 `/opt/homebrew/bin/flutter`。

3. **Native 工具链**：
   Native Kernel 第一阶段只保留占位；实现 OS 自动化和本地推理绑定时再按平台安装 Rust、Xcode、Android Studio 或 Windows SDK。

### 快捷开发指令 (Makefile)

我们在根目录下配置了 `Makefile` 便于快速管理项目：

- **启动 Agent Runtime**：
  ```bash
  make dev-agent
  ```

- **运行所有测试**（同时包含 Bun/TypeScript 测试和 Flutter Dart 测试）：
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

- **自动格式化所有代码**：
  ```bash
  make format
  ```

- **清理所有编译缓存**：
  ```bash
  make clean
  ```

## 运行应用程序

先启动 Bun/TypeScript Agent Runtime：

```bash
make dev-agent
```

再启动 Flutter 客户端：

```bash
make run
```

如果想指定运行的设备平台（例如 macOS），可以传入 `DEVICE` 参数：

```bash
make run DEVICE=macos
```
