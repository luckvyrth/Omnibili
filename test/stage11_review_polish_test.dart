import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:omnibili/core/plugin_api/omni_module.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/app.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/pages/user_space_page.dart';
import 'package:omnibili/ui/widgets/omni_comments_panel.dart';

class _Stage11FakeApi implements BiliApiService {
  @override
  bool isLoggedIn = true;

  String lastSpaceKeyword = '';
  int lastSpaceMid = 0;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async {
    return const ApiSuccess<OmniUserProfile>(
      OmniUserProfile(
        mid: 10086,
        uname: 'LuLuck',
        faceUrl: '',
        isLogin: true,
        level: 6,
      ),
    );
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 20,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchHistory({
    int max = 0,
    int viewAt = 0,
    int ps = 20,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1hist01',
        title: '历史记录视频',
        coverUrl: '',
        authorName: 'UP',
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchWatchLater({
    int page = 1,
    int ps = 20,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1later01',
        title: '稍后再看视频',
        coverUrl: '',
        authorName: 'UP',
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniFavFolder>>> fetchFavFolders(
    int mid, {
    int? rid,
  }) async {
    return const ApiSuccess<List<OmniFavFolder>>(<OmniFavFolder>[
      OmniFavFolder(id: 1, title: '默认收藏夹', mediaCount: 1, favState: true),
    ]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchFavResources({
    required int mediaId,
    int page = 1,
    int ps = 20,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1fav01',
        title: '收藏夹视频',
        coverUrl: '',
        authorName: 'UP',
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchUserSpaceVideos({
    required int mid,
    int page = 1,
    int ps = 20,
    String keyword = '',
  }) async {
    lastSpaceMid = mid;
    lastSpaceKeyword = keyword;
    return ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1sp01',
        title: keyword.isEmpty ? '全部空间作品' : '空间搜索匹配: $keyword',
        coverUrl: '',
        authorName: '极简设计',
        authorMid: mid,
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async {
    return ApiSuccess<OmniAuthorCard>(
      OmniAuthorCard(
        mid: mid,
        name: '极简设计',
        faceUrl: '',
        fans: 52000,
        likeNum: 120000,
        archiveCount: 12,
      ),
    );
  }

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    return const ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: 'BV1stage11',
        aid: 1100,
        cid: 2100,
        title: 'Stage 11 详情与弹幕设置测试',
        description:
            '这是一段非常非常长的视频简介内容，用来验证默认先展示一部分（前三行），并且可以通过点击展开全部按钮查看完整内容，再次点击可以收起。需要超过七十二个字符确保触发长简介折叠与展开逻辑！',
        coverUrl: '',
        authorName: '极简设计',
        authorMid: 888,
        authorFace: '',
        viewCount: 50000,
        danmakuCount: 200,
        likeCount: 1000,
        coinCount: 300,
        favoriteCount: 500,
        pages: <OmniVideoPage>[
          OmniVideoPage(cid: 2100, page: 1, partTitle: '第一集', durationSeconds: 320),
          OmniVideoPage(cid: 2101, page: 2, partTitle: '第二集', durationSeconds: 185),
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
    return const ApiSuccess<OmniPlayUrlData>(
      OmniPlayUrlData(
        quality: 80,
        acceptQuality: <int>[80],
        acceptDescription: <String>['1080P 高清'],
        videoStreams: <DashMediaStream>[
          DashMediaStream(
            id: 80,
            baseUrl: 'https://cdn.example.com/v.m4s',
            backupUrls: <String>[],
            bandwidth: 2000000,
            codecs: 'hev1',
          ),
        ],
        audioStreams: <DashMediaStream>[],
      ),
    );
  }

  @override
  Future<String> selectOptimalCdnUrl({
    required String baseUrl,
    List<String> backupUrls = const <String>[],
  }) async =>
      baseUrl;

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[]);

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess<OmniVideoRelation>(OmniVideoRelation());

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(
    String bvid,
  ) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1rel001',
          title: '推荐下一个视频A',
          coverUrl: '',
          authorName: '极简设计',
          durationSeconds: 120,
          viewCount: 88000,
        ),
        OmniVideoItem(
          bvid: 'BV1rel002',
          title: '推荐下一个视频B',
          coverUrl: '',
          authorName: '极简设计',
          durationSeconds: 95,
          viewCount: 42000,
        ),
      ]);

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    return const ApiSuccess<OmniCommentPage>(
      OmniCommentPage(
        totalCount: 1,
        items: <OmniCommentItem>[
          OmniCommentItem(
            rpid: 1,
            oid: 1100,
            authorMid: 777,
            authorName: '极客小明',
            authorLevel: 6,
            message: '回复 @设计控 : 同意你的看法',
            atNameToMid: <String, int>{'设计控': 999},
          ),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess<List<OmniEmotePackage>>(<OmniEmotePackage>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 11 User Review Polish', () {
    test('AppController uses recommend -> dynamics -> mine and migrates legacy history',
        () async {
      final storage = MemoryKeyValueStorage();
      await storage.writeString(
        'app_sidebar_order_v1',
        '["history","watchLater","dynamics","favorites","recommend"]',
      );
      await storage.writeString(
        'app_sidebar_hidden_v1',
        '["history"]',
      );
      final controller = AppController(
        storage: storage,
        apiService: _Stage11FakeApi(),
      );
      await controller.init();

      expect(controller.sidebarOrder, <String>[
        'mine',
        'dynamics',
        'recommend',
        'listen',
        'swipe',
        'plugins',
      ]);
      expect(controller.hiddenSidebarIds, contains('mine'));
      expect(controller.hiddenSidebarIds, contains('recommend'));
      expect(AppController.defaultSidebarOrder, <String>[
        'recommend',
        'dynamics',
        'listen',
        'swipe',
        'plugins',
        'mine',
      ]);
    });

    testWidgets(
        'Collapsed rail shows icons only, Mine switches 3 tabs, expanded rail disables text selection',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage11FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      await app.setPureMode(false);

      final bus = OmniEventBus();
      final player = NoopPlayerController();
      addTearDown(player.dispose);
      final ctx = OmniModuleContext(
        eventBus: bus,
        playerController: player,
        apiService: api,
        storage: storage,
      );
      final registry = ModuleRegistry(
        moduleContext: ctx,
        modules: const <OmniModule>[],
      );

      await tester.pumpWidget(
        OmnibiliApp(
          appController: app,
          apiService: api,
          eventBus: bus,
          moduleContext: ctx,
          registry: registry,
          enableNativeFullscreen: false,
          playerControllerFactory: (_) => NoopPlayerController(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Collapse rail -> zero text labels inside the left rail.
      await tester.tap(find.byKey(const Key('sidebar_collapse_toggle')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('推荐'), findsNothing);
      expect(find.text('关注'), findsNothing);
      expect(find.text('我的'), findsNothing);
      expect(find.text('关注动态'), findsOneWidget);

      // Expand rail again and open 我的 -> switches 历史记录 / 我的收藏 / 稍后再看.
      await tester.tap(find.byKey(const Key('sidebar_collapse_toggle')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('我的'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('mine_tab_history')), findsOneWidget);
      expect(find.byKey(const Key('mine_tab_favorites')), findsOneWidget);
      expect(find.byKey(const Key('mine_tab_watch_later')), findsOneWidget);
      expect(find.text('历史记录视频'), findsOneWidget);

      await tester.tap(find.byKey(const Key('mine_tab_favorites')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('收藏夹视频'), findsOneWidget);

      await tester.tap(find.byKey(const Key('mine_tab_watch_later')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('稍后再看视频'), findsOneWidget);
    });

    testWidgets('UserSpaceView supports searching within UP space works',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _Stage11FakeApi();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UserSpaceView(
              apiService: api,
              mid: 888,
              uname: '极简设计',
              onVideoTap: (_) {},
              onLoginRequested: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('全部空间作品'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('space_search_field')), 'Flutter');
      await tester.tap(find.byKey(const Key('space_search_submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(api.lastSpaceMid, 888);
      expect(api.lastSpaceKeyword, 'Flutter');
      expect(find.text('空间搜索匹配: Flutter'), findsOneWidget);
    });

    testWidgets(
        'PlayerPage shows default bio with expand toggle, multi-P durations, and Danmaku settings panel',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage11FakeApi();
      final bus = OmniEventBus();
      final player = NoopPlayerController();
      addTearDown(player.dispose);
      final ctx = OmniModuleContext(
        eventBus: bus,
        playerController: player,
        apiService: api,
        storage: storage,
      );
      final registry = ModuleRegistry(
        moduleContext: ctx,
        modules: const <OmniModule>[],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: PlayerPage(
            initialItem: const OmniVideoItem(
              bvid: 'BV1stage11',
              aid: 1100,
              cid: 2100,
              title: 'Stage 11 详情与弹幕设置测试',
              coverUrl: '',
              authorName: '极简设计',
              authorMid: 888,
            ),
            apiService: api,
            playerController: player,
            moduleContext: ctx,
            registry: registry,
            enableNativeFullscreen: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      // Default expanded preview + 展开全部 toggle for long bio.
      expect(find.textContaining('这是一段非常非常长的视频简介内容'), findsOneWidget);
      expect(find.text('展开全部'), findsOneWidget);
      await tester.tap(find.byKey(const Key('player_desc_toggle')));
      await tester.pump();
      expect(find.text('收起'), findsOneWidget);

      // Multi-P header total duration & per-part duration.
      expect(find.text('分P选集 (2P · 共 08:25)'), findsOneWidget);
      expect(find.text('05:20'), findsOneWidget);
      expect(find.text('03:05'), findsOneWidget);

      // Official Danmaku settings popover.
      await tester.tap(find.byKey(const Key('player_danmaku_settings_button')));
      await tester.pump();
      expect(
        find.byKey(const Key('player_danmaku_settings_panel')),
        findsOneWidget,
      );
      expect(find.text('按类型屏蔽'), findsOneWidget);
      await tester.tap(find.text('滚动'));
      await tester.pump();
      final saved = await storage.readString('player_danmaku_settings_v1');
      expect(saved, contains('"blockScroll":true'));
    });

    testWidgets('OmniCommentsPanel blue @mention is clickable with mid & uname',
        (tester) async {
      final api = _Stage11FakeApi();
      int? tappedMid;
      String? tappedName;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OmniCommentsPanel(
              aid: 1100,
              apiService: api,
              onUserTap: (mid, uname) {
                tappedMid = mid;
                tappedName = uname;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final richFinder = find.text('回复 @设计控 : 同意你的看法', findRichText: true);
      expect(richFinder, findsOneWidget);
      // Tap near the blue @设计控 region.
      final rect = tester.getRect(richFinder);
      await tester.tapAt(Offset(rect.left + 46, rect.top + 8));
      await tester.pump();
      expect(tappedMid, 999);
      expect(tappedName, '设计控');
    });

    test('OmniCommentItem.formatCommentTime converts > 7 days to YYYY-MM-DD',
        () {
      final now = DateTime(2026, 11, 27, 15, 0);
      final oldCtime =
          now.subtract(const Duration(days: 423)).millisecondsSinceEpoch ~/
              1000;
      expect(
        OmniCommentItem.formatCommentTime(ctimeSeconds: oldCtime, now: now),
        '2025-09-30',
      );
      expect(
        OmniCommentItem.formatCommentTime(
          ctimeSeconds: 0,
          rawTimeDesc: '423天前发布',
          now: now,
        ),
        '2025-09-30',
      );
      expect(
        OmniCommentItem.formatCommentTime(
          ctimeSeconds: 0,
          rawTimeDesc: '4天前发布',
          now: now,
        ),
        '4天前',
      );
    });

    testWidgets(
        'PlayerPage BV pill copies bvid, multi-P rows share uniform width, and Mine page shows official layout',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final storage = MemoryKeyValueStorage();
      final api = _Stage11FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      final bus = OmniEventBus();
      final player = NoopPlayerController();
      addTearDown(player.dispose);
      final ctx = OmniModuleContext(
        eventBus: bus,
        playerController: player,
        apiService: api,
        storage: storage,
      );
      final registry = ModuleRegistry(
        moduleContext: ctx,
        modules: const <OmniModule>[],
      );

      await tester.pumpWidget(
        OmnibiliApp(
          appController: app,
          apiService: api,
          eventBus: bus,
          moduleContext: ctx,
          registry: registry,
          enableNativeFullscreen: false,
          playerControllerFactory: (_) => NoopPlayerController(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Mine page official profile banner + stats + history search.
      await tester.tap(find.text('我的'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('mine_profile_banner')), findsOneWidget);
      expect(find.byKey(const Key('mine_open_space_button')), findsOneWidget);
      expect(find.byKey(const Key('mine_history_search_field')), findsOneWidget);
      expect(find.text('历史记录视频'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('mine_history_search_field')),
        '不存在的词',
      );
      await tester.pump();
      expect(find.text('未找到匹配的历史记录'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('mine_history_search_field')),
        '',
      );
      await tester.pump();
      await tester.tap(find.text('历史记录视频'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // BV pill copy.
      await tester.tap(find.byKey(const Key('player_bvid_copy_pill')));
      await tester.pump();
      expect(copiedText, 'BV1hist01');

      // Multi-P uniform width.
      final p1Rect = tester.getRect(find.text('P1 第一集'));
      final p2Rect = tester.getRect(find.text('P2 第二集'));
      expect(p1Rect.width, p2Rect.width);
    });

    testWidgets('OmniCommentsPanel comment body & reply previews obey fontScale',
        (tester) async {
      final api = _Stage11FakeApi();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.25)),
            child: Scaffold(
              body: OmniCommentsPanel(
                aid: 1100,
                apiService: api,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final bodyRich = tester.widget<RichText>(
        find.text('回复 @设计控 : 同意你的看法', findRichText: true),
      );
      expect(bodyRich.textScaler, const TextScaler.linear(1.25));
    });

    test('AppController persists showEndRecommendations and autoPlayNext',
        () async {
      final storage = MemoryKeyValueStorage();
      final controller = AppController(
        storage: storage,
        apiService: _Stage11FakeApi(),
      );
      await controller.init();
      expect(controller.showEndRecommendations, isTrue);
      expect(controller.autoPlayNext, isFalse);

      await controller.setShowEndRecommendations(false);
      await controller.setAutoPlayNext(true);

      final restored = AppController(
        storage: storage,
        apiService: _Stage11FakeApi(),
      );
      await restored.init();
      expect(restored.showEndRecommendations, isFalse);
      expect(restored.autoPlayNext, isTrue);
    });

    testWidgets(
        'PlayerPage shows end-of-video replay + recommendations and respects showEndRecommendations',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage11FakeApi();
      final bus = OmniEventBus();
      final player = NoopPlayerController();
      addTearDown(player.dispose);
      final ctx = OmniModuleContext(
        eventBus: bus,
        playerController: player,
        apiService: api,
        storage: storage,
      );
      final registry = ModuleRegistry(
        moduleContext: ctx,
        modules: const <OmniModule>[],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: PlayerPage(
            initialItem: const OmniVideoItem(
              bvid: 'BV1stage15',
              aid: 1100,
              cid: 2100,
              title: 'Stage 15 播完重播与推荐测试',
              coverUrl: '',
              authorName: '极简设计',
              authorMid: 888,
            ),
            apiService: api,
            playerController: player,
            moduleContext: ctx,
            registry: registry,
            enableNativeFullscreen: false,
            showEndRecommendations: true,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      player.markCompleted();
      await tester.pump();
      expect(find.byKey(const Key('player_end_overlay')), findsOneWidget);
      expect(find.byKey(const Key('player_replay_button')), findsOneWidget);
      expect(find.byKey(const Key('player_end_rec_BV1rel001')), findsOneWidget);

      await tester.tap(find.byKey(const Key('player_replay_button')));
      await tester.pump();
      expect(find.byKey(const Key('player_end_overlay')), findsNothing);
      expect(player.currentState.isPlaying, isTrue);
      expect(player.currentState.position, Duration.zero);

      // Re-open with showEndRecommendations: false -> replay remains, recs hidden.
      final player2 = NoopPlayerController();
      addTearDown(player2.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: PlayerPage(
            initialItem: const OmniVideoItem(
              bvid: 'BV1stage15b',
              aid: 1100,
              cid: 2100,
              title: 'Stage 15 关闭推荐测试',
              coverUrl: '',
              authorName: '极简设计',
              authorMid: 888,
            ),
            apiService: api,
            playerController: player2,
            moduleContext: ctx,
            registry: registry,
            enableNativeFullscreen: false,
            showEndRecommendations: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      player2.markCompleted();
      await tester.pump();
      expect(find.byKey(const Key('player_end_overlay')), findsOneWidget);
      expect(find.byKey(const Key('player_replay_button')), findsOneWidget);
      expect(find.byKey(const Key('player_end_rec_BV1rel001')), findsNothing);
    });
  });
}
