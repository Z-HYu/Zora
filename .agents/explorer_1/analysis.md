# Zora Flutter 交互元素鼠标手势调研报告 (analysis.md)

本报告对 `/Users/a1111/workspace/Zora/apps/zora_flutter` 项目中关键交互元素对应的具体 Dart 代码文件与 Widget 结构进行了分析和确认，并针对桌面端/Web 端所需的鼠标悬浮手势（`SystemMouseCursors.click`）提出了具体修改建议。

---

## 1. 侧边栏历史树节点和操作按钮

此部分交互元素主要在 `lib/ui/app_shell.dart` 中实现。

### 1.1. 新对话 (New Chat) 按钮
* **文件路径**: `lib/ui/app_shell.dart`
* **代码行号**: 第 341-371 行
* **Widget 结构**:
  ```dart
  InkWell(
    onTap: () { ... },
    borderRadius: BorderRadius.circular(8),
    child: Container( ... ),
  )
  ```
* **现有实现**: `InkWell`
* **修改建议**: 在 `InkWell` 属性中显式添加 `mouseCursor: SystemMouseCursors.click`。

### 1.2. 侧边栏工具链接（插件、自动化）
* **文件路径**: `lib/ui/app_shell.dart`
* **代码行号**: 第 532-547 行（在 `_buildSidebarToolLink` 函数中实现，并于 410、412 行调用）
* **Widget 结构**:
  ```dart
  InkWell(
    onTap: () {},
    borderRadius: BorderRadius.circular(6),
    child: Padding( ... ),
  )
  ```
* **现有实现**: `InkWell`
* **修改建议**: 在 `InkWell` 属性中显式添加 `mouseCursor: SystemMouseCursors.click`。

### 1.3. 项目/运行历史折叠文件夹头部 (Folder Header)
* **文件路径**: `lib/ui/app_shell.dart`
* **代码行号**: 第 569-614 行（在 `_buildFolderHeader` 函数中实现，并于 554 行调用）
* **Widget 结构**:
  ```dart
  InkWell(
    onTap: () { ... },
    borderRadius: BorderRadius.circular(4),
    child: Padding( ... ),
  )
  ```
* **现有实现**: `InkWell`
* **修改建议**: 在 `InkWell` 属性中显式添加 `mouseCursor: SystemMouseCursors.click`。

### 1.4. 历史记录树节点/运行历史项 (Run Item)
* **文件路径**: `lib/ui/app_shell.dart`
* **代码行号**: 第 616-700 行（在 `_buildRunItem` 函数中实现，并于 562 行被 map 调用）
* **Widget 结构**:
  ```dart
  InkWell(
    onTap: () { ... },
    borderRadius: BorderRadius.circular(4),
    child: Container( ... ),
  )
  ```
* **现有实现**: `InkWell`
* **修改建议**: 在 `InkWell` 属性中显式添加 `mouseCursor: SystemMouseCursors.click`。

### 1.5. 底部操作中心 - 系统设置按钮
* **文件路径**: `lib/ui/app_shell.dart`
* **代码行号**: 第 474-495 行
* **Widget 结构**:
  ```dart
  InkWell(
    onTap: () { ... },
    borderRadius: BorderRadius.circular(6),
    child: Padding( ... ),
  )
  ```
* **现有实现**: `InkWell`
* **修改建议**: 在 `InkWell` 属性中显式添加 `mouseCursor: SystemMouseCursors.click`。

### 1.6. 底部操作中心 - 升级 Plus 按钮
* **文件路径**: `lib/ui/app_shell.dart`
* **代码行号**: 第 496-521 行
* **Widget 结构**:
  ```dart
  InkWell(
    onTap: () { ... },
    borderRadius: BorderRadius.circular(6),
    child: Container( ... ),
  )
  ```
* **现有实现**: `InkWell`
* **修改建议**: 在 `InkWell` 属性中显式添加 `mouseCursor: SystemMouseCursors.click`。

---

## 2. 主控制台面板 (Welcome Console) 的所有快捷操作按钮

此部分交互元素主要在 `lib/ui/pages/pages.dart` 的 `WelcomeHomeConsole` 组件中实现。

### 2.1. 快捷建议卡片（如：🧹 磁盘清理建议 / 🤖 连接本地 AI 模型）
* **文件路径**: `lib/ui/pages/pages.dart`
* **代码行号**: 第 109-160 行（在 `_buildSuggestionCard` 函数中实现，并在 `build` 中被调用）
* **Widget 结构**:
  ```dart
  InkWell(
    onTap: () => onSuggestionClick(prompt),
    borderRadius: BorderRadius.circular(12),
    child: Container( ... ),
  )
  ```
* **现有实现**: `InkWell`
* **修改建议**: 在 `InkWell` 属性中显式添加 `mouseCursor: SystemMouseCursors.click`。

---

## 3. 设置面板 (Settings Panel) 的左侧 Tab 页签、模型配置项、新增模型等可点击按钮

