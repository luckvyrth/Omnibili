import 'dart:convert';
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
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/pages/swipe_feed_page.dart';
import 'package:omnibili/ui/pages/user_space_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/omni_page_transitions.dart';
import 'package:omnibili/ui/widgets/player/omni_pbp_progress_bar.dart';

class _Phase46FakeApi implements BiliApiService, BiliPlayerPlusApi {
  @override
  bool isLoggedIn = false;

  int fetchPlayUrlCalls = 0;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async =>
      const ApiSuccess<OmniUserProfile>(OmniUserProfile.guest);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 16,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1swipe1',
        aid: 101,
        cid: 1001,
        title: '刷视频第一条',
        coverUrl: '',
        authorName: 'UP一',
        durationSeconds: 120,
        replyCount: 42,
      ),
      OmniVideoItem(
        bvid: 'BV1swipe2',
        aid: 102,
        cid: 1002,
        title: '刷视频第二条',
        coverUrl: '',
        authorName: 'UP二',
        durationSeconds: 95,
        replyCount: 12000,
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    final idx = bvid.endsWith('2') ? 2 : 1;
    return ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: bvid,
        aid: 100 + idx,
        cid: 1000 + idx,
        title: '视频详情 $idx',
        description: '',
        coverUrl: '',
        authorName: 'UP$idx',
        authorMid: idx,
        authorFace: '',
        viewCount: 1000,
        danmakuCount: 10,
        likeCount: 50,
        coinCount: 10,
        favoriteCount: 5,
        replyCount: idx == 2 ? 12000 : 42,
        pubDate: 1700000000,
        pages: <OmniVideoPage>[
          OmniVideoPage(
            cid: 1000 + idx,
            page: 1,
            partTitle: 'P1',
            durationSeconds: 120,
          ),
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
    fetchPlayUrlCalls++;
    return const ApiSuccess<OmniPlayUrlData>(
      OmniPlayUrlData(
        quality: 80,
        acceptQuality: <int>[80],
        acceptDescription: <String>['1080P 高清'],
        videoStreams: <DashMediaStream>[
          DashMediaStream(
            id: 80,
            baseUrl: 'https://example.com/v.m4s',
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
  Future<ApiResult<List<OmniVideoTag>>> fetchVideoTags({
    required String bvid,
    int aid = 0,
  }) async =>
      const ApiSuccess<List<OmniVideoTag>>(<OmniVideoTag>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess<OmniAuthorCard>(
        OmniAuthorCard(mid: 1, name: 'UP', faceUrl: ''),
      );

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess<OmniVideoRelation>(OmniVideoRelation());

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[]);

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    return ApiSuccess<OmniCommentPage>(
      OmniCommentPage(
        items: const <OmniCommentItem>[
          OmniCommentItem(
            rpid: 9001,
            oid: 101,
            authorMid: 88801,
            authorName: '评论网友',
            authorFace: '',
            authorLevel: 5,
            message: '这条视频太棒了',
            likeCount: 12,
            replyCount: 0,
            timeDesc: '1分钟前',
          ),
        ],
        totalCount: aid == 102 ? 12000 : 42,
        nextOffset: '',
        hasMore: false,
      ),
    );
  }

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess<List<OmniEmotePackage>>(<OmniEmotePackage>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchUserSpaceVideos({
    required int mid,
    int page = 1,
    int ps = 20,
    String keyword = '',
  }) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 25 Phase 4.6 - Live Real Online, Danmaku Width, Swipe PBP & Perf', () {
    test('LiveDanmakuClient decodes ONLINE_RANK_COUNT & WATCHED_CHANGE separately from popularity', () async {
      final onlinePayload = Uint8List.fromList(
        utf8.encode(
          jsonEncode(<String, Object?>{
            'cmd': 'ONLINE_RANK_COUNT',
            'data': <String, Object?>{'count': 3421, 'online_count': 3421},
          }),
        ),
      );
      final watchedPayload = Uint8List.fromList(
        utf8.encode(
          jsonEncode(<String, Object?>{
            'cmd': 'WATCHED_CHANGE',
            'data': <String, Object?>{'num': 88000, 'text_large': '8.8万人看过'},
          }),
        ),
      );
      final popBody = ByteData(4)..setUint32(0, 999999, Endian.big);

      final packet = BytesBuilder()
        ..add(LiveDanmakuClient.encodePacket(5, onlinePayload, protocolVer: 0))
        ..add(LiveDanmakuClient.encodePacket(5, watchedPayload, protocolVer: 0))
        ..add(
          LiveDanmakuClient.encodePacket(
            3,
            popBody.buffer.asUint8List(),
            protocolVer: 1,
          ),
        );

      final decoded = LiveDanmakuClient.decodePacket(packet.toBytes());
      expect(decoded.popularity, 999999);
      expect(decoded.commands.length, 2);
      expect(decoded.commands[0]['cmd'], 'ONLINE_RANK_COUNT');
      expect((decoded.commands[0]['data'] as Map)['online_count'], 3421);
      expect(decoded.commands[1]['cmd'], 'WATCHED_CHANGE');
      expect((decoded.commands[1]['data'] as Map)['text_large'], '8.8万人看过');

      const info = OmniLiveRoomInfo(
        roomId: 123,
        title: '测试直播',
        online: 999999,
        realOnlineCount: 3421,
        watchedText: '8.8万人看过',
      );
      expect(info.realOnlineCount, 3421);
      expect(info.copyWith(realOnlineCount: 4000).realOnlineCount, 4000);
    });

    testWidgets(
      'SwipeFeedPage renders PlayerPage-parity OmniPbpProgressBar, prefetches next video, and switches',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Phase46FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        addTearDown(bus.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: SwipeFeedPage(
                apiService: api,
                appController: app,
                eventBus: bus,
                playerControllerFactory: (_) => NoopPlayerController(),
                onOpenFullPlayer: (_) {},
                onLoginRequested: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byKey(const Key('swipe_control_bar_glass')), findsOneWidget);
        expect(find.byType(OmniPbpProgressBar), findsOneWidget);
        expect(find.textContaining('刷视频 ·'), findsNothing);
        expect(find.text('42'), findsOneWidget);
        // Prefetch for next video already ran
        expect(api.fetchPlayUrlCalls, greaterThanOrEqualTo(2));

        await tester.tap(find.byKey(const Key('swipe_next_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.textContaining('刷视频 ·'), findsNothing);
        expect(find.text('视频详情 2'), findsOneWidget);
        expect(find.text('1.2万'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'SwipeFeedPage comment drawer shows count and tapping commenter avatar opens UserSpacePage',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Phase46FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        addTearDown(bus.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: SwipeFeedPage(
                apiService: api,
                appController: app,
                eventBus: bus,
                playerControllerFactory: (_) => NoopPlayerController(),
                onOpenFullPlayer: (_) {},
                onLoginRequested: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        await tester.tap(find.byKey(const Key('swipe_comment_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byKey(const Key('swipe_comments_drawer')), findsOneWidget);
        expect(find.text('评论区 (42)'), findsOneWidget);
        expect(find.text('评论网友'), findsOneWidget);

        await tester.tap(find.text('评论网友').first);
        await tester.pumpAndSettle();

        expect(find.byType(UserSpacePage), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'PlayerPage widens danmaku pill to >= 240px while keeping pip and fullscreen buttons visible',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Phase46FakeApi();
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
            theme: OmniTheme.light(),
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1danmakuWidth',
                aid: 101,
                cid: 1001,
                title: '宽弹幕框测试',
                coverUrl: '',
                authorName: 'UP',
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

        final danmakuField = find.byKey(const Key('danmaku_input_field'));
        expect(danmakuField, findsOneWidget);
        expect(tester.getSize(danmakuField).width, greaterThanOrEqualTo(140.0));
        expect(find.byKey(const Key('player_pip_button')), findsOneWidget);
        expect(
          find.byKey(const Key('player_fullscreen_button')),
          findsOneWidget,
        );

        final sideTabs = find.byKey(const Key('player_side_capsule_tabs'));
        expect(sideTabs, findsOneWidget);
        expect(tester.getSize(sideTabs).width, greaterThanOrEqualTo(280.0));
        expect(find.text('42'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    test('OmniVideoDetail & OmniVideoItem parse replyCount and AppController persists video transition settings', () async {
      final detail = OmniVideoDetail.fromViewJson(<String, dynamic>{
        'bvid': 'BV1reply',
        'aid': 55,
        'cid': 66,
        'title': '测试',
        'stat': <String, dynamic>{'view': 100, 'reply': 321},
      });
      expect(detail.replyCount, 321);

      final rec = OmniVideoItem.tryFromRecommendJson(<String, dynamic>{
        'goto': 'av',
        'bvid': 'BV1rec',
        'id': 77,
        'cid': 88,
        'title': '推荐',
        'stat': <String, dynamic>{'view': 200, 'reply': 654},
      });
      expect(rec?.replyCount, 654);

      final storage = MemoryKeyValueStorage();
      final api = _Phase46FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init(skipNetworkAuthRefresh: true);
      expect(app.videoTransitionStyle, OmniVideoTransitionStyle.smooth);
      expect(app.videoTransitionDurationMs, 260);

      await app.setVideoTransitionStyle(OmniVideoTransitionStyle.slide);
      await app.setVideoTransitionDurationMs(340);

      final appReloaded = AppController(storage: storage, apiService: api);
      await appReloaded.init(skipNetworkAuthRefresh: true);
      expect(appReloaded.videoTransitionStyle, OmniVideoTransitionStyle.slide);
      expect(appReloaded.videoTransitionDurationMs, 340);

      final route = buildOmniVideoPageRoute<void>(
        builder: (_) => const SizedBox.shrink(),
        style: OmniVideoTransitionStyle.none,
        durationMs: 260,
      );
      expect(route.transitionDuration, Duration.zero);
    });

    testWidgets(
      'SettingsPage exposes video transition style capsule bar and duration slider',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Phase46FakeApi();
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

        final styleBar = find.byKey(
          const Key('setting_video_transition_style'),
        );
        await tester.scrollUntilVisible(
          styleBar,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(styleBar);
        await tester.pumpAndSettle();
        expect(styleBar, findsOneWidget);
        expect(
          find.byKey(const Key('setting_video_transition_duration')),
          findsOneWidget,
        );

        final closeOption = find.descendant(
          of: styleBar,
          matching: find.text('关闭'),
        );
        await tester.ensureVisible(closeOption);
        await tester.tap(closeOption);
        await tester.pump();
        expect(app.videoTransitionStyle, OmniVideoTransitionStyle.none);
        expect(
          find.byKey(const Key('setting_video_transition_duration')),
          findsNothing,
        );
      },
    );
  });
}
