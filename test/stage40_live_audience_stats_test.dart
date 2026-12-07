import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/models/content_ecosystem.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/ui/pages/live_room_page.dart';
import 'package:omnibili/ui/pages/user_space_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/live/omni_live_audience_dialog.dart';

class _LiveStatsFakeApi
    implements
        BiliApiService,
        BiliContentEcosystemApi,
        BiliLiveInteractiveApi,
        BiliLiveAudienceApi {
  int onlineFetchCount = 0;
  int roomInfoFetchCount = 0;
  int? fetchedUserSpaceMid;

  @override
  bool get isLoggedIn => true;

  @override
  String get liveBuvid => 'buvid3_test';

  @override
  void updateNetworkConfig(dynamic config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async =>
      const ApiSuccess(
        OmniUserProfile(
          mid: 1001,
          uname: 'ViewerSelf',
          faceUrl: '',
          level: 6,
          isLogin: true,
        ),
      );

  @override
  Future<ApiResult<OmniLiveRoomInfo>> fetchLiveRoomInfo(int roomId) async {
    roomInfoFetchCount++;
    final online = onlineFetchCount >= 2 ? 25999 : 24680;
    return ApiSuccess(
      OmniLiveRoomInfo(
        roomId: roomId,
        uid: 946974,
        title: '【4K60】年度桌面工作流开箱',
        uname: '影视飓风官方直播间',
        areaName: '数码 · 科技',
        online: 128000,
        realOnlineCount: online,
        watchedText: '18.5万人看过',
        liveStatus: 1,
        description: '<p>每周五晚 8 点准时开播</p>',
      ),
    );
  }

  @override
  Future<ApiResult<OmniLivePlayStream>> fetchLivePlayUrl({
    required int roomId,
    int qn = 10000,
  }) async =>
      const ApiFailure('offline test');

  @override
  Future<ApiResult<OmniLiveDanmakuToken>> fetchLiveDanmakuToken(
    int roomId,
  ) async =>
      const ApiFailure('offline test');

  @override
  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveDanmakuHistory(
    int roomId,
  ) async =>
      const ApiSuccess(<OmniLiveChatMessage>[]);

  @override
  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveSuperChats(
    int roomId,
  ) async =>
      const ApiSuccess(<OmniLiveChatMessage>[]);

  @override
  Future<ApiResult<OmniLiveAnchorLot?>> fetchLiveAnchorLot(int roomId) async =>
      const ApiSuccess<OmniLiveAnchorLot?>(null);

  @override
  Future<ApiResult<List<OmniLiveEmotePackage>>> fetchLiveEmoticons(
    int roomId,
  ) async =>
      const ApiSuccess(<OmniLiveEmotePackage>[]);

  @override
  Future<ApiResult<OmniLiveOnlineRankPage>> fetchLiveOnlineRank({
    required int roomId,
    required int ruid,
    int page = 1,
    int pageSize = 50,
  }) async {
    onlineFetchCount++;
    final updatedCount = onlineFetchCount >= 2 ? 25999 : 24680;
    return ApiSuccess(
      OmniLiveOnlineRankPage(
        onlineNum: updatedCount,
        items: const <OmniLiveAudienceMember>[
          OmniLiveAudienceMember(
            uid: 2001,
            uname: '榜一极客观众',
            rank: 1,
            score: 8800,
            guardLevel: 1,
            medalName: '飓风',
            medalLevel: 26,
          ),
          OmniLiveAudienceMember(
            uid: 2002,
            uname: '二号弹幕水友',
            rank: 2,
            score: 3200,
            guardLevel: 3,
          ),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<OmniLiveGuardListPage>> fetchLiveGuardList({
    required int roomId,
    required int ruid,
    int page = 1,
    int pageSize = 20,
  }) async =>
      const ApiSuccess(
        OmniLiveGuardListPage(
          totalCount: 18,
          items: <OmniLiveAudienceMember>[
            OmniLiveAudienceMember(
              uid: 3001,
              uname: '大航海提督大人',
              rank: 1,
              guardLevel: 2,
              medalName: '飓风',
              medalLevel: 21,
            ),
          ],
        ),
      );

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async {
    fetchedUserSpaceMid = mid;
    return ApiSuccess(
      OmniAuthorCard(
        mid: mid,
        name: mid == 2001 ? '榜一极客观众' : '主播空间',
        faceUrl: '',
        fans: 420,
      ),
    );
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchUserSpaceVideos({
    required int mid,
    int page = 1,
    int ps = 20,
    String keyword = '',
  }) async =>
      const ApiSuccess(<OmniVideoItem>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 40 Live Room Editorial Stats & Ranked Audience', () {
    test('OmniLiveAudienceMember parses online rank and guard JSON', () {
      final online = OmniLiveAudienceMember.fromOnlineRankJson(<String, dynamic>{
        'uid': 2001,
        'name': '高能观众A',
        'face': '//i0.hdslb.com/bfs/face/a.jpg',
        'userRank': 1,
        'score': '4500',
        'guard_level': 1,
        'medal_info': <String, dynamic>{
          'medal_name': '飓风',
          'medal_level': 24,
        },
      });
      expect(online.uid, 2001);
      expect(online.uname, '高能观众A');
      expect(online.faceUrl, 'https://i0.hdslb.com/bfs/face/a.jpg');
      expect(online.rank, 1);
      expect(online.score, 4500);
      expect(online.guardLabel, '总督');
      expect(online.medalName, '飓风');
      expect(online.medalLevel, 24);

      final guard = OmniLiveAudienceMember.fromGuardJson(<String, dynamic>{
        'uid': 3001,
        'username': '舰长B',
        'face': 'https://i0.hdslb.com/bfs/face/b.jpg',
        'rank': 2,
        'guard_level': 3,
      });
      expect(guard.uid, 3001);
      expect(guard.uname, '舰长B');
      expect(guard.guardLabel, '舰长');
    });

    testWidgets(
      'LiveRoomPage opens Option A dialog with audience rank, guards, info copy, in-place refresh & UserSpace jump',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        String? copied;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map<dynamic, dynamic>)['text']
                ?.toString();
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final storage = MemoryKeyValueStorage();
        final api = _LiveStatsFakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        addTearDown(bus.dispose);
        final player = NoopPlayerController();

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: LiveRoomPage(
              roomId: 22637261,
              fallbackTitle: '【4K60】年度桌面工作流开箱',
              fallbackUname: '影视飓风官方直播间',
              apiService: api,
              appController: app,
              eventBus: bus,
              playerController: player,
              enableWebSocket: false,
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        await tester.tap(find.byKey(const Key('live_realtime_online_pill')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byKey(const Key('live_room_stats_dialog')), findsOneWidget);
        expect(find.byType(Chip), findsNothing);
        expect(find.text('榜一极客观众'), findsOneWidget);
        expect(find.text('总督'), findsOneWidget);
        expect(find.text('8800 贡献'), findsOneWidget);

        // In-place refresh updates count without closing dialog.
        await tester.tap(find.byKey(const Key('live_stats_refresh_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const Key('live_room_stats_dialog')), findsOneWidget);
        expect(find.text('2.6万'), findsOneWidget);

        // Switch to 大航海 tab.
        await tester.tap(find.byKey(const Key('live_stats_tab_guards')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('大航海 (18)'), findsOneWidget);
        expect(find.text('大航海提督大人'), findsOneWidget);

        // Switch to 房间信息 tab and copy room ID.
        await tester.tap(find.byKey(const Key('live_stats_tab_info')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('22637261'), findsOneWidget);
        expect(find.text('946974'), findsOneWidget);
        await tester.tap(find.byKey(const Key('live_stats_copy_room_id')));
        await tester.pump();
        expect(copied, '22637261');

        // Back to 高能观众 and tap viewer row -> closes dialog & opens UserSpacePage.
        await tester.tap(find.byKey(const Key('live_stats_tab_audience')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.byKey(const Key('live_audience_item_2001')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byKey(const Key('live_room_stats_dialog')), findsNothing);
        expect(find.byType(UserSpacePage), findsOneWidget);
        expect(api.fetchedUserSpaceMid, 2001);
      },
    );

    testWidgets(
      'OmniLiveRoomStatsDialog renders cleanly on compact 640x420 viewport',
      (tester) async {
        tester.view.physicalSize = const Size(640, 420);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final api = _LiveStatsFakeApi();
        const initialSnap = OmniLiveRoomStatsSnapshot(
          realOnlineCount: 24680,
          popularity: 128000,
          watchedText: '18.5万人看过',
          roomInfo: OmniLiveRoomInfo(
            roomId: 22637261,
            uid: 946974,
            title: '紧凑窗口测试直播间',
            uname: '测试主播',
            areaName: '科技',
            online: 128000,
            realOnlineCount: 24680,
            watchedText: '18.5万人看过',
            liveStatus: 1,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: Scaffold(
              body: Center(
                child: OmniLiveRoomStatsDialog(
                  roomId: 22637261,
                  title: '紧凑窗口测试直播间',
                  uname: '测试主播',
                  apiService: api,
                  initialSnapshot: initialSnap,
                  onRefreshStats: () async => initialSnap,
                  onOpenUserSpace: (_, _) {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byKey(const Key('live_room_stats_dialog')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
