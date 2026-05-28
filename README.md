# Zora

Zora 是一款跨端、离线优先的自动化 AI Agent。它使用 Flutter 构建 UI 层，并结合 Rust Core 实现底层 Agent 运行时与安全性审计。

## 项目结构 (Monorepo)

- `apps/zora_flutter`: Flutter 跨平台客户端应用程序。
- `core/zora_core`: Rust 编写的 Agent 核心库，为客户端提供底层逻辑及 FFI 支持。
- `docs/`: 包含架构文档与系统设计说明。

## 本地开发指南

### 前期准备

1. **Rust 工具链**：
   确保您的系统已安装 Rust。如果未处于系统的 `PATH` 环境变量中，请使用以下命令加载：
   ```bash
   source $HOME/.cargo/env
   ```

2. **Flutter SDK**：
   项目目前使用 Homebrew 预装的 Flutter SDK，位于 `/opt/homebrew/bin/flutter`。

3. **代码生成器**：
   安装 `flutter_rust_bridge_codegen` 用于自动生成 Rust <-> Dart 桥接代码：
   ```bash
   cargo install flutter_rust_bridge_codegen
   ```

### 快捷开发指令 (Makefile)

我们在根目录下配置了 `Makefile` 便于快速管理项目：

- **生成桥接代码 (FFI)**：
  ```bash
  make generate
  ```

- **运行所有测试**（同时包含 Rust 单元测试和 Flutter Dart 测试）：
  ```bash
  make test
  ```

- **运行 Rust 核心层单元测试**：
  ```bash
  make test-rust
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

在项目根目录下，直接运行以下命令即可（这会自动生成桥接代码并启动客户端）：

```bash
make run
```

如果想指定运行的设备平台（例如 macOS），可以传入 `DEVICE` 参数：

```bash
make run DEVICE=macos
```
