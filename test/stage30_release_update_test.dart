import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/desktop/update_checker.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/shell/desktop_shell.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';

class _Stage30FakeApi implements BiliApiService, BiliAccountVaultApi {
  @override
  bool isLoggedIn = false;

  int checkUpdateCalls = 0;
  OmniUpdateInfo? nextUpdateInfo;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<OmniUpdateInfo?> checkLatestUpdate() async {
    checkUpdateCalls++;
    return nextUpdateInfo;
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 16,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 30 - Release Update Loop & Settings Sync', () {
    test(
      'AppController persists autoCheckUpdates and dismissedUpdateVersion',
      () async {
        final storage = MemoryKeyValueStorage();
        final api = _Stage30FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        addTearDown(app.dispose);

        expect(app.autoCheckUpdates, isTrue);
        expect(app.dismissedUpdateVersion, isEmpty);

        await app.setAutoCheckUpdates(false);
        await app.setDismissedUpdateVersion(' v1.2.0 ');

        expect(app.autoCheckUpdates, isFalse);
        expect(app.dismissedUpdateVersion, 'v1.2.0');

        final reloaded = AppController(storage: storage, apiService: api);
        await reloaded.init(skipNetworkAuthRefresh: true);
        addTearDown(reloaded.dispose);
        expect(reloaded.autoCheckUpdates, isFalse);
        expect(reloaded.dismissedUpdateVersion, 'v1.2.0');
      },
    );

    testWidgets(
      'SettingsPage toggles autoCheckUpdates and opens update dialog with copy action',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        String? copiedText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>?;
            copiedText = args?['text']?.toString();
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final storage = MemoryKeyValueStorage();
        final api = _Stage30FakeApi()
          ..nextUpdateInfo = const OmniUpdateInfo(
            latestVersion: 'v1.2.0',
            releaseUrl: 'https://github.com/LuLuck/Omnibili/releases/tag/v1.2.0',
            notes: '- 新增 12 套进度条样式\n- 优化桌面端流畅度与跟手性',
            hasUpdate: true,
          );
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);

        final bus = OmniEventBus();
        final reg = ModuleRegistry(
          moduleContext: OmniModuleContext(
            apiService: api,
            eventBus: bus,
            playerController: NoopPlayerController(),
            storage: storage,
          ),
        );
        addTearDown(() async {
          app.dispose();
          await bus.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: SettingsPage(
                appController: app,
                registry: reg,
                onLoginRequested: () {},
              ),
            ),
          ),
        );
        await tester.pump();

        final autoSwitch = find.byKey(
          const Key('settings_auto_check_update_switch'),
        );
        await tester.ensureVisible(autoSwitch);
        await tester.pumpAndSettle();
        await tester.tap(autoSwitch);
        await tester.pump();
        expect(app.autoCheckUpdates, isFalse);

        final checkBtn = find.byKey(const Key('settings_check_update_btn'));
        await tester.ensureVisible(checkBtn);
        await tester.pumpAndSettle();
        await tester.tap(checkBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('omni_update_dialog')), findsOneWidget);
        expect(find.textContaining('v1.2.0'), findsOneWidget);
        expect(find.textContaining('优化桌面端流畅度与跟手性'), findsOneWidget);

        await tester.tap(find.byKey(const Key('omni_update_copy_url_btn')));
        await tester.pump();
        expect(
          copiedText,
          'https://github.com/LuLuck/Omnibili/releases/tag/v1.2.0',
        );
        expect(find.text('已复制发布页链接'), findsOneWidget);

        await tester.tap(find.byKey(const Key('omni_update_close_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('omni_update_dialog')), findsNothing);
      },
    );

    testWidgets(
      'DesktopShell startup update check shows dialog once, respects dismiss, and honors autoCheckUpdates=false',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final storage = MemoryKeyValueStorage();
        final api = _Stage30FakeApi()
          ..nextUpdateInfo = const OmniUpdateInfo(
            latestVersion: 'v1.3.0',
            releaseUrl: 'https://github.com/LuLuck/Omnibili/releases/tag/v1.3.0',
            notes: '桌面端启动自动更新提示测试',
            hasUpdate: true,
          );
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);

        final bus = OmniEventBus();
        final modCtx = OmniModuleContext(
          apiService: api,
          eventBus: bus,
          playerController: NoopPlayerController(),
          storage: storage,
        );
        final reg = ModuleRegistry(moduleContext: modCtx);
        addTearDown(() async {
          app.dispose();
          await bus.dispose();
        });

        Widget buildShell() {
          return MaterialApp(
            theme: OmniTheme.light(),
            home: DesktopShell(
              appController: app,
              apiService: api,
              eventBus: bus,
              moduleContext: modCtx,
              registry: reg,
              enableNativeFullscreen: false,
              enableStartupUpdateCheck: true,
              startupUpdateDelay: Duration.zero,
            ),
          );
        }

        // 1. First launch opens update dialog and allows dismissing v1.3.0
        await tester.pumpWidget(buildShell());
        await tester.pump();
        await tester.pumpAndSettle();

        expect(api.checkUpdateCalls, 1);
        expect(find.byKey(const Key('omni_update_dialog')), findsOneWidget);

        await tester.tap(find.byKey(const Key('omni_update_dismiss_version_btn')));
        await tester.pumpAndSettle();
        expect(app.dismissedUpdateVersion, 'v1.3.0');
        expect(find.byKey(const Key('omni_update_dialog')), findsNothing);

        // 2. Re-mounting DesktopShell with dismissed version should NOT re-open dialog
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pumpWidget(buildShell());
        await tester.pump();
        await tester.pumpAndSettle();

        expect(api.checkUpdateCalls, 2);
        expect(find.byKey(const Key('omni_update_dialog')), findsNothing);

        // 3. Disabling autoCheckUpdates skips checkLatestUpdate completely
        await app.setAutoCheckUpdates(false);
        await app.setDismissedUpdateVersion('');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pumpWidget(buildShell());
        await tester.pump();
        await tester.pumpAndSettle();

        expect(api.checkUpdateCalls, 2);
        expect(find.byKey(const Key('omni_update_dialog')), findsNothing);
      },
    );
  });
}
