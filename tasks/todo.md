# Riverpod 迁移执行清单

配套 [迁移方案、状态归属和测量记录](plan.md)。下表保留原方案的阶段、过渡文件名和检查点。当前实现和实测数据见 [R0–R6 实施记录](../docs/state-management-refactor.md)。编号项按最终功能核对，历史阶段未单独执行的检查点保留未勾选。下文省略 Flutter 应用目录 `apps/zora_flutter/`，业务源码路径从 `lib/` 起算，单独的文件名按所属功能目录查找。`docs/` 和 `.agents/` 位于仓库根目录。M 表示每批主要改动约 3–5 个文件。

每项执行对应的 `flutter test`，例如 `flutter test test/features/runs/run_view_model_test.dart`。下表中的测试名省略 `_test.dart`。新增测试与对应功能放在同一测试目录。每个检查点执行 `flutter analyze`、`flutter test` 和 `flutter build macos --debug`，对照迁移前已有失败，检查无新增问题。通过后再继续。其他开发平台替换为实际目标构建命令。

## 阶段 1 · 建立基线，接入依赖

| 完成 | 任务及依赖 | 主要文件 | 验收与验证 |
| --- | --- | --- | --- |
| [ ] 01 | 记录旧行为 · M · 无 | `test/features/runs/run_view_model_test.dart`、新增事件夹具与 `test/ui/workspace_rebuild_test.dart` | 用假 Repository 记录事件、订阅数与命令。覆盖已连接启动、重连、交错会话、重放与删除。按方案记录现有构建次数和 profile 数据，先不要求旧实现达到优化目标 |
| [x] 02 | 根作用域与启动注入 · M · 01 | `pubspec.yaml`、`pubspec.lock`、`lib/main.dart`、新增 `lib/app/app_providers.dart`、测试辅助入口 | 运行 `flutter pub get`。保留配对恢复先于连接的顺序，启动与 Provider 使用同一实例。根组件重建不重复连接。测试可用假依赖替换真实连接 |
| [x] 03 | 连接状态与显示 · M · 02 | `lib/app/connection_provider.dart`、`ui/widgets/connection_status_label.dart`、`ui/widgets/top_header.dart`、新增连接组件测试 | 测试首次已连接、断开、切换地址再连接。两处显示一致，Widget 不再直接取客户端。运行 `agent_client_connect` 和新增测试 |

- [x] **02 的测试接线**　在 03 之前，为直接挂载 MyApp 或 ZoraAppShell 的 `default_theme`、`compact_chrome`、`right_sidebar`、`skills_workspace` 接入共享测试包装器。每个测试创建独立 ProviderScope，覆盖启动依赖，避免调用真实 main。后续每次切换子组件时同步更新直接构建该组件的测试。
- [ ] **检查点 A**　冷启动、重建根组件、关闭再打开设置，确认初始连接只发起一次。记录基线失败和测量环境。

| 完成 | 任务及依赖 | 主要文件 | 验收与验证 |
| --- | --- | --- | --- |
| [x] 04 | 注入 Runs 与审批依赖 · M · 03 | `features/runs/run_repository.dart`、`run_view_model.dart`、`ui/app_shell.dart`、Runs Provider 与测试 | Shell 将注入的 Repository 交给旧 VM，调试快照通过 Repository 读连接。审批继续走一个命令入口。运行 `run_repository`、`run_view_model`、`approvals_panel` |
| [x] 05 | 注入设置与设备依赖 · M · 03 | `features/settings/settings_repository.dart`、`settings_view_model.dart`、`features/devices/devices_repository.dart`、`devices_view_model.dart`、依赖声明 | 把连接判断、配对状态与地址切换移到可替换的 Repository 边界。用假依赖验证重连及配对，不触发真实连接。运行 `settings_repository`、`settings_view_model`、`devices_view_model` |
| [x] 06 | 注入 Skills，核对插件入口 · M · 03 | `features/skills/skills_repository.dart`、`features/translation/translation_page.dart`、依赖声明及测试 | Skills 支持注入。翻译入口沿用可替换的 Repository 工厂并接入相同客户端，保留插件独立释放逻辑。运行 `skills_repository`、`plugin_bridge`，核对请求超时后取消监听 |

