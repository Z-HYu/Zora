# Changes

本修改主要是在交互元素上添加 hover 时的 `SystemMouseCursors.click` 鼠标悬浮手势。

## 修改的文件与具体更改

### 1. `apps/zora_flutter/lib/ui/app_shell.dart`
对以下 InkWell 组件配置了属性 `mouseCursor: SystemMouseCursors.click`：
- **新对话 (New Chat) 按钮** (约 341 行的 InkWell)
- **底部操作中心 - 系统设置按钮** (约 474 行的 InkWell)
- **底部操作中心 - 升级 Plus 按钮** (约 496 行的 InkWell)
- **侧边栏工具链接** (约 533 行 `_buildSidebarToolLink` 函数中的 InkWell)
- **文件夹头部** (约 574 行 `_buildFolderHeader` 函数中的 InkWell)
- **运行历史项** (约 642 行 `_buildRunItem` 函数中的 InkWell)

### 2. `apps/zora_flutter/lib/ui/pages/pages.dart`
- **快捷建议卡片** (约 109 行 `_buildSuggestionCard` 函数中的 InkWell)：配置属性 `mouseCursor: SystemMouseCursors.click`
- **返回主页按钮** (约 290-297 行的 ShadButton)：使用 `MouseRegion(cursor: SystemMouseCursors.click, child: ...)` 包裹该 ShadButton
- **启用按钮** (约 636 行的 ShadButton.outline)：使用 `MouseRegion(cursor: SystemMouseCursors.click, child: ...)` 包裹该 ShadButton
- **删除按钮** (约 645-654 行的 IconButton)：配置属性 `mouseCursor: SystemMouseCursors.click`
- **服务商选择器** (约 679 行的 ShadSelect)：使用 `MouseRegion(cursor: SystemMouseCursors.click, child: ...)` 包裹该 ShadSelect
- **注册并激活模型按钮** (约 757-762 行的 ShadButton)：使用 `MouseRegion(cursor: SystemMouseCursors.click, child: ...)` 包裹该 ShadButton

### 3. `apps/zora_flutter/lib/ui/widgets/voice_input.dart`
- **发送录音命令按钮** (约 164 行的 IconButton)：配置属性 `mouseCursor: SystemMouseCursors.click`
