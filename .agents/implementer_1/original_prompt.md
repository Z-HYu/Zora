## 2026-06-16T14:28:04Z
你现在的身份是 implementer_1。你的工作目录是 /Users/a1111/workspace/Zora/.agents/implementer_1/。

任务目标：
根据调研报告，修改 /Users/a1111/workspace/Zora/apps/zora_flutter 项目下的相关代码，在交互元素上添加 hover 时的 `SystemMouseCursors.click` 鼠标悬浮手势。

需要修改的三个文件及具体更改建议如下：

1. apps/zora_flutter/lib/ui/app_shell.dart
对以下所有 InkWell 组件配置属性 `mouseCursor: SystemMouseCursors.click`：
   - 新对话 (New Chat) 按钮 (约 341 行的 InkWell)
   - 底部操作中心 - 系统设置按钮 (约 474 行的 InkWell)
   - 底部操作中心 - 升级 Plus 按钮 (约 496 行的 InkWell)
   - 侧边栏工具链接 (约 533 行 _buildSidebarToolLink 函数中的 InkWell)
   - 文件夹头部 (约 574 行 _buildFolderHeader 函数中的 InkWell)
   - 运行历史项 (约 642 行 _buildRunItem 函数中的 InkWell)

2. apps/zora_flutter/lib/ui/pages/pages.dart
   - 快捷建议卡片 (约 109 行 _buildSuggestionCard 函数中的 InkWell)：配置属性 `mouseCursor: SystemMouseCursors.click`
   - 返回主页按钮 (约 290-297 行的 ShadButton)：用 `MouseRegion(cursor: SystemMouseCursors.click, child: ...)` 包裹该 ShadButton
   - 启用按钮 (约 636 行的 ShadButton.outline)：用 `MouseRegion(cursor: SystemMouseCursors.click, child: ...)` 包裹该 ShadButton
   - 删除按钮 (约 645-654 行的 IconButton)：配置属性 `mouseCursor: SystemMouseCursors.click`
   - 服务商选择器 (约 679 行 the ShadSelect)：用 `MouseRegion(cursor: SystemMouseCursors.click, child: ...)` 包裹该 ShadSelect
   - 注册并激活模型按钮 (约 757-762 行的 ShadButton)：用 `MouseRegion(cursor: SystemMouseCursors.click, child: ...)` 包裹该 ShadButton

3. apps/zora_flutter/lib/ui/widgets/voice_input.dart
   - 发送录音命令按钮 (约 164 行的 IconButton)：配置属性 `mouseCursor: SystemMouseCursors.click`

修改完成后，请执行以下命令验证代码的正确性：
- 在 `apps/zora_flutter` 目录下运行 `flutter analyze` 确保没有任何 error 级别的报错。

输出文档要求：
- 在你的工作目录下编写 `changes.md`（修改记录）与 `handoff.md`（移交报告，包含你所执行的编译/检查命令及其完整输出结果）。

完成后通过 send_message 向 main agent (conversation ID: e952ecba-6734-4319-8cd7-fc7c3238e4e2) 发送消息报告完成，并提供报告的绝对路径。
