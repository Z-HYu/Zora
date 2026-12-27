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
  String get devicePanelTitle => 'Local Node and paired Controls';

  @override
  String get devicePanelIntro =>
      'Scan the QR code or enter the six-digit pairing code on your phone. Your desktop Node runs commands from your phone and sends approval requests back to it.';

  @override
  String get devicePairedList => 'Paired devices';

  @override
  String get deviceEmptyList => 'No Controls paired yet.';

  @override
  String get deviceLocalNode => 'Local Node';

  @override
  String get devicePairTitle => 'Pair a phone with this Node';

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
  String get devicePairedNode => 'Paired with desktop Node';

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
  String get settingsConnectNode => 'Connect to the desktop Node first.';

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
  String get settingsPageTitle => 'Settings';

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
      'Configure your local Zora Node and appearance.';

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
  String skillPreviewReason(String trigger) {
    return 'Matched trigger “$trigger”';
  }

  @override
  String get skillOnlyManual => 'Manual only';

  @override
  String get skillManagerName => 'Zora self-management';

  @override
  String get skillManagerDescription =>
      'Check Zora’s status and count or remove local chats by last update. Removal requires approval and preserves long-term memory and user files.';

  @override
  String get translationTitle => 'Translate';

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
  String get skillOrganizerDescription =>
      'Suggest categories for a pasted list of files without opening or moving them.';

  @override
  String get runMessageCopied => 'Message copied';

  @override
  String get runCopyFailed => 'Couldn’t copy. Try again.';

  @override
  String get runRemoteCommand => 'Encrypted remote command · scope: remote';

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
  String get runToolResultPreview => 'Tool result preview (TOOL_CALL_RESULT)';

  @override
  String get runStateDelta => 'State changes';

  @override
  String get runRecoverableError => 'Recoverable error (RUN_ERROR)';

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
  String get runRemove => 'Remove';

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
  String get runSend => 'Send';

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
  String get runCollapseSidebar => 'Collapse sidebar';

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
  String get runTrace => 'Trace';

  @override
  String get runDebugChat => 'Chat diagnostics';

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
      'Connection · thread_id/status · Event counts and types · Messages · UI item order · is_replay';

  @override
  String get runCaptureTime => 'Captured';

  @override
  String get runConnected => 'Connected';

  @override
  String get runDisconnected => 'Disconnected';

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
  String get runNewChat => 'New chat';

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
  String get runSystemSettings => 'Settings';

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
  String get runDebugTerminal => 'Terminal';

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
}
