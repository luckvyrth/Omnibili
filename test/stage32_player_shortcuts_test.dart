import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/models/player_shortcuts.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/models/video_interaction.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/settings/omni_shortcuts_settings_card.dart';

class _Stage32FakeApi implements BiliApiService {
  @override
  bool isLoggedIn = false;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    return ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: bvid,
        aid: 1,
        cid: 101,
        title: '快捷键自定义闭环测试视频',
        description: 'test',
        coverUrl: '',
        authorName: '测试UP',
        authorMid: 10,
        authorFace: '',
        viewCount: 1000,
        danmakuCount: 20,
        likeCount: 50,
        coinCount: 10,
        favoriteCount: 5,
        pages: const <OmniVideoPage>[
          OmniVideoPage(cid: 101, page: 1, partTitle: 'P1', durationSeconds: 180),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiFailure<OmniAuthorCard>('offline test');

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess<OmniVideoRelation>(OmniVideoRelation());

  @override
  Future<ApiResult<OmniPlayUrlData>> fetchPlayUrl({
    required String bvid,
    required int cid,
    int qn = 80,
  }) async {
    return const ApiFailure<OmniPlayUrlData>('offline test');
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[]);

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    String nextOffset = '',
    CommentSortMode sort = CommentSortMode.hot,
  }) async {
    return const ApiSuccess<OmniCommentPage>(
      OmniCommentPage(
        items: <OmniCommentItem>[],
        totalCount: 0,
        hasMore: false,
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _assertUniqueBindings(OmniPlayerShortcuts shortcuts) {
  final seen = <OmniKeyBinding>{};
  for (final action in OmniPlayerShortcutAction.values) {
    final binding = shortcuts.bindingFor(action);
    if (binding == null) continue;
    expect(
      seen.add(binding),
      isTrue,
      reason: 'Duplicate binding ${binding.formatLabel()} on ${action.storageId}',
    );
  }
}

void main() {
  group('Stage 32 - Player Shortcuts Customizer & Benchmark Hardening', () {
    test(
      'All 3 presets have unique bindings, validation blocks unsafe keys, and chain-swap/reset stay collision-free',
      () {
        for (final preset in OmniShortcutPreset.values) {
          _assertUniqueBindings(preset.toShortcuts());
        }

        expect(
          validateShortcutBinding(
            OmniKeyBinding.fromLogical(LogicalKeyboardKey.shiftLeft),
          ),
          isNotNull,
        );
        expect(
          validateShortcutBinding(
            OmniKeyBinding.fromLogical(LogicalKeyboardKey.escape),
          ),
          isNotNull,
        );
        expect(
          validateShortcutBinding(
            OmniKeyBinding.fromLogical(LogicalKeyboardKey.tab),
          ),
          isNotNull,
        );
        expect(
          validateShortcutBinding(
            OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyC, ctrl: true),
          ),
          isNotNull,
        );
        expect(
          validateShortcutBinding(
            OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyK, shift: true),
          ),
          isNull,
        );

        // Chain-swap regression: swap F <-> D, then assign M to D, then reset F.
        var s = const OmniPlayerShortcuts();
        s = s.withBinding(
          OmniPlayerShortcutAction.toggleFullscreen,
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyD),
        );
        _assertUniqueBindings(s);
        expect(
          s.bindingFor(OmniPlayerShortcutAction.toggleDanmaku),
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyF),
        );

        s = s.withBinding(
          OmniPlayerShortcutAction.toggleMute,
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyD),
        );
        _assertUniqueBindings(s);
        expect(
          s.bindingFor(OmniPlayerShortcutAction.toggleFullscreen),
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyM),
        );

        s = s.resetAction(OmniPlayerShortcutAction.toggleFullscreen);
        _assertUniqueBindings(s);
        expect(
          s.bindingFor(OmniPlayerShortcutAction.toggleFullscreen),
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyF),
        );

        // Disable + export/import round-trip.
        s = s.withDisabled(OmniPlayerShortcutAction.likeVideo);
        expect(s.bindingFor(OmniPlayerShortcutAction.likeVideo), isNull);
        final exported = s.exportText();
        final imported = OmniPlayerShortcuts.importText(exported);
        expect(imported, s);
        expect(OmniPlayerShortcuts.importText('invalid-prefix'), isNull);
      },
    );

    test(
      'AppController persists custom bindings, disabled slots, and presets cleanly',
      () async {
        final storage = MemoryKeyValueStorage();
        final api = _Stage32FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        addTearDown(app.dispose);

        await app.applyShortcutPreset(OmniShortcutPreset.potplayer);
        expect(app.playerShortcuts.presetId, 'potplayer');

        final next = app.playerShortcuts
            .withBinding(
              OmniPlayerShortcutAction.toggleDanmaku,
              OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyK),
            )
            .withDisabled(OmniPlayerShortcutAction.coinVideo);
        await app.setPlayerShortcuts(next);

        final reloaded = AppController(storage: storage, apiService: api);
        await reloaded.init(skipNetworkAuthRefresh: true);
        addTearDown(reloaded.dispose);

        expect(
          reloaded.playerShortcuts.bindingFor(
            OmniPlayerShortcutAction.toggleDanmaku,
          ),
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyK),
        );
        expect(
          reloaded.playerShortcuts.bindingFor(OmniPlayerShortcutAction.coinVideo),
          isNull,
        );
      },
    );

    testWidgets(
      'SettingsPage customizer captures keys, warns on conflict swap, exports, disables, and resets',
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
        final api = _Stage32FakeApi();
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

        final openShortcutsBtn = find.byKey(
          const Key('settings_open_shortcuts_subpage_btn'),
        );
        await tester.ensureVisible(openShortcutsBtn);
        await tester.pumpAndSettle();
        await tester.tap(openShortcutsBtn);
        await tester.pumpAndSettle();

        final mpvChip = find.byKey(const Key('shortcut_preset_mpv'));
        await tester.ensureVisible(mpvChip);
        await tester.pumpAndSettle();
        await tester.tap(mpvChip);
        await tester.pump();
        expect(app.playerShortcuts.presetId, 'mpv');

        final resetBtn = find.byKey(const Key('settings_shortcuts_reset_btn'));
        await tester.ensureVisible(resetBtn);
        await tester.pumpAndSettle();
        await tester.tap(resetBtn);
        await tester.pump();
        expect(app.playerShortcuts.isDefault, isTrue);

        final danmakuRow = find.byKey(
          const Key('shortcut_row_toggle_danmaku'),
        );
        await tester.ensureVisible(danmakuRow);
        await tester.pumpAndSettle();
        await tester.tap(danmakuRow);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('omni_shortcut_capture_dialog')),
          findsOneWidget,
        );
        expect(OmniPlayerShortcuts.isCapturingShortcut, isTrue);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
        await tester.pump();
        expect(
          find.textContaining('该按键已分配给「进入 / 退出全屏」'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('shortcut_capture_save_btn')));
        await tester.pumpAndSettle();
        expect(OmniPlayerShortcuts.isCapturingShortcut, isFalse);
        expect(
          app.playerShortcuts.bindingFor(OmniPlayerShortcutAction.toggleDanmaku),
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyF),
        );
        expect(
          app.playerShortcuts.bindingFor(
            OmniPlayerShortcutAction.toggleFullscreen,
          ),
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyD),
        );

        final exportBtn = find.byKey(const Key('settings_shortcuts_export_btn'));
        await tester.ensureVisible(exportBtn);
        await tester.pumpAndSettle();
        await tester.tap(exportBtn);
        await tester.pump();
        expect(copiedText, startsWith(OmniPlayerShortcuts.exportPrefix));
      },
    );

    testWidgets(
      'showOmniShortcutCaptureDialog renders without overflow on compact 640x420 viewport',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(640, 420);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showOmniShortcutCaptureDialog(
                        context,
                        action: OmniPlayerShortcutAction.toggleDanmaku,
                        shortcuts: const OmniPlayerShortcuts(),
                        onChanged: (_) {},
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('omni_shortcut_capture_dialog')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlayerPage dispatches rebound shortcuts, resets speed, and suspends during key capture',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final storage = MemoryKeyValueStorage();
        final api = _Stage32FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        await app.setPlayerShortcuts(
          const OmniPlayerShortcuts()
              .withBinding(
                OmniPlayerShortcutAction.toggleDanmaku,
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyK),
              )
              .withBinding(
                OmniPlayerShortcutAction.speedReset,
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyZ),
              ),
        );

        final bus = OmniEventBus();
        final player = NoopPlayerController();
        await player.setSpeed(1.5);
        final modCtx = OmniModuleContext(
          apiService: api,
          eventBus: bus,
          playerController: player,
          storage: storage,
        );
        final reg = ModuleRegistry(moduleContext: modCtx);
        addTearDown(() async {
          OmniPlayerShortcuts.isCapturingShortcut = false;
          app.dispose();
          await bus.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1stage32',
                aid: 1,
                cid: 101,
                title: '快捷键自定义闭环测试视频',
                coverUrl: '',
                authorName: '测试UP',
                authorMid: 10,
                durationSeconds: 180,
              ),
              apiService: api,
              playerController: player,
              moduleContext: modCtx,
              registry: reg,
              appController: app,
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pump();

        // Old KeyD no longer toggles danmaku; KeyK does.
        await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
        await tester.pump();
        expect(find.text('弹幕: 关'), findsNothing);

        await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
        await tester.pump();
        expect(find.text('弹幕: 关'), findsOneWidget);

        // KeyZ resets speed from 1.5x to 1.0x.
        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.pump();
        expect(player.currentState.playbackSpeed, 1.0);

        // Capture mode suspends player key handling.
        OmniPlayerShortcuts.isCapturingShortcut = true;
        await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
        await tester.pump();
        expect(find.text('弹幕: 开'), findsNothing);
      },
    );
  });
}
