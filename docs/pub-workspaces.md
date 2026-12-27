# Pub Workspaces 与共享翻译方案

Flutter 应用、翻译包、WebView 宿主和插件 SDK 使用一个 [Pub Workspace](https://dart.dev/tools/pub/workspaces)。中英文资源独立放在仓库根目录的 `i18n/arb/`。Flutter 和 Agent Runtime 分别使用 Dart 和 TypeScript 访问这两份文件。

## 目录与依赖

```text
pubspec.yaml                        工作区成员和 Dart SDK 约束
pubspec.lock                        工作区统一的依赖版本
i18n/
  pubspec.yaml                      Flutter 包 i18n
  arb/app_en.arb                    英文模板、参数类型、Runtime 键名
  arb/app_zh.arb                    简体中文
  l10n.yaml                         Flutter 生成配置
  lib/i18n.dart                     Dart 公共入口
  lib/src/generated/                Flutter 生成的类型和各语言实现
  runtime/catalog.ts                Bun 加载同一对 ARB，按语言格式化消息
  runtime/keys.generated.ts         Runtime 键到 ARB 键和参数的映射
client/                             界面、语言偏好、命令中的 locale
packages/web_host/                  可复用的 WebView 生命周期管理
packages/plugin-sdk/                随应用打包的浏览器 SDK
agent/src/i18n/                     当前请求语言、错误码和 t() 适配
native/                             Rust 工程和 Flutter 桥接接口
scripts/i18n.ts                     校验资源，生成 TS 映射和 iOS 权限说明
```

目录按职责命名。`client` 是多端客户端，`agent` 是 Agent Runtime。目录名和包名独立，现有 Dart 包名 `zora_flutter`、`zora_web_host` 和 pnpm 包名 `zora_agent` 保持不变。桌面客户端从仓库根目录定位 `agent/src/index.ts`，以 `agent` 为工作目录启动 Bun。

根 [pubspec.yaml](../pubspec.yaml) 显式列出四个成员，每个成员声明 `resolution: workspace`。应用通过版本约束依赖 `i18n`、`zora_web_host` 和 `zora_plugin_sdk`，Pub 从工作区匹配本地版本。只提交根锁文件。客户端在 `client/pubspec.yaml` 中通过 `path: rust_builder` 引用桥接插件。CargoKit 构建根目录的 [Rust 工程](../native/Cargo.toml)。Bun 和 pnpm 继续处理 TypeScript 依赖，Runtime 可单独构建。

## 两个旧目录有什么区别

| 原位置 | 原职责 | 现在的位置 |
| --- | --- | --- |
| 客户端的 `lib/l10n/` | Flutter 的 ARB、生成的强类型接口和 `BuildContext` 扩展 | 资源放在 `i18n/arb/`，Dart 接口从 `package:i18n/i18n.dart` 导入 |
| `agent/src/i18n/` | Runtime 的双语字典、当前请求语言和错误码转换 | 字典已并入同一对 ARB。请求上下文和协议转换仍在 Runtime 内 |

`i18n` 是跨语言的基础目录，`l10n` 仍出现在 Flutter 的生成命令和 `context.l10n` 中。共享的部分是消息及其参数。设备偏好、并发请求和协议错误码分别归各自的调用方管理。

## 一条消息如何复用

以“新对话”为例。英文模板中的 `appNewChat` 带有 `@appNewChat` 元数据，其中 `x-runtime` 的值为 `host.newChat`。中文文件在 `appNewChat` 下维护对应译文。

- Flutter 组件读取 `context.l10n.appNewChat`。展示层中没有 `BuildContext` 的代码可使用 `appStringsProvider`。
- Runtime 在命令或任务的语言作用域内调用 `t("host.newChat")`。Bun 静态导入两份 ARB，构建时一并打包。
- Flutter 跟随系统时使用首个支持的语言，无匹配时使用英文。新任务携带当前语言。旧客户端缺少语言字段时，Runtime 读取 `ZORA_LOCALE`，默认中文。已有任务、审批记录和历史消息保留原文。
- 系统权限弹窗可能早于 Flutter 启动。iOS 的局域网权限说明由 `appLocalNetwork` 生成，系统按应用语言选择对应的 `InfoPlist.strings`。

## 如何新增或修改文案

1. 先检查是否已有语义相同的键。界面通用操作使用 `app` 前缀，特定功能使用 `run`、`skill` 等前缀。只在 Runtime 使用的消息可以用 `runtime` 前缀。
2. 同时修改 [app_en.arb](../i18n/arb/app_en.arb) 和 [app_zh.arb](../i18n/arb/app_zh.arb)。对 Runtime 暴露的消息，在英文模板的 `@键名` 下声明唯一的 `x-runtime`。已有协议键名和工具 ID 保持稳定。
3. 两种语言使用相同的参数名，语序可以不同。Runtime 支持 `{name}` 形式的 `String` 和 `num`，调用顺序由英文模板的 `placeholders` 定义。Flutter 专用消息可用 ICU 复数。Runtime 需要单复数时分别定义消息，由调用处按数量选取。
4. 在根目录运行 `make i18n`。提交 ARB 和生成结果，生成的 Dart 文件、TS 映射和 iOS 权限说明均由命令更新。
5. 测试中英文切换、空状态和失败路径。对于任务文案，覆盖两个语言不同的并发请求。用户输入、历史记录、第三方诊断、文件路径和协议值按原文保留。

## 开发与验收

首次检出、移动目录或依赖变化后，从仓库根目录执行以下命令。已打开的 IDE 运行配置应将 Flutter 工作目录指向 `client`。

```sh
pnpm install --frozen-lockfile
flutter pub get
dart pub workspace list
make i18n
make check-i18n
make test
```

`make check-i18n` 只需 Bun，检查中英文键、占位符、Runtime 映射和 iOS 权限文案。验证已提交的 Dart 产物时，可在干净的检出目录执行 `make i18n` 后运行 `git diff --exit-code -- i18n/lib/src/generated`。`make test` 覆盖 Runtime、插件 SDK、共享翻译、WebView 宿主、Flutter 应用和 Rust 库。

没有 Make 时，先运行 `bun scripts/i18n.ts`，再进入 `i18n/` 执行 `flutter gen-l10n`。只校验资源时在根目录运行 `bun scripts/i18n.ts --check`。语言如何随命令传输见[事件协议](event-protocol.md#6-command-envelope)。
