/*
 * @Description: 自动生成的本地化文件
 */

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

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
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

  /// No description provided for @aiCompactionFollowChat.
  ///
  /// In en, this message translates to:
  /// **'Compaction model follows the current chat model'**
  String get aiCompactionFollowChat;

  /// No description provided for @aiMemoryFollowChat.
  ///
  /// In en, this message translates to:
  /// **'Memory organization model follows the current chat model'**
  String get aiMemoryFollowChat;

  /// No description provided for @aiAuxiliaryMemoryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The memory model is unavailable. Check its service or select a model again.'**
  String get aiAuxiliaryMemoryUnavailable;

  /// No description provided for @aiAuxiliaryFollowMain.
  ///
  /// In en, this message translates to:
  /// **'Follow current chat model'**
  String get aiAuxiliaryFollowMain;

  /// No description provided for @aiAuxiliaryFollowMainHelp.
  ///
  /// In en, this message translates to:
  /// **'Use the current chat model and its reasoning effort when enabled.'**
  String get aiAuxiliaryFollowMainHelp;

  /// No description provided for @aiAuxiliarySelectRequired.
  ///
  /// In en, this message translates to:
  /// **'Select a separate model before using this feature.'**
  String get aiAuxiliarySelectRequired;

  /// No description provided for @aiCompactionBatchEstimated.
  ///
  /// In en, this message translates to:
  /// **'Compaction progress ({current}/{total})'**
  String aiCompactionBatchEstimated(int current, int total);

  /// No description provided for @agentStorageChatContextTitle.
  ///
  /// In en, this message translates to:
  /// **'Chat context'**
  String get agentStorageChatContextTitle;

  /// No description provided for @agentStorageChatContextDescription.
  ///
  /// In en, this message translates to:
  /// **'Controls when chat context is automatically compacted.'**
  String get agentStorageChatContextDescription;

  /// No description provided for @agentStorageCompactionContextTitle.
  ///
  /// In en, this message translates to:
  /// **'Compaction model context'**
  String get agentStorageCompactionContextTitle;

  /// No description provided for @agentStorageCompactionContextDescription.
  ///
  /// In en, this message translates to:
  /// **'Controls the request size used by the compaction model. Enter the actual model window; it is not automatically verified.'**
  String get agentStorageCompactionContextDescription;

  /// No description provided for @agentStorageCompactionSize.
  ///
  /// In en, this message translates to:
  /// **'Context size'**
  String get agentStorageCompactionSize;

  /// No description provided for @agentStorageCompactionPercent.
  ///
  /// In en, this message translates to:
  /// **'Request budget'**
  String get agentStorageCompactionPercent;

  /// No description provided for @agentStorageCompactionRequestBudgetHint.
  ///
  /// In en, this message translates to:
  /// **'Context size × request budget percentage = estimated request budget. Press Enter or leave the field to save. The budget includes instructions, summaries and model output; actual usage depends on the provider.'**
  String get agentStorageCompactionRequestBudgetHint;

  /// No description provided for @agentStorageCompactionRequestBudget.
  ///
  /// In en, this message translates to:
  /// **'Estimated request budget: {tokens} tokens'**
  String agentStorageCompactionRequestBudget(int tokens);

  /// No description provided for @aiCompactionBatchCurrent.
  ///
  /// In en, this message translates to:
  /// **'Compaction batch {current}'**
  String aiCompactionBatchCurrent(int current);

  /// No description provided for @aiAverageOutputSpeed.
  ///
  /// In en, this message translates to:
  /// **'Stream speed'**
  String get aiAverageOutputSpeed;

  /// No description provided for @aiOutputTokensPerSecond.
  ///
  /// In en, this message translates to:
  /// **'{rate} tok/s'**
  String aiOutputTokensPerSecond(String rate);

  /// No description provided for @aiAverageOutputSpeedHint.
  ///
  /// In en, this message translates to:
  /// **'~ means estimated; — means no data.'**
  String get aiAverageOutputSpeedHint;

  /// No description provided for @githubSignInDialogDescription.
  ///
  /// In en, this message translates to:
  /// **'Authorize this app in your browser, then return here to finish signing in. Closing this dialog cancels this sign-in attempt.'**
  String get githubSignInDialogDescription;

  /// No description provided for @aiCompactionBatch.
  ///
  /// In en, this message translates to:
  /// **'Compaction progress ({current}/{total})'**
  String aiCompactionBatch(int current, int total);

  /// Subtitle for nearby Bluetooth devices in the Add Device discovery list.
  ///
  /// In en, this message translates to:
  /// **'BLE setup'**
  String get bleProvisioning;

  /// No description provided for @bleUnnamedDevice.
  ///
  /// In en, this message translates to:
  /// **'LilygoBox'**
  String get bleUnnamedDevice;

  /// No description provided for @bleSignal.
  ///
  /// In en, this message translates to:
  /// **'{rssi} dBm'**
  String bleSignal(int rssi);

  /// No description provided for @bleConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not connect over Bluetooth. Move your device closer and try again.'**
  String get bleConnectionFailed;

  /// No description provided for @bleWifiScanning.
  ///
  /// In en, this message translates to:
  /// **'Searching for Wi-Fi networks on the device…'**
  String get bleWifiScanning;

  /// Inline prompt while BLE Wi-Fi setup waits for approval on the device.
  ///
  /// In en, this message translates to:
  /// **'Confirm on the device'**
  String get bleConfirmOnDevice;

  /// No description provided for @blePairingPinDescription.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit pairing code shown on your device. If the device is locked, unlock it to view the code.'**
  String get blePairingPinDescription;

  /// No description provided for @blePairingPinHint.
  ///
  /// In en, this message translates to:
  /// **'6-digit pairing code'**
  String get blePairingPinHint;

  /// No description provided for @blePairingPinInvalid.
  ///
  /// In en, this message translates to:
  /// **'Incorrect pairing code. Please try again.'**
  String get blePairingPinInvalid;

  /// No description provided for @blePairingPinRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit pairing code.'**
  String get blePairingPinRequired;

  /// No description provided for @blePairingConfirm.
  ///
  /// In en, this message translates to:
  /// **'Verify & Continue'**
  String get blePairingConfirm;

  /// No description provided for @blePairingVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying pairing code...'**
  String get blePairingVerifying;

  /// Returns from the BLE pairing or Wi-Fi form to device discovery.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get blePreviousStep;

  /// Shown when the user declines BLE Wi-Fi setup on the device.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth setup was declined on the device. Try again or go back.'**
  String get bleProvisioningRejected;

  /// No description provided for @bleWifiSelect.
  ///
  /// In en, this message translates to:
  /// **'Choose a Wi-Fi network.'**
  String get bleWifiSelect;

  /// No description provided for @bleWifiSsidHint.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi name (type or select)'**
  String get bleWifiSsidHint;

  /// No description provided for @bleWifiSsidRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter or select a Wi-Fi name.'**
  String get bleWifiSsidRequired;

  /// No description provided for @bleNoNetworks.
  ///
  /// In en, this message translates to:
  /// **'No Wi-Fi networks found. Refresh to scan again.'**
  String get bleNoNetworks;

  /// No description provided for @bleWifiScanFailed.
  ///
  /// In en, this message translates to:
  /// **'The device could not finish scanning for Wi-Fi. Try again.'**
  String get bleWifiScanFailed;

  /// No description provided for @bleWifiSecured.
  ///
  /// In en, this message translates to:
  /// **'Password required'**
  String get bleWifiSecured;

  /// No description provided for @bleWifiOpen.
  ///
  /// In en, this message translates to:
  /// **'Open network'**
  String get bleWifiOpen;

  /// No description provided for @bleWifiPassword.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi password'**
  String get bleWifiPassword;

  /// No description provided for @bleWifiPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi password (leave blank if open)'**
  String get bleWifiPasswordHint;

  /// No description provided for @bleWifiPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the network password.'**
  String get bleWifiPasswordRequired;

  /// No description provided for @bleShowPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get bleShowPassword;

  /// No description provided for @bleHidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get bleHidePassword;

  /// No description provided for @bleWifiJoin.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get bleWifiJoin;

  /// No description provided for @bleWifiConnecting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the device to join Wi-Fi…'**
  String get bleWifiConnecting;

  /// No description provided for @bleWifiFailed.
  ///
  /// In en, this message translates to:
  /// **'The device could not join Wi-Fi. Check the password or choose another network, then try again.'**
  String get bleWifiFailed;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose your current theme'**
  String get themeDescription;

  /// No description provided for @font.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get font;

  /// No description provided for @fontDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose the application font. System follows the operating system default.'**
  String get fontDescription;

  /// No description provided for @fontSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get fontSystem;

  /// No description provided for @fontInter.
  ///
  /// In en, this message translates to:
  /// **'Inter'**
  String get fontInter;

  /// No description provided for @fontGoogleSansFlex.
  ///
  /// In en, this message translates to:
  /// **'Google Sans Flex'**
  String get fontGoogleSansFlex;

  /// No description provided for @fontRoboto.
  ///
  /// In en, this message translates to:
  /// **'Roboto'**
  String get fontRoboto;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themePaper.
  ///
  /// In en, this message translates to:
  /// **'Paper'**
  String get themePaper;

  /// No description provided for @themeAccent.
  ///
  /// In en, this message translates to:
  /// **'Accent color'**
  String get themeAccent;

  /// No description provided for @themeAccentDescription.
  ///
  /// In en, this message translates to:
  /// **'Applies only to buttons, switches, indicators, and links while keeping surfaces neutral.'**
  String get themeAccentDescription;

  /// No description provided for @accentPurple.
  ///
  /// In en, this message translates to:
  /// **'Iris Purple'**
  String get accentPurple;

  /// No description provided for @accentBlue.
  ///
  /// In en, this message translates to:
  /// **'Google Blue'**
  String get accentBlue;

  /// No description provided for @accentTeal.
  ///
  /// In en, this message translates to:
  /// **'Celadon Teal'**
  String get accentTeal;

  /// No description provided for @accentTerracotta.
  ///
  /// In en, this message translates to:
  /// **'Terracotta'**
  String get accentTerracotta;

  /// No description provided for @accentRose.
  ///
  /// In en, this message translates to:
  /// **'Rose Berry'**
  String get accentRose;

  /// No description provided for @accentGraphite.
  ///
  /// In en, this message translates to:
  /// **'Graphite'**
  String get accentGraphite;

  /// No description provided for @accentCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get accentCustom;

  /// No description provided for @accentCustomDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom accent color'**
  String get accentCustomDialogTitle;

  /// No description provided for @accentCustomDialogHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a 6-digit hex color such as #6D58C4.'**
  String get accentCustomDialogHint;

  /// No description provided for @accentCustomInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid #RRGGBB hex color.'**
  String get accentCustomInvalid;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @moreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get moreActions;

  /// No description provided for @basic.
  ///
  /// In en, this message translates to:
  /// **'Basic'**
  String get basic;

  /// No description provided for @general.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get general;

  /// No description provided for @application.
  ///
  /// In en, this message translates to:
  /// **'Application'**
  String get application;

  /// No description provided for @languageAndRegion.
  ///
  /// In en, this message translates to:
  /// **'Language And Region'**
  String get languageAndRegion;

  /// No description provided for @personalization.
  ///
  /// In en, this message translates to:
  /// **'Personalization'**
  String get personalization;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// No description provided for @copyright.
  ///
  /// In en, this message translates to:
  /// **'Copyright'**
  String get copyright;

  /// No description provided for @allRightsReserved.
  ///
  /// In en, this message translates to:
  /// **'. All rights reserved.'**
  String get allRightsReserved;

  /// No description provided for @addDevice.
  ///
  /// In en, this message translates to:
  /// **'Add Device'**
  String get addDevice;

  /// No description provided for @addDeviceDescription.
  ///
  /// In en, this message translates to:
  /// **'You can add development devices here, please select the method to add a development device'**
  String get addDeviceDescription;

  /// No description provided for @addByDeviceType.
  ///
  /// In en, this message translates to:
  /// **'Add by device type'**
  String get addByDeviceType;

  /// No description provided for @selectDevice.
  ///
  /// In en, this message translates to:
  /// **'Select Device'**
  String get selectDevice;

  /// No description provided for @selectDeviceDescription.
  ///
  /// In en, this message translates to:
  /// **'Click below to select the device you want to add'**
  String get selectDeviceDescription;

  /// No description provided for @searchForDeviceModel.
  ///
  /// In en, this message translates to:
  /// **'Search for device model'**
  String get searchForDeviceModel;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @start.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// No description provided for @homePageContentStartTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to LilygoBox'**
  String get homePageContentStartTitle;

  /// No description provided for @homePageContentStartDescription.
  ///
  /// In en, this message translates to:
  /// **'LilygoBox is an integrated development and control center built specifically for LILYGO hardware.'**
  String get homePageContentStartDescription;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageAutoDetect.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get languageAutoDetect;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageChinese.
  ///
  /// In en, this message translates to:
  /// **'Chinese'**
  String get languageChinese;

  /// No description provided for @languageDescription.
  ///
  /// In en, this message translates to:
  /// **'Automatically follow your system language or choose an application interface language.'**
  String get languageDescription;

  /// No description provided for @deviceSettings.
  ///
  /// In en, this message translates to:
  /// **'Device Settings'**
  String get deviceSettings;

  /// No description provided for @homeDeviceCardLabel.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get homeDeviceCardLabel;

  /// No description provided for @deviceBatteryPageTitle.
  ///
  /// In en, this message translates to:
  /// **'Battery status'**
  String get deviceBatteryPageTitle;

  /// No description provided for @deviceDetails.
  ///
  /// In en, this message translates to:
  /// **'Device overview'**
  String get deviceDetails;

  /// No description provided for @deviceControlTab.
  ///
  /// In en, this message translates to:
  /// **'Device controls'**
  String get deviceControlTab;

  /// No description provided for @deviceConnectionTab.
  ///
  /// In en, this message translates to:
  /// **'Device connection'**
  String get deviceConnectionTab;

  /// No description provided for @deviceInfoTab.
  ///
  /// In en, this message translates to:
  /// **'Device information'**
  String get deviceInfoTab;

  /// No description provided for @deviceNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Device name'**
  String get deviceNameLabel;

  /// No description provided for @deviceScreenControls.
  ///
  /// In en, this message translates to:
  /// **'Screen controls'**
  String get deviceScreenControls;

  /// No description provided for @deviceScreenDisplay.
  ///
  /// In en, this message translates to:
  /// **'Screen display'**
  String get deviceScreenDisplay;

  /// No description provided for @deviceBrightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get deviceBrightness;

  /// No description provided for @deviceSound.
  ///
  /// In en, this message translates to:
  /// **'Device sounds'**
  String get deviceSound;

  /// No description provided for @deviceDisplaySettings.
  ///
  /// In en, this message translates to:
  /// **'Display settings'**
  String get deviceDisplaySettings;

  /// No description provided for @deviceControlUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Not supported yet'**
  String get deviceControlUnavailable;

  /// No description provided for @deviceControlsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'These controls are not available for this device yet.'**
  String get deviceControlsUnavailable;

  /// No description provided for @deviceConnectionStatus.
  ///
  /// In en, this message translates to:
  /// **'Connection status'**
  String get deviceConnectionStatus;

  /// No description provided for @deviceConnectionMethod.
  ///
  /// In en, this message translates to:
  /// **'Connection method'**
  String get deviceConnectionMethod;

  /// No description provided for @deviceSettingsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Settings are not available for this device yet.'**
  String get deviceSettingsUnavailable;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @resetThisSetting.
  ///
  /// In en, this message translates to:
  /// **'Reset this setting'**
  String get resetThisSetting;

  /// No description provided for @controlCenter.
  ///
  /// In en, this message translates to:
  /// **'Control Center'**
  String get controlCenter;

  /// No description provided for @sidebarHome.
  ///
  /// In en, this message translates to:
  /// **'Agents'**
  String get sidebarHome;

  /// No description provided for @deviceManagement.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get deviceManagement;

  /// No description provided for @assistantTitle.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get assistantTitle;

  /// No description provided for @assistantGreeting.
  ///
  /// In en, this message translates to:
  /// **'What can I help you with today?'**
  String get assistantGreeting;

  /// No description provided for @assistantDescription.
  ///
  /// In en, this message translates to:
  /// **'Share an idea, or ask the assistant to adjust LilygoBox.'**
  String get assistantDescription;

  /// No description provided for @aiPromptDevices.
  ///
  /// In en, this message translates to:
  /// **'Show my devices'**
  String get aiPromptDevices;

  /// No description provided for @aiPromptAppearance.
  ///
  /// In en, this message translates to:
  /// **'Change the app theme'**
  String get aiPromptAppearance;

  /// No description provided for @aiPromptLanguage.
  ///
  /// In en, this message translates to:
  /// **'Change the app language'**
  String get aiPromptLanguage;

  /// No description provided for @aiInputHint.
  ///
  /// In en, this message translates to:
  /// **'Ask a question, or describe a setting to change…'**
  String get aiInputHint;

  /// No description provided for @aiAttachFile.
  ///
  /// In en, this message translates to:
  /// **'Attach files'**
  String get aiAttachFile;

  /// No description provided for @aiAttachFilesOption.
  ///
  /// In en, this message translates to:
  /// **'Choose files'**
  String get aiAttachFilesOption;

  /// No description provided for @aiAttachFolderOption.
  ///
  /// In en, this message translates to:
  /// **'Choose folders'**
  String get aiAttachFolderOption;

  /// No description provided for @aiStop.
  ///
  /// In en, this message translates to:
  /// **'Stop generating'**
  String get aiStop;

  /// No description provided for @aiContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue generating'**
  String get aiContinue;

  /// No description provided for @aiIndependentTurn.
  ///
  /// In en, this message translates to:
  /// **'Insert task'**
  String get aiIndependentTurn;

  /// No description provided for @aiIndependentTurnHint.
  ///
  /// In en, this message translates to:
  /// **'Run this task first, then automatically resume the original task.'**
  String get aiIndependentTurnHint;

  /// No description provided for @aiGuideTask.
  ///
  /// In en, this message translates to:
  /// **'Guide task'**
  String get aiGuideTask;

  /// No description provided for @aiQueueTask.
  ///
  /// In en, this message translates to:
  /// **'Queue task'**
  String get aiQueueTask;

  /// No description provided for @aiQueueTaskHint.
  ///
  /// In en, this message translates to:
  /// **'Run this task in queue order without interrupting the current task.'**
  String get aiQueueTaskHint;

  /// No description provided for @aiGuideNowHint.
  ///
  /// In en, this message translates to:
  /// **'Adjust the current task and continue with these instructions.'**
  String get aiGuideNowHint;

  /// No description provided for @aiIndependentHint.
  ///
  /// In en, this message translates to:
  /// **'Ask separately without interrupting the current task…'**
  String get aiIndependentHint;

  /// No description provided for @aiTaskSwitchWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for task switch'**
  String get aiTaskSwitchWaiting;

  /// No description provided for @aiTaskResuming.
  ///
  /// In en, this message translates to:
  /// **'Resuming task'**
  String get aiTaskResuming;

  /// No description provided for @aiTaskPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get aiTaskPaused;

  /// No description provided for @aiGuideTurn.
  ///
  /// In en, this message translates to:
  /// **'Queue message'**
  String get aiGuideTurn;

  /// No description provided for @aiGuidanceHint.
  ///
  /// In en, this message translates to:
  /// **'Add a follow-up message…'**
  String get aiGuidanceHint;

  /// No description provided for @aiGuidancePending.
  ///
  /// In en, this message translates to:
  /// **'Queued messages'**
  String get aiGuidancePending;

  /// No description provided for @aiRemoveGuidance.
  ///
  /// In en, this message translates to:
  /// **'Remove queued message'**
  String get aiRemoveGuidance;

  /// No description provided for @aiSendPendingGuidance.
  ///
  /// In en, this message translates to:
  /// **'Guide now'**
  String get aiSendPendingGuidance;

  /// No description provided for @aiGuidanceAwaitingBoundary.
  ///
  /// In en, this message translates to:
  /// **'Waiting to apply guidance…'**
  String get aiGuidanceAwaitingBoundary;

  /// No description provided for @aiEditQueuedMessage.
  ///
  /// In en, this message translates to:
  /// **'Edit queued message'**
  String get aiEditQueuedMessage;

  /// No description provided for @aiSaveQueuedMessage.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get aiSaveQueuedMessage;

  /// No description provided for @aiRemoveImage.
  ///
  /// In en, this message translates to:
  /// **'Remove image'**
  String get aiRemoveImage;

  /// No description provided for @aiViewOriginal.
  ///
  /// In en, this message translates to:
  /// **'View original image'**
  String get aiViewOriginal;

  /// No description provided for @aiImagePreviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the image.'**
  String get aiImagePreviewFailed;

  /// No description provided for @aiSaveImageAs.
  ///
  /// In en, this message translates to:
  /// **'Save image as'**
  String get aiSaveImageAs;

  /// No description provided for @aiSaveImageFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save image. Please try again.'**
  String get aiSaveImageFailed;

  /// No description provided for @aiCopyImage.
  ///
  /// In en, this message translates to:
  /// **'Copy image'**
  String get aiCopyImage;

  /// No description provided for @aiImageUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This model is declared text-only. Switch models to send images or continue a conversation containing images. Your draft has been kept.'**
  String get aiImageUnsupported;

  /// No description provided for @aiCopyImageFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not copy the image. Please try again.'**
  String get aiCopyImageFailed;

  /// No description provided for @aiPasteImageFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read clipboard images. Please try again.'**
  String get aiPasteImageFailed;

  /// No description provided for @aiSend.
  ///
  /// In en, this message translates to:
  /// **'Send message'**
  String get aiSend;

  /// No description provided for @aiClearConversation.
  ///
  /// In en, this message translates to:
  /// **'Clear conversation'**
  String get aiClearConversation;

  /// No description provided for @aiConfigureMessage.
  ///
  /// In en, this message translates to:
  /// **'Configure an AI service in Settings to start chatting.'**
  String get aiConfigureMessage;

  /// No description provided for @aiSetupAction.
  ///
  /// In en, this message translates to:
  /// **'Configure AI service'**
  String get aiSetupAction;

  /// No description provided for @aiAssistantThinking.
  ///
  /// In en, this message translates to:
  /// **'Thinking'**
  String get aiAssistantThinking;

  /// No description provided for @aiConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting'**
  String get aiConnecting;

  /// No description provided for @aiAwaitingReply.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the model response'**
  String get aiAwaitingReply;

  /// No description provided for @aiAgentReports.
  ///
  /// In en, this message translates to:
  /// **'Messages from child agents · {count}'**
  String aiAgentReports(int count);

  /// No description provided for @aiProcessCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get aiProcessCompleted;

  /// No description provided for @aiProcessReasoning.
  ///
  /// In en, this message translates to:
  /// **'Model reasoning'**
  String get aiProcessReasoning;

  /// No description provided for @aiProcessActionFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed: {action}'**
  String aiProcessActionFailed(String action);

  /// No description provided for @aiStreaming.
  ///
  /// In en, this message translates to:
  /// **'Responding'**
  String get aiStreaming;

  /// No description provided for @aiPreparingTools.
  ///
  /// In en, this message translates to:
  /// **'Preparing tool calls'**
  String get aiPreparingTools;

  /// No description provided for @aiRequestRetryRecord.
  ///
  /// In en, this message translates to:
  /// **'Model request retry {attempt}'**
  String aiRequestRetryRecord(int attempt);

  /// No description provided for @aiWebInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'Invalid webpage address. Check the complete URL.'**
  String get aiWebInvalidUrl;

  /// No description provided for @aiWebUnsupportedScheme.
  ///
  /// In en, this message translates to:
  /// **'Only HTTPS webpages are supported. Provide an HTTPS URL.'**
  String get aiWebUnsupportedScheme;

  /// No description provided for @aiWebUnsupportedPort.
  ///
  /// In en, this message translates to:
  /// **'Only the default HTTPS port 443 is supported.'**
  String get aiWebUnsupportedPort;

  /// No description provided for @aiWebCredentialsNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Webpage URLs cannot contain a username or password.'**
  String get aiWebCredentialsNotAllowed;

  /// No description provided for @aiWebBlockedAddress.
  ///
  /// In en, this message translates to:
  /// **'Local, private, or reserved addresses are blocked. Use a public webpage URL.'**
  String get aiWebBlockedAddress;

  /// No description provided for @aiWebDns.
  ///
  /// In en, this message translates to:
  /// **'Could not resolve the website hostname. Check the URL or try again later.'**
  String get aiWebDns;

  /// No description provided for @aiWebConnection.
  ///
  /// In en, this message translates to:
  /// **'The connection failed or was interrupted. Check the network and try again.'**
  String get aiWebConnection;

  /// No description provided for @aiWebTimeout.
  ///
  /// In en, this message translates to:
  /// **'Reading the webpage timed out.'**
  String get aiWebTimeout;

  /// No description provided for @aiWebTls.
  ///
  /// In en, this message translates to:
  /// **'Could not establish a secure connection. Check the website certificate and system time.'**
  String get aiWebTls;

  /// No description provided for @aiWebUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'The website requires authentication (HTTP 401). Signed-in access is not supported.'**
  String get aiWebUnauthorized;

  /// No description provided for @aiWebForbidden.
  ///
  /// In en, this message translates to:
  /// **'The website refused access (HTTP 403). Check whether the page allows public access.'**
  String get aiWebForbidden;

  /// No description provided for @aiWebNotFound.
  ///
  /// In en, this message translates to:
  /// **'The webpage was not found (HTTP 404). Check the URL.'**
  String get aiWebNotFound;

  /// No description provided for @aiWebRateLimited.
  ///
  /// In en, this message translates to:
  /// **'The website rate limit was reached (HTTP 429).'**
  String get aiWebRateLimited;

  /// No description provided for @aiWebServerError.
  ///
  /// In en, this message translates to:
  /// **'The website returned a server error (HTTP {status}).'**
  String aiWebServerError(int status);

  /// No description provided for @aiWebHttpStatus.
  ///
  /// In en, this message translates to:
  /// **'The website returned HTTP {status}. The page could not be read.'**
  String aiWebHttpStatus(int status);

  /// No description provided for @aiWebInvalidRedirect.
  ///
  /// In en, this message translates to:
  /// **'The website returned a missing or invalid redirect URL. No further request was made.'**
  String get aiWebInvalidRedirect;

  /// No description provided for @aiWebRedirectLoop.
  ///
  /// In en, this message translates to:
  /// **'A redirect loop was detected. Webpage access was stopped.'**
  String get aiWebRedirectLoop;

  /// No description provided for @aiWebTooManyRedirects.
  ///
  /// In en, this message translates to:
  /// **'The webpage exceeded the limit of 5 redirects. Access was stopped.'**
  String get aiWebTooManyRedirects;

  /// No description provided for @aiWebContentType.
  ///
  /// In en, this message translates to:
  /// **'This URL did not return supported text content. Images and PDFs are not supported.'**
  String get aiWebContentType;

  /// No description provided for @aiWebEncoding.
  ///
  /// In en, this message translates to:
  /// **'The webpage uses an unsupported encoding or could not be decoded.'**
  String get aiWebEncoding;

  /// No description provided for @aiWebTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The webpage exceeds the 1 MiB limit. No partial content was returned.'**
  String get aiWebTooLarge;

  /// No description provided for @aiWebEmptyContent.
  ///
  /// In en, this message translates to:
  /// **'The website returned empty content. No page text was received.'**
  String get aiWebEmptyContent;

  /// No description provided for @aiWebCancelled.
  ///
  /// In en, this message translates to:
  /// **'Webpage access was cancelled.'**
  String get aiWebCancelled;

  /// No description provided for @aiAccessingWeb.
  ///
  /// In en, this message translates to:
  /// **'Accessing webpage'**
  String get aiAccessingWeb;

  /// No description provided for @aiWebSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Accessed webpage {url}'**
  String aiWebSucceeded(String url);

  /// No description provided for @aiWebFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to access webpage {url}'**
  String aiWebFailed(String url);

  /// No description provided for @aiExecutingTools.
  ///
  /// In en, this message translates to:
  /// **'Executing tools'**
  String get aiExecutingTools;

  /// No description provided for @aiOperationError.
  ///
  /// In en, this message translates to:
  /// **'Error details'**
  String get aiOperationError;

  /// No description provided for @aiOperationTarget.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get aiOperationTarget;

  /// No description provided for @aiAgentIdentityLine.
  ///
  /// In en, this message translates to:
  /// **'{role}: {identity}'**
  String aiAgentIdentityLine(Object identity, Object role);

  /// No description provided for @aiAgentMessageContent.
  ///
  /// In en, this message translates to:
  /// **'Message content'**
  String get aiAgentMessageContent;

  /// No description provided for @aiOperationSummary.
  ///
  /// In en, this message translates to:
  /// **'Outcome'**
  String get aiOperationSummary;

  /// No description provided for @aiDirectoryListed.
  ///
  /// In en, this message translates to:
  /// **'Listed directory · {target}'**
  String aiDirectoryListed(String target);

  /// No description provided for @aiFileReadCompleted.
  ///
  /// In en, this message translates to:
  /// **'Read file · {target}'**
  String aiFileReadCompleted(String target);

  /// No description provided for @aiFileWriteCompleted.
  ///
  /// In en, this message translates to:
  /// **'Wrote file · {target}'**
  String aiFileWriteCompleted(String target);

  /// No description provided for @aiTimeReadCompleted.
  ///
  /// In en, this message translates to:
  /// **'Read current time'**
  String get aiTimeReadCompleted;

  /// No description provided for @aiWebReadSummary.
  ///
  /// In en, this message translates to:
  /// **'Read the webpage content.'**
  String get aiWebReadSummary;

  /// No description provided for @aiWebSearchSummary.
  ///
  /// In en, this message translates to:
  /// **'Searched the web.'**
  String get aiWebSearchSummary;

  /// No description provided for @aiDirectoryReadSummary.
  ///
  /// In en, this message translates to:
  /// **'Listed the directory entries.'**
  String get aiDirectoryReadSummary;

  /// No description provided for @aiFileReadSummary.
  ///
  /// In en, this message translates to:
  /// **'Read the file content.'**
  String get aiFileReadSummary;

  /// No description provided for @aiFileWriteSummary.
  ///
  /// In en, this message translates to:
  /// **'Wrote the content to the target file.'**
  String get aiFileWriteSummary;

  /// No description provided for @aiExecutingListDirectory.
  ///
  /// In en, this message translates to:
  /// **'Listing directory'**
  String get aiExecutingListDirectory;

  /// No description provided for @aiExecutingReadFile.
  ///
  /// In en, this message translates to:
  /// **'Reading file'**
  String get aiExecutingReadFile;

  /// No description provided for @aiExecutingWriteFile.
  ///
  /// In en, this message translates to:
  /// **'Writing file'**
  String get aiExecutingWriteFile;

  /// No description provided for @aiExecutingReadTime.
  ///
  /// In en, this message translates to:
  /// **'Reading current time'**
  String get aiExecutingReadTime;

  /// No description provided for @aiExecutingSetTheme.
  ///
  /// In en, this message translates to:
  /// **'Changing theme'**
  String get aiExecutingSetTheme;

  /// No description provided for @aiExecutingSetLanguage.
  ///
  /// In en, this message translates to:
  /// **'Changing language'**
  String get aiExecutingSetLanguage;

  /// No description provided for @aiExecutingSetFont.
  ///
  /// In en, this message translates to:
  /// **'Changing font'**
  String get aiExecutingSetFont;

  /// No description provided for @aiExecutingSetSidebarVisibility.
  ///
  /// In en, this message translates to:
  /// **'Changing sidebar visibility'**
  String get aiExecutingSetSidebarVisibility;

  /// No description provided for @aiExecutingSetSidebarWidth.
  ///
  /// In en, this message translates to:
  /// **'Adjusting sidebar width'**
  String get aiExecutingSetSidebarWidth;

  /// No description provided for @aiExecutingSetContentSplitWidth.
  ///
  /// In en, this message translates to:
  /// **'Adjusting content split width'**
  String get aiExecutingSetContentSplitWidth;

  /// No description provided for @aiExecutingNamedTool.
  ///
  /// In en, this message translates to:
  /// **'Executing {name}'**
  String aiExecutingNamedTool(String name);

  /// No description provided for @aiResponseFailed.
  ///
  /// In en, this message translates to:
  /// **'Processing failed'**
  String get aiResponseFailed;

  /// No description provided for @aiResponseStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get aiResponseStopped;

  /// No description provided for @aiTurnFailed.
  ///
  /// In en, this message translates to:
  /// **'This turn failed'**
  String get aiTurnFailed;

  /// No description provided for @agentDeviceReplyHttpError.
  ///
  /// In en, this message translates to:
  /// **'Reply failed (HTTP {status}).'**
  String agentDeviceReplyHttpError(int status);

  /// No description provided for @aiRetryingRequest.
  ///
  /// In en, this message translates to:
  /// **'Retrying model request'**
  String get aiRetryingRequest;

  /// No description provided for @aiModelConnectionInterrupted.
  ///
  /// In en, this message translates to:
  /// **'The connection to the model service was interrupted. Check your network.'**
  String get aiModelConnectionInterrupted;

  /// No description provided for @aiRetryWithReason.
  ///
  /// In en, this message translates to:
  /// **'{status}: {reason}'**
  String aiRetryWithReason(String status, String reason);

  /// No description provided for @aiRetryQueueTimeout.
  ///
  /// In en, this message translates to:
  /// **'The model service is busy and the request timed out in the queue'**
  String get aiRetryQueueTimeout;

  /// No description provided for @aiQueueTimeout.
  ///
  /// In en, this message translates to:
  /// **'The model service is busy and the request timed out in the queue.'**
  String get aiQueueTimeout;

  /// No description provided for @aiRetryTimeout.
  ///
  /// In en, this message translates to:
  /// **'The model service timed out.'**
  String get aiRetryTimeout;

  /// No description provided for @aiRetryConnection.
  ///
  /// In en, this message translates to:
  /// **'The connection to the model service was interrupted.'**
  String get aiRetryConnection;

  /// No description provided for @aiRetryCountdown.
  ///
  /// In en, this message translates to:
  /// **'Retrying in {seconds}s ({attempt}/{total})'**
  String aiRetryCountdown(int seconds, int attempt, int total);

  /// No description provided for @aiInitialHeaderWait.
  ///
  /// In en, this message translates to:
  /// **'Waiting for model response · {seconds}s remaining'**
  String aiInitialHeaderWait(int seconds);

  /// No description provided for @aiWaitingForModelHeaders.
  ///
  /// In en, this message translates to:
  /// **'Model request retry ({attempt}/{total}) · {seconds}s remaining'**
  String aiWaitingForModelHeaders(int seconds, int attempt, int total);

  /// No description provided for @aiRetryAttempt.
  ///
  /// In en, this message translates to:
  /// **'Model request retry ({attempt}/{total})'**
  String aiRetryAttempt(int attempt, int total);

  /// No description provided for @aiModelStreamInterrupted.
  ///
  /// In en, this message translates to:
  /// **'The model response stream ended unexpectedly.'**
  String get aiModelStreamInterrupted;

  /// No description provided for @aiStatusElapsed.
  ///
  /// In en, this message translates to:
  /// **'{status} · {duration}'**
  String aiStatusElapsed(String status, String duration);

  /// No description provided for @aiResponseElapsed.
  ///
  /// In en, this message translates to:
  /// **'Worked for {duration}'**
  String aiResponseElapsed(String duration);

  /// No description provided for @aiResponseModel.
  ///
  /// In en, this message translates to:
  /// **'Model: {model}'**
  String aiResponseModel(String model);

  /// No description provided for @aiThinkingElapsed.
  ///
  /// In en, this message translates to:
  /// **'Thinking {duration}'**
  String aiThinkingElapsed(String duration);

  /// No description provided for @aiApprovalTitle.
  ///
  /// In en, this message translates to:
  /// **'Approval required'**
  String get aiApprovalTitle;

  /// No description provided for @aiRequestCountdown.
  ///
  /// In en, this message translates to:
  /// **'{seconds}s'**
  String aiRequestCountdown(int seconds);

  /// No description provided for @aiRequestCountdownHint.
  ///
  /// In en, this message translates to:
  /// **'Click anywhere on this card to keep it open without a time limit.'**
  String get aiRequestCountdownHint;

  /// No description provided for @aiApprovalTimedOut.
  ///
  /// In en, this message translates to:
  /// **'Approval timed out and was denied'**
  String get aiApprovalTimedOut;

  /// No description provided for @aiQuestionTimedOut.
  ///
  /// In en, this message translates to:
  /// **'Question timed out and was cancelled'**
  String get aiQuestionTimedOut;

  /// No description provided for @aiApprove.
  ///
  /// In en, this message translates to:
  /// **'Allow once'**
  String get aiApprove;

  /// No description provided for @aiReject.
  ///
  /// In en, this message translates to:
  /// **'Deny'**
  String get aiReject;

  /// No description provided for @aiActionApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get aiActionApproved;

  /// No description provided for @aiActionRejected.
  ///
  /// In en, this message translates to:
  /// **'Denied'**
  String get aiActionRejected;

  /// No description provided for @aiActionTheme.
  ///
  /// In en, this message translates to:
  /// **'Change theme to {value}'**
  String aiActionTheme(String value);

  /// No description provided for @aiActionLanguage.
  ///
  /// In en, this message translates to:
  /// **'Change language to {value}'**
  String aiActionLanguage(String value);

  /// No description provided for @aiActionFont.
  ///
  /// In en, this message translates to:
  /// **'Change font to {value}'**
  String aiActionFont(String value);

  /// No description provided for @aiActionShowSidebar.
  ///
  /// In en, this message translates to:
  /// **'Show the main sidebar'**
  String get aiActionShowSidebar;

  /// No description provided for @aiActionHideSidebar.
  ///
  /// In en, this message translates to:
  /// **'Hide the main sidebar'**
  String get aiActionHideSidebar;

  /// No description provided for @aiActionSidebarWidth.
  ///
  /// In en, this message translates to:
  /// **'Set main sidebar width to {value} px'**
  String aiActionSidebarWidth(String value);

  /// No description provided for @aiActionSplitWidth.
  ///
  /// In en, this message translates to:
  /// **'Set device split width to {value} px'**
  String aiActionSplitWidth(String value);

  /// No description provided for @aiActionSettingsWidth.
  ///
  /// In en, this message translates to:
  /// **'Set settings sidebar width to {value} px'**
  String aiActionSettingsWidth(String value);

  /// No description provided for @aiActionUnknown.
  ///
  /// In en, this message translates to:
  /// **'Tool operation'**
  String get aiActionUnknown;

  /// No description provided for @aiSearchChatHistory.
  ///
  /// In en, this message translates to:
  /// **'Search original chat history'**
  String get aiSearchChatHistory;

  /// No description provided for @aiReadChatHistory.
  ///
  /// In en, this message translates to:
  /// **'Read original chat message'**
  String get aiReadChatHistory;

  /// No description provided for @aiReturnedMessages.
  ///
  /// In en, this message translates to:
  /// **'Messages returned: {count}'**
  String aiReturnedMessages(int count);

  /// No description provided for @aiReturnedAgents.
  ///
  /// In en, this message translates to:
  /// **'Agents returned: {count}'**
  String aiReturnedAgents(int count);

  /// No description provided for @aiMoreAvailable.
  ///
  /// In en, this message translates to:
  /// **'More available'**
  String get aiMoreAvailable;

  /// No description provided for @aiHistoryMatches.
  ///
  /// In en, this message translates to:
  /// **'Matching messages returned: {count}'**
  String aiHistoryMatches(int count);

  /// No description provided for @aiHistoryMessageMissing.
  ///
  /// In en, this message translates to:
  /// **'Message not found in this conversation.'**
  String get aiHistoryMessageMissing;

  /// No description provided for @aiHistoryMessageRead.
  ///
  /// In en, this message translates to:
  /// **'Read message {id}'**
  String aiHistoryMessageRead(String id);

  /// No description provided for @aiServiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Model services'**
  String get aiServiceTitle;

  /// No description provided for @aiServiceDescription.
  ///
  /// In en, this message translates to:
  /// **'Add model services and configure endpoints, keys and models. Keys use this device’s system secure storage.'**
  String get aiServiceDescription;

  /// No description provided for @aiProviderLabel.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get aiProviderLabel;

  /// No description provided for @aiProviderDescription.
  ///
  /// In en, this message translates to:
  /// **'Official providers set the API URL and protocol automatically. Choose Custom to configure them yourself. Switching providers clears the entered key and model list.'**
  String get aiProviderDescription;

  /// No description provided for @aiProviderDeepseek.
  ///
  /// In en, this message translates to:
  /// **'DeepSeek (official)'**
  String get aiProviderDeepseek;

  /// No description provided for @aiProviderOpenAi.
  ///
  /// In en, this message translates to:
  /// **'OpenAI (official)'**
  String get aiProviderOpenAi;

  /// No description provided for @aiProviderGemini.
  ///
  /// In en, this message translates to:
  /// **'Google Gemini (official)'**
  String get aiProviderGemini;

  /// No description provided for @aiProviderCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get aiProviderCustom;

  /// No description provided for @aiProviderCompatible.
  ///
  /// In en, this message translates to:
  /// **'OpenAI-compatible API'**
  String get aiProviderCompatible;

  /// No description provided for @aiBaseUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'API URL'**
  String get aiBaseUrlLabel;

  /// No description provided for @aiBaseUrlDescription.
  ///
  /// In en, this message translates to:
  /// **'Enter the API URL. The client adds the path required by the selected protocol.'**
  String get aiBaseUrlDescription;

  /// No description provided for @aiDragService.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder services'**
  String get aiDragService;

  /// No description provided for @aiModelLabel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get aiModelLabel;

  /// No description provided for @aiModelDescription.
  ///
  /// In en, this message translates to:
  /// **'Model identifier used by the selected service.'**
  String get aiModelDescription;

  /// No description provided for @aiApiKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get aiApiKeyLabel;

  /// No description provided for @aiApiKeyDescription.
  ///
  /// In en, this message translates to:
  /// **'The key is saved locally using the operating system secure storage.'**
  String get aiApiKeyDescription;

  /// No description provided for @aiApiKeyStored.
  ///
  /// In en, this message translates to:
  /// **'A key is saved securely. Enter a new key to replace it.'**
  String get aiApiKeyStored;

  /// No description provided for @aiRemoveApiKey.
  ///
  /// In en, this message translates to:
  /// **'Remove saved API key'**
  String get aiRemoveApiKey;

  /// No description provided for @aiSaveAndTest.
  ///
  /// In en, this message translates to:
  /// **'Save and test connection'**
  String get aiSaveAndTest;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @notSignedIn.
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get notSignedIn;

  /// No description provided for @accountUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Accounts are not available yet. You can still use local device features.'**
  String get accountUnavailable;

  /// No description provided for @showSidebar.
  ///
  /// In en, this message translates to:
  /// **'Show sidebar'**
  String get showSidebar;

  /// No description provided for @hideSidebar.
  ///
  /// In en, this message translates to:
  /// **'Hide sidebar'**
  String get hideSidebar;

  /// No description provided for @minimizeWindow.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get minimizeWindow;

  /// No description provided for @maximizeWindow.
  ///
  /// In en, this message translates to:
  /// **'Maximize'**
  String get maximizeWindow;

  /// No description provided for @restoreWindow.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restoreWindow;

  /// No description provided for @closeWindow.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeWindow;

  /// No description provided for @closeSettings.
  ///
  /// In en, this message translates to:
  /// **'Close settings'**
  String get closeSettings;

  /// No description provided for @decreaseValue.
  ///
  /// In en, this message translates to:
  /// **'Decrease value'**
  String get decreaseValue;

  /// No description provided for @increaseValue.
  ///
  /// In en, this message translates to:
  /// **'Increase value'**
  String get increaseValue;

  /// No description provided for @homeDevicesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your LILYGO devices, all in one place'**
  String get homeDevicesSubtitle;

  /// No description provided for @homeDevicesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No devices yet'**
  String get homeDevicesEmpty;

  /// No description provided for @homeDevicesEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'Add your first device\nand bring it into LilygoBox.'**
  String get homeDevicesEmptyDescription;

  /// No description provided for @homeDeviceSearch.
  ///
  /// In en, this message translates to:
  /// **'Search by name or model'**
  String get homeDeviceSearch;

  /// No description provided for @homeClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get homeClearSearch;

  /// No description provided for @homeDeviceOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get homeDeviceOnline;

  /// No description provided for @homeDeviceOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get homeDeviceOffline;

  /// No description provided for @homeDeviceConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting'**
  String get homeDeviceConnecting;

  /// No description provided for @homeDevicesNoResults.
  ///
  /// In en, this message translates to:
  /// **'No matching devices'**
  String get homeDevicesNoResults;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @connectYourDevice.
  ///
  /// In en, this message translates to:
  /// **'Connect your device'**
  String get connectYourDevice;

  /// No description provided for @discoveryDescription.
  ///
  /// In en, this message translates to:
  /// **'Make sure your device is powered on and allows LilygoBox connections, then select the device to connect.'**
  String get discoveryDescription;

  /// No description provided for @discoveredDevices.
  ///
  /// In en, this message translates to:
  /// **'Discovered devices'**
  String get discoveredDevices;

  /// No description provided for @searchingDevices.
  ///
  /// In en, this message translates to:
  /// **'Looking for devices…'**
  String get searchingDevices;

  /// No description provided for @deleteDevice.
  ///
  /// In en, this message translates to:
  /// **'Delete device'**
  String get deleteDevice;

  /// No description provided for @deleteDeviceConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete device?'**
  String get deleteDeviceConfirmTitle;

  /// No description provided for @deleteDeviceConfirmDescription.
  ///
  /// In en, this message translates to:
  /// **'This will disconnect from “{deviceName}” and remove its settings and pairing information from this computer. Adding it again will require new approval.'**
  String deleteDeviceConfirmDescription(String deviceName);

  /// No description provided for @deleteDeviceSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Device deleted.'**
  String get deleteDeviceSucceeded;

  /// No description provided for @deleteDeviceFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to delete this device. Please try again.'**
  String get deleteDeviceFailed;

  /// No description provided for @discoveryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No devices found'**
  String get discoveryEmpty;

  /// No description provided for @discoveryEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'Make sure your device is powered on and allows app connections.\nFor local network connections, make sure both devices are on the same network.'**
  String get discoveryEmptyDescription;

  /// No description provided for @discoveryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Device discovery unavailable'**
  String get discoveryUnavailable;

  /// No description provided for @discoveryUnavailableDescription.
  ///
  /// In en, this message translates to:
  /// **'Device connections are not available in this version yet.'**
  String get discoveryUnavailableDescription;

  /// No description provided for @discoveryFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to find devices'**
  String get discoveryFailed;

  /// No description provided for @discoveryFailedDescription.
  ///
  /// In en, this message translates to:
  /// **'The search could not finish. Check your network connection and network access permissions, then try again.'**
  String get discoveryFailedDescription;

  /// No description provided for @searchAgain.
  ///
  /// In en, this message translates to:
  /// **'Search again'**
  String get searchAgain;

  /// No description provided for @deviceConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to your device…'**
  String get deviceConnecting;

  /// No description provided for @lanConnectingDescription.
  ///
  /// In en, this message translates to:
  /// **'Establishing the connection. Please wait.'**
  String get lanConnectingDescription;

  /// No description provided for @deviceConnected.
  ///
  /// In en, this message translates to:
  /// **'Device connected'**
  String get deviceConnected;

  /// No description provided for @deviceConnectionComplete.
  ///
  /// In en, this message translates to:
  /// **'Connection complete'**
  String get deviceConnectionComplete;

  /// No description provided for @backToHome.
  ///
  /// In en, this message translates to:
  /// **'Back to home'**
  String get backToHome;

  /// No description provided for @deviceConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not connect'**
  String get deviceConnectionFailed;

  /// No description provided for @deviceConnectionFailedDescription.
  ///
  /// In en, this message translates to:
  /// **'Could not establish a connection. Make sure the device is online and allows LilygoBox connections, then try again.'**
  String get deviceConnectionFailedDescription;

  /// No description provided for @retryConnection.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retryConnection;

  /// No description provided for @cancelConnection.
  ///
  /// In en, this message translates to:
  /// **'Cancel connection'**
  String get cancelConnection;

  /// No description provided for @openDevice.
  ///
  /// In en, this message translates to:
  /// **'Open device'**
  String get openDevice;

  /// No description provided for @deviceConnectionHelp.
  ///
  /// In en, this message translates to:
  /// **'Connection help'**
  String get deviceConnectionHelp;

  /// No description provided for @deviceConnectionTroubleshooting.
  ///
  /// In en, this message translates to:
  /// **'Troubleshoot connection'**
  String get deviceConnectionTroubleshooting;

  /// No description provided for @closeHelp.
  ///
  /// In en, this message translates to:
  /// **'Close help'**
  String get closeHelp;

  /// No description provided for @deviceHelpPreparation.
  ///
  /// In en, this message translates to:
  /// **'Prepare your device'**
  String get deviceHelpPreparation;

  /// No description provided for @deviceHelpPreparationDescription.
  ///
  /// In en, this message translates to:
  /// **'Make sure your device is powered on and allows LilygoBox connections. Refer to the instructions for your device.'**
  String get deviceHelpPreparationDescription;

  /// No description provided for @deviceHelpNetwork.
  ///
  /// In en, this message translates to:
  /// **'Check the network'**
  String get deviceHelpNetwork;

  /// No description provided for @deviceHelpNetworkDescription.
  ///
  /// In en, this message translates to:
  /// **'For local network connections, connect your computer or phone and the device to the same network. If the device is still not found, check firewall permissions for the app and whether your router blocks communication between devices.'**
  String get deviceHelpNetworkDescription;

  /// No description provided for @deviceHelpApproval.
  ///
  /// In en, this message translates to:
  /// **'Approve the connection'**
  String get deviceHelpApproval;

  /// No description provided for @deviceHelpApprovalDescription.
  ///
  /// In en, this message translates to:
  /// **'Follow the device prompts to approve the first connection. Previously authorized devices usually do not require confirmation again. Adding a deleted device requires new approval.'**
  String get deviceHelpApprovalDescription;

  /// No description provided for @tapToConnect.
  ///
  /// In en, this message translates to:
  /// **'Select to connect'**
  String get tapToConnect;

  /// No description provided for @resizeSettingsSidebar.
  ///
  /// In en, this message translates to:
  /// **'Resize settings sidebar'**
  String get resizeSettingsSidebar;

  /// No description provided for @appearanceSettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Customize the interface with your preferred theme.'**
  String get appearanceSettingsDescription;

  /// No description provided for @languageSettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose the display language for LilygoBox.'**
  String get languageSettingsDescription;

  /// No description provided for @generalSettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Manage application preferences and defaults.'**
  String get generalSettingsDescription;

  /// No description provided for @chatNotificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Desktop notifications'**
  String get chatNotificationsTitle;

  /// No description provided for @chatNotificationsDescription.
  ///
  /// In en, this message translates to:
  /// **'Send a Windows notification when a reply finishes, fails, or needs approval or input while you are away from that chat, and flash the taskbar icon when the window is in the background.'**
  String get chatNotificationsDescription;

  /// No description provided for @chatNotificationReplyCompleted.
  ///
  /// In en, this message translates to:
  /// **'Reply completed'**
  String get chatNotificationReplyCompleted;

  /// No description provided for @chatNotificationReplyFailed.
  ///
  /// In en, this message translates to:
  /// **'Reply failed'**
  String get chatNotificationReplyFailed;

  /// No description provided for @chatNotificationApprovalNeeded.
  ///
  /// In en, this message translates to:
  /// **'Approval required'**
  String get chatNotificationApprovalNeeded;

  /// No description provided for @chatNotificationInputNeeded.
  ///
  /// In en, this message translates to:
  /// **'Input required'**
  String get chatNotificationInputNeeded;

  /// No description provided for @aboutSettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Application information and version.'**
  String get aboutSettingsDescription;

  /// No description provided for @checkForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkForUpdates;

  /// No description provided for @checkForAppUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for app updates'**
  String get checkForAppUpdates;

  /// No description provided for @appUpdateTitle.
  ///
  /// In en, this message translates to:
  /// **'App update'**
  String get appUpdateTitle;

  /// No description provided for @appVersion.
  ///
  /// In en, this message translates to:
  /// **'App version'**
  String get appVersion;

  /// No description provided for @downloadAppUpdate.
  ///
  /// In en, this message translates to:
  /// **'Download update'**
  String get downloadAppUpdate;

  /// No description provided for @downloadInBackground.
  ///
  /// In en, this message translates to:
  /// **'Download in background'**
  String get downloadInBackground;

  /// No description provided for @cancelDownload.
  ///
  /// In en, this message translates to:
  /// **'Cancel download'**
  String get cancelDownload;

  /// No description provided for @installAppUpdate.
  ///
  /// In en, this message translates to:
  /// **'Install update'**
  String get installAppUpdate;

  /// No description provided for @preparingAppUpdate.
  ///
  /// In en, this message translates to:
  /// **'Preparing installer…'**
  String get preparingAppUpdate;

  /// No description provided for @downloadingAppUpdate.
  ///
  /// In en, this message translates to:
  /// **'Downloading update…'**
  String get downloadingAppUpdate;

  /// No description provided for @appUpdateDownloadingPercent.
  ///
  /// In en, this message translates to:
  /// **'Downloading update {percent}%'**
  String appUpdateDownloadingPercent(int percent);

  /// No description provided for @appUpdateReadyToInstall.
  ///
  /// In en, this message translates to:
  /// **'Update ready to install'**
  String get appUpdateReadyToInstall;

  /// No description provided for @appUpdateDownloadFailedTooltip.
  ///
  /// In en, this message translates to:
  /// **'Update download failed, click to retry'**
  String get appUpdateDownloadFailedTooltip;

  /// No description provided for @appUpdateDownloadProgress.
  ///
  /// In en, this message translates to:
  /// **'{received} MB / {total} MB'**
  String appUpdateDownloadProgress(Object received, Object total);

  /// No description provided for @appUpdateDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Download complete. The installer passed integrity verification.'**
  String get appUpdateDownloaded;

  /// No description provided for @appUpdateDownloadFailure.
  ///
  /// In en, this message translates to:
  /// **'Update download failed. Check your network and free disk space, then retry.'**
  String get appUpdateDownloadFailure;

  /// Shown when the release exists but the installer URL returns HTTP 404.
  ///
  /// In en, this message translates to:
  /// **'The installer is missing from the release (HTTP 404). Try again once it has been published.'**
  String get appUpdateInstallerNotFound;

  /// No description provided for @appUpdateIntegrityFailure.
  ///
  /// In en, this message translates to:
  /// **'The installer size or SHA-256 does not match. Installation was stopped.'**
  String get appUpdateIntegrityFailure;

  /// No description provided for @appUpdateInstallerLaunchFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not start the update installer. Try again, or open the downloaded installer manually.'**
  String get appUpdateInstallerLaunchFailure;

  /// No description provided for @checkingForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Checking for updates…'**
  String get checkingForUpdates;

  /// No description provided for @upToDate.
  ///
  /// In en, this message translates to:
  /// **'You are up to date'**
  String get upToDate;

  /// No description provided for @updateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update available: {version}'**
  String updateAvailable(Object version);

  /// No description provided for @updateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to check for updates'**
  String get updateCheckFailed;

  /// No description provided for @updateCheckNetworkFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to GitHub. Check your network connection or proxy settings.'**
  String get updateCheckNetworkFailure;

  /// No description provided for @updateCheckTimeout.
  ///
  /// In en, this message translates to:
  /// **'The connection to GitHub timed out. Try again later.'**
  String get updateCheckTimeout;

  /// No description provided for @updateCheckManifestMissing.
  ///
  /// In en, this message translates to:
  /// **'The {channel} update manifest has not been published on GitHub yet.'**
  String updateCheckManifestMissing(Object channel);

  /// No description provided for @updateChannelAlpha.
  ///
  /// In en, this message translates to:
  /// **'Alpha'**
  String get updateChannelAlpha;

  /// No description provided for @updateChannelBeta.
  ///
  /// In en, this message translates to:
  /// **'Beta'**
  String get updateChannelBeta;

  /// No description provided for @updateChannelStable.
  ///
  /// In en, this message translates to:
  /// **'Stable'**
  String get updateChannelStable;

  /// No description provided for @updateCheckServerFailure.
  ///
  /// In en, this message translates to:
  /// **'GitHub returned a server error. Try again later.'**
  String get updateCheckServerFailure;

  /// No description provided for @updateCheckHttpFailure.
  ///
  /// In en, this message translates to:
  /// **'GitHub rejected the update request. Check that the release is public.'**
  String get updateCheckHttpFailure;

  /// No description provided for @updateCheckInvalidManifest.
  ///
  /// In en, this message translates to:
  /// **'GitHub returned an invalid update manifest.'**
  String get updateCheckInvalidManifest;

  /// No description provided for @updateCheckUnknownFailure.
  ///
  /// In en, this message translates to:
  /// **'An unexpected error occurred while checking for updates.'**
  String get updateCheckUnknownFailure;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @configurationTitle.
  ///
  /// In en, this message translates to:
  /// **'Configuration'**
  String get configurationTitle;

  /// No description provided for @configurationDescription.
  ///
  /// In en, this message translates to:
  /// **'Export or import appearance and layout preferences. Account data, devices, and firmware cache are excluded.'**
  String get configurationDescription;

  /// No description provided for @configurationExport.
  ///
  /// In en, this message translates to:
  /// **'Export configuration'**
  String get configurationExport;

  /// No description provided for @configurationImport.
  ///
  /// In en, this message translates to:
  /// **'Import configuration'**
  String get configurationImport;

  /// No description provided for @configurationExportSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Configuration exported successfully.'**
  String get configurationExportSucceeded;

  /// No description provided for @configurationImportSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Configuration imported successfully.'**
  String get configurationImportSucceeded;

  /// No description provided for @configurationExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export the configuration file.'**
  String get configurationExportFailed;

  /// No description provided for @configurationImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not import the configuration file.'**
  String get configurationImportFailed;

  /// No description provided for @configurationImportInvalid.
  ///
  /// In en, this message translates to:
  /// **'This file is invalid or uses an unsupported configuration version.'**
  String get configurationImportInvalid;

  /// No description provided for @configurationImportConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Import configuration?'**
  String get configurationImportConfirmTitle;

  /// No description provided for @configurationImportConfirmDescription.
  ///
  /// In en, this message translates to:
  /// **'Importing this file will overwrite the current configuration.'**
  String get configurationImportConfirmDescription;

  /// No description provided for @configurationMainSidebar.
  ///
  /// In en, this message translates to:
  /// **'Main sidebar'**
  String get configurationMainSidebar;

  /// No description provided for @configurationSettingsSidebar.
  ///
  /// In en, this message translates to:
  /// **'Settings sidebar'**
  String get configurationSettingsSidebar;

  /// No description provided for @configurationContentPane.
  ///
  /// In en, this message translates to:
  /// **'Content pane'**
  String get configurationContentPane;

  /// No description provided for @configurationVisible.
  ///
  /// In en, this message translates to:
  /// **'Visible'**
  String get configurationVisible;

  /// No description provided for @configurationCollapsed.
  ///
  /// In en, this message translates to:
  /// **'Collapsed'**
  String get configurationCollapsed;

  /// No description provided for @configurationFileType.
  ///
  /// In en, this message translates to:
  /// **'LilygoBox configuration (.json.zst)'**
  String get configurationFileType;

  /// No description provided for @restoreDefaults.
  ///
  /// In en, this message translates to:
  /// **'Restore defaults'**
  String get restoreDefaults;

  /// No description provided for @restoreDefaultsDescription.
  ///
  /// In en, this message translates to:
  /// **'Reset application preferences while keeping your account and added devices.'**
  String get restoreDefaultsDescription;

  /// No description provided for @restoreDefaultsConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore default settings?'**
  String get restoreDefaultsConfirmTitle;

  /// No description provided for @restoreDefaultsConfirmDescription.
  ///
  /// In en, this message translates to:
  /// **'The theme will reset to Light with Iris Purple accent, the language to English, and sidebar layouts to their defaults. Your account and added devices will be kept.'**
  String get restoreDefaultsConfirmDescription;

  /// No description provided for @settingsCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get settingsCancel;

  /// No description provided for @profileDescription.
  ///
  /// In en, this message translates to:
  /// **'View and manage your personal profile.'**
  String get profileDescription;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get createAccount;

  /// No description provided for @githubSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in with GitHub'**
  String get githubSignIn;

  /// No description provided for @githubAccountDescription.
  ///
  /// In en, this message translates to:
  /// **'Link your public GitHub profile. Devices and app settings stay on this device.'**
  String get githubAccountDescription;

  /// No description provided for @githubRequesting.
  ///
  /// In en, this message translates to:
  /// **'Requesting an authorization code…'**
  String get githubRequesting;

  /// No description provided for @githubRestoring.
  ///
  /// In en, this message translates to:
  /// **'Checking your session…'**
  String get githubRestoring;

  /// No description provided for @githubCompleting.
  ///
  /// In en, this message translates to:
  /// **'Finishing sign-in…'**
  String get githubCompleting;

  /// No description provided for @githubSigningOut.
  ///
  /// In en, this message translates to:
  /// **'Signing out…'**
  String get githubSigningOut;

  /// No description provided for @githubCodeInstructions.
  ///
  /// In en, this message translates to:
  /// **'Copy the code below, enter it on GitHub, and approve access. Then return to the app.'**
  String get githubCodeInstructions;

  /// No description provided for @githubWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for GitHub authorization…'**
  String get githubWaiting;

  /// No description provided for @githubCopyCode.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get githubCopyCode;

  /// No description provided for @githubCodeCopied.
  ///
  /// In en, this message translates to:
  /// **'Code copied'**
  String get githubCodeCopied;

  /// No description provided for @githubOpenBrowser.
  ///
  /// In en, this message translates to:
  /// **'Open GitHub authorization'**
  String get githubOpenBrowser;

  /// No description provided for @githubSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get githubSignOut;

  /// No description provided for @githubSignOutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out?'**
  String get githubSignOutConfirmTitle;

  /// No description provided for @githubSignOutDescription.
  ///
  /// In en, this message translates to:
  /// **'Signing out removes the saved session on this device. Your GitHub account and local devices are kept. Revoke app access in GitHub authorized application settings.'**
  String get githubSignOutDescription;

  /// No description provided for @githubNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'GitHub sign-in is not configured yet. Local device features are available.'**
  String get githubNotConfigured;

  /// No description provided for @githubUnsupported.
  ///
  /// In en, this message translates to:
  /// **'GitHub sign-in is not available on this platform yet.'**
  String get githubUnsupported;

  /// No description provided for @githubNetworkError.
  ///
  /// In en, this message translates to:
  /// **'Cannot connect to GitHub. Check your connection and try again.'**
  String get githubNetworkError;

  /// No description provided for @githubDenied.
  ///
  /// In en, this message translates to:
  /// **'Authorization was declined. You can start sign-in again.'**
  String get githubDenied;

  /// No description provided for @githubExpired.
  ///
  /// In en, this message translates to:
  /// **'The authorization code or session has expired. Please sign in again.'**
  String get githubExpired;

  /// No description provided for @githubConfigurationError.
  ///
  /// In en, this message translates to:
  /// **'GitHub sign-in is misconfigured. Please contact the app maintainer.'**
  String get githubConfigurationError;

  /// No description provided for @githubRateLimited.
  ///
  /// In en, this message translates to:
  /// **'GitHub has limited requests. Please try again later.'**
  String get githubRateLimited;

  /// No description provided for @githubInvalidResponse.
  ///
  /// In en, this message translates to:
  /// **'Could not complete GitHub authorization. Please try again later.'**
  String get githubInvalidResponse;

  /// No description provided for @githubStorageError.
  ///
  /// In en, this message translates to:
  /// **'Cannot access secure storage. Check system permissions and try again.'**
  String get githubStorageError;

  /// No description provided for @githubBrowserError.
  ///
  /// In en, this message translates to:
  /// **'Cannot open the browser. Visit https://github.com/login/device and enter the code above.'**
  String get githubBrowserError;

  /// No description provided for @githubRetryRestore.
  ///
  /// In en, this message translates to:
  /// **'Retry session verification'**
  String get githubRetryRestore;

  /// No description provided for @githubRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get githubRetry;

  /// 工作流读取失败，解释暂停保存的原因。
  ///
  /// In en, this message translates to:
  /// **'Saving is paused to protect the original data because the workflow did not load completely.'**
  String get workspaceReadError;

  /// 持续保存失败时的状态说明。
  ///
  /// In en, this message translates to:
  /// **'Some changes are not saved yet. Retrying automatically. Check disk space and write permissions.'**
  String get workspaceWriteError;

  /// 重新读取并校验工作流后自动保存。
  ///
  /// In en, this message translates to:
  /// **'Reload workflow'**
  String get workspaceRetryRestore;

  /// 不等待下次自动重试，立即保存。
  ///
  /// In en, this message translates to:
  /// **'Retry saving now'**
  String get workspaceRetrySave;

  /// 会话读取失败的卡片状态。
  ///
  /// In en, this message translates to:
  /// **'Load failed'**
  String get workspaceCardLoadFailed;

  /// 重读后仍不能恢复会话的卡片状态。
  ///
  /// In en, this message translates to:
  /// **'Still unavailable'**
  String get workspaceCardRetryFailed;

  /// 上级卡片恢复后自动加载下级。
  ///
  /// In en, this message translates to:
  /// **'Waiting for parent'**
  String get workspaceCardWaiting;

  /// 卡片加载失败时说明原记录未被覆盖。
  ///
  /// In en, this message translates to:
  /// **'Original record preserved'**
  String get workspaceCardProtected;

  /// 只重读这张卡片及依赖它的下级。
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get workspaceCardReload;

  /// 正在重读卡片的状态。
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get workspaceCardReloading;

  /// No description provided for @preferencesReadError.
  ///
  /// In en, this message translates to:
  /// **'Local settings could not be read. Defaults are in use and the original settings have not been overwritten. Check folder permissions and retry.'**
  String get preferencesReadError;

  /// No description provided for @preferencesWriteError.
  ///
  /// In en, this message translates to:
  /// **'Local settings could not be saved. Changes may be lost after restarting. Check disk space and folder permissions, then retry.'**
  String get preferencesWriteError;

  /// No description provided for @preferencesRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get preferencesRetry;

  /// No description provided for @preferencesExitWithoutSaving.
  ///
  /// In en, this message translates to:
  /// **'Exit without saving'**
  String get preferencesExitWithoutSaving;

  /// No description provided for @trayShowWindow.
  ///
  /// In en, this message translates to:
  /// **'Show window'**
  String get trayShowWindow;

  /// No description provided for @trayExit.
  ///
  /// In en, this message translates to:
  /// **'Exit'**
  String get trayExit;

  /// No description provided for @lanOffline.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get lanOffline;

  /// No description provided for @lanModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get lanModel;

  /// No description provided for @lanModelVersion.
  ///
  /// In en, this message translates to:
  /// **'Model version'**
  String get lanModelVersion;

  /// No description provided for @lanMacAddress.
  ///
  /// In en, this message translates to:
  /// **'MAC address'**
  String get lanMacAddress;

  /// No description provided for @lanIdentityChanged.
  ///
  /// In en, this message translates to:
  /// **'The device identity has changed. Connection stopped. If you reset this device, pair it again.'**
  String get lanIdentityChanged;

  /// No description provided for @lanRepair.
  ///
  /// In en, this message translates to:
  /// **'Pair again'**
  String get lanRepair;

  /// No description provided for @lanRepairDescription.
  ///
  /// In en, this message translates to:
  /// **'Continue only if you reset this device. This clears its local pairing information. You will need to approve the connection on the device again.'**
  String get lanRepairDescription;

  /// No description provided for @lanDeviceId.
  ///
  /// In en, this message translates to:
  /// **'Device ID'**
  String get lanDeviceId;

  /// No description provided for @lanAddress.
  ///
  /// In en, this message translates to:
  /// **'IP address'**
  String get lanAddress;

  /// No description provided for @lanFirmware.
  ///
  /// In en, this message translates to:
  /// **'Firmware'**
  String get lanFirmware;

  /// No description provided for @lanUptime.
  ///
  /// In en, this message translates to:
  /// **'Device uptime'**
  String get lanUptime;

  /// No description provided for @uptimeDaySingular.
  ///
  /// In en, this message translates to:
  /// **'day'**
  String get uptimeDaySingular;

  /// No description provided for @uptimeDayPlural.
  ///
  /// In en, this message translates to:
  /// **'days'**
  String uptimeDayPlural(int days);

  /// No description provided for @lanDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get lanDisconnect;

  /// No description provided for @lanDisconnectConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Disconnect device?'**
  String get lanDisconnectConfirmTitle;

  /// No description provided for @lanDisconnectDescription.
  ///
  /// In en, this message translates to:
  /// **'Your pairing information will be kept. Automatic connection will pause for this session. You can reconnect manually or restart the app to resume automatic connection.'**
  String get lanDisconnectDescription;

  /// No description provided for @lanConnectedDescription.
  ///
  /// In en, this message translates to:
  /// **'Connected to the device. Device information is refreshed automatically.'**
  String get lanConnectedDescription;

  /// No description provided for @lanConfirmOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Please allow the connection on your device.'**
  String get lanConfirmOnDevice;

  /// No description provided for @lanReconnectDescription.
  ///
  /// In en, this message translates to:
  /// **'Make sure your device is online and allows LilygoBox connections, then try again. If you still cannot connect, search for the device again.'**
  String get lanReconnectDescription;

  /// No description provided for @deviceDashboardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Screen, sound and device connection'**
  String get deviceDashboardSubtitle;

  /// No description provided for @deviceDashboardMyDevice.
  ///
  /// In en, this message translates to:
  /// **'Device information'**
  String get deviceDashboardMyDevice;

  /// No description provided for @deviceDashboardIdentity.
  ///
  /// In en, this message translates to:
  /// **'Model and firmware'**
  String get deviceDashboardIdentity;

  /// No description provided for @deviceDashboardViewInfo.
  ///
  /// In en, this message translates to:
  /// **'View device information'**
  String get deviceDashboardViewInfo;

  /// No description provided for @deviceDashboardBattery.
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get deviceDashboardBattery;

  /// No description provided for @deviceDashboardCharging.
  ///
  /// In en, this message translates to:
  /// **'Charging'**
  String get deviceDashboardCharging;

  /// No description provided for @deviceDashboardViewBattery.
  ///
  /// In en, this message translates to:
  /// **'View charge and battery status'**
  String get deviceDashboardViewBattery;

  /// No description provided for @deviceDashboardSound.
  ///
  /// In en, this message translates to:
  /// **'Sound'**
  String get deviceDashboardSound;

  /// No description provided for @deviceDisableVibration.
  ///
  /// In en, this message translates to:
  /// **'Disable vibration'**
  String get deviceDisableVibration;

  /// No description provided for @deviceEnableVibration.
  ///
  /// In en, this message translates to:
  /// **'Enable vibration'**
  String get deviceEnableVibration;

  /// No description provided for @deviceMute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get deviceMute;

  /// No description provided for @deviceSoundAndHaptics.
  ///
  /// In en, this message translates to:
  /// **'Sound and haptics'**
  String get deviceSoundAndHaptics;

  /// No description provided for @deviceVibrationIntensity.
  ///
  /// In en, this message translates to:
  /// **'Vibration intensity'**
  String get deviceVibrationIntensity;

  /// No description provided for @deviceUnmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get deviceUnmute;

  /// No description provided for @deviceScreenTurnOff.
  ///
  /// In en, this message translates to:
  /// **'Turn screen off'**
  String get deviceScreenTurnOff;

  /// No description provided for @deviceScreenTurnOn.
  ///
  /// In en, this message translates to:
  /// **'Turn screen on'**
  String get deviceScreenTurnOn;

  /// Button that remotely unlocks the connected device screen.
  ///
  /// In en, this message translates to:
  /// **'Unlock screen'**
  String get deviceScreenUnlock;

  /// Button that remotely locks the connected device screen.
  ///
  /// In en, this message translates to:
  /// **'Lock screen'**
  String get deviceScreenLock;

  /// Status shown when the connected device reports a locked screen.
  ///
  /// In en, this message translates to:
  /// **'Screen locked'**
  String get deviceScreenLocked;

  /// No description provided for @deviceDashboardScreenOn.
  ///
  /// In en, this message translates to:
  /// **'Screen is on'**
  String get deviceDashboardScreenOn;

  /// No description provided for @deviceDashboardScreenOff.
  ///
  /// In en, this message translates to:
  /// **'Screen is off'**
  String get deviceDashboardScreenOff;

  /// No description provided for @deviceDashboardRotation.
  ///
  /// In en, this message translates to:
  /// **'Screen rotation'**
  String get deviceDashboardRotation;

  /// No description provided for @deviceAutoLock.
  ///
  /// In en, this message translates to:
  /// **'Auto lock'**
  String get deviceAutoLock;

  /// No description provided for @deviceAutoLockNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get deviceAutoLockNever;

  /// No description provided for @deviceAutoLockSeconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds} sec'**
  String deviceAutoLockSeconds(int seconds);

  /// No description provided for @deviceAutoLockMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String deviceAutoLockMinutes(int minutes);

  /// No description provided for @deviceDashboardConnection.
  ///
  /// In en, this message translates to:
  /// **'Device connection'**
  String get deviceDashboardConnection;

  /// No description provided for @deviceInformationTitle.
  ///
  /// In en, this message translates to:
  /// **'Device information'**
  String get deviceInformationTitle;

  /// No description provided for @deviceInformationIdentity.
  ///
  /// In en, this message translates to:
  /// **'LilygoBox device'**
  String get deviceInformationIdentity;

  /// No description provided for @deviceInformationConnection.
  ///
  /// In en, this message translates to:
  /// **'Device connection'**
  String get deviceInformationConnection;

  /// No description provided for @deviceInformationView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get deviceInformationView;

  /// No description provided for @connectionReady.
  ///
  /// In en, this message translates to:
  /// **'Connection ready'**
  String get connectionReady;

  /// No description provided for @connectionThisComputer.
  ///
  /// In en, this message translates to:
  /// **'This computer'**
  String get connectionThisComputer;

  /// No description provided for @connectionInformation.
  ///
  /// In en, this message translates to:
  /// **'Connection information'**
  String get connectionInformation;

  /// No description provided for @connectionStatus.
  ///
  /// In en, this message translates to:
  /// **'Connection status'**
  String get connectionStatus;

  /// No description provided for @connectionMethod.
  ///
  /// In en, this message translates to:
  /// **'Connection method'**
  String get connectionMethod;

  /// No description provided for @connectionManage.
  ///
  /// In en, this message translates to:
  /// **'Manage connection'**
  String get connectionManage;

  /// No description provided for @connectionManualRecovery.
  ///
  /// In en, this message translates to:
  /// **'After disconnecting manually, select Reconnect to restore the connection.'**
  String get connectionManualRecovery;

  /// No description provided for @connectionCredentialTitle.
  ///
  /// In en, this message translates to:
  /// **'Connection credentials'**
  String get connectionCredentialTitle;

  /// No description provided for @connectionCredentialDescription.
  ///
  /// In en, this message translates to:
  /// **'Credentials are saved after initial authorization, so reconnecting does not require approval again. Disconnecting keeps them; deleting the device removes its locally saved credentials.'**
  String get connectionCredentialDescription;

  /// No description provided for @deviceConnectionStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Device status'**
  String get deviceConnectionStatusTitle;

  /// No description provided for @deviceBatteryUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get deviceBatteryUnknown;

  /// No description provided for @deviceBatteryFull.
  ///
  /// In en, this message translates to:
  /// **'Fully charged'**
  String get deviceBatteryFull;

  /// No description provided for @deviceBatteryChargingState.
  ///
  /// In en, this message translates to:
  /// **'Charging'**
  String get deviceBatteryChargingState;

  /// No description provided for @deviceBatteryPowerState.
  ///
  /// In en, this message translates to:
  /// **'On battery'**
  String get deviceBatteryPowerState;

  /// No description provided for @deviceBatteryOffline.
  ///
  /// In en, this message translates to:
  /// **'Device not connected'**
  String get deviceBatteryOffline;

  /// No description provided for @deviceBatteryNoData.
  ///
  /// In en, this message translates to:
  /// **'No battery data'**
  String get deviceBatteryNoData;

  /// No description provided for @deviceBatteryChargerConnected.
  ///
  /// In en, this message translates to:
  /// **'Charger connected'**
  String get deviceBatteryChargerConnected;

  /// No description provided for @deviceBatteryNotCharging.
  ///
  /// In en, this message translates to:
  /// **'Not charging'**
  String get deviceBatteryNotCharging;

  /// No description provided for @deviceBatteryVoltage.
  ///
  /// In en, this message translates to:
  /// **'Voltage'**
  String get deviceBatteryVoltage;

  /// No description provided for @deviceBatteryTemperature.
  ///
  /// In en, this message translates to:
  /// **'Temperature'**
  String get deviceBatteryTemperature;

  /// No description provided for @deviceBatteryChargingStatus.
  ///
  /// In en, this message translates to:
  /// **'Charging status'**
  String get deviceBatteryChargingStatus;

  /// No description provided for @deviceBatteryCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get deviceBatteryCurrent;

  /// No description provided for @deviceRotationConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Change display orientation?'**
  String get deviceRotationConfirmTitle;

  /// No description provided for @deviceRotationConfirmDescription.
  ///
  /// In en, this message translates to:
  /// **'Rotating will close the current page on the device and return to its home screen. Unsaved changes will be discarded. If the device is locked, it will stay locked.'**
  String get deviceRotationConfirmDescription;

  /// No description provided for @deviceRotationConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Rotate'**
  String get deviceRotationConfirmAction;

  /// No description provided for @deviceBatteryHealth.
  ///
  /// In en, this message translates to:
  /// **'Battery health'**
  String get deviceBatteryHealth;

  /// No description provided for @deviceBatteryTimeToFull.
  ///
  /// In en, this message translates to:
  /// **'Estimated time to full'**
  String get deviceBatteryTimeToFull;

  /// No description provided for @deviceBatteryTimeToEmpty.
  ///
  /// In en, this message translates to:
  /// **'Estimated battery runtime'**
  String get deviceBatteryTimeToEmpty;

  /// No description provided for @deviceBatteryDuration.
  ///
  /// In en, this message translates to:
  /// **'{hours} hr {minutes} min'**
  String deviceBatteryDuration(int hours, int minutes);

  /// No description provided for @deviceBatteryCapacity.
  ///
  /// In en, this message translates to:
  /// **'Rated battery capacity'**
  String get deviceBatteryCapacity;

  /// No description provided for @deviceBatteryCapacityEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get deviceBatteryCapacityEdit;

  /// No description provided for @deviceBatteryCapacityDescription.
  ///
  /// In en, this message translates to:
  /// **'Enter the rated capacity in mAh. This setting is saved on the device and used for battery and runtime estimates; it is not the remaining capacity.'**
  String get deviceBatteryCapacityDescription;

  /// No description provided for @deviceBatteryCapacityRange.
  ///
  /// In en, this message translates to:
  /// **'Range: {minimum}–{maximum} mAh'**
  String deviceBatteryCapacityRange(int minimum, int maximum);

  /// No description provided for @deviceBatteryCapacityInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole-number capacity within the range.'**
  String get deviceBatteryCapacityInvalid;

  /// No description provided for @deviceBatteryCapacitySaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save. Check the device connection and try again.'**
  String get deviceBatteryCapacitySaveFailed;

  /// No description provided for @deviceBatteryCapacitySaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get deviceBatteryCapacitySaving;

  /// No description provided for @deviceBatteryCapacitySave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get deviceBatteryCapacitySave;

  /// No description provided for @deviceBatteryEstimateMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String deviceBatteryEstimateMinutes(int minutes);

  /// No description provided for @deviceBatteryEstimateToFull.
  ///
  /// In en, this message translates to:
  /// **'{duration} to full'**
  String deviceBatteryEstimateToFull(String duration);

  /// No description provided for @deviceBatteryEstimateRemaining.
  ///
  /// In en, this message translates to:
  /// **'{duration} remaining'**
  String deviceBatteryEstimateRemaining(Object duration);

  /// No description provided for @deviceBatteryLevel.
  ///
  /// In en, this message translates to:
  /// **'Battery level'**
  String get deviceBatteryLevel;

  /// No description provided for @deviceWifiSignal.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi signal'**
  String get deviceWifiSignal;

  /// No description provided for @deviceNameEditDescription.
  ///
  /// In en, this message translates to:
  /// **'Enter a device name (up to 64 UTF-8 bytes). The name is saved on the device.'**
  String get deviceNameEditDescription;

  /// No description provided for @deviceNameInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a non-empty name within 64 UTF-8 bytes, without control characters.'**
  String get deviceNameInvalid;

  /// No description provided for @deviceNameSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the name. Check the device connection and try again.'**
  String get deviceNameSaveFailed;

  /// No description provided for @deviceNameStorageFailed.
  ///
  /// In en, this message translates to:
  /// **'The device could not save the name to storage. Your input has been kept; please try again.'**
  String get deviceNameStorageFailed;

  /// Firmware update interface: otaUpdating
  ///
  /// In en, this message translates to:
  /// **'Updating'**
  String get otaUpdating;

  /// Firmware update interface: otaCheck
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get otaCheck;

  /// Firmware update interface: otaNewVersion
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get otaNewVersion;

  /// Firmware update interface: otaViewStatus
  ///
  /// In en, this message translates to:
  /// **'View device update status'**
  String get otaViewStatus;

  /// Firmware update interface: otaCheckTitle
  ///
  /// In en, this message translates to:
  /// **'Check for device updates'**
  String get otaCheckTitle;

  /// Firmware update interface: otaUpdateTo
  ///
  /// In en, this message translates to:
  /// **'Update to {version}'**
  String otaUpdateTo(String version);

  /// Firmware update interface: otaUpdateFirmware
  ///
  /// In en, this message translates to:
  /// **'Device update'**
  String get otaUpdateFirmware;

  /// Firmware update interface: otaWirelessVersion
  ///
  /// In en, this message translates to:
  /// **'Wireless firmware version'**
  String get otaWirelessVersion;

  /// Firmware update interface: otaMainVersion
  ///
  /// In en, this message translates to:
  /// **'Main firmware version'**
  String get otaMainVersion;

  /// Firmware update interface: otaUnknown
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get otaUnknown;

  /// Firmware update interface: otaCheckDisconnected
  ///
  /// In en, this message translates to:
  /// **'The device disconnected or changed. Reconnect before checking for updates.'**
  String get otaCheckDisconnected;

  /// Firmware update interface: otaCheckTimeout
  ///
  /// In en, this message translates to:
  /// **'The update check timed out. Check your network and try again.'**
  String get otaCheckTimeout;

  /// Firmware update interface: otaManifestMissing
  ///
  /// In en, this message translates to:
  /// **'No OTA manifest was found for this device (HTTP 404).'**
  String get otaManifestMissing;

  /// Firmware update interface: otaManifestTimeout
  ///
  /// In en, this message translates to:
  /// **'The OTA manifest request timed out. Check your network and try again.'**
  String get otaManifestTimeout;

  /// Firmware update interface: otaManifestIncompatible
  ///
  /// In en, this message translates to:
  /// **'The OTA manifest does not match this device model, hardware version, or chip.'**
  String get otaManifestIncompatible;

  /// Firmware update interface: otaManifestNetwork
  ///
  /// In en, this message translates to:
  /// **'Could not retrieve the OTA manifest. Check your network and try again.'**
  String get otaManifestNetwork;

  /// Firmware update interface: otaCheckError
  ///
  /// In en, this message translates to:
  /// **'Could not check for updates: {detail}'**
  String otaCheckError(String detail);

  /// Firmware update interface: otaCheckFailed
  ///
  /// In en, this message translates to:
  /// **'Update check failed'**
  String get otaCheckFailed;

  /// Firmware update interface: otaChecking
  ///
  /// In en, this message translates to:
  /// **'Checking for updates…'**
  String get otaChecking;

  /// Firmware update interface: otaLatest
  ///
  /// In en, this message translates to:
  /// **'You are up to date'**
  String get otaLatest;

  /// Firmware update interface: otaCancel
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get otaCancel;

  /// Firmware update interface: otaClose
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get otaClose;

  /// Firmware update interface: otaRetry
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get otaRetry;

  /// Firmware update interface: otaFound
  ///
  /// In en, this message translates to:
  /// **'Firmware update available'**
  String get otaFound;

  /// Firmware update interface: otaDeviceTitle
  ///
  /// In en, this message translates to:
  /// **'Device update'**
  String get otaDeviceTitle;

  /// Firmware update interface: otaTitle
  ///
  /// In en, this message translates to:
  /// **'Device update'**
  String get otaTitle;

  /// Firmware update interface: otaRemoteSource
  ///
  /// In en, this message translates to:
  /// **'Device online update · Closing this window does not stop the device task'**
  String get otaRemoteSource;

  /// Firmware update interface: otaLocalSource
  ///
  /// In en, this message translates to:
  /// **'LAN update · Firmware is provided by the app that started the update'**
  String get otaLocalSource;

  /// Firmware update interface: otaDeviceCacheHint
  ///
  /// In en, this message translates to:
  /// **'The device already has all firmware required for this update. It can verify the files again and prepare installation.'**
  String get otaDeviceCacheHint;

  /// Firmware update interface: otaCacheChecking
  ///
  /// In en, this message translates to:
  /// **'Verifying firmware downloaded on this computer…'**
  String get otaCacheChecking;

  /// Firmware update interface: otaAppCacheHint
  ///
  /// In en, this message translates to:
  /// **'Downloaded and verified: {components}. Use these files and download any missing components.'**
  String otaAppCacheHint(String components);

  /// Firmware update interface: otaMainComponent
  ///
  /// In en, this message translates to:
  /// **'Main firmware'**
  String get otaMainComponent;

  /// Firmware update interface: otaWirelessComponent
  ///
  /// In en, this message translates to:
  /// **'Wireless firmware'**
  String get otaWirelessComponent;

  /// Firmware update interface: otaComponentsSeparator
  ///
  /// In en, this message translates to:
  /// **', '**
  String get otaComponentsSeparator;

  /// Firmware update interface: otaCancelling
  ///
  /// In en, this message translates to:
  /// **'Cancelling update…'**
  String get otaCancelling;

  /// Firmware update interface: otaCancelUpdate
  ///
  /// In en, this message translates to:
  /// **'Cancel update'**
  String get otaCancelUpdate;

  /// Firmware update interface: otaRedownload
  ///
  /// In en, this message translates to:
  /// **'Download again'**
  String get otaRedownload;

  /// Firmware update interface: otaUseDeviceCache
  ///
  /// In en, this message translates to:
  /// **'Use device firmware'**
  String get otaUseDeviceCache;

  /// Firmware update interface: otaUseCache
  ///
  /// In en, this message translates to:
  /// **'Use downloaded firmware'**
  String get otaUseCache;

  /// Firmware update interface: otaDownloadUpdate
  ///
  /// In en, this message translates to:
  /// **'Download update'**
  String get otaDownloadUpdate;

  /// Firmware update interface: otaInstall
  ///
  /// In en, this message translates to:
  /// **'Restart and install'**
  String get otaInstall;

  /// Firmware update interface: otaDownloadingMain
  ///
  /// In en, this message translates to:
  /// **'Downloading main firmware'**
  String get otaDownloadingMain;

  /// Firmware update interface: otaDownloadingWireless
  ///
  /// In en, this message translates to:
  /// **'Downloading wireless firmware'**
  String get otaDownloadingWireless;

  /// Firmware update interface: otaRequestCache
  ///
  /// In en, this message translates to:
  /// **'Requesting verification of firmware already on the device…'**
  String get otaRequestCache;

  /// Firmware update interface: otaCacheTimeout
  ///
  /// In en, this message translates to:
  /// **'Device firmware cache verification timed out.'**
  String get otaCacheTimeout;

  /// Firmware update interface: otaCacheRejected
  ///
  /// In en, this message translates to:
  /// **'The device did not accept the cached firmware. Try again or download the files again.'**
  String get otaCacheRejected;

  /// Firmware update interface: otaCacheFailed
  ///
  /// In en, this message translates to:
  /// **'Could not use the device firmware cache: {detail}'**
  String otaCacheFailed(String detail);

  /// Firmware update interface: otaDownloadTimeout
  ///
  /// In en, this message translates to:
  /// **'The download timed out. Please try again.'**
  String get otaDownloadTimeout;

  /// Firmware update interface: otaDownloadFailed
  ///
  /// In en, this message translates to:
  /// **'Firmware download or verification failed: {detail}'**
  String otaDownloadFailed(String detail);

  /// Firmware update interface: otaWaitingTransfer
  ///
  /// In en, this message translates to:
  /// **'Waiting for the device to accept the transfer…'**
  String get otaWaitingTransfer;

  /// Firmware update interface: otaTransferTimeout
  ///
  /// In en, this message translates to:
  /// **'Firmware transfer to the device timed out.'**
  String get otaTransferTimeout;

  /// Firmware update interface: otaTransferRejected
  ///
  /// In en, this message translates to:
  /// **'The device did not accept the transfer. Make sure its firmware supports staged updates.'**
  String get otaTransferRejected;

  /// Firmware update interface: otaTransferFailed
  ///
  /// In en, this message translates to:
  /// **'Could not transfer firmware: {detail}'**
  String otaTransferFailed(String detail);

  /// Firmware update interface: otaRequestInstall
  ///
  /// In en, this message translates to:
  /// **'Requesting restart and installation…\nYou may close this window. Do not turn off the device.'**
  String get otaRequestInstall;

  /// Firmware update interface: otaInstallRejected
  ///
  /// In en, this message translates to:
  /// **'The device did not confirm restart and installation.'**
  String get otaInstallRejected;

  /// Firmware update interface: otaInstallConfirmed
  ///
  /// In en, this message translates to:
  /// **'Restart and installation confirmed. The device will install automatically and restart. Do not turn it off.'**
  String get otaInstallConfirmed;

  /// Firmware update interface: otaDeviceChanged
  ///
  /// In en, this message translates to:
  /// **'The selected device changed. This update has stopped.'**
  String get otaDeviceChanged;

  /// Firmware update interface: otaInstallDisconnected
  ///
  /// In en, this message translates to:
  /// **'The device disconnected. Waiting for confirmation of restart and installation…'**
  String get otaInstallDisconnected;

  /// Firmware update interface: otaObserverDisconnected
  ///
  /// In en, this message translates to:
  /// **'The device disconnected. Reconnect to view its update status.'**
  String get otaObserverDisconnected;

  /// Firmware update interface: otaDisconnected
  ///
  /// In en, this message translates to:
  /// **'The device disconnected. The update has stopped.'**
  String get otaDisconnected;

  /// Firmware update interface: otaTaskChanged
  ///
  /// In en, this message translates to:
  /// **'The device update task changed. Reopen the update window.'**
  String get otaTaskChanged;

  /// Firmware update interface: otaOtherTask
  ///
  /// In en, this message translates to:
  /// **'The device is already updating. Close this window to view its current task.'**
  String get otaOtherTask;

  /// Firmware update interface: otaLatestComplete
  ///
  /// In en, this message translates to:
  /// **'You are up to date.'**
  String get otaLatestComplete;

  /// Firmware update interface: otaCheckAvailable
  ///
  /// In en, this message translates to:
  /// **'An update is available. Start the download on the device or close this window to choose it in the app.'**
  String get otaCheckAvailable;

  /// Firmware update interface: otaNoTask
  ///
  /// In en, this message translates to:
  /// **'The device has no update task in progress.'**
  String get otaNoTask;

  /// Firmware update interface: otaDeviceFailed
  ///
  /// In en, this message translates to:
  /// **'The device update failed: {detail}'**
  String otaDeviceFailed(String detail);

  /// Firmware update interface: otaDeviceCancelled
  ///
  /// In en, this message translates to:
  /// **'The device cancelled the update and kept its current firmware.'**
  String get otaDeviceCancelled;

  /// Firmware update interface: otaPrepared
  ///
  /// In en, this message translates to:
  /// **'Firmware received and verified. Select Restart and install to turn off the device screen, install the update, and restart automatically.'**
  String get otaPrepared;

  /// Firmware update interface: otaPreparedOtherApp
  ///
  /// In en, this message translates to:
  /// **'Firmware is ready. Confirm restart and installation in the app that started the update.'**
  String get otaPreparedOtherApp;

  /// Firmware update interface: otaInstalling
  ///
  /// In en, this message translates to:
  /// **'The device is installing and restarting. Do not turn it off.\nClosing this window does not stop installation.'**
  String get otaInstalling;

  /// Firmware update interface: otaDeviceChecking
  ///
  /// In en, this message translates to:
  /// **'The device is checking for firmware updates online…'**
  String get otaDeviceChecking;

  /// Firmware update interface: otaPaused
  ///
  /// In en, this message translates to:
  /// **'The device paused the download. Resume it on the device or cancel this update.'**
  String get otaPaused;

  /// Firmware update interface: otaVerifyingMain
  ///
  /// In en, this message translates to:
  /// **'The device is verifying the main firmware image and SHA-256…'**
  String get otaVerifyingMain;

  /// Firmware update interface: otaVerifyingWireless
  ///
  /// In en, this message translates to:
  /// **'The device is verifying the wireless firmware image and SHA-256…'**
  String get otaVerifyingWireless;

  /// Firmware update interface: otaPreparing
  ///
  /// In en, this message translates to:
  /// **'The device is preparing firmware for installation…'**
  String get otaPreparing;

  /// Firmware update interface: otaCancelled
  ///
  /// In en, this message translates to:
  /// **'Update cancelled. The current firmware has been kept.'**
  String get otaCancelled;

  /// Firmware update interface: otaCancelRejected
  ///
  /// In en, this message translates to:
  /// **'The device rejected cancellation of this task.'**
  String get otaCancelRejected;

  /// Firmware update interface: otaCancelUnconfirmed
  ///
  /// In en, this message translates to:
  /// **'The device did not confirm cancellation: {detail}'**
  String otaCancelUnconfirmed(String detail);

  /// Firmware update interface: otaProgress
  ///
  /// In en, this message translates to:
  /// **'{action} · {received} / {total}'**
  String otaProgress(String action, String received, String total);

  /// Firmware update interface: otaDownloadMain
  ///
  /// In en, this message translates to:
  /// **'Download main firmware'**
  String get otaDownloadMain;

  /// Firmware update interface: otaDownloadWireless
  ///
  /// In en, this message translates to:
  /// **'Download wireless firmware'**
  String get otaDownloadWireless;

  /// Firmware update interface: otaDeviceDownloadMain
  ///
  /// In en, this message translates to:
  /// **'Device downloading main firmware'**
  String get otaDeviceDownloadMain;

  /// Firmware update interface: otaDeviceDownloadWireless
  ///
  /// In en, this message translates to:
  /// **'Device downloading wireless firmware'**
  String get otaDeviceDownloadWireless;

  /// Firmware update interface: otaTransferMain
  ///
  /// In en, this message translates to:
  /// **'Transfer main firmware'**
  String get otaTransferMain;

  /// Firmware update interface: otaTransferWireless
  ///
  /// In en, this message translates to:
  /// **'Transfer wireless firmware'**
  String get otaTransferWireless;

  /// Firmware update interface: otaAwaitingProgress
  ///
  /// In en, this message translates to:
  /// **'{action} · Waiting for device progress'**
  String otaAwaitingProgress(String action);

  /// Firmware update interface: otaDownloadComplete
  ///
  /// In en, this message translates to:
  /// **'{component} downloaded. Waiting for device verification…'**
  String otaDownloadComplete(String component);

  /// No description provided for @redownloadUpdate.
  ///
  /// In en, this message translates to:
  /// **'Download again'**
  String get redownloadUpdate;

  /// No description provided for @otaIntegrityFailed.
  ///
  /// In en, this message translates to:
  /// **'{component} failed verification. Download it again to continue. Other verified components will be kept.'**
  String otaIntegrityFailed(String component);

  /// No description provided for @otaContinueInBackground.
  ///
  /// In en, this message translates to:
  /// **'Continue in background'**
  String get otaContinueInBackground;

  /// No description provided for @otaStageDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading {percent}%'**
  String otaStageDownloading(int percent);

  /// No description provided for @otaStageDownloadingIndeterminate.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get otaStageDownloadingIndeterminate;

  /// No description provided for @otaStageTransferring.
  ///
  /// In en, this message translates to:
  /// **'Transferring {percent}%'**
  String otaStageTransferring(int percent);

  /// No description provided for @otaStageTransferringIndeterminate.
  ///
  /// In en, this message translates to:
  /// **'Transferring'**
  String get otaStageTransferringIndeterminate;

  /// No description provided for @otaStageVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying'**
  String get otaStageVerifying;

  /// No description provided for @otaStageInstalling.
  ///
  /// In en, this message translates to:
  /// **'Installing'**
  String get otaStageInstalling;

  /// No description provided for @otaStageFailed.
  ///
  /// In en, this message translates to:
  /// **'Update failed'**
  String get otaStageFailed;

  /// Firmware update interface: otaTransferComplete
  ///
  /// In en, this message translates to:
  /// **'{component} transferred. Waiting for device verification…'**
  String otaTransferComplete(String component);

  /// No description provided for @aiSettingsGroup.
  ///
  /// In en, this message translates to:
  /// **'Agents'**
  String get aiSettingsGroup;

  /// No description provided for @aiProtocolLabel.
  ///
  /// In en, this message translates to:
  /// **'API protocol'**
  String get aiProtocolLabel;

  /// No description provided for @aiProtocolDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose the API protocol supported by your provider.'**
  String get aiProtocolDescription;

  /// No description provided for @aiProtocolChatCompletions.
  ///
  /// In en, this message translates to:
  /// **'OpenAI Chat Completions'**
  String get aiProtocolChatCompletions;

  /// No description provided for @aiProtocolResponses.
  ///
  /// In en, this message translates to:
  /// **'OpenAI Responses'**
  String get aiProtocolResponses;

  /// No description provided for @aiToolsRequireResponses.
  ///
  /// In en, this message translates to:
  /// **'This model and reasoning setting require OpenAI Responses for tools. Switch the service protocol to OpenAI Responses.'**
  String get aiToolsRequireResponses;

  /// No description provided for @aiProtocolGemini.
  ///
  /// In en, this message translates to:
  /// **'Google Gemini'**
  String get aiProtocolGemini;

  /// No description provided for @aiCurrentService.
  ///
  /// In en, this message translates to:
  /// **'Current service'**
  String get aiCurrentService;

  /// No description provided for @aiResetEdits.
  ///
  /// In en, this message translates to:
  /// **'Revert'**
  String get aiResetEdits;

  /// No description provided for @aiAvailableActions.
  ///
  /// In en, this message translates to:
  /// **'Available settings actions'**
  String get aiAvailableActions;

  /// No description provided for @aiPermissionTheme.
  ///
  /// In en, this message translates to:
  /// **'Switch application theme'**
  String get aiPermissionTheme;

  /// No description provided for @aiPermissionLanguage.
  ///
  /// In en, this message translates to:
  /// **'Change interface language'**
  String get aiPermissionLanguage;

  /// No description provided for @aiPermissionFont.
  ///
  /// In en, this message translates to:
  /// **'Change application font'**
  String get aiPermissionFont;

  /// No description provided for @aiPermissionSidebar.
  ///
  /// In en, this message translates to:
  /// **'Show, hide or resize the main sidebar'**
  String get aiPermissionSidebar;

  /// No description provided for @aiPermissionLayout.
  ///
  /// In en, this message translates to:
  /// **'Resize device panes and the settings sidebar'**
  String get aiPermissionLayout;

  /// No description provided for @aiAddModelService.
  ///
  /// In en, this message translates to:
  /// **'Add model service'**
  String get aiAddModelService;

  /// No description provided for @aiAddedServices.
  ///
  /// In en, this message translates to:
  /// **'Added services'**
  String get aiAddedServices;

  /// No description provided for @aiMoveServiceUp.
  ///
  /// In en, this message translates to:
  /// **'Move service up'**
  String get aiMoveServiceUp;

  /// No description provided for @aiMoveServiceDown.
  ///
  /// In en, this message translates to:
  /// **'Move service down'**
  String get aiMoveServiceDown;

  /// No description provided for @aiNoServices.
  ///
  /// In en, this message translates to:
  /// **'No model services yet. Add a service to get started.'**
  String get aiNoServices;

  /// No description provided for @aiCreateRequiresServiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Configure a model service first'**
  String get aiCreateRequiresServiceTitle;

  /// No description provided for @aiCreateRequiresServiceDescription.
  ///
  /// In en, this message translates to:
  /// **'Creating an agent requires an available model service. Add a service, enter its API key, and configure at least one model.'**
  String get aiCreateRequiresServiceDescription;

  /// No description provided for @aiGoToModelSettings.
  ///
  /// In en, this message translates to:
  /// **'Go to settings'**
  String get aiGoToModelSettings;

  /// No description provided for @aiServiceName.
  ///
  /// In en, this message translates to:
  /// **'Service name'**
  String get aiServiceName;

  /// No description provided for @aiServiceNameDescription.
  ///
  /// In en, this message translates to:
  /// **'Identifies this service in the home model selector.'**
  String get aiServiceNameDescription;

  /// No description provided for @aiEditService.
  ///
  /// In en, this message translates to:
  /// **'Edit service'**
  String get aiEditService;

  /// No description provided for @aiSaveService.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get aiSaveService;

  /// No description provided for @aiDeleteService.
  ///
  /// In en, this message translates to:
  /// **'Delete service'**
  String get aiDeleteService;

  /// No description provided for @aiDeleteServiceMessage.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}” and its local key? Existing chat messages will be kept.'**
  String aiDeleteServiceMessage(String name);

  /// No description provided for @aiModelsHint.
  ///
  /// In en, this message translates to:
  /// **'Enter one model ID per line, or separate with commas. You can enter IDs manually if fetching fails.'**
  String get aiModelsHint;

  /// No description provided for @aiFetchModels.
  ///
  /// In en, this message translates to:
  /// **'Fetch models'**
  String get aiFetchModels;

  /// No description provided for @aiSelectModel.
  ///
  /// In en, this message translates to:
  /// **'Select model'**
  String get aiSelectModel;

  /// No description provided for @aiSearchModels.
  ///
  /// In en, this message translates to:
  /// **'Search models or providers'**
  String get aiSearchModels;

  /// No description provided for @aiSearchModelsDescription.
  ///
  /// In en, this message translates to:
  /// **'Filter by model name or service name.'**
  String get aiSearchModelsDescription;

  /// No description provided for @aiForNextMessages.
  ///
  /// In en, this message translates to:
  /// **'For next messages'**
  String get aiForNextMessages;

  /// No description provided for @aiNoMatchingModels.
  ///
  /// In en, this message translates to:
  /// **'No matching models'**
  String get aiNoMatchingModels;

  /// No description provided for @aiInvalidAddress.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid HTTP or HTTPS endpoint without query parameters or credentials.'**
  String get aiInvalidAddress;

  /// No description provided for @aiNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a service name.'**
  String get aiNameRequired;

  /// No description provided for @aiModelsRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter at least one model ID, or fetch the model list.'**
  String get aiModelsRequired;

  /// No description provided for @aiKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter an API key. A new key is required when changing the service provider or host.'**
  String get aiKeyRequired;

  /// No description provided for @aiStorageError.
  ///
  /// In en, this message translates to:
  /// **'Unable to load or save service settings. Check local storage and try again.'**
  String get aiStorageError;

  /// No description provided for @aiServiceBusy.
  ///
  /// In en, this message translates to:
  /// **'Wait for the current request or resolve pending approvals before changing services.'**
  String get aiServiceBusy;

  /// No description provided for @aiInvalidResponse.
  ///
  /// In en, this message translates to:
  /// **'The service returned an invalid response. Check its endpoint.'**
  String get aiInvalidResponse;

  /// No description provided for @aiRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to connect to the model service. Check the endpoint, network and API key.'**
  String get aiRequestFailed;

  /// No description provided for @aiRequestTimeout.
  ///
  /// In en, this message translates to:
  /// **'The service timed out.'**
  String get aiRequestTimeout;

  /// No description provided for @aiCopyMessage.
  ///
  /// In en, this message translates to:
  /// **'Copy message'**
  String get aiCopyMessage;

  /// No description provided for @aiMessageCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get aiMessageCopied;

  /// No description provided for @aiTaskLinkUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This agent has been deleted or cannot be opened here.'**
  String get aiTaskLinkUnavailable;

  /// No description provided for @aiOpenLinkFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to open this link.'**
  String get aiOpenLinkFailed;

  /// No description provided for @aiCopyCode.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get aiCopyCode;

  /// No description provided for @aiEnableCodeWrap.
  ///
  /// In en, this message translates to:
  /// **'Enable word wrap'**
  String get aiEnableCodeWrap;

  /// No description provided for @aiDisableCodeWrap.
  ///
  /// In en, this message translates to:
  /// **'Disable word wrap'**
  String get aiDisableCodeWrap;

  /// No description provided for @aiPlainText.
  ///
  /// In en, this message translates to:
  /// **'Plain text'**
  String get aiPlainText;

  /// No description provided for @aiScrollToLatest.
  ///
  /// In en, this message translates to:
  /// **'Scroll to latest message'**
  String get aiScrollToLatest;

  /// No description provided for @aiResponseProcessingSpeed.
  ///
  /// In en, this message translates to:
  /// **'Processing speed: {speed}'**
  String aiResponseProcessingSpeed(Object speed);

  /// No description provided for @aiResponseReasoningEffort.
  ///
  /// In en, this message translates to:
  /// **'Reasoning effort: {effort}'**
  String aiResponseReasoningEffort(String effort);

  /// No description provided for @aiReasoningEffort.
  ///
  /// In en, this message translates to:
  /// **'Reasoning effort'**
  String get aiReasoningEffort;

  /// No description provided for @aiReasoningNone.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get aiReasoningNone;

  /// No description provided for @aiReasoningMinimal.
  ///
  /// In en, this message translates to:
  /// **'Minimal'**
  String get aiReasoningMinimal;

  /// No description provided for @aiReasoningLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get aiReasoningLow;

  /// No description provided for @aiReasoningMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get aiReasoningMedium;

  /// No description provided for @aiReasoningHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get aiReasoningHigh;

  /// No description provided for @aiReasoningXhigh.
  ///
  /// In en, this message translates to:
  /// **'Extra high'**
  String get aiReasoningXhigh;

  /// No description provided for @aiReasoningMax.
  ///
  /// In en, this message translates to:
  /// **'Maximum'**
  String get aiReasoningMax;

  /// No description provided for @aiReasoningUltra.
  ///
  /// In en, this message translates to:
  /// **'Ultra'**
  String get aiReasoningUltra;

  /// No description provided for @aiPermissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get aiPermissions;

  /// No description provided for @aiPermissionRequest.
  ///
  /// In en, this message translates to:
  /// **'Manual approval'**
  String get aiPermissionRequest;

  /// No description provided for @aiPermissionAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic approval'**
  String get aiPermissionAutomatic;

  /// No description provided for @aiPermissionAutomaticSummary.
  ///
  /// In en, this message translates to:
  /// **'Model reviews tool actions.'**
  String get aiPermissionAutomaticSummary;

  /// No description provided for @aiPermissionApprovalModel.
  ///
  /// In en, this message translates to:
  /// **'Automatic approval model'**
  String get aiPermissionApprovalModel;

  /// Identifies the model used to automatically review a tool action.
  ///
  /// In en, this message translates to:
  /// **'Automatic approval model: {model}'**
  String aiPermissionApprovalModelUsed(String model);

  /// Identifies the automatic approval model that was configured but not called.
  ///
  /// In en, this message translates to:
  /// **'Automatic approval model: {model} (not called)'**
  String aiPermissionApprovalModelNotUsed(String model);

  /// No description provided for @aiPermissionApprovalModelHelp.
  ///
  /// In en, this message translates to:
  /// **'Defaults to the current chat model. The reviewer uses the user’s request and the proposed operation to decide whether to allow tool actions, including commands. Actions blocked by app rules or not approved by the model do not run and do not prompt for manual approval.'**
  String get aiPermissionApprovalModelHelp;

  /// No description provided for @aiAuxiliaryModelUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable: {model}'**
  String aiAuxiliaryModelUnavailable(String model);

  /// No description provided for @aiPermissionCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom approval'**
  String get aiPermissionCustom;

  /// No description provided for @aiPermissionRequestSummary.
  ///
  /// In en, this message translates to:
  /// **'Confirm each restricted action.'**
  String get aiPermissionRequestSummary;

  /// No description provided for @aiPermissionCustomSummary.
  ///
  /// In en, this message translates to:
  /// **'Follow your approval rules.'**
  String get aiPermissionCustomSummary;

  /// No description provided for @aiPermissionRequestHelp.
  ///
  /// In en, this message translates to:
  /// **'App settings and public HTTPS pages can be accessed directly. Local file operations require approval unless granted in Custom approval. Each approval applies only to the displayed operation.'**
  String get aiPermissionRequestHelp;

  /// No description provided for @aiPermissionNetwork.
  ///
  /// In en, this message translates to:
  /// **'Allow network access'**
  String get aiPermissionNetwork;

  /// No description provided for @aiPermissionNetworkHelp.
  ///
  /// In en, this message translates to:
  /// **'Allow web access. Ask for approval when disabled.'**
  String get aiPermissionNetworkHelp;

  /// No description provided for @aiPermissionFiles.
  ///
  /// In en, this message translates to:
  /// **'Default access for newly added folders'**
  String get aiPermissionFiles;

  /// No description provided for @aiPermissionFolderAccess.
  ///
  /// In en, this message translates to:
  /// **'Folder permissions'**
  String get aiPermissionFolderAccess;

  /// No description provided for @aiPermissionNone.
  ///
  /// In en, this message translates to:
  /// **'Require approval every time'**
  String get aiPermissionNone;

  /// No description provided for @aiPermissionReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Allow reading only'**
  String get aiPermissionReadOnly;

  /// No description provided for @aiPermissionReadWrite.
  ///
  /// In en, this message translates to:
  /// **'Allow reading and editing'**
  String get aiPermissionReadWrite;

  /// No description provided for @aiPermissionFoldersHelp.
  ///
  /// In en, this message translates to:
  /// **'Access is limited to authorized folders and their subfolders. Operations outside this scope still require approval.'**
  String get aiPermissionFoldersHelp;

  /// No description provided for @aiPermissionFolders.
  ///
  /// In en, this message translates to:
  /// **'Authorized folders'**
  String get aiPermissionFolders;

  /// No description provided for @aiPermissionNoFolders.
  ///
  /// In en, this message translates to:
  /// **'No folders added. Every file operation requires approval.'**
  String get aiPermissionNoFolders;

  /// No description provided for @aiPermissionAddFolder.
  ///
  /// In en, this message translates to:
  /// **'Add folder'**
  String get aiPermissionAddFolder;

  /// No description provided for @aiPermissionRemoveFolder.
  ///
  /// In en, this message translates to:
  /// **'Remove authorization'**
  String get aiPermissionRemoveFolder;

  /// No description provided for @aiPermissionSessionHelp.
  ///
  /// In en, this message translates to:
  /// **'The approval mode and custom rules are saved for this agent and reset when the conversation is cleared. File contents and command output may be sent to the configured model service. Local commands are not sandboxed and can access files, networks and devices.'**
  String get aiPermissionSessionHelp;

  /// No description provided for @aiAwaitingApproval.
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval'**
  String get aiAwaitingApproval;

  /// No description provided for @aiManualApprovalGranted.
  ///
  /// In en, this message translates to:
  /// **'Manually approved'**
  String get aiManualApprovalGranted;

  /// No description provided for @aiManualApprovalDenied.
  ///
  /// In en, this message translates to:
  /// **'Manually denied'**
  String get aiManualApprovalDenied;

  /// No description provided for @aiManualApprovalCancelled.
  ///
  /// In en, this message translates to:
  /// **'Manual approval cancelled'**
  String get aiManualApprovalCancelled;

  /// No description provided for @aiManualApprovalTimedOut.
  ///
  /// In en, this message translates to:
  /// **'Manual approval timed out'**
  String get aiManualApprovalTimedOut;

  /// No description provided for @aiCustomApprovalGranted.
  ///
  /// In en, this message translates to:
  /// **'Allowed by custom rules'**
  String get aiCustomApprovalGranted;

  /// No description provided for @aiCustomApprovalNotGranted.
  ///
  /// In en, this message translates to:
  /// **'Not allowed directly by custom rules'**
  String get aiCustomApprovalNotGranted;

  /// No description provided for @aiPermissionReviewing.
  ///
  /// In en, this message translates to:
  /// **'Checking for automatic approval'**
  String get aiPermissionReviewing;

  /// No description provided for @aiPermissionReviewApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved automatically'**
  String get aiPermissionReviewApproved;

  /// No description provided for @aiPermissionReviewDenied.
  ///
  /// In en, this message translates to:
  /// **'Denied by the automatic approval model'**
  String get aiPermissionReviewDenied;

  /// No description provided for @aiPermissionReviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Automatic approval failed'**
  String get aiPermissionReviewFailed;

  /// No description provided for @aiPermissionReviewSkipped.
  ///
  /// In en, this message translates to:
  /// **'Not eligible for automatic approval'**
  String get aiPermissionReviewSkipped;

  /// No description provided for @aiPermissionReviewCancelled.
  ///
  /// In en, this message translates to:
  /// **'Automatic approval cancelled'**
  String get aiPermissionReviewCancelled;

  /// No description provided for @aiToolDeviceState.
  ///
  /// In en, this message translates to:
  /// **'Get device status'**
  String get aiToolDeviceState;

  /// No description provided for @aiToolDevicePage.
  ///
  /// In en, this message translates to:
  /// **'Open device page'**
  String get aiToolDevicePage;

  /// No description provided for @aiToolDeviceScreen.
  ///
  /// In en, this message translates to:
  /// **'Adjust device screen'**
  String get aiToolDeviceScreen;

  /// No description provided for @aiToolDeviceAudio.
  ///
  /// In en, this message translates to:
  /// **'Adjust device audio'**
  String get aiToolDeviceAudio;

  /// No description provided for @aiToolDeviceHaptic.
  ///
  /// In en, this message translates to:
  /// **'Adjust device vibration'**
  String get aiToolDeviceHaptic;

  /// No description provided for @aiToolDeviceCamera.
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get aiToolDeviceCamera;

  /// No description provided for @aiToolVoiceListening.
  ///
  /// In en, this message translates to:
  /// **'Change voice listening mode'**
  String get aiToolVoiceListening;

  /// No description provided for @aiToolAgentModels.
  ///
  /// In en, this message translates to:
  /// **'List available models'**
  String get aiToolAgentModels;

  /// No description provided for @aiToolTime.
  ///
  /// In en, this message translates to:
  /// **'Read current time'**
  String get aiToolTime;

  /// No description provided for @aiToolWeb.
  ///
  /// In en, this message translates to:
  /// **'Access webpage'**
  String get aiToolWeb;

  /// No description provided for @aiToolWebSearch.
  ///
  /// In en, this message translates to:
  /// **'Search web'**
  String get aiToolWebSearch;

  /// No description provided for @aiToolList.
  ///
  /// In en, this message translates to:
  /// **'List directory'**
  String get aiToolList;

  /// No description provided for @aiToolRead.
  ///
  /// In en, this message translates to:
  /// **'Read file'**
  String get aiToolRead;

  /// No description provided for @aiToolWrite.
  ///
  /// In en, this message translates to:
  /// **'Write file'**
  String get aiToolWrite;

  /// No description provided for @aiWritePreview.
  ///
  /// In en, this message translates to:
  /// **'Review the file content before approving'**
  String get aiWritePreview;

  /// No description provided for @aiBefore.
  ///
  /// In en, this message translates to:
  /// **'Before'**
  String get aiBefore;

  /// No description provided for @aiAfter.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get aiAfter;

  /// No description provided for @aiPermissionResolvedPath.
  ///
  /// In en, this message translates to:
  /// **'Actual target'**
  String get aiPermissionResolvedPath;

  /// No description provided for @aiPermissionFolderFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to open the folder picker. Please try again.'**
  String get aiPermissionFolderFailed;

  /// No description provided for @aiPermissionCommandNoApproval.
  ///
  /// In en, this message translates to:
  /// **'Command approval bypass'**
  String get aiPermissionCommandNoApproval;

  /// No description provided for @aiPermissionCommandNoApprovalHelp.
  ///
  /// In en, this message translates to:
  /// **'Run commands without requesting approval.'**
  String get aiPermissionCommandNoApprovalHelp;

  /// No description provided for @aiPermissionFullFilesWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow access to all files?'**
  String get aiPermissionFullFilesWarningTitle;

  /// No description provided for @aiPermissionAllowAllWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow all permissions?'**
  String get aiPermissionAllowAllWarningTitle;

  /// No description provided for @aiPermissionAllowAllWarningDescription.
  ///
  /// In en, this message translates to:
  /// **'The AI will be allowed to run non-high-risk commands, access local files, and use the web without asking each time. This can expose sensitive information or change files on your computer. High-risk operations will still be blocked.'**
  String get aiPermissionAllowAllWarningDescription;

  /// No description provided for @aiPermissionFullFilesWarningDescription.
  ///
  /// In en, this message translates to:
  /// **'Within system permissions, this allows reading, creating, modifying or deleting any local file, without folder restrictions.\n\nThis may cause loss of important files or disclosure of sensitive information.'**
  String get aiPermissionFullFilesWarningDescription;

  /// No description provided for @aiPermissionCommandNoApprovalWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Run commands without approval?'**
  String get aiPermissionCommandNoApprovalWarningTitle;

  /// No description provided for @aiPermissionCommandNoApprovalWarningDescription.
  ///
  /// In en, this message translates to:
  /// **'Complex scripts and commands flagged as risky will run without approval. Explicitly forbidden commands remain blocked.\n\nCommands and their child processes may modify or delete files, access the network and change system settings, causing data loss or disclosure.'**
  String get aiPermissionCommandNoApprovalWarningDescription;

  /// No description provided for @aiPermissionWarningFooter.
  ///
  /// In en, this message translates to:
  /// **'Enable this only for agents you trust. You can turn it off at any time.'**
  String get aiPermissionWarningFooter;

  /// No description provided for @aiPermissionWarningConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm and enable'**
  String get aiPermissionWarningConfirm;

  /// No description provided for @aiShowApiKey.
  ///
  /// In en, this message translates to:
  /// **'Show API key'**
  String get aiShowApiKey;

  /// No description provided for @aiHideApiKey.
  ///
  /// In en, this message translates to:
  /// **'Hide API key'**
  String get aiHideApiKey;

  /// No description provided for @aiQuestionTitle.
  ///
  /// In en, this message translates to:
  /// **'Input needed'**
  String get aiQuestionTitle;

  /// No description provided for @aiAwaitingUserInput.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your answer'**
  String get aiAwaitingUserInput;

  /// No description provided for @aiAskUser.
  ///
  /// In en, this message translates to:
  /// **'Ask a question'**
  String get aiAskUser;

  /// No description provided for @aiQuestionAnswered.
  ///
  /// In en, this message translates to:
  /// **'Answers received'**
  String get aiQuestionAnswered;

  /// No description provided for @aiQuestionCancelled.
  ///
  /// In en, this message translates to:
  /// **'Question cancelled'**
  String get aiQuestionCancelled;

  /// No description provided for @aiQuestionAnswerDetails.
  ///
  /// In en, this message translates to:
  /// **'Questions and answers'**
  String get aiQuestionAnswerDetails;

  /// No description provided for @aiQuestionAnswerLabel.
  ///
  /// In en, this message translates to:
  /// **'Answer'**
  String get aiQuestionAnswerLabel;

  /// No description provided for @aiQuestionNote.
  ///
  /// In en, this message translates to:
  /// **'Add details or enter your own answer'**
  String get aiQuestionNote;

  /// No description provided for @aiQuestionSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit answers'**
  String get aiQuestionSubmit;

  /// No description provided for @aiQuestionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get aiQuestionCancel;

  /// No description provided for @aiQuestionChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose an option or enter an answer.'**
  String get aiQuestionChoose;

  /// No description provided for @aiPermissionExecution.
  ///
  /// In en, this message translates to:
  /// **'Allow running local commands'**
  String get aiPermissionExecution;

  /// No description provided for @aiPermissionExecutionHelp.
  ///
  /// In en, this message translates to:
  /// **'Allow commands and programs to run on this computer.'**
  String get aiPermissionExecutionHelp;

  /// No description provided for @aiPermissionFullFiles.
  ///
  /// In en, this message translates to:
  /// **'Allow access to all files'**
  String get aiPermissionFullFiles;

  /// No description provided for @aiPermissionAllowAll.
  ///
  /// In en, this message translates to:
  /// **'Allow all permissions'**
  String get aiPermissionAllowAll;

  /// No description provided for @aiPermissionAllowAllHelp.
  ///
  /// In en, this message translates to:
  /// **'Automatically allow all AI actions except high-risk operations; high-risk operations will still be blocked.'**
  String get aiPermissionAllowAllHelp;

  /// No description provided for @aiPermissionFullFilesHelp.
  ///
  /// In en, this message translates to:
  /// **'Allow access to local files without folder grants, within system permissions.'**
  String get aiPermissionFullFilesHelp;

  /// No description provided for @aiCommandNoticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Risk notice'**
  String get aiCommandNoticeTitle;

  /// No description provided for @aiCommandApprovalNotice.
  ///
  /// In en, this message translates to:
  /// **'Commands are not sandboxed. Approval covers only this command and its child processes.'**
  String get aiCommandApprovalNotice;

  /// No description provided for @aiCommandReason.
  ///
  /// In en, this message translates to:
  /// **'Purpose'**
  String get aiCommandReason;

  /// No description provided for @aiCommandArguments.
  ///
  /// In en, this message translates to:
  /// **'Arguments'**
  String get aiCommandArguments;

  /// No description provided for @aiCommandDirectory.
  ///
  /// In en, this message translates to:
  /// **'Working directory'**
  String get aiCommandDirectory;

  /// No description provided for @aiToolCommand.
  ///
  /// In en, this message translates to:
  /// **'Run local command'**
  String get aiToolCommand;

  /// No description provided for @aiToolProcessRead.
  ///
  /// In en, this message translates to:
  /// **'Read process output'**
  String get aiToolProcessRead;

  /// No description provided for @aiToolProcessInput.
  ///
  /// In en, this message translates to:
  /// **'Send process input'**
  String get aiToolProcessInput;

  /// No description provided for @aiToolProcessStop.
  ///
  /// In en, this message translates to:
  /// **'Stop process'**
  String get aiToolProcessStop;

  /// No description provided for @aiToolEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Inspect execution environment'**
  String get aiToolEnvironment;

  /// No description provided for @aiCommandSafetyTitle.
  ///
  /// In en, this message translates to:
  /// **'Command needs confirmation'**
  String get aiCommandSafetyTitle;

  /// No description provided for @aiCommandRiskForceDelete.
  ///
  /// In en, this message translates to:
  /// **'This command includes forced or recursive deletion and may permanently delete files.'**
  String get aiCommandRiskForceDelete;

  /// No description provided for @aiCommandRiskDiscardChanges.
  ///
  /// In en, this message translates to:
  /// **'This command may discard local file changes.'**
  String get aiCommandRiskDiscardChanges;

  /// No description provided for @aiCommandRiskDiskWrite.
  ///
  /// In en, this message translates to:
  /// **'This command may modify disks or partitions and cause data loss.'**
  String get aiCommandRiskDiskWrite;

  /// No description provided for @aiCommandRiskOpaqueScript.
  ///
  /// In en, this message translates to:
  /// **'Contains a script or dynamic expressions whose behavior cannot be fully predicted.'**
  String get aiCommandRiskOpaqueScript;

  /// No description provided for @aiCommandRiskWindowsLaunch.
  ///
  /// In en, this message translates to:
  /// **'This command opens a web address through a Windows application or shell handler.'**
  String get aiCommandRiskWindowsLaunch;

  /// No description provided for @aiCommandRiskProtectedMetadata.
  ///
  /// In en, this message translates to:
  /// **'This command references protected application or repository metadata.'**
  String get aiCommandRiskProtectedMetadata;

  /// No description provided for @aiCommandRulePrompt.
  ///
  /// In en, this message translates to:
  /// **'A command rule requires approval for this call.'**
  String get aiCommandRulePrompt;

  /// No description provided for @aiCommandMatchedRules.
  ///
  /// In en, this message translates to:
  /// **'Matched rules'**
  String get aiCommandMatchedRules;

  /// No description provided for @aiCommandPolicyForbidden.
  ///
  /// In en, this message translates to:
  /// **'The command policy blocked execution.'**
  String get aiCommandPolicyForbidden;

  /// No description provided for @aiCommandPolicyAutomaticDiskWrite.
  ///
  /// In en, this message translates to:
  /// **'This command involves disk or partition operations and is blocked in automatic approval mode.'**
  String get aiCommandPolicyAutomaticDiskWrite;

  /// No description provided for @aiCommandPolicyInvalidRules.
  ///
  /// In en, this message translates to:
  /// **'Command rules could not be read or validated. The command was not executed. Check command-rules.json.'**
  String get aiCommandPolicyInvalidRules;

  /// No description provided for @aiCommandPolicyApprovalRequired.
  ///
  /// In en, this message translates to:
  /// **'This command requires approval and was not executed.'**
  String get aiCommandPolicyApprovalRequired;

  /// No description provided for @aiCommandPolicyChanged.
  ///
  /// In en, this message translates to:
  /// **'Command rules changed while this call was pending. The command was not executed; submit it again for review.'**
  String get aiCommandPolicyChanged;

  /// No description provided for @aiCommandStarted.
  ///
  /// In en, this message translates to:
  /// **'Process started · {target}'**
  String aiCommandStarted(String target);

  /// No description provided for @aiCommandFinished.
  ///
  /// In en, this message translates to:
  /// **'Command completed · {target}'**
  String aiCommandFinished(String target);

  /// No description provided for @aiCommandFailed.
  ///
  /// In en, this message translates to:
  /// **'Command failed · {target}'**
  String aiCommandFailed(String target);

  /// No description provided for @aiCommandTimedOut.
  ///
  /// In en, this message translates to:
  /// **'Command timed out · {target}'**
  String aiCommandTimedOut(String target);

  /// No description provided for @aiProcessStoppedLabel.
  ///
  /// In en, this message translates to:
  /// **'Process stopped · {target}'**
  String aiProcessStoppedLabel(String target);

  /// No description provided for @aiProcessOutputRead.
  ///
  /// In en, this message translates to:
  /// **'Read process output · {target}'**
  String aiProcessOutputRead(String target);

  /// No description provided for @aiProcessRunningSummary.
  ///
  /// In en, this message translates to:
  /// **'The process is still running.'**
  String get aiProcessRunningSummary;

  /// No description provided for @aiProcessExitedSummary.
  ///
  /// In en, this message translates to:
  /// **'The process exited with code {code}.'**
  String aiProcessExitedSummary(int code);

  /// No description provided for @aiProcessTimedOutSummary.
  ///
  /// In en, this message translates to:
  /// **'Execution timed out. Process termination was requested.'**
  String get aiProcessTimedOutSummary;

  /// No description provided for @aiProcessStoppedSummary.
  ///
  /// In en, this message translates to:
  /// **'The process has stopped.'**
  String get aiProcessStoppedSummary;

  /// No description provided for @aiProcessStoppingSummary.
  ///
  /// In en, this message translates to:
  /// **'Stop requested. Waiting for the process to exit.'**
  String get aiProcessStoppingSummary;

  /// No description provided for @aiProcessInputSentSummary.
  ///
  /// In en, this message translates to:
  /// **'Input was sent to the process.'**
  String get aiProcessInputSentSummary;

  /// No description provided for @aiCommandStopping.
  ///
  /// In en, this message translates to:
  /// **'Stopping process · {target}'**
  String aiCommandStopping(String target);

  /// No description provided for @aiCommandFull.
  ///
  /// In en, this message translates to:
  /// **'Full command'**
  String get aiCommandFull;

  /// No description provided for @aiServiceConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Model service configuration'**
  String get aiServiceConfiguration;

  /// No description provided for @aiServiceConfigurationHelp.
  ///
  /// In en, this message translates to:
  /// **'Back up services and models separately. Exported files contain plaintext API keys; keep them secure.'**
  String get aiServiceConfigurationHelp;

  /// No description provided for @aiServiceConfigurationFileType.
  ///
  /// In en, this message translates to:
  /// **'LilygoBox model service configuration (.json.zst)'**
  String get aiServiceConfigurationFileType;

  /// No description provided for @aiServiceConfigurationImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import model service configuration?'**
  String get aiServiceConfigurationImportTitle;

  /// No description provided for @aiServiceConfigurationImportHelp.
  ///
  /// In en, this message translates to:
  /// **'Matching service IDs and their keys will be updated. New services will be added; other existing services will be kept.'**
  String get aiServiceConfigurationImportHelp;

  /// No description provided for @aiServiceConfigurationInvalid.
  ///
  /// In en, this message translates to:
  /// **'This file is invalid or is not a supported model service configuration.'**
  String get aiServiceConfigurationInvalid;

  /// No description provided for @aiAddedServicesHelp.
  ///
  /// In en, this message translates to:
  /// **'Add, edit or delete model services.'**
  String get aiAddedServicesHelp;

  /// No description provided for @aiWorkspaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Agents'**
  String get aiWorkspaceTitle;

  /// No description provided for @aiWorkspaceDescription.
  ///
  /// In en, this message translates to:
  /// **'Create independent agents, follow their progress, or continue a conversation.'**
  String get aiWorkspaceDescription;

  /// No description provided for @aiWorkspaceCreate.
  ///
  /// In en, this message translates to:
  /// **'New agent'**
  String get aiWorkspaceCreate;

  /// No description provided for @aiWorkspaceEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No child agents yet'**
  String get aiWorkspaceEmptyTitle;

  /// No description provided for @aiWorkspaceEmptyDescription.
  ///
  /// In en, this message translates to:
  /// **'Create an agent here or ask the main agent to create a child.'**
  String get aiWorkspaceEmptyDescription;

  /// No description provided for @aiWorkspaceTaskTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent name'**
  String get aiWorkspaceTaskTitle;

  /// No description provided for @aiWorkspaceTaskPrompt.
  ///
  /// In en, this message translates to:
  /// **'Work instructions'**
  String get aiWorkspaceTaskPrompt;

  /// No description provided for @aiWorkspaceCreateDescription.
  ///
  /// In en, this message translates to:
  /// **'Work independently using the current service and model.'**
  String get aiWorkspaceCreateDescription;

  /// No description provided for @aiWorkspaceRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get aiWorkspaceRunning;

  /// No description provided for @aiWorkspaceCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get aiWorkspaceCompleted;

  /// No description provided for @aiWorkspaceNeedsApproval.
  ///
  /// In en, this message translates to:
  /// **'Awaiting approval'**
  String get aiWorkspaceNeedsApproval;

  /// No description provided for @aiWorkspaceNeedsAnswer.
  ///
  /// In en, this message translates to:
  /// **'Awaiting answer'**
  String get aiWorkspaceNeedsAnswer;

  /// No description provided for @aiWorkspaceFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get aiWorkspaceFailed;

  /// No description provided for @aiWorkspaceStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get aiWorkspaceStopped;

  /// No description provided for @aiWorkspaceIdle.
  ///
  /// In en, this message translates to:
  /// **'Not started'**
  String get aiWorkspaceIdle;

  /// No description provided for @aiWorkspaceOpenMain.
  ///
  /// In en, this message translates to:
  /// **'Back to main agent'**
  String get aiWorkspaceOpenMain;

  /// No description provided for @aiWorkspaceStop.
  ///
  /// In en, this message translates to:
  /// **'Stop agent'**
  String get aiWorkspaceStop;

  /// No description provided for @aiWorkspaceTaskRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the work instructions.'**
  String get aiWorkspaceTaskRequired;

  /// No description provided for @aiWorkspaceSpawnAction.
  ///
  /// In en, this message translates to:
  /// **'Create child agent'**
  String get aiWorkspaceSpawnAction;

  /// No description provided for @aiWorkspaceConfigureAction.
  ///
  /// In en, this message translates to:
  /// **'Configure child agent model'**
  String get aiWorkspaceConfigureAction;

  /// No description provided for @aiAgentDetailResume.
  ///
  /// In en, this message translates to:
  /// **'Resume agent'**
  String get aiAgentDetailResume;

  /// No description provided for @aiAgentDetailHistory.
  ///
  /// In en, this message translates to:
  /// **'Read agent history'**
  String get aiAgentDetailHistory;

  /// No description provided for @aiAgentListed.
  ///
  /// In en, this message translates to:
  /// **'Viewed child agents'**
  String get aiAgentListed;

  /// No description provided for @aiAgentWaited.
  ///
  /// In en, this message translates to:
  /// **'Finished waiting for child agents'**
  String get aiAgentWaited;

  /// No description provided for @aiAgentCreated.
  ///
  /// In en, this message translates to:
  /// **'Created child agent'**
  String get aiAgentCreated;

  /// No description provided for @aiAgentResumed.
  ///
  /// In en, this message translates to:
  /// **'Resumed agent'**
  String get aiAgentResumed;

  /// No description provided for @aiAgentHistoryRead.
  ///
  /// In en, this message translates to:
  /// **'Read agent history'**
  String get aiAgentHistoryRead;

  /// No description provided for @aiAgentConfigured.
  ///
  /// In en, this message translates to:
  /// **'Finished agent configuration'**
  String get aiAgentConfigured;

  /// No description provided for @aiAgentRenameDone.
  ///
  /// In en, this message translates to:
  /// **'Finished rename request'**
  String get aiAgentRenameDone;

  /// No description provided for @aiAgentStopRequested.
  ///
  /// In en, this message translates to:
  /// **'Requested agent stop'**
  String get aiAgentStopRequested;

  /// No description provided for @aiAgentDeleteDone.
  ///
  /// In en, this message translates to:
  /// **'Finished agent deletion request'**
  String get aiAgentDeleteDone;

  /// No description provided for @aiAgentConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected agents'**
  String get aiAgentConnected;

  /// No description provided for @aiAgentDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected agents'**
  String get aiAgentDisconnected;

  /// No description provided for @aiAgentReparented.
  ///
  /// In en, this message translates to:
  /// **'Updated parent agent'**
  String get aiAgentReparented;

  /// No description provided for @aiAgentArranged.
  ///
  /// In en, this message translates to:
  /// **'Arranged workflow'**
  String get aiAgentArranged;

  /// No description provided for @aiAgentTopologyRead.
  ///
  /// In en, this message translates to:
  /// **'Read agent topology'**
  String get aiAgentTopologyRead;

  /// No description provided for @aiAgentModelsListed.
  ///
  /// In en, this message translates to:
  /// **'Viewed available models'**
  String get aiAgentModelsListed;

  /// No description provided for @aiAgentTransferred.
  ///
  /// In en, this message translates to:
  /// **'Transferred leadership'**
  String get aiAgentTransferred;

  /// No description provided for @aiAgentTransferUndone.
  ///
  /// In en, this message translates to:
  /// **'Reversed leadership transfer'**
  String get aiAgentTransferUndone;

  /// No description provided for @aiAgentNamed.
  ///
  /// In en, this message translates to:
  /// **'Completed initial automatic naming'**
  String get aiAgentNamed;

  /// No description provided for @aiAgentSent.
  ///
  /// In en, this message translates to:
  /// **'Sent agent message'**
  String get aiAgentSent;

  /// No description provided for @aiAgentSendMain.
  ///
  /// In en, this message translates to:
  /// **'Sent message to main agent'**
  String get aiAgentSendMain;

  /// No description provided for @aiAgentSendChild.
  ///
  /// In en, this message translates to:
  /// **'Sent message to child agent'**
  String get aiAgentSendChild;

  /// No description provided for @aiAgentReceivedMain.
  ///
  /// In en, this message translates to:
  /// **'Message from main agent'**
  String get aiAgentReceivedMain;

  /// No description provided for @aiAgentReceivedChild.
  ///
  /// In en, this message translates to:
  /// **'Message from child agent'**
  String get aiAgentReceivedChild;

  /// No description provided for @aiAgentReceivedOther.
  ///
  /// In en, this message translates to:
  /// **'Message from agent'**
  String get aiAgentReceivedOther;

  /// No description provided for @aiAgentDetailDelivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get aiAgentDetailDelivered;

  /// No description provided for @aiAgentDetailQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get aiAgentDetailQueued;

  /// No description provided for @aiAgentDetailDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate, not delivered again'**
  String get aiAgentDetailDuplicate;

  /// No description provided for @aiAgentDetailFailed.
  ///
  /// In en, this message translates to:
  /// **'Delivery failed'**
  String get aiAgentDetailFailed;

  /// No description provided for @aiAgentDetailWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get aiAgentDetailWaiting;

  /// No description provided for @aiAgentDetailDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get aiAgentDetailDeleted;

  /// No description provided for @aiAgentDetailUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get aiAgentDetailUnavailable;

  /// No description provided for @aiAgentDetailUnchanged.
  ///
  /// In en, this message translates to:
  /// **'Configuration not applied'**
  String get aiAgentDetailUnchanged;

  /// No description provided for @aiAgentDetailApplied.
  ///
  /// In en, this message translates to:
  /// **'Configuration applied'**
  String get aiAgentDetailApplied;

  /// No description provided for @aiAgentDetailConflict.
  ///
  /// In en, this message translates to:
  /// **'Name changed, not renamed'**
  String get aiAgentDetailConflict;

  /// No description provided for @aiAgentDetailCursor.
  ///
  /// In en, this message translates to:
  /// **'Starting message index / character offset'**
  String get aiAgentDetailCursor;

  /// No description provided for @aiWorkspaceSendAction.
  ///
  /// In en, this message translates to:
  /// **'Send agent message'**
  String get aiWorkspaceSendAction;

  /// No description provided for @aiWorkspaceConnectAction.
  ///
  /// In en, this message translates to:
  /// **'Connect agents'**
  String get aiWorkspaceConnectAction;

  /// No description provided for @aiWorkspaceDisconnectAction.
  ///
  /// In en, this message translates to:
  /// **'Disconnect agents'**
  String get aiWorkspaceDisconnectAction;

  /// No description provided for @aiModelDiscoveryLoading.
  ///
  /// In en, this message translates to:
  /// **'Reading model list…'**
  String get aiModelDiscoveryLoading;

  /// No description provided for @aiModelDiscoveryCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel reading'**
  String get aiModelDiscoveryCancel;

  /// No description provided for @aiModelDiscoveryEmpty.
  ///
  /// In en, this message translates to:
  /// **'The service returned no available models.'**
  String get aiModelDiscoveryEmpty;

  /// No description provided for @aiModelDiscoveryUnchanged.
  ///
  /// In en, this message translates to:
  /// **'No new models. Your existing list is unchanged.'**
  String get aiModelDiscoveryUnchanged;

  /// No description provided for @aiModelDiscoveryNewModels.
  ///
  /// In en, this message translates to:
  /// **'Select new models to add'**
  String get aiModelDiscoveryNewModels;

  /// No description provided for @aiModelDiscoveryAdd.
  ///
  /// In en, this message translates to:
  /// **'Add selected models'**
  String get aiModelDiscoveryAdd;

  /// No description provided for @aiModelDiscoveryUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update model information'**
  String get aiModelDiscoveryUpdate;

  /// No description provided for @aiModelDiscoverySummary.
  ///
  /// In en, this message translates to:
  /// **'Found {total} models: {added} new, {existing} already listed.'**
  String aiModelDiscoverySummary(int total, int added, int existing);

  /// No description provided for @aiWorkspaceWaitAction.
  ///
  /// In en, this message translates to:
  /// **'Wait for child agents'**
  String get aiWorkspaceWaitAction;

  /// No description provided for @aiWorkspaceListAction.
  ///
  /// In en, this message translates to:
  /// **'List child agents'**
  String get aiWorkspaceListAction;

  /// No description provided for @aiWorkspaceStopAction.
  ///
  /// In en, this message translates to:
  /// **'Stop agent'**
  String get aiWorkspaceStopAction;

  /// No description provided for @aiTopologyTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent workflow'**
  String get aiTopologyTitle;

  /// No description provided for @aiTopologyLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading agents…'**
  String get aiTopologyLoading;

  /// No description provided for @aiTopologyRestoring.
  ///
  /// In en, this message translates to:
  /// **'Restoring agents…'**
  String get aiTopologyRestoring;

  /// No description provided for @agentStorageTransferChecksumming.
  ///
  /// In en, this message translates to:
  /// **'Checking data integrity'**
  String get agentStorageTransferChecksumming;

  /// No description provided for @aiTopologyRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the saved agents.'**
  String get aiTopologyRestoreFailed;

  /// No description provided for @aiTopologyDescription.
  ///
  /// In en, this message translates to:
  /// **'Connect agents at every level and collaborate.'**
  String get aiTopologyDescription;

  /// No description provided for @aiTopologyCreatePrimary.
  ///
  /// In en, this message translates to:
  /// **'Create main agent'**
  String get aiTopologyCreatePrimary;

  /// No description provided for @aiTopologyCreateChild.
  ///
  /// In en, this message translates to:
  /// **'Add child agent'**
  String get aiTopologyCreateChild;

  /// No description provided for @aiTopologyPrimary.
  ///
  /// In en, this message translates to:
  /// **'Main agent'**
  String get aiTopologyPrimary;

  /// No description provided for @aiTopologyPermanent.
  ///
  /// In en, this message translates to:
  /// **'Child agent'**
  String get aiTopologyPermanent;

  /// No description provided for @aiTopologyClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get aiTopologyClosed;

  /// No description provided for @aiTopologyRunInterrupted.
  ///
  /// In en, this message translates to:
  /// **'Run interrupted'**
  String get aiTopologyRunInterrupted;

  /// No description provided for @aiTopologyOpen.
  ///
  /// In en, this message translates to:
  /// **'Open conversation'**
  String get aiTopologyOpen;

  /// No description provided for @aiRoleplayFileType.
  ///
  /// In en, this message translates to:
  /// **'Character card files (PNG, JSON, .tar.zst)'**
  String get aiRoleplayFileType;

  /// No description provided for @aiRoleplayCard.
  ///
  /// In en, this message translates to:
  /// **'Character card'**
  String get aiRoleplayCard;

  /// No description provided for @aiRoleplayCardSettings.
  ///
  /// In en, this message translates to:
  /// **'Character card settings'**
  String get aiRoleplayCardSettings;

  /// No description provided for @aiRoleplaySaveSettings.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get aiRoleplaySaveSettings;

  /// No description provided for @aiRoleplayImport.
  ///
  /// In en, this message translates to:
  /// **'Import character card'**
  String get aiRoleplayImport;

  /// No description provided for @aiSearchRoleplayCards.
  ///
  /// In en, this message translates to:
  /// **'Search character names or creators'**
  String get aiSearchRoleplayCards;

  /// No description provided for @aiNoRoleplayCards.
  ///
  /// In en, this message translates to:
  /// **'No character cards yet'**
  String get aiNoRoleplayCards;

  /// No description provided for @aiNoMatchingRoleplayCards.
  ///
  /// In en, this message translates to:
  /// **'No matching character cards'**
  String get aiNoMatchingRoleplayCards;

  /// No description provided for @aiRoleplayAuthor.
  ///
  /// In en, this message translates to:
  /// **'Author: {value}'**
  String aiRoleplayAuthor(String value);

  /// No description provided for @aiRoleplayCardVersion.
  ///
  /// In en, this message translates to:
  /// **'Card version: {value}'**
  String aiRoleplayCardVersion(String value);

  /// No description provided for @aiRoleplayFormatVersion.
  ///
  /// In en, this message translates to:
  /// **'Format: V{value}'**
  String aiRoleplayFormatVersion(String value);

  /// No description provided for @aiRoleplayTags.
  ///
  /// In en, this message translates to:
  /// **'Tags: {value}'**
  String aiRoleplayTags(String value);

  /// No description provided for @aiRoleplayCreatorNotes.
  ///
  /// In en, this message translates to:
  /// **'Author’s notes'**
  String get aiRoleplayCreatorNotes;

  /// No description provided for @aiRoleplayImportProfile.
  ///
  /// In en, this message translates to:
  /// **'Character profile'**
  String get aiRoleplayImportProfile;

  /// No description provided for @aiRoleplayImportProfileDetail.
  ///
  /// In en, this message translates to:
  /// **'Identity, background, and personality'**
  String get aiRoleplayImportProfileDetail;

  /// No description provided for @aiRoleplayImportWorldBook.
  ///
  /// In en, this message translates to:
  /// **'World book'**
  String get aiRoleplayImportWorldBook;

  /// No description provided for @aiRoleplayImportWorldBookDetail.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 entry} other{{count} entries}} · Matched by keywords'**
  String aiRoleplayImportWorldBookDetail(int count);

  /// No description provided for @aiRoleplayImportAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced prompts'**
  String get aiRoleplayImportAdvanced;

  /// No description provided for @aiRoleplayImportAdvancedDetail.
  ///
  /// In en, this message translates to:
  /// **'Card author’s guidance for roleplay'**
  String get aiRoleplayImportAdvancedDetail;

  /// No description provided for @aiRoleplayContentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No saved content for this option'**
  String get aiRoleplayContentUnavailable;

  /// No description provided for @aiRoleplayNotInCard.
  ///
  /// In en, this message translates to:
  /// **'Not included in this card'**
  String get aiRoleplayNotInCard;

  /// No description provided for @aiRoleplaySelectOpening.
  ///
  /// In en, this message translates to:
  /// **'Choose a story opening'**
  String get aiRoleplaySelectOpening;

  /// No description provided for @aiRoleplayStartStory.
  ///
  /// In en, this message translates to:
  /// **'Start story'**
  String get aiRoleplayStartStory;

  /// No description provided for @aiRoleplayOpeningPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview: {opening}'**
  String aiRoleplayOpeningPreview(String opening);

  /// No description provided for @aiRoleplayRestartWarning.
  ///
  /// In en, this message translates to:
  /// **'Starting this story will delete all messages in this agent’s current chat. This cannot be undone.'**
  String get aiRoleplayRestartWarning;

  /// No description provided for @aiRoleplayClearAndStart.
  ///
  /// In en, this message translates to:
  /// **'Clear chat and start'**
  String get aiRoleplayClearAndStart;

  /// No description provided for @aiRoleplayOpeningNumber.
  ///
  /// In en, this message translates to:
  /// **'Opening {number}'**
  String aiRoleplayOpeningNumber(int number);

  /// No description provided for @aiRoleplayConfirmImport.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get aiRoleplayConfirmImport;

  /// No description provided for @aiRoleplayImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t import character cards. Choose valid PNG, JSON, or .tar.zst files.'**
  String get aiRoleplayImportFailed;

  /// Shown when a batch of selected character card files includes unreadable files.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 unreadable file was skipped.} other{{count} unreadable files were skipped.}}'**
  String aiRoleplayImportSkippedFiles(int count);

  /// No description provided for @aiRoleplayCardActive.
  ///
  /// In en, this message translates to:
  /// **'Card active'**
  String get aiRoleplayCardActive;

  /// No description provided for @aiRoleplayCardPaused.
  ///
  /// In en, this message translates to:
  /// **'Card paused'**
  String get aiRoleplayCardPaused;

  /// No description provided for @aiRoleplayEnableCard.
  ///
  /// In en, this message translates to:
  /// **'Enable character card'**
  String get aiRoleplayEnableCard;

  /// No description provided for @aiRoleplayPlayer.
  ///
  /// In en, this message translates to:
  /// **'Guest'**
  String get aiRoleplayPlayer;

  /// No description provided for @aiRoleplayTemplateOptional.
  ///
  /// In en, this message translates to:
  /// **'Character card template (optional)'**
  String get aiRoleplayTemplateOptional;

  /// Subtitle for the character card template field when creating an agent.
  ///
  /// In en, this message translates to:
  /// **'The character’s identity, personality, and background.'**
  String get aiRoleplayTemplateHelp;

  /// No description provided for @aiRoleplayNoCard.
  ///
  /// In en, this message translates to:
  /// **'No character card'**
  String get aiRoleplayNoCard;

  /// No description provided for @aiRoleplayNoCardSummary.
  ///
  /// In en, this message translates to:
  /// **'Use default settings and keep the chat.'**
  String get aiRoleplayNoCardSummary;

  /// No description provided for @aiRoleplayLibraryDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete from library'**
  String get aiRoleplayLibraryDelete;

  /// No description provided for @aiRoleplayLibraryViewDetails.
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get aiRoleplayLibraryViewDetails;

  /// No description provided for @aiRoleplayLibraryTitle.
  ///
  /// In en, this message translates to:
  /// **'Character card library'**
  String get aiRoleplayLibraryTitle;

  /// No description provided for @aiRoleplayLibraryDescription.
  ///
  /// In en, this message translates to:
  /// **'Manage the character cards available to your agents.'**
  String get aiRoleplayLibraryDescription;

  /// Heading above the list of imported character cards in settings.
  ///
  /// In en, this message translates to:
  /// **'Imported character cards'**
  String get aiRoleplayLibraryAddedTitle;

  /// Subtitle for the list of imported character cards in settings.
  ///
  /// In en, this message translates to:
  /// **'SillyTavern character cards · PNG / JSON'**
  String get aiRoleplayLibraryAddedDescription;

  /// No description provided for @aiRoleplayPackageTitle.
  ///
  /// In en, this message translates to:
  /// **'Character card packages'**
  String get aiRoleplayPackageTitle;

  /// No description provided for @aiRoleplayPackageDescription.
  ///
  /// In en, this message translates to:
  /// **'Import PNG, JSON, or .tar.zst files and export selected cards in a .tar.zst package.'**
  String get aiRoleplayPackageDescription;

  /// No description provided for @aiRoleplayPackageFileType.
  ///
  /// In en, this message translates to:
  /// **'Character card package (.tar.zst)'**
  String get aiRoleplayPackageFileType;

  /// No description provided for @aiRoleplayPackageExport.
  ///
  /// In en, this message translates to:
  /// **'Export card package'**
  String get aiRoleplayPackageExport;

  /// No description provided for @aiRoleplayPackageImport.
  ///
  /// In en, this message translates to:
  /// **'Import cards'**
  String get aiRoleplayPackageImport;

  /// No description provided for @aiRoleplayPackageSelectExport.
  ///
  /// In en, this message translates to:
  /// **'Select the cards to include in the package.'**
  String get aiRoleplayPackageSelectExport;

  /// No description provided for @aiRoleplayPackageSummary.
  ///
  /// In en, this message translates to:
  /// **'{total} cards found · {added} new · {duplicates} duplicates'**
  String aiRoleplayPackageSummary(int total, int added, int duplicates);

  /// No description provided for @aiRoleplayPackageImportSelected.
  ///
  /// In en, this message translates to:
  /// **'Import selected ({count})'**
  String aiRoleplayPackageImportSelected(int count);

  /// No description provided for @aiRoleplayPackageExportSelected.
  ///
  /// In en, this message translates to:
  /// **'Export selected ({count})'**
  String aiRoleplayPackageExportSelected(int count);

  /// No description provided for @aiRoleplayPackageImported.
  ///
  /// In en, this message translates to:
  /// **'Imported {count, plural, one{1 character card} other{{count} character cards}}.'**
  String aiRoleplayPackageImported(int count);

  /// No description provided for @aiRoleplayPackageExported.
  ///
  /// In en, this message translates to:
  /// **'Exported {count, plural, one{1 character card} other{{count} character cards}}.'**
  String aiRoleplayPackageExported(int count);

  /// No description provided for @aiRoleplayPackageExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t export the character card package.'**
  String get aiRoleplayPackageExportFailed;

  /// No description provided for @aiRoleplayLibraryEmpty.
  ///
  /// In en, this message translates to:
  /// **'Import a SillyTavern PNG or JSON card to get started.'**
  String get aiRoleplayLibraryEmpty;

  /// No description provided for @aiRoleplayLibraryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The character card library is currently unavailable. Please try again later.'**
  String get aiRoleplayLibraryUnavailable;

  /// No description provided for @aiRoleplayLibraryBoundCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Bound to 1 agent} other{Bound to {count} agents}}'**
  String aiRoleplayLibraryBoundCount(int count);

  /// No description provided for @aiRoleplayLibraryDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}” from the library?'**
  String aiRoleplayLibraryDeleteTitle(String name);

  /// No description provided for @aiRoleplayLibraryDeleteBoundTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}” and unbind {count, plural, one{1 agent} other{{count} agents}}?'**
  String aiRoleplayLibraryDeleteBoundTitle(String name, int count);

  /// No description provided for @aiRoleplayLibraryDeleteWarning.
  ///
  /// In en, this message translates to:
  /// **'Your chat history and the original PNG or JSON file will be kept.'**
  String get aiRoleplayLibraryDeleteWarning;

  /// No description provided for @aiRoleplayLibraryDeleteBoundWarning.
  ///
  /// In en, this message translates to:
  /// **'After deletion, the agents below will use their default settings, and chat history and the original PNG or JSON files will be kept.'**
  String get aiRoleplayLibraryDeleteBoundWarning;

  /// Heading for the cards selected for deletion.
  ///
  /// In en, this message translates to:
  /// **'Character cards to delete ({count})'**
  String aiRoleplayLibraryCardsToDelete(int count);

  /// Heading for the agents that will lose their character card binding.
  ///
  /// In en, this message translates to:
  /// **'Agents to unbind ({count})'**
  String aiRoleplayLibraryAgentsToUnbind(int count);

  /// No description provided for @aiRoleplayLibraryDeleteAndUnbind.
  ///
  /// In en, this message translates to:
  /// **'Delete and unbind'**
  String get aiRoleplayLibraryDeleteAndUnbind;

  /// No description provided for @aiRoleplayLibraryRecycledAgent.
  ///
  /// In en, this message translates to:
  /// **'{name} (recycle bin)'**
  String aiRoleplayLibraryRecycledAgent(String name);

  /// No description provided for @aiRoleplayLibraryBusyTitle.
  ///
  /// In en, this message translates to:
  /// **'This card is in use'**
  String get aiRoleplayLibraryBusyTitle;

  /// No description provided for @aiRoleplayLibraryBusyDetail.
  ///
  /// In en, this message translates to:
  /// **'Wait for these agents to finish or stop them before trying again:'**
  String get aiRoleplayLibraryBusyDetail;

  /// No description provided for @aiRoleplayLibraryChanged.
  ///
  /// In en, this message translates to:
  /// **'The card’s bindings changed. Review the affected agents and confirm again.'**
  String get aiRoleplayLibraryChanged;

  /// No description provided for @aiRoleplayCardDetailsSummary.
  ///
  /// In en, this message translates to:
  /// **'View character card details.'**
  String get aiRoleplayCardDetailsSummary;

  /// No description provided for @aiRoleplayOpeningOptional.
  ///
  /// In en, this message translates to:
  /// **'Story opening (optional)'**
  String get aiRoleplayOpeningOptional;

  /// Subtitle for the story opening field when creating an agent.
  ///
  /// In en, this message translates to:
  /// **'The character’s first message in the conversation.'**
  String get aiRoleplayOpeningHelp;

  /// No description provided for @aiRoleplayManualOpening.
  ///
  /// In en, this message translates to:
  /// **'Start without a greeting'**
  String get aiRoleplayManualOpening;

  /// No description provided for @aiRoleplayManualOpeningSummary.
  ///
  /// In en, this message translates to:
  /// **'Skip the card greeting and start the conversation yourself.'**
  String get aiRoleplayManualOpeningSummary;

  /// No description provided for @aiRoleplayUseOpening.
  ///
  /// In en, this message translates to:
  /// **'Use this opening'**
  String get aiRoleplayUseOpening;

  /// No description provided for @aiRoleplayOptionalTask.
  ///
  /// In en, this message translates to:
  /// **'Work content (optional)'**
  String get aiRoleplayOptionalTask;

  /// No description provided for @aiRoleplayOptionalTaskHelp.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to open the chat without sending a message.'**
  String get aiRoleplayOptionalTaskHelp;

  /// No description provided for @aiTopologyWorkflowActions.
  ///
  /// In en, this message translates to:
  /// **'Workflow'**
  String get aiTopologyWorkflowActions;

  /// No description provided for @aiTopologyInspect.
  ///
  /// In en, this message translates to:
  /// **'Inspect activity'**
  String get aiTopologyInspect;

  /// No description provided for @aiTopologyBack.
  ///
  /// In en, this message translates to:
  /// **'Back to agent workflow'**
  String get aiTopologyBack;

  /// No description provided for @aiTopologyCopyWorkflow.
  ///
  /// In en, this message translates to:
  /// **'Copy agent workflow'**
  String get aiTopologyCopyWorkflow;

  /// No description provided for @aiTopologyPasteAgent.
  ///
  /// In en, this message translates to:
  /// **'Paste agent'**
  String get aiTopologyPasteAgent;

  /// No description provided for @aiTopologyPasteWorkflow.
  ///
  /// In en, this message translates to:
  /// **'Paste agent workflow'**
  String get aiTopologyPasteWorkflow;

  /// No description provided for @aiTopologyDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Copy agent'**
  String get aiTopologyDuplicate;

  /// No description provided for @aiTopologyRenameHelp.
  ///
  /// In en, this message translates to:
  /// **'Identify this agent on the canvas and in conversations. Line breaks are supported.'**
  String get aiTopologyRenameHelp;

  /// No description provided for @aiTopologyFirstAutoName.
  ///
  /// In en, this message translates to:
  /// **'First-time automatic naming'**
  String get aiTopologyFirstAutoName;

  /// No description provided for @aiTopologyFirstAutoNameHelp.
  ///
  /// In en, this message translates to:
  /// **'Generate a name from the first conversation.'**
  String get aiTopologyFirstAutoNameHelp;

  /// No description provided for @aiTopologyTaskContentRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the work instructions.'**
  String get aiTopologyTaskContentRequired;

  /// No description provided for @aiTopologyModelHelp.
  ///
  /// In en, this message translates to:
  /// **'Choose the service and model for this agent.'**
  String get aiTopologyModelHelp;

  /// No description provided for @aiTopologyPermissionsHelp.
  ///
  /// In en, this message translates to:
  /// **'Set the operations this agent is allowed to perform.'**
  String get aiTopologyPermissionsHelp;

  /// No description provided for @aiTopologyTaskHelp.
  ///
  /// In en, this message translates to:
  /// **'Describe the goal and necessary context. Execution starts after creation.'**
  String get aiTopologyTaskHelp;

  /// No description provided for @aiTopologyParentLabel.
  ///
  /// In en, this message translates to:
  /// **'Parent agent'**
  String get aiTopologyParentLabel;

  /// No description provided for @aiTopologyBringToFront.
  ///
  /// In en, this message translates to:
  /// **'Bring to front'**
  String get aiTopologyBringToFront;

  /// No description provided for @aiTopologyRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get aiTopologyRename;

  /// No description provided for @aiTopologyMakeRootTitle.
  ///
  /// In en, this message translates to:
  /// **'Make this agent a main agent?'**
  String get aiTopologyMakeRootTitle;

  /// No description provided for @aiTopologyMakeRootHelp.
  ///
  /// In en, this message translates to:
  /// **'“{task}” will become a main agent and disconnect from its previous agent group. Its conversation, descendants, and connections within its subtree will remain.'**
  String aiTopologyMakeRootHelp(String task);

  /// No description provided for @aiTopologyMergeTitle.
  ///
  /// In en, this message translates to:
  /// **'Change agent ownership?'**
  String get aiTopologyMergeTitle;

  /// No description provided for @aiTopologyMergeRootHelp.
  ///
  /// In en, this message translates to:
  /// **'Main agent “{task}” will become a child of “{parent}”. Descendants, conversations, and internal connections remain; communication links across the branch boundary will be disconnected.'**
  String aiTopologyMergeRootHelp(String task, String parent);

  /// No description provided for @aiTopologyMergeChildHelp.
  ///
  /// In en, this message translates to:
  /// **'“{task}” and its descendants will disconnect from the current parent and move under “{parent}”. Other agents in the original group stay in place. Conversations and internal connections remain; communication links across the branch boundary will be disconnected.'**
  String aiTopologyMergeChildHelp(String task, String parent);

  /// No description provided for @aiTopologyMergeConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm and connect'**
  String get aiTopologyMergeConfirm;

  /// No description provided for @aiTopologyConnectSelected.
  ///
  /// In en, this message translates to:
  /// **'Connect selected agents'**
  String get aiTopologyConnectSelected;

  /// No description provided for @aiTopologyMakeRoot.
  ///
  /// In en, this message translates to:
  /// **'Split into independent workflow'**
  String get aiTopologyMakeRoot;

  /// No description provided for @aiTopologyMakeWorkflowMain.
  ///
  /// In en, this message translates to:
  /// **'Make main agent of this workflow'**
  String get aiTopologyMakeWorkflowMain;

  /// No description provided for @aiTopologyMakeChild.
  ///
  /// In en, this message translates to:
  /// **'Change direct parent'**
  String get aiTopologyMakeChild;

  /// No description provided for @aiTopologyChooseParent.
  ///
  /// In en, this message translates to:
  /// **'Choose parent agent'**
  String get aiTopologyChooseParent;

  /// No description provided for @aiTopologyChooseParentHelp.
  ///
  /// In en, this message translates to:
  /// **'Choose a parent for task delegation and layout. This agent and its descendants become child agents. Conversations and communication links are preserved.'**
  String get aiTopologyChooseParentHelp;

  /// No description provided for @aiTopologyAutoLayout.
  ///
  /// In en, this message translates to:
  /// **'Auto layout'**
  String get aiTopologyAutoLayout;

  /// No description provided for @aiTopologyReset.
  ///
  /// In en, this message translates to:
  /// **'Reset view'**
  String get aiTopologyReset;

  /// No description provided for @aiTopologyZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get aiTopologyZoomIn;

  /// No description provided for @aiTopologyZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get aiTopologyZoomOut;

  /// No description provided for @aiTopologyNewPrimaryHelp.
  ///
  /// In en, this message translates to:
  /// **'Create the starting point of an independent agent tree. Child agents can delegate further.'**
  String get aiTopologyNewPrimaryHelp;

  /// No description provided for @aiTopologyNewChildHelp.
  ///
  /// In en, this message translates to:
  /// **'Keep an independent conversation and delegate further agents.'**
  String get aiTopologyNewChildHelp;

  /// No description provided for @aiTopologyEmptyHelp.
  ///
  /// In en, this message translates to:
  /// **'Create a main agent to start a workflow. Each connected workflow has exactly one main agent.'**
  String get aiTopologyEmptyHelp;

  /// No description provided for @aiTopologyDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete agent'**
  String get aiTopologyDelete;

  /// No description provided for @aiTopologyNoParent.
  ///
  /// In en, this message translates to:
  /// **'Select a main agent or child agent first.'**
  String get aiTopologyNoParent;

  /// No description provided for @aiTopologyModel.
  ///
  /// In en, this message translates to:
  /// **'Execution model'**
  String get aiTopologyModel;

  /// No description provided for @aiWorkspaceDeleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete child agent'**
  String get aiWorkspaceDeleteAction;

  /// No description provided for @aiTopologyMessageFrom.
  ///
  /// In en, this message translates to:
  /// **'From agent: {title}'**
  String aiTopologyMessageFrom(String title);

  /// No description provided for @aiTopologyMessageFromMain.
  ///
  /// In en, this message translates to:
  /// **'From main agent: {title}'**
  String aiTopologyMessageFromMain(String title);

  /// No description provided for @aiTopologyMessageFromChild.
  ///
  /// In en, this message translates to:
  /// **'From child agent: {title}'**
  String aiTopologyMessageFromChild(String title);

  /// No description provided for @aiAgentIdValue.
  ///
  /// In en, this message translates to:
  /// **'Agent ID: {id}'**
  String aiAgentIdValue(String id);

  /// No description provided for @aiAgentModelServiceValue.
  ///
  /// In en, this message translates to:
  /// **'Model service: {value}'**
  String aiAgentModelServiceValue(String value);

  /// No description provided for @aiTopologyTaskId.
  ///
  /// In en, this message translates to:
  /// **'Agent ID'**
  String get aiTopologyTaskId;

  /// No description provided for @aiTopologyCopyId.
  ///
  /// In en, this message translates to:
  /// **'Copy agent ID'**
  String get aiTopologyCopyId;

  /// No description provided for @aiTopologyCanvasBackground.
  ///
  /// In en, this message translates to:
  /// **'Canvas background'**
  String get aiTopologyCanvasBackground;

  /// No description provided for @aiTopologyCanvasDots.
  ///
  /// In en, this message translates to:
  /// **'Dots'**
  String get aiTopologyCanvasDots;

  /// No description provided for @aiTopologyCanvasGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid'**
  String get aiTopologyCanvasGrid;

  /// No description provided for @aiTopologyCanvasPlain.
  ///
  /// In en, this message translates to:
  /// **'Plain'**
  String get aiTopologyCanvasPlain;

  /// No description provided for @aiTopologyStopSelected.
  ///
  /// In en, this message translates to:
  /// **'Stop selected agents'**
  String get aiTopologyStopSelected;

  /// No description provided for @aiTopologyDeleteSelected.
  ///
  /// In en, this message translates to:
  /// **'Delete selected agents'**
  String get aiTopologyDeleteSelected;

  /// No description provided for @aiTopologyDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get aiTopologyDisconnect;

  /// No description provided for @aiTopologyDisconnectSelected.
  ///
  /// In en, this message translates to:
  /// **'Disconnect selected links'**
  String get aiTopologyDisconnectSelected;

  /// No description provided for @aiTopologySelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all agents'**
  String get aiTopologySelectAll;

  /// No description provided for @aiTopologyClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get aiTopologyClearSelection;

  /// No description provided for @aiTopologyConnectHint.
  ///
  /// In en, this message translates to:
  /// **'Drag between agent handles to connect them. Joining different agent trees requires confirmation.'**
  String get aiTopologyConnectHint;

  /// No description provided for @aiTopologyInvalidConnection.
  ///
  /// In en, this message translates to:
  /// **'Cannot connect: choose a valid agent without creating a cycle.'**
  String get aiTopologyInvalidConnection;

  /// No description provided for @aiTopologySelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String aiTopologySelectedCount(int count);

  /// No description provided for @aiTopologySelectionHelp.
  ///
  /// In en, this message translates to:
  /// **'Left-drag to select · Ctrl/Shift + click to multi-select · Right-drag to pan · Wheel to pan vertically · Shift + wheel to pan horizontally · Ctrl + wheel to zoom'**
  String get aiTopologySelectionHelp;

  /// No description provided for @aiTopologyShortcutsHelp.
  ///
  /// In en, this message translates to:
  /// **'Left-click: select a card or link\nLeft-drag empty canvas: box-select cards and links\nCtrl/Shift + click or box-select: extend selection\nDouble-click a card: open conversation\nDrag a card: move it\nDrag a connection port: connect agents\nRight-drag / middle-drag / Space + left-drag: pan canvas\nWheel: pan vertically\nShift + wheel: pan horizontally\nCtrl + wheel: zoom\nCtrl + A: select all\nCtrl + C / Ctrl + V: copy / paste cards\nCtrl + Z: undo\nCtrl + Y or Ctrl + Shift + Z: redo\nDelete / Backspace: delete selected cards or disconnect selected links\nEsc: cancel selection or connection'**
  String get aiTopologyShortcutsHelp;

  /// No description provided for @aiTopologyDisconnectTitle.
  ///
  /// In en, this message translates to:
  /// **'Disconnect agents?'**
  String get aiTopologyDisconnectTitle;

  /// No description provided for @aiTopologyDisconnectHelp.
  ///
  /// In en, this message translates to:
  /// **'Disconnect the selected links. Communication links do not change roles. Detaching a delegation branch makes its root a main agent. Work instructions and conversation history are retained.'**
  String get aiTopologyDisconnectHelp;

  /// No description provided for @aiProcessingSpeed.
  ///
  /// In en, this message translates to:
  /// **'Processing speed'**
  String get aiProcessingSpeed;

  /// No description provided for @aiProcessingSpeedStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get aiProcessingSpeedStandard;

  /// No description provided for @aiProcessingSpeedFast.
  ///
  /// In en, this message translates to:
  /// **'Fast'**
  String get aiProcessingSpeedFast;

  /// No description provided for @aiProcessingSpeedUltra.
  ///
  /// In en, this message translates to:
  /// **'Ultrafast'**
  String get aiProcessingSpeedUltra;

  /// No description provided for @aiProcessingSpeedCost.
  ///
  /// In en, this message translates to:
  /// **'Fast and Ultrafast usually cost more'**
  String get aiProcessingSpeedCost;

  /// No description provided for @agentStorageScopeHint.
  ///
  /// In en, this message translates to:
  /// **'Identify agents by their full ID; the full name and ID appear below.'**
  String get agentStorageScopeHint;

  /// No description provided for @agentStorageBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Import and export'**
  String get agentStorageBackupTitle;

  /// No description provided for @agentStorageManageHint.
  ///
  /// In en, this message translates to:
  /// **'Search, add and edit memories in the selected scope.'**
  String get agentStorageManageHint;

  /// No description provided for @agentStorageDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get agentStorageDevice;

  /// No description provided for @agentStorageDeviceHint.
  ///
  /// In en, this message translates to:
  /// **'Local conversations, memories and workflow data.'**
  String get agentStorageDeviceHint;

  /// No description provided for @agentStorageManageAction.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get agentStorageManageAction;

  /// No description provided for @agentStorageCleanAction.
  ///
  /// In en, this message translates to:
  /// **'Clean up now'**
  String get agentStorageCleanAction;

  /// No description provided for @agentStorageBackupHint.
  ///
  /// In en, this message translates to:
  /// **'Import or export workflows, agents, conversations and long-term memories.'**
  String get agentStorageBackupHint;

  /// No description provided for @agentStorageMemoryCategory.
  ///
  /// In en, this message translates to:
  /// **'Long-term memory'**
  String get agentStorageMemoryCategory;

  /// No description provided for @agentStorageOtherCategory.
  ///
  /// In en, this message translates to:
  /// **'Indexes and database space'**
  String get agentStorageOtherCategory;

  /// No description provided for @agentStorageTitle.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get agentStorageTitle;

  /// No description provided for @agentStorageDescription.
  ///
  /// In en, this message translates to:
  /// **'Manage conversations, memories and portable backups.'**
  String get agentStorageDescription;

  /// No description provided for @agentStorageMemoryScopeHint.
  ///
  /// In en, this message translates to:
  /// **'Choose the agent whose long-term memories you want to manage. The memories and automatic memory settings below apply only to that agent.'**
  String get agentStorageMemoryScopeHint;

  /// No description provided for @agentStorageScope.
  ///
  /// In en, this message translates to:
  /// **'Long-term memory owner'**
  String get agentStorageScope;

  /// No description provided for @agentStorageContextScope.
  ///
  /// In en, this message translates to:
  /// **'Conversation and context owner'**
  String get agentStorageContextScope;

  /// No description provided for @agentStorageMemories.
  ///
  /// In en, this message translates to:
  /// **'Long-term memories'**
  String get agentStorageMemories;

  /// No description provided for @agentStorageContextTitle.
  ///
  /// In en, this message translates to:
  /// **'Chat history and context'**
  String get agentStorageContextTitle;

  /// No description provided for @agentStorageContextManageHint.
  ///
  /// In en, this message translates to:
  /// **'Manage chat context, compacted summaries and the context cache.'**
  String get agentStorageContextManageHint;

  /// No description provided for @agentStorageRecords.
  ///
  /// In en, this message translates to:
  /// **'Conversations and workflow'**
  String get agentStorageRecords;

  /// No description provided for @agentStorageAdd.
  ///
  /// In en, this message translates to:
  /// **'Add memory'**
  String get agentStorageAdd;

  /// No description provided for @agentStorageManageContext.
  ///
  /// In en, this message translates to:
  /// **'Manage chat history and context'**
  String get agentStorageManageContext;

  /// No description provided for @agentStorageManage.
  ///
  /// In en, this message translates to:
  /// **'Manage long-term memories'**
  String get agentStorageManage;

  /// No description provided for @agentStorageImport.
  ///
  /// In en, this message translates to:
  /// **'Import package'**
  String get agentStorageImport;

  /// No description provided for @agentStorageExportMemory.
  ///
  /// In en, this message translates to:
  /// **'Export long-term memory package'**
  String get agentStorageExportMemory;

  /// No description provided for @agentStorageImportMemory.
  ///
  /// In en, this message translates to:
  /// **'Import long-term memory package'**
  String get agentStorageImportMemory;

  /// No description provided for @agentStorageExportAgent.
  ///
  /// In en, this message translates to:
  /// **'Export agent package'**
  String get agentStorageExportAgent;

  /// No description provided for @agentStorageExportBranch.
  ///
  /// In en, this message translates to:
  /// **'Export agent branch'**
  String get agentStorageExportBranch;

  /// No description provided for @agentStorageExportChat.
  ///
  /// In en, this message translates to:
  /// **'Export chat history and context package'**
  String get agentStorageExportChat;

  /// No description provided for @agentStorageExportWorkflow.
  ///
  /// In en, this message translates to:
  /// **'Export agent workflow'**
  String get agentStorageExportWorkflow;

  /// No description provided for @agentStorageExportAll.
  ///
  /// In en, this message translates to:
  /// **'Back up all agent data'**
  String get agentStorageExportAll;

  /// No description provided for @agentStorageDeleteChat.
  ///
  /// In en, this message translates to:
  /// **'Delete conversation and context'**
  String get agentStorageDeleteChat;

  /// No description provided for @agentStorageDeleteChatHint.
  ///
  /// In en, this message translates to:
  /// **'Delete this agent’s chat history and context summary? Its saved memories remain.'**
  String get agentStorageDeleteChatHint;

  /// No description provided for @agentStorageDeleteMemoryHint.
  ///
  /// In en, this message translates to:
  /// **'Delete this memory? This does not delete the original conversation.'**
  String get agentStorageDeleteMemoryHint;

  /// No description provided for @agentStorageEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved memories.'**
  String get agentStorageEmpty;

  /// No description provided for @agentStorageMemoriesLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading long-term memories…'**
  String get agentStorageMemoriesLoading;

  /// No description provided for @agentStorageContent.
  ///
  /// In en, this message translates to:
  /// **'Memory content'**
  String get agentStorageContent;

  /// No description provided for @agentStorageSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get agentStorageSource;

  /// No description provided for @agentStorageImportPreview.
  ///
  /// In en, this message translates to:
  /// **'Import preview'**
  String get agentStorageImportPreview;

  /// No description provided for @agentStorageImportHint.
  ///
  /// In en, this message translates to:
  /// **'New agents receive new IDs. Memories are merged into the selected scope; exact duplicates are skipped. Imported permissions are reset and no operations resume.'**
  String get agentStorageImportHint;

  /// No description provided for @agentStorageSuccess.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get agentStorageSuccess;

  /// No description provided for @agentStorageCompactResult.
  ///
  /// In en, this message translates to:
  /// **'Context compacted: {before} → {after} tokens (estimated).'**
  String agentStorageCompactResult(int before, int after);

  /// No description provided for @agentStorageCompactTooShort.
  ///
  /// In en, this message translates to:
  /// **'There is not enough conversation history to compact yet.'**
  String get agentStorageCompactTooShort;

  /// No description provided for @agentStorageCompactUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Configure an available model service before compacting context.'**
  String get agentStorageCompactUnavailable;

  /// No description provided for @aiContextCompactionBusy.
  ///
  /// In en, this message translates to:
  /// **'Context compaction is already in progress.'**
  String get aiContextCompactionBusy;

  /// No description provided for @agentStorageCompactCancelled.
  ///
  /// In en, this message translates to:
  /// **'Context compaction cancelled.'**
  String get agentStorageCompactCancelled;

  /// No description provided for @agentStorageCompactUnchanged.
  ///
  /// In en, this message translates to:
  /// **'No usable summary was generated. Context is unchanged.'**
  String get agentStorageCompactUnchanged;

  /// No description provided for @agentStorageCompactFailed.
  ///
  /// In en, this message translates to:
  /// **'Context compaction failed. Check the model service and try again.'**
  String get agentStorageCompactFailed;

  /// No description provided for @aiCacheHit.
  ///
  /// In en, this message translates to:
  /// **'Cache hit'**
  String get aiCacheHit;

  /// No description provided for @aiContextUsed.
  ///
  /// In en, this message translates to:
  /// **'Context used'**
  String get aiContextUsed;

  /// No description provided for @aiMetricDetailsHint.
  ///
  /// In en, this message translates to:
  /// **'Click for details'**
  String get aiMetricDetailsHint;

  /// No description provided for @aiMetricMoreActionsHint.
  ///
  /// In en, this message translates to:
  /// **'Left-click for details, right-click for more options'**
  String get aiMetricMoreActionsHint;

  /// No description provided for @aiMemoryMetricHint.
  ///
  /// In en, this message translates to:
  /// **'Left-click for details, right-click to manage memory'**
  String get aiMemoryMetricHint;

  /// No description provided for @aiCacheUsageDetails.
  ///
  /// In en, this message translates to:
  /// **'Cache usage details'**
  String get aiCacheUsageDetails;

  /// No description provided for @aiCacheNotReported.
  ///
  /// In en, this message translates to:
  /// **'No data'**
  String get aiCacheNotReported;

  /// No description provided for @aiCacheNotReportedHint.
  ///
  /// In en, this message translates to:
  /// **'No cache usage has been reported for the current model in this chat.'**
  String get aiCacheNotReportedHint;

  /// No description provided for @aiContextUsageDetails.
  ///
  /// In en, this message translates to:
  /// **'Context usage details'**
  String get aiContextUsageDetails;

  /// No description provided for @aiContextChatHistory.
  ///
  /// In en, this message translates to:
  /// **'Conversation history'**
  String get aiContextChatHistory;

  /// No description provided for @aiContextSummaryUsage.
  ///
  /// In en, this message translates to:
  /// **'Compaction summary'**
  String get aiContextSummaryUsage;

  /// No description provided for @aiCacheInputTokens.
  ///
  /// In en, this message translates to:
  /// **'Input tokens'**
  String get aiCacheInputTokens;

  /// No description provided for @aiCacheCachedTokens.
  ///
  /// In en, this message translates to:
  /// **'Cached input tokens'**
  String get aiCacheCachedTokens;

  /// No description provided for @aiCacheUncachedTokens.
  ///
  /// In en, this message translates to:
  /// **'Uncached input tokens'**
  String get aiCacheUncachedTokens;

  /// No description provided for @aiCacheOutputTokens.
  ///
  /// In en, this message translates to:
  /// **'Output tokens'**
  String get aiCacheOutputTokens;

  /// No description provided for @aiMetricTokenCount.
  ///
  /// In en, this message translates to:
  /// **'{count} tokens'**
  String aiMetricTokenCount(int count);

  /// No description provided for @aiContextBudgetUsage.
  ///
  /// In en, this message translates to:
  /// **'Estimated usage'**
  String get aiContextBudgetUsage;

  /// No description provided for @aiContextCompactionThreshold.
  ///
  /// In en, this message translates to:
  /// **'Auto-compaction threshold'**
  String get aiContextCompactionThreshold;

  /// No description provided for @aiContextLastCompaction.
  ///
  /// In en, this message translates to:
  /// **'Last compaction'**
  String get aiContextLastCompaction;

  /// No description provided for @aiManualCompaction.
  ///
  /// In en, this message translates to:
  /// **'Manual context compaction'**
  String get aiManualCompaction;

  /// No description provided for @aiAutoCompactionCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed automatic context compaction'**
  String get aiAutoCompactionCompleted;

  /// No description provided for @aiAutoCompaction.
  ///
  /// In en, this message translates to:
  /// **'Automatic context compaction'**
  String get aiAutoCompaction;

  /// No description provided for @aiPermissionReviewNoReason.
  ///
  /// In en, this message translates to:
  /// **'The approval model denied the operation without giving a reason.'**
  String get aiPermissionReviewNoReason;

  /// No description provided for @aiPermissionReviewProtectedTarget.
  ///
  /// In en, this message translates to:
  /// **'The target is protected by application policy. The operation was not sent for review.'**
  String get aiPermissionReviewProtectedTarget;

  /// No description provided for @aiPermissionReviewNoAuthorization.
  ///
  /// In en, this message translates to:
  /// **'This operation has no current authorization from the user. The operation was not sent for review.'**
  String get aiPermissionReviewNoAuthorization;

  /// No description provided for @aiPermissionReviewDelegationExpired.
  ///
  /// In en, this message translates to:
  /// **'The delegated authorization is no longer valid. The operation was not sent for review. Please reassign the task or authorize it again.'**
  String get aiPermissionReviewDelegationExpired;

  /// No description provided for @aiPermissionReviewEvidenceTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The operation details exceed the review size limit. The operation was not sent for review.'**
  String get aiPermissionReviewEvidenceTooLarge;

  /// No description provided for @aiPermissionReviewImageUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The approval model is text-only and cannot review user images. Select an approval model that supports images.'**
  String get aiPermissionReviewImageUnsupported;

  /// No description provided for @aiPermissionReviewModelUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The selected approval model is unavailable. Check its service and API key.'**
  String get aiPermissionReviewModelUnavailable;

  /// No description provided for @aiPermissionReviewInvalidResponse.
  ///
  /// In en, this message translates to:
  /// **'No valid automatic approval decision was received.'**
  String get aiPermissionReviewInvalidResponse;

  /// No description provided for @aiPermissionReviewUnexpectedToolCalls.
  ///
  /// In en, this message translates to:
  /// **'The automatic approval model returned a tool call instead of a decision.'**
  String get aiPermissionReviewUnexpectedToolCalls;

  /// No description provided for @aiPermissionReviewEmptyDecision.
  ///
  /// In en, this message translates to:
  /// **'The automatic approval response did not contain a decision.'**
  String get aiPermissionReviewEmptyDecision;

  /// No description provided for @aiPermissionReviewDecisionFormat.
  ///
  /// In en, this message translates to:
  /// **'The automatic approval decision did not match the expected format.'**
  String get aiPermissionReviewDecisionFormat;

  /// No description provided for @aiPermissionReviewInvalidServiceResponse.
  ///
  /// In en, this message translates to:
  /// **'The automatic approval service returned an unreadable response.'**
  String get aiPermissionReviewInvalidServiceResponse;

  /// No description provided for @aiPermissionReviewIncompleteResponse.
  ///
  /// In en, this message translates to:
  /// **'The automatic approval model did not finish returning its decision.'**
  String get aiPermissionReviewIncompleteResponse;

  /// No description provided for @aiPermissionReviewOutputLimit.
  ///
  /// In en, this message translates to:
  /// **'The automatic approval model reached its output token limit before finishing its decision.'**
  String get aiPermissionReviewOutputLimit;

  /// No description provided for @aiPermissionReviewTimedOut.
  ///
  /// In en, this message translates to:
  /// **'The approval model did not respond in time.'**
  String get aiPermissionReviewTimedOut;

  /// No description provided for @aiPermissionReviewServiceError.
  ///
  /// In en, this message translates to:
  /// **'The approval model service returned an error.'**
  String get aiPermissionReviewServiceError;

  /// No description provided for @aiAutoCompactionModel.
  ///
  /// In en, this message translates to:
  /// **'Automatic compaction model: {model}'**
  String aiAutoCompactionModel(String model);

  /// No description provided for @aiMemoryConsolidationModel.
  ///
  /// In en, this message translates to:
  /// **'Memory organization model: {model}'**
  String aiMemoryConsolidationModel(String model);

  /// No description provided for @aiManualCompactionModel.
  ///
  /// In en, this message translates to:
  /// **'Manual compaction model: {model}'**
  String aiManualCompactionModel(String model);

  /// No description provided for @aiCompactionDuration.
  ///
  /// In en, this message translates to:
  /// **'Took {seconds} s'**
  String aiCompactionDuration(String seconds);

  /// No description provided for @aiCompactionTokenChange.
  ///
  /// In en, this message translates to:
  /// **'Estimated tokens: {before} → {after}'**
  String aiCompactionTokenChange(int before, int after);

  /// No description provided for @aiCompactionUnchanged.
  ///
  /// In en, this message translates to:
  /// **'Unchanged'**
  String get aiCompactionUnchanged;

  /// No description provided for @aiCompactionFailed.
  ///
  /// In en, this message translates to:
  /// **'Context compaction failed'**
  String get aiCompactionFailed;

  /// No description provided for @aiCompactionOutputLimitReached.
  ///
  /// In en, this message translates to:
  /// **'The model reached its output token limit before finishing the summary. If thinking is enabled, try lowering it or choosing a different compaction model.'**
  String get aiCompactionOutputLimitReached;

  /// No description provided for @aiCompactionReasoningOnly.
  ///
  /// In en, this message translates to:
  /// **'The model returned reasoning but no summary. The service did not report an output limit. Try lowering the compaction model’s thinking effort or choosing a different model.'**
  String get aiCompactionReasoningOnly;

  /// No description provided for @aiCompactionEmptySummary.
  ///
  /// In en, this message translates to:
  /// **'The model returned an empty summary.'**
  String get aiCompactionEmptySummary;

  /// No description provided for @aiCompactionUnexpectedToolCall.
  ///
  /// In en, this message translates to:
  /// **'The model tried to call a tool instead of returning a summary.'**
  String get aiCompactionUnexpectedToolCall;

  /// No description provided for @aiCompactionFiltered.
  ///
  /// In en, this message translates to:
  /// **'The model service filtered the summary output.'**
  String get aiCompactionFiltered;

  /// No description provided for @aiCompactionNoTokenSavings.
  ///
  /// In en, this message translates to:
  /// **'The summary did not reduce the estimated token count, so the context was kept unchanged.'**
  String get aiCompactionNoTokenSavings;

  /// No description provided for @aiCompactionNoRecordedReason.
  ///
  /// In en, this message translates to:
  /// **'No specific reason was recorded for this attempt.'**
  String get aiCompactionNoRecordedReason;

  /// No description provided for @aiModelFinishReason.
  ///
  /// In en, this message translates to:
  /// **'Model finish reason: {reason}'**
  String aiModelFinishReason(String reason);

  /// No description provided for @aiCompactionProviderCode.
  ///
  /// In en, this message translates to:
  /// **'Service error code: {code}'**
  String aiCompactionProviderCode(String code);

  /// No description provided for @aiModelOutputLimit.
  ///
  /// In en, this message translates to:
  /// **'Requested output limit: {limit} tokens'**
  String aiModelOutputLimit(int limit);

  /// No description provided for @aiModelOutputUsage.
  ///
  /// In en, this message translates to:
  /// **'Output reported by the model: {used} tokens (requested limit: {limit})'**
  String aiModelOutputUsage(int used, int limit);

  /// No description provided for @aiCompactionCancelledStatus.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get aiCompactionCancelledStatus;

  /// No description provided for @aiContextNoCompaction.
  ///
  /// In en, this message translates to:
  /// **'No record available'**
  String get aiContextNoCompaction;

  /// No description provided for @aiContextCompacting.
  ///
  /// In en, this message translates to:
  /// **'Compacting context…'**
  String get aiContextCompacting;

  /// No description provided for @aiCancelCompaction.
  ///
  /// In en, this message translates to:
  /// **'Cancel compaction'**
  String get aiCancelCompaction;

  /// No description provided for @aiCompactionCancelHint.
  ///
  /// In en, this message translates to:
  /// **'Right-click to cancel compaction'**
  String get aiCompactionCancelHint;

  /// No description provided for @agentStorageCleanFailed.
  ///
  /// In en, this message translates to:
  /// **'Clean-up failed. Please try again later.'**
  String get agentStorageCleanFailed;

  /// No description provided for @agentStorageCleanNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing to clean up.'**
  String get agentStorageCleanNothing;

  /// No description provided for @agentStorageCleanResult.
  ///
  /// In en, this message translates to:
  /// **'Removed {count} leftover items and freed {size}.'**
  String agentStorageCleanResult(int count, String size);

  /// No description provided for @agentStorageCleanSpaceResult.
  ///
  /// In en, this message translates to:
  /// **'Storage organized. Freed {size}.'**
  String agentStorageCleanSpaceResult(String size);

  /// No description provided for @agentStoragePackageType.
  ///
  /// In en, this message translates to:
  /// **'LilygoBox data package (.tar.zst)'**
  String get agentStoragePackageType;

  /// No description provided for @agentStorageCompact.
  ///
  /// In en, this message translates to:
  /// **'Compact context'**
  String get agentStorageCompact;

  /// No description provided for @agentStorageUpdatedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} updated'**
  String agentStorageUpdatedCount(int count);

  /// No description provided for @agentStorageMergedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} merged'**
  String agentStorageMergedCount(int count);

  /// No description provided for @agentStorageSearchCount.
  ///
  /// In en, this message translates to:
  /// **'{count} additional searches'**
  String agentStorageSearchCount(int count);

  /// No description provided for @agentStorageReturnedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} returned'**
  String agentStorageReturnedCount(int count);

  /// No description provided for @agentStorageReadMore.
  ///
  /// In en, this message translates to:
  /// **'Read more memories'**
  String get agentStorageReadMore;

  /// No description provided for @agentStorageActiveSearch.
  ///
  /// In en, this message translates to:
  /// **'Search memories'**
  String get agentStorageActiveSearch;

  /// No description provided for @agentStorageContinueSearch.
  ///
  /// In en, this message translates to:
  /// **'Retrieve memories for continued task'**
  String get agentStorageContinueSearch;

  /// No description provided for @agentStorageRetrieving.
  ///
  /// In en, this message translates to:
  /// **'Retrieve memories'**
  String get agentStorageRetrieving;

  /// No description provided for @agentStorageAddedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} added'**
  String agentStorageAddedCount(int count);

  /// No description provided for @agentStorageUnchanged.
  ///
  /// In en, this message translates to:
  /// **'No changes'**
  String get agentStorageUnchanged;

  /// No description provided for @agentStorageAddedEntries.
  ///
  /// In en, this message translates to:
  /// **'Added memories'**
  String get agentStorageAddedEntries;

  /// No description provided for @agentStorageUpdatedEntries.
  ///
  /// In en, this message translates to:
  /// **'Updated memories'**
  String get agentStorageUpdatedEntries;

  /// No description provided for @agentStorageDeletedEntries.
  ///
  /// In en, this message translates to:
  /// **'Deleted memories'**
  String get agentStorageDeletedEntries;

  /// No description provided for @agentStorageOldContent.
  ///
  /// In en, this message translates to:
  /// **'Previous content'**
  String get agentStorageOldContent;

  /// No description provided for @agentStorageNewContent.
  ///
  /// In en, this message translates to:
  /// **'New content'**
  String get agentStorageNewContent;

  /// No description provided for @agentStorageSavedLabel.
  ///
  /// In en, this message translates to:
  /// **'Memory saved'**
  String get agentStorageSavedLabel;

  /// No description provided for @agentStorageDeletedLabel.
  ///
  /// In en, this message translates to:
  /// **'Memory deleted'**
  String get agentStorageDeletedLabel;

  /// No description provided for @agentStorageUsedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} used'**
  String agentStorageUsedCount(int count);

  /// No description provided for @agentStorageNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get agentStorageNoMatches;

  /// No description provided for @agentStorageMatches.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 match} other{{count} matches}}'**
  String agentStorageMatches(int count);

  /// No description provided for @agentStorageSaving.
  ///
  /// In en, this message translates to:
  /// **'Save memory'**
  String get agentStorageSaving;

  /// No description provided for @agentStorageDeleting.
  ///
  /// In en, this message translates to:
  /// **'Delete memory'**
  String get agentStorageDeleting;

  /// No description provided for @agentStorageMemoryEnabled.
  ///
  /// In en, this message translates to:
  /// **'Retrieve memories every turn'**
  String get agentStorageMemoryEnabled;

  /// No description provided for @agentStorageMemoryHint.
  ///
  /// In en, this message translates to:
  /// **'Automatically retrieve relevant memories before each turn. When off, the agent can still search, save, or delete memories when asked.'**
  String get agentStorageMemoryHint;

  /// No description provided for @agentStorageUsage.
  ///
  /// In en, this message translates to:
  /// **'Local storage usage'**
  String get agentStorageUsage;

  /// No description provided for @agentStorageSpeechCategory.
  ///
  /// In en, this message translates to:
  /// **'Voice models'**
  String get agentStorageSpeechCategory;

  /// No description provided for @agentStorageUsageLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading local storage usage…'**
  String get agentStorageUsageLoading;

  /// No description provided for @agentStorageSearch.
  ///
  /// In en, this message translates to:
  /// **'Search memories'**
  String get agentStorageSearch;

  /// No description provided for @agentStorageNoAgent.
  ///
  /// In en, this message translates to:
  /// **'Select an agent first.'**
  String get agentStorageNoAgent;

  /// No description provided for @agentStorageBusy.
  ///
  /// In en, this message translates to:
  /// **'Stop the selected agents before importing or deleting their data.'**
  String get agentStorageBusy;

  /// No description provided for @agentMemoryDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Identical — skip'**
  String get agentMemoryDuplicate;

  /// No description provided for @agentMemoryConflict.
  ///
  /// In en, this message translates to:
  /// **'Different versions of the same memory'**
  String get agentMemoryConflict;

  /// No description provided for @agentMemoryNew.
  ///
  /// In en, this message translates to:
  /// **'New memory'**
  String get agentMemoryNew;

  /// No description provided for @agentMemorySkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get agentMemorySkip;

  /// No description provided for @agentMemoryBoth.
  ///
  /// In en, this message translates to:
  /// **'Keep both'**
  String get agentMemoryBoth;

  /// No description provided for @agentMemoryReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace existing'**
  String get agentMemoryReplace;

  /// No description provided for @agentMemoryIncoming.
  ///
  /// In en, this message translates to:
  /// **'Incoming content (editable)'**
  String get agentMemoryIncoming;

  /// No description provided for @agentMemoryExisting.
  ///
  /// In en, this message translates to:
  /// **'Existing content'**
  String get agentMemoryExisting;

  /// No description provided for @agentMemoryReview.
  ///
  /// In en, this message translates to:
  /// **'Review memories'**
  String get agentMemoryReview;

  /// No description provided for @agentStorageEditMemory.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get agentStorageEditMemory;

  /// No description provided for @agentStorageCopyMemoryId.
  ///
  /// In en, this message translates to:
  /// **'Copy memory ID'**
  String get agentStorageCopyMemoryId;

  /// No description provided for @cardSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get cardSelect;

  /// No description provided for @cardDeselect.
  ///
  /// In en, this message translates to:
  /// **'Deselect'**
  String get cardDeselect;

  /// No description provided for @settingsDeleteSelected.
  ///
  /// In en, this message translates to:
  /// **'Delete selected ({count})'**
  String settingsDeleteSelected(int count);

  /// No description provided for @aiDeleteServicesMessage.
  ///
  /// In en, this message translates to:
  /// **'Remove the selected model services and their locally stored API keys? Existing chat history is kept.'**
  String get aiDeleteServicesMessage;

  /// No description provided for @cardSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get cardSelectAll;

  /// Label before the separately selectable memory ID in the editor.
  ///
  /// In en, this message translates to:
  /// **'Memory ID:'**
  String get agentStorageMemoryIdLabel;

  /// No description provided for @agentStorageMemoryId.
  ///
  /// In en, this message translates to:
  /// **'Memory ID: {id}'**
  String agentStorageMemoryId(String id);

  /// No description provided for @agentStorageClean.
  ///
  /// In en, this message translates to:
  /// **'Free up storage space'**
  String get agentStorageClean;

  /// No description provided for @agentStorageCleanHint.
  ///
  /// In en, this message translates to:
  /// **'Remove leftover files now to free up storage space. Chats, memories and recycle bin contents are kept.'**
  String get agentStorageCleanHint;

  /// No description provided for @agentStorageContextBudget.
  ///
  /// In en, this message translates to:
  /// **'Context budget'**
  String get agentStorageContextBudget;

  /// No description provided for @agentStorageContextHint.
  ///
  /// In en, this message translates to:
  /// **'Budget × percentage = automatic compaction threshold. Press Enter or leave the field to save. Refer to the provider’s model capacity and leave room for the full request.'**
  String get agentStorageContextHint;

  /// No description provided for @agentStorageArchived.
  ///
  /// In en, this message translates to:
  /// **'Archived scope'**
  String get agentStorageArchived;

  /// No description provided for @agentStorageFailure.
  ///
  /// In en, this message translates to:
  /// **'Operation failed. Check the file or storage permissions.'**
  String get agentStorageFailure;

  /// No description provided for @agentStorageImportAgentsRunning.
  ///
  /// In en, this message translates to:
  /// **'Stop running agents before importing.'**
  String get agentStorageImportAgentsRunning;

  /// No description provided for @agentStorageSensitiveHint.
  ///
  /// In en, this message translates to:
  /// **'Packages contain the selected conversations, context or long-term memory text, but no API keys. Keep them private.'**
  String get agentStorageSensitiveHint;

  /// No description provided for @aiServiceRequiredLabel.
  ///
  /// In en, this message translates to:
  /// **'{label} (required)'**
  String aiServiceRequiredLabel(String label);

  /// No description provided for @aiServiceNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a service name.'**
  String get aiServiceNameRequired;

  /// No description provided for @aiServiceAddressRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter an API address.'**
  String get aiServiceAddressRequired;

  /// No description provided for @aiServiceAddressInvalidHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid HTTP or HTTPS address, such as https://api.example.com/v1, without credentials, query parameters, or a fragment.'**
  String get aiServiceAddressInvalidHint;

  /// No description provided for @aiServiceKeyRequiredHint.
  ///
  /// In en, this message translates to:
  /// **'Enter an API key. A new key is required when changing the provider or address origin.'**
  String get aiServiceKeyRequiredHint;

  /// No description provided for @aiServiceModelsRequiredHint.
  ///
  /// In en, this message translates to:
  /// **'Enter at least one model ID.'**
  String get aiServiceModelsRequiredHint;

  /// No description provided for @aiTopologyModelsRequired.
  ///
  /// In en, this message translates to:
  /// **'Select an execution model and an available model for each auxiliary feature that does not follow it.'**
  String get aiTopologyModelsRequired;

  /// No description provided for @agentStorageTokens.
  ///
  /// In en, this message translates to:
  /// **'Current context usage: about {count} tokens'**
  String agentStorageTokens(int count);

  /// No description provided for @agentStorageExportTab.
  ///
  /// In en, this message translates to:
  /// **'Export data'**
  String get agentStorageExportTab;

  /// No description provided for @agentStorageImportAgents.
  ///
  /// In en, this message translates to:
  /// **'Import data'**
  String get agentStorageImportAgents;

  /// No description provided for @agentStorageImportTab.
  ///
  /// In en, this message translates to:
  /// **'Import data'**
  String get agentStorageImportTab;

  /// No description provided for @agentStoragePackageKind.
  ///
  /// In en, this message translates to:
  /// **'Export contents'**
  String get agentStoragePackageKind;

  /// No description provided for @agentStoragePackageKindHint.
  ///
  /// In en, this message translates to:
  /// **'Choose the contents to export as one .tar.zst file.'**
  String get agentStoragePackageKindHint;

  /// No description provided for @agentStorageMemoryPackage.
  ///
  /// In en, this message translates to:
  /// **'Long-term memory package'**
  String get agentStorageMemoryPackage;

  /// No description provided for @agentStorageChatPackage.
  ///
  /// In en, this message translates to:
  /// **'Conversation and context package'**
  String get agentStorageChatPackage;

  /// No description provided for @agentStorageAgentPackage.
  ///
  /// In en, this message translates to:
  /// **'Agent package'**
  String get agentStorageAgentPackage;

  /// No description provided for @agentStorageWorkflowPackage.
  ///
  /// In en, this message translates to:
  /// **'Workflow package'**
  String get agentStorageWorkflowPackage;

  /// No description provided for @agentStorageBackupPackage.
  ///
  /// In en, this message translates to:
  /// **'Complete data package'**
  String get agentStorageBackupPackage;

  /// No description provided for @agentStorageMemoryPackageHint.
  ///
  /// In en, this message translates to:
  /// **'Export the selected agent’s long-term memories. Import them into another agent.'**
  String get agentStorageMemoryPackageHint;

  /// No description provided for @agentStorageChatPackageHint.
  ///
  /// In en, this message translates to:
  /// **'Export the selected agent’s chat history, context and compaction summary, activity records, attachments, and model, compaction, and approval settings. Does not include long-term memories.'**
  String get agentStorageChatPackageHint;

  /// No description provided for @agentStorageAgentPackageHint.
  ///
  /// In en, this message translates to:
  /// **'Export one agent’s name, model selections, approval settings, chat, context, long-term memories, and attachments. Optionally include its children.'**
  String get agentStorageAgentPackageHint;

  /// No description provided for @agentStorageWorkflowPackageHint.
  ///
  /// In en, this message translates to:
  /// **'Export all agents with their model selections, approval settings, chats, context, long-term memories, attachments, connections, and canvas layout.'**
  String get agentStorageWorkflowPackageHint;

  /// No description provided for @agentStorageBackupPackageHint.
  ///
  /// In en, this message translates to:
  /// **'Includes the workflow and the conversations, attachments and memories in the recycle bin.'**
  String get agentStorageBackupPackageHint;

  /// No description provided for @agentStorageIncludeChildren.
  ///
  /// In en, this message translates to:
  /// **'Include child agents'**
  String get agentStorageIncludeChildren;

  /// No description provided for @agentStorageIncludeChildrenDescription.
  ///
  /// In en, this message translates to:
  /// **'When enabled, the full data package also includes all descendants of the selected agent.'**
  String get agentStorageIncludeChildrenDescription;

  /// No description provided for @agentStorageChooseAgent.
  ///
  /// In en, this message translates to:
  /// **'Choose an agent to export'**
  String get agentStorageChooseAgent;

  /// No description provided for @agentStorageNoExportAgents.
  ///
  /// In en, this message translates to:
  /// **'No agents available to export'**
  String get agentStorageNoExportAgents;

  /// No description provided for @agentStorageNoManagedAgents.
  ///
  /// In en, this message translates to:
  /// **'No agents available to manage'**
  String get agentStorageNoManagedAgents;

  /// No description provided for @agentStorageNoExportWorkflow.
  ///
  /// In en, this message translates to:
  /// **'No agent workflow available to export'**
  String get agentStorageNoExportWorkflow;

  /// No description provided for @agentStorageMemoryDestination.
  ///
  /// In en, this message translates to:
  /// **'Where to import long-term memories'**
  String get agentStorageMemoryDestination;

  /// No description provided for @agentStorageMemoryDestinationHint.
  ///
  /// In en, this message translates to:
  /// **'Choose an existing agent, or create a main agent for these long-term memories.'**
  String get agentStorageMemoryDestinationHint;

  /// No description provided for @agentStorageExportTarget.
  ///
  /// In en, this message translates to:
  /// **'Export target'**
  String get agentStorageExportTarget;

  /// No description provided for @agentStorageExportTargetHint.
  ///
  /// In en, this message translates to:
  /// **'Choose an agent or the agent workflow, then select what to export.'**
  String get agentStorageExportTargetHint;

  /// No description provided for @agentStorageChooseExportTarget.
  ///
  /// In en, this message translates to:
  /// **'Choose what to export'**
  String get agentStorageChooseExportTarget;

  /// No description provided for @agentStorageAgentTarget.
  ///
  /// In en, this message translates to:
  /// **'Agent'**
  String get agentStorageAgentTarget;

  /// No description provided for @agentStorageIncludeArchived.
  ///
  /// In en, this message translates to:
  /// **'Include agents in the recycle bin'**
  String get agentStorageIncludeArchived;

  /// No description provided for @agentRecycleSearch.
  ///
  /// In en, this message translates to:
  /// **'Search agents'**
  String get agentRecycleSearch;

  /// No description provided for @agentRecycleBin.
  ///
  /// In en, this message translates to:
  /// **'Recycle bin'**
  String get agentRecycleBin;

  /// No description provided for @agentRecycleHint.
  ///
  /// In en, this message translates to:
  /// **'Restore or permanently delete removed agents.'**
  String get agentRecycleHint;

  /// No description provided for @agentRecycleRetention.
  ///
  /// In en, this message translates to:
  /// **'Automatically delete'**
  String get agentRecycleRetention;

  /// No description provided for @agentRecycleDays7.
  ///
  /// In en, this message translates to:
  /// **'After 7 days'**
  String get agentRecycleDays7;

  /// No description provided for @agentRecycleDays30.
  ///
  /// In en, this message translates to:
  /// **'After 30 days'**
  String get agentRecycleDays30;

  /// No description provided for @agentRecycleDays90.
  ///
  /// In en, this message translates to:
  /// **'After 90 days'**
  String get agentRecycleDays90;

  /// No description provided for @agentRecycleNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get agentRecycleNever;

  /// No description provided for @agentRecycleEmpty.
  ///
  /// In en, this message translates to:
  /// **'The recycle bin is empty'**
  String get agentRecycleEmpty;

  /// No description provided for @agentRecycleRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get agentRecycleRestore;

  /// No description provided for @agentRecycleRestoring.
  ///
  /// In en, this message translates to:
  /// **'Restoring agents…'**
  String get agentRecycleRestoring;

  /// No description provided for @agentRecycleRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Restore failed. You can try again from the recycle bin.'**
  String get agentRecycleRestoreFailed;

  /// No description provided for @agentRecycleDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get agentRecycleDelete;

  /// No description provided for @agentRecycleRestoreAll.
  ///
  /// In en, this message translates to:
  /// **'Restore all'**
  String get agentRecycleRestoreAll;

  /// No description provided for @agentRecycleRestoreAllConfirm.
  ///
  /// In en, this message translates to:
  /// **'Restore all {count, plural, =1{1 agent} other{{count} agents}} in the recycle bin?'**
  String agentRecycleRestoreAllConfirm(int count);

  /// No description provided for @agentRecycleEmptyAction.
  ///
  /// In en, this message translates to:
  /// **'Empty all'**
  String get agentRecycleEmptyAction;

  /// No description provided for @agentRecycleDeleteHint.
  ///
  /// In en, this message translates to:
  /// **'Conversations, attachments and memories will be permanently deleted. This cannot be undone.'**
  String get agentRecycleDeleteHint;

  /// No description provided for @agentRecycleRestoreHint.
  ///
  /// In en, this message translates to:
  /// **'The original ID, conversation and memory are preserved. If the parent no longer exists, the agent is restored as a main agent. Permissions must be granted again. Expired items are removed at the next startup if the app is closed.'**
  String get agentRecycleRestoreHint;

  /// No description provided for @agentRecycleDeletedAt.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get agentRecycleDeletedAt;

  /// No description provided for @agentRecycleExpiresAt.
  ///
  /// In en, this message translates to:
  /// **'Expires'**
  String get agentRecycleExpiresAt;

  /// No description provided for @agentRecycleRetentionConfirm.
  ///
  /// In en, this message translates to:
  /// **'Changing retention permanently deletes any agents that have already expired. Continue?'**
  String get agentRecycleRetentionConfirm;

  /// No description provided for @agentTopologyHintSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Ctrl + A · Select all agents and connections'**
  String get agentTopologyHintSelectAll;

  /// No description provided for @agentTopologyHintCopy.
  ///
  /// In en, this message translates to:
  /// **'Ctrl + C · Copy agents or workflow'**
  String get agentTopologyHintCopy;

  /// No description provided for @agentTopologyHintPaste.
  ///
  /// In en, this message translates to:
  /// **'Ctrl + V · Paste agents or workflow'**
  String get agentTopologyHintPaste;

  /// No description provided for @agentTopologyHintUndo.
  ///
  /// In en, this message translates to:
  /// **'Ctrl + Z · Undo'**
  String get agentTopologyHintUndo;

  /// No description provided for @agentTopologyHintRedo.
  ///
  /// In en, this message translates to:
  /// **'Ctrl + Y · Redo'**
  String get agentTopologyHintRedo;

  /// No description provided for @agentTopologyHintDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete · Delete selected content'**
  String get agentTopologyHintDelete;

  /// No description provided for @agentTopologyHintEscape.
  ///
  /// In en, this message translates to:
  /// **'Esc · Clear selection or connection'**
  String get agentTopologyHintEscape;

  /// No description provided for @agentTopologyHintBoxSelect.
  ///
  /// In en, this message translates to:
  /// **'Left-drag · Select agents and connections'**
  String get agentTopologyHintBoxSelect;

  /// No description provided for @agentTopologyHintPan.
  ///
  /// In en, this message translates to:
  /// **'Wheel / Shift + wheel · Pan canvas'**
  String get agentTopologyHintPan;

  /// No description provided for @agentTopologyHintZoom.
  ///
  /// In en, this message translates to:
  /// **'Ctrl + wheel · Zoom canvas'**
  String get agentTopologyHintZoom;

  /// No description provided for @agentStorageWorkflowCategory.
  ///
  /// In en, this message translates to:
  /// **'Workflow'**
  String get agentStorageWorkflowCategory;

  /// No description provided for @agentStorageContextUsage.
  ///
  /// In en, this message translates to:
  /// **'Current context'**
  String get agentStorageContextUsage;

  /// No description provided for @agentStorageContextUsageHint.
  ///
  /// In en, this message translates to:
  /// **'Local estimate of chat history, excluding the full request’s system instructions, tool definitions and retrieved memories.'**
  String get agentStorageContextUsageHint;

  /// No description provided for @agentStorageContextInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number greater than 0.'**
  String get agentStorageContextInvalid;

  /// No description provided for @agentStorageCompactHint.
  ///
  /// In en, this message translates to:
  /// **'Summarize older conversation for future requests. Original conversations and attachments are retained.'**
  String get agentStorageCompactHint;

  /// No description provided for @agentStorageCompactionModel.
  ///
  /// In en, this message translates to:
  /// **'Context compaction model'**
  String get agentStorageCompactionModel;

  /// No description provided for @agentStorageCompactionModelHint.
  ///
  /// In en, this message translates to:
  /// **'Applies to automatic and manual compaction. By default, uses the current chat model and its reasoning effort.'**
  String get agentStorageCompactionModelHint;

  /// No description provided for @agentStorageMemoryModel.
  ///
  /// In en, this message translates to:
  /// **'Memory consolidation model'**
  String get agentStorageMemoryModel;

  /// No description provided for @agentStorageMemoryModelHint.
  ///
  /// In en, this message translates to:
  /// **'Used to check, update and consolidate durable memories after each turn. By default, it uses the current chat model and its reasoning effort.'**
  String get agentStorageMemoryModelHint;

  /// No description provided for @agentStorageCompactNow.
  ///
  /// In en, this message translates to:
  /// **'Compact now'**
  String get agentStorageCompactNow;

  /// No description provided for @agentStorageChatDataTitle.
  ///
  /// In en, this message translates to:
  /// **'Conversation and context'**
  String get agentStorageChatDataTitle;

  /// No description provided for @agentStorageContextPercent.
  ///
  /// In en, this message translates to:
  /// **'Compaction trigger'**
  String get agentStorageContextPercent;

  /// No description provided for @agentStorageContextTriggerTokens.
  ///
  /// In en, this message translates to:
  /// **'Automatic compaction threshold: {count} tokens (estimated)'**
  String agentStorageContextTriggerTokens(int count);

  /// No description provided for @agentStorageContextPercentInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole percentage from 1 to 100.'**
  String get agentStorageContextPercentInvalid;

  /// No description provided for @agentStorageContextPercentWarning.
  ///
  /// In en, this message translates to:
  /// **'A high percentage may leave too little room for new messages, tools and responses. Compact before the context window is full.'**
  String get agentStorageContextPercentWarning;

  /// No description provided for @agentTopologyZoomPercentage.
  ///
  /// In en, this message translates to:
  /// **'Zoom percentage'**
  String get agentTopologyZoomPercentage;

  /// No description provided for @agentTopologyControlHints.
  ///
  /// In en, this message translates to:
  /// **'Ctrl + A Select all · Ctrl + C Copy · Ctrl + V Paste · Ctrl + Z Undo · Ctrl + Y Redo · Ctrl + Wheel Zoom'**
  String get agentTopologyControlHints;

  /// No description provided for @agentTopologyShiftHints.
  ///
  /// In en, this message translates to:
  /// **'Shift + Wheel Pan horizontally · Shift + Click / Drag Add to selection · Ctrl + Shift + Z Redo'**
  String get agentTopologyShiftHints;

  /// No description provided for @agentTopologySpaceHints.
  ///
  /// In en, this message translates to:
  /// **'Space + Left drag Pan canvas'**
  String get agentTopologySpaceHints;

  /// No description provided for @agentStorageDatabaseLocation.
  ///
  /// In en, this message translates to:
  /// **'Agent data directory (conversations, context and long-term memories)'**
  String get agentStorageDatabaseLocation;

  /// No description provided for @agentStorageChoosePackage.
  ///
  /// In en, this message translates to:
  /// **'Choose data package'**
  String get agentStorageChoosePackage;

  /// No description provided for @agentStorageImportAutoHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a .tar.zst package to detect its type, then review its contents before importing. Packages contain no API keys; keep them private.'**
  String get agentStorageImportAutoHint;

  /// No description provided for @agentStorageImportCreatesAgents.
  ///
  /// In en, this message translates to:
  /// **'New agents will receive new IDs. Existing agents will not be overwritten.'**
  String get agentStorageImportCreatesAgents;

  /// No description provided for @agentStorageImportMemoryCreatesAgent.
  ///
  /// In en, this message translates to:
  /// **'A new agent will be created with these long-term memories. Existing agents stay unchanged. The new agent will not run automatically; select a model to use it.'**
  String get agentStorageImportMemoryCreatesAgent;

  /// No description provided for @agentStorageImportedMemoryAgent.
  ///
  /// In en, this message translates to:
  /// **'Imported agent'**
  String get agentStorageImportedMemoryAgent;

  /// No description provided for @agentStorageImportMemoryMergeHint.
  ///
  /// In en, this message translates to:
  /// **'Long-term memories will be merged into the selected agent. Exact duplicates are skipped; conflicts can be reviewed before importing.'**
  String get agentStorageImportMemoryMergeHint;

  /// No description provided for @agentStorageImportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Data imported.'**
  String get agentStorageImportSuccess;

  /// No description provided for @agentStorageExportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Data exported.'**
  String get agentStorageExportSuccess;

  /// No description provided for @agentStorageTransferCancelled.
  ///
  /// In en, this message translates to:
  /// **'Operation cancelled.'**
  String get agentStorageTransferCancelled;

  /// No description provided for @agentStorageTransferTitle.
  ///
  /// In en, this message translates to:
  /// **'Processing data package'**
  String get agentStorageTransferTitle;

  /// No description provided for @agentStorageTransferPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing data'**
  String get agentStorageTransferPreparing;

  /// No description provided for @agentStorageTransferReading.
  ///
  /// In en, this message translates to:
  /// **'Reading package'**
  String get agentStorageTransferReading;

  /// No description provided for @agentStorageTransferCompressing.
  ///
  /// In en, this message translates to:
  /// **'Compressing data'**
  String get agentStorageTransferCompressing;

  /// No description provided for @agentStorageTransferDecompressing.
  ///
  /// In en, this message translates to:
  /// **'Decompressing data'**
  String get agentStorageTransferDecompressing;

  /// No description provided for @agentStorageTransferVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying package'**
  String get agentStorageTransferVerifying;

  /// No description provided for @agentStorageTransferAnalyzing.
  ///
  /// In en, this message translates to:
  /// **'Analyzing data'**
  String get agentStorageTransferAnalyzing;

  /// No description provided for @agentStorageTransferWriting.
  ///
  /// In en, this message translates to:
  /// **'Saving file'**
  String get agentStorageTransferWriting;

  /// No description provided for @agentStorageTransferCommitting.
  ///
  /// In en, this message translates to:
  /// **'Completing import'**
  String get agentStorageTransferCommitting;

  /// No description provided for @agentStorageTransferCancelling.
  ///
  /// In en, this message translates to:
  /// **'Cancelling'**
  String get agentStorageTransferCancelling;

  /// No description provided for @agentStorageTransferElapsed.
  ///
  /// In en, this message translates to:
  /// **'Elapsed {duration}'**
  String agentStorageTransferElapsed(String duration);

  /// No description provided for @agentStorageImportFile.
  ///
  /// In en, this message translates to:
  /// **'Data package'**
  String get agentStorageImportFile;

  /// No description provided for @agentStorageChangePackage.
  ///
  /// In en, this message translates to:
  /// **'Choose another package'**
  String get agentStorageChangePackage;

  /// No description provided for @agentStorageAutoMemoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Organize memories every turn'**
  String get agentStorageAutoMemoryTitle;

  /// No description provided for @agentStorageAutoMemoryHint.
  ///
  /// In en, this message translates to:
  /// **'After each completed turn, select useful lasting information in the background, compare it with existing memories, and add, update or merge automatic memories.'**
  String get agentStorageAutoMemoryHint;

  /// No description provided for @agentStorageOrganizing.
  ///
  /// In en, this message translates to:
  /// **'Organizing long-term memories'**
  String get agentStorageOrganizing;

  /// No description provided for @agentStorageOrganizeFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get agentStorageOrganizeFailed;

  /// No description provided for @agentStorageAutoMemoryAction.
  ///
  /// In en, this message translates to:
  /// **'Organize long-term memories'**
  String get agentStorageAutoMemoryAction;

  /// No description provided for @agentStorageAutoMemoryResult.
  ///
  /// In en, this message translates to:
  /// **'Saved {saved} long-term memories; skipped {duplicates} duplicates.'**
  String agentStorageAutoMemoryResult(int saved, int duplicates);

  /// No description provided for @agentStorageImportInvalidKind.
  ///
  /// In en, this message translates to:
  /// **'This package is not supported by this entry. Choose the appropriate long-term memory, agent or workflow package.'**
  String get agentStorageImportInvalidKind;

  /// No description provided for @agentStorageTransferFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Import or export failed'**
  String get agentStorageTransferFailedTitle;

  /// No description provided for @agentStorageInvalidPackage.
  ///
  /// In en, this message translates to:
  /// **'The package is invalid, damaged or unsupported. Select a valid data package.'**
  String get agentStorageInvalidPackage;

  /// No description provided for @agentStorageDeleteSelected.
  ///
  /// In en, this message translates to:
  /// **'Delete selected ({count})'**
  String agentStorageDeleteSelected(int count);

  /// No description provided for @agentStorageRestoreSelected.
  ///
  /// In en, this message translates to:
  /// **'Restore selected ({count})'**
  String agentStorageRestoreSelected(int count);

  /// No description provided for @agentStorageDeleteSelectedHint.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete the {count} selected long-term memories? This cannot be undone.'**
  String agentStorageDeleteSelectedHint(int count);

  /// No description provided for @agentRecycleDeleteSelectedHint.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete the {count} selected agents and their chat history, context, and long-term memories? This cannot be undone.'**
  String agentRecycleDeleteSelectedHint(int count);

  /// No description provided for @agentRecycleDeleteSelected.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete selected ({count})'**
  String agentRecycleDeleteSelected(int count);

  /// No description provided for @agentRecycleRemainingDays.
  ///
  /// In en, this message translates to:
  /// **'Automatically deletes in {count} days'**
  String agentRecycleRemainingDays(int count);

  /// No description provided for @agentRecycleRemainingHours.
  ///
  /// In en, this message translates to:
  /// **'Automatically deletes in {count} hours'**
  String agentRecycleRemainingHours(int count);

  /// No description provided for @agentRecycleRemainingMinutes.
  ///
  /// In en, this message translates to:
  /// **'Automatically deletes in {count} minutes'**
  String agentRecycleRemainingMinutes(int count);

  /// No description provided for @agentRecyclePendingDeletion.
  ///
  /// In en, this message translates to:
  /// **'Pending automatic deletion'**
  String get agentRecyclePendingDeletion;

  /// No description provided for @agentMemoryAdd.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get agentMemoryAdd;

  /// No description provided for @agentMemoryEmptyContent.
  ///
  /// In en, this message translates to:
  /// **'Memory content cannot be empty.'**
  String get agentMemoryEmptyContent;

  /// No description provided for @agentStorageNewAgent.
  ///
  /// In en, this message translates to:
  /// **'New agent'**
  String get agentStorageNewAgent;

  /// No description provided for @aiAgentTopologyQuery.
  ///
  /// In en, this message translates to:
  /// **'Read agent topology'**
  String get aiAgentTopologyQuery;

  /// No description provided for @aiLeadershipTransfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer leadership'**
  String get aiLeadershipTransfer;

  /// No description provided for @aiLeadershipUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo leadership transfer'**
  String get aiLeadershipUndo;

  /// No description provided for @aiTimerStart.
  ///
  /// In en, this message translates to:
  /// **'Start timer'**
  String get aiTimerStart;

  /// No description provided for @aiTimerQuery.
  ///
  /// In en, this message translates to:
  /// **'Check timer status'**
  String get aiTimerQuery;

  /// No description provided for @aiTimerWait.
  ///
  /// In en, this message translates to:
  /// **'Wait for timer'**
  String get aiTimerWait;

  /// No description provided for @aiTimerCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel timer'**
  String get aiTimerCancel;

  /// No description provided for @speechTitle.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get speechTitle;

  /// No description provided for @speechDescription.
  ///
  /// In en, this message translates to:
  /// **'Offline speech recognition and synthesis'**
  String get speechDescription;

  /// No description provided for @speechLibraryTitle.
  ///
  /// In en, this message translates to:
  /// **'Voice model library'**
  String get speechLibraryTitle;

  /// No description provided for @speechLibraryDescription.
  ///
  /// In en, this message translates to:
  /// **'Local model packages · .tar.zst / .tar.bz2'**
  String get speechLibraryDescription;

  /// No description provided for @speechImport.
  ///
  /// In en, this message translates to:
  /// **'Import model'**
  String get speechImport;

  /// No description provided for @speechImported.
  ///
  /// In en, this message translates to:
  /// **'Voice models imported.'**
  String get speechImported;

  /// No description provided for @speechImportedCount.
  ///
  /// In en, this message translates to:
  /// **'Imported {count} voice models.'**
  String speechImportedCount(Object count);

  /// No description provided for @speechImportBatchPartial.
  ///
  /// In en, this message translates to:
  /// **'Imported {imported} voice models; {failed} failed: {detail}'**
  String speechImportBatchPartial(
    Object detail,
    Object failed,
    Object imported,
  );

  /// No description provided for @speechImportBatchFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to import {failed} voice models: {detail}'**
  String speechImportBatchFailed(Object detail, Object failed);

  /// No description provided for @speechArchiveTypes.
  ///
  /// In en, this message translates to:
  /// **'Voice model archives (.tar.zst, .tar.bz2)'**
  String get speechArchiveTypes;

  /// No description provided for @speechZstdType.
  ///
  /// In en, this message translates to:
  /// **'Voice model archive (.tar.zst)'**
  String get speechZstdType;

  /// No description provided for @speechExport.
  ///
  /// In en, this message translates to:
  /// **'Export model package'**
  String get speechExport;

  /// No description provided for @speechExportSelection.
  ///
  /// In en, this message translates to:
  /// **'Select the voice models to include in the package.'**
  String get speechExportSelection;

  /// No description provided for @speechExportSelected.
  ///
  /// In en, this message translates to:
  /// **'Export selected ({count})'**
  String speechExportSelected(int count);

  /// No description provided for @speechExported.
  ///
  /// In en, this message translates to:
  /// **'Voice models exported as a .tar.zst package.'**
  String get speechExported;

  /// No description provided for @speechExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export the voice models. Check the destination and free disk space.'**
  String get speechExportFailed;

  /// No description provided for @speechInvalidPackage.
  ///
  /// In en, this message translates to:
  /// **'This is not a readable voice model archive. Choose a .tar.zst or .tar.bz2 file.'**
  String get speechInvalidPackage;

  /// No description provided for @speechPackageTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The voice model archive or its contents exceed the size limit.'**
  String get speechPackageTooLarge;

  /// No description provided for @speechRecognition.
  ///
  /// In en, this message translates to:
  /// **'Speech recognition'**
  String get speechRecognition;

  /// No description provided for @speechRecognitionFormat.
  ///
  /// In en, this message translates to:
  /// **'Chinese–English Zipformer (2023-02-20, int8 encoder and joiner)'**
  String get speechRecognitionFormat;

  /// No description provided for @speechSynthesis.
  ///
  /// In en, this message translates to:
  /// **'Speech synthesis'**
  String get speechSynthesis;

  /// No description provided for @speechSynthesisFormat.
  ///
  /// In en, this message translates to:
  /// **'Chinese VITS (vits-zh-ll)'**
  String get speechSynthesisFormat;

  /// Subtitle for a Chinese VITS model card showing its purpose, format and available voice count.
  ///
  /// In en, this message translates to:
  /// **'Speech synthesis · Chinese VITS · {count, plural, one{1 voice} other{{count} voices}}'**
  String speechChineseVitsCardSubtitle(int count);

  /// Subtitle for a bilingual Zipformer model showing its purpose and format.
  ///
  /// In en, this message translates to:
  /// **'Speech recognition · Chinese–English Zipformer'**
  String get speechBilingualZipformerCardSubtitle;

  /// Technical model format in the voice model details
  ///
  /// In en, this message translates to:
  /// **'Model format: {format}'**
  String speechModelFormat(String format);

  /// No description provided for @speechImportedModels.
  ///
  /// In en, this message translates to:
  /// **'Imported voice models'**
  String get speechImportedModels;

  /// No description provided for @speechImportedModelsDescription.
  ///
  /// In en, this message translates to:
  /// **'Models available for offline recognition and synthesis.'**
  String get speechImportedModelsDescription;

  /// No description provided for @speechViewDetails.
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get speechViewDetails;

  /// No description provided for @speechUnavailableModel.
  ///
  /// In en, this message translates to:
  /// **'Model unavailable'**
  String get speechUnavailableModel;

  /// No description provided for @speechPreviewVoice.
  ///
  /// In en, this message translates to:
  /// **'Voice to preview'**
  String get speechPreviewVoice;

  /// No description provided for @speechPreviewVoiceDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose a voice to hear a sample. This does not change any agent’s settings.'**
  String get speechPreviewVoiceDescription;

  /// No description provided for @speechNoSynthesis.
  ///
  /// In en, this message translates to:
  /// **'No synthesis'**
  String get speechNoSynthesis;

  /// No description provided for @speechNoSynthesisSummary.
  ///
  /// In en, this message translates to:
  /// **'No reply playback'**
  String get speechNoSynthesisSummary;

  /// No description provided for @speechNoRecognition.
  ///
  /// In en, this message translates to:
  /// **'No recognition'**
  String get speechNoRecognition;

  /// No description provided for @speechNoRecognitionSummary.
  ///
  /// In en, this message translates to:
  /// **'Text input only'**
  String get speechNoRecognitionSummary;

  /// Button and dialog title for an agent's speech synthesis settings.
  ///
  /// In en, this message translates to:
  /// **'Speech synthesis settings'**
  String get speechSynthesisSettings;

  /// Button and dialog title for an agent's speech recognition settings.
  ///
  /// In en, this message translates to:
  /// **'Speech recognition settings'**
  String get speechRecognitionSettings;

  /// Field label for selecting the voice an agent uses to read replies.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get speechAgentVoiceLabel;

  /// Help text for the voice selection in an agent's speech synthesis settings.
  ///
  /// In en, this message translates to:
  /// **'The voice this agent uses to read replies aloud.'**
  String get speechAgentVoiceDescription;

  /// No description provided for @speechSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get speechSave;

  /// No description provided for @speechVoiceNumber.
  ///
  /// In en, this message translates to:
  /// **'Voice {number}'**
  String speechVoiceNumber(int number);

  /// No description provided for @speechNoModels.
  ///
  /// In en, this message translates to:
  /// **'No models imported'**
  String get speechNoModels;

  /// No description provided for @speechSearchModels.
  ///
  /// In en, this message translates to:
  /// **'Search voice models'**
  String get speechSearchModels;

  /// No description provided for @speechNoMatchingModels.
  ///
  /// In en, this message translates to:
  /// **'No matching voice models'**
  String get speechNoMatchingModels;

  /// No description provided for @speechLoading.
  ///
  /// In en, this message translates to:
  /// **'Working…'**
  String get speechLoading;

  /// No description provided for @speechPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get speechPreview;

  /// No description provided for @speechTestRecognition.
  ///
  /// In en, this message translates to:
  /// **'Test recognition'**
  String get speechTestRecognition;

  /// No description provided for @speechTestRecognitionDescription.
  ///
  /// In en, this message translates to:
  /// **'Audio is recorded and transcribed on this device.'**
  String get speechTestRecognitionDescription;

  /// Label and placeholder for the editable recognition test transcript.
  ///
  /// In en, this message translates to:
  /// **'Transcript'**
  String get speechTestTranscript;

  /// No description provided for @speechStartingRecording.
  ///
  /// In en, this message translates to:
  /// **'Starting microphone…'**
  String get speechStartingRecording;

  /// No description provided for @speechVoiceNamed.
  ///
  /// In en, this message translates to:
  /// **'Voice {number} · {name}'**
  String speechVoiceNamed(int number, String name);

  /// No description provided for @speechPreviewText.
  ///
  /// In en, this message translates to:
  /// **'你好，这是一段离线语音合成试听。'**
  String get speechPreviewText;

  /// No description provided for @speechStopPlayback.
  ///
  /// In en, this message translates to:
  /// **'Stop playback'**
  String get speechStopPlayback;

  /// No description provided for @speechPlayReply.
  ///
  /// In en, this message translates to:
  /// **'Read reply aloud'**
  String get speechPlayReply;

  /// No description provided for @speechSpokenReply.
  ///
  /// In en, this message translates to:
  /// **'Spoken line'**
  String get speechSpokenReply;

  /// No description provided for @speechStartRecording.
  ///
  /// In en, this message translates to:
  /// **'Start voice input'**
  String get speechStartRecording;

  /// No description provided for @speechStopRecording.
  ///
  /// In en, this message translates to:
  /// **'Stop recording'**
  String get speechStopRecording;

  /// No description provided for @speechTranscribing.
  ///
  /// In en, this message translates to:
  /// **'Finalizing transcript…'**
  String get speechTranscribing;

  /// No description provided for @speechDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}” from the library?'**
  String speechDeleteTitle(String name);

  /// No description provided for @speechDeleteDescription.
  ///
  /// In en, this message translates to:
  /// **'Deletion removes the selected models from the library. The original archives are kept.'**
  String get speechDeleteDescription;

  /// No description provided for @speechDeleteBoundDescription.
  ///
  /// In en, this message translates to:
  /// **'The agents below will stop using the models being deleted. Chat history, original archives, and any remaining voice bindings are kept.'**
  String get speechDeleteBoundDescription;

  /// No description provided for @speechDeleteModelsHeading.
  ///
  /// In en, this message translates to:
  /// **'Voice models to delete ({count})'**
  String speechDeleteModelsHeading(int count);

  /// No description provided for @speechDeleteBindingsChanged.
  ///
  /// In en, this message translates to:
  /// **'Voice bindings changed. Review the affected agents and confirm again.'**
  String get speechDeleteBindingsChanged;

  /// No description provided for @speechDeleteUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The voice model cannot be deleted right now. Try again shortly.'**
  String get speechDeleteUnavailable;

  /// No description provided for @speechEnableSynthesis.
  ///
  /// In en, this message translates to:
  /// **'Enable speech synthesis'**
  String get speechEnableSynthesis;

  /// No description provided for @speechAutoRead.
  ///
  /// In en, this message translates to:
  /// **'Auto-read replies'**
  String get speechAutoRead;

  /// No description provided for @speechAutoReadDescription.
  ///
  /// In en, this message translates to:
  /// **'Automatically play synthesized speech when assistant replies arrive.'**
  String get speechAutoReadDescription;

  /// No description provided for @speechEnableRecognition.
  ///
  /// In en, this message translates to:
  /// **'Enable speech recognition'**
  String get speechEnableRecognition;

  /// No description provided for @speechEnableEchoCancellation.
  ///
  /// In en, this message translates to:
  /// **'Echo cancellation (AEC)'**
  String get speechEnableEchoCancellation;

  /// No description provided for @speechEchoCancellationDescription.
  ///
  /// In en, this message translates to:
  /// **'Cancels speaker echo; enables WebRTC options below.'**
  String get speechEchoCancellationDescription;

  /// No description provided for @speechEchoCancellationMissingDll.
  ///
  /// In en, this message translates to:
  /// **'lilygo_aec3.dll not found; desktop echo cancellation is unavailable.'**
  String get speechEchoCancellationMissingDll;

  /// No description provided for @speechRequiresAec3Dll.
  ///
  /// In en, this message translates to:
  /// **'Requires lilygo_aec3.dll.'**
  String get speechRequiresAec3Dll;

  /// No description provided for @speechEnableHpf.
  ///
  /// In en, this message translates to:
  /// **'High-Pass Filter (HPF)'**
  String get speechEnableHpf;

  /// No description provided for @speechEnableHpfDescription.
  ///
  /// In en, this message translates to:
  /// **'Filters low-frequency rumble and plosives.'**
  String get speechEnableHpfDescription;

  /// No description provided for @speechEnableAgc2.
  ///
  /// In en, this message translates to:
  /// **'Auto Gain Control (AGC2)'**
  String get speechEnableAgc2;

  /// No description provided for @speechEnableAgc2Description.
  ///
  /// In en, this message translates to:
  /// **'Balances speaking volume for steadier recognition.'**
  String get speechEnableAgc2Description;

  /// No description provided for @speechEnableWebRtcNs.
  ///
  /// In en, this message translates to:
  /// **'Noise Suppression (WebRTC NS)'**
  String get speechEnableWebRtcNs;

  /// No description provided for @speechEnableWebRtcNsDescription.
  ///
  /// In en, this message translates to:
  /// **'Classic NS; keep off when GTCRN is enabled.'**
  String get speechEnableWebRtcNsDescription;

  /// No description provided for @speechEnableDenoise.
  ///
  /// In en, this message translates to:
  /// **'Noise suppression (GTCRN)'**
  String get speechEnableDenoise;

  /// No description provided for @speechEnableDenoiseDescription.
  ///
  /// In en, this message translates to:
  /// **'Neural denoising for complex background noise.'**
  String get speechEnableDenoiseDescription;

  /// No description provided for @speechContinuousRecognition.
  ///
  /// In en, this message translates to:
  /// **'Continuous conversation'**
  String get speechContinuousRecognition;

  /// No description provided for @speechContinuousRecognitionDescription.
  ///
  /// In en, this message translates to:
  /// **'Automatically start the next listening turn after recognition finishes.'**
  String get speechContinuousRecognitionDescription;

  /// No description provided for @speechVoiceInterrupt.
  ///
  /// In en, this message translates to:
  /// **'Interrupt playback by voice'**
  String get speechVoiceInterrupt;

  /// No description provided for @speechVoiceInterruptDescription.
  ///
  /// In en, this message translates to:
  /// **'Keep listening with acoustic echo cancellation during playback so you can interrupt by speaking; turn off if speaker echo persists.'**
  String get speechVoiceInterruptDescription;

  /// No description provided for @speechIdleTimeout.
  ///
  /// In en, this message translates to:
  /// **'Idle timeout'**
  String get speechIdleTimeout;

  /// No description provided for @speechIdleTimeoutDescription.
  ///
  /// In en, this message translates to:
  /// **'Automatically pause listening (or return to standby with wake words) after silence.'**
  String get speechIdleTimeoutDescription;

  /// No description provided for @speechIdleTimeoutDuration.
  ///
  /// In en, this message translates to:
  /// **'Idle timeout duration'**
  String get speechIdleTimeoutDuration;

  /// No description provided for @speechIdleTimeoutDurationDescription.
  ///
  /// In en, this message translates to:
  /// **'Automatically pause after this period of silence.'**
  String get speechIdleTimeoutDurationDescription;

  /// No description provided for @speechIdleTimeoutUnit.
  ///
  /// In en, this message translates to:
  /// **'sec'**
  String get speechIdleTimeoutUnit;

  /// No description provided for @speechSendSilence.
  ///
  /// In en, this message translates to:
  /// **'Auto-send pause'**
  String get speechSendSilence;

  /// No description provided for @speechSendSilenceDescription.
  ///
  /// In en, this message translates to:
  /// **'Wait this long after you stop speaking before sending (0.5 – 10.0 sec).'**
  String get speechSendSilenceDescription;

  /// No description provided for @speechMinTriggerLength.
  ///
  /// In en, this message translates to:
  /// **'Minimum trigger characters'**
  String get speechMinTriggerLength;

  /// No description provided for @speechMinTriggerLengthDescription.
  ///
  /// In en, this message translates to:
  /// **'Ignore shorter noise or fragments below this character count (1 – 10).'**
  String get speechMinTriggerLengthDescription;

  /// No description provided for @speechMinTriggerLengthUnit.
  ///
  /// In en, this message translates to:
  /// **'chars'**
  String get speechMinTriggerLengthUnit;

  /// No description provided for @speechMicGain.
  ///
  /// In en, this message translates to:
  /// **'Microphone gain'**
  String get speechMicGain;

  /// No description provided for @speechMicGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Amplify or attenuate microphone input volume (0.1x – 3.0x).'**
  String get speechMicGainDescription;

  /// No description provided for @speechSynthesisGain.
  ///
  /// In en, this message translates to:
  /// **'Speaker gain'**
  String get speechSynthesisGain;

  /// No description provided for @speechSynthesisGainDescription.
  ///
  /// In en, this message translates to:
  /// **'Amplify or attenuate speaker output volume (0.1x – 3.0x).'**
  String get speechSynthesisGainDescription;

  /// No description provided for @speechSynthesisSpeed.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get speechSynthesisSpeed;

  /// No description provided for @speechSynthesisSpeedDescription.
  ///
  /// In en, this message translates to:
  /// **'Adjust how fast replies are spoken (0.5x – 2.0x).'**
  String get speechSynthesisSpeedDescription;

  /// No description provided for @speechFallbackReadBody.
  ///
  /// In en, this message translates to:
  /// **'Read body if spoken line is missing'**
  String get speechFallbackReadBody;

  /// No description provided for @speechFallbackReadBodyDescription.
  ///
  /// In en, this message translates to:
  /// **'Extract and read plain text from the reply when the model omits a spoken line.'**
  String get speechFallbackReadBodyDescription;

  /// No description provided for @speechInterruptStopsGeneration.
  ///
  /// In en, this message translates to:
  /// **'Stop AI immediately on speech'**
  String get speechInterruptStopsGeneration;

  /// No description provided for @speechInterruptStopsGenerationDescription.
  ///
  /// In en, this message translates to:
  /// **'Stop ongoing AI generation as soon as you start speaking; otherwise steer after you finish.'**
  String get speechInterruptStopsGenerationDescription;

  /// No description provided for @speechWakeWords.
  ///
  /// In en, this message translates to:
  /// **'Wake words'**
  String get speechWakeWords;

  /// No description provided for @speechWakeWordsDescription.
  ///
  /// In en, this message translates to:
  /// **'Say any wake word to activate; leave empty to listen directly.'**
  String get speechWakeWordsDescription;

  /// No description provided for @speechWakeWordHint.
  ///
  /// In en, this message translates to:
  /// **'Add a wake word'**
  String get speechWakeWordHint;

  /// No description provided for @speechAddWakeWord.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get speechAddWakeWord;

  /// No description provided for @speechIncludeWakeWord.
  ///
  /// In en, this message translates to:
  /// **'Send wake word'**
  String get speechIncludeWakeWord;

  /// No description provided for @speechIncludeWakeWordDescription.
  ///
  /// In en, this message translates to:
  /// **'When on, keep and send the wake word even if spoken alone; when off, do not send the wake word (speaking it alone only wakes and waits).'**
  String get speechIncludeWakeWordDescription;

  /// No description provided for @speechStandbyListening.
  ///
  /// In en, this message translates to:
  /// **'Wake-word standby — tap to speak directly'**
  String get speechStandbyListening;

  /// No description provided for @speechContinuousListening.
  ///
  /// In en, this message translates to:
  /// **'Listening directly — tap to pause'**
  String get speechContinuousListening;

  /// No description provided for @speechListeningChip.
  ///
  /// In en, this message translates to:
  /// **'Listening'**
  String get speechListeningChip;

  /// No description provided for @speechStandbyChip.
  ///
  /// In en, this message translates to:
  /// **'Standby'**
  String get speechStandbyChip;

  /// No description provided for @speechPausedChip.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get speechPausedChip;

  /// No description provided for @speechPlaying.
  ///
  /// In en, this message translates to:
  /// **'Playing'**
  String get speechPlaying;

  /// No description provided for @speechInterruptAndListen.
  ///
  /// In en, this message translates to:
  /// **'Interrupt speech and listen'**
  String get speechInterruptAndListen;

  /// No description provided for @speechPauseListening.
  ///
  /// In en, this message translates to:
  /// **'Pause continuous listening'**
  String get speechPauseListening;

  /// No description provided for @speechResumeListening.
  ///
  /// In en, this message translates to:
  /// **'Paused — tap to resume listening'**
  String get speechResumeListening;

  /// No description provided for @speechSynthesisOptional.
  ///
  /// In en, this message translates to:
  /// **'Speech synthesis (optional)'**
  String get speechSynthesisOptional;

  /// No description provided for @speechSynthesisHelp.
  ///
  /// In en, this message translates to:
  /// **'Voice, auto-read, and spoken reply settings.'**
  String get speechSynthesisHelp;

  /// No description provided for @speechRecognitionOptional.
  ///
  /// In en, this message translates to:
  /// **'Speech recognition (optional)'**
  String get speechRecognitionOptional;

  /// No description provided for @speechRecognitionHelp.
  ///
  /// In en, this message translates to:
  /// **'Voice input, continuous conversation, and wake words.'**
  String get speechRecognitionHelp;

  /// No description provided for @speechUnsupportedModel.
  ///
  /// In en, this message translates to:
  /// **'The archive must contain exactly one supported voice model.'**
  String get speechUnsupportedModel;

  /// No description provided for @speechMissingFiles.
  ///
  /// In en, this message translates to:
  /// **'Model files are missing or unreadable. Check the original archive and import it again.'**
  String get speechMissingFiles;

  /// No description provided for @speechInvalidModel.
  ///
  /// In en, this message translates to:
  /// **'The voice model could not be loaded. Check the files and model version.'**
  String get speechInvalidModel;

  /// No description provided for @speechDuplicateModel.
  ///
  /// In en, this message translates to:
  /// **'This voice model is already in the library.'**
  String get speechDuplicateModel;

  /// No description provided for @speechStorageError.
  ///
  /// In en, this message translates to:
  /// **'Could not access the voice model library. Check local storage and try again.'**
  String get speechStorageError;

  /// No description provided for @speechEngineError.
  ///
  /// In en, this message translates to:
  /// **'The offline speech engine could not complete the request.'**
  String get speechEngineError;

  /// No description provided for @speechMicrophoneError.
  ///
  /// In en, this message translates to:
  /// **'Could not record from the default microphone. Check Windows microphone access and the input device.'**
  String get speechMicrophoneError;

  /// No description provided for @speechDeviceOfflineError.
  ///
  /// In en, this message translates to:
  /// **'Could not use the selected hardware device. Check that the device is online and connected.'**
  String get speechDeviceOfflineError;

  /// No description provided for @speechNoSpeech.
  ///
  /// In en, this message translates to:
  /// **'No speech was recognized. Try recording again.'**
  String get speechNoSpeech;

  /// No description provided for @speechPlaybackError.
  ///
  /// In en, this message translates to:
  /// **'Could not play audio. Check the default Windows output device.'**
  String get speechPlaybackError;

  /// No description provided for @speechHardware.
  ///
  /// In en, this message translates to:
  /// **'Hardware'**
  String get speechHardware;

  /// No description provided for @speechHardwareLocal.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get speechHardwareLocal;

  /// No description provided for @speechHardwareLocalDescription.
  ///
  /// In en, this message translates to:
  /// **'Use the computer microphone and speaker exclusively.'**
  String get speechHardwareLocalDescription;

  /// No description provided for @speechHardwareNone.
  ///
  /// In en, this message translates to:
  /// **'No hardware'**
  String get speechHardwareNone;

  /// No description provided for @speechHardwareNoneDescription.
  ///
  /// In en, this message translates to:
  /// **'Do not claim local audio hardware so other agents can use it.'**
  String get speechHardwareNoneDescription;

  /// No description provided for @speechHardwareOccupied.
  ///
  /// In en, this message translates to:
  /// **'In use'**
  String get speechHardwareOccupied;

  /// No description provided for @speechHardwareBusy.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get speechHardwareBusy;

  /// No description provided for @speechHardwareBusyNotice.
  ///
  /// In en, this message translates to:
  /// **'This device is in use by a running agent and cannot be taken over right now.'**
  String get speechHardwareBusyNotice;

  /// No description provided for @speechHardwareTakeoverTitle.
  ///
  /// In en, this message translates to:
  /// **'Take over hardware device?'**
  String get speechHardwareTakeoverTitle;

  /// No description provided for @speechHardwareTakeoverMessage.
  ///
  /// In en, this message translates to:
  /// **'This device is currently used by agent \"{name}\" (ID: {id}). Saving will release it from that agent and switch it to no device.'**
  String speechHardwareTakeoverMessage(String name, String id);

  /// No description provided for @speechHardwareTakeoverConfirm.
  ///
  /// In en, this message translates to:
  /// **'Take over'**
  String get speechHardwareTakeoverConfirm;

  /// No description provided for @speechHardwareOccupiedBy.
  ///
  /// In en, this message translates to:
  /// **'In use by {name}'**
  String speechHardwareOccupiedBy(String name);

  /// No description provided for @speechHardwareTooltip.
  ///
  /// In en, this message translates to:
  /// **'Audio hardware'**
  String get speechHardwareTooltip;

  /// No description provided for @speechHardwareOccupiedTooltip.
  ///
  /// In en, this message translates to:
  /// **'Local audio hardware is in use by {name}.'**
  String speechHardwareOccupiedTooltip(String name);

  /// No description provided for @speechHardwareOptional.
  ///
  /// In en, this message translates to:
  /// **'Audio hardware (optional)'**
  String get speechHardwareOptional;

  /// No description provided for @speechHardwareHelp.
  ///
  /// In en, this message translates to:
  /// **'Bind the computer microphone and speaker exclusively to this agent. While bound, other agents cannot use them.'**
  String get speechHardwareHelp;

  /// No description provided for @speechNoHardwareDevice.
  ///
  /// In en, this message translates to:
  /// **'Disabled · No device'**
  String get speechNoHardwareDevice;

  /// No description provided for @speechDefaultDevice.
  ///
  /// In en, this message translates to:
  /// **'Default device'**
  String get speechDefaultDevice;

  /// No description provided for @speechDefaultDeviceDescription.
  ///
  /// In en, this message translates to:
  /// **'Follow Windows default audio device.'**
  String get speechDefaultDeviceDescription;

  /// No description provided for @speechExternalDeviceLabel.
  ///
  /// In en, this message translates to:
  /// **'Device · {name}'**
  String speechExternalDeviceLabel(String name);

  /// No description provided for @speechExternalOfflineDeviceLabel.
  ///
  /// In en, this message translates to:
  /// **'Offline · Device · {name}'**
  String speechExternalOfflineDeviceLabel(String name);

  /// No description provided for @speechHardwareDeviceTitle.
  ///
  /// In en, this message translates to:
  /// **'Hardware device settings'**
  String get speechHardwareDeviceTitle;

  /// No description provided for @speechHardwareInputFieldTitle.
  ///
  /// In en, this message translates to:
  /// **'Microphone input device'**
  String get speechHardwareInputFieldTitle;

  /// No description provided for @speechHardwareInputFieldDescription.
  ///
  /// In en, this message translates to:
  /// **'Select the input hardware for speech recognition. Choosing \"Disabled · No device\" disables the microphone; choosing a specific device claims it exclusively.'**
  String get speechHardwareInputFieldDescription;

  /// No description provided for @speechHardwareOutputFieldTitle.
  ///
  /// In en, this message translates to:
  /// **'Speaker output device'**
  String get speechHardwareOutputFieldTitle;

  /// No description provided for @speechHardwareOutputFieldDescription.
  ///
  /// In en, this message translates to:
  /// **'Select the output hardware for speech synthesis. Choosing \"Disabled · No device\" disables speaker playback; choosing a specific device claims it exclusively.'**
  String get speechHardwareOutputFieldDescription;

  /// No description provided for @speechNoAudioDevicesFound.
  ///
  /// In en, this message translates to:
  /// **'No audio devices detected.'**
  String get speechNoAudioDevicesFound;

  /// No description provided for @speechRefreshDevices.
  ///
  /// In en, this message translates to:
  /// **'Refresh devices'**
  String get speechRefreshDevices;

  /// No description provided for @speechDisconnectedDevice.
  ///
  /// In en, this message translates to:
  /// **'Disconnected device'**
  String get speechDisconnectedDevice;

  /// No description provided for @speechDisconnectedNamedDevice.
  ///
  /// In en, this message translates to:
  /// **'Disconnected · {name}'**
  String speechDisconnectedNamedDevice(String name);

  /// No description provided for @aiMemoryStatusOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get aiMemoryStatusOn;

  /// No description provided for @aiMemoryStatusOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get aiMemoryStatusOff;

  /// No description provided for @aiMemorySavedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} saved'**
  String aiMemorySavedCount(int count);

  /// No description provided for @aiMemoryEnabledState.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get aiMemoryEnabledState;

  /// No description provided for @aiMemoryDisabledState.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get aiMemoryDisabledState;

  /// No description provided for @aiMemoryFollowChatModel.
  ///
  /// In en, this message translates to:
  /// **'Current model'**
  String get aiMemoryFollowChatModel;

  /// No description provided for @speechStreamingParaformerCardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Recognition · Streaming Paraformer'**
  String get speechStreamingParaformerCardSubtitle;

  /// No description provided for @speechSenseVoiceCardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Recognition · SenseVoice Offline'**
  String get speechSenseVoiceCardSubtitle;

  /// No description provided for @speechStreamingParaformerFormat.
  ///
  /// In en, this message translates to:
  /// **'Streaming Paraformer (encoder + decoder)'**
  String get speechStreamingParaformerFormat;

  /// No description provided for @speechSenseVoiceFormat.
  ///
  /// In en, this message translates to:
  /// **'SenseVoice Multi-language ASR'**
  String get speechSenseVoiceFormat;

  /// No description provided for @agentDeviceImagePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'[Image]'**
  String get agentDeviceImagePlaceholder;

  /// No description provided for @bleWifiConnectedLanUnreachableTitle.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi connected, unable to reach device'**
  String get bleWifiConnectedLanUnreachableTitle;

  /// No description provided for @bleWifiConnectedLanUnreachableDescription.
  ///
  /// In en, this message translates to:
  /// **'Your device is connected to Wi-Fi, but the app could not connect. This may be due to weak Wi-Fi signal, being on different local networks, or router client isolation. Check your network and try again.'**
  String get bleWifiConnectedLanUnreachableDescription;

  /// No description provided for @speechSupertonicCardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Synthesis · Supertonic ({voiceCount} voices)'**
  String speechSupertonicCardSubtitle(int voiceCount);

  /// No description provided for @speechPocketTtsCardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Synthesis · Pocket TTS ({voiceCount} voices)'**
  String speechPocketTtsCardSubtitle(int voiceCount);

  /// No description provided for @speechSupertonicFormat.
  ///
  /// In en, this message translates to:
  /// **'Supertonic TTS'**
  String get speechSupertonicFormat;

  /// No description provided for @speechPocketTtsFormat.
  ///
  /// In en, this message translates to:
  /// **'Pocket TTS'**
  String get speechPocketTtsFormat;

  /// No description provided for @speechEnglishPreviewText.
  ///
  /// In en, this message translates to:
  /// **'Hello, welcome to offline speech synthesis.'**
  String get speechEnglishPreviewText;

  /// No description provided for @speechDragModel.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder voice models'**
  String get speechDragModel;

  /// No description provided for @aiDragRoleplayCard.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder character cards'**
  String get aiDragRoleplayCard;

  /// No description provided for @aiServiceRateLimitsLabel.
  ///
  /// In en, this message translates to:
  /// **'Concurrency and RPM limits'**
  String get aiServiceRateLimitsLabel;

  /// No description provided for @aiServiceRateLimitsDescription.
  ///
  /// In en, this message translates to:
  /// **'Optional service-level limits. Leave blank for unlimited requests (uses adaptive concurrency by default).'**
  String get aiServiceRateLimitsDescription;

  /// No description provided for @aiServiceMaxConcurrencyLabel.
  ///
  /// In en, this message translates to:
  /// **'Max concurrency'**
  String get aiServiceMaxConcurrencyLabel;

  /// No description provided for @aiServiceRpmLimitLabel.
  ///
  /// In en, this message translates to:
  /// **'Requests per minute (RPM)'**
  String get aiServiceRpmLimitLabel;

  /// No description provided for @aiServiceLimitUnlimited.
  ///
  /// In en, this message translates to:
  /// **'Unlimited'**
  String get aiServiceLimitUnlimited;

  /// No description provided for @aiServiceLimitInvalidHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number between 1 and 1,000,000, or leave blank.'**
  String get aiServiceLimitInvalidHint;

  /// No description provided for @aiServiceMaxConcurrencySummary.
  ///
  /// In en, this message translates to:
  /// **'Max concurrency: {count}'**
  String aiServiceMaxConcurrencySummary(int count);

  /// No description provided for @aiServiceRpmLimitSummary.
  ///
  /// In en, this message translates to:
  /// **'RPM limit: {count}'**
  String aiServiceRpmLimitSummary(int count);

  /// No description provided for @aiFindInChatHint.
  ///
  /// In en, this message translates to:
  /// **'Find in chat'**
  String get aiFindInChatHint;

  /// No description provided for @aiFindMatchCase.
  ///
  /// In en, this message translates to:
  /// **'Match case'**
  String get aiFindMatchCase;

  /// No description provided for @aiFindWholeWord.
  ///
  /// In en, this message translates to:
  /// **'Match whole word'**
  String get aiFindWholeWord;

  /// No description provided for @aiFindRegex.
  ///
  /// In en, this message translates to:
  /// **'Use regular expression'**
  String get aiFindRegex;

  /// No description provided for @aiFindPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous match'**
  String get aiFindPrevious;

  /// No description provided for @aiFindNext.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get aiFindNext;

  /// No description provided for @aiFindClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get aiFindClose;

  /// No description provided for @aiFindResultCount.
  ///
  /// In en, this message translates to:
  /// **'{current} of {total}'**
  String aiFindResultCount(int current, int total);

  /// No description provided for @aiFindNoResults.
  ///
  /// In en, this message translates to:
  /// **'No results'**
  String get aiFindNoResults;

  /// No description provided for @aiFindInvalidRegex.
  ///
  /// In en, this message translates to:
  /// **'Invalid regex'**
  String get aiFindInvalidRegex;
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
