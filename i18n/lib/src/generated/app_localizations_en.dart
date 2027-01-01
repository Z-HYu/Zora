// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appLanguage => 'Language';

  @override
  String get appFollowSystem => 'System default';

  @override
  String get appChinese => '简体中文';

  @override
  String get appEnglish => 'English';

  @override
  String get appAssistant => 'Assistant';

  @override
  String get appThreads => 'Chats';

  @override
  String get appApprovals => 'Approvals';

  @override
  String get appSkills => 'Skills';

  @override
  String get appSettings => 'Settings';

  @override
  String get appSuccess => 'Success';

  @override
  String get appError => 'Error';

  @override
  String get appLoading => 'In progress';

  @override
  String get appWelcomeTitle =>
      'What would you like to build or run in Zora Node?';

  @override
  String get appWelcomeHint =>
      'Ask your local Zora agent to clean up files, load a local model or coordinate events on this device.';

  @override
  String get appCleanupTitle => '🧹 Disk cleanup suggestions';

  @override
  String get appCleanupPrompt =>
      'Check CPU usage on this device and clean up junk files';

  @override
  String get appModelTitle => '🤖 Connect a local AI model';

  @override
  String get appModelPrompt => 'Start Ollama locally and load the Llama model';

  @override
  String get appTranslate => 'Translate';

  @override
  String get appNewChat => 'New chat';

  @override
  String get appRetry => 'Retry';

  @override
  String get appConnected => 'Connected';

  @override
  String get appConnecting => 'Connecting';

  @override
  String get appDisconnected => 'Disconnected';

  @override
  String get appReconnect => 'Reconnect';

  @override
  String get appDeletedDuringSend =>
      'This chat was deleted while sending. Resend your message in a new chat to continue.';

  @override
  String get appTrace => 'Trace';

  @override
  String get appMedia => 'Media and attachments';

  @override
  String get appChatAssistant => 'AI assistant';

  @override
  String get appProperties => 'Properties';

  @override
  String get appPluginPanel => 'Plugins';

  @override
  String get appCollapse => 'Collapse sidebar';

  @override
  String get appExpand => 'Expand sidebar';

  @override
  String get appSwitchPanel => 'Switch sidebar panel';

  @override
  String get appResizeSidebarTooltip =>
      'Drag to resize · Double-click to reset';

  @override
  String get appResizeLeftSidebar => 'Resize left sidebar';

  @override
  String get appResizeRightSidebar => 'Resize right sidebar';

  @override
  String get appSend => 'Send';

  @override
  String get appRemove => 'Remove';

  @override
  String get appHome => 'Assistant';

  @override
  String get appManageSkills => 'Manage skills';

  @override
  String get appSystemSettings => 'Settings';

  @override
  String get appDebug => 'Chat diagnostics';

  @override
  String get appTheme => 'Switch theme';

  @override
  String get appVoiceExample =>
      'Tell Zora to search the web for \'agent skills\'';

  @override
  String get appListening => 'Listening...';

  @override
  String get appTapToSpeak => 'Tap the microphone to speak';

  @override
  String get appSpeak => 'Speak your command clearly';

  @override
  String get appTypeInstead => 'Or type your command below';

  @override
  String get appCommandHint => 'Enter command for Zora...';

  @override
  String approvalPendingBadge(int count) {
    return 'Pending approvals ($count)';
  }

  @override
  String approvalPendingTitle(int count) {
    return 'Pending approvals ($count)';
  }

  @override
  String get approvalClosePanel => 'Close';

  @override
  String get approvalEmptyPanel => 'No pending approvals';

  @override
  String get approvalActionRequired => 'Action requires approval';

  @override
  String get approvalViewChat => 'View chat';

  @override
  String get approvalRejectAction => 'Reject';

  @override
  String get approvalApproveAction => 'Approve';

  @override
  String get devicePanelTitle => 'This device and paired controllers';

  @override
  String get devicePanelIntro =>
      'Scan the QR code or enter the six-digit pairing code on your phone. Your computer runs commands from your phone and sends approval requests back to it.';

  @override
  String get devicePairedList => 'Paired devices';

  @override
  String get deviceEmptyList => 'No controllers paired yet.';

  @override
  String get deviceLocalNode => 'This device';

  @override
  String get devicePairTitle => 'Pair a phone with this computer';

  @override
  String get deviceGenerateCode => 'Generate code';

  @override
  String get deviceRefreshCode => 'Refresh code';

  @override
  String get deviceCodeExpiry =>
      'Enter this code in Settings → Devices on your phone within 5 minutes.';

  @override
  String get deviceCodeCopied => 'Pairing code copied';

  @override
  String get deviceCopyCode => 'Copy';

  @override
  String get devicePairedNode => 'Paired with desktop';

  @override
  String get deviceEnterCode =>
      'Enter the six-digit code shown on your desktop';

  @override
  String get devicePairAction => 'Pair';

  @override
  String get deviceUnpairAction => 'Unpair';

  @override
  String get deviceOnlineLabel => 'Online';

  @override
  String get deviceOfflineLabel => 'Offline';

  @override
  String get deviceRevoke => 'Revoke pairing';

  @override
  String get deviceCodeNotSent =>
      'Pairing code not sent. Check the connection and try again.';

  @override
  String get deviceCodeError => 'Could not send the pairing code. Try again.';

  @override
  String get deviceClearError => 'Could not clear local pairing data.';

  @override
  String get devicePairError => 'Pairing failed';

  @override
  String get deviceOperationError => 'Device operation failed';

  @override
  String get deviceSaveError => 'Could not save local pairing data.';

  @override
  String get securityPanelTitle => 'Security';

  @override
  String get securityIntro =>
      'Pause automation or export audit logs. Remote commands are signed and encrypted so the relay cannot read them.';

  @override
  String get securityKillSwitch => 'Global kill switch';

  @override
  String get securityPaused =>
      'All tools and desktop automation are paused. You can still chat.';

  @override
  String get securityPauseHint =>
      'Turn on to stop active tool calls immediately and block new automation.';

  @override
  String get securityEmergencyStop => 'Emergency stop';

  @override
  String get securityToolPolicy => 'Tool policy';

  @override
  String get securityNoAllowlist =>
      'The allowlist is off. Tools outside the blocklist can run according to their risk level.';

  @override
  String securityAllowlist(String items) {
    return 'Allowlist: $items';
  }

  @override
  String get securityEmpty => '(empty)';

  @override
  String get securityNoDenylist => 'The blocklist is empty.';

  @override
  String securityDenylist(String items) {
    return 'Blocklist: $items';
  }

  @override
  String get securityAuditExport => 'Audit log export';

  @override
  String get securityAuditHint =>
      'Tokens, API keys, and private keys are redacted before export. Only local administrators can export logs.';

  @override
  String get securityExporting => 'Exporting…';

  @override
  String get securityExportJson => 'Export audit log as JSON';

  @override
  String get securityDisconnect =>
      'Disconnected. Check whether the operation completed.';

  @override
  String get securityExportError => 'Audit export failed';

  @override
  String get securityOperationError => 'Security operation failed';

  @override
  String get securityStatusMissing =>
      'No security status received. Check again.';

  @override
  String get securityExportTimeout => 'Audit export timed out.';

  @override
  String get settingsConnectNode => 'Connect to the desktop first.';

  @override
  String get settingsExportDialog => 'Export audit log';

  @override
  String get settingsExportSuccess => 'Audit log exported';

  @override
  String settingsExportError(String error) {
    return 'Export failed: $error';
  }

  @override
  String get settingsUrlError => 'Could not apply the address. Try again.';

  @override
  String get settingsGeneralTab => 'General';

  @override
  String get settingsDevicesTab => 'Devices';

  @override
  String get settingsModelsTab => 'Models';

  @override
  String get settingsNavigationLabel => 'Settings';

  @override
  String get settingsGeneralNav => 'General';

  @override
  String get settingsDevicesNav => 'Devices';

  @override
  String get settingsModelsNav => 'Models';

  @override
  String get settingsSecurityNav => 'Security & privacy';

  @override
  String get settingsPrivacyTitle => 'Privacy routing';

  @override
  String get settingsPrivacyHint =>
      'Prefer local models for sensitive context.';

  @override
  String get settingsGeneralTitle => 'General settings';

  @override
  String get settingsGeneralHint =>
      'Configure your local Zora connection and appearance.';

  @override
  String get settingsAgentUrl => 'Agent Runtime address';

  @override
  String get settingsAgentUrlHelp =>
      'Use ws://127.0.0.1:8080 on desktop or ws://10.0.2.2:8080 in the Android emulator. On a phone, enter the desktop Node’s LAN address.';

  @override
  String get settingsReconnect => 'Apply and reconnect';

  @override
  String get settingsDynamicColors => 'Use Material You colors';

  @override
  String get settingsDynamicColorsHint =>
      'Use colors from your system or a local image. Turn off to use sage green in light mode and the default palette in dark mode.';

  @override
  String get settingsDynamicTheme => 'Material You theme colors';

  @override
  String get settingsDynamicImageHint =>
      'Choose a local image to create a custom accent color for Zora.';

  @override
  String settingsSelectedImage(String filename) {
    return 'Selected image: $filename';
  }

  @override
  String get settingsNoImage =>
      'No image selected. Using system or default colors.';

  @override
  String get settingsClearImage => 'Clear';

  @override
  String get settingsThemeUpdated => 'Theme colors updated from the image';

  @override
  String get settingsThemeError =>
      'Could not extract colors. Try a different image.';

  @override
  String settingsImageSelectionFailed(String error) {
    return 'Could not select image: $error';
  }

  @override
  String get settingsSelectImage => 'Choose image';

  @override
  String get settingsModelCatalogError => 'Invalid model catalog format.';

  @override
  String get settingsModelUpdateError => 'Could not update the model catalog.';

  @override
  String get settingsModelTimeout =>
      'No response from the model service. Check the connection.';

  @override
  String get settingsProbeExpired =>
      'The previous test expired. Test the connection again.';

  @override
  String get settingsModelSaveFailed => 'Save failed';

  @override
  String get settingsProbeFailed => 'Test failed';

  @override
  String get settingsProbeThinkingIgnored =>
      'The model still returned reasoning after thinking was turned off. The endpoint may ignore this setting.';

  @override
  String get settingsProbeNoReasoning =>
      'The model returned no reasoning with thinking on, so the setting could not be verified.';

  @override
  String get settingsProbeThinkingVerified =>
      'Verified that thinking can be turned off for this endpoint.';

  @override
  String get settingsProbeThinkingUnknown =>
      'Could not verify the thinking setting for this endpoint.';

  @override
  String get settingsProbePassed => 'Test passed';

  @override
  String get settingsProbeRunning => 'Testing…';

  @override
  String get settingsParameterChoice => 'Choose an option from the list';

  @override
  String get settingsParameterInteger =>
      'Enter a whole number within the allowed range';

  @override
  String get settingsParameterFormat => 'Invalid format';

  @override
  String get settingsParamAuto => 'Auto';

  @override
  String get settingsParamOn => 'On';

  @override
  String get settingsParamOff => 'Off';

  @override
  String get settingsParamLow => 'Low';

  @override
  String get settingsParamMedium => 'Medium';

  @override
  String get settingsParamHigh => 'High';

  @override
  String get settingsParamMax => 'Max';

  @override
  String get settingsModelParameters => 'Model parameters';

  @override
  String get settingsModelGlm => 'Zhipu GLM';

  @override
  String get settingsModelQwen => 'Qwen';

  @override
  String get settingsModelCogView => 'Zhipu CogView';

  @override
  String get settingsModelSeedream => 'Volcengine · Doubao Seedream';

  @override
  String get settingsModelSiliconFlow => 'SiliconFlow';

  @override
  String get settingsModelWan => 'Wan (Alibaba Cloud)';

  @override
  String get settingsModelCustom => 'OpenAI compatible (custom)';

  @override
  String get settingsModelSandbox => 'Local sandbox';

  @override
  String get settingsModelWanLabel => 'Wan';

  @override
  String get settingsModelCompatible => 'OpenAI compatible';

  @override
  String get settingsModelSiliconLabel => 'SiliconFlow';

  @override
  String get settingsModelVolcengine => 'Volcengine';

  @override
  String get settingsModelLocal => 'localhost (offline)';

  @override
  String get settingsModelRequired => 'Enter a name, base URL, and model ID.';

  @override
  String get settingsModelKeyRequired => 'Enter an API key.';

  @override
  String get settingsModelFieldsRequired => 'Complete all required fields.';

  @override
  String get settingsTestBeforeSave =>
      'Test the connection successfully before saving.';

  @override
  String get settingsTestBeforeAdd =>
      'Test the connection successfully before adding the model.';

  @override
  String settingsAddingModel(String name) {
    return 'Adding “$name”…';
  }

  @override
  String settingsSavingModel(String name) {
    return 'Saving “$name”…';
  }

  @override
  String get settingsModelAdd => '+ Add model';

  @override
  String get settingsModelTitle => 'Agent models';

  @override
  String get settingsModelIntro =>
      'Choose a default model or manage local and cloud connections.';

  @override
  String settingsModelChatCount(int count) {
    return 'Chat ($count)';
  }

  @override
  String settingsModelImageCount(int count) {
    return 'Images ($count)';
  }

  @override
  String get settingsImagePreferred => 'Preferred for image generation';

  @override
  String get settingsChatPreferred => 'Preferred for new chats';

  @override
  String get settingsActiveDefault => 'Current default';

  @override
  String get settingsNoImageModel =>
      'No image model configured. Add OpenAI Image or a compatible endpoint below.';

  @override
  String get settingsNoChatModel =>
      'No default chat model. Activate an existing model or add one.';

  @override
  String get settingsConfigureModel => 'Configure';

  @override
  String settingsOtherModels(int count) {
    return 'Other models ($count)';
  }

  @override
  String get settingsActivateHint => 'Select Activate to change the default.';

  @override
  String get settingsNoOtherModels => 'No other models. Add an endpoint below.';

  @override
  String get settingsEmptyModels => 'No models yet. Add a model below.';

  @override
  String get settingsEditModel => 'Edit model';

  @override
  String get settingsRegisterModel => 'Add a model';

  @override
  String get settingsCancelEdit => 'Cancel';

  @override
  String get settingsKeychainHint =>
      'Keys are stored in your local encrypted keychain.';

  @override
  String get settingsModelPurpose => 'Model purpose';

  @override
  String get settingsChatPurpose => 'Chat';

  @override
  String get settingsImagePurpose => 'Image generation';

  @override
  String get settingsBaseUrl => 'Base URL';

  @override
  String get settingsModelId => 'Model ID';

  @override
  String get settingsApiKey => 'API key';

  @override
  String get settingsKeepKey => 'Leave blank to keep the existing key';

  @override
  String get settingsCustomProvider => 'Custom provider name';

  @override
  String get settingsCustomExample => 'e.g. My Custom LLM';

  @override
  String get settingsImageTest =>
      'Generate a sample image during the test. Charges may apply. By default, only credentials are checked.';

  @override
  String get settingsTestConnection => 'Test connection';

  @override
  String get settingsSaveChanges => 'Save changes';

  @override
  String get settingsSaveAndAdd => 'Save and connect';

  @override
  String get settingsUnnamedModel => 'Untitled';

  @override
  String get settingsInUse => 'In use';

  @override
  String get settingsEditConfig => 'Edit configuration';

  @override
  String get settingsRemoveModel => 'Delete';

  @override
  String get settingsActivateModel => 'Activate';

  @override
  String get settingsEditAction => 'Edit';

  @override
  String get settingsProviderLabel => 'Model provider';

  @override
  String get settingsSelectProvider => 'Choose a provider';

  @override
  String get settingsParamCount => 'Number of images';

  @override
  String get settingsParamSize => 'Image size';

  @override
  String get settingsParamAspect => 'Aspect ratio';

  @override
  String get settingsParamThinking => 'Thinking mode';

  @override
  String get settingsParamEffort => 'Reasoning effort';

  @override
  String get settingsParamToolCalling => 'Tool calling protocol';

  @override
  String get settingsParamToolCallingHint =>
      'The default (prompt) describes tools in the prompt. Select native only if the endpoint supports native tool calls.';

  @override
  String get settingsParamQuality => 'Image quality';

  @override
  String get settingsParamSizeHint => 'Width × height, e.g. 1024x1024';

  @override
  String get settingsParamEffortHint => 'Only applies when thinking is on.';

  @override
  String get skillPickerTitle => 'Skill for this message';

  @override
  String get skillSearchHint => 'Search by name or description';

  @override
  String get skillAutoMatch => 'Automatic selection';

  @override
  String get skillNoneForMessage => 'Skip skills for this message';

  @override
  String get skillDisabled => 'Disabled';

  @override
  String get skillBuiltIn => 'Built-in';

  @override
  String get skillMigrate => 'Migration needed';

  @override
  String get skillImported => 'Imported';

  @override
  String get skillPermissionDelete => 'Deletion needs approval';

  @override
  String get skillPermissionNone => 'No sensitive permissions';

  @override
  String get skillPermissionReadOnly => 'Read-only analysis';

  @override
  String get skillPermissionRisk => 'High risk · approval required';

  @override
  String get skillPermissionTools => 'Tools or permissions declared';

  @override
  String get skillDisconnected => 'Disconnected';

  @override
  String get skillRetryOperation => 'Skill operation failed. Try again.';

  @override
  String get skillReadFailed => 'Could not load this skill';

  @override
  String get skillDismiss => 'Dismiss';

  @override
  String get skillDesktopOnly =>
      'Manage skills on the desktop running the Agent.';

  @override
  String get skillRetryDetail => 'Retry loading details';

  @override
  String get skillVersions => 'Version history';

  @override
  String get skillVersionCurrent => 'Current';

  @override
  String get skillRollback => 'Roll back';

  @override
  String get skillUninstallAction => 'Uninstall skill';

  @override
  String get skillToolsPermissions => 'Tools and permissions';

  @override
  String get skillRecent => 'Recent use';

  @override
  String get skillManual => 'Manual';

  @override
  String get skillAutomatic => 'Automatic';

  @override
  String get skillAutoHint =>
      'Let the model choose skills based on your request and the skill description.';

  @override
  String get skillRemoved => 'This skill was removed';

  @override
  String skillSourceCaption(String source, String selection) {
    return '$source skill · $selection';
  }

  @override
  String get skillAutoEnabled => 'Automatic selection on';

  @override
  String get skillManualOnly => 'Manual only';

  @override
  String get skillToggle => 'Enable or disable skill';

  @override
  String get skillDetailsLabel => 'Skill details';

  @override
  String get skillCloseDetails => 'Close details';

  @override
  String get skillClose => 'Close';

  @override
  String get skillUseChat => 'Use in chat';

  @override
  String get skillCopyInstructions => 'Copy instructions';

  @override
  String get skillCopied => 'Copied';

  @override
  String get skillCopyError => 'Copy failed';

  @override
  String get skillChooseFolder => 'Choose a folder containing SKILL.md';

  @override
  String get skillPickerUnavailable => 'Could not open the file picker';

  @override
  String get skillAlreadyInstalled => 'This version is already installed';

  @override
  String get skillConfirmImport => 'Confirm import';

  @override
  String get skillConfirmUpdate => 'Confirm update';

  @override
  String skillSourcePath(String path) {
    return 'Source: $path';
  }

  @override
  String skillIncludedFiles(String files) {
    return 'Files: $files';
  }

  @override
  String skillBlockers(String items) {
    return 'Compatibility issues: $items';
  }

  @override
  String skillPreviousVersion(String version) {
    return 'Previous version: $version';
  }

  @override
  String get skillShowPrevious => 'View previous instructions';

  @override
  String get skillReviewNotice =>
      'Review the instructions and permissions. Installation runs no scripts. Enabling a skill preserves all tool approval requirements.';

  @override
  String get skillCancel => 'Cancel';

  @override
  String get skillInstallOnly => 'Install only';

  @override
  String get skillUpdateDisable => 'Update and disable';

  @override
  String get skillInstallEnable => 'Install and enable';

  @override
  String get skillUpdateEnable => 'Update and enable';

  @override
  String skillTriggers(String triggers) {
    return 'Triggers: $triggers';
  }

  @override
  String skillTools(String tools) {
    return 'Tools: $tools';
  }

  @override
  String get skillNoTools => 'None';

  @override
  String get skillUninstall => 'Uninstall';

  @override
  String skillChangeQuestion(String action, String name) {
    return '$action “$name”?';
  }

  @override
  String get skillUninstallWarning =>
      'Tasks using this skill will stop and pending approvals will be canceled. Original files, history, and your work will be kept.';

  @override
  String skillRollbackWarning(String version) {
    return 'Restore version $version. New tasks will use the tools and permissions below.';
  }

  @override
  String get skillConnectionChanged =>
      'The connection changed. Reopen skill management.';

  @override
  String get skillPreviewTriggers => 'Preview triggers';

  @override
  String get skillPreviewIntro =>
      'This preview checks trigger words locally. In chats, the model selects skills based on meaning.';

  @override
  String get skillPreviewHint => 'Enter a sample message. No tasks will run.';

  @override
  String get skillTryAgain => 'Try again';

  @override
  String get skillNoTriggers => 'No available triggers matched';

  @override
  String get skillTest => 'Test';

  @override
  String skillEnableName(String name) {
    return 'Enable $name';
  }

  @override
  String get skillEnabled => 'Enabled';

  @override
  String get skillDetailsButton => 'Details';

  @override
  String get skillIssue => 'Skill error';

  @override
  String get skillNotConnected => 'Not connected to the Agent. Try again.';

  @override
  String get skillTimeout => 'Request timed out. Refresh to check the result.';

  @override
  String get skillFailed => 'Operation failed';

  @override
  String get skillLoading => 'Loading skills…';

  @override
  String get skillNoneInstalled => 'No skills installed';

  @override
  String get skillNoResults => 'No matching skills';

  @override
  String get skillPageTitle => 'Local agent skills';

  @override
  String get skillPageHint =>
      'Manage installed skills and control which ones the model can select in chats.';

  @override
  String get skillImportAction => 'Import skill';

  @override
  String get skillBackHome => 'Home';

  @override
  String get skillMenuTooltip => 'Filters and more';

  @override
  String get skillRefresh => 'Refresh skills';

  @override
  String get skillFilterAll => 'All';

  @override
  String get skillFilterEnabled => 'Enabled';

  @override
  String get skillFilterDisabled => 'Disabled';

  @override
  String get skillFilterIssue => 'Issues';

  @override
  String get skillFilterImported => 'Imported';

  @override
  String get skillOnlyManual => 'Manual only';

  @override
  String get translationNotice =>
      'Text is sent to the current chat model and discarded when you close this page.';

  @override
  String get translationLoadError => 'Could not load the translation plugin';

  @override
  String get translationSource => 'Source';

  @override
  String get translationDetect => 'Detect language';

  @override
  String get translationInputHint => 'Enter or paste text to translate';

  @override
  String get translationClear => 'Clear';

  @override
  String get translationResult => 'Translation';

  @override
  String get translationLanguage => 'Target language';

  @override
  String get translationChinese => 'Chinese';

  @override
  String get translationEnglish => 'English';

  @override
  String get translationJapanese => 'Japanese';

  @override
  String get translationKorean => 'Korean';

  @override
  String get translationFrench => 'French';

  @override
  String get translationGerman => 'German';

  @override
  String get translationSpanish => 'Spanish';

  @override
  String get translationOutputHint => 'Your translation will appear here';

  @override
  String get translationModel => 'Zora · Current chat model';

  @override
  String get translationCopy => 'Copy translation';

  @override
  String get translationConnecting => 'Connecting to plugin…';

  @override
  String get translationNoModel =>
      'Enable a chat model in Settings and try again.';

  @override
  String get translationDisconnected =>
      'Local Zora is disconnected. Check the connection and try again.';

  @override
  String get translationDenied =>
      'Could not verify plugin permissions. Restart or update Zora.';

  @override
  String get translationPrivacy => 'Privacy settings block the current model.';

  @override
  String get translationPaused => 'Zora is paused. Resume it in Security.';

  @override
  String get translationInvalid => 'Check the text length and target language.';

  @override
  String get translationQuota => 'Too many requests. Try again later.';

  @override
  String get translationInterrupted =>
      'Translation was interrupted. Try again.';

  @override
  String get translationTimeout =>
      'Request timed out. Check the local Agent version and the model connection.';

  @override
  String get translationStop => 'Stop';

  @override
  String get translationError =>
      'Translation failed. Check your model settings and try again.';

  @override
  String get translationShortcut => 'Press ⌘ / Ctrl + Enter to translate';

  @override
  String get translationCopied => 'Translation copied';

  @override
  String get translationSelected =>
      'Translation selected. Use your system shortcut to copy.';

  @override
  String get translationStopError => 'Could not stop translation. Try again.';

  @override
  String get translationBusy => 'Translating…';

  @override
  String get translationDone => 'Translation complete';

  @override
  String get translationStopped => 'Stopped. The partial translation was kept.';

  @override
  String get runMessageCopied => 'Message copied';

  @override
  String get runCopyFailed => 'Couldn’t copy. Try again.';

  @override
  String get runRemoteCommand => 'Encrypted remote command';

  @override
  String get runCopyMessage => 'Copy message';

  @override
  String get runStreaming => 'Streaming';

  @override
  String get runReasoningStream => 'Reasoning';

  @override
  String get runReasoned => 'Finished reasoning';

  @override
  String get runEncryptionVerified => 'Encryption verified';

  @override
  String get runRouting => 'Routing';

  @override
  String get runGenerateImageTitle => 'Image generation';

  @override
  String get runBlocked => 'Blocked by policy';

  @override
  String get runExecutionFailed => 'Execution failed';

  @override
  String get runExecuting => 'Running';

  @override
  String get runExecutionSuccess => '✓ Completed';

  @override
  String get runExecutingProgress => 'Running…';

  @override
  String get runToolResultPreview => 'Tool result preview';

  @override
  String get runStateDelta => 'State changes';

  @override
  String get runRecoverableError => 'Recoverable error';

  @override
  String get runPausedContext => 'Generation paused · Context preserved';

  @override
  String get runContinueGenerating => 'Resume generation';

  @override
  String get runCompleted => 'Completed';

  @override
  String get runCopy => 'Copy';

  @override
  String get runAwaitInput => 'Component allowed. Waiting for input.';

  @override
  String get runUploadImage => 'Upload image';

  @override
  String get runAttachFile => 'Attach file';

  @override
  String get runExitDirectImage => 'Exit image mode';

  @override
  String get runGenerateImage => 'Generate image';

  @override
  String get runCloseAddMenu => 'Close add menu';

  @override
  String get runAddMedia => 'Add files or images';

  @override
  String get runReading => 'Reading';

  @override
  String get runReady => 'Ready';

  @override
  String get runRemoveAttachment => 'Remove attachment';

  @override
  String get runReadingImage => 'Reading image';

  @override
  String get runRetryUpload => 'Retry upload';

  @override
  String get runCancelUpload => 'Cancel upload';

  @override
  String get runMessageHint =>
      'Ask a follow-up, paste a screenshot, or enter a multiline prompt…';

  @override
  String get runReturnToAttach => 'Return to the chat to add files';

  @override
  String get runDropFiles => 'Drop to attach';

  @override
  String get runPickOrDrop => 'Click or drop files here';

  @override
  String get runSupportedFormats => 'Supports PNG, JPG, WebP, MD and CSV';

  @override
  String get runFilePickerFailed =>
      'Can’t select files. Check file access permissions.';

  @override
  String get runPasteFailed => 'Couldn’t paste. Try again.';

  @override
  String get runReferenceFormats =>
      'Only PNG, JPEG and WebP references are supported. Remove other attachments.';

  @override
  String get runReferenceLimits => 'Use up to 4 reference images, 10 MB each.';

  @override
  String get runImagePromptRequired => 'Enter a prompt for your image.';

  @override
  String get runViewUploads => 'Please look at the images I uploaded.';

  @override
  String get runProcessUploads => 'Please help me with the files I uploaded.';

  @override
  String get runSkillChanged =>
      'The skill is unavailable or the input changed. Check and try again.';

  @override
  String get runSelectSkill => 'Select skill';

  @override
  String get runDirectImage => 'Image mode';

  @override
  String get runSendShortcut => 'Enter to send · Shift+Enter for a new line';

  @override
  String get runStop => 'Stop';

  @override
  String get runChatNotReady => 'Chat isn’t ready yet';

  @override
  String get runWaitForUploads =>
      'Wait for files to finish loading, or retry or remove failed attachments.';

  @override
  String get runUnnamedModel => 'Unnamed model';

  @override
  String get runSwitchModel => 'Switch this chat’s model';

  @override
  String get runSelectModel => 'Select model';

  @override
  String get runDefault => 'Default';

  @override
  String get runSending => 'Sending';

  @override
  String get runReceived => 'Received';

  @override
  String get runAwaitingConfirmation => 'Awaiting confirmation';

  @override
  String get runSendFailed => 'Send failed';

  @override
  String get runRequestRejected => 'Request rejected';

  @override
  String get runAguiStreaming => 'AG-UI streaming';

  @override
  String get runPaused => 'Paused';

  @override
  String get runFailed => 'Run failed';

  @override
  String get runCancelled => 'Cancelled';

  @override
  String get runConversation => 'Chat';

  @override
  String get runDetails => 'Chat details';

  @override
  String get runResume => 'Resume';

  @override
  String get runPause => 'Pause';

  @override
  String get runBackToDashboard => 'Back to dashboard';

  @override
  String get runZoom => 'Zoom in';

  @override
  String get runSaveOriginal => 'Save original';

  @override
  String get runCopyImage => 'Copy image';

  @override
  String get runRevealFolder => 'Show in folder';

  @override
  String get runScreenCaptured => 'Screenshot captured';

  @override
  String get runGeneratingImage => 'Generating image';

  @override
  String get runWaitingForImage => 'Waiting for image generation';

  @override
  String get runGeneratingImageProgress => 'Generating image…';

  @override
  String get runOpenFolder => 'Open folder';

  @override
  String get runClosePreview => 'Close preview';

  @override
  String get runImageMissing => 'Image file is missing or has moved';

  @override
  String get runImageCopied => 'Image copied to clipboard';

  @override
  String get runOriginalMissing =>
      'Can’t read the original. Check whether the file has moved.';

  @override
  String get runCopyImageFailed => 'Couldn’t copy image';

  @override
  String get runImageSaved => 'Image saved';

  @override
  String get runSaveFailed =>
      'Couldn’t save. Check the destination folder’s permissions.';

  @override
  String get runPasteMedia => 'Paste images or files';

  @override
  String get runAttachMethods => 'Drag, paste, or click to attach';

  @override
  String get runViewLarge => 'Click to enlarge';

  @override
  String get runEmptyImages => 'Images you send or generate will appear here';

  @override
  String get runGenerating => 'Generating…';

  @override
  String get runClickInsert => 'Click to insert';

  @override
  String get runImageUnavailable => 'Image unavailable';

  @override
  String get runNotLocal => 'Unavailable locally';

  @override
  String get runAttachmentReadFailed =>
      'Can’t read attachment. Check the file and access permissions.';

  @override
  String get runNoFileSelected => 'No file selected';

  @override
  String get runNoClipboardFiles =>
      'No usable images or files in the clipboard';

  @override
  String get runFileUnavailable =>
      'Can’t attach file. Make sure it exists and is readable.';

  @override
  String get runReject => 'Reject';

  @override
  String get runApprove => 'Approve';

  @override
  String get runEarlierMessages => 'Load earlier messages';

  @override
  String get runRetrySync => 'Retry sync';

  @override
  String get runReceivedPending => 'Received, waiting to run';

  @override
  String get runReplyInterrupted => 'Reply interrupted';

  @override
  String get runTaskCancelled => 'Task cancelled';

  @override
  String get runWaitingForEvents => 'Waiting for events…';

  @override
  String get runWaitingApproval => 'Awaiting approval';

  @override
  String get runProcessRunning => 'Running…';

  @override
  String get runApprovalNeeded => 'Your approval is required';

  @override
  String get runSensitiveRequest =>
      'The agent is requesting a sensitive action';

  @override
  String get runCopyTrace => 'Copy full trace JSON';

  @override
  String get runNoTrace => 'No trace data yet';

  @override
  String get runTraceHint =>
      'Select or start a chat to see routing, time to first token, tool timings and the trace waterfall.';

  @override
  String get runTotalDuration => 'Duration';

  @override
  String get runFirstTokenTime => 'First token';

  @override
  String get runModelTools => 'Model / Tools';

  @override
  String get runEventStream => 'Events';

  @override
  String get runRunning => 'Running';

  @override
  String get runCopySpan => 'Copy span details';

  @override
  String get runDebugNoChat =>
      'No chat selected. Workspace data is still available.';

  @override
  String get runFullJson => 'Full JSON';

  @override
  String get runCopyAll => 'Copy all';

  @override
  String get runClose => 'Close';

  @override
  String get runEvent => 'Event';

  @override
  String get runDebugFocus => 'What to check';

  @override
  String get runDebugChecklist =>
      'Connection · Chat ID and status · Event counts and types · Messages · Display order · Replay status';

  @override
  String get runCaptureTime => 'Captured';

  @override
  String get runSelectedChat => 'Selected chat';

  @override
  String get runNone => '(None)';

  @override
  String get runActiveRun => 'Active run';

  @override
  String get runTitle => 'Title';

  @override
  String get runRowStatus => 'Status in list';

  @override
  String get runEventCount => 'Events';

  @override
  String get runMessageCount => 'Messages';

  @override
  String get runCachedTimelines => 'Chats with cached timelines';

  @override
  String get runEventHistogram => 'Events by type';

  @override
  String get runNoEvents => 'No events';

  @override
  String get runNoSelectedRow =>
      'No chat selected or the chat isn’t in the list';

  @override
  String get runRawThread => 'Raw thread.list row (workspace)';

  @override
  String get runRawThreadHint =>
      'Compare this thread.list_response row with the sidebar and timeline.';

  @override
  String get runExecutions => 'Run history';

  @override
  String get runNoChatEvents => 'No events in this chat';

  @override
  String get runNoMessages =>
      'No aggregated messages (empty reducer message map)';

  @override
  String get runNoUiItems => 'No derived UI items';

  @override
  String get runOverview => 'Overview';

  @override
  String get runThreadRow => 'Chat row';

  @override
  String get runMessages => 'Messages';

  @override
  String get runUiItems => 'UI items';

  @override
  String get runSearchChats => 'Search chats…';

  @override
  String get runPlugins => 'Plugins';

  @override
  String get runManageSkills => 'Skills';

  @override
  String get runAutomations => 'Automations';

  @override
  String get runChatHistory => 'Chat history';

  @override
  String get runCoreChats => 'Zora chats';

  @override
  String get runCleanupTasks => 'Testing and cleanup';

  @override
  String get runSecurityApprovals => 'Security approvals';

  @override
  String get runOpeningSubscription => 'Opening subscription options…';

  @override
  String get runUpgradePlus => '💎 Upgrade to Plus';

  @override
  String get runRenameChat => 'Rename chat';

  @override
  String get runCancel => 'Cancel';

  @override
  String get runSave => 'Save';

  @override
  String get runUnnamedChat => 'Untitled chat';

  @override
  String get runConfirmDelete => 'Delete this chat?';

  @override
  String get runDeleteConfirm => 'Delete';

  @override
  String get runChatActions => 'Chat options';

  @override
  String get runSearchHistory => 'Search task history…';

  @override
  String get runRecentChats => 'Recent chats';

  @override
  String get runArchivedChats => 'Archived chats';

  @override
  String get runPinChat => 'Pin chat';

  @override
  String get runPinned => 'Pinned';

  @override
  String get runUnpinChat => 'Unpin chat';

  @override
  String get runRename => 'Rename';

  @override
  String get runExportMarkdown => 'Export Markdown';

  @override
  String get runExportUser => 'User';

  @override
  String get runExportEmpty => 'No saved text messages to export.';

  @override
  String get runExportFailed =>
      'Couldn’t export this chat. Check your connection and file permissions, then try again.';

  @override
  String get runArchiveChat => 'Archive chat';

  @override
  String get runUnarchiveChat => 'Unarchive chat';

  @override
  String get runDeleteConversation => 'Delete chat';

  @override
  String get galleryIcons => 'Icons';

  @override
  String get galleryIconsHint => '24 × 24 grid with rounded 1.8 px strokes';

  @override
  String get runDeleteChat => 'Delete chat';

  @override
  String get runToolStatusUnavailable => 'Can’t display tool status';

  @override
  String get runThinkingStillReceived =>
      'Reasoning was disabled but the model still returned it';

  @override
  String get runThinkingOff => 'Requested reasoning off';

  @override
  String get runThinkingOn => 'Requested reasoning on';

  @override
  String get runThinkingAuto => 'Automatic reasoning';

  @override
  String get runImageViaModel => 'Model routed · Image generation';

  @override
  String get runImageExplicit => 'Image mode · Chat model skipped';

  @override
  String get runManagementViaModel =>
      'Model routed · Self-management · Local execution';

  @override
  String get runManagementLocal => 'Local self-management · No model call';

  @override
  String get runHelpViaModel => 'Model routed · Local help';

  @override
  String get runHelpLocal => 'Local help · No model call';

  @override
  String get runRouteFailed => 'Routing failed · Please clarify your request';

  @override
  String get runConfirmRange => 'Model routed · Confirm the scope';

  @override
  String get runCheckedLocally => 'Local check · No model call';

  @override
  String get runAutoMatch => 'Auto';

  @override
  String get runModelRoute => 'Model routing';

  @override
  String get runChosenSkillUnavailable =>
      'The skill selected by the model is unavailable';

  @override
  String get runSkillUnavailable => 'Skill unavailable';

  @override
  String get runConfirmAction => 'Model routed · Confirm the action';

  @override
  String get runLocalConfirm => 'Local check · Confirm the action';

  @override
  String get runMockCommand => 'Mock model · Explicit command';

  @override
  String get runMockChat => 'Mock model · Chat only';

  @override
  String get runRouteFallback => 'Routing failed · Using fallback';

  @override
  String get runInjectionNotice =>
      'Possible prompt injection detected. The content was isolated as untrusted data.';

  @override
  String get runInjectionTitle => 'Possible prompt injection';

  @override
  String get runCloudModel => 'Cloud model';

  @override
  String get runMultipleSkills =>
      'Multiple skills matched. Select one to continue.';

  @override
  String get runNoImagePreview => 'No image available to preview';

  @override
  String get runApproved => 'Approved';

  @override
  String get runDenied => 'Rejected';

  @override
  String get runExpired => 'Approval expired';

  @override
  String get runApprovalHandled => 'Approval handled';

  @override
  String get runTraceRoute => 'Task routing';

  @override
  String get runTraceLocal => 'Local execution';

  @override
  String get runTraceHybrid => 'Model routing · Local execution';

  @override
  String get runTraceApproval => 'Human approval';

  @override
  String get runTool => 'Tool';

  @override
  String get runSkill => 'Skill';

  @override
  String get runRuntimeError => 'Runtime error';

  @override
  String get runUnsupported => 'Unsupported on this platform';

  @override
  String get runEmptyMessage => '(Empty message)';

  @override
  String get runOneSecondAgo => '1s ago';

  @override
  String get runJustNow => 'Just now';

  @override
  String get runSendError => 'Couldn’t send. Check your connection.';

  @override
  String get runNotCreated => 'The run wasn’t created. Please resend.';

  @override
  String get runRejected => 'Request rejected.';

  @override
  String get runSyncPending => 'The outcome is unknown. Syncing…';

  @override
  String get runDisconnectedSync =>
      'Disconnected. Results will sync after reconnection.';

  @override
  String get runLocal => 'Local';

  @override
  String get runExecutionTurn => 'Run turn';

  @override
  String get runReasoningEncrypted => 'Reasoning (encrypted)';

  @override
  String get runPolicyViolation => 'Policy violation';

  @override
  String get runInjectionHint => 'Possible prompt injection';

  @override
  String get runDebugTerminal => 'Finished';

  @override
  String get runDebugApprovals => 'Pending approvals';

  @override
  String get runDebugThreads => 'Workspace chats';

  @override
  String get runSpanDetails => 'Span details';

  @override
  String get runExpiredBadge => 'Expired';

  @override
  String get runTimeLabel => 'Time';

  @override
  String get runRiskHigh => 'High risk';

  @override
  String get runRiskLow => 'Low risk';

  @override
  String get runRiskMedium => 'Medium risk';

  @override
  String get runRiskCritical => 'Critical risk';

  @override
  String get runRemoteElevation => 'Remote escalation';

  @override
  String runReasonedTime(Object time) {
    return 'Reasoned for $time';
  }

  @override
  String runExecutionTime(Object time) {
    return '✓ Completed ($time)';
  }

  @override
  String runFailedTime(Object time) {
    return 'Run failed · $time';
  }

  @override
  String runModelChanged(Object model) {
    return '✦ Switched this chat to $model';
  }

  @override
  String runA2uiRejected(Object component, Object error) {
    return 'A2UI rejected unregistered component “$component” ($error)';
  }

  @override
  String runA2uiComponent(Object component) {
    return 'A2UI component · $component';
  }

  @override
  String runReadRetry(Object file) {
    return 'Couldn’t read $file. Click to retry.';
  }

  @override
  String runPreview(Object name) {
    return 'Preview $name';
  }

  @override
  String runZoomImage(Object name) {
    return 'Enlarge $name';
  }

  @override
  String runInsertImage(Object name) {
    return 'Insert $name';
  }

  @override
  String runSwitchToModel(Object name) {
    return 'Switch chat model · $name';
  }

  @override
  String runChatMedia(Object count) {
    return 'Chat media ($count)';
  }

  @override
  String runGeneratePercent(Object percent) {
    return 'Generating $percent%';
  }

  @override
  String runAttachments(Object count) {
    return 'Attachments ($count)';
  }

  @override
  String runStarted(Object time) {
    return 'Started · $time';
  }

  @override
  String runWaterfall(Object count) {
    return 'Span waterfall ($count)';
  }

  @override
  String runMemories(Object count) {
    return 'Memories recalled: $count';
  }

  @override
  String runCompactions(Object count) {
    return 'Compactions: $count';
  }

  @override
  String runCopied(Object label) {
    return 'Copied $label';
  }

  @override
  String runSnapshotFailed(Object error) {
    return 'Snapshot failed: $error';
  }

  @override
  String runDebugFailed(Object error) {
    return 'Couldn’t open diagnostics: $error';
  }

  @override
  String runDeleteWarning(Object title) {
    return 'Permanently delete “$title” and all its messages and events?\nThis can’t be undone.';
  }

  @override
  String runInjectionRule(Object rule, Object text) {
    return 'Rule $rule matched “$text”. The text was isolated as data and the run continued.';
  }

  @override
  String runPrivacyBlocked(Object mode) {
    return 'Blocked by privacy policy ($mode)';
  }

  @override
  String runPrivacyMessage(Object model) {
    return 'Your privacy settings prevent sharing context with $model.';
  }

  @override
  String runSkillActivated(Object name) {
    return 'Skill activated · $name';
  }

  @override
  String runSkillScore(Object score) {
    return 'Match score: $score%';
  }

  @override
  String runModelSkill(Object skill) {
    return 'Model-selected skill · $skill';
  }

  @override
  String runImagesCreated(Object count, Object meta) {
    return 'Generated $count images$meta';
  }

  @override
  String runMatch(Object score) {
    return '$score% match';
  }

  @override
  String runRoutingModel(Object name) {
    return 'Routing model · $name';
  }

  @override
  String runTraceContext(Object used, Object total) {
    return 'Context $used / $total';
  }

  @override
  String runTraceMemory(Object count) {
    return 'Memories recalled ($count)';
  }

  @override
  String runMinutesAgo(Object count) {
    return '${count}m ago';
  }

  @override
  String runHoursAgo(Object count) {
    return '${count}h ago';
  }

  @override
  String runTraceStep(Object name) {
    return 'Step · $name';
  }

  @override
  String runTraceModel(Object name) {
    return 'Model · $name';
  }

  @override
  String runTraceContextStrategy(Object name) {
    return 'Context · $name';
  }

  @override
  String runStepNumber(Object step) {
    return 'Step $step';
  }

  @override
  String runJsonEncodeFailed(Object error) {
    return 'Couldn’t encode JSON: $error';
  }

  @override
  String runToolSteps(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tool steps',
      one: '1 tool step',
    );
    return '$_temp0';
  }

  @override
  String runSteps(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Execution · $count steps',
      one: 'Execution · 1 step',
    );
    return '$_temp0';
  }

  @override
  String get deviceControl => 'Controller';

  @override
  String get deviceWebControl => 'Web controller';

  @override
  String deviceDesktopControl(String platform) {
    return '$platform controller';
  }

  @override
  String get settingsEndpointSaveError =>
      'Could not save the Agent Runtime address.';

  @override
  String get settingsFileAccessHint =>
      'Check file access permissions and try again.';

  @override
  String settingsProbeLatency(String ms) {
    return 'Test passed · $ms ms';
  }

  @override
  String get settingsOpenAiImage => 'OpenAI Image';

  @override
  String get settingsMiniMaxImage => 'MiniMax Image';

  @override
  String get settingsMockImage => 'Mock Local Image';

  @override
  String settingsOperationErrorCode(String message, String code) {
    return '$message ($code)';
  }

  @override
  String get skillNoDeclaredTriggers => 'No triggers declared';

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
  String get translationUnregisteredPlugin => 'This plugin is not registered.';

  @override
  String get runTraceJson => 'trace JSON';

  @override
  String runTraceSpanId(String id) {
    return 'Span: $id';
  }

  @override
  String runTraceParentId(String id) {
    return 'Parent: $id';
  }

  @override
  String get runArguments => 'Arguments';

  @override
  String runRevision(int revision) {
    return 'Revision $revision';
  }

  @override
  String runChangeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes',
      one: '1 change',
    );
    return '$_temp0';
  }

  @override
  String runTimeMs(String duration) {
    return '${duration}ms';
  }

  @override
  String runTimeSeconds(String duration) {
    return '${duration}s';
  }

  @override
  String runTimeMinutes(int minutes, int seconds) {
    return '${minutes}m ${seconds}s';
  }

  @override
  String runCalendarDate(int month, int day) {
    return '$month/$day';
  }

  @override
  String runTraceFirstToken(String time) {
    return 'First token · $time';
  }

  @override
  String runTraceTokens(int before, int after) {
    return '$before → $after tokens';
  }

  @override
  String get runTraceCompact => 'Compaction';

  @override
  String get runTraceMicro => 'Light compaction';

  @override
  String get runTraceSummary => 'Rolling summary';

  @override
  String get runTraceUnchanged => 'No compaction';

  @override
  String get runSimpleTask => 'Simple task';

  @override
  String get runComplexTask => 'Complex task';

  @override
  String runOtherThinking(String mode) {
    return 'Reasoning: $mode';
  }

  @override
  String get runLocalOnly => 'This device only';

  @override
  String get runAllowLan => 'Local network allowed';

  @override
  String get runAllowCloud => 'Cloud allowed';

  @override
  String get runQueue => 'Queued';

  @override
  String get runAwaitingInput => 'Waiting for input';

  @override
  String get runYes => 'Yes';

  @override
  String get runNo => 'No';

  @override
  String runEventSequence(String sequence) {
    return 'Event $sequence';
  }

  @override
  String get runReplayed => 'Replayed';

  @override
  String runEventMetadata(String id, String source, String time) {
    return 'ID: $id · Source: $source · Time: $time';
  }

  @override
  String get runUnknownComponent => 'Unknown component';

  @override
  String get runComponentBlocked => 'Component not allowed';

  @override
  String get runAttachmentImage => 'Image';

  @override
  String get runAttachmentFile => 'File';

  @override
  String get runStep => 'Step';

  @override
  String get runState => 'State';

  @override
  String get galleryShowcase => 'Zora Sage components';

  @override
  String get galleryInteraction => 'Interactive examples';

  @override
  String get galleryWidgets => 'Widgets';

  @override
  String get galleryVoice => 'Voice input';

  @override
  String get galleryDefault => 'Default state';

  @override
  String get galleryShell => 'App shell';

  @override
  String get galleryResponsive => 'Responsive shell';

  @override
  String get galleryAdaptive => 'Adaptive layout';

  @override
  String get galleryTitle => 'Common components · Zora Sage UI Kit';

  @override
  String get galleryReset => 'Reset interactions';

  @override
  String get galleryLocal => 'Local sandbox';

  @override
  String get galleryAll => 'All events';

  @override
  String get galleryOverview => 'Overview';

  @override
  String get galleryPrimary => 'Primary';

  @override
  String get gallerySecondary => 'Secondary';

  @override
  String get galleryOutline => 'Outline';

  @override
  String get galleryGhost => 'Ghost';

  @override
  String get galleryDanger => 'Delete';

  @override
  String get galleryButtons => '1. Buttons';

  @override
  String get galleryButtonsHint =>
      'Use pill buttons for primary actions and secondary or outline buttons for supporting actions. Disabled buttons use 45% opacity.';

  @override
  String get galleryVariants => 'Variants';

  @override
  String get gallerySizes => 'Sizes, icons and states';

  @override
  String get gallerySmall => 'Small';

  @override
  String get galleryWithIcon => 'With icon';

  @override
  String get galleryIconButton => 'Icon button';

  @override
  String get galleryInactive => 'Disabled';

  @override
  String get galleryInputs => '2. Inputs and selection';

  @override
  String get galleryInputsHint =>
      'Inputs have a 12 px corner radius. Search fields are pill shaped. The border highlights on focus.';

  @override
  String get galleryInput => 'Default input';

  @override
  String get galleryWorkspace => 'Enter a workspace name or path…';

  @override
  String get galleryPathHint => 'Accepts relative paths and local directories';

  @override
  String get galleryValidation => 'Validation error';

  @override
  String get galleryPort => 'Enter a port between 1 and 65535';

  @override
  String get galleryDropdown => 'Dropdown';

  @override
  String get galleryRecommended => 'Recommended';

  @override
  String get galleryGeneral => 'General chat';

  @override
  String get galleryInference => 'Local inference';

  @override
  String get gallerySearchLabel => 'Search and disabled fields';

  @override
  String get gallerySearch => 'Search skills, commands or files…';

  @override
  String get galleryReadOnlyConfig =>
      'Read-only configuration (127.0.0.1:4190)';

  @override
  String get galleryMultiline => 'Multiline input';

  @override
  String get galleryMultilineHint =>
      'Enter a command or paste logs. Press Shift + Enter for a new line…';

  @override
  String get galleryControls => '3. Controls';

  @override
  String get galleryControlsHint =>
      'Selected controls use the primary theme color.';

  @override
  String get gallerySwitch => 'Switches';

  @override
  String get galleryDisabled => 'Disabled';

  @override
  String get galleryCheckbox => 'Checkboxes';

  @override
  String get galleryAutoApprove => 'Auto-approve';

  @override
  String get galleryKeepLogs => 'Keep logs';

  @override
  String get galleryLocked => 'Locked';

  @override
  String get galleryRadio => 'Radio buttons';

  @override
  String get galleryCloud => 'Cloud container';

  @override
  String get galleryReadOnly => 'Read only';

  @override
  String get galleryBadges => '4. Badges and chips';

  @override
  String get galleryBadgesHint =>
      'Badges indicate status. Select a chip to change the filter.';

  @override
  String get galleryStatus => 'Status badges';

  @override
  String get galleryNormal => 'Healthy';

  @override
  String get galleryRejected => 'High risk blocked';

  @override
  String get galleryAnalysis => 'Read-only analysis';

  @override
  String get galleryChips => 'Filter and removable chips';

  @override
  String get galleryTool => 'Tool call';

  @override
  String get galleryApproval => 'Manual approval';

  @override
  String get galleryTabs => '5. Segments and tabs';

  @override
  String get galleryTabsHint =>
      'Use segments to change views and underlined tabs to group related content.';

  @override
  String get gallerySegments => 'Segmented control';

  @override
  String get galleryParameters => 'Parameters';

  @override
  String get galleryLogs => 'Logs';

  @override
  String get galleryUnderlined => 'Underlined tabs';

  @override
  String get galleryInstalled => 'Installed (4)';

  @override
  String get galleryPending => 'Pending (7)';

  @override
  String get galleryDiscover => 'Discover';

  @override
  String get galleryAlerts => '6. Alerts and popovers';

  @override
  String get galleryAlertsHint =>
      'Popover menus have no arrow. Inline alerts distinguish information, success and risk.';

  @override
  String get galleryIndexed =>
      'Local workspace index synced. 18 files are available.';

  @override
  String get galleryConfirmation =>
      'A high-risk shell command requires approval before it can run.';

  @override
  String get galleryRisk => 'Risk warning';

  @override
  String get galleryPreview => 'This preview does not run commands.';

  @override
  String get galleryView => 'View';

  @override
  String get galleryProgress => 'Vector indexing';

  @override
  String get galleryOpenMenu => 'Open menu';

  @override
  String get galleryCamera => 'Take a photo';

  @override
  String get galleryPhotos => 'Choose a photo';

  @override
  String get galleryAttachment => 'Choose a file';

  @override
  String get galleryMenu => 'Popover menu';

  @override
  String appWebDocument(String id) {
    return 'Document $id';
  }

  @override
  String get appWebRelease => 'Unload background views';

  @override
  String appWebStatus(String ids, String duration) {
    return 'Resident $ids   Loaded in $duration ms';
  }

  @override
  String get appLocalNetwork =>
      'Zora needs local network access to connect to the desktop app on the same Wi-Fi network.';

  @override
  String get runtimeHostWebSocket =>
      'Please connect to Zora Agent via WebSocket.';

  @override
  String runtimeHostNoRoute(String path) {
    return 'No route for $path';
  }

  @override
  String get runtimeHostInvalidCommand => 'Invalid command format';

  @override
  String get runtimeHostThreadBusy =>
      'A task is already running in this chat. Wait for it to finish.';

  @override
  String get runtimeHostThreadDeleted =>
      'This chat was deleted. Send your message in a new chat.';

  @override
  String get runtimeHostDuplicateRun => 'A run with this ID already exists.';

  @override
  String get runtimeHostNotAuthenticated =>
      'Connect and authenticate this device first.';

  @override
  String get runtimeHostLocalAdmin =>
      'Perform this action on the local desktop.';

  @override
  String get runtimeHostRemote => 'Submit the task through a paired device.';

  @override
  String get runtimeHostPairInput =>
      'A pairing code and client ID are required.';

  @override
  String get runtimeHostPairRequired => 'Pair this device first.';

  @override
  String get runtimeHostTarget => 'The destination device does not match.';

  @override
  String get runtimeHostExpired => 'The remote command expired.';

  @override
  String get runtimeHostVerify =>
      'Unable to verify the remote command. Check device pairing.';

  @override
  String get runtimeHostUnsupported =>
      'This device does not support that remote command.';

  @override
  String runtimeReplayVersion(String version) {
    return 'Unsupported replay_version: $version';
  }

  @override
  String get runtimeReplayRange =>
      'through_seq must cover from_seq or describe an empty history';

  @override
  String runtimeReplayRunMissing(String id) {
    return 'Run not found: $id';
  }

  @override
  String runtimeReplayInvalidEnd(num end, num latest) {
    return 'Invalid through_seq ($end) for high_watermark ($latest)';
  }

  @override
  String runtimeReplayAhead(num start, num latest) {
    return 'from_seq ($start) is ahead of high_watermark ($latest)';
  }

  @override
  String runtimeReplayGap(num seq) {
    return 'History gap before seq $seq';
  }

  @override
  String runtimeReplayMissing(num expected, num actual) {
    return 'Missing sequence $expected before $actual';
  }

  @override
  String runtimeReplayDecode(num seq) {
    return 'Cannot decode event_log sequence $seq';
  }

  @override
  String runtimeHostApprovalRun(String id) {
    return 'No active run found for approval_id: $id';
  }

  @override
  String runtimeHostApprovalTool(String id) {
    return 'No pending tool call for approval $id';
  }

  @override
  String get runtimeHostDenied => 'User denied execution permission.';

  @override
  String runtimeHostCannotPause(String status) {
    return 'Cannot pause a run in state $status';
  }

  @override
  String get runtimeHostToolRunning => 'Cannot pause while a tool is running';

  @override
  String get runtimeHostFailure => 'Command processing failed';

  @override
  String get runtimeHostOutcome => 'Could not verify command outcome';

  @override
  String get runtimeHostDesktopSkills => 'Manage skills from the desktop app.';

  @override
  String get runtimeHostThreadTitle => 'Invalid thread_id or title';

  @override
  String get runtimeHostThreadExists => 'Thread already exists';

  @override
  String get runtimeHostThreadId => 'Invalid thread_id';

  @override
  String get runtimeHostThreadMissing => 'Thread not found';

  @override
  String get runtimeHostTitleRequired => 'Title is required';

  @override
  String get runtimeHostCursorLimit => 'Invalid before_id or limit';

  @override
  String get runtimeHostCursor => 'Invalid before_id';

  @override
  String get runtimeHostDesktopManagement =>
      'Use Zora Self-Management on the local desktop.';

  @override
  String get runtimeHostRunId => 'Invalid run_id';

  @override
  String get runtimeHostRunMissing => 'Run not found';

  @override
  String get runtimeHostRunEnded => 'Run has ended';

  @override
  String get runtimeHostModelId => 'Invalid model_id';

  @override
  String get runtimeHostIdRequired => 'id required';

  @override
  String get runtimeHostApprovalInvalid => 'Invalid approval request';

  @override
  String get runtimeHostApprovalMissing => 'No matching pending approval';

  @override
  String get runtimeHostDesktopApproval =>
      'Approve history cleanup on the local desktop.';

  @override
  String runtimeHostFieldInvalid(String field) {
    return '$field is invalid';
  }

  @override
  String runtimeHostModelMissing(String id) {
    return 'Model $id was not found';
  }

  @override
  String runtimeHostCannotResume(String status) {
    return 'Cannot resume a run in state $status';
  }

  @override
  String get runtimeAgentEmpty => '(The model returned no text.)';

  @override
  String get runtimeAgentUploadedImage => 'Please review the image I uploaded.';

  @override
  String get runtimeAgentImageRequest => '[Image generation request]';

  @override
  String get runtimeAgentSkillInvalid =>
      'The skill was disabled or its files could not be verified.';

  @override
  String get runtimeAgentManagementOff =>
      'Zora Self-Management is unavailable for this message. Enable it under Skills, then select it or turn on automatic matching.';

  @override
  String get runtimeAgentPaused => 'Execution is paused. No action was taken.';

  @override
  String get runtimeAgentUnrecognized =>
      'The model could not determine what you wanted. Specify the target or try again. No action was taken.';

  @override
  String get runtimeAgentRouteInvalid =>
      'The model\'s routing response was invalid. No action was taken.';

  @override
  String get runtimeAgentScope =>
      'Please specify the target and scope. No action was taken.';

  @override
  String get runtimeAgentUnavailable =>
      'This skill is unavailable. Check its settings or select a skill manually.';

  @override
  String get runtimeAgentDesktopOnly =>
      'Enable and select Zora Self-Management on the local desktop, then send a single text request.';

  @override
  String get runtimeAgentSkillChanged =>
      'The selected skill was disabled or changed. Select it again.';

  @override
  String get runtimeAgentManual => 'Selected manually';

  @override
  String get runtimeAgentMatched => 'Matched by the model';

  @override
  String get runtimeAgentCommand => 'Explicit command';

  @override
  String get runtimeAgentSkillLong =>
      'The skill instructions are too long. Shorten them and try again.';

  @override
  String get runtimeAgentSkillStale => 'The skill changed. Try again.';

  @override
  String get runtimeAgentSkillCancelled =>
      'The skill was disabled. Actions already taken will not be undone automatically.';

  @override
  String get runtimeAgentSkillLoad =>
      'The skill could not be loaded. Check its files and import it again.';

  @override
  String get runtimeToolRunning => 'Running';

  @override
  String get runtimeToolDenied => 'Denied';

  @override
  String get runtimeToolFailed => 'Failed';

  @override
  String get runtimeToolCancelled => 'Stopped';

  @override
  String get runtimeHistoryHelp =>
      'Zora Self-Management counts or clears completed conversations and those interrupted by a restart, based on their last update. Use /status to check status, /history preview 1 month to count conversations, or /history delete 1 month to request deletion. Permanent deletion requires confirmation on the local desktop.';

  @override
  String get runtimeHistoryScope =>
      'Specify whether to count or delete conversations and give a time range. Filters apply only to the last update time. No action was taken.';

  @override
  String get runtimeHistoryExpired =>
      'The agent restarted. Preview and confirm the scope again.';

  @override
  String get runtimeHistoryRequiresLocal =>
      'A valid request from the local self-management skill is required.';

  @override
  String get runtimeHistoryUnapproved => 'Deletion was not approved.';

  @override
  String get runtimeHistoryDesktop =>
      'Manage conversations on the desktop where Zora is running.';

  @override
  String get runtimeHistoryCancelled =>
      'Cleanup cancelled. No conversations were deleted.';

  @override
  String get runtimeHistoryFailed =>
      'Self-management could not finish. Check permissions and whether the skill is enabled.';

  @override
  String get runtimeHistoryRange =>
      'Specify a time range, such as “Count conversations older than 30 days” or “Delete conversations older than one month”. You will be asked to confirm before deletion.';

  @override
  String get runtimeHistoryName => 'Zora Self-Management';

  @override
  String get runtimeHistoryDescription =>
      'Check Zora’s status and count or clear local conversations by last update time. Cleanup requires approval and preserves long-term memory and user files.';

  @override
  String get runtimeOrganizerName => 'File Organizer';

  @override
  String get runtimeOrganizerDescription =>
      'Suggest categories for a pasted list of files without accessing or moving them.';

  @override
  String runtimeHistoryPending(num n) {
    return '$n awaiting approval';
  }

  @override
  String runtimeHistoryActive(num n) {
    return '$n still active';
  }

  @override
  String runtimeHistoryRetained(String groups) {
    return 'Protected conversations kept ($groups). ';
  }

  @override
  String runtimeHistoryDeleted(num count, String skipped, String retained) {
    return 'Permanently deleted $count conversations. $skipped${retained}Long-term memory, audit records and user files were kept.';
  }

  @override
  String runtimeHistoryStatus(num total, num pending, num enabled, num skills) {
    return 'Zora is running locally. Conversations including this one: $total. Pending approvals: $pending. Enabled skills: $enabled/$skills.';
  }

  @override
  String runtimeHistoryBefore(String date) {
    return 'last updated before $date';
  }

  @override
  String runtimeHistoryBreakdown(num finished, num interrupted) {
    return ' ($finished finished, $interrupted interrupted before restart)';
  }

  @override
  String runtimeHistoryPreview(
    String scope,
    num count,
    String breakdown,
    String retained,
  ) {
    return 'Eligible conversations $scope: $count$breakdown. ${retained}Preview only. No conversations were deleted.';
  }

  @override
  String runtimeHistoryNone(String scope, String retained) {
    return 'No eligible conversations were $scope. $retained';
  }

  @override
  String runtimeHistoryConfirm(num count, String scope, String breakdown) {
    return 'Permanently delete $count conversations $scope$breakdown? Only the last update time is checked. Titles and content are ignored. The current conversation, active tasks and tasks awaiting approval are excluded. This cannot be undone.';
  }

  @override
  String runtimeToolRequest(String name) {
    return 'The agent wants to use $name';
  }

  @override
  String runtimeAgentEpisode(String text, String tools, String summary) {
    return 'Completed “$text” using [$tools]: $summary';
  }

  @override
  String get runtimeSkillUnsupported => 'Unsupported skill command.';

  @override
  String get runtimeSkillDesktop => 'Manage skills on the local desktop.';

  @override
  String get runtimeSkillInvalidCommand => 'Invalid command ID.';

  @override
  String get runtimeSkillDuplicate => 'This command ID has already been used.';

  @override
  String get runtimeSkillError =>
      'Check the skill format, directory and version, then try again.';

  @override
  String get runtimeSkillUnavailable => 'Unavailable';

  @override
  String get runtimeSkillPlatform => 'This platform is unsupported.';

  @override
  String get runtimeSkillCritical => 'Critical permissions are unsupported.';

  @override
  String get runtimeSkillFile => 'Unsupported file type or size.';

  @override
  String get runtimeSkillFileChanged => 'The file changed. Select it again.';

  @override
  String get runtimeSkillRead => 'Could not read the skill file.';

  @override
  String get runtimeSkillYamlMissing => 'SKILL.md needs a valid YAML header.';

  @override
  String get runtimeSkillYamlInvalid =>
      'Could not parse the YAML header in SKILL.md.';

  @override
  String get runtimeSkillHeader =>
      'Check the name and description in SKILL.md. The name must match the folder.';

  @override
  String get runtimeSkillNoInstructions =>
      'Skill instructions cannot be empty.';

  @override
  String get runtimeSkillDirectoryMissing => 'The version folder is missing.';

  @override
  String get runtimeSkillEntry => 'Invalid entry point.';

  @override
  String get runtimeSkillEntryPath => 'Unsafe entry path.';

  @override
  String get runtimeSkillEntryEmpty => 'The skill entry file is empty.';

  @override
  String get runtimeSkillFolder => 'Select a regular folder.';

  @override
  String get runtimeSkillLocalFolder => 'Select a local skill folder.';

  @override
  String get runtimeSkillDepth => 'The skill directory is nested too deeply.';

  @override
  String get runtimeSkillFilename => 'Unsafe file name.';

  @override
  String get runtimeSkillPaths =>
      'Duplicate paths or too many files in the package.';

  @override
  String get runtimeSkillLinks =>
      'Links and paths outside the folder are not allowed.';

  @override
  String get runtimeSkillSize => 'SKILL.md is missing or too large.';

  @override
  String get runtimeSkillResources =>
      'The instructions reference bundled resources that require integration.';

  @override
  String get runtimeSkillManifest => 'Invalid built-in skill manifest.';

  @override
  String get runtimeSkillIntegrity => 'Could not verify a built-in skill.';

  @override
  String get runtimeSkillMissing => 'A built-in skill is missing.';

  @override
  String get runtimeSkillIncomplete =>
      'The built-in skill manifest is incomplete.';

  @override
  String get runtimeSkillMetadata => 'Invalid metadata.';

  @override
  String get runtimeSkillCorrupt => 'Skill information is damaged.';

  @override
  String get runtimeSkillManagedDirectory =>
      'The managed folder is unavailable.';

  @override
  String get runtimeSkillInvalid => 'Invalid manifest or entry point.';

  @override
  String get runtimeSkillNotFound => 'Skill not found. Refresh the list.';

  @override
  String get runtimeSkillRefresh => 'The skill changed. Refresh the list.';

  @override
  String get runtimeSkillVersion => 'The version changed. Refresh the list.';

  @override
  String get runtimeSkillEnable => 'The skill is unavailable or disabled.';

  @override
  String get runtimeSkillRescan => 'The skill contents changed. Scan again.';

  @override
  String get runtimeSkillFix => 'Resolve the skill issue first.';

  @override
  String get runtimeSkillLimit => 'Too many previews. Try again later.';

  @override
  String get runtimeSkillAbsolute => 'Select an absolute path.';

  @override
  String get runtimeSkillOriginal => 'Select the original skill folder.';

  @override
  String get runtimeSkillReserved =>
      'This ID is reserved for a built-in skill.';

  @override
  String get runtimeSkillOrigin =>
      'A skill with this name comes from another folder.';

  @override
  String get runtimeSkillFixConflict => 'Resolve the ID conflict first.';

  @override
  String get runtimeSkillExpired =>
      'This preview expired. Select the skill again.';

  @override
  String get runtimeSkillStale => 'The skill changed. Preview it again.';

  @override
  String get runtimeSkillCopy => 'Could not verify the managed copy.';

  @override
  String get runtimeSkillRollback => 'The selected version is unavailable.';

  @override
  String get runtimeSkillDependencies =>
      'The version is damaged or has missing dependencies.';

  @override
  String get runtimeSkillUninstall => 'Only managed skills can be uninstalled.';

  @override
  String get runtimeSkillConflict => 'Skill ID conflict.';

  @override
  String get runtimeSkillGone => 'The skill is missing or damaged.';

  @override
  String get runtimeSkillMigrate =>
      'Import the original folder to confirm migration.';

  @override
  String get runtimeSkillReimport =>
      'The files changed or are damaged. Import the skill again.';

  @override
  String runtimeSkillTrigger(String trigger) {
    return 'Matched trigger “$trigger”';
  }

  @override
  String runtimeSkillMissingTool(String name) {
    return 'Missing tool: $name';
  }

  @override
  String runtimeSkillRestrictedTool(String name) {
    return 'Only the built-in self-management skill can use $name.';
  }

  @override
  String runtimeSkillEnvironment(String value) {
    return 'Verify environment requirements: $value';
  }

  @override
  String get runtimeListSeparator => ', ';

  @override
  String get runtimeImageMissing =>
      'Add and enable an image model under Settings → Models → Image Generation.';

  @override
  String get runtimeImageAttachments =>
      'Direct image generation accepts only image attachments. Remove other files.';

  @override
  String get runtimeImageLimit =>
      'Use up to four reference images per request.';

  @override
  String get runtimeImageQwen =>
      'This Qwen image model does not support reference images. Switch to Qwen-Image-Edit or Qwen-Image-2.0.';

  @override
  String get runtimeImageGemini =>
      'This Gemini-compatible endpoint or Imagen model does not accept reference images. Use the native Gemini image endpoint.';

  @override
  String get runtimeImageMinimax =>
      'This MiniMax text-to-image endpoint does not accept general reference images.';

  @override
  String get runtimeImageMock =>
      'The mock image model cannot process reference images. Switch image models.';

  @override
  String get runtimeImageOpenai =>
      'This image endpoint does not accept reference images. Switch to a model that supports image editing.';

  @override
  String get runtimeImageConflict => 'Specify either size or aspectRatio.';

  @override
  String get runtimeImageDimensions => 'Use WIDTHxHEIGHT for size.';

  @override
  String get runtimeImageQualityType => 'quality must be a string.';

  @override
  String get runtimeModelParameters => 'Parameters must be an object.';

  @override
  String get runtimeModelDimensions =>
      'Image width and height must each be between 64 and 16384 pixels.';

  @override
  String get runtimeModelCount => 'Image count';

  @override
  String get runtimeModelSizeHint => 'Width x height, for example 1024x1024';

  @override
  String get runtimeModelEffortHint => 'Applies only when thinking is enabled';

  @override
  String get runtimeMockResult => 'Summarizing the tool result.';

  @override
  String get runtimeMockReply => 'Preparing a reply with the local mock model.';

  @override
  String runtimeImageTooLarge(num n) {
    return 'Reference image $n exceeds 10 MB.';
  }

  @override
  String runtimeImageUpload(num n) {
    return 'Reference image $n is unavailable. Upload it again from this device.';
  }

  @override
  String runtimeImageRead(num n) {
    return 'Cannot read reference image $n. Upload it again.';
  }

  @override
  String runtimeImageFile(num n) {
    return 'Reference image $n must be a file of 10 MB or less.';
  }

  @override
  String runtimeImageFormat(num n) {
    return 'Invalid reference image $n. Use a PNG, JPEG or WebP file of 10 MB or less.';
  }

  @override
  String runtimeImageQwenLimit(num n) {
    return 'The current Qwen model supports up to $n reference images.';
  }

  @override
  String runtimeImageQwenFailed(num status) {
    return 'Qwen image editing failed (HTTP $status).';
  }

  @override
  String runtimeImagePrivacy(String mode, String endpoint) {
    return 'Privacy mode $mode blocks the image endpoint ($endpoint).';
  }

  @override
  String runtimeImageLocal(String endpoint) {
    return 'Privacy mode local_only blocks non-local endpoints ($endpoint).';
  }

  @override
  String runtimeImageLan(String endpoint) {
    return 'Privacy mode allow_lan blocks public endpoints ($endpoint).';
  }

  @override
  String runtimeImageExact(String size, String choices) {
    return 'This model cannot guarantee an exact size of $size. Available options: $choices.';
  }

  @override
  String runtimeModelVision(String model, num status, String detail) {
    return 'The model \"$model\" does not accept images. Switch to a vision model and try again. (HTTP $status: $detail)';
  }

  @override
  String runtimeModelUnknown(String key, String choices) {
    return 'Unsupported parameter $key. Available parameters: $choices.';
  }

  @override
  String runtimeModelInteger(String key, num min, num max) {
    return '$key must be an integer between $min and $max.';
  }

  @override
  String runtimeModelString(String key) {
    return '$key must be a string.';
  }

  @override
  String runtimeModelEnum(String key, String choices) {
    return 'Available values for $key: $choices.';
  }

  @override
  String runtimeMockFailed(String result) {
    return '[Mock] Tool failed: $result';
  }

  @override
  String runtimeMockCompleted(String result) {
    return '[Mock] Task completed.\n$result';
  }

  @override
  String runtimeMockTool(String name) {
    return 'Calling $name.';
  }

  @override
  String runtimeMockMessage(String text) {
    return '[Mock Response] This is a simulated reply to “$text”, streamed by Zora’s local mock model.';
  }

  @override
  String get runtimeAgentNoInput => 'Run requires user input';

  @override
  String get runtimeAgentNoMessage => 'Missing open assistant message';

  @override
  String get runtimeAgentLimit => 'Budget exceeded';

  @override
  String get runtimeAgentDenied =>
      'Tool call outside the current turn\'s permitted scope';

  @override
  String get runtimeAgentModelFailed => 'Model inference failed';

  @override
  String get runtimeAgentToolTrigger =>
      'A tool call requires a triggering message';

  @override
  String get runtimeToolUnavailable =>
      'Tool unavailable under current configuration or privacy policy.';

  @override
  String get runtimeToolError => 'Tool execution failed';

  @override
  String get runtimeToolFailure => 'Tool failed';

  @override
  String get runtimeToolAborted => 'Tool aborted';

  @override
  String get runtimeImageNoPrompt =>
      'image_generate requires a non-empty prompt.';

  @override
  String get runtimeImageEmpty => 'Image provider returned no images.';

  @override
  String get runtimeModelNoBody => 'No response body stream found.';

  @override
  String get runtimeModelInvalidToolCall =>
      'The model returned an incomplete tool call or invalid arguments.';

  @override
  String get runtimeModelMock => 'Mock Local Model';

  @override
  String get runtimeModelEndpoint => 'endpoint and model_id are required';

  @override
  String get runtimeModelKey => 'api_key is required';

  @override
  String get runtimeModelTimeout => 'Image endpoint probe timed out';

  @override
  String get runtimeModelEmpty => 'Model returned empty response';

  @override
  String get runtimeModelSimple => 'Simple task probe returned empty';

  @override
  String get runtimeModelTest => 'model.test must succeed before model.add';

  @override
  String get runtimeModelProbeInvalid => 'Unknown or expired probe_id';

  @override
  String get runtimeModelProbeFailed => 'Probe did not pass';

  @override
  String get runtimeModelProbeExpired => 'Probe expired; re-test required';

  @override
  String get runtimeModelProbeChanged =>
      'endpoint/api_key/model_id/provider/purpose changed after test; re-test required';

  @override
  String runtimeAgentBudget(String name, num limit) {
    return 'Budget exceeded: $name ($limit)';
  }

  @override
  String runtimeAgentContext(num required, num available, num window) {
    return 'Context budget exceeded: required $required tokens exceeds available input budget $available (window=$window).';
  }

  @override
  String runtimeAgentInference(String error) {
    return 'LLM inference failed: $error';
  }

  @override
  String runtimeAgentPrivacy(String model, String mode) {
    return 'Security Policy Violation: Model \"$model\" is blocked under $mode mode.';
  }

  @override
  String runtimeToolMissing(String name) {
    return 'Tool not found: $name';
  }

  @override
  String runtimeToolTimeout(num ms) {
    return 'Tool timed out after ${ms}ms';
  }

  @override
  String runtimeToolFileMissing(String path) {
    return 'File not found: $path';
  }

  @override
  String runtimeToolPersist(String message) {
    return 'Failed to persist tool outcome: $message';
  }

  @override
  String runtimeModelAuth(num status) {
    return 'Authentication failed ($status)';
  }

  @override
  String runtimeModelUpstream(num status) {
    return 'Upstream error ($status)';
  }

  @override
  String runtimeModelHttp(num status, String message) {
    return 'Model HTTP Error: $status - $message';
  }

  @override
  String get runtimeToolFileRead =>
      'Read the contents of a local file within the workspace or an offloaded artifact URI (artifact://...). Supports line pagination (offset/limit) and character pagination (charOffset/charLimit).';

  @override
  String get runtimeToolFileWrite =>
      'Create or overwrite a local file with specific text content inside the workspace.';

  @override
  String get runtimeToolShellRun =>
      'Execute a local shell command on the host operating system.';

  @override
  String get runtimeToolScreenCapture =>
      'Capture the current desktop screen to a PNG. Requires approval when the run is remote or privacy is not local-only.';

  @override
  String get runtimeToolImageGenerate =>
      'Generate image(s) from a text prompt using the configured image generation model.';

  @override
  String get runtimeToolMemorySearch =>
      'Search Zora\'s local long-term memory (facts, preferences, episodes, notes). Use when you need prior context or user preferences.';

  @override
  String get runtimeToolMemoryWrite =>
      'Persist a concise, verified fact, note, or user preference into Zora\'s local long-term memory. Never store secrets or tokens.';

  @override
  String get runtimeToolMemoryDelete =>
      'Soft-delete a specific memory item by id so it is forgotten.';

  @override
  String get runtimeToolZoraStatus => 'Local Zora status and counts';

  @override
  String get runtimeToolZoraHistoryPreview =>
      'Count inactive conversations before a local cutoff';

  @override
  String get runtimeToolZoraHistoryDelete =>
      'Permanently delete only reviewed inactive conversations';

  @override
  String get runtimeImageAborted => 'Image generation aborted';

  @override
  String get runtimeImageEmptyBase64 =>
      'Image API returned empty base64 image payload.';

  @override
  String get runtimeImageDownloadBlocked =>
      'Privacy policy blocked image download URL';

  @override
  String get runtimeImageDownloadRange =>
      'Downloaded image size out of allowed range.';

  @override
  String get runtimeImageNoInline => 'no image inlineData returned';

  @override
  String get runtimeImageNoTaskId => 'missing task_id';

  @override
  String get runtimeImageTaskTimeout =>
      'DashScope image generation timed out while polling task status.';

  @override
  String get runtimeImageInvalidUrls =>
      'DashScope image results contained no valid image URLs.';

  @override
  String get runtimeImageTaskFailed => 'Task failed';

  @override
  String get runtimeImageTaskPoll => 'DashScope task poll failed';

  @override
  String get runtimeImageApi => 'Image API';

  @override
  String get runtimeImageEndpointBlocked =>
      'Privacy policy blocked the image endpoint.';

  @override
  String get runtimeImageNoResults =>
      'DashScope task succeeded without output image results.';

  @override
  String get runtimeErrorUnknown => 'Unknown error';

  @override
  String get runtimeImageUnknownFormat => 'unknown format';

  @override
  String runtimeImageGeneratedLimit(num limit) {
    return 'Generated image exceeds $limit byte limit.';
  }

  @override
  String runtimeImageDownloadLimit(num limit) {
    return 'Downloaded image exceeds $limit byte limit.';
  }

  @override
  String runtimeImageDownloadFailed(num status) {
    return 'Failed to download generated image (HTTP $status).';
  }

  @override
  String runtimeImageUnsupported(String mime) {
    return 'Downloaded resource is not a supported image ($mime).';
  }

  @override
  String runtimeImageHttp(String api, num status, String detail) {
    return '$api HTTP $status: $detail';
  }

  @override
  String runtimeImageApiError(String api, num code, String detail) {
    return '$api error ($code): $detail';
  }

  @override
  String runtimeImageNoData(String api) {
    return '$api returned no image data.';
  }

  @override
  String runtimeImageNoPayload(String api) {
    return '$api item contains neither b64_json nor url.';
  }

  @override
  String runtimeImageGeminiEmpty(String detail) {
    return 'Gemini Image API returned no images ($detail).';
  }

  @override
  String runtimeImageTaskCreate(String detail) {
    return 'DashScope Image API failed to create task ($detail).';
  }

  @override
  String runtimeImageTaskStatus(String status, String code, String detail) {
    return 'DashScope image task $status ($code): $detail';
  }

  @override
  String get runtimePairingInactive => 'No active pairing session';

  @override
  String get runtimePairingExpired => 'Pairing code expired';

  @override
  String get runtimePairingInvalid => 'Invalid pairing code';

  @override
  String get runtimeArgumentReadPath =>
      'The relative path from the workspace root, or an artifact://... URI for offloaded tool output.';

  @override
  String get runtimeArgumentOffset =>
      'Optional 1-based starting line number (default 1). Recommended for multiline files or artifacts.';

  @override
  String get runtimeArgumentLineLimit =>
      'Optional maximum number of lines to return (clamped to 1..500).';

  @override
  String get runtimeArgumentCharOffset =>
      'Optional 0-based character offset (use instead of offset/limit for minified or ultra-long single-line files).';

  @override
  String get runtimeArgumentCharLimit =>
      'Optional maximum characters to return when paging by character (clamped to 1..8000, default 3000).';

  @override
  String get runtimeArgumentWritePath =>
      'The relative path to the file from the workspace root.';

  @override
  String get runtimeArgumentWriteContent =>
      'The text content to write into the file.';

  @override
  String get runtimeArgumentShell =>
      'The exact shell command line string to run.';

  @override
  String get runtimeArgumentScreen =>
      'Optional display identifier. Default is the main screen.';

  @override
  String get runtimeArgumentMemoryQuery =>
      'Search query text (supports Chinese and English).';

  @override
  String get runtimeArgumentMemoryLimit => 'Max hits to return (default 5).';

  @override
  String get runtimeArgumentMemoryContent => 'Concise text to remember.';

  @override
  String get runtimeArgumentMemorySummary =>
      'Optional short summary for prompt injection.';

  @override
  String get runtimeArgumentMemoryId => 'Memory ID (e.g. mem_...).';

  @override
  String get runtimeArgumentImagePrompt =>
      'Subject, style, composition and lighting.';

  @override
  String runtimeModelStreamTimeout(num seconds) {
    return 'The model did not respond within $seconds seconds.';
  }

  @override
  String get runtimeModelProbeTimeout =>
      'The model connection test timed out. Please try again.';

  @override
  String get runtimeModelSampleTimeout =>
      'The sample image request timed out. Please try again.';

  @override
  String runtimeModelConnectionError(String detail) {
    return 'Could not connect to the model service. Check the endpoint and network. Details: $detail';
  }

  @override
  String runtimeModelInvalidResponse(String detail) {
    return 'The model service returned an invalid response. Details: $detail';
  }

  @override
  String runtimeModelParameterFormat(String key) {
    return 'Invalid format for parameter $key.';
  }

  @override
  String runtimeModelNoParameters(String key) {
    return 'This model does not support parameter $key.';
  }

  @override
  String runtimeToolErrorDetail(String detail) {
    return 'Tool execution failed: $detail';
  }

  @override
  String runtimeToolErrorSummary(String message) {
    return 'ERROR: $message';
  }

  @override
  String get runtimeToolKillSwitch =>
      'The emergency stop blocked this tool call.';

  @override
  String runtimeToolInvalidArgument(String argument) {
    return 'Provide a valid text value for $argument.';
  }

  @override
  String get runtimeAgentSteps => 'Execution steps';

  @override
  String get runtimeAgentToolCalls => 'Tool calls';

  @override
  String get runtimeAgentModelCalls => 'Model calls';

  @override
  String get runtimeAgentRuntime => 'Run duration (ms)';

  @override
  String get runtimeMemoryEmpty => 'Memory content cannot be empty.';

  @override
  String runtimeMemoryTooLong(num limit) {
    return 'Memory content exceeds $limit characters.';
  }

  @override
  String get runtimeMemorySecret =>
      'This memory may contain a secret, token or private key and was not saved.';

  @override
  String get runtimeMemoryInjection =>
      'This memory may contain prompt injection instructions and was not saved.';

  @override
  String runtimeMemoryUnknownCommand(String command) {
    return 'Unknown memory command: $command';
  }

  @override
  String get runtimeMemoryOperationFailed =>
      'The memory operation failed. Please try again.';

  @override
  String runtimeWorkspaceOutside(String path) {
    return 'Security Violation: Path \"$path\" is outside of workspace boundaries.';
  }

  @override
  String runtimeCaptureUnsupported(String tool, String platform) {
    return '$tool is not supported on $platform.';
  }

  @override
  String runtimeCaptureMacos(num exitCode, String detail) {
    return 'Screen capture failed on macOS (exit $exitCode). Grant Screen Recording permission. $detail';
  }

  @override
  String get runtimeCaptureEmpty => 'Screen capture produced an empty image.';

  @override
  String runtimeCaptureWindows(num exitCode, String detail) {
    return 'Windows screen capture failed (exit $exitCode). $detail';
  }

  @override
  String runtimeSecurityUnknownCommand(String command) {
    return 'Unknown security command: $command';
  }

  @override
  String get runtimeSecurityOperationFailed =>
      'The security operation failed. Please try again.';

  @override
  String runtimeArtifactOutside(String path) {
    return 'Security Violation: Path \"$path\" is outside of artifacts boundaries.';
  }

  @override
  String runtimeHistorySkipped(num skipped) {
    return 'Skipped $skipped that changed or no longer exist. ';
  }

  @override
  String runtimeHistoryDeletedOne(num count, String skipped, String retained) {
    return 'Permanently deleted $count conversation. $skipped${retained}Long-term memory, audit records and user files were kept.';
  }

  @override
  String runtimeHistoryConfirmOne(num count, String scope, String breakdown) {
    return 'Permanently delete $count conversation $scope$breakdown? Only the last update time is checked. Titles and content are ignored. The current conversation, active tasks and tasks awaiting approval are excluded. This cannot be undone.';
  }

  @override
  String runtimeAgentEpisodeBrief(String text, String tools) {
    return 'Completed “$text” using [$tools]';
  }
}
