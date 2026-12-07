import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/bus/omni_event_bus.dart';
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
import 'package:omnibili/ui/theme/omni_glass_theme.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/settings/omni_settings_components.dart';

class _Phase45FakeApi implements BiliApiService, BiliPlayerPlusApi {
  @override
  bool isLoggedIn = true;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async {
    return const ApiSuccess<OmniUserProfile>(
      OmniUserProfile(mid: 1, uname: 'LuLuck', faceUrl: '', isLogin: true),
    );
  }

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    return ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: bvid,
        aid: 999,
        cid: 1001,
        title: '自定义底部栏测试',
        description: '测试简介',
        coverUrl: '',
        authorName: '测试UP',
        authorMid: 100,
        authorFace: '',
        viewCount: 1000,
        danmakuCount: 20,
        likeCount: 50,
        coinCount: 10,
        favoriteCount: 5,
        pubDate: 1700000000,
        pages: const <OmniVideoPage>[
          OmniVideoPage(cid: 1001, page: 1, partTitle: 'P1', durationSeconds: 180),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<OmniPlayUrlData>> fetchPlayUrl({
    required String bvid,
    required int cid,
    int qn = 80,
  }) async =>
      const ApiFailure<OmniPlayUrlData>('offline');

  @override
  Future<String> selectOptimalCdnUrl({
    required String baseUrl,
    List<String> backupUrls = const <String>[],
  }) async =>
      baseUrl;

  @override
  Future<ApiResult<OmniPlayerInfoData>> fetchPlayerInfo({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess<OmniPlayerInfoData>(OmniPlayerInfoData());

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitleCues(String url) async =>
      const ApiSuccess<List<SubtitleCue>>(<SubtitleCue>[]);

  @override
  Future<ApiResult<OmniHighEnergyData?>> fetchHighEnergyCurve(int cid) async =>
      const ApiSuccess<OmniHighEnergyData?>(null);

  @override
  Future<ApiResult<OmniVideoShotData?>> fetchVideoShot({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess<OmniVideoShotData?>(null);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess<OmniAuthorCard>(
        OmniAuthorCard(mid: 100, name: '测试UP', faceUrl: ''),
      );

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess<OmniVideoRelation>(OmniVideoRelation());

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 25 Phase 4.5 - Glass Tuning, Player Bar Customizer & BiliPai Settings', () {
    test('AppController persists glass opacity, refraction, and player control order/visibility',
        () async {
      final storage = MemoryKeyValueStorage();
      final app = AppController(storage: storage, apiService: _Phase45FakeApi());
      await app.init(skipNetworkAuthRefresh: true);

      expect(app.glassOpacity, 0.76);
      expect(app.glassRefraction, 0.55);
      expect(app.playerControlOrder, AppController.defaultPlayerControlOrder);
      expect(app.hiddenPlayerControlIds, isEmpty);

      await app.setGlassOpacity(0.45);
      await app.setGlassRefraction(0.90);
      await app.setPlayerControlVisible('mirror', false);
      await app.movePlayerControl('pip', -2);

      final restored = AppController(storage: storage, apiService: _Phase45FakeApi());
      await restored.init(skipNetworkAuthRefresh: true);

      expect(restored.glassOpacity, 0.45);
      expect(restored.glassRefraction, 0.90);
      expect(restored.isPlayerControlVisible('mirror'), isFalse);
      final pipIdx = restored.playerControlOrder.indexOf('pip');
      final mirrorIdx = restored.playerControlOrder.indexOf('mirror');
      expect(pipIdx, lessThan(mirrorIdx));

      await restored.resetPlayerControls();
      expect(restored.playerControlOrder, AppController.defaultPlayerControlOrder);
      expect(restored.hiddenPlayerControlIds, isEmpty);

      await restored.resetGlassAppearance();
      expect(restored.glassOpacity, 0.76);
      expect(restored.glassRefraction, 0.55);
    });

    test('OmniGlassThemeExtension scales surfaceTint and specularBorder by opacity and refraction',
        () {
      const low = OmniGlassThemeExtension(opacity: 0.30, refraction: 0.10);
      const high = OmniGlassThemeExtension(opacity: 0.90, refraction: 0.95);

      expect(
        high.surfaceTint(Brightness.light).a,
        greaterThan(low.surfaceTint(Brightness.light).a),
      );
      expect(
        high.specularBorder(Brightness.dark).a,
        greaterThan(low.specularBorder(Brightness.dark).a),
      );
      expect(high.rimStrokeWidth, greaterThan(low.rimStrokeWidth));
    });

    testWidgets(
      'PlayerPage hides disabled controls and renders visible controls in custom order',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Phase45FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        await app.setPlayerControlVisible('screenshot', false);
        await app.movePlayerControl('pip', -2);

        final bus = OmniEventBus();
        final player = NoopPlayerController();
        final ctx = OmniModuleContext(
          apiService: api,
          eventBus: bus,
          playerController: player,
          storage: storage,
        );
        final reg = ModuleRegistry(moduleContext: ctx);
        addTearDown(bus.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1phase45',
                aid: 999,
                cid: 1001,
                title: '自定义底部栏测试',
                coverUrl: '',
                authorName: '测试UP',
              ),
              apiService: api,
              playerController: player,
              moduleContext: ctx,
              registry: reg,
              appController: app,
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byKey(const Key('player_screenshot_button')), findsNothing);
        final pipBox = find.byKey(const Key('player_pip_button'));
        final mirrorBox = find.byKey(const Key('player_mirror_button'));
        expect(pipBox, findsOneWidget);
        expect(mirrorBox, findsOneWidget);

        expect(
          tester.getCenter(pipBox).dx,
          lessThan(tester.getCenter(mirrorBox).dx),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'SettingsPage renders BiliPai UI, glass preview & sliders, and player control customizer with zero SegmentedButtons',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Phase45FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        final player = NoopPlayerController();
        final reg = ModuleRegistry(
          moduleContext: OmniModuleContext(
            apiService: api,
            eventBus: bus,
            playerController: player,
            storage: storage,
          ),
        );
        addTearDown(bus.dispose);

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
        await tester.pumpAndSettle();

        expect(find.byType(SegmentedButton<ThemeMode>), findsNothing);
        expect(find.byType(SegmentedButton<ProxyMode>), findsNothing);
        expect(find.byType(SegmentedButton<CdnStrategy>), findsNothing);
        expect(find.byType(OmniLiquidGlassPreviewCard), findsOneWidget);
        expect(find.byKey(const Key('setting_liquid_glass_opacity')), findsOneWidget);
        expect(find.byKey(const Key('setting_liquid_glass_refraction')), findsOneWidget);

        // Two-zone drag customizer + live preview (zero switches or up/down arrows inside)
        expect(find.byKey(const Key('player_ctrl_live_preview')), findsOneWidget);
        expect(find.byKey(const Key('player_ctrl_enabled_zone')), findsOneWidget);
        expect(find.byKey(const Key('player_ctrl_disabled_zone')), findsOneWidget);
        expect(find.byKey(const Key('player_ctrl_reset_btn')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(OmniPlayerControlsCustomizer),
            matching: find.byType(Switch),
          ),
          findsNothing,
        );

        // Hiding a control moves it from enabled zone to disabled zone and removes it from live preview
        await tester.scrollUntilVisible(
          find.byKey(const Key('player_ctrl_hide_mirror')),
          400,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('player_ctrl_hide_mirror')));
        await tester.pumpAndSettle();
        expect(app.isPlayerControlVisible('mirror'), isFalse);
        expect(find.byKey(const Key('player_ctrl_preview_mirror')), findsNothing);
        expect(find.byKey(const Key('player_ctrl_disabled_chip_mirror')), findsOneWidget);

        // Tapping a disabled chip re-enables it and brings it back to live preview
        await tester.scrollUntilVisible(
          find.byKey(const Key('player_ctrl_disabled_chip_mirror')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('player_ctrl_disabled_chip_mirror')));
        await tester.pumpAndSettle();
        expect(app.isPlayerControlVisible('mirror'), isTrue);
        expect(find.byKey(const Key('player_ctrl_preview_mirror')), findsOneWidget);

        // placePlayerControlAt updates order and live preview positions
        await app.placePlayerControlAt('pip', 'subtitle');
        await tester.pumpAndSettle();
        expect(
          app.playerControlOrder.indexOf('pip'),
          lessThan(app.playerControlOrder.indexOf('screenshot')),
        );
      },
    );
  });
}
