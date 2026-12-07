import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/desktop/update_checker.dart';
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
import 'package:omnibili/ui/widgets/omni_danmaku_overlay.dart';
import 'package:omnibili/ui/widgets/omni_update_dialog.dart';

class _Stage31FakeApi implements BiliApiService, BiliAccountVaultApi {
  @override
  bool isLoggedIn = false;

  bool throwOnUpdateCheck = false;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<OmniUpdateInfo?> checkLatestUpdate() async {
    if (throwOnUpdateCheck) {
      throw Exception('network timeout');
    }
    return null;
  }

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    return ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: bvid,
        aid: 1,
        cid: 101,
        title: '弹幕样式同步测试视频',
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
  Future<ApiResult<OmniPlayUrlData>> fetchPlayUrl({
    required String bvid,
    required int cid,
    int qn = 80,
  }) async {
    return const ApiFailure<OmniPlayUrlData>('offline test');
  }

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiFailure<OmniAuthorCard>('offline test');

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess<OmniVideoRelation>(OmniVideoRelation());

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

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

void main() {
  group('Stage 31 - Code Review Fixes & Danmaku Style Presets', () {
    testWidgets(
      'showOmniUpdateDialog renders without overflow on compact 640x420 viewport',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(640, 420);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final longNotes = List.generate(
          18,
          (i) => '- 更新条目 ${i + 1}：优化播放器渲染与弹幕描边清晰度',
        ).join('\n');

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      unawaited(
                        showOmniUpdateDialog(
                          context,
                          info: OmniUpdateInfo(
                            latestVersion: 'v1.4.0',
                            releaseUrl:
                                'https://github.com/LuLuck/Omnibili/releases/tag/v1.4.0',
                            notes: longNotes,
                            hasUpdate: true,
                          ),
                          allowDismissVersion: false,
                        ),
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

        expect(find.byKey(const Key('omni_update_dialog')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SettingsPage manual update check catches errors and shows friendly SnackBar',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final storage = MemoryKeyValueStorage();
        final api = _Stage31FakeApi()..throwOnUpdateCheck = true;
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

        final checkBtn = find.byKey(const Key('settings_check_update_btn'));
        await tester.ensureVisible(checkBtn);
        await tester.pumpAndSettle();
        await tester.tap(checkBtn);
        await tester.pumpAndSettle();

        expect(find.text('检查更新失败，请检查网络后重试'), findsOneWidget);
      },
    );

    test(
      'OmniDanmakuSettings supports backward-compatible JSON and AppController persists all 6 presets',
      () async {
        final legacy = OmniDanmakuSettings.fromJson(<String, dynamic>{
          'opacity': 0.75,
          'fontSize': 20.0,
          'displayArea': 0.5,
          'speedScale': 1.2,
          'blockColor': true,
        });
        expect(legacy.opacity, 0.75);
        expect(legacy.fontSize, 20.0);
        expect(legacy.strokeStyle, OmniDanmakuStrokeStyle.shadow);
        expect(legacy.fontBold, isTrue);
        expect(legacy.protectSubtitles, isTrue);
        expect(legacy.presetId, 'classic');

        final storage = MemoryKeyValueStorage();
        final api = _Stage31FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        addTearDown(app.dispose);

        for (final preset in OmniDanmakuStylePreset.values) {
          await app.applyDanmakuPreset(preset);
          expect(app.danmakuSettings.presetId, preset.id);
        }

        await app.applyDanmakuPreset(OmniDanmakuStylePreset.highContrast);
        final reloaded = AppController(storage: storage, apiService: api);
        await reloaded.init(skipNetworkAuthRefresh: true);
        addTearDown(reloaded.dispose);
        expect(reloaded.danmakuSettings.presetId, 'high_contrast');
        expect(
          reloaded.danmakuSettings.strokeStyle,
          OmniDanmakuStrokeStyle.boldOutline,
        );
        expect(reloaded.danmakuSettings.fontSize, 20.0);
      },
    );

    testWidgets(
      'OmniDanmakuOverlay renders all stroke styles, protects subtitles, and refreshes dynamically',
      (WidgetTester tester) async {
        final ctrl = OmniDanmakuController();
        addTearDown(ctrl.dispose);

        var settings = OmniDanmakuStylePreset.classic.toSettings();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 800,
                height: 450,
                child: OmniDanmakuOverlay(
                  controller: ctrl,
                  settings: settings,
                ),
              ),
            ),
          ),
        );

        ctrl.addItems(const <DanmakuItem>[
          DanmakuItem(
            timeSeconds: 1.0,
            mode: 1,
            color: 0xFFFFFF,
            midHash: 'u1',
            text: '滚动弹幕测试',
          ),
          DanmakuItem(
            timeSeconds: 1.0,
            mode: 4,
            color: 0xFB7299,
            midHash: 'u2',
            text: '底部弹幕防挡字幕',
          ),
        ]);
        await tester.pump(const Duration(milliseconds: 50));

        for (final st in OmniDanmakuStrokeStyle.values) {
          settings = settings.copyWith(strokeStyle: st, protectSubtitles: true);
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  width: 800,
                  height: 450,
                  child: OmniDanmakuOverlay(
                    controller: ctrl,
                    settings: settings,
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'SettingsPage exposes danmaku live preview, 6 presets, stroke chips, and toggles synced to AppController',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final storage = MemoryKeyValueStorage();
        final api = _Stage31FakeApi();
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

        final preview = find.byKey(const Key('settings_danmaku_preview'));
        await tester.ensureVisible(preview);
        await tester.pumpAndSettle();
        expect(preview, findsOneWidget);

        for (final p in OmniDanmakuStylePreset.values) {
          expect(find.byKey(Key('danmaku_preset_${p.id}')), findsOneWidget);
        }
        for (final st in OmniDanmakuStrokeStyle.values) {
          expect(
            find.byKey(Key('danmaku_stroke_${st.storageValue}')),
            findsOneWidget,
          );
        }

        final highContrastChip = find.byKey(
          const Key('danmaku_preset_high_contrast'),
        );
        await tester.ensureVisible(highContrastChip);
        await tester.pumpAndSettle();
        await tester.tap(highContrastChip);
        await tester.pump();
        expect(app.danmakuSettings.presetId, 'high_contrast');
        expect(
          app.danmakuSettings.strokeStyle,
          OmniDanmakuStrokeStyle.boldOutline,
        );

        final outlineChip = find.byKey(const Key('danmaku_stroke_outline'));
        await tester.ensureVisible(outlineChip);
        await tester.pumpAndSettle();
        await tester.tap(outlineChip);
        await tester.pump();
        expect(app.danmakuSettings.strokeStyle, OmniDanmakuStrokeStyle.outline);
        expect(app.danmakuSettings.presetId, 'custom');

        final protectSubChip = find.byKey(
          const Key('settings_danmaku_protect_sub_chip'),
        );
        await tester.ensureVisible(protectSubChip);
        await tester.pumpAndSettle();
        await tester.tap(protectSubChip);
        await tester.pump();
        expect(app.danmakuSettings.protectSubtitles, isFalse);

        final resetBtn = find.byKey(const Key('settings_danmaku_reset_btn'));
        await tester.ensureVisible(resetBtn);
        await tester.pumpAndSettle();
        await tester.tap(resetBtn);
        await tester.pump();
        expect(app.danmakuSettings, const OmniDanmakuSettings());
      },
    );

    testWidgets(
      'PlayerPage syncs danmaku presets and edits with AppController',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final storage = MemoryKeyValueStorage();
        final api = _Stage31FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        await app.applyDanmakuPreset(OmniDanmakuStylePreset.cinema);

        final bus = OmniEventBus();
        final player = NoopPlayerController();
        final modCtx = OmniModuleContext(
          apiService: api,
          eventBus: bus,
          playerController: player,
          storage: storage,
        );
        final reg = ModuleRegistry(moduleContext: modCtx);
        addTearDown(() async {
          app.dispose();
          await bus.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1stage31',
                aid: 1,
                cid: 101,
                title: '弹幕样式同步测试视频',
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

        final overlay = tester.widget<OmniDanmakuOverlay>(
          find.byType(OmniDanmakuOverlay),
        );
        expect(overlay.settings.presetId, 'cinema');
        expect(overlay.settings.opacity, closeTo(0.62, 0.01));

        await tester.tap(find.byKey(const Key('player_danmaku_settings_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('player_danmaku_settings_panel')),
          findsOneWidget,
        );

        await tester.tap(find.text('粗黑描边'));
        await tester.pump();
        expect(
          app.danmakuSettings.strokeStyle,
          OmniDanmakuStrokeStyle.boldOutline,
        );
      },
    );
  });
}
