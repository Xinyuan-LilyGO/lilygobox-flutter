import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/app_info/app_update_provider.dart';
import 'package:lilygobox/core/app_info/app_update_service.dart';
import 'package:lilygobox/core/app_info/package_info_provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/widgets/action_button.dart';
import 'package:lilygobox/core/widgets/title_bar_icon_button.dart';
import 'package:lilygobox/features/settings/presentation/widgets/about_content.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:lilygobox/generated/l10n/app_localizations_zh.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  for (final failure in [
    AppUpdateFailureKind.integrity,
    AppUpdateFailureKind.network,
    AppUpdateFailureKind.installerNotFound,
    AppUpdateFailureKind.installerLaunch,
  ]) {
    testWidgets('application failure has one recovery action ($failure)', (
      tester,
    ) async {
      final theme = ThemeProvider();
      addTearDown(theme.dispose);
      final l10n = AppLocalizationsZh();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AppUpdateDialog(
            theme: theme.themeData,
            currentVersion: '1.0.0-beta.0',
            initialFailure: failure,
            initialUpdate: AppUpdate(
              version: '1.0.0-beta.1',
              fileName: 'test-missing-update.exe',
              downloadUrl: Uri.https('github.com', '/test.exe'),
              sizeBytes: 3,
              sha256: 'a' * 64,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (failure == AppUpdateFailureKind.installerLaunch) {
        expect(find.text(l10n.appUpdateInstallerLaunchFailure), findsOneWidget);
        expect(find.text(l10n.appUpdateDownloadFailure), findsNothing);
      }
      if (failure == AppUpdateFailureKind.installerNotFound) {
        expect(find.text(l10n.appUpdateInstallerNotFound), findsOneWidget);
      }
      expect(
        find.text(
          failure == AppUpdateFailureKind.integrity
              ? l10n.redownloadUpdate
              : l10n.retry,
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.downloadAppUpdate), findsNothing);
      expect(find.byType(AppActionButton), findsNWidgets(2));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('background download closes dialog while keeping provider progress', (
    tester,
  ) async {
    final theme = ThemeProvider();
    final packageInfo = PackageInfoProvider();
    final updates = AppUpdateProvider(packageInfo, autoCheck: false);
    addTearDown(() {
      updates.dispose();
      packageInfo.dispose();
      theme.dispose();
    });
    final l10n = AppLocalizationsZh();
    final sampleUpdate = AppUpdate(
      version: '1.0.0-beta.2',
      fileName: 'LilygoBox-setup.exe',
      downloadUrl: Uri.https('github.com', '/setup.exe'),
      sizeBytes: 1000,
      sha256: 'b' * 64,
    );
    updates.setDebugState(
      update: sampleUpdate,
      downloading: true,
      downloadedBytes: 450,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppUpdateProvider>.value(
        value: updates,
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => AppUpdateDialog(
                    theme: theme.themeData,
                    currentVersion: '1.0.0-beta.1',
                    initialUpdate: updates.update,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.downloadingAppUpdate), findsOneWidget);
    expect(find.text(l10n.cancelDownload), findsOneWidget);
    expect(find.text(l10n.downloadInBackground), findsOneWidget);
    expect(updates.downloadPercent, 45);

    // 点击「后台下载」关闭弹窗但保持下载状态
    await tester.tap(find.text(l10n.downloadInBackground));
    await tester.pumpAndSettle();
    expect(find.byType(AppUpdateDialog), findsNothing);
    expect(updates.downloading, isTrue);

    // 重新打开弹窗，依然显示当前进度，点击「取消下载」则真正停止
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.downloadingAppUpdate), findsOneWidget);
    await tester.tap(find.text(l10n.cancelDownload));
    await tester.pumpAndSettle();
    expect(find.byType(AppUpdateDialog), findsNothing);
    expect(updates.downloading, isFalse);
    expect(updates.downloadedBytes, 0);
  });

  testWidgets('TitleBarIconButton renders progress ring when progress is set', (
    tester,
  ) async {
    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleBarIconButton(
            theme: theme.themeData,
            isFocused: true,
            icon: Symbols.download_rounded,
            size: 22,
            iconSize: 12,
            backgroundColor: const Color(0xFF4B9AF5),
            iconColor: Colors.white,
            progress: 0.45,
            onPressed: () {},
          ),
        ),
      ),
    );
    final ring = tester.widget<CircularProgressIndicator>(
      find.byKey(const ValueKey('titlebar-button-progress')),
    );
    expect(ring.value, closeTo(0.45, 1e-6));
  });
}