- [ ] **检查点 B**　分别覆盖各 Repository，验证旧 VM 的订阅与释放次数不变。05、06 的页面在下一阶段逐个接线，尚未切换的页面仍能独立运行。

## 阶段 2 · 逐个迁移独立功能

| 完成 | 任务及依赖 | 主要文件 | 验收与验证 |
| --- | --- | --- | --- |
| [x] 07 | 统一主题 · M · 02–03 | `main.dart`、`app/theme_controller.dart`、`settings_page.dart`、`top_header.dart`、`test/ui/default_theme_test.dart` | 合并五个主题通知器，沿用原偏好键和首帧恢复顺序。运行 `default_theme`，覆盖首次使用、深色、动态取色、图片失效与清除后重启 |
| [x] 08 | 迁移设置页会话 · M · 05、07 | `settings_view_model.dart`、`settings_page.dart`、`widgets/models_settings_panel.dart`、设置状态及测试 | 保留探测请求关联、参数校验和安全操作。关闭再打开后旧响应不覆盖新表单。运行 `settings_view_model`、`models_settings_panel`、`security_panel`。模型目录暂留兼容读取接口 |
| [x] 09 | 迁移设备面板 · M · 05 | `devices_view_model.dart`、`widgets/devices_panel.dart`、设备 Provider 及测试 | 关闭面板取消页面订阅，配对状态仍能恢复。运行 `devices_view_model`、`devices_panel`，补充配对中关闭、撤销与重新进入场景 |

- [ ] **检查点 C**　从桌面弹窗和紧凑布局进入设置，反复打开关闭。检查无重复监听、销毁后写入或主题闪回。

| 完成 | 任务及依赖 | 主要文件 | 验收与验证 |
| --- | --- | --- | --- |
| [x] 10 | 共享技能目录 · M · 06 | `skills_view_model.dart`、新增 `skills_providers.dart`、`skills_page.dart`、`skills_view_model_test.dart` | 目录承担首次加载、变更刷新和重连，页面保留筛选、选择和详情请求代次。运行 `skills_view_model`、`skills_workspace`，验证迟到详情不会覆盖当前选择 |
| [x] 11 | 接入技能选择器 · M · 10 | `skill_picker.dart`、`skill_details.dart`、`skill_dialogs.dart`、`features/runs/widgets/run_composer.dart`、相关测试 | 移除输入区私建的 summaryOnly VM。只打开选择器不请求无关详情，管理页筛选不影响选择器。运行 `skill_management`、`skills_workspace`、`composer_add_menu` |

- [ ] **检查点 D**　管理页修改技能后，输入区能看到更新。两个入口同时存在时，一次变更只触发一轮目录刷新。确认旧订阅已释放。

## 阶段 3 · 工作区按职责拆分

| 完成 | 任务及依赖 | 主要文件 | 验收与验证 |
| --- | --- | --- | --- |
| [x] 12 | 先验证审批角标 · M · 04、11 | 新增 `features/runs/workspace_providers.dart`、`ui/app_shell.dart`、`ui/compact_chrome.dart`、`workspace_rebuild_test.dart` | 过渡适配器只读取同一个旧 VM。两个布局的角标都移出全量监听的父构建区域。100 条纯文本增量引起角标额外构建 0 次，审批数量变化时正确刷新 |
| [x] 13 | 移交唯一事件入口 · M · 12 | 新增 `features/runs/run_coordinator.dart`、`run_view_model.dart`、`workspace_providers.dart`、根启动节点与测试 | 先复用原处理函数，取消旧 VM 的 start 订阅。测试工作区只有一条 Runs 事件订阅，路由遮挡时仍接收，销毁后归零。重放不触发工作区刷新 |
| [x] 14 | 统一模型目录 · M · 08、13 | 新增 `model_catalog.dart`、`run_coordinator.dart`、`run_view_model.dart`、`settings_view_model.dart`、目录测试 | 目录只处理一份模型响应，重连仅请求一次。显式刷新及模型管理操作仍生效。运行 `run_model_picker`、`models_settings_panel`，验证聊天与生图分类、草稿及已有会话的模型选择 |

- [ ] **检查点 E**　设置打开时模拟断开再连接，核对会话、审批、模型各刷新一次。确认角标优化在两种布局均有效，旧时间线仍可发送和重试。

