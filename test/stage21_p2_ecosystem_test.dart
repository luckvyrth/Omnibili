import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/live/live_danmaku_client.dart';
import 'package:omnibili/core/models/content_ecosystem.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/models/video_interaction.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/plugin_api/omni_module.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/state/feed_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/app.dart';
import 'package:omnibili/ui/pages/discovery_hub_page.dart';
import 'package:omnibili/ui/pages/live_hub_page.dart';
import 'package:omnibili/ui/pages/live_room_page.dart';
import 'package:omnibili/ui/pages/pgc_hub_page.dart';
import 'package:omnibili/ui/pages/rich_dynamics_page.dart';

class _Stage21FakeApi implements BiliApiService, BiliContentEcosystemApi {
  String lastSearchOrder = '';
  int lastSearchDuration = 0;
  bool followedSeason = false;
  bool likedDynamic = false;
  final List<String> sentLiveMsgs = <String>[];

  @override
  bool get isLoggedIn => true;

  @override
  void updateNetworkConfig(dynamic config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async =>
      const ApiSuccess(
        OmniUserProfile(
          mid: 1001,
          uname: 'TestUser',
          faceUrl: '',
          level: 6,
          isLogin: true,
        ),
      );

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async =>
      const ApiSuccess(<OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1dyn000001',
          aid: 1,
          title: '关注动态视频',
          coverUrl: '',
          authorName: 'UP主A',
        ),
      ]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 20,
  }) async =>
      const ApiSuccess(<OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1rcmd000001',
          aid: 2,
          title: '推荐视频1',
          coverUrl: '',
          authorName: 'UP主B',
        ),
      ]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchPopularVideos({
    int page = 1,
    int pageSize = 20,
  }) async =>
      const ApiSuccess(<OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1hot000001',
          aid: 10,
          title: '热门榜视频A',
          coverUrl: '',
          authorName: '热门UP',
        ),
      ]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRankingVideos({
    int rid = 0,
  }) async =>
      ApiSuccess(<OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1rank000001',
          aid: 11,
          title: '排行榜视频 rid=$rid',
          coverUrl: '',
          authorName: '榜单UP',
        ),
      ]);

  @override
  Future<ApiResult<List<OmniWeeklySeriesItem>>> fetchWeeklySeriesList() async =>
      const ApiSuccess(<OmniWeeklySeriesItem>[
        OmniWeeklySeriesItem(
          number: 299,
          subject: '本周精选',
          name: '第299期',
        ),
      ]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchWeeklySeriesVideos(
    int number,
  ) async =>
      ApiSuccess(<OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1week000001',
          aid: 12,
          title: '每周必看第$number期视频',
          coverUrl: '',
          authorName: '周刊UP',
        ),
      ]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchPreciousVideos() async =>
      const ApiSuccess(<OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1prec000001',
          aid: 13,
          title: '入站必刷镇站之宝',
          coverUrl: '',
          authorName: '传说UP',
        ),
      ]);

  @override
  Future<ApiResult<List<OmniHotSearchWord>>> fetchHotSearchWords() async =>
      const ApiSuccess(<OmniHotSearchWord>[
        OmniHotSearchWord(
          keyword: '热搜词1',
          showName: '热搜词1',
          position: 1,
          isHot: true,
        ),
      ]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> searchVideos({
    required String keyword,
    int page = 1,
  }) async =>
      searchVideosFiltered(keyword: keyword, page: page);

  @override
  Future<ApiResult<List<OmniUserSearchItem>>> searchUsers({
    required String keyword,
    int page = 1,
  }) async =>
      const ApiSuccess(<OmniUserSearchItem>[]);

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess(<OmniEmotePackage>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> searchVideosFiltered({
    required String keyword,
    int page = 1,
    OmniSearchOrder order = OmniSearchOrder.totalrank,
    OmniSearchDuration duration = OmniSearchDuration.all,
  }) async {
    lastSearchOrder = order.paramValue;
    lastSearchDuration = duration.paramValue;
    return ApiSuccess(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1srch000001',
        aid: 20,
        title: '搜索:$keyword (${order.paramValue})',
        coverUrl: '',
        authorName: 'UP主',
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniSearchPgcItem>>> searchPgc({
    required String keyword,
    int page = 1,
  }) async =>
      ApiSuccess(<OmniSearchPgcItem>[
        OmniSearchPgcItem(
          seasonId: 9001,
          title: '番剧搜索:$keyword',
          seasonTypeName: '番剧',
          score: 9.8,
        ),
      ]);

  @override
  Future<ApiResult<List<OmniSearchLiveItem>>> searchLiveRooms({
    required String keyword,
    int page = 1,
  }) async =>
      ApiSuccess(<OmniSearchLiveItem>[
        OmniSearchLiveItem(
          roomId: 7788,
          title: '直播搜索:$keyword',
          uname: '主播A',
          online: 1234,
        ),
      ]);

  @override
  Future<ApiResult<List<OmniSearchArticleItem>>> searchArticles({
    required String keyword,
    int page = 1,
  }) async =>
      ApiSuccess(<OmniSearchArticleItem>[
        OmniSearchArticleItem(
          id: 5566,
          title: '专栏搜索:$keyword',
          authorName: '作者A',
          viewCount: 500,
        ),
      ]);

  @override
  Future<ApiResult<List<OmniDynamicItem>>> fetchRichDynamics({
    String type = 'all',
    String? offset,
  }) async =>
      ApiSuccess(<OmniDynamicItem>[
        OmniDynamicItem(
          id: '998877',
          type: OmniDynamicType.draw,
          commentIdStr: '998877',
          commentType: 11,
          authorMid: 88,
          authorName: '图文UP',
          pubTimeText: '刚刚',
          text: '富媒体图文动态正文',
          likeCount: 10,
          commentCount: 2,
          isLiked: likedDynamic,
        ),
      ]);

  @override
  Future<ApiResult<OmniDynamicItem>> fetchDynamicDetail(
    String dynamicId,
  ) async =>
      ApiSuccess(
        OmniDynamicItem(
          id: dynamicId,
          type: OmniDynamicType.draw,
          commentIdStr: dynamicId,
          commentType: 11,
          authorName: '图文UP',
          text: '富媒体图文动态正文',
        ),
      );

  @override
  Future<ApiResult<bool>> thumbDynamic({
    required String dynamicId,
    required bool like,
  }) async {
    likedDynamic = like;
    return const ApiSuccess(true);
  }

  @override
  Future<ApiResult<OmniCommentPage>> fetchTypedComments({
    required int oid,
    required int type,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async =>
      ApiSuccess(
        OmniCommentPage(
          items: <OmniCommentItem>[
            OmniCommentItem(
              rpid: 7001,
              oid: oid,
              authorMid: 88,
              authorName: '评论路人',
              message: '动态评论测试',
            ),
          ],
          totalCount: 1,
        ),
      );

  @override
  Future<ApiResult<OmniCommentItem>> addTypedComment({
    required int oid,
    required int type,
    required String message,
    int? rootRpid,
    int? parentRpid,
  }) async =>
      ApiSuccess(
        OmniCommentItem(
          rpid: 7002,
          oid: oid,
          authorMid: 1001,
          authorName: 'TestUser',
          message: message,
        ),
      );

  @override
  Future<ApiResult<List<OmniPgcCardItem>>> fetchPgcIndex({
    int seasonType = 1,
    int page = 1,
  }) async =>
      const ApiSuccess(<OmniPgcCardItem>[
        OmniPgcCardItem(
          seasonId: 5001,
          title: '葬送的芙莉莲',
          score: '9.9',
          indexShow: '全28话',
        ),
      ]);

  @override
  Future<ApiResult<List<OmniPgcTimelineDay>>> fetchPgcTimeline({
    int types = 1,
  }) async =>
      const ApiSuccess(<OmniPgcTimelineDay>[
        OmniPgcTimelineDay(
          date: '11-27',
          dayOfWeek: 5,
          isToday: true,
          episodes: <OmniPgcTimelineEpisode>[
            OmniPgcTimelineEpisode(
              seasonId: 5001,
              epId: 8001,
              title: '迷宫饭',
              pubIndex: '第12话',
              pubTime: '22:30',
            ),
          ],
        ),
      ]);

  @override
  Future<ApiResult<List<OmniPgcCardItem>>> fetchMyFollowPgc({
    required int mid,
    int type = 1,
    int page = 1,
  }) async =>
      const ApiSuccess(<OmniPgcCardItem>[]);

  @override
  Future<ApiResult<OmniPgcSeasonDetail>> fetchPgcSeasonDetail({
    int? seasonId,
    int? epId,
  }) async =>
      ApiSuccess(
        OmniPgcSeasonDetail(
          seasonId: seasonId ?? 5001,
          title: '葬送的芙莉莲',
          score: '9.9',
          evaluate: '勇者一行打倒魔王之后的故事。',
          isFollowed: followedSeason,
          episodes: const <OmniPgcEpisode>[
            OmniPgcEpisode(
              epId: 8001,
              aid: 100,
              cid: 200,
              bvid: 'BV1pgc000001',
              title: '第1话',
              longTitle: '冒险的终点',
              skipOpStart: 10,
              skipOpEnd: 90,
            ),
          ],
        ),
      );

  @override
  Future<ApiResult<bool>> followPgcSeason({
    required int seasonId,
    required bool follow,
  }) async {
    followedSeason = follow;
    return const ApiSuccess(true);
  }

  @override
  Future<ApiResult<OmniPlayUrlData>> fetchPgcPlayUrl({
    required int epId,
    required int cid,
    int qn = 80,
  }) async =>
      const ApiFailure('mock');

  @override
  Future<ApiResult<List<OmniLiveRoomCard>>> fetchFollowingLiveRooms({
    int page = 1,
  }) async =>
      const ApiSuccess(<OmniLiveRoomCard>[
        OmniLiveRoomCard(
          roomId: 6601,
          title: '关注主播正在开播',
          uname: '关注主播',
          online: 520,
        ),
      ]);

  @override
  Future<ApiResult<List<OmniLiveRoomCard>>> fetchRecommendLiveRooms({
    int page = 1,
    int parentAreaId = 0,
    int areaId = 0,
  }) async =>
      const ApiSuccess(<OmniLiveRoomCard>[
        OmniLiveRoomCard(
          roomId: 6602,
          title: '推荐直播间',
          uname: '推荐主播',
          areaName: '网游',
          online: 8888,
        ),
      ]);

  @override
  Future<ApiResult<List<OmniLiveArea>>> fetchLiveAreas() async =>
      const ApiSuccess(<OmniLiveArea>[
        OmniLiveArea(id: 2, parentId: 2, name: '网游'),
      ]);

  @override
  Future<ApiResult<OmniLiveRoomInfo>> fetchLiveRoomInfo(int roomId) async =>
      ApiSuccess(
        OmniLiveRoomInfo(
          roomId: roomId,
          title: '测试直播间标题',
          uname: '测试主播',
          online: 999,
        ),
      );

  @override
  Future<ApiResult<OmniLivePlayStream>> fetchLivePlayUrl({
    required int roomId,
    int qn = 10000,
  }) async =>
      const ApiSuccess(
        OmniLivePlayStream(
          streamUrl: '',
          currentQn: 10000,
          acceptQn: <int>[10000, 400],
          qnDescMap: <int, String>{10000: '原画', 400: '蓝光'},
        ),
      );

  @override
  Future<ApiResult<OmniLiveDanmakuToken>> fetchLiveDanmakuToken(
    int roomId,
  ) async =>
      const ApiSuccess(OmniLiveDanmakuToken(token: 'tok'));

  @override
  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveDanmakuHistory(
    int roomId,
  ) async =>
      ApiSuccess(<OmniLiveChatMessage>[
        OmniLiveChatMessage(
          uid: 1,
          uname: '老观众',
          text: '历史弹幕1',
          timestamp: DateTime(2026),
        ),
      ]);

  @override
  Future<ApiResult<bool>> sendLiveDanmaku({
    required int roomId,
    required String msg,
  }) async {
    sentLiveMsgs.add(msg);
    return const ApiSuccess(true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 21 P2 Models & Protocol', () {
    test('OmniDynamicItem.fromWebJson parses draw, vote, and nested forward',
        () {
      final raw = <String, dynamic>{
        'id_str': '12345',
        'type': 'DYNAMIC_TYPE_FORWARD',
        'basic': <String, dynamic>{
          'comment_id_str': '54321',
          'comment_type': 17,
        },
        'modules': <String, dynamic>{
          'module_author': <String, dynamic>{
            'mid': 10,
            'name': '转发者',
            'face': '//i0.hdslb.com/a.jpg',
            'pub_time': '5分钟前',
          },
          'module_dynamic': <String, dynamic>{
            'desc': <String, dynamic>{'text': '转发评论'},
            'additional': <String, dynamic>{
              'type': 'ADDITIONAL_TYPE_VOTE',
              'vote': <String, dynamic>{
                'desc': '周末看什么?',
                'items': <dynamic>[
                  <String, dynamic>{'desc': '番剧'},
                  <String, dynamic>{'desc': '直播'},
                ],
              },
            },
          },
          'module_stat': <String, dynamic>{
            'like': <String, dynamic>{'count': 12, 'status': true},
            'comment': <String, dynamic>{'count': 3},
            'forward': <String, dynamic>{'count': 1},
          },
        },
        'orig': <String, dynamic>{
          'id_str': '10000',
          'type': 'DYNAMIC_TYPE_DRAW',
          'modules': <String, dynamic>{
            'module_author': <String, dynamic>{'name': '原作者'},
            'module_dynamic': <String, dynamic>{
              'desc': <String, dynamic>{'text': '原图文内容'},
              'major': <String, dynamic>{
                'type': 'MAJOR_TYPE_DRAW',
                'draw': <String, dynamic>{
                  'items': <dynamic>[
                    <String, dynamic>{'src': '//i0.hdslb.com/pic1.png'},
                  ],
                },
              },
            },
          },
        },
      };

      final item = OmniDynamicItem.fromWebJson(raw);
      expect(item.id, '12345');
      expect(item.type, OmniDynamicType.forward);
      expect(item.authorFace, 'https://i0.hdslb.com/a.jpg');
      expect(item.isLiked, isTrue);
      expect(item.voteTitle, '周末看什么?');
      expect(item.voteOptions, <String>['番剧', '直播']);
      expect(item.origDynamic, isNotNull);
      expect(item.origDynamic!.authorName, '原作者');
      expect(item.origDynamic!.imageUrls, <String>[
        'https://i0.hdslb.com/pic1.png',
      ]);
    });

    test('LiveDanmakuClient encodes and decodes plain, zlib, and popularity',
        () {
      final auth = LiveDanmakuClient.buildAuthPacket(
        roomId: 123,
        uid: 456,
        token: 'abc',
      );
      expect(auth.length, greaterThan(16));
      final header = ByteData.sublistView(auth);
      expect(header.getUint32(0, Endian.big), auth.length);
      expect(header.getUint32(8, Endian.big), 7);

      // Popularity frame (opCode=3)
      final popBody = ByteData(4)..setUint32(0, 9527, Endian.big);
      final popPacket = LiveDanmakuClient.encodePacket(
        3,
        popBody.buffer.asUint8List(),
      );
      final decodedPop = LiveDanmakuClient.decodePacket(popPacket);
      expect(decodedPop.popularity, 9527);

      // Zlib-compressed DANMU_MSG + SUPER_CHAT_MESSAGE (protover=2)
      final danmuFrame = LiveDanmakuClient.encodePacket(
        5,
        Uint8List.fromList(
          utf8.encode(
            jsonEncode(<String, dynamic>{
              'cmd': 'DANMU_MSG',
              'info': <dynamic>[
                <dynamic>[0, 1, 25, 16777215],
                '你好世界',
                <dynamic>[99, '测试水友'],
                <dynamic>[5, '粉丝牌'],
              ],
            }),
          ),
        ),
        protocolVer: 0,
      );
      final compressed = Uint8List.fromList(ZLibEncoder().convert(danmuFrame));
      final outer = LiveDanmakuClient.encodePacket(
        5,
        compressed,
        protocolVer: 2,
      );
      final decoded = LiveDanmakuClient.decodePacket(outer);
      expect(decoded.commands.length, 1);
      final chat = LiveDanmakuClient.parseCommand(decoded.commands.first);
      expect(chat, isNotNull);
      expect(chat!.uname, '测试水友');
      expect(chat.text, '你好世界');
      expect(chat.medalName, '粉丝牌');
      expect(chat.medalLevel, 5);
    });

    test('AppController persists searchHistory, showDiscoveryTabs, autoSkipPgcOpEd',
        () async {
      final storage = MemoryKeyValueStorage();
      final api = _Stage21FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();

      expect(app.showDiscoveryTabs, isTrue);
      expect(app.autoSkipPgcOpEd, isFalse);

      await app.setShowDiscoveryTabs(false);
      await app.setAutoSkipPgcOpEd(true);
      await app.addSearchHistory('Flutter');
      await app.addSearchHistory('Bilibili');
      await app.addSearchHistory('Flutter'); // deduplicate to top

      expect(app.searchHistory, <String>['Flutter', 'Bilibili']);

      final restored = AppController(storage: storage, apiService: api);
      await restored.init();
      expect(restored.showDiscoveryTabs, isFalse);
      expect(restored.autoSkipPgcOpEd, isTrue);
      expect(restored.searchHistory, <String>['Flutter', 'Bilibili']);

      await restored.removeSearchHistory('Flutter');
      expect(restored.searchHistory, <String>['Bilibili']);
      await restored.clearSearchHistory();
      expect(restored.searchHistory, isEmpty);
    });
  });

  group('Stage 21 P2 UI Integration', () {
    testWidgets('DiscoveryHubPage switches Popular, Rank, Weekly, and Precious',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage21FakeApi();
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
      final rcmd = FeedController((_) => api.fetchRecommend());
      addTearDown(rcmd.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiscoveryHubPage(
              recommendController: rcmd,
              apiService: api,
              appController: app,
              eventBus: bus,
              moduleContext: ctx,
              registry: registry,
              enableNativeFullscreen: false,
              onVideoTap: (_) {},
              onLoginRequested: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('discovery_tab_hot')));
      await tester.pumpAndSettle();
      expect(find.text('热门榜视频A'), findsOneWidget);

      await tester.tap(find.byKey(const Key('discovery_tab_rank')));
      await tester.pumpAndSettle();
      expect(find.text('排行榜视频 rid=0'), findsOneWidget);

      await tester.tap(find.byKey(const Key('discovery_tab_weekly')));
      await tester.pumpAndSettle();
      expect(find.text('每周必看第299期视频'), findsOneWidget);

      await tester.tap(find.byKey(const Key('discovery_tab_precious')));
      await tester.pumpAndSettle();
      expect(find.text('入站必刷镇站之宝'), findsOneWidget);
    });

    testWidgets(
        'DesktopShell shows search popover hotwords and 5-tab filtered search',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage21FakeApi();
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
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('top_search_field')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('hot_word_0')), findsOneWidget);
      expect(find.text('热搜词1'), findsOneWidget);

      await tester.tap(find.byKey(const Key('hot_word_0')));
      await tester.pumpAndSettle();
      expect(find.text('搜索:热搜词1 (totalrank)'), findsOneWidget);
      expect(app.searchHistory, contains('热搜词1'));

      await tester.tap(find.byKey(const Key('search_order_click')));
      await tester.pumpAndSettle();
      expect(api.lastSearchOrder, 'click');

      await tester.tap(find.byKey(const Key('search_tab_pgc')));
      await tester.pumpAndSettle();
      expect(find.text('番剧搜索:热搜词1'), findsOneWidget);

      await tester.tap(find.byKey(const Key('search_tab_live')));
      await tester.pumpAndSettle();
      expect(find.text('直播搜索:热搜词1'), findsOneWidget);

      await tester.tap(find.byKey(const Key('search_tab_article')));
      await tester.pumpAndSettle();
      expect(find.text('专栏搜索:热搜词1'), findsOneWidget);
    });

    testWidgets(
        'RichDynamicsHostPage likes dynamic and opens DynamicDetailPage',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage21FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      final dynCtrl = FeedController((_) => api.fetchDynamics());
      addTearDown(dynCtrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RichDynamicsHostPage(
              videoDynamicsController: dynCtrl,
              apiService: api,
              appController: app,
              onVideoTap: (_) {},
              onLoginRequested: () {},
              enableNativeFullscreen: false,
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('dynamics_mode_all')));
      await tester.pumpAndSettle();
      expect(find.text('富媒体图文动态正文'), findsOneWidget);

      await tester.tap(find.byKey(const Key('rich_dyn_like_998877')));
      await tester.pumpAndSettle();
      expect(api.likedDynamic, isTrue);

      await tester.tap(find.byKey(const Key('rich_dyn_comment_998877')));
      await tester.pumpAndSettle();
      expect(find.text('动态评论测试'), findsOneWidget);
    });

    testWidgets('PgcHubPage and PgcDetailPage support timeline & follow toggle',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage21FakeApi();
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
            body: PgcHubPage(
              apiService: api,
              appController: app,
              eventBus: bus,
              moduleContext: ctx,
              registry: registry,
              enableNativeFullscreen: false,
              onLoginRequested: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('葬送的芙莉莲'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pgc_tab_timeline')));
      await tester.pumpAndSettle();
      expect(find.text('迷宫饭'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pgc_tab_index')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pgc_card_5001')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('pgc_ep_8001')), findsOneWidget);
      await tester.tap(find.byKey(const Key('pgc_follow_btn')));
      await tester.pumpAndSettle();
      expect(api.followedSeason, isTrue);
      expect(
        find.descendant(
          of: find.byKey(const Key('pgc_follow_btn')),
          matching: find.text('已追番'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('LiveHubPage and LiveRoomPage load chat and send live danmaku',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage21FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      final bus = OmniEventBus();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveHubPage(
              apiService: api,
              appController: app,
              eventBus: bus,
              playerControllerFactory: (_) => NoopPlayerController(),
              enableNativeFullscreen: false,
              onLoginRequested: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('推荐直播间'), findsOneWidget);

      await tester.tap(find.byKey(const Key('live_tab_follow')));
      await tester.pumpAndSettle();
      expect(find.text('关注主播正在开播'), findsOneWidget);

      // Direct LiveRoomPage test with WebSocket disabled
      final roomPlayer = NoopPlayerController();
      addTearDown(roomPlayer.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: LiveRoomPage(
            roomId: 6602,
            apiService: api,
            appController: app,
            eventBus: bus,
            playerController: roomPlayer,
            enableWebSocket: false,
            enableNativeFullscreen: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('历史弹幕1'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('live_chat_input')),
        '主播666',
      );
      await tester.tap(find.byKey(const Key('live_chat_send_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(api.sentLiveMsgs, contains('主播666'));
      expect(find.text('测试主播'), findsOneWidget);
      expect(find.text('适应'), findsOneWidget);
    });

    test('OmniLiveRoomCard parses room_cover and text_small and hides 0 人气', () {
      final followRoom = OmniLiveRoomCard.fromJson(<String, dynamic>{
        'roomid': 8899,
        'title': '关注主播测试',
        'uname': '意识DT',
        'cover': '',
        'room_cover': 'http://i0.hdslb.com/bfs/live/test_cover.jpg',
        'text_small': '2.5万',
        'area_name': '绝地求生',
      });
      expect(
        followRoom.coverUrl,
        'https://i0.hdslb.com/bfs/live/test_cover.jpg',
      );
      expect(followRoom.watchedText, '2.5万');
      expect(followRoom.areaName, '绝地求生');

      final webMainRoom = OmniLiveRoomCard.fromJson(<String, dynamic>{
        'roomid': 7788,
        'title': '推荐主播测试',
        'uname': '老飞宇',
        'cover': 'https://i0.hdslb.com/bfs/live/rec.jpg',
        'online': 612176,
        'watched_show': <String, dynamic>{'text_small': '12.7万', 'num': 127578},
      });
      expect(webMainRoom.coverUrl, 'https://i0.hdslb.com/bfs/live/rec.jpg');
      expect(webMainRoom.watchedText, '12.7万');
      expect(webMainRoom.online, 612176);
    });
  });
}
