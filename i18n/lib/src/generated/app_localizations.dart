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
/// import 'generated/app_localizations.dart';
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

  /// No description provided for @appResizeSidebarTooltip.
  ///
  /// In en, this message translates to:
  /// **'Drag to resize · Double-click to reset'**
  String get appResizeSidebarTooltip;

  /// No description provided for @appResizeLeftSidebar.
  ///
  /// In en, this message translates to:
  /// **'Resize left sidebar'**
  String get appResizeLeftSidebar;

  /// No description provided for @appResizeRightSidebar.
  ///
  /// In en, this message translates to:
  /// **'Resize right sidebar'**
  String get appResizeRightSidebar;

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
  /// **'This device and paired controllers'**
  String get devicePanelTitle;

  /// No description provided for @devicePanelIntro.
  ///
  /// In en, this message translates to:
  /// **'Scan the QR code or enter the six-digit pairing code on your phone. Your computer runs commands from your phone and sends approval requests back to it.'**
  String get devicePanelIntro;

  /// No description provided for @devicePairedList.
  ///
  /// In en, this message translates to:
  /// **'Paired devices'**
  String get devicePairedList;

  /// No description provided for @deviceEmptyList.
  ///
  /// In en, this message translates to:
  /// **'No controllers paired yet.'**
  String get deviceEmptyList;

  /// No description provided for @deviceLocalNode.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get deviceLocalNode;

  /// No description provided for @devicePairTitle.
  ///
  /// In en, this message translates to:
  /// **'Pair a phone with this computer'**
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
  /// **'Paired with desktop'**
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
  /// **'Connect to the desktop first.'**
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
  /// **'Configure your local Zora connection and appearance.'**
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

  /// No description provided for @settingsParamToolCalling.
  ///
  /// In en, this message translates to:
  /// **'Tool calling protocol'**
  String get settingsParamToolCalling;

  /// No description provided for @settingsParamToolCallingHint.
  ///
  /// In en, this message translates to:
  /// **'The default (prompt) describes tools in the prompt. Select native only if the endpoint supports native tool calls.'**
  String get settingsParamToolCallingHint;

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

  /// No description provided for @skillOnlyManual.
  ///
  /// In en, this message translates to:
  /// **'Manual only'**
  String get skillOnlyManual;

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
  /// **'Encrypted remote command'**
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
  /// **'Tool result preview'**
  String get runToolResultPreview;

  /// No description provided for @runStateDelta.
  ///
  /// In en, this message translates to:
  /// **'State changes'**
  String get runStateDelta;

  /// No description provided for @runRecoverableError.
  ///
  /// In en, this message translates to:
  /// **'Recoverable error'**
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
  /// **'Connection · Chat ID and status · Event counts and types · Messages · Display order · Replay status'**
  String get runDebugChecklist;

  /// No description provided for @runCaptureTime.
  ///
  /// In en, this message translates to:
  /// **'Captured'**
  String get runCaptureTime;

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

  /// No description provided for @runSearchHistory.
  ///
  /// In en, this message translates to:
  /// **'Search task history…'**
  String get runSearchHistory;

  /// No description provided for @runRecentChats.
  ///
  /// In en, this message translates to:
  /// **'Recent chats'**
  String get runRecentChats;

  /// No description provided for @runArchivedChats.
  ///
  /// In en, this message translates to:
  /// **'Archived chats'**
  String get runArchivedChats;

  /// No description provided for @runPinChat.
  ///
  /// In en, this message translates to:
  /// **'Pin chat'**
  String get runPinChat;

  /// No description provided for @runPinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get runPinned;

  /// No description provided for @runUnpinChat.
  ///
  /// In en, this message translates to:
  /// **'Unpin chat'**
  String get runUnpinChat;

  /// No description provided for @runRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get runRename;

  /// No description provided for @runExportMarkdown.
  ///
  /// In en, this message translates to:
  /// **'Export Markdown'**
  String get runExportMarkdown;

  /// No description provided for @runExportUser.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get runExportUser;

  /// No description provided for @runExportEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved text messages to export.'**
  String get runExportEmpty;

  /// No description provided for @runExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t export this chat. Check your connection and file permissions, then try again.'**
  String get runExportFailed;

  /// No description provided for @runArchiveChat.
  ///
  /// In en, this message translates to:
  /// **'Archive chat'**
  String get runArchiveChat;

  /// No description provided for @runUnarchiveChat.
  ///
  /// In en, this message translates to:
  /// **'Unarchive chat'**
  String get runUnarchiveChat;

  /// No description provided for @runDeleteConversation.
  ///
  /// In en, this message translates to:
  /// **'Delete chat'**
  String get runDeleteConversation;

  /// No description provided for @galleryIcons.
  ///
  /// In en, this message translates to:
  /// **'Icons'**
  String get galleryIcons;

  /// No description provided for @galleryIconsHint.
  ///
  /// In en, this message translates to:
  /// **'24 × 24 grid with rounded 1.8 px strokes'**
  String get galleryIconsHint;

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
  /// **'Finished'**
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

  /// No description provided for @deviceControl.
  ///
  /// In en, this message translates to:
  /// **'Controller'**
  String get deviceControl;

  /// No description provided for @deviceWebControl.
  ///
  /// In en, this message translates to:
  /// **'Web controller'**
  String get deviceWebControl;

  /// No description provided for @deviceDesktopControl.
  ///
  /// In en, this message translates to:
  /// **'{platform} controller'**
  String deviceDesktopControl(String platform);

  /// No description provided for @settingsEndpointSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save the Agent Runtime address.'**
  String get settingsEndpointSaveError;

  /// No description provided for @settingsFileAccessHint.
  ///
  /// In en, this message translates to:
  /// **'Check file access permissions and try again.'**
  String get settingsFileAccessHint;

  /// No description provided for @settingsProbeLatency.
  ///
  /// In en, this message translates to:
  /// **'Test passed · {ms} ms'**
  String settingsProbeLatency(String ms);

  /// No description provided for @settingsOpenAiImage.
  ///
  /// In en, this message translates to:
  /// **'OpenAI Image'**
  String get settingsOpenAiImage;

  /// No description provided for @settingsMiniMaxImage.
  ///
  /// In en, this message translates to:
  /// **'MiniMax Image'**
  String get settingsMiniMaxImage;

  /// No description provided for @settingsMockImage.
  ///
  /// In en, this message translates to:
  /// **'Mock Local Image'**
  String get settingsMockImage;

  /// No description provided for @settingsOperationErrorCode.
  ///
  /// In en, this message translates to:
  /// **'{message} ({code})'**
  String settingsOperationErrorCode(String message, String code);

  /// No description provided for @skillNoDeclaredTriggers.
  ///
  /// In en, this message translates to:
  /// **'No triggers declared'**
  String get skillNoDeclaredTriggers;

  /// No description provided for @skillHistoryEntry.
  ///
  /// In en, this message translates to:
  /// **'{time} · {version} · {selection} · {status}'**
  String skillHistoryEntry(
    String time,
    String version,
    String selection,
    String status,
  );

  /// No description provided for @translationUnregisteredPlugin.
  ///
  /// In en, this message translates to:
  /// **'This plugin is not registered.'**
  String get translationUnregisteredPlugin;

  /// No description provided for @runTraceJson.
  ///
  /// In en, this message translates to:
  /// **'trace JSON'**
  String get runTraceJson;

  /// No description provided for @runTraceSpanId.
  ///
  /// In en, this message translates to:
  /// **'Span: {id}'**
  String runTraceSpanId(String id);

  /// No description provided for @runTraceParentId.
  ///
  /// In en, this message translates to:
  /// **'Parent: {id}'**
  String runTraceParentId(String id);

  /// No description provided for @runArguments.
  ///
  /// In en, this message translates to:
  /// **'Arguments'**
  String get runArguments;

  /// No description provided for @runRevision.
  ///
  /// In en, this message translates to:
  /// **'Revision {revision}'**
  String runRevision(int revision);

  /// No description provided for @runChangeCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change} other{{count} changes}}'**
  String runChangeCount(int count);

  /// No description provided for @runTimeMs.
  ///
  /// In en, this message translates to:
  /// **'{duration}ms'**
  String runTimeMs(String duration);

  /// No description provided for @runTimeSeconds.
  ///
  /// In en, this message translates to:
  /// **'{duration}s'**
  String runTimeSeconds(String duration);

  /// No description provided for @runTimeMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m {seconds}s'**
  String runTimeMinutes(int minutes, int seconds);

  /// No description provided for @runCalendarDate.
  ///
  /// In en, this message translates to:
  /// **'{month}/{day}'**
  String runCalendarDate(int month, int day);

  /// No description provided for @runTraceFirstToken.
  ///
  /// In en, this message translates to:
  /// **'First token · {time}'**
  String runTraceFirstToken(String time);

  /// No description provided for @runTraceTokens.
  ///
  /// In en, this message translates to:
  /// **'{before} → {after} tokens'**
  String runTraceTokens(int before, int after);

  /// No description provided for @runTraceCompact.
  ///
  /// In en, this message translates to:
  /// **'Compaction'**
  String get runTraceCompact;

  /// No description provided for @runTraceMicro.
  ///
  /// In en, this message translates to:
  /// **'Light compaction'**
  String get runTraceMicro;

  /// No description provided for @runTraceSummary.
  ///
  /// In en, this message translates to:
  /// **'Rolling summary'**
  String get runTraceSummary;

  /// No description provided for @runTraceUnchanged.
  ///
  /// In en, this message translates to:
  /// **'No compaction'**
  String get runTraceUnchanged;

  /// No description provided for @runSimpleTask.
  ///
  /// In en, this message translates to:
  /// **'Simple task'**
  String get runSimpleTask;

  /// No description provided for @runComplexTask.
  ///
  /// In en, this message translates to:
  /// **'Complex task'**
  String get runComplexTask;

  /// No description provided for @runOtherThinking.
  ///
  /// In en, this message translates to:
  /// **'Reasoning: {mode}'**
  String runOtherThinking(String mode);

  /// No description provided for @runLocalOnly.
  ///
  /// In en, this message translates to:
  /// **'This device only'**
  String get runLocalOnly;

  /// No description provided for @runAllowLan.
  ///
  /// In en, this message translates to:
  /// **'Local network allowed'**
  String get runAllowLan;

  /// No description provided for @runAllowCloud.
  ///
  /// In en, this message translates to:
  /// **'Cloud allowed'**
  String get runAllowCloud;

  /// No description provided for @runQueue.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get runQueue;

  /// No description provided for @runAwaitingInput.
  ///
  /// In en, this message translates to:
  /// **'Waiting for input'**
  String get runAwaitingInput;

  /// No description provided for @runYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get runYes;

  /// No description provided for @runNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get runNo;

  /// No description provided for @runEventSequence.
  ///
  /// In en, this message translates to:
  /// **'Event {sequence}'**
  String runEventSequence(String sequence);

  /// No description provided for @runReplayed.
  ///
  /// In en, this message translates to:
  /// **'Replayed'**
  String get runReplayed;

  /// No description provided for @runEventMetadata.
  ///
  /// In en, this message translates to:
  /// **'ID: {id} · Source: {source} · Time: {time}'**
  String runEventMetadata(String id, String source, String time);

  /// No description provided for @runUnknownComponent.
  ///
  /// In en, this message translates to:
  /// **'Unknown component'**
  String get runUnknownComponent;

  /// No description provided for @runComponentBlocked.
  ///
  /// In en, this message translates to:
  /// **'Component not allowed'**
  String get runComponentBlocked;

  /// No description provided for @runAttachmentImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get runAttachmentImage;

  /// No description provided for @runAttachmentFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get runAttachmentFile;

  /// No description provided for @runStep.
  ///
  /// In en, this message translates to:
  /// **'Step'**
  String get runStep;

  /// No description provided for @runState.
  ///
  /// In en, this message translates to:
  /// **'State'**
  String get runState;

  /// No description provided for @galleryShowcase.
  ///
  /// In en, this message translates to:
  /// **'Zora Sage components'**
  String get galleryShowcase;

  /// No description provided for @galleryInteraction.
  ///
  /// In en, this message translates to:
  /// **'Interactive examples'**
  String get galleryInteraction;

  /// No description provided for @galleryWidgets.
  ///
  /// In en, this message translates to:
  /// **'Widgets'**
  String get galleryWidgets;

  /// No description provided for @galleryVoice.
  ///
  /// In en, this message translates to:
  /// **'Voice input'**
  String get galleryVoice;

  /// No description provided for @galleryDefault.
  ///
  /// In en, this message translates to:
  /// **'Default state'**
  String get galleryDefault;

  /// No description provided for @galleryShell.
  ///
  /// In en, this message translates to:
  /// **'App shell'**
  String get galleryShell;

  /// No description provided for @galleryResponsive.
  ///
  /// In en, this message translates to:
  /// **'Responsive shell'**
  String get galleryResponsive;

  /// No description provided for @galleryAdaptive.
  ///
  /// In en, this message translates to:
  /// **'Adaptive layout'**
  String get galleryAdaptive;

  /// No description provided for @galleryTitle.
  ///
  /// In en, this message translates to:
  /// **'Common components · Zora Sage UI Kit'**
  String get galleryTitle;

  /// No description provided for @galleryReset.
  ///
  /// In en, this message translates to:
  /// **'Reset interactions'**
  String get galleryReset;

  /// No description provided for @galleryLocal.
  ///
  /// In en, this message translates to:
  /// **'Local sandbox'**
  String get galleryLocal;

  /// No description provided for @galleryAll.
  ///
  /// In en, this message translates to:
  /// **'All events'**
  String get galleryAll;

  /// No description provided for @galleryOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get galleryOverview;

  /// No description provided for @galleryPrimary.
  ///
  /// In en, this message translates to:
  /// **'Primary'**
  String get galleryPrimary;

  /// No description provided for @gallerySecondary.
  ///
  /// In en, this message translates to:
  /// **'Secondary'**
  String get gallerySecondary;

  /// No description provided for @galleryOutline.
  ///
  /// In en, this message translates to:
  /// **'Outline'**
  String get galleryOutline;

  /// No description provided for @galleryGhost.
  ///
  /// In en, this message translates to:
  /// **'Ghost'**
  String get galleryGhost;

  /// No description provided for @galleryDanger.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get galleryDanger;

  /// No description provided for @galleryButtons.
  ///
  /// In en, this message translates to:
  /// **'1. Buttons'**
  String get galleryButtons;

  /// No description provided for @galleryButtonsHint.
  ///
  /// In en, this message translates to:
  /// **'Use pill buttons for primary actions and secondary or outline buttons for supporting actions. Disabled buttons use 45% opacity.'**
  String get galleryButtonsHint;

  /// No description provided for @galleryVariants.
  ///
  /// In en, this message translates to:
  /// **'Variants'**
  String get galleryVariants;

  /// No description provided for @gallerySizes.
  ///
  /// In en, this message translates to:
  /// **'Sizes, icons and states'**
  String get gallerySizes;

  /// No description provided for @gallerySmall.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get gallerySmall;

  /// No description provided for @galleryWithIcon.
  ///
  /// In en, this message translates to:
  /// **'With icon'**
  String get galleryWithIcon;

  /// No description provided for @galleryIconButton.
  ///
  /// In en, this message translates to:
  /// **'Icon button'**
  String get galleryIconButton;

  /// No description provided for @galleryInactive.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get galleryInactive;

  /// No description provided for @galleryInputs.
  ///
  /// In en, this message translates to:
  /// **'2. Inputs and selection'**
  String get galleryInputs;

  /// No description provided for @galleryInputsHint.
  ///
  /// In en, this message translates to:
  /// **'Inputs have a 12 px corner radius. Search fields are pill shaped. The border highlights on focus.'**
  String get galleryInputsHint;

  /// No description provided for @galleryInput.
  ///
  /// In en, this message translates to:
  /// **'Default input'**
  String get galleryInput;

  /// No description provided for @galleryWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Enter a workspace name or path…'**
  String get galleryWorkspace;

  /// No description provided for @galleryPathHint.
  ///
  /// In en, this message translates to:
  /// **'Accepts relative paths and local directories'**
  String get galleryPathHint;

  /// No description provided for @galleryValidation.
  ///
  /// In en, this message translates to:
  /// **'Validation error'**
  String get galleryValidation;

  /// No description provided for @galleryPort.
  ///
  /// In en, this message translates to:
  /// **'Enter a port between 1 and 65535'**
  String get galleryPort;

  /// No description provided for @galleryDropdown.
  ///
  /// In en, this message translates to:
  /// **'Dropdown'**
  String get galleryDropdown;

  /// No description provided for @galleryRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get galleryRecommended;

  /// No description provided for @galleryGeneral.
  ///
  /// In en, this message translates to:
  /// **'General chat'**
  String get galleryGeneral;

  /// No description provided for @galleryInference.
  ///
  /// In en, this message translates to:
  /// **'Local inference'**
  String get galleryInference;

  /// No description provided for @gallerySearchLabel.
  ///
  /// In en, this message translates to:
  /// **'Search and disabled fields'**
  String get gallerySearchLabel;

  /// No description provided for @gallerySearch.
  ///
  /// In en, this message translates to:
  /// **'Search skills, commands or files…'**
  String get gallerySearch;

  /// No description provided for @galleryReadOnlyConfig.
  ///
  /// In en, this message translates to:
  /// **'Read-only configuration (127.0.0.1:4190)'**
  String get galleryReadOnlyConfig;

  /// No description provided for @galleryMultiline.
  ///
  /// In en, this message translates to:
  /// **'Multiline input'**
  String get galleryMultiline;

  /// No description provided for @galleryMultilineHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a command or paste logs. Press Shift + Enter for a new line…'**
  String get galleryMultilineHint;

  /// No description provided for @galleryControls.
  ///
  /// In en, this message translates to:
  /// **'3. Controls'**
  String get galleryControls;

  /// No description provided for @galleryControlsHint.
  ///
  /// In en, this message translates to:
  /// **'Selected controls use the primary theme color.'**
  String get galleryControlsHint;

  /// No description provided for @gallerySwitch.
  ///
  /// In en, this message translates to:
  /// **'Switches'**
  String get gallerySwitch;

  /// No description provided for @galleryDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get galleryDisabled;

  /// No description provided for @galleryCheckbox.
  ///
  /// In en, this message translates to:
  /// **'Checkboxes'**
  String get galleryCheckbox;

  /// No description provided for @galleryAutoApprove.
  ///
  /// In en, this message translates to:
  /// **'Auto-approve'**
  String get galleryAutoApprove;

  /// No description provided for @galleryKeepLogs.
  ///
  /// In en, this message translates to:
  /// **'Keep logs'**
  String get galleryKeepLogs;

  /// No description provided for @galleryLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get galleryLocked;

  /// No description provided for @galleryRadio.
  ///
  /// In en, this message translates to:
  /// **'Radio buttons'**
  String get galleryRadio;

  /// No description provided for @galleryCloud.
  ///
  /// In en, this message translates to:
  /// **'Cloud container'**
  String get galleryCloud;

  /// No description provided for @galleryReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read only'**
  String get galleryReadOnly;

  /// No description provided for @galleryBadges.
  ///
  /// In en, this message translates to:
  /// **'4. Badges and chips'**
  String get galleryBadges;

  /// No description provided for @galleryBadgesHint.
  ///
  /// In en, this message translates to:
  /// **'Badges indicate status. Select a chip to change the filter.'**
  String get galleryBadgesHint;

  /// No description provided for @galleryStatus.
  ///
  /// In en, this message translates to:
  /// **'Status badges'**
  String get galleryStatus;

  /// No description provided for @galleryNormal.
  ///
  /// In en, this message translates to:
  /// **'Healthy'**
  String get galleryNormal;

  /// No description provided for @galleryRejected.
  ///
  /// In en, this message translates to:
  /// **'High risk blocked'**
  String get galleryRejected;

  /// No description provided for @galleryAnalysis.
  ///
  /// In en, this message translates to:
  /// **'Read-only analysis'**
  String get galleryAnalysis;

  /// No description provided for @galleryChips.
  ///
  /// In en, this message translates to:
  /// **'Filter and removable chips'**
  String get galleryChips;

  /// No description provided for @galleryTool.
  ///
  /// In en, this message translates to:
  /// **'Tool call'**
  String get galleryTool;

  /// No description provided for @galleryApproval.
  ///
  /// In en, this message translates to:
  /// **'Manual approval'**
  String get galleryApproval;

  /// No description provided for @galleryTabs.
  ///
  /// In en, this message translates to:
  /// **'5. Segments and tabs'**
  String get galleryTabs;

  /// No description provided for @galleryTabsHint.
  ///
  /// In en, this message translates to:
  /// **'Use segments to change views and underlined tabs to group related content.'**
  String get galleryTabsHint;

  /// No description provided for @gallerySegments.
  ///
  /// In en, this message translates to:
  /// **'Segmented control'**
  String get gallerySegments;

  /// No description provided for @galleryParameters.
  ///
  /// In en, this message translates to:
  /// **'Parameters'**
  String get galleryParameters;

  /// No description provided for @galleryLogs.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get galleryLogs;

  /// No description provided for @galleryUnderlined.
  ///
  /// In en, this message translates to:
  /// **'Underlined tabs'**
  String get galleryUnderlined;

  /// No description provided for @galleryInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed (4)'**
  String get galleryInstalled;

  /// No description provided for @galleryPending.
  ///
  /// In en, this message translates to:
  /// **'Pending (7)'**
  String get galleryPending;

  /// No description provided for @galleryDiscover.
  ///
  /// In en, this message translates to:
  /// **'Discover'**
  String get galleryDiscover;

  /// No description provided for @galleryAlerts.
  ///
  /// In en, this message translates to:
  /// **'6. Alerts and popovers'**
  String get galleryAlerts;

  /// No description provided for @galleryAlertsHint.
  ///
  /// In en, this message translates to:
  /// **'Popover menus have no arrow. Inline alerts distinguish information, success and risk.'**
  String get galleryAlertsHint;

  /// No description provided for @galleryIndexed.
  ///
  /// In en, this message translates to:
  /// **'Local workspace index synced. 18 files are available.'**
  String get galleryIndexed;

  /// No description provided for @galleryConfirmation.
  ///
  /// In en, this message translates to:
  /// **'A high-risk shell command requires approval before it can run.'**
  String get galleryConfirmation;

  /// No description provided for @galleryRisk.
  ///
  /// In en, this message translates to:
  /// **'Risk warning'**
  String get galleryRisk;

  /// No description provided for @galleryPreview.
  ///
  /// In en, this message translates to:
  /// **'This preview does not run commands.'**
  String get galleryPreview;

  /// No description provided for @galleryView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get galleryView;

  /// No description provided for @galleryProgress.
  ///
  /// In en, this message translates to:
  /// **'Vector indexing'**
  String get galleryProgress;

  /// No description provided for @galleryOpenMenu.
  ///
  /// In en, this message translates to:
  /// **'Open menu'**
  String get galleryOpenMenu;

  /// No description provided for @galleryCamera.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get galleryCamera;

  /// No description provided for @galleryPhotos.
  ///
  /// In en, this message translates to:
  /// **'Choose a photo'**
  String get galleryPhotos;

  /// No description provided for @galleryAttachment.
  ///
  /// In en, this message translates to:
  /// **'Choose a file'**
  String get galleryAttachment;

  /// No description provided for @galleryMenu.
  ///
  /// In en, this message translates to:
  /// **'Popover menu'**
  String get galleryMenu;

  /// No description provided for @appWebDocument.
  ///
  /// In en, this message translates to:
  /// **'Document {id}'**
  String appWebDocument(String id);

  /// No description provided for @appWebRelease.
  ///
  /// In en, this message translates to:
  /// **'Unload background views'**
  String get appWebRelease;

  /// No description provided for @appWebStatus.
  ///
  /// In en, this message translates to:
  /// **'Resident {ids}   Loaded in {duration} ms'**
  String appWebStatus(String ids, String duration);

  /// No description provided for @appLocalNetwork.
  ///
  /// In en, this message translates to:
  /// **'Zora needs local network access to connect to the desktop app on the same Wi-Fi network.'**
  String get appLocalNetwork;

  /// No description provided for @runtimeHostWebSocket.
  ///
  /// In en, this message translates to:
  /// **'Please connect to Zora Agent via WebSocket.'**
  String get runtimeHostWebSocket;

  /// No description provided for @runtimeHostNoRoute.
  ///
  /// In en, this message translates to:
  /// **'No route for {path}'**
  String runtimeHostNoRoute(String path);

  /// No description provided for @runtimeHostInvalidCommand.
  ///
  /// In en, this message translates to:
  /// **'Invalid command format'**
  String get runtimeHostInvalidCommand;

  /// No description provided for @runtimeHostThreadBusy.
  ///
  /// In en, this message translates to:
  /// **'A task is already running in this chat. Wait for it to finish.'**
  String get runtimeHostThreadBusy;

  /// No description provided for @runtimeHostThreadDeleted.
  ///
  /// In en, this message translates to:
  /// **'This chat was deleted. Send your message in a new chat.'**
  String get runtimeHostThreadDeleted;

  /// No description provided for @runtimeHostDuplicateRun.
  ///
  /// In en, this message translates to:
  /// **'A run with this ID already exists.'**
  String get runtimeHostDuplicateRun;

  /// No description provided for @runtimeHostNotAuthenticated.
  ///
  /// In en, this message translates to:
  /// **'Connect and authenticate this device first.'**
  String get runtimeHostNotAuthenticated;

  /// No description provided for @runtimeHostLocalAdmin.
  ///
  /// In en, this message translates to:
  /// **'Perform this action on the local desktop.'**
  String get runtimeHostLocalAdmin;

  /// No description provided for @runtimeHostRemote.
  ///
  /// In en, this message translates to:
  /// **'Submit the task through a paired device.'**
  String get runtimeHostRemote;

  /// No description provided for @runtimeHostPairInput.
  ///
  /// In en, this message translates to:
  /// **'A pairing code and client ID are required.'**
  String get runtimeHostPairInput;

  /// No description provided for @runtimeHostPairRequired.
  ///
  /// In en, this message translates to:
  /// **'Pair this device first.'**
  String get runtimeHostPairRequired;

  /// No description provided for @runtimeHostTarget.
  ///
  /// In en, this message translates to:
  /// **'The destination device does not match.'**
  String get runtimeHostTarget;

  /// No description provided for @runtimeHostExpired.
  ///
  /// In en, this message translates to:
  /// **'The remote command expired.'**
  String get runtimeHostExpired;

  /// No description provided for @runtimeHostVerify.
  ///
  /// In en, this message translates to:
  /// **'Unable to verify the remote command. Check device pairing.'**
  String get runtimeHostVerify;

  /// No description provided for @runtimeHostUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This device does not support that remote command.'**
  String get runtimeHostUnsupported;

  /// No description provided for @runtimeReplayVersion.
  ///
  /// In en, this message translates to:
  /// **'Unsupported replay_version: {version}'**
  String runtimeReplayVersion(String version);

  /// No description provided for @runtimeReplayRange.
  ///
  /// In en, this message translates to:
  /// **'through_seq must cover from_seq or describe an empty history'**
  String get runtimeReplayRange;

  /// No description provided for @runtimeReplayRunMissing.
  ///
  /// In en, this message translates to:
  /// **'Run not found: {id}'**
  String runtimeReplayRunMissing(String id);

  /// No description provided for @runtimeReplayInvalidEnd.
  ///
  /// In en, this message translates to:
  /// **'Invalid through_seq ({end}) for high_watermark ({latest})'**
  String runtimeReplayInvalidEnd(num end, num latest);

  /// No description provided for @runtimeReplayAhead.
  ///
  /// In en, this message translates to:
  /// **'from_seq ({start}) is ahead of high_watermark ({latest})'**
  String runtimeReplayAhead(num start, num latest);

  /// No description provided for @runtimeReplayGap.
  ///
  /// In en, this message translates to:
  /// **'History gap before seq {seq}'**
  String runtimeReplayGap(num seq);

  /// No description provided for @runtimeReplayMissing.
  ///
  /// In en, this message translates to:
  /// **'Missing sequence {expected} before {actual}'**
  String runtimeReplayMissing(num expected, num actual);

  /// No description provided for @runtimeReplayDecode.
  ///
  /// In en, this message translates to:
  /// **'Cannot decode event_log sequence {seq}'**
  String runtimeReplayDecode(num seq);

  /// No description provided for @runtimeHostApprovalRun.
  ///
  /// In en, this message translates to:
  /// **'No active run found for approval_id: {id}'**
  String runtimeHostApprovalRun(String id);

  /// No description provided for @runtimeHostApprovalTool.
  ///
  /// In en, this message translates to:
  /// **'No pending tool call for approval {id}'**
  String runtimeHostApprovalTool(String id);

  /// No description provided for @runtimeHostDenied.
  ///
  /// In en, this message translates to:
  /// **'User denied execution permission.'**
  String get runtimeHostDenied;

  /// No description provided for @runtimeHostCannotPause.
  ///
  /// In en, this message translates to:
  /// **'Cannot pause a run in state {status}'**
  String runtimeHostCannotPause(String status);

  /// No description provided for @runtimeHostToolRunning.
  ///
  /// In en, this message translates to:
  /// **'Cannot pause while a tool is running'**
  String get runtimeHostToolRunning;

  /// No description provided for @runtimeHostFailure.
  ///
  /// In en, this message translates to:
  /// **'Command processing failed'**
  String get runtimeHostFailure;

  /// No description provided for @runtimeHostOutcome.
  ///
  /// In en, this message translates to:
  /// **'Could not verify command outcome'**
  String get runtimeHostOutcome;

  /// No description provided for @runtimeHostDesktopSkills.
  ///
  /// In en, this message translates to:
  /// **'Manage skills from the desktop app.'**
  String get runtimeHostDesktopSkills;

  /// No description provided for @runtimeHostThreadTitle.
  ///
  /// In en, this message translates to:
  /// **'Invalid thread_id or title'**
  String get runtimeHostThreadTitle;

  /// No description provided for @runtimeHostThreadExists.
  ///
  /// In en, this message translates to:
  /// **'Thread already exists'**
  String get runtimeHostThreadExists;

  /// No description provided for @runtimeHostThreadId.
  ///
  /// In en, this message translates to:
  /// **'Invalid thread_id'**
  String get runtimeHostThreadId;

  /// No description provided for @runtimeHostThreadMissing.
  ///
  /// In en, this message translates to:
  /// **'Thread not found'**
  String get runtimeHostThreadMissing;

  /// No description provided for @runtimeHostTitleRequired.
  ///
  /// In en, this message translates to:
  /// **'Title is required'**
  String get runtimeHostTitleRequired;

  /// No description provided for @runtimeHostCursorLimit.
  ///
  /// In en, this message translates to:
  /// **'Invalid before_id or limit'**
  String get runtimeHostCursorLimit;

  /// No description provided for @runtimeHostCursor.
  ///
  /// In en, this message translates to:
  /// **'Invalid before_id'**
  String get runtimeHostCursor;

  /// No description provided for @runtimeHostDesktopManagement.
  ///
  /// In en, this message translates to:
  /// **'Use Zora Self-Management on the local desktop.'**
  String get runtimeHostDesktopManagement;

  /// No description provided for @runtimeHostRunId.
  ///
  /// In en, this message translates to:
  /// **'Invalid run_id'**
  String get runtimeHostRunId;

  /// No description provided for @runtimeHostRunMissing.
  ///
  /// In en, this message translates to:
  /// **'Run not found'**
  String get runtimeHostRunMissing;

  /// No description provided for @runtimeHostRunEnded.
  ///
  /// In en, this message translates to:
  /// **'Run has ended'**
  String get runtimeHostRunEnded;

  /// No description provided for @runtimeHostModelId.
  ///
  /// In en, this message translates to:
  /// **'Invalid model_id'**
  String get runtimeHostModelId;

  /// No description provided for @runtimeHostIdRequired.
  ///
  /// In en, this message translates to:
  /// **'id required'**
  String get runtimeHostIdRequired;

  /// No description provided for @runtimeHostApprovalInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid approval request'**
  String get runtimeHostApprovalInvalid;

  /// No description provided for @runtimeHostApprovalMissing.
  ///
  /// In en, this message translates to:
  /// **'No matching pending approval'**
  String get runtimeHostApprovalMissing;

  /// No description provided for @runtimeHostDesktopApproval.
  ///
  /// In en, this message translates to:
  /// **'Approve history cleanup on the local desktop.'**
  String get runtimeHostDesktopApproval;

  /// No description provided for @runtimeHostFieldInvalid.
  ///
  /// In en, this message translates to:
  /// **'{field} is invalid'**
  String runtimeHostFieldInvalid(String field);

  /// No description provided for @runtimeHostModelMissing.
  ///
  /// In en, this message translates to:
  /// **'Model {id} was not found'**
  String runtimeHostModelMissing(String id);

  /// No description provided for @runtimeHostCannotResume.
  ///
  /// In en, this message translates to:
  /// **'Cannot resume a run in state {status}'**
  String runtimeHostCannotResume(String status);

  /// No description provided for @runtimeAgentEmpty.
  ///
  /// In en, this message translates to:
  /// **'(The model returned no text.)'**
  String get runtimeAgentEmpty;

  /// No description provided for @runtimeAgentUploadedImage.
  ///
  /// In en, this message translates to:
  /// **'Please review the image I uploaded.'**
  String get runtimeAgentUploadedImage;

  /// No description provided for @runtimeAgentImageRequest.
  ///
  /// In en, this message translates to:
  /// **'[Image generation request]'**
  String get runtimeAgentImageRequest;

  /// No description provided for @runtimeAgentSkillInvalid.
  ///
  /// In en, this message translates to:
  /// **'The skill was disabled or its files could not be verified.'**
  String get runtimeAgentSkillInvalid;

  /// No description provided for @runtimeAgentManagementOff.
  ///
  /// In en, this message translates to:
  /// **'Zora Self-Management is unavailable for this message. Enable it under Skills, then select it or turn on automatic matching.'**
  String get runtimeAgentManagementOff;

  /// No description provided for @runtimeAgentPaused.
  ///
  /// In en, this message translates to:
  /// **'Execution is paused. No action was taken.'**
  String get runtimeAgentPaused;

  /// No description provided for @runtimeAgentUnrecognized.
  ///
  /// In en, this message translates to:
  /// **'The model could not determine what you wanted. Specify the target or try again. No action was taken.'**
  String get runtimeAgentUnrecognized;

  /// No description provided for @runtimeAgentRouteInvalid.
  ///
  /// In en, this message translates to:
  /// **'The model\'s routing response was invalid. No action was taken.'**
  String get runtimeAgentRouteInvalid;

  /// No description provided for @runtimeAgentScope.
  ///
  /// In en, this message translates to:
  /// **'Please specify the target and scope. No action was taken.'**
  String get runtimeAgentScope;

  /// No description provided for @runtimeAgentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This skill is unavailable. Check its settings or select a skill manually.'**
  String get runtimeAgentUnavailable;

  /// No description provided for @runtimeAgentDesktopOnly.
  ///
  /// In en, this message translates to:
  /// **'Enable and select Zora Self-Management on the local desktop, then send a single text request.'**
  String get runtimeAgentDesktopOnly;

  /// No description provided for @runtimeAgentSkillChanged.
  ///
  /// In en, this message translates to:
  /// **'The selected skill was disabled or changed. Select it again.'**
  String get runtimeAgentSkillChanged;

  /// No description provided for @runtimeAgentManual.
  ///
  /// In en, this message translates to:
  /// **'Selected manually'**
  String get runtimeAgentManual;

  /// No description provided for @runtimeAgentMatched.
  ///
  /// In en, this message translates to:
  /// **'Matched by the model'**
  String get runtimeAgentMatched;

  /// No description provided for @runtimeAgentCommand.
  ///
  /// In en, this message translates to:
  /// **'Explicit command'**
  String get runtimeAgentCommand;

  /// No description provided for @runtimeAgentSkillLong.
  ///
  /// In en, this message translates to:
  /// **'The skill instructions are too long. Shorten them and try again.'**
  String get runtimeAgentSkillLong;

  /// No description provided for @runtimeAgentSkillStale.
  ///
  /// In en, this message translates to:
  /// **'The skill changed. Try again.'**
  String get runtimeAgentSkillStale;

  /// No description provided for @runtimeAgentSkillCancelled.
  ///
  /// In en, this message translates to:
  /// **'The skill was disabled. Actions already taken will not be undone automatically.'**
  String get runtimeAgentSkillCancelled;

  /// No description provided for @runtimeAgentSkillLoad.
  ///
  /// In en, this message translates to:
  /// **'The skill could not be loaded. Check its files and import it again.'**
  String get runtimeAgentSkillLoad;

  /// No description provided for @runtimeToolRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get runtimeToolRunning;

  /// No description provided for @runtimeToolDenied.
  ///
  /// In en, this message translates to:
  /// **'Denied'**
  String get runtimeToolDenied;

  /// No description provided for @runtimeToolFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get runtimeToolFailed;

  /// No description provided for @runtimeToolCancelled.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get runtimeToolCancelled;

  /// No description provided for @runtimeHistoryHelp.
  ///
  /// In en, this message translates to:
  /// **'Zora Self-Management counts or clears completed conversations and those interrupted by a restart, based on their last update. Use /status to check status, /history preview 1 month to count conversations, or /history delete 1 month to request deletion. Permanent deletion requires confirmation on the local desktop.'**
  String get runtimeHistoryHelp;

  /// No description provided for @runtimeHistoryScope.
  ///
  /// In en, this message translates to:
  /// **'Specify whether to count or delete conversations and give a time range. Filters apply only to the last update time. No action was taken.'**
  String get runtimeHistoryScope;

  /// No description provided for @runtimeHistoryExpired.
  ///
  /// In en, this message translates to:
  /// **'The agent restarted. Preview and confirm the scope again.'**
  String get runtimeHistoryExpired;

  /// No description provided for @runtimeHistoryRequiresLocal.
  ///
  /// In en, this message translates to:
  /// **'A valid request from the local self-management skill is required.'**
  String get runtimeHistoryRequiresLocal;

  /// No description provided for @runtimeHistoryUnapproved.
  ///
  /// In en, this message translates to:
  /// **'Deletion was not approved.'**
  String get runtimeHistoryUnapproved;

  /// No description provided for @runtimeHistoryDesktop.
  ///
  /// In en, this message translates to:
  /// **'Manage conversations on the desktop where Zora is running.'**
  String get runtimeHistoryDesktop;

  /// No description provided for @runtimeHistoryCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cleanup cancelled. No conversations were deleted.'**
  String get runtimeHistoryCancelled;

  /// No description provided for @runtimeHistoryFailed.
  ///
  /// In en, this message translates to:
  /// **'Self-management could not finish. Check permissions and whether the skill is enabled.'**
  String get runtimeHistoryFailed;

  /// No description provided for @runtimeHistoryRange.
  ///
  /// In en, this message translates to:
  /// **'Specify a time range, such as “Count conversations older than 30 days” or “Delete conversations older than one month”. You will be asked to confirm before deletion.'**
  String get runtimeHistoryRange;

  /// No description provided for @runtimeHistoryName.
  ///
  /// In en, this message translates to:
  /// **'Zora Self-Management'**
  String get runtimeHistoryName;

  /// No description provided for @runtimeHistoryDescription.
  ///
  /// In en, this message translates to:
  /// **'Check Zora’s status and count or clear local conversations by last update time. Cleanup requires approval and preserves long-term memory and user files.'**
  String get runtimeHistoryDescription;

  /// No description provided for @runtimeOrganizerName.
  ///
  /// In en, this message translates to:
  /// **'File Organizer'**
  String get runtimeOrganizerName;

  /// No description provided for @runtimeOrganizerDescription.
  ///
  /// In en, this message translates to:
  /// **'Suggest categories for a pasted list of files without accessing or moving them.'**
  String get runtimeOrganizerDescription;

  /// No description provided for @runtimeHistoryPending.
  ///
  /// In en, this message translates to:
  /// **'{n} awaiting approval'**
  String runtimeHistoryPending(num n);

  /// No description provided for @runtimeHistoryActive.
  ///
  /// In en, this message translates to:
  /// **'{n} still active'**
  String runtimeHistoryActive(num n);

  /// No description provided for @runtimeHistoryRetained.
  ///
  /// In en, this message translates to:
  /// **'Protected conversations kept ({groups}). '**
  String runtimeHistoryRetained(String groups);

  /// No description provided for @runtimeHistoryDeleted.
  ///
  /// In en, this message translates to:
  /// **'Permanently deleted {count} conversations. {skipped}{retained}Long-term memory, audit records and user files were kept.'**
  String runtimeHistoryDeleted(num count, String skipped, String retained);

  /// No description provided for @runtimeHistoryStatus.
  ///
  /// In en, this message translates to:
  /// **'Zora is running locally. Conversations including this one: {total}. Pending approvals: {pending}. Enabled skills: {enabled}/{skills}.'**
  String runtimeHistoryStatus(num total, num pending, num enabled, num skills);

  /// No description provided for @runtimeHistoryBefore.
  ///
  /// In en, this message translates to:
  /// **'last updated before {date}'**
  String runtimeHistoryBefore(String date);

  /// No description provided for @runtimeHistoryBreakdown.
  ///
  /// In en, this message translates to:
  /// **' ({finished} finished, {interrupted} interrupted before restart)'**
  String runtimeHistoryBreakdown(num finished, num interrupted);

  /// No description provided for @runtimeHistoryPreview.
  ///
  /// In en, this message translates to:
  /// **'Eligible conversations {scope}: {count}{breakdown}. {retained}Preview only. No conversations were deleted.'**
  String runtimeHistoryPreview(
    String scope,
    num count,
    String breakdown,
    String retained,
  );

  /// No description provided for @runtimeHistoryNone.
  ///
  /// In en, this message translates to:
  /// **'No eligible conversations were {scope}. {retained}'**
  String runtimeHistoryNone(String scope, String retained);

  /// No description provided for @runtimeHistoryConfirm.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete {count} conversations {scope}{breakdown}? Only the last update time is checked. Titles and content are ignored. The current conversation, active tasks and tasks awaiting approval are excluded. This cannot be undone.'**
  String runtimeHistoryConfirm(num count, String scope, String breakdown);

  /// No description provided for @runtimeToolRequest.
  ///
  /// In en, this message translates to:
  /// **'The agent wants to use {name}'**
  String runtimeToolRequest(String name);

  /// No description provided for @runtimeAgentEpisode.
  ///
  /// In en, this message translates to:
  /// **'Completed “{text}” using [{tools}]: {summary}'**
  String runtimeAgentEpisode(String text, String tools, String summary);

  /// No description provided for @runtimeSkillUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Unsupported skill command.'**
  String get runtimeSkillUnsupported;

  /// No description provided for @runtimeSkillDesktop.
  ///
  /// In en, this message translates to:
  /// **'Manage skills on the local desktop.'**
  String get runtimeSkillDesktop;

  /// No description provided for @runtimeSkillInvalidCommand.
  ///
  /// In en, this message translates to:
  /// **'Invalid command ID.'**
  String get runtimeSkillInvalidCommand;

  /// No description provided for @runtimeSkillDuplicate.
  ///
  /// In en, this message translates to:
  /// **'This command ID has already been used.'**
  String get runtimeSkillDuplicate;

  /// No description provided for @runtimeSkillError.
  ///
  /// In en, this message translates to:
  /// **'Check the skill format, directory and version, then try again.'**
  String get runtimeSkillError;

  /// No description provided for @runtimeSkillUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get runtimeSkillUnavailable;

  /// No description provided for @runtimeSkillPlatform.
  ///
  /// In en, this message translates to:
  /// **'This platform is unsupported.'**
  String get runtimeSkillPlatform;

  /// No description provided for @runtimeSkillCritical.
  ///
  /// In en, this message translates to:
  /// **'Critical permissions are unsupported.'**
  String get runtimeSkillCritical;

  /// No description provided for @runtimeSkillFile.
  ///
  /// In en, this message translates to:
  /// **'Unsupported file type or size.'**
  String get runtimeSkillFile;

  /// No description provided for @runtimeSkillFileChanged.
  ///
  /// In en, this message translates to:
  /// **'The file changed. Select it again.'**
  String get runtimeSkillFileChanged;

  /// No description provided for @runtimeSkillRead.
  ///
  /// In en, this message translates to:
  /// **'Could not read the skill file.'**
  String get runtimeSkillRead;

  /// No description provided for @runtimeSkillYamlMissing.
  ///
  /// In en, this message translates to:
  /// **'SKILL.md needs a valid YAML header.'**
  String get runtimeSkillYamlMissing;

  /// No description provided for @runtimeSkillYamlInvalid.
  ///
  /// In en, this message translates to:
  /// **'Could not parse the YAML header in SKILL.md.'**
  String get runtimeSkillYamlInvalid;

  /// No description provided for @runtimeSkillHeader.
  ///
  /// In en, this message translates to:
  /// **'Check the name and description in SKILL.md. The name must match the folder.'**
  String get runtimeSkillHeader;

  /// No description provided for @runtimeSkillNoInstructions.
  ///
  /// In en, this message translates to:
  /// **'Skill instructions cannot be empty.'**
  String get runtimeSkillNoInstructions;

  /// No description provided for @runtimeSkillDirectoryMissing.
  ///
  /// In en, this message translates to:
  /// **'The version folder is missing.'**
  String get runtimeSkillDirectoryMissing;

  /// No description provided for @runtimeSkillEntry.
  ///
  /// In en, this message translates to:
  /// **'Invalid entry point.'**
  String get runtimeSkillEntry;

  /// No description provided for @runtimeSkillEntryPath.
  ///
  /// In en, this message translates to:
  /// **'Unsafe entry path.'**
  String get runtimeSkillEntryPath;

  /// No description provided for @runtimeSkillEntryEmpty.
  ///
  /// In en, this message translates to:
  /// **'The skill entry file is empty.'**
  String get runtimeSkillEntryEmpty;

  /// No description provided for @runtimeSkillFolder.
  ///
  /// In en, this message translates to:
  /// **'Select a regular folder.'**
  String get runtimeSkillFolder;

  /// No description provided for @runtimeSkillLocalFolder.
  ///
  /// In en, this message translates to:
  /// **'Select a local skill folder.'**
  String get runtimeSkillLocalFolder;

  /// No description provided for @runtimeSkillDepth.
  ///
  /// In en, this message translates to:
  /// **'The skill directory is nested too deeply.'**
  String get runtimeSkillDepth;

  /// No description provided for @runtimeSkillFilename.
  ///
  /// In en, this message translates to:
  /// **'Unsafe file name.'**
  String get runtimeSkillFilename;

  /// No description provided for @runtimeSkillPaths.
  ///
  /// In en, this message translates to:
  /// **'Duplicate paths or too many files in the package.'**
  String get runtimeSkillPaths;

  /// No description provided for @runtimeSkillLinks.
  ///
  /// In en, this message translates to:
  /// **'Links and paths outside the folder are not allowed.'**
  String get runtimeSkillLinks;

  /// No description provided for @runtimeSkillSize.
  ///
  /// In en, this message translates to:
  /// **'SKILL.md is missing or too large.'**
  String get runtimeSkillSize;

  /// No description provided for @runtimeSkillResources.
  ///
  /// In en, this message translates to:
  /// **'The instructions reference bundled resources that require integration.'**
  String get runtimeSkillResources;

  /// No description provided for @runtimeSkillManifest.
  ///
  /// In en, this message translates to:
  /// **'Invalid built-in skill manifest.'**
  String get runtimeSkillManifest;

  /// No description provided for @runtimeSkillIntegrity.
  ///
  /// In en, this message translates to:
  /// **'Could not verify a built-in skill.'**
  String get runtimeSkillIntegrity;

  /// No description provided for @runtimeSkillMissing.
  ///
  /// In en, this message translates to:
  /// **'A built-in skill is missing.'**
  String get runtimeSkillMissing;

  /// No description provided for @runtimeSkillIncomplete.
  ///
  /// In en, this message translates to:
  /// **'The built-in skill manifest is incomplete.'**
  String get runtimeSkillIncomplete;

  /// No description provided for @runtimeSkillMetadata.
  ///
  /// In en, this message translates to:
  /// **'Invalid metadata.'**
  String get runtimeSkillMetadata;

  /// No description provided for @runtimeSkillCorrupt.
  ///
  /// In en, this message translates to:
  /// **'Skill information is damaged.'**
  String get runtimeSkillCorrupt;

  /// No description provided for @runtimeSkillManagedDirectory.
  ///
  /// In en, this message translates to:
  /// **'The managed folder is unavailable.'**
  String get runtimeSkillManagedDirectory;

  /// No description provided for @runtimeSkillInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid manifest or entry point.'**
  String get runtimeSkillInvalid;

  /// No description provided for @runtimeSkillNotFound.
  ///
  /// In en, this message translates to:
  /// **'Skill not found. Refresh the list.'**
  String get runtimeSkillNotFound;

  /// No description provided for @runtimeSkillRefresh.
  ///
  /// In en, this message translates to:
  /// **'The skill changed. Refresh the list.'**
  String get runtimeSkillRefresh;

  /// No description provided for @runtimeSkillVersion.
  ///
  /// In en, this message translates to:
  /// **'The version changed. Refresh the list.'**
  String get runtimeSkillVersion;

  /// No description provided for @runtimeSkillEnable.
  ///
  /// In en, this message translates to:
  /// **'The skill is unavailable or disabled.'**
  String get runtimeSkillEnable;

  /// No description provided for @runtimeSkillRescan.
  ///
  /// In en, this message translates to:
  /// **'The skill contents changed. Scan again.'**
  String get runtimeSkillRescan;

  /// No description provided for @runtimeSkillFix.
  ///
  /// In en, this message translates to:
  /// **'Resolve the skill issue first.'**
  String get runtimeSkillFix;

  /// No description provided for @runtimeSkillLimit.
  ///
  /// In en, this message translates to:
  /// **'Too many previews. Try again later.'**
  String get runtimeSkillLimit;

  /// No description provided for @runtimeSkillAbsolute.
  ///
  /// In en, this message translates to:
  /// **'Select an absolute path.'**
  String get runtimeSkillAbsolute;

  /// No description provided for @runtimeSkillOriginal.
  ///
  /// In en, this message translates to:
  /// **'Select the original skill folder.'**
  String get runtimeSkillOriginal;

  /// No description provided for @runtimeSkillReserved.
  ///
  /// In en, this message translates to:
  /// **'This ID is reserved for a built-in skill.'**
  String get runtimeSkillReserved;

  /// No description provided for @runtimeSkillOrigin.
  ///
  /// In en, this message translates to:
  /// **'A skill with this name comes from another folder.'**
  String get runtimeSkillOrigin;

  /// No description provided for @runtimeSkillFixConflict.
  ///
  /// In en, this message translates to:
  /// **'Resolve the ID conflict first.'**
  String get runtimeSkillFixConflict;

  /// No description provided for @runtimeSkillExpired.
  ///
  /// In en, this message translates to:
  /// **'This preview expired. Select the skill again.'**
  String get runtimeSkillExpired;

  /// No description provided for @runtimeSkillStale.
  ///
  /// In en, this message translates to:
  /// **'The skill changed. Preview it again.'**
  String get runtimeSkillStale;

  /// No description provided for @runtimeSkillCopy.
  ///
  /// In en, this message translates to:
  /// **'Could not verify the managed copy.'**
  String get runtimeSkillCopy;

  /// No description provided for @runtimeSkillRollback.
  ///
  /// In en, this message translates to:
  /// **'The selected version is unavailable.'**
  String get runtimeSkillRollback;

  /// No description provided for @runtimeSkillDependencies.
  ///
  /// In en, this message translates to:
  /// **'The version is damaged or has missing dependencies.'**
  String get runtimeSkillDependencies;

  /// No description provided for @runtimeSkillUninstall.
  ///
  /// In en, this message translates to:
  /// **'Only managed skills can be uninstalled.'**
  String get runtimeSkillUninstall;

  /// No description provided for @runtimeSkillConflict.
  ///
  /// In en, this message translates to:
  /// **'Skill ID conflict.'**
  String get runtimeSkillConflict;

  /// No description provided for @runtimeSkillGone.
  ///
  /// In en, this message translates to:
  /// **'The skill is missing or damaged.'**
  String get runtimeSkillGone;

  /// No description provided for @runtimeSkillMigrate.
  ///
  /// In en, this message translates to:
  /// **'Import the original folder to confirm migration.'**
  String get runtimeSkillMigrate;

  /// No description provided for @runtimeSkillReimport.
  ///
  /// In en, this message translates to:
  /// **'The files changed or are damaged. Import the skill again.'**
  String get runtimeSkillReimport;

  /// No description provided for @runtimeSkillTrigger.
  ///
  /// In en, this message translates to:
  /// **'Matched trigger “{trigger}”'**
  String runtimeSkillTrigger(String trigger);

  /// No description provided for @runtimeSkillMissingTool.
  ///
  /// In en, this message translates to:
  /// **'Missing tool: {name}'**
  String runtimeSkillMissingTool(String name);

  /// No description provided for @runtimeSkillRestrictedTool.
  ///
  /// In en, this message translates to:
  /// **'Only the built-in self-management skill can use {name}.'**
  String runtimeSkillRestrictedTool(String name);

  /// No description provided for @runtimeSkillEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Verify environment requirements: {value}'**
  String runtimeSkillEnvironment(String value);

  /// No description provided for @runtimeListSeparator.
  ///
  /// In en, this message translates to:
  /// **', '**
  String get runtimeListSeparator;

  /// No description provided for @runtimeImageMissing.
  ///
  /// In en, this message translates to:
  /// **'Add and enable an image model under Settings → Models → Image Generation.'**
  String get runtimeImageMissing;

  /// No description provided for @runtimeImageAttachments.
  ///
  /// In en, this message translates to:
  /// **'Direct image generation accepts only image attachments. Remove other files.'**
  String get runtimeImageAttachments;

  /// No description provided for @runtimeImageLimit.
  ///
  /// In en, this message translates to:
  /// **'Use up to four reference images per request.'**
  String get runtimeImageLimit;

  /// No description provided for @runtimeImageQwen.
  ///
  /// In en, this message translates to:
  /// **'This Qwen image model does not support reference images. Switch to Qwen-Image-Edit or Qwen-Image-2.0.'**
  String get runtimeImageQwen;

  /// No description provided for @runtimeImageGemini.
  ///
  /// In en, this message translates to:
  /// **'This Gemini-compatible endpoint or Imagen model does not accept reference images. Use the native Gemini image endpoint.'**
  String get runtimeImageGemini;

  /// No description provided for @runtimeImageMinimax.
  ///
  /// In en, this message translates to:
  /// **'This MiniMax text-to-image endpoint does not accept general reference images.'**
  String get runtimeImageMinimax;

  /// No description provided for @runtimeImageMock.
  ///
  /// In en, this message translates to:
  /// **'The mock image model cannot process reference images. Switch image models.'**
  String get runtimeImageMock;

  /// No description provided for @runtimeImageOpenai.
  ///
  /// In en, this message translates to:
  /// **'This image endpoint does not accept reference images. Switch to a model that supports image editing.'**
  String get runtimeImageOpenai;

  /// No description provided for @runtimeImageConflict.
  ///
  /// In en, this message translates to:
  /// **'Specify either size or aspectRatio.'**
  String get runtimeImageConflict;

  /// No description provided for @runtimeImageDimensions.
  ///
  /// In en, this message translates to:
  /// **'Use WIDTHxHEIGHT for size.'**
  String get runtimeImageDimensions;

  /// No description provided for @runtimeImageQualityType.
  ///
  /// In en, this message translates to:
  /// **'quality must be a string.'**
  String get runtimeImageQualityType;

  /// No description provided for @runtimeModelParameters.
  ///
  /// In en, this message translates to:
  /// **'Parameters must be an object.'**
  String get runtimeModelParameters;

  /// No description provided for @runtimeModelDimensions.
  ///
  /// In en, this message translates to:
  /// **'Image width and height must each be between 64 and 16384 pixels.'**
  String get runtimeModelDimensions;

  /// No description provided for @runtimeModelCount.
  ///
  /// In en, this message translates to:
  /// **'Image count'**
  String get runtimeModelCount;

  /// No description provided for @runtimeModelSizeHint.
  ///
  /// In en, this message translates to:
  /// **'Width x height, for example 1024x1024'**
  String get runtimeModelSizeHint;

  /// No description provided for @runtimeModelEffortHint.
  ///
  /// In en, this message translates to:
  /// **'Applies only when thinking is enabled'**
  String get runtimeModelEffortHint;

  /// No description provided for @runtimeMockResult.
  ///
  /// In en, this message translates to:
  /// **'Summarizing the tool result.'**
  String get runtimeMockResult;

  /// No description provided for @runtimeMockReply.
  ///
  /// In en, this message translates to:
  /// **'Preparing a reply with the local mock model.'**
  String get runtimeMockReply;

  /// No description provided for @runtimeImageTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Reference image {n} exceeds 10 MB.'**
  String runtimeImageTooLarge(num n);

  /// No description provided for @runtimeImageUpload.
  ///
  /// In en, this message translates to:
  /// **'Reference image {n} is unavailable. Upload it again from this device.'**
  String runtimeImageUpload(num n);

  /// No description provided for @runtimeImageRead.
  ///
  /// In en, this message translates to:
  /// **'Cannot read reference image {n}. Upload it again.'**
  String runtimeImageRead(num n);

  /// No description provided for @runtimeImageFile.
  ///
  /// In en, this message translates to:
  /// **'Reference image {n} must be a file of 10 MB or less.'**
  String runtimeImageFile(num n);

  /// No description provided for @runtimeImageFormat.
  ///
  /// In en, this message translates to:
  /// **'Invalid reference image {n}. Use a PNG, JPEG or WebP file of 10 MB or less.'**
  String runtimeImageFormat(num n);

  /// No description provided for @runtimeImageQwenLimit.
  ///
  /// In en, this message translates to:
  /// **'The current Qwen model supports up to {n} reference images.'**
  String runtimeImageQwenLimit(num n);

  /// No description provided for @runtimeImageQwenFailed.
  ///
  /// In en, this message translates to:
  /// **'Qwen image editing failed (HTTP {status}).'**
  String runtimeImageQwenFailed(num status);

  /// No description provided for @runtimeImagePrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy mode {mode} blocks the image endpoint ({endpoint}).'**
  String runtimeImagePrivacy(String mode, String endpoint);

  /// No description provided for @runtimeImageLocal.
  ///
  /// In en, this message translates to:
  /// **'Privacy mode local_only blocks non-local endpoints ({endpoint}).'**
  String runtimeImageLocal(String endpoint);

  /// No description provided for @runtimeImageLan.
  ///
  /// In en, this message translates to:
  /// **'Privacy mode allow_lan blocks public endpoints ({endpoint}).'**
  String runtimeImageLan(String endpoint);

  /// No description provided for @runtimeImageExact.
  ///
  /// In en, this message translates to:
  /// **'This model cannot guarantee an exact size of {size}. Available options: {choices}.'**
  String runtimeImageExact(String size, String choices);

  /// No description provided for @runtimeModelVision.
  ///
  /// In en, this message translates to:
  /// **'The model \"{model}\" does not accept images. Switch to a vision model and try again. (HTTP {status}: {detail})'**
  String runtimeModelVision(String model, num status, String detail);

  /// No description provided for @runtimeModelUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unsupported parameter {key}. Available parameters: {choices}.'**
  String runtimeModelUnknown(String key, String choices);

  /// No description provided for @runtimeModelInteger.
  ///
  /// In en, this message translates to:
  /// **'{key} must be an integer between {min} and {max}.'**
  String runtimeModelInteger(String key, num min, num max);

  /// No description provided for @runtimeModelString.
  ///
  /// In en, this message translates to:
  /// **'{key} must be a string.'**
  String runtimeModelString(String key);

  /// No description provided for @runtimeModelEnum.
  ///
  /// In en, this message translates to:
  /// **'Available values for {key}: {choices}.'**
  String runtimeModelEnum(String key, String choices);

  /// No description provided for @runtimeMockFailed.
  ///
  /// In en, this message translates to:
  /// **'[Mock] Tool failed: {result}'**
  String runtimeMockFailed(String result);

  /// No description provided for @runtimeMockCompleted.
  ///
  /// In en, this message translates to:
  /// **'[Mock] Task completed.\n{result}'**
  String runtimeMockCompleted(String result);

  /// No description provided for @runtimeMockTool.
  ///
  /// In en, this message translates to:
  /// **'Calling {name}.'**
  String runtimeMockTool(String name);

  /// No description provided for @runtimeMockMessage.
  ///
  /// In en, this message translates to:
  /// **'[Mock Response] This is a simulated reply to “{text}”, streamed by Zora’s local mock model.'**
  String runtimeMockMessage(String text);

  /// No description provided for @runtimeAgentNoInput.
  ///
  /// In en, this message translates to:
  /// **'Run requires user input'**
  String get runtimeAgentNoInput;

  /// No description provided for @runtimeAgentNoMessage.
  ///
  /// In en, this message translates to:
  /// **'Missing open assistant message'**
  String get runtimeAgentNoMessage;

  /// No description provided for @runtimeAgentLimit.
  ///
  /// In en, this message translates to:
  /// **'Budget exceeded'**
  String get runtimeAgentLimit;

  /// No description provided for @runtimeAgentDenied.
  ///
  /// In en, this message translates to:
  /// **'Tool call outside the current turn\'s permitted scope'**
  String get runtimeAgentDenied;

  /// No description provided for @runtimeAgentModelFailed.
  ///
  /// In en, this message translates to:
  /// **'Model inference failed'**
  String get runtimeAgentModelFailed;

  /// No description provided for @runtimeAgentToolTrigger.
  ///
  /// In en, this message translates to:
  /// **'A tool call requires a triggering message'**
  String get runtimeAgentToolTrigger;

  /// No description provided for @runtimeToolUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Tool unavailable under current configuration or privacy policy.'**
  String get runtimeToolUnavailable;

  /// No description provided for @runtimeToolError.
  ///
  /// In en, this message translates to:
  /// **'Tool execution failed'**
  String get runtimeToolError;

  /// No description provided for @runtimeToolFailure.
  ///
  /// In en, this message translates to:
  /// **'Tool failed'**
  String get runtimeToolFailure;

  /// No description provided for @runtimeToolAborted.
  ///
  /// In en, this message translates to:
  /// **'Tool aborted'**
  String get runtimeToolAborted;

  /// No description provided for @runtimeImageNoPrompt.
  ///
  /// In en, this message translates to:
  /// **'image_generate requires a non-empty prompt.'**
  String get runtimeImageNoPrompt;

  /// No description provided for @runtimeImageEmpty.
  ///
  /// In en, this message translates to:
  /// **'Image provider returned no images.'**
  String get runtimeImageEmpty;

  /// No description provided for @runtimeModelNoBody.
  ///
  /// In en, this message translates to:
  /// **'No response body stream found.'**
  String get runtimeModelNoBody;

  /// No description provided for @runtimeModelInvalidToolCall.
  ///
  /// In en, this message translates to:
  /// **'The model returned an incomplete tool call or invalid arguments.'**
  String get runtimeModelInvalidToolCall;

  /// No description provided for @runtimeModelMock.
  ///
  /// In en, this message translates to:
  /// **'Mock Local Model'**
  String get runtimeModelMock;

  /// No description provided for @runtimeModelEndpoint.
  ///
  /// In en, this message translates to:
  /// **'endpoint and model_id are required'**
  String get runtimeModelEndpoint;

  /// No description provided for @runtimeModelKey.
  ///
  /// In en, this message translates to:
  /// **'api_key is required'**
  String get runtimeModelKey;

  /// No description provided for @runtimeModelTimeout.
  ///
  /// In en, this message translates to:
  /// **'Image endpoint probe timed out'**
  String get runtimeModelTimeout;

  /// No description provided for @runtimeModelEmpty.
  ///
  /// In en, this message translates to:
  /// **'Model returned empty response'**
  String get runtimeModelEmpty;

  /// No description provided for @runtimeModelSimple.
  ///
  /// In en, this message translates to:
  /// **'Simple task probe returned empty'**
  String get runtimeModelSimple;

  /// No description provided for @runtimeModelTest.
  ///
  /// In en, this message translates to:
  /// **'model.test must succeed before model.add'**
  String get runtimeModelTest;

  /// No description provided for @runtimeModelProbeInvalid.
  ///
  /// In en, this message translates to:
  /// **'Unknown or expired probe_id'**
  String get runtimeModelProbeInvalid;

  /// No description provided for @runtimeModelProbeFailed.
  ///
  /// In en, this message translates to:
  /// **'Probe did not pass'**
  String get runtimeModelProbeFailed;

  /// No description provided for @runtimeModelProbeExpired.
  ///
  /// In en, this message translates to:
  /// **'Probe expired; re-test required'**
  String get runtimeModelProbeExpired;

  /// No description provided for @runtimeModelProbeChanged.
  ///
  /// In en, this message translates to:
  /// **'endpoint/api_key/model_id/provider/purpose changed after test; re-test required'**
  String get runtimeModelProbeChanged;

  /// No description provided for @runtimeAgentBudget.
  ///
  /// In en, this message translates to:
  /// **'Budget exceeded: {name} ({limit})'**
  String runtimeAgentBudget(String name, num limit);

  /// No description provided for @runtimeAgentContext.
  ///
  /// In en, this message translates to:
  /// **'Context budget exceeded: required {required} tokens exceeds available input budget {available} (window={window}).'**
  String runtimeAgentContext(num required, num available, num window);

  /// No description provided for @runtimeAgentInference.
  ///
  /// In en, this message translates to:
  /// **'LLM inference failed: {error}'**
  String runtimeAgentInference(String error);

  /// No description provided for @runtimeAgentPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Security Policy Violation: Model \"{model}\" is blocked under {mode} mode.'**
  String runtimeAgentPrivacy(String model, String mode);

  /// No description provided for @runtimeToolMissing.
  ///
  /// In en, this message translates to:
  /// **'Tool not found: {name}'**
  String runtimeToolMissing(String name);

  /// No description provided for @runtimeToolTimeout.
  ///
  /// In en, this message translates to:
  /// **'Tool timed out after {ms}ms'**
  String runtimeToolTimeout(num ms);

  /// No description provided for @runtimeToolFileMissing.
  ///
  /// In en, this message translates to:
  /// **'File not found: {path}'**
  String runtimeToolFileMissing(String path);

  /// No description provided for @runtimeToolPersist.
  ///
  /// In en, this message translates to:
  /// **'Failed to persist tool outcome: {message}'**
  String runtimeToolPersist(String message);

  /// No description provided for @runtimeModelAuth.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed ({status})'**
  String runtimeModelAuth(num status);

  /// No description provided for @runtimeModelUpstream.
  ///
  /// In en, this message translates to:
  /// **'Upstream error ({status})'**
  String runtimeModelUpstream(num status);

  /// No description provided for @runtimeModelHttp.
  ///
  /// In en, this message translates to:
  /// **'Model HTTP Error: {status} - {message}'**
  String runtimeModelHttp(num status, String message);

  /// No description provided for @runtimeToolFileRead.
  ///
  /// In en, this message translates to:
  /// **'Read the contents of a local file within the workspace or an offloaded artifact URI (artifact://...). Supports line pagination (offset/limit) and character pagination (charOffset/charLimit).'**
  String get runtimeToolFileRead;

  /// No description provided for @runtimeToolFileWrite.
  ///
  /// In en, this message translates to:
  /// **'Create or overwrite a local file with specific text content inside the workspace.'**
  String get runtimeToolFileWrite;

  /// No description provided for @runtimeToolShellRun.
  ///
  /// In en, this message translates to:
  /// **'Execute a local shell command on the host operating system.'**
  String get runtimeToolShellRun;

  /// No description provided for @runtimeToolScreenCapture.
  ///
  /// In en, this message translates to:
  /// **'Capture the current desktop screen to a PNG. Requires approval when the run is remote or privacy is not local-only.'**
  String get runtimeToolScreenCapture;

  /// No description provided for @runtimeToolImageGenerate.
  ///
  /// In en, this message translates to:
  /// **'Generate image(s) from a text prompt using the configured image generation model.'**
  String get runtimeToolImageGenerate;

  /// No description provided for @runtimeToolMemorySearch.
  ///
  /// In en, this message translates to:
  /// **'Search Zora\'s local long-term memory (facts, preferences, episodes, notes). Use when you need prior context or user preferences.'**
  String get runtimeToolMemorySearch;

  /// No description provided for @runtimeToolMemoryWrite.
  ///
  /// In en, this message translates to:
  /// **'Persist a concise, verified fact, note, or user preference into Zora\'s local long-term memory. Never store secrets or tokens.'**
  String get runtimeToolMemoryWrite;

  /// No description provided for @runtimeToolMemoryDelete.
  ///
  /// In en, this message translates to:
  /// **'Soft-delete a specific memory item by id so it is forgotten.'**
  String get runtimeToolMemoryDelete;

  /// No description provided for @runtimeToolZoraStatus.
  ///
  /// In en, this message translates to:
  /// **'Local Zora status and counts'**
  String get runtimeToolZoraStatus;

  /// No description provided for @runtimeToolZoraHistoryPreview.
  ///
  /// In en, this message translates to:
  /// **'Count inactive conversations before a local cutoff'**
  String get runtimeToolZoraHistoryPreview;

  /// No description provided for @runtimeToolZoraHistoryDelete.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete only reviewed inactive conversations'**
  String get runtimeToolZoraHistoryDelete;

  /// No description provided for @runtimeImageAborted.
  ///
  /// In en, this message translates to:
  /// **'Image generation aborted'**
  String get runtimeImageAborted;

  /// No description provided for @runtimeImageEmptyBase64.
  ///
  /// In en, this message translates to:
  /// **'Image API returned empty base64 image payload.'**
  String get runtimeImageEmptyBase64;

  /// No description provided for @runtimeImageDownloadBlocked.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy blocked image download URL'**
  String get runtimeImageDownloadBlocked;

  /// No description provided for @runtimeImageDownloadRange.
  ///
  /// In en, this message translates to:
  /// **'Downloaded image size out of allowed range.'**
  String get runtimeImageDownloadRange;

  /// No description provided for @runtimeImageNoInline.
  ///
  /// In en, this message translates to:
  /// **'no image inlineData returned'**
  String get runtimeImageNoInline;

  /// No description provided for @runtimeImageNoTaskId.
  ///
  /// In en, this message translates to:
  /// **'missing task_id'**
  String get runtimeImageNoTaskId;

  /// No description provided for @runtimeImageTaskTimeout.
  ///
  /// In en, this message translates to:
  /// **'DashScope image generation timed out while polling task status.'**
  String get runtimeImageTaskTimeout;

  /// No description provided for @runtimeImageInvalidUrls.
  ///
  /// In en, this message translates to:
  /// **'DashScope image results contained no valid image URLs.'**
  String get runtimeImageInvalidUrls;

  /// No description provided for @runtimeImageTaskFailed.
  ///
  /// In en, this message translates to:
  /// **'Task failed'**
  String get runtimeImageTaskFailed;

  /// No description provided for @runtimeImageTaskPoll.
  ///
  /// In en, this message translates to:
  /// **'DashScope task poll failed'**
  String get runtimeImageTaskPoll;

  /// No description provided for @runtimeImageApi.
  ///
  /// In en, this message translates to:
  /// **'Image API'**
  String get runtimeImageApi;

  /// No description provided for @runtimeImageEndpointBlocked.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy blocked the image endpoint.'**
  String get runtimeImageEndpointBlocked;

  /// No description provided for @runtimeImageNoResults.
  ///
  /// In en, this message translates to:
  /// **'DashScope task succeeded without output image results.'**
  String get runtimeImageNoResults;

  /// No description provided for @runtimeErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown error'**
  String get runtimeErrorUnknown;

  /// No description provided for @runtimeImageUnknownFormat.
  ///
  /// In en, this message translates to:
  /// **'unknown format'**
  String get runtimeImageUnknownFormat;

  /// No description provided for @runtimeImageGeneratedLimit.
  ///
  /// In en, this message translates to:
  /// **'Generated image exceeds {limit} byte limit.'**
  String runtimeImageGeneratedLimit(num limit);

  /// No description provided for @runtimeImageDownloadLimit.
  ///
  /// In en, this message translates to:
  /// **'Downloaded image exceeds {limit} byte limit.'**
  String runtimeImageDownloadLimit(num limit);

  /// No description provided for @runtimeImageDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to download generated image (HTTP {status}).'**
  String runtimeImageDownloadFailed(num status);

  /// No description provided for @runtimeImageUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Downloaded resource is not a supported image ({mime}).'**
  String runtimeImageUnsupported(String mime);

  /// No description provided for @runtimeImageHttp.
  ///
  /// In en, this message translates to:
  /// **'{api} HTTP {status}: {detail}'**
  String runtimeImageHttp(String api, num status, String detail);

  /// No description provided for @runtimeImageApiError.
  ///
  /// In en, this message translates to:
  /// **'{api} error ({code}): {detail}'**
  String runtimeImageApiError(String api, num code, String detail);

  /// No description provided for @runtimeImageNoData.
  ///
  /// In en, this message translates to:
  /// **'{api} returned no image data.'**
  String runtimeImageNoData(String api);

  /// No description provided for @runtimeImageNoPayload.
  ///
  /// In en, this message translates to:
  /// **'{api} item contains neither b64_json nor url.'**
  String runtimeImageNoPayload(String api);

  /// No description provided for @runtimeImageGeminiEmpty.
  ///
  /// In en, this message translates to:
  /// **'Gemini Image API returned no images ({detail}).'**
  String runtimeImageGeminiEmpty(String detail);

  /// No description provided for @runtimeImageTaskCreate.
  ///
  /// In en, this message translates to:
  /// **'DashScope Image API failed to create task ({detail}).'**
  String runtimeImageTaskCreate(String detail);

  /// No description provided for @runtimeImageTaskStatus.
  ///
  /// In en, this message translates to:
  /// **'DashScope image task {status} ({code}): {detail}'**
  String runtimeImageTaskStatus(String status, String code, String detail);

  /// No description provided for @runtimePairingInactive.
  ///
  /// In en, this message translates to:
  /// **'No active pairing session'**
  String get runtimePairingInactive;

  /// No description provided for @runtimePairingExpired.
  ///
  /// In en, this message translates to:
  /// **'Pairing code expired'**
  String get runtimePairingExpired;

  /// No description provided for @runtimePairingInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid pairing code'**
  String get runtimePairingInvalid;

  /// No description provided for @runtimeArgumentReadPath.
  ///
  /// In en, this message translates to:
  /// **'The relative path from the workspace root, or an artifact://... URI for offloaded tool output.'**
  String get runtimeArgumentReadPath;

  /// No description provided for @runtimeArgumentOffset.
  ///
  /// In en, this message translates to:
  /// **'Optional 1-based starting line number (default 1). Recommended for multiline files or artifacts.'**
  String get runtimeArgumentOffset;

  /// No description provided for @runtimeArgumentLineLimit.
  ///
  /// In en, this message translates to:
  /// **'Optional maximum number of lines to return (clamped to 1..500).'**
  String get runtimeArgumentLineLimit;

  /// No description provided for @runtimeArgumentCharOffset.
  ///
  /// In en, this message translates to:
  /// **'Optional 0-based character offset (use instead of offset/limit for minified or ultra-long single-line files).'**
  String get runtimeArgumentCharOffset;

  /// No description provided for @runtimeArgumentCharLimit.
  ///
  /// In en, this message translates to:
  /// **'Optional maximum characters to return when paging by character (clamped to 1..8000, default 3000).'**
  String get runtimeArgumentCharLimit;

  /// No description provided for @runtimeArgumentWritePath.
  ///
  /// In en, this message translates to:
  /// **'The relative path to the file from the workspace root.'**
  String get runtimeArgumentWritePath;

  /// No description provided for @runtimeArgumentWriteContent.
  ///
  /// In en, this message translates to:
  /// **'The text content to write into the file.'**
  String get runtimeArgumentWriteContent;

  /// No description provided for @runtimeArgumentShell.
  ///
  /// In en, this message translates to:
  /// **'The exact shell command line string to run.'**
  String get runtimeArgumentShell;

  /// No description provided for @runtimeArgumentScreen.
  ///
  /// In en, this message translates to:
  /// **'Optional display identifier. Default is the main screen.'**
  String get runtimeArgumentScreen;

  /// No description provided for @runtimeArgumentMemoryQuery.
  ///
  /// In en, this message translates to:
  /// **'Search query text (supports Chinese and English).'**
  String get runtimeArgumentMemoryQuery;

  /// No description provided for @runtimeArgumentMemoryLimit.
  ///
  /// In en, this message translates to:
  /// **'Max hits to return (default 5).'**
  String get runtimeArgumentMemoryLimit;

  /// No description provided for @runtimeArgumentMemoryContent.
  ///
  /// In en, this message translates to:
  /// **'Concise text to remember.'**
  String get runtimeArgumentMemoryContent;

  /// No description provided for @runtimeArgumentMemorySummary.
  ///
  /// In en, this message translates to:
  /// **'Optional short summary for prompt injection.'**
  String get runtimeArgumentMemorySummary;

  /// No description provided for @runtimeArgumentMemoryId.
  ///
  /// In en, this message translates to:
  /// **'Memory ID (e.g. mem_...).'**
  String get runtimeArgumentMemoryId;

  /// No description provided for @runtimeArgumentImagePrompt.
  ///
  /// In en, this message translates to:
  /// **'Subject, style, composition and lighting.'**
  String get runtimeArgumentImagePrompt;

  /// No description provided for @runtimeModelStreamTimeout.
  ///
  /// In en, this message translates to:
  /// **'The model did not respond within {seconds} seconds.'**
  String runtimeModelStreamTimeout(num seconds);

  /// No description provided for @runtimeModelProbeTimeout.
  ///
  /// In en, this message translates to:
  /// **'The model connection test timed out. Please try again.'**
  String get runtimeModelProbeTimeout;

  /// No description provided for @runtimeModelSampleTimeout.
  ///
  /// In en, this message translates to:
  /// **'The sample image request timed out. Please try again.'**
  String get runtimeModelSampleTimeout;

  /// No description provided for @runtimeModelConnectionError.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to the model service. Check the endpoint and network. Details: {detail}'**
  String runtimeModelConnectionError(String detail);

  /// No description provided for @runtimeModelInvalidResponse.
  ///
  /// In en, this message translates to:
  /// **'The model service returned an invalid response. Details: {detail}'**
  String runtimeModelInvalidResponse(String detail);

  /// No description provided for @runtimeModelParameterFormat.
  ///
  /// In en, this message translates to:
  /// **'Invalid format for parameter {key}.'**
  String runtimeModelParameterFormat(String key);

  /// No description provided for @runtimeModelNoParameters.
  ///
  /// In en, this message translates to:
  /// **'This model does not support parameter {key}.'**
  String runtimeModelNoParameters(String key);

  /// No description provided for @runtimeToolErrorDetail.
  ///
  /// In en, this message translates to:
  /// **'Tool execution failed: {detail}'**
  String runtimeToolErrorDetail(String detail);

  /// No description provided for @runtimeToolErrorSummary.
  ///
  /// In en, this message translates to:
  /// **'ERROR: {message}'**
  String runtimeToolErrorSummary(String message);

  /// No description provided for @runtimeToolKillSwitch.
  ///
  /// In en, this message translates to:
  /// **'The emergency stop blocked this tool call.'**
  String get runtimeToolKillSwitch;

  /// No description provided for @runtimeToolInvalidArgument.
  ///
  /// In en, this message translates to:
  /// **'Provide a valid text value for {argument}.'**
  String runtimeToolInvalidArgument(String argument);

  /// No description provided for @runtimeAgentSteps.
  ///
  /// In en, this message translates to:
  /// **'Execution steps'**
  String get runtimeAgentSteps;

  /// No description provided for @runtimeAgentToolCalls.
  ///
  /// In en, this message translates to:
  /// **'Tool calls'**
  String get runtimeAgentToolCalls;

  /// No description provided for @runtimeAgentModelCalls.
  ///
  /// In en, this message translates to:
  /// **'Model calls'**
  String get runtimeAgentModelCalls;

  /// No description provided for @runtimeAgentRuntime.
  ///
  /// In en, this message translates to:
  /// **'Run duration (ms)'**
  String get runtimeAgentRuntime;

  /// No description provided for @runtimeMemoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'Memory content cannot be empty.'**
  String get runtimeMemoryEmpty;

  /// No description provided for @runtimeMemoryTooLong.
  ///
  /// In en, this message translates to:
  /// **'Memory content exceeds {limit} characters.'**
  String runtimeMemoryTooLong(num limit);

  /// No description provided for @runtimeMemorySecret.
  ///
  /// In en, this message translates to:
  /// **'This memory may contain a secret, token or private key and was not saved.'**
  String get runtimeMemorySecret;

  /// No description provided for @runtimeMemoryInjection.
  ///
  /// In en, this message translates to:
  /// **'This memory may contain prompt injection instructions and was not saved.'**
  String get runtimeMemoryInjection;

  /// No description provided for @runtimeMemoryUnknownCommand.
  ///
  /// In en, this message translates to:
  /// **'Unknown memory command: {command}'**
  String runtimeMemoryUnknownCommand(String command);

  /// No description provided for @runtimeMemoryOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'The memory operation failed. Please try again.'**
  String get runtimeMemoryOperationFailed;

  /// No description provided for @runtimeWorkspaceOutside.
  ///
  /// In en, this message translates to:
  /// **'Security Violation: Path \"{path}\" is outside of workspace boundaries.'**
  String runtimeWorkspaceOutside(String path);

  /// No description provided for @runtimeCaptureUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{tool} is not supported on {platform}.'**
  String runtimeCaptureUnsupported(String tool, String platform);

  /// No description provided for @runtimeCaptureMacos.
  ///
  /// In en, this message translates to:
  /// **'Screen capture failed on macOS (exit {exitCode}). Grant Screen Recording permission. {detail}'**
  String runtimeCaptureMacos(num exitCode, String detail);

  /// No description provided for @runtimeCaptureEmpty.
  ///
  /// In en, this message translates to:
  /// **'Screen capture produced an empty image.'**
  String get runtimeCaptureEmpty;

  /// No description provided for @runtimeCaptureWindows.
  ///
  /// In en, this message translates to:
  /// **'Windows screen capture failed (exit {exitCode}). {detail}'**
  String runtimeCaptureWindows(num exitCode, String detail);

  /// No description provided for @runtimeSecurityUnknownCommand.
  ///
  /// In en, this message translates to:
  /// **'Unknown security command: {command}'**
  String runtimeSecurityUnknownCommand(String command);

  /// No description provided for @runtimeSecurityOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'The security operation failed. Please try again.'**
  String get runtimeSecurityOperationFailed;

  /// No description provided for @runtimeArtifactOutside.
  ///
  /// In en, this message translates to:
  /// **'Security Violation: Path \"{path}\" is outside of artifacts boundaries.'**
  String runtimeArtifactOutside(String path);

  /// No description provided for @runtimeHistorySkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped {skipped} that changed or no longer exist. '**
  String runtimeHistorySkipped(num skipped);

  /// No description provided for @runtimeHistoryDeletedOne.
  ///
  /// In en, this message translates to:
  /// **'Permanently deleted {count} conversation. {skipped}{retained}Long-term memory, audit records and user files were kept.'**
  String runtimeHistoryDeletedOne(num count, String skipped, String retained);

  /// No description provided for @runtimeHistoryConfirmOne.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete {count} conversation {scope}{breakdown}? Only the last update time is checked. Titles and content are ignored. The current conversation, active tasks and tasks awaiting approval are excluded. This cannot be undone.'**
  String runtimeHistoryConfirmOne(num count, String scope, String breakdown);

  /// No description provided for @runtimeAgentEpisodeBrief.
  ///
  /// In en, this message translates to:
  /// **'Completed “{text}” using [{tools}]'**
  String runtimeAgentEpisodeBrief(String text, String tools);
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
