# Zora Flutter 客户端

客户端位于 `client`，Dart 包名为 `zora_flutter`。在仓库根目录安装依赖并启动桌面开发环境。

```sh
pnpm install --frozen-lockfile
flutter pub get
make dev
```

`make dev` 从 [agent](../agent) 启动或复用本机 Runtime，再从客户端目录运行 Flutter。Windows 可在仓库根目录执行 [scripts/dev.ps1](../scripts/dev.ps1)。

在 `client` 中使用 `flutter test --no-pub` 运行客户端测试。若要检查本机 Runtime 的启动和命令收发，安装 Bun 后执行 `flutter test --no-pub tool/run_commands_smoke_test.dart`。

详见[客户端架构](lib/README.md)和 [Pub Workspaces 与共享翻译方案](../docs/pub-workspaces.md)。
