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
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/glass/omni_glass.dart';
import 'package:omnibili/ui/widgets/omni_comments_panel.dart';
import 'package:omnibili/ui/widgets/omni_segmented_bar.dart';

class _Phase4FakeApi implements BiliApiService, BiliPlayerPlusApi {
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
        title: 'BiliPai 播放页测试',
        description: '测试简介',
        coverUrl: '',
        authorName: '测试UP',
        authorMid: 100,
        authorFace: '',
        viewCount: 12000,
        danmakuCount: 340,
        likeCount: 500,
        coinCount: 200,
        favoriteCount: 150,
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
  }) async {
    return const ApiFailure<OmniPlayUrlData>('offline');
  }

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
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitleCues(
    String subtitleUrl,
  ) async =>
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
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async {
    return const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[]);
  }

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    return const ApiSuccess<OmniCommentPage>(
      OmniCommentPage(
        items: <OmniCommentItem>[],
        totalCount: 0,
        nextOffset: '',
        hasMore: false,
      ),
    );
  }

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async {
    return const ApiSuccess<List<OmniEmotePackage>>(<OmniEmotePackage>[]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 25 Phase 4 - BiliPai Player, Comments & Unified Chrome', () {
    testWidgets(
      'PlayerPage renders glass control bar, side panel, capsule tabs, and toggles blur',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Phase4FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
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
            themeAnimationDuration: Duration.zero,
            theme: OmniTheme.light(liquidGlassEnabled: true),
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1phase401',
                aid: 999,
                cid: 1001,
                title: 'BiliPai 播放页测试',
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

        expect(find.byKey(const Key('player_control_bar_glass')), findsOneWidget);
        expect(find.byKey(const Key('player_side_panel_glass')), findsOneWidget);
        expect(find.byKey(const Key('player_side_capsule_tabs')), findsOneWidget);
        expect(find.byType(OmniGlassCapsuleBar<int>), findsOneWidget);
        expect(find.byType(BackdropFilter), findsWidgets);

        await tester.tap(find.text('评论'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('comment_composer_glass')), findsOneWidget);

        await tester.tap(find.byKey(const Key('player_tab_danmaku')));
        await tester.pump();

        await tester.pumpWidget(
          MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: OmniTheme.light(liquidGlassEnabled: false),
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1phase401',
                aid: 999,
                cid: 1001,
                title: 'BiliPai 播放页测试',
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
        expect(find.byType(BackdropFilter), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets('OmniCommentsPanel renders glass composer cleanly', (tester) async {
      final api = _Phase4FakeApi();
      await tester.pumpWidget(
        MaterialApp(
          theme: OmniTheme.dark(),
          home: Scaffold(
            body: OmniCommentsPanel(
              aid: 999,
              apiService: api,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('comment_composer_glass')), findsOneWidget);
      expect(find.byKey(const Key('comment_sort_toggle')), findsOneWidget);
    });

    testWidgets('OmniSegmentedBar renders BiliPai pill style and updates value',
        (tester) async {
      var val = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: OmniTheme.light(),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: Center(
                child: OmniSegmentedBar<int>(
                  selectedValue: val,
                  onChanged: (v) => setState(() => val = v),
                  items: const <OmniSegmentedItem<int>>[
                    OmniSegmentedItem<int>(value: 0, label: '全部'),
                    OmniSegmentedItem<int>(value: 1, label: '视频'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('视频'));
      await tester.pumpAndSettle();
      expect(val, 1);
    });
  });
}
