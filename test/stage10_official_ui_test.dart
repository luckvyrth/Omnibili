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
import 'package:omnibili/core/plugin_api/omni_module.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/app.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/pages/settings_page.dart';

class _Stage10FakeApi implements BiliApiService {
  @override
  bool isLoggedIn = true;

  int? lastFollowedMid;
  bool? lastFollowAction;
  String? lastFetchedDetailBvid;
  int? lastFetchedSpaceMid;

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
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1stage10a',
        aid: 1001,
        cid: 2001,
        title: 'Stage 10 动态视频',
        coverUrl: '',
        authorName: '设计研究所',
        authorMid: 888,
        durationSeconds: 320,
        viewCount: 54000,
        pubDateText: '1小时前',
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> searchVideos({
    required String keyword,
    int page = 1,
  }) async {
    return ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1searchV1',
        aid: 2001,
        cid: 3001,
        title: '搜索视频: $keyword',
        coverUrl: '',
        authorName: '测试UP',
        authorMid: 555,
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniUserSearchItem>>> searchUsers({
    required String keyword,
    int page = 1,
  }) async {
    return const ApiSuccess<List<OmniUserSearchItem>>(<OmniUserSearchItem>[
      OmniUserSearchItem(
        mid: 888,
        uname: '极简设计研究所',
        faceUrl: '',
        usign: '专注苹果风与B站客户端体验',
        fans: 1094000,
        videos: 128,
        level: 6,
        isLive: true,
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
    lastFetchedSpaceMid = mid;
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1space01',
        aid: 3001,
        cid: 4001,
        title: 'UP主空间投稿视频',
        coverUrl: '',
        authorName: '极简设计研究所',
        authorMid: 888,
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    lastFetchedDetailBvid = bvid;
    return ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: bvid,
        aid: bvid == 'BV1rel002' ? 9002 : 9001,
        cid: bvid == 'BV1rel002' ? 5002 : 5001,
        title: bvid == 'BV1rel002' ? '相关推荐切换后的视频' : '主播放测试视频',
        description: '这是详细视频简介，用于验证展开和收起交互以及全局文本复制能力。',
        coverUrl: '',
        authorName: '极简设计研究所',
        authorMid: 888,
        authorFace: '',
        viewCount: 227000,
        danmakuCount: 940,
        likeCount: 1500,
        coinCount: 400,
        favoriteCount: 600,
        pubDate: 1761384305,
        pages: const <OmniVideoPage>[
          OmniVideoPage(cid: 5001, page: 1, partTitle: 'P1', durationSeconds: 180),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1rel002',
        aid: 9002,
        cid: 5002,
        title: '接下来播放：Apple HIG 细节解析',
        coverUrl: '',
        authorName: '前端工坊',
        authorMid: 777,
        durationSeconds: 410,
        viewCount: 83000,
        danmakuCount: 320,
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async {
    return const ApiSuccess<OmniAuthorCard>(
      OmniAuthorCard(
        mid: 888,
        name: '极简设计研究所',
        faceUrl: '',
        fans: 1094000,
        likeNum: 9548000,
        archiveCount: 128,
        isFollowing: false,
      ),
    );
  }

  @override
  Future<ApiResult<bool>> modifyRelation({
    required int fid,
    required bool follow,
  }) async {
    lastFollowedMid = fid;
    lastFollowAction = follow;
    return ApiSuccess<bool>(follow);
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
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async =>
      const ApiSuccess<OmniCommentPage>(
        OmniCommentPage(items: <OmniCommentItem>[], totalCount: 0),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 10 Official Bilibili UI & Feature Parity', () {
    test('parses user search, author card, related and space archive JSON', () {
      final user = OmniUserSearchItem.fromSearchUserJson(<String, dynamic>{
        'mid': 888,
        'uname': '<em class="keyword">极简</em>设计',
        'usign': 'UI 设计师',
        'upic': '//i0.hdslb.com/bfs/face/test.jpg',
        'fans': 123456,
        'videos': 42,
        'level': 6,
        'is_live': 1,
      });
      expect(user.mid, 888);
      expect(user.uname, '极简设计');
      expect(user.faceUrl, 'https://i0.hdslb.com/bfs/face/test.jpg');
      expect(user.isLive, isTrue);

      final card = OmniAuthorCard.fromCardApiJson(<String, dynamic>{
        'card': <String, dynamic>{
          'mid': '888',
          'name': '极简设计',
          'face': 'http://i0.hdslb.com/bfs/face/test.jpg',
        },
        'follower': 1094000,
        'like_num': 9548000,
        'archive_count': 128,
        'following': true,
      });
      expect(card.mid, 888);
      expect(card.fans, 1094000);
      expect(card.likeNum, 9548000);
      expect(card.isFollowing, isTrue);

      final rel = OmniVideoItem.fromRelatedJson(<String, dynamic>{
        'bvid': 'BV1rel',
        'aid': 99,
        'cid': 100,
        'title': '相关视频',
        'pic': '//i0.hdslb.com/a.jpg',
        'duration': 185,
        'owner': <String, dynamic>{'name': 'UP', 'mid': 7},
        'stat': <String, dynamic>{'view': 12000, 'danmaku': 80},
      });
      expect(rel.bvid, 'BV1rel');
      expect(rel.coverUrl, 'https://i0.hdslb.com/a.jpg');
      expect(rel.viewCount, 12000);

      final spaceItem = OmniVideoItem.fromSpaceArchiveJson(<String, dynamic>{
        'bvid': 'BV1sp',
        'aid': 55,
        'title': '空间视频',
        'pic': '//i0.hdslb.com/b.jpg',
        'author': 'UP',
        'mid': 7,
        'length': '05:10',
        'play': 3300,
        'video_review': 20,
      });
      expect(spaceItem.durationSeconds, 310);
      expect(spaceItem.viewCount, 3300);
      expect(
        OmniVideoItem.formatExactDateTime(1761384305),
        matches(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$')),
      );
    });

    testWidgets(
        'OmnibiliApp provides SelectionArea, frameless controls, user search & space',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage10FakeApi();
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

      // Global SelectionArea + frameless window controls are mounted.
      expect(find.byType(SelectionArea), findsOneWidget);
      expect(find.byKey(const Key('window_minimize_button')), findsOneWidget);
      expect(find.byKey(const Key('window_maximize_button')), findsOneWidget);
      expect(find.byKey(const Key('window_close_button')), findsOneWidget);

      // Submit search and switch to 用户 tab.
      await tester.enterText(find.byKey(const Key('top_search_field')), '极简');
      await tester.tap(find.byKey(const Key('top_search_submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.byKey(const Key('search_tab_user')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('search_user_card_888')), findsOneWidget);
      expect(find.text('极简设计研究所'), findsOneWidget);

      // Follow UP user from search card.
      await tester.tap(find.text('+ 关注'));
      await tester.pump();
      expect(api.lastFollowedMid, 888);
      expect(api.lastFollowAction, isTrue);
      expect(find.text('已关注'), findsOneWidget);

      // Open UP user space.
      await tester.tap(find.text('极简设计研究所'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('user_space_view')), findsOneWidget);
      expect(api.lastFetchedSpaceMid, 888);
      expect(find.text('UP主空间投稿视频'), findsOneWidget);
    });

    testWidgets(
        'PlayerPage renders official info panel, follow, collapsible desc & related videos',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage10FakeApi();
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
              bvid: 'BV1main01',
              aid: 9001,
              cid: 5001,
              title: '主播放测试视频',
              coverUrl: '',
              authorName: '极简设计研究所',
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

      expect(find.byType(SelectionArea), findsOneWidget);

      expect(find.byKey(const Key('window_close_button')), findsOneWidget);
      expect(find.byKey(const Key('player_author_card')), findsOneWidget);
      expect(find.text('109.4万粉丝 · 954.8万点赞'), findsOneWidget);
      expect(find.byKey(const Key('player_related_list')), findsOneWidget);
      expect(find.text('接下来播放：Apple HIG 细节解析'), findsOneWidget);

      // Short description is expanded by default.
      expect(
        find.text('这是详细视频简介，用于验证展开和收起交互以及全局文本复制能力。'),
        findsOneWidget,
      );

      // Follow author.
      await tester.tap(find.byKey(const Key('player_follow_button')));
      await tester.pump();
      expect(api.lastFollowedMid, 888);
      expect(api.lastFollowAction, isTrue);

      // Switch to related video in-place.
      await tester.tap(find.byKey(const Key('player_related_item_BV1rel002')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(api.lastFetchedDetailBvid, 'BV1rel002');
      expect(find.text('相关推荐切换后的视频'), findsWidgets);
    });

    testWidgets('SettingsPage renders right-hand anchor directory on wide view',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage10FakeApi();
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
        MaterialApp(
          home: Scaffold(
            body: SettingsPage(
              appController: app,
              registry: registry,
              onLoginRequested: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('settings_anchor_nav')), findsOneWidget);
      await tester.tap(find.byKey(const Key('settings_anchor_4')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    });
  });
}
