// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appLanguage => '语言';

  @override
  String get appFollowSystem => '跟随系统';

  @override
  String get appChinese => '简体中文';

  @override
  String get appEnglish => 'English';

  @override
  String get appAssistant => '助手';

  @override
  String get appThreads => '会话';

  @override
  String get appApprovals => '审批';

  @override
  String get appSkills => '技能';

  @override
  String get appSettings => '设置';

  @override
  String get appSuccess => '成功';

  @override
  String get appError => '错误';

  @override
  String get appLoading => '进行中';

  @override
  String get appWelcomeTitle => '要在 Zora Node 中构建或运行什么？';

  @override
  String get appWelcomeHint =>
      '向 Zora 本地智能体询问任何事。输入以执行清理、加载本地 LLM 容器、或者编排本地事件。';

  @override
  String get appCleanupTitle => '🧹 磁盘清理建议';

  @override
  String get appCleanupPrompt => '帮我检查本地 CPU 负载并做一次垃圾清理';

  @override
  String get appModelTitle => '🤖 连接本地 AI 模型';

  @override
  String get appModelPrompt => '启动本地 Ollama 终端并挂载 Llama 模型';

  @override
  String get appTranslate => '翻译';

  @override
  String get appNewChat => '新对话';

  @override
  String get appRetry => '重试';

  @override
  String get appConnected => '已连接';

  @override
  String get appConnecting => '连接中';

  @override
  String get appDisconnected => '未连接';

  @override
  String get appReconnect => '重新连接';

  @override
  String get appDeletedDuringSend => '发送期间会话已删除。若要继续，请在新会话中重新发送。';

  @override
  String get appTrace => '链路追踪';

  @override
  String get appMedia => '媒体与附件面板';

  @override
  String get appChatAssistant => 'AI 对话助手';

  @override
  String get appProperties => '属性编辑';

  @override
  String get appPluginPanel => '插件面板';

  @override
  String get appCollapse => '收起侧栏';

  @override
  String get appExpand => '展开侧栏';

  @override
  String get appSwitchPanel => '切换侧栏面板';

  @override
  String get appResizeSidebarTooltip => '拖拽调整宽度 · 双击恢复默认';

  @override
  String get appResizeLeftSidebar => '调整左侧边栏宽度';

  @override
  String get appResizeRightSidebar => '调整右侧边栏宽度';

  @override
  String get appSend => '发送';

  @override
  String get appRemove => '移除';

  @override
  String get appHome => '智能助手';

  @override
  String get appManageSkills => '技能管理';

  @override
  String get appSystemSettings => '系统设置';

  @override
  String get appDebug => '会话调试';

  @override
  String get appTheme => '切换主题';

  @override
  String get appVoiceExample => '让 Zora 在网上搜索“智能体技能”';

  @override
  String get appListening => '正在聆听…';

  @override
  String get appTapToSpeak => '轻点麦克风说话';

  @override
  String get appSpeak => '请清晰地说出指令';

  @override
  String get appTypeInstead => '也可以在下方输入指令';

  @override
  String get appCommandHint => '向 Zora 发出指令…';

  @override
  String approvalPendingBadge(int count) {
    return '$count 个审批挂起';
  }

  @override
  String approvalPendingTitle(int count) {
    return '待审批 ($count)';
  }

  @override
  String get approvalClosePanel => '关闭';

  @override
  String get approvalEmptyPanel => '当前没有待处理审批';

  @override
  String get approvalActionRequired => '需要审批的操作';

  @override
  String get approvalViewChat => '查看会话';

  @override
  String get approvalRejectAction => '拒绝';

  @override
  String get approvalApproveAction => '批准';

  @override
  String get devicePanelTitle => '本机与已配对的控制端';

  @override
  String get devicePanelIntro =>
      '在手机上扫描桌面端的二维码或输入 6 位配对码。配对后，桌面端会执行手机发出的指令，并将审批请求发回手机。';

  @override
  String get devicePairedList => '已配对设备';

  @override
  String get deviceEmptyList => '还没有配对的控制端。';

  @override
  String get deviceLocalNode => '本机';

  @override
  String get devicePairTitle => '将手机与本机配对';

  @override
  String get deviceGenerateCode => '生成配对码';

  @override
  String get deviceRefreshCode => '刷新配对码';

  @override
  String get deviceCodeExpiry => '请在 5 分钟内打开手机上的“设置 → 设备”，输入此配对码。';

  @override
  String get deviceCodeCopied => '已复制配对码';

  @override
  String get deviceCopyCode => '复制';

  @override
  String get devicePairedNode => '已与桌面端配对';

  @override
  String get deviceEnterCode => '输入桌面显示的 6 位配对码';

  @override
  String get devicePairAction => '配对';

  @override
  String get deviceUnpairAction => '解除配对';

  @override
  String get deviceOnlineLabel => '在线';

  @override
  String get deviceOfflineLabel => '离线';

  @override
  String get deviceRevoke => '撤销配对';

  @override
  String get deviceCodeNotSent => '配对码未发送，请确认连接后重试。';

  @override
  String get deviceCodeError => '无法发送配对码，请重试。';

  @override
  String get deviceClearError => '无法清除本机配对信息。';

  @override
  String get devicePairError => '配对失败';

  @override
  String get deviceOperationError => '设备操作失败';

  @override
  String get deviceSaveError => '无法保存本机配对信息。';

  @override
  String get securityPanelTitle => '安全';

  @override
  String get securityIntro => '暂停全部自动化、导出审计日志。远程命令使用签名密文信封，中继看不到正文。';

  @override
  String get securityKillSwitch => '全局紧急停止开关';

  @override
  String get securityPaused => '已暂停全部工具与桌面自动化。对话仍可进行。';

  @override
  String get securityPauseHint => '开启后立即中止进行中的工具调用，并拒绝新的自动化。';

  @override
  String get securityEmergencyStop => '紧急停止';

  @override
  String get securityToolPolicy => '工具策略';

  @override
  String get securityNoAllowlist => '允许列表未启用，除拒绝列表外均可按风险等级执行。';

  @override
  String securityAllowlist(String items) {
    return '允许列表：$items';
  }

  @override
  String get securityEmpty => '（空）';

  @override
  String get securityNoDenylist => '拒绝列表为空。';

  @override
  String securityDenylist(String items) {
    return '拒绝列表：$items';
  }

  @override
  String get securityAuditExport => '审计导出';

  @override
  String get securityAuditHint => '导出前会隐藏令牌、API 密钥和私钥。仅本机管理员可导出。';

  @override
  String get securityExporting => '导出中…';

  @override
  String get securityExportJson => '导出审计 JSON';

  @override
  String get securityDisconnect => '连接已断开，请检查操作结果。';

  @override
  String get securityExportError => '审计导出失败';

  @override
  String get securityOperationError => '安全操作失败';

  @override
  String get securityStatusMissing => '未收到安全状态，请重新检查。';

  @override
  String get securityExportTimeout => '审计导出超时。';

  @override
  String get settingsConnectNode => '请先连接到桌面端。';

  @override
  String get settingsExportDialog => '导出审计日志';

  @override
  String get settingsExportSuccess => '已导出审计日志';

  @override
  String settingsExportError(String error) {
    return '导出失败：$error';
  }

  @override
  String get settingsUrlError => '无法应用连接地址，请重试';

  @override
  String get settingsGeneralTab => '常规';

  @override
  String get settingsDevicesTab => '设备';

  @override
  String get settingsModelsTab => '模型';

  @override
  String get settingsNavigationLabel => '设置目录';

  @override
  String get settingsGeneralNav => '常规设置';

  @override
  String get settingsDevicesNav => '设备管理';

  @override
  String get settingsModelsNav => '模型大脑';

  @override
  String get settingsSecurityNav => '安全与隐私';

  @override
  String get settingsPrivacyTitle => '隐私路由策略';

  @override
  String get settingsPrivacyHint => '敏感上下文自动优先使用本地模型';

  @override
  String get settingsGeneralTitle => '通用常规设置';

  @override
  String get settingsGeneralHint => '设置本机 Zora 的连接地址和界面外观。';

  @override
  String get settingsAgentUrl => '智能体服务地址';

  @override
  String get settingsAgentUrlHelp =>
      '桌面端默认使用 ws://127.0.0.1:8080，Android 模拟器使用 ws://10.0.2.2:8080。真机请填写桌面端的局域网地址。';

  @override
  String get settingsReconnect => '应用并重连';

  @override
  String get settingsDynamicColors => '启用 Material You 动态配色';

  @override
  String get settingsDynamicColorsHint =>
      '开启后使用系统或本地图片的配色。关闭后，浅色模式使用默认的鼠尾草绿，深色模式使用默认深色配色。';

  @override
  String get settingsDynamicTheme => 'Material You 动态主题取色';

  @override
  String get settingsDynamicImageHint =>
      '上传本地图片，系统会自动分析并提取其中的颜色，调和生成专属于您的 Zora 主题强调色。';

  @override
  String settingsSelectedImage(String filename) {
    return '已选图片: $filename';
  }

  @override
  String get settingsNoImage => '尚未选择图片（使用系统或默认主题）';

  @override
  String get settingsClearImage => '清除';

  @override
  String get settingsThemeUpdated => '已根据图片更新主题配色';

  @override
  String get settingsThemeError => '无法从该图片提取配色，请换一张试试';

  @override
  String settingsImageSelectionFailed(String error) {
    return '选择图片失败: $error';
  }

  @override
  String get settingsSelectImage => '选择图片';

  @override
  String get settingsModelCatalogError => '模型目录格式错误。';

  @override
  String get settingsModelUpdateError => '无法更新模型目录。';

  @override
  String get settingsModelTimeout => '未收到模型操作结果，请检查连接。';

  @override
  String get settingsProbeExpired => '上次测试结果已失效，请重新测试连通性。';

  @override
  String get settingsModelSaveFailed => '保存失败';

  @override
  String get settingsProbeFailed => '测试失败';

  @override
  String get settingsProbeThinkingIgnored => '关闭思考后模型仍返回推理，当前接口可能忽略了开关。';

  @override
  String get settingsProbeNoReasoning => '开启思考时未观察到推理，暂时无法验证开关。';

  @override
  String get settingsProbeThinkingVerified => '已验证此接口可以关闭思考。';

  @override
  String get settingsProbeThinkingUnknown => '当前接口未能验证思考开关。';

  @override
  String get settingsProbePassed => '测试通过';

  @override
  String get settingsProbeRunning => '测试中…';

  @override
  String get settingsParameterChoice => '请从列表中选择';

  @override
  String get settingsParameterInteger => '请输入范围内的整数';

  @override
  String get settingsParameterFormat => '格式不正确';

  @override
  String get settingsParamAuto => '自动';

  @override
  String get settingsParamOn => '开启';

  @override
  String get settingsParamOff => '关闭';

  @override
  String get settingsParamLow => '低';

  @override
  String get settingsParamMedium => '中';

  @override
  String get settingsParamHigh => '高';

  @override
  String get settingsParamMax => '最高';

  @override
  String get settingsModelParameters => '模型参数';

  @override
  String get settingsModelGlm => '智谱 GLM';

  @override
  String get settingsModelQwen => '通义千问';

  @override
  String get settingsModelCogView => '智谱 CogView';

  @override
  String get settingsModelSeedream => '火山引擎 · 豆包 Seedream';

  @override
  String get settingsModelSiliconFlow => '硅基流动 SiliconFlow';

  @override
  String get settingsModelWan => '通义万相 (阿里云百炼)';

  @override
  String get settingsModelCustom => 'OpenAI 兼容 (自定义)';

  @override
  String get settingsModelSandbox => '本地沙箱';

  @override
  String get settingsModelWanLabel => '通义万相';

  @override
  String get settingsModelCompatible => 'OpenAI 兼容';

  @override
  String get settingsModelSiliconLabel => '硅基流动';

  @override
  String get settingsModelVolcengine => '火山引擎';

  @override
  String get settingsModelLocal => 'localhost (离线可用)';

  @override
  String get settingsModelRequired => '请填写名称、接口地址与模型 ID。';

  @override
  String get settingsModelKeyRequired => '请填写 API 密钥。';

  @override
  String get settingsModelFieldsRequired => '请填写所有必要字段。';

  @override
  String get settingsTestBeforeSave => '请先点击「测试」并通过后再保存。';

  @override
  String get settingsTestBeforeAdd => '请先点击「测试」并通过后再添加。';

  @override
  String settingsAddingModel(String name) {
    return '正在添加模型 \"$name\"...';
  }

  @override
  String settingsSavingModel(String name) {
    return '正在保存模型 \"$name\"...';
  }

  @override
  String get settingsModelAdd => '+ 接入新模型';

  @override
  String get settingsModelTitle => '智能体规划器模型';

  @override
  String get settingsModelIntro => '选择当前默认启用的推理模型，或管理本地与云端服务接入。';

  @override
  String settingsModelChatCount(int count) {
    return '对话模型 ($count)';
  }

  @override
  String settingsModelImageCount(int count) {
    return '图片生成 ($count)';
  }

  @override
  String get settingsImagePreferred => '文生图任务将优先使用此模型';

  @override
  String get settingsChatPreferred => '所有新对话将优先使用此模型';

  @override
  String get settingsActiveDefault => '当前默认启用';

  @override
  String get settingsNoImageModel => '尚未配置图片生成模型。请在下方添加 OpenAI 图片生成模型或兼容服务。';

  @override
  String get settingsNoChatModel => '暂未启用默认对话模型，可在备选列表中启用或新增模型。';

  @override
  String get settingsConfigureModel => '去配置';

  @override
  String settingsOtherModels(int count) {
    return '备选接入模型 ($count)';
  }

  @override
  String get settingsActivateHint => '点击「启用」即可切换为主力模型';

  @override
  String get settingsNoOtherModels => '暂无其他备选模型，可在下方继续接入新端点。';

  @override
  String get settingsEmptyModels => '当前列表为空，请在下方注册新模型。';

  @override
  String get settingsEditModel => '编辑模型配置';

  @override
  String get settingsRegisterModel => '注册新模型';

  @override
  String get settingsCancelEdit => '取消编辑';

  @override
  String get settingsKeychainHint => '密钥将加密存储于本机钥匙串';

  @override
  String get settingsModelPurpose => '模型用途';

  @override
  String get settingsChatPurpose => '对话';

  @override
  String get settingsImagePurpose => '图片生成';

  @override
  String get settingsBaseUrl => '接口地址';

  @override
  String get settingsModelId => '模型标识';

  @override
  String get settingsApiKey => 'API 密钥';

  @override
  String get settingsKeepKey => '留空保持原密钥';

  @override
  String get settingsCustomProvider => '自定义服务商名称';

  @override
  String get settingsCustomExample => '例如：我的自定义模型';

  @override
  String get settingsImageTest => '测试时生成一张样例图验证（可能产生生图计费，默认仅检查鉴权）';

  @override
  String get settingsTestConnection => '测试连通性';

  @override
  String get settingsSaveChanges => '保存修改';

  @override
  String get settingsSaveAndAdd => '保存并接入';

  @override
  String get settingsUnnamedModel => '未命名';

  @override
  String get settingsInUse => '使用中';

  @override
  String get settingsEditConfig => '编辑配置';

  @override
  String get settingsRemoveModel => '删除';

  @override
  String get settingsActivateModel => '启用';

  @override
  String get settingsEditAction => '编辑';

  @override
  String get settingsProviderLabel => '模型服务商';

  @override
  String get settingsSelectProvider => '选择服务商';

  @override
  String get settingsParamCount => '生成数量';

  @override
  String get settingsParamSize => '图片尺寸';

  @override
  String get settingsParamAspect => '画面比例';

  @override
  String get settingsParamThinking => '思考模式';

  @override
  String get settingsParamEffort => '思考强度';

  @override
  String get settingsParamToolCalling => '工具调用协议';

  @override
  String get settingsParamToolCallingHint =>
      '默认通过提示词（prompt）描述工具。仅当端点支持原生工具调用时选择 native。';

  @override
  String get settingsParamQuality => '生成质量';

  @override
  String get settingsParamSizeHint => '宽x高，例如 1024x1024';

  @override
  String get settingsParamEffortHint => '仅在开启思考时生效';

  @override
  String get skillPickerTitle => '本条消息使用的技能';

  @override
  String get skillSearchHint => '搜索名称或描述';

  @override
  String get skillAutoMatch => '自动匹配';

  @override
  String get skillNoneForMessage => '本次不用技能';

  @override
  String get skillDisabled => '已停用';

  @override
  String get skillBuiltIn => '内置';

  @override
  String get skillMigrate => '待迁移';

  @override
  String get skillImported => '本地导入';

  @override
  String get skillPermissionDelete => '删除需审批';

  @override
  String get skillPermissionNone => '无需敏感权限';

  @override
  String get skillPermissionReadOnly => '只读分析';

  @override
  String get skillPermissionRisk => '高风险需审批';

  @override
  String get skillPermissionTools => '含工具或权限声明';

  @override
  String get skillDisconnected => '连接已断开';

  @override
  String get skillRetryOperation => '技能操作失败，请重试';

  @override
  String get skillReadFailed => '无法读取该技能';

  @override
  String get skillDismiss => '关闭提示';

  @override
  String get skillDesktopOnly => '请在运行 Zora 的桌面端管理技能。';

  @override
  String get skillRetryDetail => '重试加载详情';

  @override
  String get skillVersions => '版本记录';

  @override
  String get skillVersionCurrent => '当前';

  @override
  String get skillRollback => '回滚';

  @override
  String get skillUninstallAction => '卸载技能';

  @override
  String get skillToolsPermissions => '工具与权限';

  @override
  String get skillRecent => '最近使用';

  @override
  String get skillManual => '手动';

  @override
  String get skillAutomatic => '自动';

  @override
  String get skillAutoHint => '开启后，模型会根据请求和技能描述选择技能。';

  @override
  String get skillRemoved => '该技能已移除';

  @override
  String skillSourceCaption(String source, String selection) {
    return '$source技能 · $selection';
  }

  @override
  String get skillAutoEnabled => '已开启自动匹配';

  @override
  String get skillManualOnly => '仅手动选择';

  @override
  String get skillToggle => '启用或停用技能';

  @override
  String get skillDetailsLabel => '技能详情';

  @override
  String get skillCloseDetails => '关闭详情';

  @override
  String get skillClose => '关闭';

  @override
  String get skillUseChat => '在对话中使用';

  @override
  String get skillCopyInstructions => '复制指令';

  @override
  String get skillCopied => '已复制';

  @override
  String get skillCopyError => '复制失败';

  @override
  String get skillChooseFolder => '选择包含 SKILL.md 的文件夹';

  @override
  String get skillPickerUnavailable => '无法打开文件选择器';

  @override
  String get skillAlreadyInstalled => '当前版本已安装';

  @override
  String get skillConfirmImport => '确认导入';

  @override
  String get skillConfirmUpdate => '确认更新';

  @override
  String skillSourcePath(String path) {
    return '来源  $path';
  }

  @override
  String skillIncludedFiles(String files) {
    return '包含文件  $files';
  }

  @override
  String skillBlockers(String items) {
    return '需要适配  $items';
  }

  @override
  String skillPreviousVersion(String version) {
    return '原版本  $version';
  }

  @override
  String get skillShowPrevious => '查看旧版指令';

  @override
  String get skillReviewNotice => '请核对指令和权限。安装不会运行脚本，启用也不会跳过工具审批。';

  @override
  String get skillCancel => '取消';

  @override
  String get skillInstallOnly => '仅安装';

  @override
  String get skillUpdateDisable => '更新并停用';

  @override
  String get skillInstallEnable => '安装并启用';

  @override
  String get skillUpdateEnable => '更新并启用';

  @override
  String skillTriggers(String triggers) {
    return '触发词  $triggers';
  }

  @override
  String skillTools(String tools) {
    return '工具  $tools';
  }

  @override
  String get skillNoTools => '无';

  @override
  String get skillUninstall => '卸载';

  @override
  String skillChangeQuestion(String action, String name) {
    return '$action「$name」？';
  }

  @override
  String get skillUninstallWarning => '将停止使用该技能的任务并撤销待审批操作。原始文件、历史记录及用户产物会保留。';

  @override
  String skillRollbackWarning(String version) {
    return '恢复到 $version，新任务将使用以下工具和权限。';
  }

  @override
  String get skillConnectionChanged => '连接已切换，请重新打开技能管理';

  @override
  String get skillPreviewTriggers => '预览触发词';

  @override
  String get skillPreviewIntro => '仅在本地查找触发词。对话中的技能由模型根据语义选择。';

  @override
  String get skillPreviewHint => '输入示例消息，不会执行任务';

  @override
  String get skillTryAgain => '请重试';

  @override
  String get skillNoTriggers => '未找到可用的触发词';

  @override
  String get skillTest => '测试';

  @override
  String skillEnableName(String name) {
    return '启用 $name';
  }

  @override
  String get skillEnabled => '已启用';

  @override
  String get skillDetailsButton => '详情';

  @override
  String get skillIssue => '技能异常';

  @override
  String get skillNotConnected => '尚未连接到智能体服务，请重试。';

  @override
  String get skillTimeout => '请求超时，请刷新确认';

  @override
  String get skillFailed => '操作失败';

  @override
  String get skillLoading => '正在加载技能…';

  @override
  String get skillNoneInstalled => '暂无已安装技能';

  @override
  String get skillNoResults => '没有符合条件的技能';

  @override
  String get skillPageTitle => '本地智能体技能';

  @override
  String get skillPageHint => '开启或停用已安装技能，控制对话中的自动调用能力';

  @override
  String get skillImportAction => '导入技能';

  @override
  String get skillBackHome => '返回主页';

  @override
  String get skillMenuTooltip => '筛选与更多操作';

  @override
  String get skillRefresh => '刷新技能';

  @override
  String get skillFilterAll => '全部';

  @override
  String get skillFilterEnabled => '启用';

  @override
  String get skillFilterDisabled => '停用';

  @override
  String get skillFilterIssue => '异常';

  @override
  String get skillFilterImported => '导入';

  @override
  String get skillOnlyManual => '仅手动';

  @override
  String get translationNotice => '原文将发送至当前聊天模型，关闭后不保存';

  @override
  String get translationLoadError => '无法加载内置翻译插件';

  @override
  String get translationSource => '原文';

  @override
  String get translationDetect => '自动识别语言';

  @override
  String get translationInputHint => '输入或粘贴要翻译的文字';

  @override
  String get translationClear => '清空';

  @override
  String get translationResult => '译文';

  @override
  String get translationLanguage => '目标语言';

  @override
  String get translationChinese => '中文';

  @override
  String get translationEnglish => '英语';

  @override
  String get translationJapanese => '日语';

  @override
  String get translationKorean => '韩语';

  @override
  String get translationFrench => '法语';

  @override
  String get translationGerman => '德语';

  @override
  String get translationSpanish => '西班牙语';

  @override
  String get translationOutputHint => '译文会显示在这里';

  @override
  String get translationModel => 'Zora · 当前聊天模型';

  @override
  String get translationCopy => '复制译文';

  @override
  String get translationConnecting => '正在连接插件…';

  @override
  String get translationNoModel => '请在系统设置中启用真实的聊天模型后重试。';

  @override
  String get translationDisconnected => '未连接本机 Zora，请检查连接后重试。';

  @override
  String get translationDenied => '无法验证本机插件权限，请重启或更新 Zora。';

  @override
  String get translationPrivacy => '隐私设置不允许调用当前模型。';

  @override
  String get translationPaused => 'Zora 已暂停执行，请在安全面板恢复。';

  @override
  String get translationInvalid => '请检查原文长度和目标语言。';

  @override
  String get translationQuota => '请求过于频繁，请稍后重试。';

  @override
  String get translationInterrupted => '译文传输中断，请重试。';

  @override
  String get translationTimeout => '请求超时，请检查本机智能体版本和模型连接。';

  @override
  String get translationStop => '停止';

  @override
  String get translationError => '翻译失败，请检查模型配置后重试。';

  @override
  String get translationShortcut => '⌘ / Ctrl + Enter 翻译';

  @override
  String get translationCopied => '已复制译文';

  @override
  String get translationSelected => '已选中译文，请使用系统复制快捷键。';

  @override
  String get translationStopError => '停止失败，请重试。';

  @override
  String get translationBusy => '正在翻译…';

  @override
  String get translationDone => '翻译完成';

  @override
  String get translationStopped => '已停止，已保留收到的译文。';

  @override
  String get runMessageCopied => '消息已复制';

  @override
  String get runCopyFailed => '复制失败，请重试';

  @override
  String get runRemoteCommand => '远程加密指令';

  @override
  String get runCopyMessage => '复制消息';

  @override
  String get runStreaming => '流式输出中';

  @override
  String get runReasoningStream => '深度思考流';

  @override
  String get runReasoned => '已深度思考';

  @override
  String get runEncryptionVerified => '加密校验通过';

  @override
  String get runRouting => '路由判定';

  @override
  String get runGenerateImageTitle => '图片生成';

  @override
  String get runBlocked => '已被策略拦截';

  @override
  String get runExecutionFailed => '执行失败';

  @override
  String get runExecuting => '执行中';

  @override
  String get runExecutionSuccess => '✓ 执行成功';

  @override
  String get runExecutingProgress => '执行中…';

  @override
  String get runToolResultPreview => '工具结果预览';

  @override
  String get runStateDelta => '状态增量更新';

  @override
  String get runRecoverableError => '可恢复错误';

  @override
  String get runPausedContext => '流式生成已暂停 · 已保留当前上下文';

  @override
  String get runContinueGenerating => '继续生成';

  @override
  String get runCompleted => '已完成';

  @override
  String get runCopy => '复制';

  @override
  String get runAwaitInput => '已通过白名单校验，等待交互输入';

  @override
  String get runUploadImage => '上传图片';

  @override
  String get runAttachFile => '添加文件附件';

  @override
  String get runExitDirectImage => '退出生图直连';

  @override
  String get runGenerateImage => '生成图片';

  @override
  String get runCloseAddMenu => '关闭添加菜单';

  @override
  String get runAddMedia => '添加附件或图片';

  @override
  String get runReading => '读取中';

  @override
  String get runReady => '已就绪';

  @override
  String get runRemoveAttachment => '移除附件';

  @override
  String get runReadingImage => '读取图片中';

  @override
  String get runRetryUpload => '重试上传';

  @override
  String get runCancelUpload => '取消上传';

  @override
  String get runMessageHint => '补充说明或继续提问，支持粘贴截图或换行输入多行指令…';

  @override
  String get runReturnToAttach => '返回对话后可添加文件';

  @override
  String get runDropFiles => '松开以添加到输入框';

  @override
  String get runPickOrDrop => '点击或拖拽文件到此上传';

  @override
  String get runSupportedFormats => '支持 PNG / JPG / WebP / MD / CSV';

  @override
  String get runFilePickerFailed => '无法选择文件，请检查访问权限';

  @override
  String get runPasteFailed => '无法粘贴，请重试';

  @override
  String get runReferenceFormats => '参考图仅支持 PNG、JPEG 和 WebP，请移除其他附件';

  @override
  String get runReferenceLimits => '最多使用 4 张参考图，每张不超过 10 MB';

  @override
  String get runImagePromptRequired => '请输入生图提示词';

  @override
  String get runViewUploads => '请查看我上传的图片。';

  @override
  String get runProcessUploads => '我上传了文件，请帮我处理。';

  @override
  String get runSkillChanged => '技能不可用或输入已更改，请检查后重试';

  @override
  String get runSelectSkill => '选择技能';

  @override
  String get runDirectImage => '生图直连';

  @override
  String get runSendShortcut => 'Enter 发送 · Shift+Enter 换行';

  @override
  String get runStop => '停止';

  @override
  String get runChatNotReady => '会话尚未就绪';

  @override
  String get runWaitForUploads => '请等待读取完成，或重试、移除失败的附件';

  @override
  String get runUnnamedModel => '未命名模型';

  @override
  String get runSwitchModel => '切换此会话的模型';

  @override
  String get runSelectModel => '选择模型';

  @override
  String get runDefault => '默认';

  @override
  String get runSending => '正在发送';

  @override
  String get runReceived => '已接收';

  @override
  String get runAwaitingConfirmation => '等待确认';

  @override
  String get runSendFailed => '发送失败';

  @override
  String get runRequestRejected => '请求被拒绝';

  @override
  String get runAguiStreaming => 'AG-UI 流式输出中';

  @override
  String get runPaused => '已暂停';

  @override
  String get runFailed => '运行失败';

  @override
  String get runCancelled => '已取消';

  @override
  String get runConversation => '会话';

  @override
  String get runDetails => '会话详情';

  @override
  String get runResume => '继续';

  @override
  String get runPause => '暂停';

  @override
  String get runBackToDashboard => '返回主控台';

  @override
  String get runZoom => '放大预览';

  @override
  String get runSaveOriginal => '保存原图';

  @override
  String get runCopyImage => '复制图片';

  @override
  String get runRevealFolder => '打开所在目录';

  @override
  String get runScreenCaptured => '桌面截图已捕获';

  @override
  String get runGeneratingImage => '正在生成图片';

  @override
  String get runWaitingForImage => '等待生成图片';

  @override
  String get runGeneratingImageProgress => '正在生成图片…';

  @override
  String get runOpenFolder => '打开目录';

  @override
  String get runClosePreview => '关闭预览';

  @override
  String get runImageMissing => '图片文件不存在或已移动';

  @override
  String get runImageCopied => '已复制图片到剪贴板';

  @override
  String get runOriginalMissing => '无法读取原图，请检查文件是否已移动';

  @override
  String get runCopyImageFailed => '复制图片失败';

  @override
  String get runImageSaved => '图片已保存';

  @override
  String get runSaveFailed => '保存失败，请检查目标目录的权限';

  @override
  String get runPasteMedia => '粘贴图片或文件';

  @override
  String get runAttachMethods => '支持拖拽上传、剪贴板粘贴与点击插入';

  @override
  String get runViewLarge => '点击查看大图';

  @override
  String get runEmptyImages => '发送或生成的图片会显示在这里';

  @override
  String get runGenerating => '生成中…';

  @override
  String get runClickInsert => '点击插入';

  @override
  String get runImageUnavailable => '图片不可用';

  @override
  String get runNotLocal => '本地不可用';

  @override
  String get runAttachmentReadFailed => '无法读取附件，请检查文件和访问权限';

  @override
  String get runNoFileSelected => '未选择文件';

  @override
  String get runNoClipboardFiles => '剪贴板里没有可用的图片或文件';

  @override
  String get runFileUnavailable => '无法添加文件，请确认文件存在且可读取';

  @override
  String get runReject => '拒绝';

  @override
  String get runApprove => '批准执行';

  @override
  String get runEarlierMessages => '加载更早的消息';

  @override
  String get runRetrySync => '重试同步';

  @override
  String get runReceivedPending => '已接收，等待执行';

  @override
  String get runReplyInterrupted => '回复已中断';

  @override
  String get runTaskCancelled => '任务已取消';

  @override
  String get runWaitingForEvents => '等待运行事件…';

  @override
  String get runWaitingApproval => '等待审批';

  @override
  String get runProcessRunning => '执行过程…';

  @override
  String get runApprovalNeeded => '需要你的批准';

  @override
  String get runSensitiveRequest => 'Agent 请求执行敏感操作';

  @override
  String get runCopyTrace => '复制完整 Trace JSON';

  @override
  String get runNoTrace => '暂无运行链路数据';

  @override
  String get runTraceHint => '选择或发起一次对话，实时查看路由、模型首字、工具调用耗时与链路瀑布图。';

  @override
  String get runTotalDuration => '总耗时';

  @override
  String get runFirstTokenTime => '首字延迟';

  @override
  String get runModelTools => '模型 / 工具';

  @override
  String get runEventStream => '事件流';

  @override
  String get runRunning => '运行中';

  @override
  String get runCopySpan => '复制节点详情';

  @override
  String get runDebugNoChat => '未选中会话（仍可查看工作区）';

  @override
  String get runFullJson => '完整 JSON';

  @override
  String get runCopyAll => '复制全部';

  @override
  String get runClose => '关闭';

  @override
  String get runEvent => '事件';

  @override
  String get runDebugFocus => '建议关注';

  @override
  String get runDebugChecklist => '连接 · 会话标识与状态 · 事件数量与类型 · 消息 · 显示顺序 · 回放状态';

  @override
  String get runCaptureTime => '采集时间';

  @override
  String get runSelectedChat => '选中会话';

  @override
  String get runNone => '（无）';

  @override
  String get runActiveRun => '活跃 Run';

  @override
  String get runTitle => '标题';

  @override
  String get runRowStatus => 'status（列表行）';

  @override
  String get runEventCount => '事件数';

  @override
  String get runMessageCount => '消息条数';

  @override
  String get runCachedTimelines => '缓存 timeline 的会话';

  @override
  String get runEventHistogram => '事件类型直方图';

  @override
  String get runNoEvents => '无事件';

  @override
  String get runNoSelectedRow => '未选中会话，或列表中找不到该会话';

  @override
  String get runRawThread => 'thread.list 原始行（workspace）';

  @override
  String get runRawThreadHint =>
      '来自 thread.list_response，用于核对侧栏与 timeline 是否脱节。';

  @override
  String get runExecutions => '执行记录';

  @override
  String get runNoChatEvents => '当前会话暂无事件';

  @override
  String get runNoMessages => '无聚合消息（reducer messages map 为空）';

  @override
  String get runNoUiItems => '无 UI 派生项';

  @override
  String get runOverview => '概览';

  @override
  String get runThreadRow => '会话行';

  @override
  String get runMessages => '消息';

  @override
  String get runUiItems => 'UI 项';

  @override
  String get runSearchChats => '搜索会话…';

  @override
  String get runPlugins => '插件';

  @override
  String get runManageSkills => '技能管理';

  @override
  String get runAutomations => '自动化';

  @override
  String get runChatHistory => '会话历史';

  @override
  String get runCoreChats => 'Zora 核心会话';

  @override
  String get runCleanupTasks => '测试与清理任务';

  @override
  String get runSecurityApprovals => '安全隔离审批 (待授权)';

  @override
  String get runOpeningSubscription => '正在启动订阅通道…';

  @override
  String get runUpgradePlus => '💎 升级 Plus';

  @override
  String get runRenameChat => '重命名会话';

  @override
  String get runCancel => '取消';

  @override
  String get runSave => '保存';

  @override
  String get runUnnamedChat => '未命名会话';

  @override
  String get runConfirmDelete => '确认删除会话？';

  @override
  String get runDeleteConfirm => '确认删除';

  @override
  String get runChatActions => '会话操作';

  @override
  String get runSearchHistory => '搜索历史任务…';

  @override
  String get runRecentChats => '近期会话';

  @override
  String get runArchivedChats => '已归档会话';

  @override
  String get runPinChat => '置顶对话';

  @override
  String get runPinned => '置顶';

  @override
  String get runUnpinChat => '取消置顶';

  @override
  String get runRename => '重命名';

  @override
  String get runExportMarkdown => '导出 Markdown';

  @override
  String get runExportUser => '用户';

  @override
  String get runExportEmpty => '会话暂无可导出的文字消息';

  @override
  String get runExportFailed => '未能导出会话，请检查连接和文件权限后重试。';

  @override
  String get runArchiveChat => '归档会话';

  @override
  String get runUnarchiveChat => '取消归档';

  @override
  String get runDeleteConversation => '删除对话';

  @override
  String get galleryIcons => '常用图标';

  @override
  String get galleryIconsHint => '24 × 24 网格，1.8 像素圆角描边';

  @override
  String get runDeleteChat => '删除会话';

  @override
  String get runToolStatusUnavailable => '无法显示工具状态';

  @override
  String get runThinkingStillReceived => '请求关闭思考，仍收到推理';

  @override
  String get runThinkingOff => '请求关闭思考';

  @override
  String get runThinkingOn => '请求开启思考';

  @override
  String get runThinkingAuto => '思考模式自动';

  @override
  String get runImageViaModel => '模型识别意图 · 生图直连';

  @override
  String get runImageExplicit => '生图直连 · 已跳过主模型';

  @override
  String get runManagementViaModel => '模型识别意图 · 自管理技能 · 本地执行';

  @override
  String get runManagementLocal => '本地执行 · 自管理技能 · 未调用模型';

  @override
  String get runHelpViaModel => '模型识别意图 · 本地帮助';

  @override
  String get runHelpLocal => '本地帮助 · 未调用模型';

  @override
  String get runRouteFailed => '模型路由失败 · 请补充指令';

  @override
  String get runConfirmRange => '模型识别意图 · 需要确认范围';

  @override
  String get runCheckedLocally => '本地检查 · 未调用模型';

  @override
  String get runAutoMatch => '自动匹配';

  @override
  String get runModelRoute => '模型路由';

  @override
  String get runChosenSkillUnavailable => '模型选择的技能不可用';

  @override
  String get runSkillUnavailable => '技能不可用';

  @override
  String get runConfirmAction => '模型识别意图 · 需要确认操作';

  @override
  String get runLocalConfirm => '本地检查 · 需要确认操作';

  @override
  String get runMockCommand => '模拟模型 · 显式命令';

  @override
  String get runMockChat => '模拟模型 · 仅对话';

  @override
  String get runRouteFallback => '模型路由失败 · 已回退';

  @override
  String get runInjectionNotice => '检测到可疑提示词注入片段，已按低权限数据隔离处理。';

  @override
  String get runInjectionTitle => '提示词注入风险提示';

  @override
  String get runCloudModel => '云端模型';

  @override
  String get runMultipleSkills => '多个技能匹配，请手动选择';

  @override
  String get runNoImagePreview => '没有收到可预览的图片';

  @override
  String get runApproved => '已批准执行';

  @override
  String get runDenied => '已拒绝执行';

  @override
  String get runExpired => '审批超时失效';

  @override
  String get runApprovalHandled => '审批已处理';

  @override
  String get runTraceRoute => '任务路由';

  @override
  String get runTraceLocal => '本地执行';

  @override
  String get runTraceHybrid => '模型路由 · 本地执行';

  @override
  String get runTraceApproval => '人工审批';

  @override
  String get runTool => '工具';

  @override
  String get runSkill => '技能';

  @override
  String get runRuntimeError => '运行时错误';

  @override
  String get runUnsupported => '当前平台不支持此操作';

  @override
  String get runEmptyMessage => '（空消息）';

  @override
  String get runOneSecondAgo => '1秒前';

  @override
  String get runJustNow => '刚刚';

  @override
  String get runSendError => '未能发送，请检查连接。';

  @override
  String get runNotCreated => '运行未创建，请重新发送。';

  @override
  String get runRejected => '请求已被拒绝。';

  @override
  String get runSyncPending => '尚未确认操作结果，正在同步。';

  @override
  String get runDisconnectedSync => '连接已断开，重连后将同步操作结果。';

  @override
  String get runLocal => '本地';

  @override
  String get runExecutionTurn => '执行轮次';

  @override
  String get runReasoningEncrypted => '推理内容（已加密）';

  @override
  String get runPolicyViolation => '违反策略';

  @override
  String get runInjectionHint => '疑似提示词注入';

  @override
  String get runDebugTerminal => '已结束';

  @override
  String get runDebugApprovals => '待审批';

  @override
  String get runDebugThreads => '工作区会话';

  @override
  String get runSpanDetails => '节点详情';

  @override
  String get runExpiredBadge => '已过期';

  @override
  String get runTimeLabel => '时间';

  @override
  String get runRiskHigh => '高风险';

  @override
  String get runRiskLow => '低风险';

  @override
  String get runRiskMedium => '中风险';

  @override
  String get runRiskCritical => '严重风险';

  @override
  String get runRemoteElevation => '远程提权';

  @override
  String runReasonedTime(Object time) {
    return '已深度思考 ($time)';
  }

  @override
  String runExecutionTime(Object time) {
    return '✓ 执行成功 ($time)';
  }

  @override
  String runFailedTime(Object time) {
    return '运行失败 · $time';
  }

  @override
  String runModelChanged(Object model) {
    return '✦ 此会话已切换模型至 $model';
  }

  @override
  String runA2uiRejected(Object component, Object error) {
    return 'A2UI 校验降级：已拒绝未注册组件 \"$component\" ($error)';
  }

  @override
  String runA2uiComponent(Object component) {
    return 'A2UI 受控组件 · $component';
  }

  @override
  String runReadRetry(Object file) {
    return '$file 读取失败，点击重试';
  }

  @override
  String runPreview(Object name) {
    return '预览 $name';
  }

  @override
  String runZoomImage(Object name) {
    return '放大 $name';
  }

  @override
  String runInsertImage(Object name) {
    return '插入 $name';
  }

  @override
  String runSwitchToModel(Object name) {
    return '切换此会话的模型 · $name';
  }

  @override
  String runChatMedia(Object count) {
    return '本会话媒体 ($count)';
  }

  @override
  String runGeneratePercent(Object percent) {
    return '生成中 $percent%';
  }

  @override
  String runAttachments(Object count) {
    return '会话附件 ($count)';
  }

  @override
  String runStarted(Object time) {
    return '已开始 · $time';
  }

  @override
  String runWaterfall(Object count) {
    return '节点瀑布图 ($count)';
  }

  @override
  String runMemories(Object count) {
    return '记忆命中 $count';
  }

  @override
  String runCompactions(Object count) {
    return '压缩 $count 次';
  }

  @override
  String runCopied(Object label) {
    return '已复制 $label';
  }

  @override
  String runSnapshotFailed(Object error) {
    return '快照失败: $error';
  }

  @override
  String runDebugFailed(Object error) {
    return '打开调试面板失败: $error';
  }

  @override
  String runDeleteWarning(Object title) {
    return '将永久删除「$title」及其全部消息与事件记录。\n此操作不可恢复。';
  }

  @override
  String runInjectionRule(Object rule, Object text) {
    return '命中规则 $rule（\"$text\"），已按非指令数据隔离，未阻断运行。';
  }

  @override
  String runPrivacyBlocked(Object mode) {
    return '隐私边界拦截 ($mode)';
  }

  @override
  String runPrivacyMessage(Object model) {
    return '当前隐私模式禁止向云端模型 $model 外传上下文。';
  }

  @override
  String runSkillActivated(Object name) {
    return '已激活技能 · $name';
  }

  @override
  String runSkillScore(Object score) {
    return '匹配评分 $score%';
  }

  @override
  String runModelSkill(Object skill) {
    return '模型选择技能 · $skill';
  }

  @override
  String runImagesCreated(Object count, Object meta) {
    return '已生成 $count 张图片$meta';
  }

  @override
  String runMatch(Object score) {
    return '匹配 $score%';
  }

  @override
  String runRoutingModel(Object name) {
    return '路由模型 · $name';
  }

  @override
  String runTraceContext(Object used, Object total) {
    return '上下文 $used / $total';
  }

  @override
  String runTraceMemory(Object count) {
    return '已召回记忆 ($count)';
  }

  @override
  String runMinutesAgo(Object count) {
    return '$count分钟前';
  }

  @override
  String runHoursAgo(Object count) {
    return '$count小时前';
  }

  @override
  String runTraceStep(Object name) {
    return '步骤 · $name';
  }

  @override
  String runTraceModel(Object name) {
    return '模型 · $name';
  }

  @override
  String runTraceContextStrategy(Object name) {
    return '上下文 · $name';
  }

  @override
  String runStepNumber(Object step) {
    return '步骤 $step';
  }

  @override
  String runJsonEncodeFailed(Object error) {
    return 'JSON 编码失败：$error';
  }

  @override
  String runToolSteps(int count) {
    return '$count 步工具';
  }

  @override
  String runSteps(int count) {
    return '执行过程 · $count 步';
  }

  @override
  String get deviceControl => '控制端';

  @override
  String get deviceWebControl => '网页控制端';

  @override
  String deviceDesktopControl(String platform) {
    return '$platform 控制端';
  }

  @override
  String get settingsEndpointSaveError => '无法保存智能体服务地址。';

  @override
  String get settingsFileAccessHint => '请检查文件访问权限后重试。';

  @override
  String settingsProbeLatency(String ms) {
    return '测试通过 · $ms 毫秒';
  }

  @override
  String get settingsOpenAiImage => 'OpenAI 图片生成';

  @override
  String get settingsMiniMaxImage => 'MiniMax 图片生成';

  @override
  String get settingsMockImage => '本地模拟图片生成';

  @override
  String settingsOperationErrorCode(String message, String code) {
    return '$message（$code）';
  }

  @override
  String get skillNoDeclaredTriggers => '未声明触发词';

  @override
  String skillHistoryEntry(
    String time,
    String version,
    String selection,
    String status,
  ) {
    return '$time · $version · $selection · $status';
  }

  @override
  String get translationUnregisteredPlugin => '此插件尚未注册。';

  @override
  String get runTraceJson => '追踪记录 JSON';

  @override
  String runTraceSpanId(String id) {
    return '节点：$id';
  }

  @override
  String runTraceParentId(String id) {
    return '父节点：$id';
  }

  @override
  String get runArguments => '调用参数';

  @override
  String runRevision(int revision) {
    return '版本 $revision';
  }

  @override
  String runChangeCount(int count) {
    return '$count 项变更';
  }

  @override
  String runTimeMs(String duration) {
    return '$duration毫秒';
  }

  @override
  String runTimeSeconds(String duration) {
    return '$duration秒';
  }

  @override
  String runTimeMinutes(int minutes, int seconds) {
    return '$minutes分$seconds秒';
  }

  @override
  String runCalendarDate(int month, int day) {
    return '$month月$day日';
  }

  @override
  String runTraceFirstToken(String time) {
    return '首字延迟 · $time';
  }

  @override
  String runTraceTokens(int before, int after) {
    return '词元数：$before → $after';
  }

  @override
  String get runTraceCompact => '上下文压缩';

  @override
  String get runTraceMicro => '轻量压缩';

  @override
  String get runTraceSummary => '滚动摘要';

  @override
  String get runTraceUnchanged => '未压缩';

  @override
  String get runSimpleTask => '简单任务';

  @override
  String get runComplexTask => '复杂任务';

  @override
  String runOtherThinking(String mode) {
    return '思考模式：$mode';
  }

  @override
  String get runLocalOnly => '仅限本机';

  @override
  String get runAllowLan => '允许局域网';

  @override
  String get runAllowCloud => '允许云端';

  @override
  String get runQueue => '排队中';

  @override
  String get runAwaitingInput => '等待输入';

  @override
  String get runYes => '是';

  @override
  String get runNo => '否';

  @override
  String runEventSequence(String sequence) {
    return '事件 $sequence';
  }

  @override
  String get runReplayed => '已回放';

  @override
  String runEventMetadata(String id, String source, String time) {
    return '标识：$id · 来源：$source · 时间：$time';
  }

  @override
  String get runUnknownComponent => '未知组件';

  @override
  String get runComponentBlocked => '不允许使用该组件';

  @override
  String get runAttachmentImage => '图片';

  @override
  String get runAttachmentFile => '文件';

  @override
  String get runStep => '步骤';

  @override
  String get runState => '状态';

  @override
  String get galleryShowcase => 'Zora Sage 基础组件';

  @override
  String get galleryInteraction => '交互样例';

  @override
  String get galleryWidgets => '组件';

  @override
  String get galleryVoice => '语音输入';

  @override
  String get galleryDefault => '默认状态';

  @override
  String get galleryShell => '应用框架';

  @override
  String get galleryResponsive => '响应式框架';

  @override
  String get galleryAdaptive => '自适应布局';

  @override
  String get galleryTitle => '常用基础组件样式  ·  Zora Sage UI Kit';

  @override
  String get galleryReset => '重置交互状态';

  @override
  String get galleryLocal => '本地沙箱';

  @override
  String get galleryAll => '全部事件';

  @override
  String get galleryOverview => '概览';

  @override
  String get galleryPrimary => '主要操作';

  @override
  String get gallerySecondary => '次级填充';

  @override
  String get galleryOutline => '描边按钮';

  @override
  String get galleryGhost => '幽灵文本';

  @override
  String get galleryDanger => '危险删除';

  @override
  String get galleryButtons => '1. 按钮  Buttons';

  @override
  String get galleryButtonsHint => '胶囊主按钮用于核心操作，次级与描边按钮用于辅助动作。禁用态透明度为 45%。';

  @override
  String get galleryVariants => '类型变体';

  @override
  String get gallerySizes => '尺寸、图标与状态';

  @override
  String get gallerySmall => '小号';

  @override
  String get galleryWithIcon => '带图标';

  @override
  String get galleryIconButton => '图标按钮';

  @override
  String get galleryInactive => '禁用状态';

  @override
  String get galleryInputs => '2. 输入与表单  Inputs & Select';

  @override
  String get galleryInputsHint => '常规输入框采用 12 像素圆角，搜索栏采用胶囊圆角，聚焦时高亮边框。';

  @override
  String get galleryInput => '默认输入框';

  @override
  String get galleryWorkspace => '输入工作区名称或路径…';

  @override
  String get galleryPathHint => '支持相对路径与本机目录';

  @override
  String get galleryValidation => '校验错误';

  @override
  String get galleryPort => '端口号必须在 1–65535 之间';

  @override
  String get galleryDropdown => '下拉选择';

  @override
  String get galleryRecommended => '推荐';

  @override
  String get galleryGeneral => '通用对话';

  @override
  String get galleryInference => '本地推理';

  @override
  String get gallerySearchLabel => '搜索框与禁用态';

  @override
  String get gallerySearch => '搜索技能、命令或文件…';

  @override
  String get galleryReadOnlyConfig => '只读配置 (127.0.0.1:4190)';

  @override
  String get galleryMultiline => '多行文本域';

  @override
  String get galleryMultilineHint => '输入指令或粘贴日志，支持 Shift + Enter 换行…';

  @override
  String get galleryControls => '3. 选择控件  Controls';

  @override
  String get galleryControlsHint => '使用主题主色表示选中状态。';

  @override
  String get gallerySwitch => '开关';

  @override
  String get galleryDisabled => '禁用';

  @override
  String get galleryCheckbox => '复选框';

  @override
  String get galleryAutoApprove => '自动审批';

  @override
  String get galleryKeepLogs => '保留日志';

  @override
  String get galleryLocked => '锁定';

  @override
  String get galleryRadio => '单选框';

  @override
  String get galleryCloud => '云端容器';

  @override
  String get galleryReadOnly => '只读';

  @override
  String get galleryBadges => '4. 标签与徽章  Badges & Chips';

  @override
  String get galleryBadgesHint => '状态徽章表达语义，筛选标签支持点击切换。';

  @override
  String get galleryStatus => '状态徽章';

  @override
  String get galleryNormal => '运行正常';

  @override
  String get galleryRejected => '高风险拒绝';

  @override
  String get galleryAnalysis => '只读分析';

  @override
  String get galleryChips => '筛选与可移除标签';

  @override
  String get galleryTool => '工具调用';

  @override
  String get galleryApproval => '人工审批';

  @override
  String get galleryTabs => '5. 分段控件与标签页  Segmented & Tabs';

  @override
  String get galleryTabsHint => '分段控件切换视图，下划线标签页用于局部内容分组。';

  @override
  String get gallerySegments => '分段控制器';

  @override
  String get galleryParameters => '参数';

  @override
  String get galleryLogs => '日志';

  @override
  String get galleryUnderlined => '下划线标签页';

  @override
  String get galleryInstalled => '已安装 (4)';

  @override
  String get galleryPending => '待审批 (7)';

  @override
  String get galleryDiscover => '市场发现';

  @override
  String get galleryAlerts => '6. 反馈提示与浮层  Alerts & Popover';

  @override
  String get galleryAlertsHint => '浮层菜单无箭头，内联提示区分信息、成功与风险。';

  @override
  String get galleryIndexed => '本地工作区索引已完成同步，共 18 个文件可用。';

  @override
  String get galleryConfirmation => '检测到高风险 Shell 命令，执行前须经人工确认。';

  @override
  String get galleryRisk => '风险提示';

  @override
  String get galleryPreview => '这是组件预览，不会执行命令。';

  @override
  String get galleryView => '查看';

  @override
  String get galleryProgress => '向量索引进度';

  @override
  String get galleryOpenMenu => '打开菜单';

  @override
  String get galleryCamera => '拍照上传';

  @override
  String get galleryPhotos => '相册选图';

  @override
  String get galleryAttachment => '选择附件';

  @override
  String get galleryMenu => 'Popover 菜单';

  @override
  String appWebDocument(String id) {
    return '文档 $id';
  }

  @override
  String get appWebRelease => '回收后台';

  @override
  String appWebStatus(String ids, String duration) {
    return '常驻 $ids   加载 $duration 毫秒';
  }

  @override
  String get appLocalNetwork => 'Zora 需要访问局域网，以连接同一 Wi-Fi 下的桌面端。';

  @override
  String get runtimeHostWebSocket => '请通过 WebSocket 连接 Zora Agent。';

  @override
  String runtimeHostNoRoute(String path) {
    return '找不到路径 $path 对应的路由';
  }

  @override
  String get runtimeHostInvalidCommand => '命令格式无效';

  @override
  String get runtimeHostThreadBusy => '本会话已有任务正在执行，请等待任务结束。';

  @override
  String get runtimeHostThreadDeleted => '会话已删除，请在新会话中发送。';

  @override
  String get runtimeHostDuplicateRun => '任务 ID 已存在';

  @override
  String get runtimeHostNotAuthenticated => '请先连接并验证设备。';

  @override
  String get runtimeHostLocalAdmin => '请在本机桌面端执行此操作。';

  @override
  String get runtimeHostRemote => '请通过配对设备提交任务。';

  @override
  String get runtimeHostPairInput => '请提供配对码和客户端 ID。';

  @override
  String get runtimeHostPairRequired => '请先配对此设备。';

  @override
  String get runtimeHostTarget => '目标设备不匹配。';

  @override
  String get runtimeHostExpired => '远程指令已过期。';

  @override
  String get runtimeHostVerify => '无法验证远程指令，请检查设备配对。';

  @override
  String get runtimeHostUnsupported => '此设备不支持该远程指令。';

  @override
  String runtimeReplayVersion(String version) {
    return '不支持的回放版本：$version';
  }

  @override
  String get runtimeReplayRange => '回放结束序号必须大于或等于起始序号，或表示空历史。';

  @override
  String runtimeReplayRunMissing(String id) {
    return '找不到任务：$id';
  }

  @override
  String runtimeReplayInvalidEnd(num end, num latest) {
    return '回放结束序号 $end 无效，当前最新序号为 $latest';
  }

  @override
  String runtimeReplayAhead(num start, num latest) {
    return '回放起始序号 $start 超过最新序号 $latest';
  }

  @override
  String runtimeReplayGap(num seq) {
    return '序号 $seq 之前的历史记录不完整';
  }

  @override
  String runtimeReplayMissing(num expected, num actual) {
    return '序号 $actual 之前缺少事件 $expected';
  }

  @override
  String runtimeReplayDecode(num seq) {
    return '无法解析序号为 $seq 的事件';
  }

  @override
  String runtimeHostApprovalRun(String id) {
    return '未找到审批 $id 对应的进行中任务';
  }

  @override
  String runtimeHostApprovalTool(String id) {
    return '审批 $id 没有待执行的工具调用';
  }

  @override
  String get runtimeHostDenied => '用户拒绝了执行请求。';

  @override
  String runtimeHostCannotPause(String status) {
    return '无法暂停状态为 $status 的任务';
  }

  @override
  String get runtimeHostToolRunning => '工具执行期间无法暂停';

  @override
  String get runtimeHostFailure => '命令处理失败';

  @override
  String get runtimeHostOutcome => '无法确认命令执行结果';

  @override
  String get runtimeHostDesktopSkills => '请通过桌面应用管理技能';

  @override
  String get runtimeHostThreadTitle => '会话 ID 或标题无效';

  @override
  String get runtimeHostThreadExists => '会话已存在';

  @override
  String get runtimeHostThreadId => '会话 ID 无效';

  @override
  String get runtimeHostThreadMissing => '找不到会话';

  @override
  String get runtimeHostTitleRequired => '请输入标题';

  @override
  String get runtimeHostCursorLimit => '分页位置或数量无效';

  @override
  String get runtimeHostCursor => '分页位置无效';

  @override
  String get runtimeHostDesktopManagement => '请在本机桌面端使用 Zora 自管理';

  @override
  String get runtimeHostRunId => '任务 ID 无效';

  @override
  String get runtimeHostRunMissing => '找不到任务';

  @override
  String get runtimeHostRunEnded => '任务已结束';

  @override
  String get runtimeHostModelId => '模型 ID 无效';

  @override
  String get runtimeHostIdRequired => '请提供 ID';

  @override
  String get runtimeHostApprovalInvalid => '审批请求无效';

  @override
  String get runtimeHostApprovalMissing => '找不到匹配的待审批请求';

  @override
  String get runtimeHostDesktopApproval => '请在本机桌面端审批历史清理';

  @override
  String runtimeHostFieldInvalid(String field) {
    return '$field 无效';
  }

  @override
  String runtimeHostModelMissing(String id) {
    return '找不到模型 $id';
  }

  @override
  String runtimeHostCannotResume(String status) {
    return '无法恢复状态为 $status 的任务';
  }

  @override
  String get runtimeAgentEmpty => '（模型未返回文本）';

  @override
  String get runtimeAgentUploadedImage => '请查看我上传的图片。';

  @override
  String get runtimeAgentImageRequest => '[图片生成请求]';

  @override
  String get runtimeAgentSkillInvalid => '技能已停用或文件校验失败';

  @override
  String get runtimeAgentManagementOff =>
      '本条消息未启用 Zora 自管理。请在技能页启用后手动选择，或打开自动匹配。';

  @override
  String get runtimeAgentPaused => '运行已暂停，尚未执行操作。';

  @override
  String get runtimeAgentUnrecognized => '模型未能可靠识别请求。请补充操作目标或重试。尚未执行操作。';

  @override
  String get runtimeAgentRouteInvalid => '路由解析失败，未执行操作';

  @override
  String get runtimeAgentScope => '请补充具体的操作目标和范围。尚未执行操作。';

  @override
  String get runtimeAgentUnavailable => '当前无法使用该技能，请检查技能设置或手动选择。';

  @override
  String get runtimeAgentDesktopOnly => '请在本机桌面端启用并选择 Zora 自管理，单独发送一条文字指令。';

  @override
  String get runtimeAgentSkillChanged => '匹配的技能已停用或发生变化，请重新选择。';

  @override
  String get runtimeAgentManual => '手动选择';

  @override
  String get runtimeAgentMatched => '模型语义匹配';

  @override
  String get runtimeAgentCommand => '显式命令';

  @override
  String get runtimeAgentSkillLong => '技能正文过长，请精简后重试';

  @override
  String get runtimeAgentSkillStale => '技能已变化，请重试';

  @override
  String get runtimeAgentSkillCancelled => '技能已停用，已发生的操作不会自动撤销';

  @override
  String get runtimeAgentSkillLoad => '技能加载失败，请检查文件并重新导入';

  @override
  String get runtimeToolRunning => '正在执行';

  @override
  String get runtimeToolDenied => '已拒绝';

  @override
  String get runtimeToolFailed => '执行失败';

  @override
  String get runtimeToolCancelled => '已停止';

  @override
  String get runtimeHistoryHelp =>
      'Zora 自管理按最后更新时间统计或清理已结束及重启前中断的对话。可用 /status 查看状态，用 /history preview 1 month 统计，或用 /history delete 1 month 申请清理。永久删除前需要在本机桌面确认。';

  @override
  String get runtimeHistoryScope =>
      '请明确是统计还是清理，以及时间范围。目前只能按最后更新时间筛选，无法按内容筛选。尚未执行操作。';

  @override
  String get runtimeHistoryExpired => 'Agent 已重启，请重新预览并确认清理范围。';

  @override
  String get runtimeHistoryRequiresLocal => '需要本机自管理技能发起的有效请求';

  @override
  String get runtimeHistoryUnapproved => '未批准清理';

  @override
  String get runtimeHistoryDesktop => '请在运行 Zora 的本机桌面端管理历史对话。';

  @override
  String get runtimeHistoryCancelled => '已取消清理，没有删除任何对话。';

  @override
  String get runtimeHistoryFailed => '自管理操作未完成，请检查权限与技能状态。';

  @override
  String get runtimeHistoryRange =>
      '请明确要保留的时间范围，例如“统计 30 天前的历史对话”或“清理 1 个月前的历史对话”。清理前会先请求确认。';

  @override
  String get runtimeHistoryName => 'Zora 自管理';

  @override
  String get runtimeHistoryDescription =>
      '查看 Zora 运行状态，按最后更新时间统计和清理本机历史对话。清理前须审批，不影响长期记忆和用户文件。';

  @override
  String get runtimeOrganizerName => '文件整理';

  @override
  String get runtimeOrganizerDescription => '根据粘贴的文件清单生成分类建议，不访问或移动文件。';

  @override
  String runtimeHistoryPending(num n) {
    return '$n 条待审批';
  }

  @override
  String runtimeHistoryActive(num n) {
    return '$n 条尚未结束';
  }

  @override
  String runtimeHistoryRetained(String groups) {
    return '已保留受保护的对话（$groups）。';
  }

  @override
  String runtimeHistoryDeleted(num count, String skipped, String retained) {
    return '已永久删除 $count 条历史对话。$skipped$retained长期记忆、审计记录和用户文件已保留。';
  }

  @override
  String runtimeHistoryStatus(num total, num pending, num enabled, num skills) {
    return 'Zora 正在本机运行。共有 $total 条对话（含当前对话），$pending 项待审批操作，已启用 $enabled/$skills 个技能。';
  }

  @override
  String runtimeHistoryBefore(String date) {
    return '最后更新早于 $date 的历史对话';
  }

  @override
  String runtimeHistoryBreakdown(num finished, num interrupted) {
    return '（已结束 $finished 条，重启前中断 $interrupted 条）';
  }

  @override
  String runtimeHistoryPreview(
    String scope,
    num count,
    String breakdown,
    String retained,
  ) {
    return '$scope可清理 $count 条$breakdown。$retained此步仅预览，未删除任何对话。';
  }

  @override
  String runtimeHistoryNone(String scope, String retained) {
    return '$scope中没有可清理的记录，无需清理。$retained';
  }

  @override
  String runtimeHistoryConfirm(num count, String scope, String breakdown) {
    return '永久删除 $count 条$scope$breakdown？仅按最后更新时间筛选，不区分标题或内容。不含当前对话、进行中和待审批任务，删除后无法撤销。';
  }

  @override
  String runtimeToolRequest(String name) {
    return 'Agent 计划执行工具 $name';
  }

  @override
  String runtimeAgentEpisode(String text, String tools, String summary) {
    return '任务「$text」使用工具 [$tools] 完成：$summary';
  }

  @override
  String get runtimeSkillUnsupported => '不支持的技能命令';

  @override
  String get runtimeSkillDesktop => '只能在本机管理技能';

  @override
  String get runtimeSkillInvalidCommand => '命令 ID 无效';

  @override
  String get runtimeSkillDuplicate => '命令 ID 已使用';

  @override
  String get runtimeSkillError => '无法完成操作，请检查技能格式、目录和版本';

  @override
  String get runtimeSkillUnavailable => '不可用';

  @override
  String get runtimeSkillPlatform => '不支持当前平台';

  @override
  String get runtimeSkillCritical => '暂不支持 critical 权限';

  @override
  String get runtimeSkillFile => '文件类型或大小不受支持';

  @override
  String get runtimeSkillFileChanged => '文件已变化，请重新选择';

  @override
  String get runtimeSkillRead => '读取技能文件失败';

  @override
  String get runtimeSkillYamlMissing => 'SKILL.md 缺少有效的 YAML 头';

  @override
  String get runtimeSkillYamlInvalid => 'SKILL.md YAML 头解析失败';

  @override
  String get runtimeSkillHeader => '请检查 SKILL.md 中的 name（须与目录名一致）和 description';

  @override
  String get runtimeSkillNoInstructions => '技能正文不能为空';

  @override
  String get runtimeSkillDirectoryMissing => '版本目录丢失';

  @override
  String get runtimeSkillEntry => '入口无效';

  @override
  String get runtimeSkillEntryPath => '入口路径不安全';

  @override
  String get runtimeSkillEntryEmpty => '技能入口为空';

  @override
  String get runtimeSkillFolder => '请选择普通目录';

  @override
  String get runtimeSkillLocalFolder => '请选择本机技能目录';

  @override
  String get runtimeSkillDepth => '技能目录层级过深';

  @override
  String get runtimeSkillFilename => '不安全的文件名';

  @override
  String get runtimeSkillPaths => '路径重复或包内文件过多';

  @override
  String get runtimeSkillLinks => '不允许链接或目录越界';

  @override
  String get runtimeSkillSize => '缺少 SKILL.md 或正文过大';

  @override
  String get runtimeSkillResources => '正文依赖包内资源，需要适配';

  @override
  String get runtimeSkillManifest => '内置技能清单无效';

  @override
  String get runtimeSkillIntegrity => '内置技能校验失败';

  @override
  String get runtimeSkillMissing => '缺少内置技能';

  @override
  String get runtimeSkillIncomplete => '内置技能清单不完整';

  @override
  String get runtimeSkillMetadata => '元数据无效';

  @override
  String get runtimeSkillCorrupt => '技能信息损坏';

  @override
  String get runtimeSkillManagedDirectory => '托管目录不可用';

  @override
  String get runtimeSkillInvalid => '清单或入口无效';

  @override
  String get runtimeSkillNotFound => '技能不存在，请刷新';

  @override
  String get runtimeSkillRefresh => '技能已变化，请刷新';

  @override
  String get runtimeSkillVersion => '版本已变化，请刷新';

  @override
  String get runtimeSkillEnable => '技能不可用或已停用';

  @override
  String get runtimeSkillRescan => '技能内容已变化，请重新扫描';

  @override
  String get runtimeSkillFix => '请先解决技能异常';

  @override
  String get runtimeSkillLimit => '预览过多，请稍后再试';

  @override
  String get runtimeSkillAbsolute => '请选择绝对路径';

  @override
  String get runtimeSkillOriginal => '请选择原始技能目录';

  @override
  String get runtimeSkillReserved => '内置技能 ID 已保留';

  @override
  String get runtimeSkillOrigin => '同名技能来自其他目录';

  @override
  String get runtimeSkillFixConflict => '请先解决 ID 冲突';

  @override
  String get runtimeSkillExpired => '预览已过期，请重新选择';

  @override
  String get runtimeSkillStale => '技能已变化，请重新预览';

  @override
  String get runtimeSkillCopy => '托管副本校验失败';

  @override
  String get runtimeSkillRollback => '目标版本不可用';

  @override
  String get runtimeSkillDependencies => '版本损坏或缺少依赖';

  @override
  String get runtimeSkillUninstall => '仅可卸载托管技能';

  @override
  String get runtimeSkillConflict => '技能 ID 冲突';

  @override
  String get runtimeSkillGone => '技能已丢失或损坏';

  @override
  String get runtimeSkillMigrate => '请通过导入原目录确认迁移';

  @override
  String get runtimeSkillReimport => '文件已变化或损坏，请重新导入';

  @override
  String runtimeSkillTrigger(String trigger) {
    return '匹配触发词「$trigger」';
  }

  @override
  String runtimeSkillMissingTool(String name) {
    return '缺少工具 $name';
  }

  @override
  String runtimeSkillRestrictedTool(String name) {
    return '仅内置自管理技能可使用 $name';
  }

  @override
  String runtimeSkillEnvironment(String value) {
    return '需要确认环境依赖 $value';
  }

  @override
  String get runtimeListSeparator => '，';

  @override
  String get runtimeImageMissing =>
      '未配置图片生成模型，请在「设置 -> 模型 -> 图片生成」中先添加并启用图片模型。';

  @override
  String get runtimeImageAttachments => '生图直连仅支持图片附件，请移除其他文件。';

  @override
  String get runtimeImageLimit => '每次最多使用 4 张参考图，请减少图片数量。';

  @override
  String get runtimeImageQwen =>
      '当前通义文生图模型不支持参考图，请切换到 Qwen-Image-Edit 或 Qwen-Image-2.0。';

  @override
  String get runtimeImageGemini =>
      '当前 Gemini 兼容接口或 Imagen 不支持参考图，请使用 Gemini 原生生图接口。';

  @override
  String get runtimeImageMinimax => '当前 MiniMax 文生图接口不支持通用参考图。';

  @override
  String get runtimeImageMock => '模拟生图模型无法处理参考图，请切换生图模型。';

  @override
  String get runtimeImageOpenai => '当前生图接口不支持参考图，请切换到支持图片编辑的模型。';

  @override
  String get runtimeImageConflict => '请只指定 size 或 aspectRatio';

  @override
  String get runtimeImageDimensions => 'size 应为宽x高';

  @override
  String get runtimeImageQualityType => 'quality 应为字符串';

  @override
  String get runtimeModelParameters => '参数必须为对象';

  @override
  String get runtimeModelDimensions => '图片宽高应在 64 到 16384 之间';

  @override
  String get runtimeModelCount => '生成数量';

  @override
  String get runtimeModelSizeHint => '宽x高，例如 1024x1024';

  @override
  String get runtimeModelEffortHint => '仅在开启思考时生效';

  @override
  String get runtimeMockResult => '根据工具返回结果整理结论。';

  @override
  String get runtimeMockReply => '理解用户问题，准备用本地模拟模型直接回复。';

  @override
  String runtimeImageTooLarge(num n) {
    return '参考图 $n 超过 10 MB。';
  }

  @override
  String runtimeImageUpload(num n) {
    return '参考图 $n 不可用，请从本机重新上传图片。';
  }

  @override
  String runtimeImageRead(num n) {
    return '参考图 $n 无法读取，请重新上传。';
  }

  @override
  String runtimeImageFile(num n) {
    return '参考图 $n 必须是 10 MB 以内的文件。';
  }

  @override
  String runtimeImageFormat(num n) {
    return '参考图 $n 无效，请使用 10 MB 以内的 PNG、JPEG 或 WebP 图片。';
  }

  @override
  String runtimeImageQwenLimit(num n) {
    return '当前通义模型最多支持 $n 张参考图。';
  }

  @override
  String runtimeImageQwenFailed(num status) {
    return '通义图片编辑请求失败 HTTP $status';
  }

  @override
  String runtimeImagePrivacy(String mode, String endpoint) {
    return '隐私模式 ($mode) 禁止访问图片生成端点 ($endpoint)。';
  }

  @override
  String runtimeImageLocal(String endpoint) {
    return '隐私模式 local_only 禁止访问非本机图片端点 ($endpoint)';
  }

  @override
  String runtimeImageLan(String endpoint) {
    return '隐私模式 allow_lan 禁止访问公网云端图片端点 ($endpoint)';
  }

  @override
  String runtimeImageExact(String size, String choices) {
    return '当前模型无法保证精确尺寸 $size。可选规格 $choices';
  }

  @override
  String runtimeModelVision(String model, num status, String detail) {
    return '当前模型 \"$model\" 不支持图片多模态输入，请切换支持视觉的模型（如 Gemini、GPT-4o、Claude、Qwen-VL、GLM-4V、Kimi Vision 等）后重试。（HTTP $status: $detail）';
  }

  @override
  String runtimeModelUnknown(String key, String choices) {
    return '模型不支持参数 $key。可用参数 $choices';
  }

  @override
  String runtimeModelInteger(String key, num min, num max) {
    return '$key 应为 $min 到 $max 的整数';
  }

  @override
  String runtimeModelString(String key) {
    return '$key 应为字符串';
  }

  @override
  String runtimeModelEnum(String key, String choices) {
    return '$key 可选值为 $choices';
  }

  @override
  String runtimeMockFailed(String result) {
    return '[模拟] 工具执行未成功：$result';
  }

  @override
  String runtimeMockCompleted(String result) {
    return '[模拟] 已根据工具结果完成任务。\n$result';
  }

  @override
  String runtimeMockTool(String name) {
    return '识别到需要调用工具 $name。';
  }

  @override
  String runtimeMockMessage(String text) {
    return '[模拟回复] 这是对您的指令“$text”的模拟回复。Zora 本地模拟模型正在流式输出。';
  }

  @override
  String get runtimeAgentNoInput => '任务缺少用户输入';

  @override
  String get runtimeAgentNoMessage => '未找到正在生成的回复';

  @override
  String get runtimeAgentLimit => '已达到任务预算上限';

  @override
  String get runtimeAgentDenied => '工具调用超出本轮允许的范围';

  @override
  String get runtimeAgentModelFailed => '模型推理失败';

  @override
  String get runtimeAgentToolTrigger => '工具调用缺少对应消息';

  @override
  String get runtimeToolUnavailable => '当前配置或隐私策略不允许使用此工具。';

  @override
  String get runtimeToolError => '工具执行失败';

  @override
  String get runtimeToolFailure => '工具调用失败';

  @override
  String get runtimeToolAborted => '工具调用已中止';

  @override
  String get runtimeImageNoPrompt => '请为 image_generate 提供非空提示词。';

  @override
  String get runtimeImageEmpty => '图片生成服务未返回图片。';

  @override
  String get runtimeModelNoBody => '模型未返回响应流。';

  @override
  String get runtimeModelInvalidToolCall => '模型返回的工具调用不完整或参数格式无效。';

  @override
  String get runtimeModelMock => '本地模拟模型';

  @override
  String get runtimeModelEndpoint => '请提供服务地址和模型 ID';

  @override
  String get runtimeModelKey => '请提供 API 密钥';

  @override
  String get runtimeModelTimeout => '图片服务连接测试超时';

  @override
  String get runtimeModelEmpty => '模型未返回内容';

  @override
  String get runtimeModelSimple => '简单任务测试未返回内容';

  @override
  String get runtimeModelTest => '请先通过模型测试再添加模型';

  @override
  String get runtimeModelProbeInvalid => '测试 ID 无效或已过期';

  @override
  String get runtimeModelProbeFailed => '模型测试未通过';

  @override
  String get runtimeModelProbeExpired => '测试结果已过期，请重新测试';

  @override
  String get runtimeModelProbeChanged => '模型配置已变更，请重新测试';

  @override
  String runtimeAgentBudget(String name, num limit) {
    return '已达到任务预算上限：$name（$limit）';
  }

  @override
  String runtimeAgentContext(num required, num available, num window) {
    return '上下文超出预算。需要 $required 个词元，可用输入预算为 $available（上下文窗口 $window）。';
  }

  @override
  String runtimeAgentInference(String error) {
    return '模型推理失败：$error';
  }

  @override
  String runtimeAgentPrivacy(String model, String mode) {
    return '隐私模式 $mode 不允许使用模型“$model”。';
  }

  @override
  String runtimeToolMissing(String name) {
    return '找不到工具：$name';
  }

  @override
  String runtimeToolTimeout(num ms) {
    return '工具执行超时（$ms 毫秒）';
  }

  @override
  String runtimeToolFileMissing(String path) {
    return '找不到文件：$path';
  }

  @override
  String runtimeToolPersist(String message) {
    return '无法保存工具执行结果：$message';
  }

  @override
  String runtimeModelAuth(num status) {
    return '身份验证失败（$status）';
  }

  @override
  String runtimeModelUpstream(num status) {
    return '上游服务错误（$status）';
  }

  @override
  String runtimeModelHttp(num status, String message) {
    return '模型请求失败（HTTP $status）：$message';
  }

  @override
  String get runtimeToolFileRead =>
      '读取工作区内的本地文件或已转存的产物（artifact://...）。支持按行（offset/limit）或按字符（charOffset/charLimit）分页。';

  @override
  String get runtimeToolFileWrite => '在工作区内新建或覆盖本地文本文件。';

  @override
  String get runtimeToolShellRun => '在主机操作系统上执行本地命令。';

  @override
  String get runtimeToolScreenCapture => '截取当前桌面并保存为 PNG。远程运行或隐私模式不是仅限本机时需要审批。';

  @override
  String get runtimeToolImageGenerate => '使用当前图片生成模型，根据文字提示生成图片。';

  @override
  String get runtimeToolMemorySearch =>
      '搜索 Zora 本地长期记忆中的事实、偏好、经历和笔记。可用于查找以往上下文或用户偏好。';

  @override
  String get runtimeToolMemoryWrite => '将简明且已验证的事实、笔记或偏好写入本地长期记忆。禁止存储凭据或令牌。';

  @override
  String get runtimeToolMemoryDelete => '按 ID 软删除指定的记忆条目。';

  @override
  String get runtimeToolZoraStatus => '查看本地 Zora 的运行状态与统计数据。';

  @override
  String get runtimeToolZoraHistoryPreview => '统计最后更新时间早于指定时间的非活动对话。';

  @override
  String get runtimeToolZoraHistoryDelete => '仅永久删除已审核的非活动对话。';

  @override
  String get runtimeImageAborted => '图片生成已中止';

  @override
  String get runtimeImageEmptyBase64 => '图片生成服务返回的 Base64 图片数据为空。';

  @override
  String get runtimeImageDownloadBlocked => '隐私策略禁止访问图片下载地址。';

  @override
  String get runtimeImageDownloadRange => '下载的图片大小超出允许范围。';

  @override
  String get runtimeImageNoInline => '响应中没有图片 inlineData';

  @override
  String get runtimeImageNoTaskId => '缺少 task_id';

  @override
  String get runtimeImageTaskTimeout => '等待 DashScope 返回图片生成结果超时。';

  @override
  String get runtimeImageInvalidUrls => 'DashScope 的生成结果中没有有效的图片地址。';

  @override
  String get runtimeImageTaskFailed => '任务失败';

  @override
  String get runtimeImageTaskPoll => '查询 DashScope 任务状态失败';

  @override
  String get runtimeImageApi => '图片生成服务';

  @override
  String get runtimeImageEndpointBlocked => '隐私策略禁止访问图片生成服务。';

  @override
  String get runtimeImageNoResults => 'DashScope 任务已完成，但没有返回图片。';

  @override
  String get runtimeErrorUnknown => '未知错误';

  @override
  String get runtimeImageUnknownFormat => '未知格式';

  @override
  String runtimeImageGeneratedLimit(num limit) {
    return '生成的图片超过 $limit 字节的上限。';
  }

  @override
  String runtimeImageDownloadLimit(num limit) {
    return '下载的图片超过 $limit 字节的上限。';
  }

  @override
  String runtimeImageDownloadFailed(num status) {
    return '下载生成的图片失败（HTTP $status）。';
  }

  @override
  String runtimeImageUnsupported(String mime) {
    return '不支持下载的图片格式（$mime）。';
  }

  @override
  String runtimeImageHttp(String api, num status, String detail) {
    return '$api（HTTP $status）：$detail';
  }

  @override
  String runtimeImageApiError(String api, num code, String detail) {
    return '$api错误（$code）：$detail';
  }

  @override
  String runtimeImageNoData(String api) {
    return '$api未返回图片数据。';
  }

  @override
  String runtimeImageNoPayload(String api) {
    return '$api的响应中缺少 b64_json 和 url。';
  }

  @override
  String runtimeImageGeminiEmpty(String detail) {
    return 'Gemini 图片生成服务未返回图片（$detail）。';
  }

  @override
  String runtimeImageTaskCreate(String detail) {
    return 'DashScope 无法创建图片生成任务（$detail）。';
  }

  @override
  String runtimeImageTaskStatus(String status, String code, String detail) {
    return 'DashScope 图片任务状态为 $status（$code）：$detail';
  }

  @override
  String get runtimePairingInactive => '当前没有进行中的配对会话';

  @override
  String get runtimePairingExpired => '配对码已过期';

  @override
  String get runtimePairingInvalid => '配对码无效';

  @override
  String get runtimeArgumentReadPath =>
      '工作区根目录下的相对路径，或已转存工具输出的 artifact://... 地址。';

  @override
  String get runtimeArgumentOffset => '可选的起始行号，从 1 计数，默认值为 1。适用于多行文件或产物。';

  @override
  String get runtimeArgumentLineLimit => '可选的最大返回行数，限定为 1 至 500 行。';

  @override
  String get runtimeArgumentCharOffset =>
      '可选的字符偏移量，从 0 计数。读取压缩或超长单行文件时用它替代 offset 和 limit。';

  @override
  String get runtimeArgumentCharLimit =>
      '按字符分页时可指定每页最多返回的字符数，限定为 1 至 8000，默认值为 3000。';

  @override
  String get runtimeArgumentWritePath => '工作区根目录下的相对文件路径。';

  @override
  String get runtimeArgumentWriteContent => '要写入文件的文本内容。';

  @override
  String get runtimeArgumentShell => '要执行的完整 Shell 命令。';

  @override
  String get runtimeArgumentScreen => '可选的显示器标识，默认使用主屏幕。';

  @override
  String get runtimeArgumentMemoryQuery => '搜索文本，支持中文和英文。';

  @override
  String get runtimeArgumentMemoryLimit => '最多返回的搜索结果数，默认值为 5。';

  @override
  String get runtimeArgumentMemoryContent => '要记住的简短文字。';

  @override
  String get runtimeArgumentMemorySummary => '可选的简短摘要，用于补充提示词。';

  @override
  String get runtimeArgumentMemoryId => '记忆 ID，例如 mem_...。';

  @override
  String get runtimeArgumentImagePrompt => '主体、风格、构图和光线。';

  @override
  String runtimeModelStreamTimeout(num seconds) {
    return '模型响应超时，已等待 $seconds 秒。';
  }

  @override
  String get runtimeModelProbeTimeout => '模型连接测试超时，请重试。';

  @override
  String get runtimeModelSampleTimeout => '生成测试图片超时，请重试。';

  @override
  String runtimeModelConnectionError(String detail) {
    return '无法连接模型服务，请检查服务地址和网络。详情：$detail';
  }

  @override
  String runtimeModelInvalidResponse(String detail) {
    return '模型服务返回的响应格式无效。详情：$detail';
  }

  @override
  String runtimeModelParameterFormat(String key) {
    return '参数 $key 的格式无效。';
  }

  @override
  String runtimeModelNoParameters(String key) {
    return '当前模型不支持参数 $key。';
  }

  @override
  String runtimeToolErrorDetail(String detail) {
    return '工具执行失败：$detail';
  }

  @override
  String runtimeToolErrorSummary(String message) {
    return '错误：$message';
  }

  @override
  String get runtimeToolKillSwitch => '紧急停止已启用，工具调用已被阻止。';

  @override
  String runtimeToolInvalidArgument(String argument) {
    return '请为 $argument 提供有效的文本参数。';
  }

  @override
  String get runtimeAgentSteps => '执行步数';

  @override
  String get runtimeAgentToolCalls => '工具调用次数';

  @override
  String get runtimeAgentModelCalls => '模型调用次数';

  @override
  String get runtimeAgentRuntime => '运行时间（毫秒）';

  @override
  String get runtimeMemoryEmpty => '记忆内容不能为空。';

  @override
  String runtimeMemoryTooLong(num limit) {
    return '记忆内容超过了 $limit 个字符的上限。';
  }

  @override
  String get runtimeMemorySecret => '内容可能包含密钥、令牌或私钥，未保存到记忆。';

  @override
  String get runtimeMemoryInjection => '内容可能包含提示词注入指令，未保存到记忆。';

  @override
  String runtimeMemoryUnknownCommand(String command) {
    return '未知的记忆命令：$command';
  }

  @override
  String get runtimeMemoryOperationFailed => '记忆操作失败，请重试。';

  @override
  String runtimeWorkspaceOutside(String path) {
    return '安全限制：路径“$path”超出工作区范围。';
  }

  @override
  String runtimeCaptureUnsupported(String tool, String platform) {
    return '$tool 暂不支持 $platform。';
  }

  @override
  String runtimeCaptureMacos(num exitCode, String detail) {
    return 'macOS 截屏失败（退出码 $exitCode）。请授予屏幕录制权限。$detail';
  }

  @override
  String get runtimeCaptureEmpty => '未截取到图片。';

  @override
  String runtimeCaptureWindows(num exitCode, String detail) {
    return 'Windows 截屏失败（退出码 $exitCode）。$detail';
  }

  @override
  String runtimeSecurityUnknownCommand(String command) {
    return '未知的安全命令：$command';
  }

  @override
  String get runtimeSecurityOperationFailed => '安全操作失败，请重试。';

  @override
  String runtimeArtifactOutside(String path) {
    return '安全限制：路径“$path”超出产物目录范围。';
  }

  @override
  String runtimeHistorySkipped(num skipped) {
    return '另有 $skipped 条已变化或不存在，已跳过。';
  }

  @override
  String runtimeHistoryDeletedOne(num count, String skipped, String retained) {
    return '已永久删除 $count 条历史对话。$skipped$retained长期记忆、审计记录和用户文件已保留。';
  }

  @override
  String runtimeHistoryConfirmOne(num count, String scope, String breakdown) {
    return '永久删除 $count 条$scope$breakdown？仅按最后更新时间筛选，不区分标题或内容。不含当前对话、进行中和待审批任务，删除后无法撤销。';
  }

  @override
  String runtimeAgentEpisodeBrief(String text, String tools) {
    return '任务「$text」使用工具 [$tools] 完成';
  }
}