| 完成 | 任务及依赖 | 主要文件 | 验收与验证 |
| --- | --- | --- | --- |
| [x] 15 | 移交工作区状态与选择 · M · 13–14 | 新增 `workspace_controller.dart`、`workspace_providers.dart`、`run_coordinator.dart`、`run_view_model.dart`、工作区测试 | 列表、审批、选择各有唯一数据源，旧接口只转发。测试自动选中、手动返回首页、状态和模型补丁、删除当前会话、历史清理及重放忽略 |
| [x] 16 | 切换列表与审批面板 · M · 15 | `app_shell.dart`、`compact_chrome.dart`、`approvals_sheet.dart`、`run_list_sidebar.dart`、构建计数测试 | 审批面板读列表，角标读长度。同数量替换时只改面板内容。运行 `approvals_panel`、`compact_chrome`、`workspace_rebuild`。纯文本增量不触发列表重建 |
| [x] 17 | 切换会话详情和输入区 · M · 14–16 | `run_page.dart`、`run_detail_pane.dart`、`run_composer.dart`、`app_shell.dart`、相关测试 | 详情订阅当前会话摘要，模型选择器只订阅目录和选中值。选中变化仍驱动页面切换。运行 `run_model_picker`、`composer_add_menu`，验证切换会话时异步附件及技能不会发往错误会话 |

- [ ] **检查点 F**　移除 Shell 和紧凑布局中的工作区全量重建路径，保留仍需迁移的时间线监听。复测并填写阶段 3 数据。核对审批点击、选择、删除及输入草稿。

## 阶段 4 · 时间线与收尾

| 完成 | 任务及依赖 | 主要文件 | 验收与验证 |
| --- | --- | --- | --- |
| [x] 18 | 提取按会话存储的时间线 · M · 17 | 新增 `timeline_store.dart`、`run_coordinator.dart`、`run_view_model.dart`、时间线测试 | 保留 EventReducer，按 runId 接收实时与重放事件。验证 A/B 交错、无可见页面时继续累积、重复 ID、强制重放、删除和通知合并。运行 `event_reducer`、`run_view_model` |
| [x] 19 | 移交发送与重试命令 · M · 18 | 新增 `run_actions.dart`、`timeline_store.dart`、`run_view_model.dart`、`turn_retry_test.dart`、命令测试 | 保持本地气泡与真实消息替换的时机。验证失败、快速双击、待审批重试、技能和附件参数。运行 `turn_retry` 与命令记录对照，确保一次用户操作只发送一次 |

- [ ] **检查点 G**　用 01 的夹具比较各会话事件顺序、最终文本、待审批、终态及命令记录。出现差异时先修复，再切换 UI。

| 完成 | 任务及依赖 | 主要文件 | 验收与验证 |
| --- | --- | --- | --- |
| [x] 20 | 切换单会话订阅 · M · 18–19 | 新增 `timeline_providers.dart`、`run_timeline.dart`、`run_detail_pane.dart`、`run_timeline_scroll_test.dart`、构建计数测试 | family 仅读取指定快照。A 输出不重建 B，切回 A 数据完整，重新进入不重复 replay。运行 `run_timeline_scroll`、`agui_stream_widgets`、`timeline_builder` |
| [x] 21 | 迁移侧栏与调试视图 · M · 20 | `app_shell.dart`、`session_debug_sheet.dart`、新增调试快照映射、`run_view_model.dart`、侧栏测试 | 分离选中变化与当前时间线监听。只有新的实时生图请求能触发侧栏自动切换，历史重放不抢焦点。运行 `right_sidebar`、`sidebar_media`、`trace_builder`，核对调试快照 |
| [x] 22 | 清理过渡接口并复测 · M · 21 | `run_view_model.dart`、`workspace_providers.dart`、`lib/README.md`、`docs/flutter-architecture-rules.md`、`.agents/AGENTS.md` | 搜索并清理旧构造参数、临时监听和 legacy 引用。按调用点分批迁移剩余测试后再删旧类。更新 ViewModel 与订阅规范，保留局部 setState 及侧栏控制器。完成阶段 4 测量 |

- [ ] **检查点 H**　完整测试和目标构建通过。桌面与紧凑布局分别走通发消息、流式输出中切换会话、审批、断线恢复、重试、删除和重新进入。核对测量记录，逐项说明任何残余差异。
