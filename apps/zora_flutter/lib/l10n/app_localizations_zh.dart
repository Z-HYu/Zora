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
  String get devicePanelTitle => '本地 Node 与已配对 Control';

  @override
  String get devicePanelIntro =>
      '手机扫描桌面二维码或输入 6 位配对码。配对后手机下令，桌面 Node 执行，审批会回到这台 Control。';

  @override
  String get devicePairedList => '已配对设备';

  @override
  String get deviceEmptyList => '还没有配对的 Control。';

  @override
  String get deviceLocalNode => '本机 Node';

  @override
  String get devicePairTitle => '把手机配到这台 Node';

  @override
  String get deviceGenerateCode => '生成配对码';

  @override
  String get deviceRefreshCode => '刷新配对码';

  @override
  String get deviceCodeExpiry => '5 分钟内有效。手机在设置 → 设备里输入这对数字。';

  @override
  String get deviceCodeCopied => '已复制配对码';

  @override
  String get deviceCopyCode => '复制';

  @override
  String get devicePairedNode => '已配对到桌面 Node';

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
  String get securityKillSwitch => '全局 Kill Switch';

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
  String get securityAuditHint => '导出前会脱敏 token、API key 与私钥。仅本机管理员可导出。';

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
  String get settingsConnectNode => '请先连接到桌面 Node。';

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
  String get settingsPageTitle => '设置';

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
  String get settingsGeneralHint => '设定本地 Zora Node 的端口、工作沙盒及安全防护。';

  @override
  String get settingsAgentUrl => 'Agent Runtime 地址';

  @override
  String get settingsAgentUrlHelp =>
      '桌面默认 ws://127.0.0.1:8080；Android 模拟器 ws://10.0.2.2:8080。真机请填桌面 Node 的局域网地址。';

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
  String get settingsModelKeyRequired => '请填写 API Key。';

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
  String get settingsNoImageModel => '暂未配置图片生成模型，可在下方添加 OpenAI Image 或兼容端点。';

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
  String get settingsChatPurpose => '对话模型 (Chat)';

  @override
  String get settingsImagePurpose => '图片生成 (Image)';

  @override
  String get settingsBaseUrl => '接口地址 (Base URL)';

  @override
  String get settingsModelId => '模型标识 (Model ID)';

  @override
  String get settingsApiKey => '访问密钥 (API Key)';

  @override
  String get settingsKeepKey => '留空保持原密钥';

  @override
  String get settingsCustomProvider => '自定义服务商名称';

  @override
  String get settingsCustomExample => '例如: My Custom LLM';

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
  String get skillDesktopOnly => '请在运行 Agent 的桌面端管理技能。';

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
  String get skillNotConnected => '未连接到 Agent，请重试';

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
  String skillPreviewReason(String trigger) {
    return '匹配触发词「$trigger」';
  }

  @override
  String get skillOnlyManual => '仅手动';

  @override
  String get skillManagerName => 'Zora 自管理';

  @override
  String get skillManagerDescription =>
      '查看 Zora 运行状态，按最后更新时间统计和清理本机历史对话。清理前须审批，不影响长期记忆和用户文件。';

  @override
  String get translationTitle => '翻译';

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
  String get translationTimeout => '请求超时，请检查本机 Agent 版本与模型连接。';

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
  String get skillOrganizerDescription => '根据粘贴的文件清单生成分类建议，不访问或移动文件。';

  @override
  String get runMessageCopied => '消息已复制';

  @override
  String get runCopyFailed => '复制失败，请重试';

  @override
  String get runRemoteCommand => '远程加密指令 · scope: remote';

  @override
  String get runCopyMessage => '复制消息';

  @override
  String get runStreaming => '流式输出中';

  @override
  String get runReasoningStream => '深度思考流';

  @override
  String get runReasoned => '已深度思考';

  @override
  String get runEncryptionVerified => 'encrypted 已校验';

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
  String get runToolResultPreview => '工具返回结果预览 (TOOL_CALL_RESULT)';

  @override
  String get runStateDelta => '状态增量更新';

  @override
  String get runRecoverableError => '可恢复异常 (RUN_ERROR)';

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
  String get runRemove => '移除';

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
  String get runSend => '发送';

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
  String get runCollapseSidebar => '收起侧栏';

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
  String get runTrace => '链路追踪';

  @override
  String get runDebugChat => '会话调试';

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
  String get runDebugChecklist =>
      '连接 · thread_id/status · 事件数/类型 · messages · UI 项顺序 · is_replay';

  @override
  String get runCaptureTime => '采集时间';

  @override
  String get runConnected => '已连接';

  @override
  String get runDisconnected => '未连接';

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
  String get runNewChat => '新对话';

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
  String get runSystemSettings => '系统设置';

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
  String get runTraceRoute => 'Route · 任务路由';

  @override
  String get runTraceLocal => '本地执行';

  @override
  String get runTraceHybrid => '模型路由 · 本地执行';

  @override
  String get runTraceApproval => 'HITL · 人工审批';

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
    return 'SPAN 瀑布流 ($count)';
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
}
