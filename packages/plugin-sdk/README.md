# Zora Plugin SDK · 可信内置页面 v1

macOS 桌面端将 [SDK](zora.js) 和[翻译页](../../apps/zora_flutter/assets/plugins/translation.html)作为本地资产打包。宿主在页面脚本之前注入 `window.zora`。可用类型见 [zora.d.ts](zora.d.ts)。

## 发起翻译

```js
const context = await zora.workspace.getContext();
const unsubscribe = zora.agent.subscribe(event => {
  if (event.type === "agent.delta") output.value += event.text;
  if (event.type === "agent.failed") showError(event.code);
});
const { taskId } = await zora.agent.startTask({
  actionId: "translation.translate_selection",
  input: { text: "Hello", target_language: "中文" }
});
// 停止正在进行的任务时调用 await zora.agent.cancel(taskId)
// 页面不再需要结果时调用 unsubscribe()
```

- `zora.ready` 完成表示本页桥接已建立。模型是否可用在提交任务时检查。每页同一时间只接受一个任务。
- 支持中文、英语、日语、韩语、法语、德语和西班牙语。传入待译文本，最多 12000 个 UTF-16 代码单元。当前示例翻译整个输入框。
- `startTask` 返回受理结果。订阅先于提交建立，按 `taskId` 区分任务。事件为 `agent.delta`、`agent.completed`、`agent.cancelled` 或 `agent.failed`。事件序号从 1 开始。将译文作为文本渲染。
- 请求失败时 Promise 会拒绝，异常的 `code` 包括 `HOST_DISCONNECTED`、`CAPABILITY_DENIED`、`MODEL_UNAVAILABLE`、`INVALID_INPUT`、`BUSY` 和 `TIMEOUT`。流中断后由用户决定是否重试，不自动重复扣费调用。

## 边界

本版仅注册 `builtin.translation`。JS 使用 `ZoraBridge.postMessage`，宿主将安全编码的 JSON 传给固定接收函数。SDK 只公开工作区上下文和翻译动作，页面不能选择服务地址、获取密钥、执行工具或任意发送宿主命令。

Flutter 经原有 AgentClient 连接本机 Bun。每次请求先用 `plugin.open` 获取绑定当前连接和工作区的 10 秒一次性挑战。宿主与网关用进程启动时生成的本机私有凭据相互校验。Flutter 确认网关身份后才发送含原文的 `plugin.start`。`plugin.cancel` 校验连接、工作区和任务归属。网关只向原连接返回 `plugin.reply` 和 `plugin.stream`，Flutter 再按实例持有的任务 ID 分发。关闭页面或断开连接会中止本次临时翻译。

翻译遵循新聊天默认的 `allow_cloud`，按当前启用的聊天模型发送原文。未配置模型或仅启用 Mock 时拒绝执行。翻译直接复用模型路由与流式适配器，不带聊天历史、技能和工具。不会创建聊天或保存文档。插件安装、用户代码隔离与文档提案属于后续阶段。

## 验证

在仓库根目录运行，macOS 集成测试需要已解析 Flutter 依赖。

```sh
bun test packages/plugin-sdk/zora.test.ts
(cd core/zora_agent && bun test test/plugin_gateway.test.ts)
(cd apps/zora_flutter && flutter pub get && flutter test test/workspace_host)
bun scripts/test_translation.ts
```

集成测试会在临时目录启动独立 Runtime，通过原生 WKWebView 点击翻译，使用本机 OpenAI 兼容测试端点检查增量、特殊字符和聊天记录隔离。可选参数 `--lms=<本机已下载的模型标识>` 让测试端点通过 LM Studio 离线 CLI 实际翻译固定的 Hello 样例。
