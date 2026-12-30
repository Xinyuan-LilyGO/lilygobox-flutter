/*
 * @Description: 验证模型服务列表排序、确认添加、取消、编辑与删除。
 */

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/widgets/action_button.dart';
import 'package:lilygobox/core/widgets/menu_item_surface.dart';
import 'package:lilygobox/core/widgets/popup_menu_surface.dart';
import 'package:lilygobox/core/widgets/settings/select.dart';
import 'package:lilygobox/core/widgets/title_bar_icon_button.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/service_settings_content.dart';
import 'package:lilygobox/features/assistant/state/provider.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'assistant_test_scope.dart';

class _ServicePreferencesStorage extends MemoryAssistantPreferencesStorage {
  Completer<void>? writeGate;

  @override
  Future<void> write(String value) async {
    await writeGate?.future;
    await super.write(value);
  }
}

void main() {
  late ThemeProvider theme;
  late LanguageProvider language;
  late AppShellProvider shell;
  late SplitViewProvider splitView;
  late AssistantTestScope scope;
  late _ServicePreferencesStorage preferencesStorage;
  var requests = 0;
  var invalidChatResponse = false;
  var declareImageInput = true;
  Completer<void>? modelRequestGate;
  final boundaryKey = GlobalKey();
  setUp(() async {
    theme = ThemeProvider();
    language = LanguageProvider();
    shell = AppShellProvider();
    splitView = SplitViewProvider();
    preferencesStorage = _ServicePreferencesStorage();
    requests = 0;
    invalidChatResponse = false;
    declareImageInput = true;
    modelRequestGate = null;
    if (const bool.fromEnvironment('CAPTURE_ASSISTANT_UI')) {
      await (FontLoader('LilygoBoxInter')
            ..addFont(rootBundle.load('assets/fonts/Inter/Inter-Variable.ttf')))
          .load();
      await (FontLoader('Roboto')..addFont(
            rootBundle.load('assets/fonts/Roboto/Roboto-Variable.ttf'),
          ))
          .load();
      await (FontLoader(
            'packages/material_symbols_icons/MaterialSymbolsRounded',
          )..addFont(
            rootBundle.load(
              'packages/material_symbols_icons/lib/fonts/MaterialSymbolsRounded.ttf',
            ),
          ))
          .load();
    }
    scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: splitView,
      preferencesStorage: preferencesStorage,
      client: MockClient((request) async {
        requests++;
        expect(request.headers['authorization'], 'Bearer test-key');
        if (request.method == 'GET') {
          await modelRequestGate?.future;
          expect(request.url.path, '/v1/models');
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'model-a',
                  if (declareImageInput) 'input_modalities': ['text'],
                },
                {'id': 'model-b'},
              ],
            }),
            200,
          );
        }
        if (invalidChatResponse) return http.Response('invalid body', 200);
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'OK'},
              },
            ],
          }),
          200,
        );
      }),
    );
    await scope.provider.initialized;
  });
  tearDown(() {
    scope.dispose();
    theme.dispose();
    language.dispose();
    shell.dispose();
    splitView.dispose();
  });

  Widget app({double scale = 1, String locale = 'en'}) =>
      ChangeNotifierProvider<AiAssistantProvider>.value(
        value: scope.provider,
        child: MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: theme.themeData.materialColors,
          ),
          locale: Locale(locale),
          localizationsDelegates: appLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: RepaintBoundary(key: boundaryKey, child: child!),
          ),
          home: Scaffold(
            backgroundColor: theme.themeData.secondary,
            body: AiServiceSettingsContent(theme: theme.themeData),
          ),
        ),
      );

  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('CAPTURE_ASSISTANT_UI')) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundaryKey),
      );
      final image = await boundary.toImage(pixelRatio: 1.5);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final file = File('tmp/assistant-ui/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
    });
  }

  Finder field(String key) => find.byKey(ValueKey('ai-service-$key'));
  Finder input(String key) =>
      find.descendant(of: field(key), matching: find.byType(TextField));
  Future<void> open(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const ValueKey('ai-add-service')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-add-service')));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(field('name'), 'My gateway');
    await tester.enterText(field('address'), 'https://example.test/v1');
    await tester.enterText(field('key'), 'test-key');
    await tester.enterText(field('models'), 'model-a\nmodel-b');
  }

  testWidgets(
    'API key visibility toggles only current input and resets on reopen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1120, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await scope.provider.saveService(
        name: 'Gateway',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['model-a'],
        apiKey: 'test-key',
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit service'));
      await tester.pumpAndSettle();
      final eye = find.byKey(const ValueKey('ai-service-key-visibility'));
      TextField keyInput() => tester.widget<TextField>(input('key'));
      expect(keyInput().obscureText, isTrue);
      expect(
        tester.widget<TitleBarIconButton>(eye).icon,
        Symbols.visibility_off_rounded,
      );
      expect(keyInput().controller!.text, isEmpty);
      final initialHeight = tester.getSize(input('key')).height;

      await tester.tap(eye);
      await tester.pump();
      expect(keyInput().obscureText, isFalse);
      expect(
        tester.widget<TitleBarIconButton>(eye).icon,
        Symbols.visibility_rounded,
      );
      expect(keyInput().controller!.text, isEmpty);
      expect(
        tester.widget<TitleBarIconButton>(eye).iconColor,
        theme.themeData.iconColor,
      );
      expect(tester.getSize(input('key')).height, initialHeight);
      expect(find.byTooltip('Hide API key'), findsOneWidget);

      await tester.enterText(field('key'), 'replacement-key');
      keyInput().controller!.selection = const TextSelection(
        baseOffset: 2,
        extentOffset: 7,
      );
      await tester.tap(eye);
      await tester.pump();
      expect(keyInput().obscureText, isTrue);
      expect(
        tester.widget<TitleBarIconButton>(eye).icon,
        Symbols.visibility_off_rounded,
      );
      expect(keyInput().controller!.text, 'replacement-key');
      expect(
        keyInput().controller!.selection,
        const TextSelection(baseOffset: 2, extentOffset: 7),
      );
      expect(find.byTooltip('Show API key'), findsOneWidget);
      await tester.pumpAndSettle();
      await capture(tester, 'service-api-key-hidden');
      await tester.tap(eye);
      await tester.pump();
      expect(keyInput().obscureText, isFalse);
      expect(
        tester.widget<TitleBarIconButton>(eye).icon,
        Symbols.visibility_rounded,
      );
      expect(keyInput().controller!.text, 'replacement-key');
      await tester.pumpAndSettle();
      await capture(tester, 'service-api-key-visible');

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit service'));
      await tester.pumpAndSettle();
      expect(keyInput().obscureText, isTrue);
      expect(
        tester.widget<TitleBarIconButton>(eye).icon,
        Symbols.visibility_off_rounded,
      );
      expect(keyInput().controller!.text, isEmpty);
      expect(
        scope.provider.hasServiceKey(scope.provider.services.single.id),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('image capabilities come only from fetched model metadata', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1120, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await open(tester);
    await fill(tester);
    await tester.pumpAndSettle();
    expect(find.byType(SettingSelect<AiImageInput>), findsNothing);
    await tester.tap(find.byKey(const ValueKey('ai-discover-models')));
    await tester.pumpAndSettle();
    expect(
      find.text('No new models. Your existing list is unchanged.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('ai-apply-model-discovery')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-confirm-service')));
    await tester.pumpAndSettle();
    final service = scope.provider.services.single;
    expect(service.imageInputFor('model-a'), AiImageInput.unsupported);
    expect(service.imageInputFor('model-b'), AiImageInput.unknown);
    expect(requests, 1);
    // 新一次列表没有声明时，不能沿用旧的“不支持图片”。
    declareImageInput = false;
    await tester.tap(find.text('Edit service'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-discover-models')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-apply-model-discovery')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-confirm-service')));
    await tester.pumpAndSettle();
    expect(
      scope.provider.services.single.imageInputFor('model-a'),
      AiImageInput.unknown,
    );
  });

  testWidgets('chat request errors are not shown in model service settings', (
    tester,
  ) async {
    await scope.provider.saveService(
      name: 'Gateway',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['model-a'],
      apiKey: 'test-key',
    );
    invalidChatResponse = true;
    await tester.runAsync(() => scope.provider.sendMessage('Hello'));
    expect(scope.provider.error, isNotNull);
    expect(scope.provider.configurationError, isNull);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(
      find.text('The service returned an invalid response. Check the API URL.'),
      findsNothing,
    );
    expect(find.text('invalid body'), findsNothing);
  });

  testWidgets('service fields explain errors after blur and clear them on correction', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1120, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await open(tester);
    Finder error(String name) => find.byKey(ValueKey('ai-service-$name-error'));
    for (final name in ['name', 'address', 'key', 'models']) {
      expect(error(name), findsNothing);
    }
    await tester.tap(field('name'));
    await tester.tap(field('address'));
    await tester.pumpAndSettle();
    expect(error('name'), findsOneWidget);
    await tester.enterText(field('address'), 'not-a-url');
    await tester.tap(field('key'));
    await tester.pumpAndSettle();
    expect(error('address'), findsOneWidget);
    final address = tester.widget<TextField>(input('address'));
    expect((address.decoration!.enabledBorder! as OutlineInputBorder).borderSide.color,
        Theme.of(tester.element(input('address'))).colorScheme.error);
    await tester.tap(field('address'));
    await tester.pumpAndSettle();
    final focusedAddress = tester.widget<TextField>(input('address'));
    final focusedBorder = focusedAddress.decoration!.focusedBorder! as OutlineInputBorder;
    expect(focusedBorder.borderSide.color, isNot(Theme.of(tester.element(input('address'))).colorScheme.error));
    expect(error('address'), findsOneWidget);
    await tester.enterText(field('address'), 'https://example.test/v1');
    await tester.pumpAndSettle();
    expect(error('address'), findsNothing);
    await tester.enterText(field('name'), 'Gateway');
    await tester.pumpAndSettle();
    expect(error('name'), findsNothing);
    await tester.ensureVisible(field('models'));
    await tester.tap(field('models'));
    await tester.pumpAndSettle();
    expect(error('key'), findsOneWidget);
    await tester.ensureVisible(field('name'));
    await tester.tap(field('name'));
    await tester.pumpAndSettle();
    expect(error('models'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('service save is enabled only for complete valid configuration', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1120, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await open(tester);
    final confirm = find.byKey(const ValueKey('ai-confirm-service'));
    bool enabled() => tester.widget<AppActionButton>(confirm).onPressed != null;
    expect(enabled(), isFalse);
    await tester.enterText(field('name'), 'Gateway');
    await tester.enterText(field('address'), 'https://user@example.test/v1');
    await tester.enterText(field('key'), 'key');
    await tester.enterText(field('models'), ' , ， ');
    await tester.pumpAndSettle();
    expect(enabled(), isFalse);
    await tester.enterText(field('models'), 'model-a');
    await tester.pumpAndSettle();
    expect(enabled(), isFalse);
    await tester.enterText(field('address'), 'https://example.test/v1');
    await tester.pumpAndSettle();
    expect(enabled(), isTrue);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit service'));
    await tester.pumpAndSettle();
    expect(enabled(), isTrue);
    for (final name in ['name', 'address', 'key', 'models']) {
      final decoration = tester.widget<TextField>(input(name)).decoration!;
      final radius = name == 'models'
          ? tester.getSize(input('name')).height / 2
          : 999.0;
      for (final border in [
        decoration.border,
        decoration.enabledBorder,
        decoration.disabledBorder,
        decoration.focusedBorder,
      ]) {
        final shape = (border as OutlineInputBorder).borderRadius;
        if (name == 'models') {
          // The editor can round its laid-out line to a whole logical pixel.
          expect(shape.topLeft.x, closeTo(radius, .5));
        } else {
          expect(shape, BorderRadius.circular(radius));
        }
      }
    }
    for (final name in ['preset', 'protocol']) {
      final trigger = find.byKey(ValueKey('ai-service-$name'));
      final surface = tester.widget<MenuItemSurface>(
        find.descendant(of: trigger, matching: find.byType(MenuItemSurface)),
      );
      expect(
        surface.borderRadius,
        BorderRadius.circular(tester.getSize(trigger).height / 2),
      );
    }
    await tester.tap(find.byKey(const ValueKey('ai-service-protocol')));
    await tester.pumpAndSettle();
    final popup = find.byType(PopupMenuSurface);
    final options = tester.widgetList<MenuItemSurface>(
      find.descendant(of: popup, matching: find.byType(MenuItemSurface)),
    );
    expect(options, hasLength(3));
    for (final option in options) {
      expect(
        option.borderRadius,
        BorderRadius.circular(tester.getSize(find.byWidget(option)).height / 2),
      );
    }
    expect(
      tester.widget<PopupMenuSurface>(popup).borderRadius,
      BorderRadius.circular(options.first.borderRadius.topLeft.x + 5),
    );
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.enterText(field('address'), 'https://other.test/v1');
    await tester.pumpAndSettle();
    expect(enabled(), isFalse);
    await tester.enterText(field('key'), 'replacement');
    await tester.pumpAndSettle();
    expect(enabled(), isTrue);
  });

  testWidgets(
    'service only appears after explicit confirmation; editing retains key and deletion confirms',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1120, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(scope.provider.services, isEmpty);
      expect(find.text('DeepSeek'), findsNothing);
      expect(find.text('Service presets'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      await capture(tester, 'services-empty');
      await open(tester);
      expect(tester.widget<TextField>(input('name')).controller!.text, isEmpty);
      expect(
        tester.widget<TextField>(input('address')).controller!.text,
        isEmpty,
      );
      expect(
        tester.widget<TextField>(input('models')).controller!.text,
        isEmpty,
      );
      final modelTitle = find.text('Model (required)');
      final fetchButton = find.byKey(const ValueKey('ai-discover-models'));

      expect(
        tester.getRect(fetchButton).left,
        greaterThan(tester.getRect(modelTitle).right),
      );
      final modelsHint = find.text(
        AppLocalizations.of(tester.element(fetchButton)).aiModelsHint,
      );
      expect(
        tester.getCenter(fetchButton).dy,
        closeTo(
          (tester.getRect(modelTitle).top + tester.getRect(modelsHint).bottom) / 2,
          .01,
        ),
      );
      expect(
        tester.getRect(fetchButton).left - tester.getRect(modelsHint).right,
        closeTo(12, .01),
      );
      await fill(tester);
      expect(scope.provider.services, isEmpty);
      await tester.pumpAndSettle();
      await capture(tester, 'service-add-dialog');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(scope.provider.services, isEmpty);
      await open(tester);
      await fill(tester);
      await tester.pumpAndSettle();
      final confirm = find.byKey(const ValueKey('ai-confirm-service'));
      final saveGate = Completer<void>();
      preferencesStorage.writeGate = saveGate;
      addTearDown(() {
        if (!saveGate.isCompleted) saveGate.complete();
      });
      await tester.tap(confirm);
      await tester.pump();
      expect(scope.provider.saving, isTrue);
      expect(tester.widget<AppActionButton>(confirm).onPressed, isNull);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(scope.provider.services, isEmpty);
      saveGate.complete();
      await tester.pumpAndSettle();
      expect(scope.provider.services.single.name, 'My gateway');
      expect(scope.provider.hasApiKey, isTrue);
      expect(requests, 0);
      await capture(tester, 'services-added');
      final card = find.byKey(
        ValueKey('ai-service-card-${scope.provider.services.single.id}'),
      );
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ai-confirm-service')), findsNothing);
      expect(find.text('Test connection'), findsNothing);
      await tester.tap(find.text('Edit service'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ai-confirm-service')), findsOneWidget);
      expect(tester.widget<TextField>(input('key')).controller!.text, isEmpty);
      await tester.enterText(field('name'), 'Renamed service');
      await tester.tap(find.byKey(const ValueKey('ai-confirm-service')));
      await tester.pumpAndSettle();
      expect(scope.provider.hasApiKey, isTrue);
      expect(scope.provider.services.single.name, 'Renamed service');
      expect(find.widgetWithText(AppActionButton, 'Delete'), findsNothing);
      await tester.tap(card, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cancel-ai-service')));
      await tester.pumpAndSettle();
      expect(scope.provider.services, hasLength(1));
      expect(find.widgetWithText(AppActionButton, 'Delete'), findsNothing);
      await tester.tap(card, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-ai-service')));
      await tester.pumpAndSettle();
      expect(scope.provider.services, isEmpty);
      expect(scope.provider.selectedModel, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('clicking outside the add dialog cancels without saving', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await open(tester);
    await fill(tester);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai-confirm-service')), findsNothing);
    expect(scope.provider.services, isEmpty);
  });

  testWidgets(
    'official provider presets hide endpoint fields and save defaults',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1120, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await open(tester);

      final presetSelect = find.byKey(const ValueKey('ai-service-preset'));
      expect(
        tester.widget<SettingSelect<AiServicePreset>>(presetSelect).value,
        AiServicePreset.custom,
      );
      await tester.tap(presetSelect);
      await tester.pumpAndSettle();
      await tester.tap(find.text('DeepSeek (official)').last);
      await tester.pumpAndSettle();
      expect(field('address'), findsNothing);
      expect(find.byKey(const ValueKey('ai-service-protocol')), findsNothing);
      expect(field('key'), findsOneWidget);
      expect(field('models'), findsOneWidget);

      await tester.enterText(field('name'), 'Official DeepSeek');
      await tester.enterText(field('key'), 'deepseek-key');
      await tester.enterText(field('models'), 'deepseek-chat');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ai-confirm-service')));
      await tester.pumpAndSettle();

      final service = scope.provider.services.single;
      expect(service.preset, AiServicePreset.deepSeek);
      expect(service.baseUrl, 'https://api.deepseek.com');
      expect(service.protocol, AiApiProtocol.openAiChatCompletions);
      await tester.tap(find.text('Edit service'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SettingSelect<AiServicePreset>>(presetSelect).value,
        AiServicePreset.deepSeek,
      );
      await tester.enterText(field('key'), 'do-not-reuse');
      await tester.tap(presetSelect);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OpenAI (official)').last);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input('key')).controller!.text, isEmpty);
      expect(
        tester.widget<TextField>(input('models')).controller!.text,
        isEmpty,
      );
      expect(field('address'), findsNothing);
      await tester.enterText(field('key'), 'test-key');
      await tester.tap(find.byKey(const ValueKey('ai-discover-models')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ai-apply-model-discovery')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(input('models')).controller!.text,
        'model-a\nmodel-b',
      );
      await tester.tap(find.byKey(const ValueKey('ai-confirm-service')));
      await tester.pumpAndSettle();
      expect(scope.provider.services.single.preset, AiServicePreset.openAi);
      expect(
        scope.provider.services.single.baseUrl,
        'https://api.openai.com/v1',
      );
      expect(
        scope.provider.services.single.protocol,
        AiApiProtocol.openAiResponses,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('service dragging stays inside the list on every edge', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1120, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final name in ['First', 'Second', 'Third']) {
      await scope.provider.saveService(
        name: name,
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['model-a'],
        apiKey: 'test-key',
      );
    }
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final id = scope.provider.services.first.id;
    final card = find.byKey(ValueKey('ai-service-card-$id'));
    final firstRect = tester.getRect(card);
    final lastRect = tester.getRect(
      find.byKey(
        ValueKey('ai-service-card-${scope.provider.services.last.id}'),
      ),
    );
    final drag = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('ai-drag-service-$id'))),
      kind: ui.PointerDeviceKind.mouse,
    );
    await tester.pump();
    await drag.moveTo(const Offset(-300, -300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getRect(card).top, closeTo(firstRect.top, .1));
    expect(tester.getRect(card).left, closeTo(firstRect.left, .1));
    final addRect = tester.getRect(
      find.byKey(const ValueKey('ai-add-service')),
    );
    expect(tester.getRect(card).top, greaterThan(addRect.bottom));
    await drag.moveTo(const Offset(1500, 1200));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getRect(card).right, closeTo(firstRect.right, .1));
    expect(tester.getRect(card).bottom, closeTo(lastRect.bottom, .1));
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('service dragging scrolls long lists without boundary clamp', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1120, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (var index = 0; index < 16; index++) {
      await scope.provider.saveService(
        name: 'Service $index',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['model-a'],
        apiKey: 'test-key',
      );
    }
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final id = scope.provider.services.first.id;
    final drag = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('ai-drag-service-$id'))),
      kind: ui.PointerDeviceKind.mouse,
    );
    await tester.pump();
    await drag.moveTo(const Offset(80, 900));
    for (var frame = 0; frame < 30; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    expect(scrollable.position.pixels, greaterThan(0));
    final peakOffset = scrollable.position.pixels;
    await drag.moveTo(const Offset(80, -300));
    for (var frame = 0; frame < 60; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(scrollable.position.pixels, lessThan(peakOffset));
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging a service updates the shared model selector order', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1120, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final name in ['First service', 'Second service']) {
      await scope.provider.saveService(
        name: name,
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://${name.toLowerCase().replaceAll(' ', '-')}.test/v1',
        models: [name],
        apiKey: 'test-key',
      );
    }
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(scope.provider.services.first.name, 'First service');
    final firstHandle = find.byKey(
      ValueKey('ai-drag-service-${scope.provider.services.first.id}'),
    );
    final firstCard = find.byKey(
      ValueKey('ai-service-card-${scope.provider.services.first.id}'),
    );
    expect(firstHandle, findsOneWidget);
    expect(firstCard, findsOneWidget);
    final drag = await tester.startGesture(
      tester.getCenter(firstHandle),
      kind: ui.PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 100));
    await drag.moveBy(const Offset(0, 10));
    await tester.pump();
    await drag.moveBy(const Offset(0, 40));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(scope.provider.services.map((service) => service.name), [
      'Second service',
      'First service',
    ]);
    await capture(tester, 'services-reordered');
    final dragUp = await tester.startGesture(
      tester.getCenter(firstHandle),
      kind: ui.PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 100));
    await dragUp.moveBy(const Offset(0, -10));
    await tester.pump();
    await dragUp.moveBy(const Offset(0, -40));
    await tester.pump();
    await dragUp.up();
    await tester.pumpAndSettle();
    expect(scope.provider.services.map((service) => service.name), [
      'First service',
      'Second service',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'service cards keep two text levels across themes and narrow windows',
    (tester) async {
      final serviceId = await scope.provider.saveService(
        name: 'Example model service',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['model-a', 'model-b'],
        apiKey: 'test-key',
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final type in ThemeType.values) {
        theme.setTheme(type);
        for (final narrow in [false, true]) {
          await tester.binding.setSurfaceSize(
            narrow ? const Size(390, 720) : const Size(1120, 800),
          );
          await tester.pumpWidget(app(scale: narrow ? 1.6 : 1));
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.text('Example model service'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(find.text('Example model service'), findsOneWidget);
          expect(find.text('API URL: https://example.test/v1'), findsOneWidget);
          expect(find.text('OpenAI Chat Completions'), findsNothing);
          expect(find.text('Current service'), findsNothing);
          expect(find.text('model-a · model-b'), findsNothing);
          expect(
            tester
                .widget<Material>(
                  find.byKey(ValueKey('ai-service-card-$serviceId')),
                )
                .color,
            theme.themeData.primary,
          );
          final serviceButtons = tester.widgetList<AppActionButton>(
            find.descendant(
              of: find.byKey(ValueKey('ai-service-card-$serviceId')),
              matching: find.byType(AppActionButton),
            ),
          );
          expect(serviceButtons, hasLength(1));
          expect(serviceButtons.single.tertiaryBackground, isFalse);
          expect(serviceButtons.single.destructive, isFalse);
          expect(find.text('Edit service'), findsOneWidget);
          expect(
            theme.themeData.tertiarySurfaceButtonColors.background,
            theme.themeData.tertiarySurfaceButtonBackgroundColor,
          );
          expect(
            theme.themeData.tertiarySurfaceButtonColors.hover,
            theme.themeData.tertiarySurfaceButtonHoverColor,
          );
          expect(
            theme.themeData.tertiarySurfaceButtonColors.pressed,
            theme.themeData.tertiarySurfaceButtonPressedColor,
          );
          final testButtonSurface = find.descendant(
            of: find.widgetWithText(AppActionButton, 'Edit service'),
            matching: find.byType(MenuItemSurface),
          );
          final mouse = await tester.createGesture(
            kind: ui.PointerDeviceKind.mouse,
          );
          await mouse.addPointer(location: Offset.zero);
          await mouse.moveTo(tester.getCenter(testButtonSurface));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          final buttonDecoration = tester.widget<DecoratedBox>(
            find
                .descendant(
                  of: testButtonSurface,
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          expect(
            (buttonDecoration.decoration as BoxDecoration).color,
            theme.themeData.hoverColorForBackground(
              theme.themeData.settingsControlBackgroundColor,
            ),
          );
          await mouse.removePointer();
          if (!theme.themeData.isDark) {
            expect(
              theme.themeData.tertiarySurfaceButtonHoverColor
                  .computeLuminance(),
              lessThan(
                theme.themeData.tertiarySurfaceButtonBackgroundColor
                    .computeLuminance(),
              ),
            );
            expect(
              theme.themeData.tertiary,
              type == ThemeType.paper
                  ? const Color(0xFFE4DCC6)
                  : const Color(0xFFE6E6EA),
            );
          } else {
            expect(theme.themeData.tertiary, const Color(0xFF303037));
          }
          expect(tester.takeException(), isNull);
          await capture(
            tester,
            'services-${type.name}-${narrow ? 'narrow' : 'wide'}',
          );
        }
      }
    },
  );

  testWidgets(
    'fetching models previews additions and preserves manual entries',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await open(tester);
      await tester.enterText(field('address'), 'https://example.test/v1');
      await tester.enterText(field('key'), 'test-key');
      await tester.enterText(field('models'), 'manual-model\nmodel-a');
      final fetch = find.byKey(const ValueKey('ai-discover-models'));
      await tester.ensureVisible(fetch);
      final formScroll = tester
          .widget<SingleChildScrollView>(
            find.byKey(const ValueKey('ai-service-form-scroll')),
          )
          .controller!;
      final originalOffset = formScroll.offset;
      modelRequestGate = Completer<void>();
      await tester.tap(fetch);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 250));
      final progress = find.byType(LinearProgressIndicator);
      expect(progress, findsOneWidget);
      expect(
        find.byKey(const ValueKey('ai-model-discovery-dialog')),
        findsOneWidget,
      );
      expect(formScroll.offset, originalOffset);
      modelRequestGate!.complete();
      await tester.pumpAndSettle();
      expect(progress, findsNothing);
      expect(formScroll.offset, originalOffset);
      expect(
        find.text('Found 2 models: 1 new, 1 already listed.'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(input('models')).controller!.text,
        'manual-model\nmodel-a',
      );
      await tester.tap(find.byKey(const ValueKey('ai-apply-model-discovery')));
      await tester.pumpAndSettle();
      expect(formScroll.offset, originalOffset);
      expect(
        tester.widget<TextField>(input('models')).controller!.text,
        'manual-model\nmodel-a\nmodel-b',
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'validation keeps dialog open; fetching models never adds a service',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await open(tester);
      await tester.enterText(field('name'), 'Test API');
      await tester.enterText(field('address'), 'https://example.test/v1');
      await tester.enterText(field('models'), 'model-a');
      final confirm = find.byKey(const ValueKey('ai-confirm-service'));
      expect(tester.widget<AppActionButton>(confirm).onPressed, isNull);
      expect(scope.provider.services, isEmpty);
      await tester.enterText(field('key'), 'test-key');
      await tester.ensureVisible(
        find.byKey(const ValueKey('ai-discover-models')),
      );
      await tester.tap(find.byKey(const ValueKey('ai-discover-models')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ai-apply-model-discovery')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(input('models')).controller!.text,
        'model-a\nmodel-b',
      );
      expect(scope.provider.services, isEmpty);
      expect(requests, 1);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'service form headings and descriptions stay above shared inputs',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await open(tester);
      final dialogRect = tester.getRect(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(Material),
            )
            .first,
      );
      final nameRect = tester.getRect(field('name'));
      expect(nameRect.left - dialogRect.left, closeTo(24, .1));
      expect(dialogRect.right - nameRect.right, closeTo(24, .1));
      final formScroll = find.byKey(const ValueKey('ai-service-form-scroll'));
      expect(ScrollbarTheme.of(tester.element(formScroll)).crossAxisMargin, 6);
      expect(tester.getRect(formScroll).right, closeTo(dialogRect.right, .1));

      for (final (title, description, key) in [
        (
          'Service name',
          'Identifies this service in the home model selector.',
          'name',
        ),
        (
          'API URL',
          'Enter the API URL. The client adds the path required by the selected protocol.',
          'address',
        ),
        (
          'API key',
          'The key is saved locally using the operating system secure storage.',
          'key',
        ),
        (
          'Model',
          'Enter one model ID per line, or separate with commas. You can enter IDs manually if fetching fails.',
          'models',
        ),
      ]) {
        final titleText = tester.widget<Text>(find.text('$title (required)'));
        expect(titleText.style?.fontSize, 13);
        expect(titleText.style?.fontWeight, FontWeight.w500);
        expect(
          tester.getTopLeft(find.text('$title (required)')).dy,
          lessThan(tester.getTopLeft(find.text(description)).dy),
        );
        expect(
          tester.getTopLeft(find.text(description)).dy,
          lessThan(tester.getTopLeft(field(key)).dy),
        );
        expect(
          tester.widget<TextField>(input(key)).decoration!.labelText,
          isNull,
        );
      }
      expect(find.text('API protocol'), findsOneWidget);
      expect(
        find.text('Choose the API protocol supported by your provider.'),
        findsOneWidget,
      );
      expect(find.text('Anthropic Messages'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('ai-service-protocol')));
      await tester.pumpAndSettle();
      expect(find.text('OpenAI Chat Completions'), findsWidgets);
      expect(find.text('OpenAI Responses'), findsOneWidget);
      expect(find.text('Anthropic Messages'), findsNothing);
      expect(tester.widget<TextField>(input('models')).maxLines, 5);
      final decoration = tester.widget<TextField>(input('name')).decoration!;
      expect(
        decoration.contentPadding,
        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      );
      expect(decoration.enabledBorder!.borderSide.style, BorderStyle.none);
      expect(decoration.focusedBorder!.borderSide.style, BorderStyle.solid);
    },
  );

  testWidgets(
    'add dialog scrolls without overflow in narrow windows and translated large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final locale in ['en', 'zh']) {
        await tester.pumpWidget(app(scale: 1.6, locale: locale));
        await tester.pumpAndSettle();
        await open(tester);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text(locale == 'en' ? 'Cancel' : '取消'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'service editor configures optional max concurrency and rpm limits cleanly',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1120, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      await open(tester);
      await fill(tester);
      await tester.ensureVisible(field('max-concurrency'));
      await tester.enterText(field('max-concurrency'), '0');
      await tester.enterText(field('rpm-limit'), '60');
      await tester.ensureVisible(field('rpm-limit'));
      await tester.tap(field('rpm-limit'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ai-service-maxConcurrency-error')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<AppActionButton>(
              find.byKey(const ValueKey('ai-confirm-service')),
            )
            .onPressed,
        isNull,
      );

      await tester.ensureVisible(field('max-concurrency'));
      await tester.enterText(field('max-concurrency'), '3');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ai-service-maxConcurrency-error')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('ai-confirm-service')));
      await tester.pumpAndSettle();

      final service = scope.provider.services.single;
      expect(service.maxConcurrency, 3);
      expect(service.rpmLimit, 60);
      expect(
        find.text('Max concurrency: 3 · RPM limit: 60'),
        findsOneWidget,
      );

      await tester.tap(find.text('Edit service'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(field('max-concurrency'));
      expect(tester.widget<TextField>(input('max-concurrency')).controller!.text, '3');
      expect(tester.widget<TextField>(input('rpm-limit')).controller!.text, '60');

      await tester.enterText(field('max-concurrency'), '');
      await tester.enterText(field('rpm-limit'), '');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ai-confirm-service')));
      await tester.pumpAndSettle();

      expect(scope.provider.services.single.maxConcurrency, isNull);
      expect(scope.provider.services.single.rpmLimit, isNull);
      expect(find.textContaining('Max concurrency:'), findsNothing);
      expect(find.textContaining('RPM limit:'), findsNothing);
    },
  );
}
