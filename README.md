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
- [Skill 系统方案](docs/skills.md)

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