此部分交互元素主要在 `lib/ui/pages/pages.dart` 的 `SettingsWorkspace` 组件中实现。

### 3.1. 左侧 Tab 页签按钮
* **文件路径**: `lib/ui/pages/pages.dart`
* **代码行号**: 第 320-364 行（在 `_buildSettingsTabButton` 函数中实现，并于 286-288 行调用）
* **Widget 结构**:
  ```dart
  MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: () { ... },
      child: AnimatedContainer( ... ),
    ),
  )
  ```
* **现有实现**: 已经使用了 `MouseRegion` 包裹 `GestureDetector` 并设置了 `cursor: SystemMouseCursors.click`。
* **修改建议**: 无需修改，保持现状。

### 3.2. 返回主页 (返回主控台) 按钮
* **文件路径**: `lib/ui/pages/pages.dart`
* **代码行号**: 第 290-297 行
* **Widget 结构**:
  ```dart
  SizedBox(
    width: double.infinity,
    child: ShadButton(
      size: ShadButtonSize.sm,
      onPressed: widget.onClose,
      child: const Text('返回主页'),
    ),
  )
  ```
* **现有实现**: `ShadButton`
* **修改建议**: 用 `MouseRegion` 包裹该按钮，添加手势：
  ```dart
  MouseRegion(
    cursor: SystemMouseCursors.click,
    child: ShadButton( ... ),
  )
  ```

### 3.3. 已配置模型项 - 启用按钮
* **文件路径**: `lib/ui/pages/pages.dart`
* **代码行号**: 第 636-642 行
* **Widget 结构**:
  ```dart
  ShadButton.outline(
    size: ShadButtonSize.sm,
    onPressed: () { ... },
    child: const Text('启用'),
  )
  ```
* **现有实现**: `ShadButton.outline`
* **修改建议**: 用 `MouseRegion` 包裹该按钮：
  ```dart
  MouseRegion(
    cursor: SystemMouseCursors.click,
    child: ShadButton.outline( ... ),
  )
  ```

### 3.4. 已配置模型项 - 删除按钮
* **文件路径**: `lib/ui/pages/pages.dart`
* **代码行号**: 第 645-654 行
* **Widget 结构**:
  ```dart
  IconButton(
    icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18),
    onPressed: () { ... },
    tooltip: '删除配置',
    splashRadius: 16,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints(),
  )
  ```
* **现有实现**: `IconButton`
* **修改建议**: 在 `IconButton` 属性中显式添加 `mouseCursor: SystemMouseCursors.click`。

### 3.5. 注册新云端模型 - 服务商选择器
* **文件路径**: `lib/ui/pages/pages.dart`
* **代码行号**: 第 679-718 行
* **Widget 结构**:
  ```dart
  ShadSelect<String>(
    placeholder: const Text('选择服务商'),
    options: const [ ... ],
    selectedOptionBuilder: (context, value) => Text(value),
    onChanged: (value) { ... },
  )
  ```
* **现有实现**: `ShadSelect`
* **修改建议**: 用 `MouseRegion` 包裹该选择组件：
  ```dart
  MouseRegion(
    cursor: SystemMouseCursors.click,
    child: ShadSelect<String>( ... ),
  )
  ```

### 3.6. 注册新云端模型 - 注册并激活模型按钮
* **文件路径**: `lib/ui/pages/pages.dart`
* **代码行号**: 第 757-762 行
* **Widget 结构**:
  ```dart
  SizedBox(
    width: double.infinity,
    child: ShadButton(
      onPressed: _submitModel,
      child: const Text('注册并激活模型'),
    ),
  )
  ```
* **现有实现**: `ShadButton`
* **修改建议**: 用 `MouseRegion` 包裹该按钮：
  ```dart
  MouseRegion(
    cursor: SystemMouseCursors.click,
    child: ShadButton( ... ),
  )
  ```

---

## 4. 语音输入 (Voice Input) 的麦克风录音按钮

此部分交互元素主要在 `lib/ui/widgets/voice_input.dart` 中实现。

### 4.1. 麦克风录音按钮
* **文件路径**: `lib/ui/widgets/voice_input.dart`
* **代码行号**: 第 90-117 行
* **Widget 结构**:
  ```dart
  MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: _toggleListening,
      child: AnimatedContainer( ... ),
    ),
  )
  ```
* **现有实现**: 已经使用了 `MouseRegion` 包裹 `GestureDetector` 并设置了 `cursor: SystemMouseCursors.click`。
* **修改建议**: 无需修改，保持现状。

### 4.2. 发送录音命令按钮
* **文件路径**: `lib/ui/widgets/voice_input.dart`
* **代码行号**: 第 164-172 行
* **Widget 结构**:
  ```dart
  IconButton(
    icon: const Icon(Icons.send, color: Colors.blue),
    onPressed: () { ... },
  )
  ```
* **现有实现**: `IconButton`
* **修改建议**: 在 `IconButton` 属性中显式添加 `mouseCursor: SystemMouseCursors.click`。
