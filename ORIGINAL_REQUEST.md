# Original User Request

## Initial Request — 2026-06-16T14:26:34Z

在 `zora_flutter` 桌面端应用中，为所有主要界面的可点击交互元素（如按钮、树节点、Tab页签、可点击卡片、语音输入按钮等）配置鼠标悬停手型光标（SystemMouseCursors.click），以优化桌面端交互体验，并确保项目通过编译分析。

Working directory: /Users/a1111/workspace/Zora
Integrity mode: development

## Requirements

### R1. Clickable Pointer Cursor in Flutter Desktop
为主要界面的所有可点击 and 可交互元素添加 Hover 悬停时的 `SystemMouseCursors.click` 光标。
- 适用范围：当前可见的主界面（侧边栏、主面板、Settings 设置面板、语音输入等）。
- 技术方案：
  - 对没有自带 Hover光标的自定义手势组件（如 `GestureDetector`），使用 `MouseRegion(cursor: SystemMouseCursors.click, child: ...)` 进行包装。
  - 对于已有的组件（如 `InkWell` 等），确保其正确响应并显示 `click` 指针。

### R2. Compile and Code Quality Check
确保优化后的代码没有编译错误，运行静态分析工具没有 errors 级别的警告。

## Acceptance Criteria

### Interactive UI Cursors
- [ ] **侧边栏历史树节点和操作按钮**：悬停时均显示 click pointer 光标。
- [ ] **主控制台面板 (Welcome Console)**：所有的快捷操作按钮在悬停时显示 click pointer光标。
- [ ] **设置面板 (Settings Panel)**：左侧 Tab 页签、模型配置项、新增模型等可点击操作的按钮在悬停时显示 click pointer 光标。
- [ ] **语音输入 (Voice Input)**：麦克风录音按钮在悬停时显示 click pointer 光标。

### Verification / Stability
- [ ] 运行 `flutter analyze` 结果为 0 error，表示无编译及严重代码质量问题。
