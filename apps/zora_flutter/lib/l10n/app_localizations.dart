import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @appLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get appLanguage;

  /// No description provided for @appFollowSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get appFollowSystem;

  /// No description provided for @appChinese.
  ///
  /// In en, this message translates to:
  /// **'简体中文'**
  String get appChinese;

  /// No description provided for @appEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get appEnglish;

  /// No description provided for @appAssistant.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get appAssistant;

  /// No description provided for @appThreads.
  ///
  /// In en, this message translates to:
  /// **'Chats'**
  String get appThreads;

  /// No description provided for @appApprovals.
  ///
  /// In en, this message translates to:
  /// **'Approvals'**
  String get appApprovals;

  /// No description provided for @appSkills.
  ///
  /// In en, this message translates to:
  /// **'Skills'**
  String get appSkills;

  /// No description provided for @appSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get appSettings;

  /// No description provided for @appSuccess.
  ///
  /// In en, this message translates to:
  /// **'Success'**
  String get appSuccess;

  /// No description provided for @appError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get appError;

  /// No description provided for @appLoading.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get appLoading;

  /// No description provided for @appWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'What would you like to build or run in Zora Node?'**
  String get appWelcomeTitle;

  /// No description provided for @appWelcomeHint.
  ///
  /// In en, this message translates to:
  /// **'Ask your local Zora agent to clean up files, load a local model or coordinate events on this device.'**
  String get appWelcomeHint;

  /// No description provided for @appCleanupTitle.
  ///
  /// In en, this message translates to:
  /// **'🧹 Disk cleanup suggestions'**
  String get appCleanupTitle;

  /// No description provided for @appCleanupPrompt.
  ///
  /// In en, this message translates to:
  /// **'Check CPU usage on this device and clean up junk files'**
  String get appCleanupPrompt;

  /// No description provided for @appModelTitle.
  ///
  /// In en, this message translates to:
  /// **'🤖 Connect a local AI model'**
  String get appModelTitle;

  /// No description provided for @appModelPrompt.
  ///
  /// In en, this message translates to:
  /// **'Start Ollama locally and load the Llama model'**
  String get appModelPrompt;

  /// No description provided for @appTranslate.
  ///
  /// In en, this message translates to:
  /// **'Translate'**
  String get appTranslate;

  /// No description provided for @appNewChat.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get appNewChat;

  /// No description provided for @appRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get appRetry;

  /// No description provided for @appConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get appConnected;

  /// No description provided for @appConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting'**
  String get appConnecting;

  /// No description provided for @appDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get appDisconnected;

  /// No description provided for @appReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get appReconnect;

  /// No description provided for @appDeletedDuringSend.
  ///
  /// In en, this message translates to:
  /// **'This chat was deleted while sending. Resend your message in a new chat to continue.'**
  String get appDeletedDuringSend;

  /// No description provided for @appTrace.
  ///
  /// In en, this message translates to:
  /// **'Trace'**
  String get appTrace;

  /// No description provided for @appMedia.
  ///
  /// In en, this message translates to:
  /// **'Media and attachments'**
  String get appMedia;

  /// No description provided for @appChatAssistant.
  ///
  /// In en, this message translates to:
  /// **'AI assistant'**
  String get appChatAssistant;

  /// No description provided for @appProperties.
  ///
  /// In en, this message translates to:
  /// **'Properties'**
  String get appProperties;

  /// No description provided for @appPluginPanel.
  ///
  /// In en, this message translates to:
  /// **'Plugins'**
  String get appPluginPanel;

  /// No description provided for @appCollapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse sidebar'**
  String get appCollapse;

  /// No description provided for @appExpand.
  ///
  /// In en, this message translates to:
  /// **'Expand sidebar'**
  String get appExpand;

  /// No description provided for @appSwitchPanel.
  ///
  /// In en, this message translates to:
  /// **'Switch sidebar panel'**
  String get appSwitchPanel;

  /// No description provided for @appSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get appSend;

  /// No description provided for @appRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get appRemove;

  /// No description provided for @appHome.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get appHome;

  /// No description provided for @appManageSkills.
  ///
  /// In en, this message translates to:
  /// **'Manage skills'**
  String get appManageSkills;

  /// No description provided for @appSystemSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get appSystemSettings;

  /// No description provided for @appDebug.
  ///
  /// In en, this message translates to:
  /// **'Chat diagnostics'**
  String get appDebug;

  /// No description provided for @appTheme.
  ///
  /// In en, this message translates to:
  /// **'Switch theme'**
  String get appTheme;

  /// No description provided for @appVoiceExample.
  ///
  /// In en, this message translates to:
  /// **'Tell Zora to search the web for \'agent skills\''**
  String get appVoiceExample;

  /// No description provided for @appListening.
  ///
  /// In en, this message translates to:
  /// **'Listening...'**
  String get appListening;

  /// No description provided for @appTapToSpeak.
  ///
  /// In en, this message translates to:
  /// **'Tap the microphone to speak'**
  String get appTapToSpeak;

  /// No description provided for @appSpeak.
  ///
  /// In en, this message translates to:
  /// **'Speak your command clearly'**
  String get appSpeak;

  /// No description provided for @appTypeInstead.
  ///
  /// In en, this message translates to:
  /// **'Or type your command below'**
  String get appTypeInstead;

  /// No description provided for @appCommandHint.
  ///
  /// In en, this message translates to:
  /// **'Enter command for Zora...'**
  String get appCommandHint;

  /// No description provided for @approvalPendingBadge.
  ///
  /// In en, this message translates to:
  /// **'Pending approvals ({count})'**
  String approvalPendingBadge(int count);

  /// No description provided for @approvalPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Pending approvals ({count})'**
  String approvalPendingTitle(int count);

  /// No description provided for @approvalClosePanel.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get approvalClosePanel;

  /// No description provided for @approvalEmptyPanel.
  ///
  /// In en, this message translates to:
  /// **'No pending approvals'**
  String get approvalEmptyPanel;

  /// No description provided for @approvalActionRequired.
  ///
  /// In en, this message translates to:
  /// **'Action requires approval'**
  String get approvalActionRequired;

  /// No description provided for @approvalViewChat.
  ///
  /// In en, this message translates to:
  /// **'View chat'**
  String get approvalViewChat;

  /// No description provided for @approvalRejectAction.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get approvalRejectAction;

  /// No description provided for @approvalApproveAction.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get approvalApproveAction;

  /// No description provided for @devicePanelTitle.
  ///
  /// In en, this message translates to:
  /// **'Local Node and paired Controls'**
  String get devicePanelTitle;

  /// No description provided for @devicePanelIntro.
  ///
  /// In en, this message translates to:
  /// **'Scan the QR code or enter the six-digit pairing code on your phone. Your desktop Node runs commands from your phone and sends approval requests back to it.'**
  String get devicePanelIntro;

  /// No description provided for @devicePairedList.
  ///
  /// In en, this message translates to:
  /// **'Paired devices'**
  String get devicePairedList;

  /// No description provided for @deviceEmptyList.
  ///
  /// In en, this message translates to:
  /// **'No Controls paired yet.'**
  String get deviceEmptyList;

  /// No description provided for @deviceLocalNode.
  ///
  /// In en, this message translates to:
  /// **'Local Node'**
  String get deviceLocalNode;

  /// No description provided for @devicePairTitle.
  ///
  /// In en, this message translates to:
  /// **'Pair a phone with this Node'**
  String get devicePairTitle;

  /// No description provided for @deviceGenerateCode.
  ///
  /// In en, this message translates to:
  /// **'Generate code'**
  String get deviceGenerateCode;

  /// No description provided for @deviceRefreshCode.
  ///
  /// In en, this message translates to:
  /// **'Refresh code'**
  String get deviceRefreshCode;

  /// No description provided for @deviceCodeExpiry.
  ///
  /// In en, this message translates to:
  /// **'Enter this code in Settings → Devices on your phone within 5 minutes.'**
  String get deviceCodeExpiry;

  /// No description provided for @deviceCodeCopied.
  ///
  /// In en, this message translates to:
  /// **'Pairing code copied'**
  String get deviceCodeCopied;

  /// No description provided for @deviceCopyCode.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get deviceCopyCode;

  /// No description provided for @devicePairedNode.
  ///
  /// In en, this message translates to:
  /// **'Paired with desktop Node'**
  String get devicePairedNode;

  /// No description provided for @deviceEnterCode.
  ///
  /// In en, this message translates to:
  /// **'Enter the six-digit code shown on your desktop'**
  String get deviceEnterCode;

  /// No description provided for @devicePairAction.
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get devicePairAction;

  /// No description provided for @deviceUnpairAction.
  ///
  /// In en, this message translates to:
  /// **'Unpair'**
  String get deviceUnpairAction;

  /// No description provided for @deviceOnlineLabel.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get deviceOnlineLabel;

  /// No description provided for @deviceOfflineLabel.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get deviceOfflineLabel;

  /// No description provided for @deviceRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke pairing'**
  String get deviceRevoke;

  /// No description provided for @deviceCodeNotSent.
  ///
  /// In en, this message translates to:
  /// **'Pairing code not sent. Check the connection and try again.'**
  String get deviceCodeNotSent;

  /// No description provided for @deviceCodeError.
  ///
  /// In en, this message translates to:
  /// **'Could not send the pairing code. Try again.'**
  String get deviceCodeError;

  /// No description provided for @deviceClearError.
  ///
  /// In en, this message translates to:
  /// **'Could not clear local pairing data.'**
  String get deviceClearError;

  /// No description provided for @devicePairError.
  ///
  /// In en, this message translates to:
  /// **'Pairing failed'**
  String get devicePairError;

  /// No description provided for @deviceOperationError.
  ///
  /// In en, this message translates to:
  /// **'Device operation failed'**
  String get deviceOperationError;

  /// No description provided for @deviceSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save local pairing data.'**
  String get deviceSaveError;

  /// No description provided for @securityPanelTitle.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get securityPanelTitle;

  /// No description provided for @securityIntro.
  ///
  /// In en, this message translates to:
  /// **'Pause automation or export audit logs. Remote commands are signed and encrypted so the relay cannot read them.'**
  String get securityIntro;

  /// No description provided for @securityKillSwitch.
  ///
  /// In en, this message translates to:
  /// **'Global kill switch'**
  String get securityKillSwitch;

  /// No description provided for @securityPaused.
  ///
  /// In en, this message translates to:
  /// **'All tools and desktop automation are paused. You can still chat.'**
  String get securityPaused;

  /// No description provided for @securityPauseHint.
  ///
  /// In en, this message translates to:
  /// **'Turn on to stop active tool calls immediately and block new automation.'**
  String get securityPauseHint;

  /// No description provided for @securityEmergencyStop.
  ///
  /// In en, this message translates to:
  /// **'Emergency stop'**
  String get securityEmergencyStop;

  /// No description provided for @securityToolPolicy.
  ///
  /// In en, this message translates to:
  /// **'Tool policy'**
  String get securityToolPolicy;

  /// No description provided for @securityNoAllowlist.
  ///
  /// In en, this message translates to:
  /// **'The allowlist is off. Tools outside the blocklist can run according to their risk level.'**
  String get securityNoAllowlist;

  /// No description provided for @securityAllowlist.
  ///
  /// In en, this message translates to:
  /// **'Allowlist: {items}'**
  String securityAllowlist(String items);

  /// No description provided for @securityEmpty.
  ///
  /// In en, this message translates to:
  /// **'(empty)'**
  String get securityEmpty;

  /// No description provided for @securityNoDenylist.
  ///
  /// In en, this message translates to:
  /// **'The blocklist is empty.'**
  String get securityNoDenylist;

  /// No description provided for @securityDenylist.
  ///
  /// In en, this message translates to:
  /// **'Blocklist: {items}'**
  String securityDenylist(String items);

  /// No description provided for @securityAuditExport.
  ///
  /// In en, this message translates to:
  /// **'Audit log export'**
  String get securityAuditExport;

  /// No description provided for @securityAuditHint.
  ///
  /// In en, this message translates to:
  /// **'Tokens, API keys, and private keys are redacted before export. Only local administrators can export logs.'**
  String get securityAuditHint;

  /// No description provided for @securityExporting.
  ///
  /// In en, this message translates to:
  /// **'Exporting…'**
  String get securityExporting;

  /// No description provided for @securityExportJson.
  ///
  /// In en, this message translates to:
  /// **'Export audit log as JSON'**
  String get securityExportJson;

  /// No description provided for @securityDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnected. Check whether the operation completed.'**
  String get securityDisconnect;

  /// No description provided for @securityExportError.
  ///
  /// In en, this message translates to:
  /// **'Audit export failed'**
  String get securityExportError;

  /// No description provided for @securityOperationError.
  ///
  /// In en, this message translates to:
  /// **'Security operation failed'**
  String get securityOperationError;

  /// No description provided for @securityStatusMissing.
  ///
  /// In en, this message translates to:
  /// **'No security status received. Check again.'**
  String get securityStatusMissing;

  /// No description provided for @securityExportTimeout.
  ///
  /// In en, this message translates to:
  /// **'Audit export timed out.'**
  String get securityExportTimeout;

  /// No description provided for @settingsConnectNode.
  ///
  /// In en, this message translates to:
  /// **'Connect to the desktop Node first.'**
  String get settingsConnectNode;

  /// No description provided for @settingsExportDialog.
  ///
  /// In en, this message translates to:
  /// **'Export audit log'**
  String get settingsExportDialog;

  /// No description provided for @settingsExportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Audit log exported'**
  String get settingsExportSuccess;

  /// No description provided for @settingsExportError.
  ///
  /// In en, this message translates to:
  /// **'Export failed: {error}'**
  String settingsExportError(String error);

  /// No description provided for @settingsUrlError.
  ///
  /// In en, this message translates to:
  /// **'Could not apply the address. Try again.'**
  String get settingsUrlError;

  /// No description provided for @settingsPageTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsPageTitle;

  /// No description provided for @settingsGeneralTab.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsGeneralTab;

  /// No description provided for @settingsDevicesTab.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get settingsDevicesTab;

  /// No description provided for @settingsModelsTab.
  ///
  /// In en, this message translates to:
  /// **'Models'**
  String get settingsModelsTab;

  /// No description provided for @settingsNavigationLabel.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsNavigationLabel;

  /// No description provided for @settingsGeneralNav.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsGeneralNav;

  /// No description provided for @settingsDevicesNav.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get settingsDevicesNav;

  /// No description provided for @settingsModelsNav.
  ///
  /// In en, this message translates to:
  /// **'Models'**
  String get settingsModelsNav;

  /// No description provided for @settingsSecurityNav.
  ///
  /// In en, this message translates to:
  /// **'Security & privacy'**
  String get settingsSecurityNav;

  /// No description provided for @settingsPrivacyTitle.
  ///
  /// In en, this message translates to:
  /// **'Privacy routing'**
  String get settingsPrivacyTitle;

  /// No description provided for @settingsPrivacyHint.
  ///
  /// In en, this message translates to:
  /// **'Prefer local models for sensitive context.'**
  String get settingsPrivacyHint;

  /// No description provided for @settingsGeneralTitle.
  ///
  /// In en, this message translates to:
  /// **'General settings'**
  String get settingsGeneralTitle;

  /// No description provided for @settingsGeneralHint.
  ///
  /// In en, this message translates to:
  /// **'Configure your local Zora Node and appearance.'**
  String get settingsGeneralHint;

  /// No description provided for @settingsAgentUrl.
  ///
  /// In en, this message translates to:
  /// **'Agent Runtime address'**
  String get settingsAgentUrl;

  /// No description provided for @settingsAgentUrlHelp.
  ///
  /// In en, this message translates to:
  /// **'Use ws://127.0.0.1:8080 on desktop or ws://10.0.2.2:8080 in the Android emulator. On a phone, enter the desktop Node’s LAN address.'**
  String get settingsAgentUrlHelp;

  /// No description provided for @settingsReconnect.
  ///
  /// In en, this message translates to:
  /// **'Apply and reconnect'**
  String get settingsReconnect;

  /// No description provided for @settingsDynamicColors.
  ///
  /// In en, this message translates to:
  /// **'Use Material You colors'**
  String get settingsDynamicColors;

  /// No description provided for @settingsDynamicColorsHint.
  ///
  /// In en, this message translates to:
  /// **'Use colors from your system or a local image. Turn off to use sage green in light mode and the default palette in dark mode.'**
  String get settingsDynamicColorsHint;

  /// No description provided for @settingsDynamicTheme.
  ///
  /// In en, this message translates to:
  /// **'Material You theme colors'**
  String get settingsDynamicTheme;

  /// No description provided for @settingsDynamicImageHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a local image to create a custom accent color for Zora.'**
  String get settingsDynamicImageHint;

  /// No description provided for @settingsSelectedImage.
  ///
  /// In en, this message translates to:
  /// **'Selected image: {filename}'**
  String settingsSelectedImage(String filename);

  /// No description provided for @settingsNoImage.
  ///
  /// In en, this message translates to:
  /// **'No image selected. Using system or default colors.'**
  String get settingsNoImage;

  /// No description provided for @settingsClearImage.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get settingsClearImage;

  /// No description provided for @settingsThemeUpdated.
  ///
  /// In en, this message translates to:
  /// **'Theme colors updated from the image'**
  String get settingsThemeUpdated;

  /// No description provided for @settingsThemeError.
  ///
  /// In en, this message translates to:
  /// **'Could not extract colors. Try a different image.'**
  String get settingsThemeError;

  /// No description provided for @settingsImageSelectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not select image: {error}'**
  String settingsImageSelectionFailed(String error);

  /// No description provided for @settingsSelectImage.
  ///
  /// In en, this message translates to:
  /// **'Choose image'**
  String get settingsSelectImage;

  /// No description provided for @settingsModelCatalogError.
  ///
  /// In en, this message translates to:
  /// **'Invalid model catalog format.'**
  String get settingsModelCatalogError;

  /// No description provided for @settingsModelUpdateError.
  ///
  /// In en, this message translates to:
  /// **'Could not update the model catalog.'**
  String get settingsModelUpdateError;

  /// No description provided for @settingsModelTimeout.
  ///
  /// In en, this message translates to:
  /// **'No response from the model service. Check the connection.'**
  String get settingsModelTimeout;

  /// No description provided for @settingsProbeExpired.
  ///
  /// In en, this message translates to:
  /// **'The previous test expired. Test the connection again.'**
  String get settingsProbeExpired;

  /// No description provided for @settingsModelSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed'**
  String get settingsModelSaveFailed;

  /// No description provided for @settingsProbeFailed.
  ///
  /// In en, this message translates to:
  /// **'Test failed'**
  String get settingsProbeFailed;

  /// No description provided for @settingsProbeThinkingIgnored.
  ///
  /// In en, this message translates to:
  /// **'The model still returned reasoning after thinking was turned off. The endpoint may ignore this setting.'**
  String get settingsProbeThinkingIgnored;

  /// No description provided for @settingsProbeNoReasoning.
  ///
  /// In en, this message translates to:
  /// **'The model returned no reasoning with thinking on, so the setting could not be verified.'**
  String get settingsProbeNoReasoning;

  /// No description provided for @settingsProbeThinkingVerified.
  ///
  /// In en, this message translates to:
  /// **'Verified that thinking can be turned off for this endpoint.'**
  String get settingsProbeThinkingVerified;

  /// No description provided for @settingsProbeThinkingUnknown.
  ///
  /// In en, this message translates to:
  /// **'Could not verify the thinking setting for this endpoint.'**
  String get settingsProbeThinkingUnknown;

  /// No description provided for @settingsProbePassed.
  ///
  /// In en, this message translates to:
  /// **'Test passed'**
  String get settingsProbePassed;

  /// No description provided for @settingsProbeRunning.
  ///
  /// In en, this message translates to:
  /// **'Testing…'**
  String get settingsProbeRunning;

  /// No description provided for @settingsParameterChoice.
  ///
  /// In en, this message translates to:
  /// **'Choose an option from the list'**
  String get settingsParameterChoice;

  /// No description provided for @settingsParameterInteger.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number within the allowed range'**
  String get settingsParameterInteger;

  /// No description provided for @settingsParameterFormat.
  ///
  /// In en, this message translates to:
  /// **'Invalid format'**
  String get settingsParameterFormat;

  /// No description provided for @settingsParamAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get settingsParamAuto;

  /// No description provided for @settingsParamOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get settingsParamOn;

  /// No description provided for @settingsParamOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get settingsParamOff;

  /// No description provided for @settingsParamLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get settingsParamLow;

  /// No description provided for @settingsParamMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get settingsParamMedium;

  /// No description provided for @settingsParamHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get settingsParamHigh;

  /// No description provided for @settingsParamMax.
  ///
  /// In en, this message translates to:
  /// **'Max'**
  String get settingsParamMax;

  /// No description provided for @settingsModelParameters.
  ///
  /// In en, this message translates to:
  /// **'Model parameters'**
  String get settingsModelParameters;

  /// No description provided for @settingsModelGlm.
  ///
  /// In en, this message translates to:
  /// **'Zhipu GLM'**
  String get settingsModelGlm;

  /// No description provided for @settingsModelQwen.
  ///
  /// In en, this message translates to:
  /// **'Qwen'**
  String get settingsModelQwen;

  /// No description provided for @settingsModelCogView.
  ///
  /// In en, this message translates to:
  /// **'Zhipu CogView'**
  String get settingsModelCogView;

  /// No description provided for @settingsModelSeedream.
  ///
  /// In en, this message translates to:
  /// **'Volcengine · Doubao Seedream'**
  String get settingsModelSeedream;

  /// No description provided for @settingsModelSiliconFlow.
  ///
  /// In en, this message translates to:
  /// **'SiliconFlow'**
  String get settingsModelSiliconFlow;

  /// No description provided for @settingsModelWan.
  ///
  /// In en, this message translates to:
  /// **'Wan (Alibaba Cloud)'**
  String get settingsModelWan;

  /// No description provided for @settingsModelCustom.
  ///
  /// In en, this message translates to:
  /// **'OpenAI compatible (custom)'**
  String get settingsModelCustom;

  /// No description provided for @settingsModelSandbox.
  ///
  /// In en, this message translates to:
  /// **'Local sandbox'**
  String get settingsModelSandbox;

  /// No description provided for @settingsModelWanLabel.
  ///
  /// In en, this message translates to:
  /// **'Wan'**
  String get settingsModelWanLabel;

  /// No description provided for @settingsModelCompatible.
  ///
  /// In en, this message translates to:
  /// **'OpenAI compatible'**
  String get settingsModelCompatible;

  /// No description provided for @settingsModelSiliconLabel.
  ///
  /// In en, this message translates to:
  /// **'SiliconFlow'**
  String get settingsModelSiliconLabel;

  /// No description provided for @settingsModelVolcengine.
  ///
  /// In en, this message translates to:
  /// **'Volcengine'**
  String get settingsModelVolcengine;

  /// No description provided for @settingsModelLocal.
  ///
  /// In en, this message translates to:
  /// **'localhost (offline)'**
  String get settingsModelLocal;

  /// No description provided for @settingsModelRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a name, base URL, and model ID.'**
  String get settingsModelRequired;

  /// No description provided for @settingsModelKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter an API key.'**
  String get settingsModelKeyRequired;

  /// No description provided for @settingsModelFieldsRequired.
  ///
  /// In en, this message translates to:
  /// **'Complete all required fields.'**
  String get settingsModelFieldsRequired;

  /// No description provided for @settingsTestBeforeSave.
  ///
  /// In en, this message translates to:
  /// **'Test the connection successfully before saving.'**
  String get settingsTestBeforeSave;

  /// No description provided for @settingsTestBeforeAdd.
  ///
  /// In en, this message translates to:
  /// **'Test the connection successfully before adding the model.'**
  String get settingsTestBeforeAdd;

  /// No description provided for @settingsAddingModel.
  ///
  /// In en, this message translates to:
  /// **'Adding “{name}”…'**
  String settingsAddingModel(String name);

  /// No description provided for @settingsSavingModel.
  ///
  /// In en, this message translates to:
  /// **'Saving “{name}”…'**
  String settingsSavingModel(String name);

  /// No description provided for @settingsModelAdd.
  ///
  /// In en, this message translates to:
  /// **'+ Add model'**
  String get settingsModelAdd;

  /// No description provided for @settingsModelTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent models'**
  String get settingsModelTitle;

  /// No description provided for @settingsModelIntro.
  ///
  /// In en, this message translates to:
  /// **'Choose a default model or manage local and cloud connections.'**
  String get settingsModelIntro;

  /// No description provided for @settingsModelChatCount.
  ///
  /// In en, this message translates to:
  /// **'Chat ({count})'**
  String settingsModelChatCount(int count);

  /// No description provided for @settingsModelImageCount.
  ///
  /// In en, this message translates to:
  /// **'Images ({count})'**
  String settingsModelImageCount(int count);

  /// No description provided for @settingsImagePreferred.
  ///
  /// In en, this message translates to:
  /// **'Preferred for image generation'**
  String get settingsImagePreferred;

  /// No description provided for @settingsChatPreferred.
  ///
  /// In en, this message translates to:
  /// **'Preferred for new chats'**
  String get settingsChatPreferred;

  /// No description provided for @settingsActiveDefault.
  ///
  /// In en, this message translates to:
  /// **'Current default'**
  String get settingsActiveDefault;

  /// No description provided for @settingsNoImageModel.
  ///
  /// In en, this message translates to:
  /// **'No image model configured. Add OpenAI Image or a compatible endpoint below.'**
  String get settingsNoImageModel;

  /// No description provided for @settingsNoChatModel.
  ///
  /// In en, this message translates to:
  /// **'No default chat model. Activate an existing model or add one.'**
  String get settingsNoChatModel;

  /// No description provided for @settingsConfigureModel.
  ///
  /// In en, this message translates to:
  /// **'Configure'**
  String get settingsConfigureModel;

  /// No description provided for @settingsOtherModels.
  ///
  /// In en, this message translates to:
  /// **'Other models ({count})'**
  String settingsOtherModels(int count);

  /// No description provided for @settingsActivateHint.
  ///
  /// In en, this message translates to:
  /// **'Select Activate to change the default.'**
  String get settingsActivateHint;

  /// No description provided for @settingsNoOtherModels.
  ///
  /// In en, this message translates to:
  /// **'No other models. Add an endpoint below.'**
  String get settingsNoOtherModels;

  /// No description provided for @settingsEmptyModels.
  ///
  /// In en, this message translates to:
  /// **'No models yet. Add a model below.'**
  String get settingsEmptyModels;

  /// No description provided for @settingsEditModel.
  ///
  /// In en, this message translates to:
  /// **'Edit model'**
  String get settingsEditModel;

  /// No description provided for @settingsRegisterModel.
  ///
  /// In en, this message translates to:
  /// **'Add a model'**
  String get settingsRegisterModel;

  /// No description provided for @settingsCancelEdit.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get settingsCancelEdit;

  /// No description provided for @settingsKeychainHint.
  ///
  /// In en, this message translates to:
  /// **'Keys are stored in your local encrypted keychain.'**
  String get settingsKeychainHint;

  /// No description provided for @settingsModelPurpose.
  ///
  /// In en, this message translates to:
  /// **'Model purpose'**
  String get settingsModelPurpose;

  /// No description provided for @settingsChatPurpose.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get settingsChatPurpose;

  /// No description provided for @settingsImagePurpose.
  ///
  /// In en, this message translates to:
  /// **'Image generation'**
  String get settingsImagePurpose;

  /// No description provided for @settingsBaseUrl.
  ///
  /// In en, this message translates to:
  /// **'Base URL'**
  String get settingsBaseUrl;

  /// No description provided for @settingsModelId.
  ///
  /// In en, this message translates to:
  /// **'Model ID'**
  String get settingsModelId;

  /// No description provided for @settingsApiKey.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get settingsApiKey;

  /// No description provided for @settingsKeepKey.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to keep the existing key'**
  String get settingsKeepKey;

  /// No description provided for @settingsCustomProvider.
  ///
  /// In en, this message translates to:
  /// **'Custom provider name'**
  String get settingsCustomProvider;

  /// No description provided for @settingsCustomExample.
  ///
  /// In en, this message translates to:
  /// **'e.g. My Custom LLM'**
  String get settingsCustomExample;

  /// No description provided for @settingsImageTest.
  ///
  /// In en, this message translates to:
  /// **'Generate a sample image during the test. Charges may apply. By default, only credentials are checked.'**
  String get settingsImageTest;

  /// No description provided for @settingsTestConnection.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get settingsTestConnection;

  /// No description provided for @settingsSaveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get settingsSaveChanges;

  /// No description provided for @settingsSaveAndAdd.
  ///
  /// In en, this message translates to:
  /// **'Save and connect'**
  String get settingsSaveAndAdd;

  /// No description provided for @settingsUnnamedModel.
  ///
  /// In en, this message translates to:
  /// **'Untitled'**
  String get settingsUnnamedModel;

  /// No description provided for @settingsInUse.
  ///
  /// In en, this message translates to:
  /// **'In use'**
  String get settingsInUse;

  /// No description provided for @settingsEditConfig.
  ///
  /// In en, this message translates to:
  /// **'Edit configuration'**
  String get settingsEditConfig;

  /// No description provided for @settingsRemoveModel.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get settingsRemoveModel;

  /// No description provided for @settingsActivateModel.
  ///
  /// In en, this message translates to:
  /// **'Activate'**
  String get settingsActivateModel;

  /// No description provided for @settingsEditAction.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get settingsEditAction;

  /// No description provided for @settingsProviderLabel.
  ///
  /// In en, this message translates to:
  /// **'Model provider'**
  String get settingsProviderLabel;

  /// No description provided for @settingsSelectProvider.
  ///
  /// In en, this message translates to:
  /// **'Choose a provider'**
  String get settingsSelectProvider;

  /// No description provided for @settingsParamCount.
  ///
  /// In en, this message translates to:
  /// **'Number of images'**
  String get settingsParamCount;

  /// No description provided for @settingsParamSize.
  ///
  /// In en, this message translates to:
  /// **'Image size'**
  String get settingsParamSize;

  /// No description provided for @settingsParamAspect.
  ///
  /// In en, this message translates to:
  /// **'Aspect ratio'**
  String get settingsParamAspect;

  /// No description provided for @settingsParamThinking.
  ///
  /// In en, this message translates to:
  /// **'Thinking mode'**
  String get settingsParamThinking;

  /// No description provided for @settingsParamEffort.
  ///
  /// In en, this message translates to:
  /// **'Reasoning effort'**
  String get settingsParamEffort;

  /// No description provided for @settingsParamQuality.
  ///
  /// In en, this message translates to:
  /// **'Image quality'**
  String get settingsParamQuality;

  /// No description provided for @settingsParamSizeHint.
  ///
  /// In en, this message translates to:
  /// **'Width × height, e.g. 1024x1024'**
  String get settingsParamSizeHint;

  /// No description provided for @settingsParamEffortHint.
  ///
  /// In en, this message translates to:
  /// **'Only applies when thinking is on.'**
  String get settingsParamEffortHint;

  /// No description provided for @skillPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Skill for this message'**
  String get skillPickerTitle;

  /// No description provided for @skillSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by name or description'**
  String get skillSearchHint;

  /// No description provided for @skillAutoMatch.
  ///
  /// In en, this message translates to:
  /// **'Automatic selection'**
  String get skillAutoMatch;

  /// No description provided for @skillNoneForMessage.
  ///
  /// In en, this message translates to:
  /// **'Skip skills for this message'**
  String get skillNoneForMessage;

  /// No description provided for @skillDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get skillDisabled;

  /// No description provided for @skillBuiltIn.
  ///
  /// In en, this message translates to:
  /// **'Built-in'**
  String get skillBuiltIn;

  /// No description provided for @skillMigrate.
  ///
  /// In en, this message translates to:
  /// **'Migration needed'**
  String get skillMigrate;

  /// No description provided for @skillImported.
  ///
  /// In en, this message translates to:
  /// **'Imported'**
  String get skillImported;

  /// No description provided for @skillPermissionDelete.
  ///
  /// In en, this message translates to:
  /// **'Deletion needs approval'**
  String get skillPermissionDelete;

  /// No description provided for @skillPermissionNone.
  ///
  /// In en, this message translates to:
  /// **'No sensitive permissions'**
  String get skillPermissionNone;

  /// No description provided for @skillPermissionReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read-only analysis'**
  String get skillPermissionReadOnly;

  /// No description provided for @skillPermissionRisk.
  ///
  /// In en, this message translates to:
  /// **'High risk · approval required'**
  String get skillPermissionRisk;

  /// No description provided for @skillPermissionTools.
  ///
  /// In en, this message translates to:
  /// **'Tools or permissions declared'**
  String get skillPermissionTools;

  /// No description provided for @skillDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get skillDisconnected;

  /// No description provided for @skillRetryOperation.
  ///
  /// In en, this message translates to:
  /// **'Skill operation failed. Try again.'**
  String get skillRetryOperation;

  /// No description provided for @skillReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load this skill'**
  String get skillReadFailed;

  /// No description provided for @skillDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get skillDismiss;

  /// No description provided for @skillDesktopOnly.
  ///
  /// In en, this message translates to:
  /// **'Manage skills on the desktop running the Agent.'**
  String get skillDesktopOnly;

  /// No description provided for @skillRetryDetail.
  ///
  /// In en, this message translates to:
  /// **'Retry loading details'**
  String get skillRetryDetail;

  /// No description provided for @skillVersions.
  ///
  /// In en, this message translates to:
  /// **'Version history'**
  String get skillVersions;

  /// No description provided for @skillVersionCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get skillVersionCurrent;

  /// No description provided for @skillRollback.
  ///
  /// In en, this message translates to:
  /// **'Roll back'**
  String get skillRollback;

  /// No description provided for @skillUninstallAction.
  ///
  /// In en, this message translates to:
  /// **'Uninstall skill'**
  String get skillUninstallAction;

  /// No description provided for @skillToolsPermissions.
  ///
  /// In en, this message translates to:
  /// **'Tools and permissions'**
  String get skillToolsPermissions;

  /// No description provided for @skillRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent use'**
  String get skillRecent;

  /// No description provided for @skillManual.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get skillManual;

  /// No description provided for @skillAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get skillAutomatic;

  /// No description provided for @skillAutoHint.
  ///
  /// In en, this message translates to:
  /// **'Let the model choose skills based on your request and the skill description.'**
  String get skillAutoHint;

  /// No description provided for @skillRemoved.
  ///
  /// In en, this message translates to:
  /// **'This skill was removed'**
  String get skillRemoved;

  /// No description provided for @skillSourceCaption.
  ///
  /// In en, this message translates to:
  /// **'{source} skill · {selection}'**
  String skillSourceCaption(String source, String selection);

  /// No description provided for @skillAutoEnabled.
  ///
  /// In en, this message translates to:
  /// **'Automatic selection on'**
  String get skillAutoEnabled;

  /// No description provided for @skillManualOnly.
  ///
  /// In en, this message translates to:
  /// **'Manual only'**
  String get skillManualOnly;

  /// No description provided for @skillToggle.
  ///
  /// In en, this message translates to:
  /// **'Enable or disable skill'**
  String get skillToggle;

  /// No description provided for @skillDetailsLabel.
  ///
  /// In en, this message translates to:
  /// **'Skill details'**
  String get skillDetailsLabel;

  /// No description provided for @skillCloseDetails.
  ///
  /// In en, this message translates to:
  /// **'Close details'**
  String get skillCloseDetails;

  /// No description provided for @skillClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get skillClose;

  /// No description provided for @skillUseChat.
  ///
  /// In en, this message translates to:
  /// **'Use in chat'**
  String get skillUseChat;

  /// No description provided for @skillCopyInstructions.
  ///
  /// In en, this message translates to:
  /// **'Copy instructions'**
  String get skillCopyInstructions;

  /// No description provided for @skillCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get skillCopied;

  /// No description provided for @skillCopyError.
  ///
  /// In en, this message translates to:
  /// **'Copy failed'**
  String get skillCopyError;

  /// No description provided for @skillChooseFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose a folder containing SKILL.md'**
  String get skillChooseFolder;

  /// No description provided for @skillPickerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Could not open the file picker'**
  String get skillPickerUnavailable;

  /// No description provided for @skillAlreadyInstalled.
  ///
  /// In en, this message translates to:
  /// **'This version is already installed'**
  String get skillAlreadyInstalled;

  /// No description provided for @skillConfirmImport.
  ///
  /// In en, this message translates to:
  /// **'Confirm import'**
  String get skillConfirmImport;

  /// No description provided for @skillConfirmUpdate.
  ///
  /// In en, this message translates to:
  /// **'Confirm update'**
  String get skillConfirmUpdate;

  /// No description provided for @skillSourcePath.
  ///
  /// In en, this message translates to:
  /// **'Source: {path}'**
  String skillSourcePath(String path);

  /// No description provided for @skillIncludedFiles.
  ///
  /// In en, this message translates to:
  /// **'Files: {files}'**
  String skillIncludedFiles(String files);

  /// No description provided for @skillBlockers.
  ///
  /// In en, this message translates to:
  /// **'Compatibility issues: {items}'**
  String skillBlockers(String items);

  /// No description provided for @skillPreviousVersion.
  ///
  /// In en, this message translates to:
  /// **'Previous version: {version}'**
  String skillPreviousVersion(String version);

  /// No description provided for @skillShowPrevious.
  ///
  /// In en, this message translates to:
  /// **'View previous instructions'**
  String get skillShowPrevious;

  /// No description provided for @skillReviewNotice.
  ///
  /// In en, this message translates to:
  /// **'Review the instructions and permissions. Installation runs no scripts. Enabling a skill preserves all tool approval requirements.'**
  String get skillReviewNotice;

  /// No description provided for @skillCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get skillCancel;

  /// No description provided for @skillInstallOnly.
  ///
  /// In en, this message translates to:
  /// **'Install only'**
  String get skillInstallOnly;

  /// No description provided for @skillUpdateDisable.
  ///
  /// In en, this message translates to:
  /// **'Update and disable'**
  String get skillUpdateDisable;

  /// No description provided for @skillInstallEnable.
  ///
  /// In en, this message translates to:
  /// **'Install and enable'**
  String get skillInstallEnable;

  /// No description provided for @skillUpdateEnable.
  ///
  /// In en, this message translates to:
  /// **'Update and enable'**
  String get skillUpdateEnable;

  /// No description provided for @skillTriggers.
  ///
  /// In en, this message translates to:
  /// **'Triggers: {triggers}'**
  String skillTriggers(String triggers);

  /// No description provided for @skillTools.
  ///
  /// In en, this message translates to:
  /// **'Tools: {tools}'**
  String skillTools(String tools);

  /// No description provided for @skillNoTools.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get skillNoTools;

  /// No description provided for @skillUninstall.
  ///
  /// In en, this message translates to:
  /// **'Uninstall'**
  String get skillUninstall;

  /// No description provided for @skillChangeQuestion.
  ///
  /// In en, this message translates to:
  /// **'{action} “{name}”?'**
  String skillChangeQuestion(String action, String name);

  /// No description provided for @skillUninstallWarning.
  ///
  /// In en, this message translates to:
  /// **'Tasks using this skill will stop and pending approvals will be canceled. Original files, history, and your work will be kept.'**
  String get skillUninstallWarning;

  /// No description provided for @skillRollbackWarning.
  ///
  /// In en, this message translates to:
  /// **'Restore version {version}. New tasks will use the tools and permissions below.'**
  String skillRollbackWarning(String version);

  /// No description provided for @skillConnectionChanged.
  ///
  /// In en, this message translates to:
  /// **'The connection changed. Reopen skill management.'**
  String get skillConnectionChanged;

  /// No description provided for @skillPreviewTriggers.
  ///
  /// In en, this message translates to:
  /// **'Preview triggers'**
  String get skillPreviewTriggers;

  /// No description provided for @skillPreviewIntro.
  ///
  /// In en, this message translates to:
  /// **'This preview checks trigger words locally. In chats, the model selects skills based on meaning.'**
  String get skillPreviewIntro;

  /// No description provided for @skillPreviewHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a sample message. No tasks will run.'**
  String get skillPreviewHint;

  /// No description provided for @skillTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get skillTryAgain;

  /// No description provided for @skillNoTriggers.
  ///
  /// In en, this message translates to:
  /// **'No available triggers matched'**
  String get skillNoTriggers;

  /// No description provided for @skillTest.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get skillTest;

  /// No description provided for @skillEnableName.
  ///
  /// In en, this message translates to:
  /// **'Enable {name}'**
  String skillEnableName(String name);

  /// No description provided for @skillEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get skillEnabled;

  /// No description provided for @skillDetailsButton.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get skillDetailsButton;

  /// No description provided for @skillIssue.
  ///
  /// In en, this message translates to:
  /// **'Skill error'**
  String get skillIssue;

  /// No description provided for @skillNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected to the Agent. Try again.'**
  String get skillNotConnected;

  /// No description provided for @skillTimeout.
  ///
  /// In en, this message translates to:
  /// **'Request timed out. Refresh to check the result.'**
  String get skillTimeout;

  /// No description provided for @skillFailed.
  ///
  /// In en, this message translates to:
  /// **'Operation failed'**
  String get skillFailed;

  /// No description provided for @skillLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading skills…'**
  String get skillLoading;

  /// No description provided for @skillNoneInstalled.
  ///
  /// In en, this message translates to:
  /// **'No skills installed'**
  String get skillNoneInstalled;

  /// No description provided for @skillNoResults.
  ///
  /// In en, this message translates to:
  /// **'No matching skills'**
  String get skillNoResults;

  /// No description provided for @skillPageTitle.
  ///
  /// In en, this message translates to:
  /// **'Local agent skills'**
  String get skillPageTitle;

  /// No description provided for @skillPageHint.
  ///
  /// In en, this message translates to:
  /// **'Manage installed skills and control which ones the model can select in chats.'**
  String get skillPageHint;

  /// No description provided for @skillImportAction.
  ///
  /// In en, this message translates to:
  /// **'Import skill'**
  String get skillImportAction;

  /// No description provided for @skillBackHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get skillBackHome;

  /// No description provided for @skillMenuTooltip.
  ///
  /// In en, this message translates to:
  /// **'Filters and more'**
  String get skillMenuTooltip;

  /// No description provided for @skillRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh skills'**
  String get skillRefresh;

  /// No description provided for @skillFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get skillFilterAll;

  /// No description provided for @skillFilterEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get skillFilterEnabled;

  /// No description provided for @skillFilterDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get skillFilterDisabled;

  /// No description provided for @skillFilterIssue.
  ///
  /// In en, this message translates to:
  /// **'Issues'**
  String get skillFilterIssue;

  /// No description provided for @skillFilterImported.
  ///
  /// In en, this message translates to:
  /// **'Imported'**
  String get skillFilterImported;

  /// No description provided for @skillPreviewReason.
  ///
  /// In en, this message translates to:
  /// **'Matched trigger “{trigger}”'**
  String skillPreviewReason(String trigger);

  /// No description provided for @skillOnlyManual.
  ///
  /// In en, this message translates to:
  /// **'Manual only'**
  String get skillOnlyManual;

  /// No description provided for @skillManagerName.
  ///
  /// In en, this message translates to:
  /// **'Zora self-management'**
  String get skillManagerName;

  /// No description provided for @skillManagerDescription.
  ///
  /// In en, this message translates to:
  /// **'Check Zora’s status and count or remove local chats by last update. Removal requires approval and preserves long-term memory and user files.'**
  String get skillManagerDescription;

  /// No description provided for @translationTitle.
  ///
  /// In en, this message translates to:
  /// **'Translate'**
  String get translationTitle;

  /// No description provided for @translationNotice.
  ///
  /// In en, this message translates to:
  /// **'Text is sent to the current chat model and discarded when you close this page.'**
  String get translationNotice;

  /// No description provided for @translationLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load the translation plugin'**
  String get translationLoadError;

  /// No description provided for @translationSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get translationSource;

  /// No description provided for @translationDetect.
  ///
  /// In en, this message translates to:
  /// **'Detect language'**
  String get translationDetect;

  /// No description provided for @translationInputHint.
  ///
  /// In en, this message translates to:
  /// **'Enter or paste text to translate'**
  String get translationInputHint;

  /// No description provided for @translationClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get translationClear;

  /// No description provided for @translationResult.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get translationResult;

  /// No description provided for @translationLanguage.
  ///
  /// In en, this message translates to:
  /// **'Target language'**
  String get translationLanguage;

  /// No description provided for @translationChinese.
  ///
  /// In en, this message translates to:
  /// **'Chinese'**
  String get translationChinese;

  /// No description provided for @translationEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get translationEnglish;

  /// No description provided for @translationJapanese.
  ///
  /// In en, this message translates to:
  /// **'Japanese'**
  String get translationJapanese;

  /// No description provided for @translationKorean.
  ///
  /// In en, this message translates to:
  /// **'Korean'**
  String get translationKorean;

  /// No description provided for @translationFrench.
  ///
  /// In en, this message translates to:
  /// **'French'**
  String get translationFrench;

  /// No description provided for @translationGerman.
  ///
  /// In en, this message translates to:
  /// **'German'**
  String get translationGerman;

  /// No description provided for @translationSpanish.
  ///
  /// In en, this message translates to:
  /// **'Spanish'**
  String get translationSpanish;

  /// No description provided for @translationOutputHint.
  ///
  /// In en, this message translates to:
  /// **'Your translation will appear here'**
  String get translationOutputHint;

  /// No description provided for @translationModel.
  ///
  /// In en, this message translates to:
  /// **'Zora · Current chat model'**
  String get translationModel;

  /// No description provided for @translationCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy translation'**
  String get translationCopy;

  /// No description provided for @translationConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to plugin…'**
  String get translationConnecting;

  /// No description provided for @translationNoModel.
  ///
  /// In en, this message translates to:
  /// **'Enable a chat model in Settings and try again.'**
  String get translationNoModel;

  /// No description provided for @translationDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Local Zora is disconnected. Check the connection and try again.'**
  String get translationDisconnected;

  /// No description provided for @translationDenied.
  ///
  /// In en, this message translates to:
  /// **'Could not verify plugin permissions. Restart or update Zora.'**
  String get translationDenied;

  /// No description provided for @translationPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy settings block the current model.'**
  String get translationPrivacy;

  /// No description provided for @translationPaused.
  ///
  /// In en, this message translates to:
  /// **'Zora is paused. Resume it in Security.'**
  String get translationPaused;

  /// No description provided for @translationInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the text length and target language.'**
  String get translationInvalid;

  /// No description provided for @translationQuota.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Try again later.'**
  String get translationQuota;

  /// No description provided for @translationInterrupted.
  ///
  /// In en, this message translates to:
  /// **'Translation was interrupted. Try again.'**
  String get translationInterrupted;

  /// No description provided for @translationTimeout.
  ///
  /// In en, this message translates to:
  /// **'Request timed out. Check the local Agent version and the model connection.'**
  String get translationTimeout;

  /// No description provided for @translationStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get translationStop;

  /// No description provided for @translationError.
  ///
  /// In en, this message translates to:
  /// **'Translation failed. Check your model settings and try again.'**
  String get translationError;

  /// No description provided for @translationShortcut.
  ///
  /// In en, this message translates to:
  /// **'Press ⌘ / Ctrl + Enter to translate'**
  String get translationShortcut;

  /// No description provided for @translationCopied.
  ///
  /// In en, this message translates to:
  /// **'Translation copied'**
  String get translationCopied;

  /// No description provided for @translationSelected.
  ///
  /// In en, this message translates to:
  /// **'Translation selected. Use your system shortcut to copy.'**
  String get translationSelected;

  /// No description provided for @translationStopError.
  ///
  /// In en, this message translates to:
  /// **'Could not stop translation. Try again.'**
  String get translationStopError;

  /// No description provided for @translationBusy.
  ///
  /// In en, this message translates to:
  /// **'Translating…'**
  String get translationBusy;

  /// No description provided for @translationDone.
  ///
  /// In en, this message translates to:
  /// **'Translation complete'**
  String get translationDone;

  /// No description provided for @translationStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped. The partial translation was kept.'**
  String get translationStopped;

  /// No description provided for @skillOrganizerDescription.
  ///
  /// In en, this message translates to:
  /// **'Suggest categories for a pasted list of files without opening or moving them.'**
  String get skillOrganizerDescription;

  /// No description provided for @runMessageCopied.
  ///
  /// In en, this message translates to:
  /// **'Message copied'**
  String get runMessageCopied;

  /// No description provided for @runCopyFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t copy. Try again.'**
  String get runCopyFailed;

  /// No description provided for @runRemoteCommand.
  ///
  /// In en, this message translates to:
  /// **'Encrypted remote command · scope: remote'**
  String get runRemoteCommand;

  /// No description provided for @runCopyMessage.
  ///
  /// In en, this message translates to:
  /// **'Copy message'**
  String get runCopyMessage;

  /// No description provided for @runStreaming.
  ///
  /// In en, this message translates to:
  /// **'Streaming'**
  String get runStreaming;

  /// No description provided for @runReasoningStream.
  ///
  /// In en, this message translates to:
  /// **'Reasoning'**
  String get runReasoningStream;

  /// No description provided for @runReasoned.
  ///
  /// In en, this message translates to:
  /// **'Finished reasoning'**
  String get runReasoned;

  /// No description provided for @runEncryptionVerified.
  ///
  /// In en, this message translates to:
  /// **'Encryption verified'**
  String get runEncryptionVerified;

  /// No description provided for @runRouting.
  ///
  /// In en, this message translates to:
  /// **'Routing'**
  String get runRouting;

  /// No description provided for @runGenerateImageTitle.
  ///
  /// In en, this message translates to:
  /// **'Image generation'**
  String get runGenerateImageTitle;

  /// No description provided for @runBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked by policy'**
  String get runBlocked;

  /// No description provided for @runExecutionFailed.
  ///
  /// In en, this message translates to:
  /// **'Execution failed'**
  String get runExecutionFailed;

  /// No description provided for @runExecuting.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get runExecuting;

  /// No description provided for @runExecutionSuccess.
  ///
  /// In en, this message translates to:
  /// **'✓ Completed'**
  String get runExecutionSuccess;

  /// No description provided for @runExecutingProgress.
  ///
  /// In en, this message translates to:
  /// **'Running…'**
  String get runExecutingProgress;

  /// No description provided for @runToolResultPreview.
  ///
  /// In en, this message translates to:
  /// **'Tool result preview (TOOL_CALL_RESULT)'**
  String get runToolResultPreview;

  /// No description provided for @runStateDelta.
  ///
  /// In en, this message translates to:
  /// **'State changes'**
  String get runStateDelta;

  /// No description provided for @runRecoverableError.
  ///
  /// In en, this message translates to:
  /// **'Recoverable error (RUN_ERROR)'**
  String get runRecoverableError;

  /// No description provided for @runPausedContext.
  ///
  /// In en, this message translates to:
  /// **'Generation paused · Context preserved'**
  String get runPausedContext;

  /// No description provided for @runContinueGenerating.
  ///
  /// In en, this message translates to:
  /// **'Resume generation'**
  String get runContinueGenerating;

  /// No description provided for @runCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get runCompleted;

  /// No description provided for @runCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get runCopy;

  /// No description provided for @runAwaitInput.
  ///
  /// In en, this message translates to:
  /// **'Component allowed. Waiting for input.'**
  String get runAwaitInput;

  /// No description provided for @runUploadImage.
  ///
  /// In en, this message translates to:
  /// **'Upload image'**
  String get runUploadImage;

  /// No description provided for @runAttachFile.
  ///
  /// In en, this message translates to:
  /// **'Attach file'**
  String get runAttachFile;

  /// No description provided for @runExitDirectImage.
  ///
  /// In en, this message translates to:
  /// **'Exit image mode'**
  String get runExitDirectImage;

  /// No description provided for @runGenerateImage.
  ///
  /// In en, this message translates to:
  /// **'Generate image'**
  String get runGenerateImage;

  /// No description provided for @runCloseAddMenu.
  ///
  /// In en, this message translates to:
  /// **'Close add menu'**
  String get runCloseAddMenu;

  /// No description provided for @runAddMedia.
  ///
  /// In en, this message translates to:
  /// **'Add files or images'**
  String get runAddMedia;

  /// No description provided for @runReading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get runReading;

  /// No description provided for @runReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get runReady;

  /// No description provided for @runRemoveAttachment.
  ///
  /// In en, this message translates to:
  /// **'Remove attachment'**
  String get runRemoveAttachment;

  /// No description provided for @runReadingImage.
  ///
  /// In en, this message translates to:
  /// **'Reading image'**
  String get runReadingImage;

  /// No description provided for @runRetryUpload.
  ///
  /// In en, this message translates to:
  /// **'Retry upload'**
  String get runRetryUpload;

  /// No description provided for @runCancelUpload.
  ///
  /// In en, this message translates to:
  /// **'Cancel upload'**
  String get runCancelUpload;

  /// No description provided for @runRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get runRemove;

  /// No description provided for @runMessageHint.
  ///
  /// In en, this message translates to:
  /// **'Ask a follow-up, paste a screenshot, or enter a multiline prompt…'**
  String get runMessageHint;

  /// No description provided for @runReturnToAttach.
  ///
  /// In en, this message translates to:
  /// **'Return to the chat to add files'**
  String get runReturnToAttach;

  /// No description provided for @runDropFiles.
  ///
  /// In en, this message translates to:
  /// **'Drop to attach'**
  String get runDropFiles;

  /// No description provided for @runPickOrDrop.
  ///
  /// In en, this message translates to:
  /// **'Click or drop files here'**
  String get runPickOrDrop;

  /// No description provided for @runSupportedFormats.
  ///
  /// In en, this message translates to:
  /// **'Supports PNG, JPG, WebP, MD and CSV'**
  String get runSupportedFormats;

  /// No description provided for @runFilePickerFailed.
  ///
  /// In en, this message translates to:
  /// **'Can’t select files. Check file access permissions.'**
  String get runFilePickerFailed;

  /// No description provided for @runPasteFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t paste. Try again.'**
  String get runPasteFailed;

  /// No description provided for @runReferenceFormats.
  ///
  /// In en, this message translates to:
  /// **'Only PNG, JPEG and WebP references are supported. Remove other attachments.'**
  String get runReferenceFormats;

  /// No description provided for @runReferenceLimits.
  ///
  /// In en, this message translates to:
  /// **'Use up to 4 reference images, 10 MB each.'**
  String get runReferenceLimits;

  /// No description provided for @runImagePromptRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a prompt for your image.'**
  String get runImagePromptRequired;

  /// No description provided for @runViewUploads.
  ///
  /// In en, this message translates to:
  /// **'Please look at the images I uploaded.'**
  String get runViewUploads;

  /// No description provided for @runProcessUploads.
  ///
  /// In en, this message translates to:
  /// **'Please help me with the files I uploaded.'**
  String get runProcessUploads;

  /// No description provided for @runSkillChanged.
  ///
  /// In en, this message translates to:
  /// **'The skill is unavailable or the input changed. Check and try again.'**
  String get runSkillChanged;

  /// No description provided for @runSelectSkill.
  ///
  /// In en, this message translates to:
  /// **'Select skill'**
  String get runSelectSkill;

  /// No description provided for @runDirectImage.
  ///
  /// In en, this message translates to:
  /// **'Image mode'**
  String get runDirectImage;

  /// No description provided for @runSendShortcut.
  ///
  /// In en, this message translates to:
  /// **'Enter to send · Shift+Enter for a new line'**
  String get runSendShortcut;

  /// No description provided for @runStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get runStop;

  /// No description provided for @runChatNotReady.
  ///
  /// In en, this message translates to:
  /// **'Chat isn’t ready yet'**
  String get runChatNotReady;

  /// No description provided for @runSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get runSend;

  /// No description provided for @runWaitForUploads.
  ///
  /// In en, this message translates to:
  /// **'Wait for files to finish loading, or retry or remove failed attachments.'**
  String get runWaitForUploads;

  /// No description provided for @runUnnamedModel.
  ///
  /// In en, this message translates to:
  /// **'Unnamed model'**
  String get runUnnamedModel;

  /// No description provided for @runSwitchModel.
  ///
  /// In en, this message translates to:
  /// **'Switch this chat’s model'**
  String get runSwitchModel;

  /// No description provided for @runSelectModel.
  ///
  /// In en, this message translates to:
  /// **'Select model'**
  String get runSelectModel;

  /// No description provided for @runDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get runDefault;

  /// No description provided for @runSending.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get runSending;

  /// No description provided for @runReceived.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get runReceived;

  /// No description provided for @runAwaitingConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Awaiting confirmation'**
  String get runAwaitingConfirmation;

  /// No description provided for @runSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Send failed'**
  String get runSendFailed;

  /// No description provided for @runRequestRejected.
  ///
  /// In en, this message translates to:
  /// **'Request rejected'**
  String get runRequestRejected;

  /// No description provided for @runAguiStreaming.
  ///
  /// In en, this message translates to:
  /// **'AG-UI streaming'**
  String get runAguiStreaming;

  /// No description provided for @runPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get runPaused;

  /// No description provided for @runFailed.
  ///
  /// In en, this message translates to:
  /// **'Run failed'**
  String get runFailed;

  /// No description provided for @runCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get runCancelled;

  /// No description provided for @runConversation.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get runConversation;

  /// No description provided for @runDetails.
  ///
  /// In en, this message translates to:
  /// **'Chat details'**
  String get runDetails;

  /// No description provided for @runResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get runResume;

  /// No description provided for @runPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get runPause;

  /// No description provided for @runBackToDashboard.
  ///
  /// In en, this message translates to:
  /// **'Back to dashboard'**
  String get runBackToDashboard;

  /// No description provided for @runZoom.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get runZoom;

  /// No description provided for @runSaveOriginal.
  ///
  /// In en, this message translates to:
  /// **'Save original'**
  String get runSaveOriginal;

  /// No description provided for @runCopyImage.
  ///
  /// In en, this message translates to:
  /// **'Copy image'**
  String get runCopyImage;

  /// No description provided for @runRevealFolder.
  ///
  /// In en, this message translates to:
  /// **'Show in folder'**
  String get runRevealFolder;

  /// No description provided for @runScreenCaptured.
  ///
  /// In en, this message translates to:
  /// **'Screenshot captured'**
  String get runScreenCaptured;

  /// No description provided for @runGeneratingImage.
  ///
  /// In en, this message translates to:
  /// **'Generating image'**
  String get runGeneratingImage;

  /// No description provided for @runWaitingForImage.
  ///
  /// In en, this message translates to:
  /// **'Waiting for image generation'**
  String get runWaitingForImage;

  /// No description provided for @runGeneratingImageProgress.
  ///
  /// In en, this message translates to:
  /// **'Generating image…'**
  String get runGeneratingImageProgress;

  /// No description provided for @runOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open folder'**
  String get runOpenFolder;

  /// No description provided for @runClosePreview.
  ///
  /// In en, this message translates to:
  /// **'Close preview'**
  String get runClosePreview;

  /// No description provided for @runImageMissing.
  ///
  /// In en, this message translates to:
  /// **'Image file is missing or has moved'**
  String get runImageMissing;

  /// No description provided for @runImageCopied.
  ///
  /// In en, this message translates to:
  /// **'Image copied to clipboard'**
  String get runImageCopied;

  /// No description provided for @runOriginalMissing.
  ///
  /// In en, this message translates to:
  /// **'Can’t read the original. Check whether the file has moved.'**
  String get runOriginalMissing;

  /// No description provided for @runCopyImageFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t copy image'**
  String get runCopyImageFailed;

  /// No description provided for @runImageSaved.
  ///
  /// In en, this message translates to:
  /// **'Image saved'**
  String get runImageSaved;

  /// No description provided for @runSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save. Check the destination folder’s permissions.'**
  String get runSaveFailed;

  /// No description provided for @runPasteMedia.
  ///
  /// In en, this message translates to:
  /// **'Paste images or files'**
  String get runPasteMedia;

  /// No description provided for @runCollapseSidebar.
  ///
  /// In en, this message translates to:
  /// **'Collapse sidebar'**
  String get runCollapseSidebar;

  /// No description provided for @runAttachMethods.
  ///
  /// In en, this message translates to:
  /// **'Drag, paste, or click to attach'**
  String get runAttachMethods;

  /// No description provided for @runViewLarge.
  ///
  /// In en, this message translates to:
  /// **'Click to enlarge'**
  String get runViewLarge;

  /// No description provided for @runEmptyImages.
  ///
  /// In en, this message translates to:
  /// **'Images you send or generate will appear here'**
  String get runEmptyImages;

  /// No description provided for @runGenerating.
  ///
  /// In en, this message translates to:
  /// **'Generating…'**
  String get runGenerating;

  /// No description provided for @runClickInsert.
  ///
  /// In en, this message translates to:
  /// **'Click to insert'**
  String get runClickInsert;

  /// No description provided for @runImageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Image unavailable'**
  String get runImageUnavailable;

  /// No description provided for @runNotLocal.
  ///
  /// In en, this message translates to:
  /// **'Unavailable locally'**
  String get runNotLocal;

  /// No description provided for @runAttachmentReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Can’t read attachment. Check the file and access permissions.'**
  String get runAttachmentReadFailed;

  /// No description provided for @runNoFileSelected.
  ///
  /// In en, this message translates to:
  /// **'No file selected'**
  String get runNoFileSelected;

  /// No description provided for @runNoClipboardFiles.
  ///
  /// In en, this message translates to:
  /// **'No usable images or files in the clipboard'**
  String get runNoClipboardFiles;

  /// No description provided for @runFileUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Can’t attach file. Make sure it exists and is readable.'**
  String get runFileUnavailable;

  /// No description provided for @runReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get runReject;

  /// No description provided for @runApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get runApprove;

  /// No description provided for @runEarlierMessages.
  ///
  /// In en, this message translates to:
  /// **'Load earlier messages'**
  String get runEarlierMessages;

  /// No description provided for @runRetrySync.
  ///
  /// In en, this message translates to:
  /// **'Retry sync'**
  String get runRetrySync;

  /// No description provided for @runReceivedPending.
  ///
  /// In en, this message translates to:
  /// **'Received, waiting to run'**
  String get runReceivedPending;

  /// No description provided for @runReplyInterrupted.
  ///
  /// In en, this message translates to:
  /// **'Reply interrupted'**
  String get runReplyInterrupted;

  /// No description provided for @runTaskCancelled.
  ///
  /// In en, this message translates to:
  /// **'Task cancelled'**
  String get runTaskCancelled;

  /// No description provided for @runWaitingForEvents.
  ///
  /// In en, this message translates to:
  /// **'Waiting for events…'**
  String get runWaitingForEvents;

  /// No description provided for @runWaitingApproval.
  ///
  /// In en, this message translates to:
  /// **'Awaiting approval'**
  String get runWaitingApproval;

  /// No description provided for @runProcessRunning.
  ///
  /// In en, this message translates to:
  /// **'Running…'**
  String get runProcessRunning;

  /// No description provided for @runApprovalNeeded.
  ///
  /// In en, this message translates to:
  /// **'Your approval is required'**
  String get runApprovalNeeded;

  /// No description provided for @runSensitiveRequest.
  ///
  /// In en, this message translates to:
  /// **'The agent is requesting a sensitive action'**
  String get runSensitiveRequest;

  /// No description provided for @runCopyTrace.
  ///
  /// In en, this message translates to:
  /// **'Copy full trace JSON'**
  String get runCopyTrace;

  /// No description provided for @runNoTrace.
  ///
  /// In en, this message translates to:
  /// **'No trace data yet'**
  String get runNoTrace;

  /// No description provided for @runTraceHint.
  ///
  /// In en, this message translates to:
  /// **'Select or start a chat to see routing, time to first token, tool timings and the trace waterfall.'**
  String get runTraceHint;

  /// No description provided for @runTotalDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get runTotalDuration;

  /// No description provided for @runFirstTokenTime.
  ///
  /// In en, this message translates to:
  /// **'First token'**
  String get runFirstTokenTime;

  /// No description provided for @runModelTools.
  ///
  /// In en, this message translates to:
  /// **'Model / Tools'**
  String get runModelTools;

  /// No description provided for @runEventStream.
  ///
  /// In en, this message translates to:
  /// **'Events'**
  String get runEventStream;

  /// No description provided for @runRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get runRunning;

  /// No description provided for @runCopySpan.
  ///
  /// In en, this message translates to:
  /// **'Copy span details'**
  String get runCopySpan;

  /// No description provided for @runTrace.
  ///
  /// In en, this message translates to:
  /// **'Trace'**
  String get runTrace;

  /// No description provided for @runDebugChat.
  ///
  /// In en, this message translates to:
  /// **'Chat diagnostics'**
  String get runDebugChat;

  /// No description provided for @runDebugNoChat.
  ///
  /// In en, this message translates to:
  /// **'No chat selected. Workspace data is still available.'**
  String get runDebugNoChat;

  /// No description provided for @runFullJson.
  ///
  /// In en, this message translates to:
  /// **'Full JSON'**
  String get runFullJson;

  /// No description provided for @runCopyAll.
  ///
  /// In en, this message translates to:
  /// **'Copy all'**
  String get runCopyAll;

  /// No description provided for @runClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get runClose;

  /// No description provided for @runEvent.
  ///
  /// In en, this message translates to:
  /// **'Event'**
  String get runEvent;

  /// No description provided for @runDebugFocus.
  ///
  /// In en, this message translates to:
  /// **'What to check'**
  String get runDebugFocus;

  /// No description provided for @runDebugChecklist.
  ///
  /// In en, this message translates to:
  /// **'Connection · thread_id/status · Event counts and types · Messages · UI item order · is_replay'**
  String get runDebugChecklist;

  /// No description provided for @runCaptureTime.
  ///
  /// In en, this message translates to:
  /// **'Captured'**
  String get runCaptureTime;

  /// No description provided for @runConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get runConnected;

  /// No description provided for @runDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get runDisconnected;

  /// No description provided for @runSelectedChat.
  ///
  /// In en, this message translates to:
  /// **'Selected chat'**
  String get runSelectedChat;

  /// No description provided for @runNone.
  ///
  /// In en, this message translates to:
  /// **'(None)'**
  String get runNone;

  /// No description provided for @runActiveRun.
  ///
  /// In en, this message translates to:
  /// **'Active run'**
  String get runActiveRun;

  /// No description provided for @runTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get runTitle;

  /// No description provided for @runRowStatus.
  ///
  /// In en, this message translates to:
  /// **'Status in list'**
  String get runRowStatus;

  /// No description provided for @runEventCount.
  ///
  /// In en, this message translates to:
  /// **'Events'**
  String get runEventCount;

  /// No description provided for @runMessageCount.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get runMessageCount;

  /// No description provided for @runCachedTimelines.
  ///
  /// In en, this message translates to:
  /// **'Chats with cached timelines'**
  String get runCachedTimelines;

  /// No description provided for @runEventHistogram.
  ///
  /// In en, this message translates to:
  /// **'Events by type'**
  String get runEventHistogram;

  /// No description provided for @runNoEvents.
  ///
  /// In en, this message translates to:
  /// **'No events'**
  String get runNoEvents;

  /// No description provided for @runNoSelectedRow.
  ///
  /// In en, this message translates to:
  /// **'No chat selected or the chat isn’t in the list'**
  String get runNoSelectedRow;

  /// No description provided for @runRawThread.
  ///
  /// In en, this message translates to:
  /// **'Raw thread.list row (workspace)'**
  String get runRawThread;

  /// No description provided for @runRawThreadHint.
  ///
  /// In en, this message translates to:
  /// **'Compare this thread.list_response row with the sidebar and timeline.'**
  String get runRawThreadHint;

  /// No description provided for @runExecutions.
  ///
  /// In en, this message translates to:
  /// **'Run history'**
  String get runExecutions;

  /// No description provided for @runNoChatEvents.
  ///
  /// In en, this message translates to:
  /// **'No events in this chat'**
  String get runNoChatEvents;

  /// No description provided for @runNoMessages.
  ///
  /// In en, this message translates to:
  /// **'No aggregated messages (empty reducer message map)'**
  String get runNoMessages;

  /// No description provided for @runNoUiItems.
  ///
  /// In en, this message translates to:
  /// **'No derived UI items'**
  String get runNoUiItems;

  /// No description provided for @runOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get runOverview;

  /// No description provided for @runThreadRow.
  ///
  /// In en, this message translates to:
  /// **'Chat row'**
  String get runThreadRow;

  /// No description provided for @runMessages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get runMessages;

  /// No description provided for @runUiItems.
  ///
  /// In en, this message translates to:
  /// **'UI items'**
  String get runUiItems;

  /// No description provided for @runNewChat.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get runNewChat;

  /// No description provided for @runSearchChats.
  ///
  /// In en, this message translates to:
  /// **'Search chats…'**
  String get runSearchChats;

  /// No description provided for @runPlugins.
  ///
  /// In en, this message translates to:
  /// **'Plugins'**
  String get runPlugins;

  /// No description provided for @runManageSkills.
  ///
  /// In en, this message translates to:
  /// **'Skills'**
  String get runManageSkills;

  /// No description provided for @runAutomations.
  ///
  /// In en, this message translates to:
  /// **'Automations'**
  String get runAutomations;

  /// No description provided for @runChatHistory.
  ///
  /// In en, this message translates to:
  /// **'Chat history'**
  String get runChatHistory;

  /// No description provided for @runCoreChats.
  ///
  /// In en, this message translates to:
  /// **'Zora chats'**
  String get runCoreChats;

  /// No description provided for @runCleanupTasks.
  ///
  /// In en, this message translates to:
  /// **'Testing and cleanup'**
  String get runCleanupTasks;

  /// No description provided for @runSecurityApprovals.
  ///
  /// In en, this message translates to:
  /// **'Security approvals'**
  String get runSecurityApprovals;

  /// No description provided for @runSystemSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get runSystemSettings;

  /// No description provided for @runOpeningSubscription.
  ///
  /// In en, this message translates to:
  /// **'Opening subscription options…'**
  String get runOpeningSubscription;

  /// No description provided for @runUpgradePlus.
  ///
  /// In en, this message translates to:
  /// **'💎 Upgrade to Plus'**
  String get runUpgradePlus;

  /// No description provided for @runRenameChat.
  ///
  /// In en, this message translates to:
  /// **'Rename chat'**
  String get runRenameChat;

  /// No description provided for @runCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get runCancel;

  /// No description provided for @runSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get runSave;

  /// No description provided for @runUnnamedChat.
  ///
  /// In en, this message translates to:
  /// **'Untitled chat'**
  String get runUnnamedChat;

  /// No description provided for @runConfirmDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete this chat?'**
  String get runConfirmDelete;

  /// No description provided for @runDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get runDeleteConfirm;

  /// No description provided for @runChatActions.
  ///
  /// In en, this message translates to:
  /// **'Chat options'**
  String get runChatActions;

  /// No description provided for @runDeleteChat.
  ///
  /// In en, this message translates to:
  /// **'Delete chat'**
  String get runDeleteChat;

  /// No description provided for @runToolStatusUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Can’t display tool status'**
  String get runToolStatusUnavailable;

  /// No description provided for @runThinkingStillReceived.
  ///
  /// In en, this message translates to:
  /// **'Reasoning was disabled but the model still returned it'**
  String get runThinkingStillReceived;

  /// No description provided for @runThinkingOff.
  ///
  /// In en, this message translates to:
  /// **'Requested reasoning off'**
  String get runThinkingOff;

  /// No description provided for @runThinkingOn.
  ///
  /// In en, this message translates to:
  /// **'Requested reasoning on'**
  String get runThinkingOn;

  /// No description provided for @runThinkingAuto.
  ///
  /// In en, this message translates to:
  /// **'Automatic reasoning'**
  String get runThinkingAuto;

  /// No description provided for @runImageViaModel.
  ///
  /// In en, this message translates to:
  /// **'Model routed · Image generation'**
  String get runImageViaModel;

  /// No description provided for @runImageExplicit.
  ///
  /// In en, this message translates to:
  /// **'Image mode · Chat model skipped'**
  String get runImageExplicit;

  /// No description provided for @runManagementViaModel.
  ///
  /// In en, this message translates to:
  /// **'Model routed · Self-management · Local execution'**
  String get runManagementViaModel;

  /// No description provided for @runManagementLocal.
  ///
  /// In en, this message translates to:
  /// **'Local self-management · No model call'**
  String get runManagementLocal;

  /// No description provided for @runHelpViaModel.
  ///
  /// In en, this message translates to:
  /// **'Model routed · Local help'**
  String get runHelpViaModel;

  /// No description provided for @runHelpLocal.
  ///
  /// In en, this message translates to:
  /// **'Local help · No model call'**
  String get runHelpLocal;

  /// No description provided for @runRouteFailed.
  ///
  /// In en, this message translates to:
  /// **'Routing failed · Please clarify your request'**
  String get runRouteFailed;

  /// No description provided for @runConfirmRange.
  ///
  /// In en, this message translates to:
  /// **'Model routed · Confirm the scope'**
  String get runConfirmRange;

  /// No description provided for @runCheckedLocally.
  ///
  /// In en, this message translates to:
  /// **'Local check · No model call'**
  String get runCheckedLocally;

  /// No description provided for @runAutoMatch.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get runAutoMatch;

  /// No description provided for @runModelRoute.
  ///
  /// In en, this message translates to:
  /// **'Model routing'**
  String get runModelRoute;

  /// No description provided for @runChosenSkillUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The skill selected by the model is unavailable'**
  String get runChosenSkillUnavailable;

  /// No description provided for @runSkillUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Skill unavailable'**
  String get runSkillUnavailable;

  /// No description provided for @runConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Model routed · Confirm the action'**
  String get runConfirmAction;

  /// No description provided for @runLocalConfirm.
  ///
  /// In en, this message translates to:
  /// **'Local check · Confirm the action'**
  String get runLocalConfirm;

  /// No description provided for @runMockCommand.
  ///
  /// In en, this message translates to:
  /// **'Mock model · Explicit command'**
  String get runMockCommand;

  /// No description provided for @runMockChat.
  ///
  /// In en, this message translates to:
  /// **'Mock model · Chat only'**
  String get runMockChat;

  /// No description provided for @runRouteFallback.
  ///
  /// In en, this message translates to:
  /// **'Routing failed · Using fallback'**
  String get runRouteFallback;

  /// No description provided for @runInjectionNotice.
  ///
  /// In en, this message translates to:
  /// **'Possible prompt injection detected. The content was isolated as untrusted data.'**
  String get runInjectionNotice;

  /// No description provided for @runInjectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Possible prompt injection'**
  String get runInjectionTitle;

  /// No description provided for @runCloudModel.
  ///
  /// In en, this message translates to:
  /// **'Cloud model'**
  String get runCloudModel;

  /// No description provided for @runMultipleSkills.
  ///
  /// In en, this message translates to:
  /// **'Multiple skills matched. Select one to continue.'**
  String get runMultipleSkills;

  /// No description provided for @runNoImagePreview.
  ///
  /// In en, this message translates to:
  /// **'No image available to preview'**
  String get runNoImagePreview;

  /// No description provided for @runApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get runApproved;

  /// No description provided for @runDenied.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get runDenied;

  /// No description provided for @runExpired.
  ///
  /// In en, this message translates to:
  /// **'Approval expired'**
  String get runExpired;

  /// No description provided for @runApprovalHandled.
  ///
  /// In en, this message translates to:
  /// **'Approval handled'**
  String get runApprovalHandled;

  /// No description provided for @runTraceRoute.
  ///
  /// In en, this message translates to:
  /// **'Task routing'**
  String get runTraceRoute;

  /// No description provided for @runTraceLocal.
  ///
  /// In en, this message translates to:
  /// **'Local execution'**
  String get runTraceLocal;

  /// No description provided for @runTraceHybrid.
  ///
  /// In en, this message translates to:
  /// **'Model routing · Local execution'**
  String get runTraceHybrid;

  /// No description provided for @runTraceApproval.
  ///
  /// In en, this message translates to:
  /// **'Human approval'**
  String get runTraceApproval;

  /// No description provided for @runTool.
  ///
  /// In en, this message translates to:
  /// **'Tool'**
  String get runTool;

  /// No description provided for @runSkill.
  ///
  /// In en, this message translates to:
  /// **'Skill'**
  String get runSkill;

  /// No description provided for @runRuntimeError.
  ///
  /// In en, this message translates to:
  /// **'Runtime error'**
  String get runRuntimeError;

  /// No description provided for @runUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Unsupported on this platform'**
  String get runUnsupported;

  /// No description provided for @runEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'(Empty message)'**
  String get runEmptyMessage;

  /// No description provided for @runOneSecondAgo.
  ///
  /// In en, this message translates to:
  /// **'1s ago'**
  String get runOneSecondAgo;

  /// No description provided for @runJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get runJustNow;

  /// No description provided for @runSendError.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t send. Check your connection.'**
  String get runSendError;

  /// No description provided for @runNotCreated.
  ///
  /// In en, this message translates to:
  /// **'The run wasn’t created. Please resend.'**
  String get runNotCreated;

  /// No description provided for @runRejected.
  ///
  /// In en, this message translates to:
  /// **'Request rejected.'**
  String get runRejected;

  /// No description provided for @runSyncPending.
  ///
  /// In en, this message translates to:
  /// **'The outcome is unknown. Syncing…'**
  String get runSyncPending;

  /// No description provided for @runDisconnectedSync.
  ///
  /// In en, this message translates to:
  /// **'Disconnected. Results will sync after reconnection.'**
  String get runDisconnectedSync;

  /// No description provided for @runLocal.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get runLocal;

  /// No description provided for @runExecutionTurn.
  ///
  /// In en, this message translates to:
  /// **'Run turn'**
  String get runExecutionTurn;

  /// No description provided for @runReasoningEncrypted.
  ///
  /// In en, this message translates to:
  /// **'Reasoning (encrypted)'**
  String get runReasoningEncrypted;

  /// No description provided for @runPolicyViolation.
  ///
  /// In en, this message translates to:
  /// **'Policy violation'**
  String get runPolicyViolation;

  /// No description provided for @runInjectionHint.
  ///
  /// In en, this message translates to:
  /// **'Possible prompt injection'**
  String get runInjectionHint;

  /// No description provided for @runDebugTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get runDebugTerminal;

  /// No description provided for @runDebugApprovals.
  ///
  /// In en, this message translates to:
  /// **'Pending approvals'**
  String get runDebugApprovals;

  /// No description provided for @runDebugThreads.
  ///
  /// In en, this message translates to:
  /// **'Workspace chats'**
  String get runDebugThreads;

  /// No description provided for @runSpanDetails.
  ///
  /// In en, this message translates to:
  /// **'Span details'**
  String get runSpanDetails;

  /// No description provided for @runExpiredBadge.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get runExpiredBadge;

  /// No description provided for @runTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get runTimeLabel;

  /// No description provided for @runRiskHigh.
  ///
  /// In en, this message translates to:
  /// **'High risk'**
  String get runRiskHigh;

  /// No description provided for @runRiskLow.
  ///
  /// In en, this message translates to:
  /// **'Low risk'**
  String get runRiskLow;

  /// No description provided for @runRiskMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium risk'**
  String get runRiskMedium;

  /// No description provided for @runRiskCritical.
  ///
  /// In en, this message translates to:
  /// **'Critical risk'**
  String get runRiskCritical;

  /// No description provided for @runRemoteElevation.
  ///
  /// In en, this message translates to:
  /// **'Remote escalation'**
  String get runRemoteElevation;

  /// No description provided for @runReasonedTime.
  ///
  /// In en, this message translates to:
  /// **'Reasoned for {time}'**
  String runReasonedTime(Object time);

  /// No description provided for @runExecutionTime.
  ///
  /// In en, this message translates to:
  /// **'✓ Completed ({time})'**
  String runExecutionTime(Object time);

  /// No description provided for @runFailedTime.
  ///
  /// In en, this message translates to:
  /// **'Run failed · {time}'**
  String runFailedTime(Object time);

  /// No description provided for @runModelChanged.
  ///
  /// In en, this message translates to:
  /// **'✦ Switched this chat to {model}'**
  String runModelChanged(Object model);

  /// No description provided for @runA2uiRejected.
  ///
  /// In en, this message translates to:
  /// **'A2UI rejected unregistered component “{component}” ({error})'**
  String runA2uiRejected(Object component, Object error);

  /// No description provided for @runA2uiComponent.
  ///
  /// In en, this message translates to:
  /// **'A2UI component · {component}'**
  String runA2uiComponent(Object component);

  /// No description provided for @runReadRetry.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t read {file}. Click to retry.'**
  String runReadRetry(Object file);

  /// No description provided for @runPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview {name}'**
  String runPreview(Object name);

  /// No description provided for @runZoomImage.
  ///
  /// In en, this message translates to:
  /// **'Enlarge {name}'**
  String runZoomImage(Object name);

  /// No description provided for @runInsertImage.
  ///
  /// In en, this message translates to:
  /// **'Insert {name}'**
  String runInsertImage(Object name);

  /// No description provided for @runSwitchToModel.
  ///
  /// In en, this message translates to:
  /// **'Switch chat model · {name}'**
  String runSwitchToModel(Object name);

  /// No description provided for @runChatMedia.
  ///
  /// In en, this message translates to:
  /// **'Chat media ({count})'**
  String runChatMedia(Object count);

  /// No description provided for @runGeneratePercent.
  ///
  /// In en, this message translates to:
  /// **'Generating {percent}%'**
  String runGeneratePercent(Object percent);

  /// No description provided for @runAttachments.
  ///
  /// In en, this message translates to:
  /// **'Attachments ({count})'**
  String runAttachments(Object count);

  /// No description provided for @runStarted.
  ///
  /// In en, this message translates to:
  /// **'Started · {time}'**
  String runStarted(Object time);

  /// No description provided for @runWaterfall.
  ///
  /// In en, this message translates to:
  /// **'Span waterfall ({count})'**
  String runWaterfall(Object count);

  /// No description provided for @runMemories.
  ///
  /// In en, this message translates to:
  /// **'Memories recalled: {count}'**
  String runMemories(Object count);

  /// No description provided for @runCompactions.
  ///
  /// In en, this message translates to:
  /// **'Compactions: {count}'**
  String runCompactions(Object count);

  /// No description provided for @runCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied {label}'**
  String runCopied(Object label);

  /// No description provided for @runSnapshotFailed.
  ///
  /// In en, this message translates to:
  /// **'Snapshot failed: {error}'**
  String runSnapshotFailed(Object error);

  /// No description provided for @runDebugFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open diagnostics: {error}'**
  String runDebugFailed(Object error);

  /// No description provided for @runDeleteWarning.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete “{title}” and all its messages and events?\nThis can’t be undone.'**
  String runDeleteWarning(Object title);

  /// No description provided for @runInjectionRule.
  ///
  /// In en, this message translates to:
  /// **'Rule {rule} matched “{text}”. The text was isolated as data and the run continued.'**
  String runInjectionRule(Object rule, Object text);

  /// No description provided for @runPrivacyBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked by privacy policy ({mode})'**
  String runPrivacyBlocked(Object mode);

  /// No description provided for @runPrivacyMessage.
  ///
  /// In en, this message translates to:
  /// **'Your privacy settings prevent sharing context with {model}.'**
  String runPrivacyMessage(Object model);

  /// No description provided for @runSkillActivated.
  ///
  /// In en, this message translates to:
  /// **'Skill activated · {name}'**
  String runSkillActivated(Object name);

  /// No description provided for @runSkillScore.
  ///
  /// In en, this message translates to:
  /// **'Match score: {score}%'**
  String runSkillScore(Object score);

  /// No description provided for @runModelSkill.
  ///
  /// In en, this message translates to:
  /// **'Model-selected skill · {skill}'**
  String runModelSkill(Object skill);

  /// No description provided for @runImagesCreated.
  ///
  /// In en, this message translates to:
  /// **'Generated {count} images{meta}'**
  String runImagesCreated(Object count, Object meta);

  /// No description provided for @runMatch.
  ///
  /// In en, this message translates to:
  /// **'{score}% match'**
  String runMatch(Object score);

  /// No description provided for @runRoutingModel.
  ///
  /// In en, this message translates to:
  /// **'Routing model · {name}'**
  String runRoutingModel(Object name);

  /// No description provided for @runTraceContext.
  ///
  /// In en, this message translates to:
  /// **'Context {used} / {total}'**
  String runTraceContext(Object used, Object total);

  /// No description provided for @runTraceMemory.
  ///
  /// In en, this message translates to:
  /// **'Memories recalled ({count})'**
  String runTraceMemory(Object count);

  /// No description provided for @runMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}m ago'**
  String runMinutesAgo(Object count);

  /// No description provided for @runHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}h ago'**
  String runHoursAgo(Object count);

  /// No description provided for @runTraceStep.
  ///
  /// In en, this message translates to:
  /// **'Step · {name}'**
  String runTraceStep(Object name);

  /// No description provided for @runTraceModel.
  ///
  /// In en, this message translates to:
  /// **'Model · {name}'**
  String runTraceModel(Object name);

  /// No description provided for @runTraceContextStrategy.
  ///
  /// In en, this message translates to:
  /// **'Context · {name}'**
  String runTraceContextStrategy(Object name);

  /// No description provided for @runStepNumber.
  ///
  /// In en, this message translates to:
  /// **'Step {step}'**
  String runStepNumber(Object step);

  /// No description provided for @runJsonEncodeFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t encode JSON: {error}'**
  String runJsonEncodeFailed(Object error);

  /// No description provided for @runToolSteps.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 tool step} other{{count} tool steps}}'**
  String runToolSteps(int count);

  /// No description provided for @runSteps.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Execution · 1 step} other{Execution · {count} steps}}'**
  String runSteps(int count);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
