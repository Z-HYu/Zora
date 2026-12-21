# Zora WebView 管理

本包管理 Flutter 窗口内的可信本地页面。主应用的 macOS 内置翻译页已接入。包内不读取 AgentClient、用户凭据或工作区文件，也不提供工具调用接口。

## 挂载

接入时在 Flutter 宿主的 pubspec 中声明本地依赖。以 Zora Flutter 主应用为例：

```yaml
dependencies:
  zora_web_host:
    path: packages/zora_web_host
```

每个窗口创建一个 `WebViewManager`，在布局断点之外保持一个 `WebViewHost(manager: manager)` 挂载。管理器由创建它的 State 在退出时释放。可参考 [示例](example/main.dart)。

```dart
final manager = WebViewManager();
manager.open((
  workspaceId: 'translation-A',
  pluginId: 'builtin.translation',
  documentId: 'article-A',
  html: '<main>示例</main>',
));
```

- `open` 与 `activate` 同步更新选中项。用 `statusOf` 和 Listenable 观察加载结果。重复打开相同工作区会复用实例。复用 ID 前必须先关闭不同的文档、插件或 HTML。
- `suspend()` 用于离开 Web 工作区。重新进入时调用 `activate(id)`。宿主 Widget 处理应用隐藏、恢复和内存压力。页面可监听 `zora-visibility` 的布尔型 `event.detail`，自行暂停媒体、动画和轮询。隐藏不保证 JS 停止运行。
- 当用户很可能打开插件时，可在首帧后空闲调用 `prewarm()`。最多创建一个从未绑定业务的空白实例。打开不会等待预热完成。超时、进入后台或内存压力会释放空白实例。
- 桌面端默认最多常驻 3 个，后台空闲 10 分钟回收。移动端为 2 个和 2 分钟。上限是软限制，保存期间或没有可安全释放的页面时可能临时超出。应用前台的当前页不参与自动回收。
- `loadTimeFor(id)` 记录最近一次创建到页面加载和视图恢复结束的耗时。保活切换不会刷新该值。首帧实际显示、业务交互就绪和原生进程内存需要另外测量。

## 编辑和恢复

调用 `setDirty(id, true)` 保护未保存编辑。确认文档或草稿已持久化后再清除。页面可提供以下同步接口，宿主额外记录滚动坐标。

```js
window.zoraView = {
  canRelease: () => !editor.hasPendingEdits,
  save: () => ({ selection: editor.selection }),
  restore: state => { if (state) editor.selection = state.selection }
}
```

视图快照按 URI 编码后最多 64 KiB，仅保留在管理器内存中。保存超时、出错、返回 Promise、超限或拒绝释放时保留原页面。`evict` 回收后台实例，`reload` 重建当前实例，`close` 移除工作区和快照。调用方应检查返回值，`false` 表示操作未执行。管理器销毁、进程退出和渲染进程崩溃无法保证最后一次保存，文档仍需由应用独立持久化。

## 平台和边界

默认适配器基于 webview_flutter，提供 macOS、iOS、Android 路径。macOS 沙盒测试壳需要启用网络客户端 entitlement。Windows、Linux 和 Web 需额外的 repository 和 viewBuilder，默认返回不支持的平台错误。

只加载宿主自带的可信 HTML 片段。页面使用内联 JS、CSS 和 data 图片。导航拦截和 CSP 不能保证第三方代码隔离，也不提供独立 Cookie 和存储分区。不要使用远程网页、用户上传或模型生成的 HTML。不支持插件安装、跨重启恢复或第三方权限策略。

默认不注册 JS 通道。显式传入 `WebViewManager(bridgeFactory: ...)` 时，宿主为每个可信页面创建独立的 `WebMessageBridge`，通过 `ZoraBridge` 接收 JSON，以固定接收函数回传。重载或释放页面时撤销旧绑定。身份和动作校验见[应用层 Bridge](../../lib/workspace_host/plugin_bridge.dart)。

## 验证

在本包目录执行 `flutter pub get`、`dart analyze` 和 `flutter test`。测试使用可控的实例替身，不需要启动平台浏览器。原生验证可将示例作为临时 Flutter 应用入口，添加指向本包的路径依赖，在 A 输入内容，切到 B 后返回 A，再打开 C 并回收后台，最后重新打开 A 验证恢复。
