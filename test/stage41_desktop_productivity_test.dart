import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/desktop/window_tray_coordinator.dart';
import 'package:omnibili/core/models/content_ecosystem.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/models/video_interaction.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/player/omni_audio_hub_controller.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/plugin_api/omni_module.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/audio_listen_page.dart';
import 'package:omnibili/ui/pages/live_room_page.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/bili_icons.dart';
import 'package:omnibili/ui/widgets/live/omni_live_audience_dialog.dart';
import 'package:omnibili/ui/widgets/omni_danmaku_overlay.dart';
import 'package:omnibili/ui/widgets/player/omni_resume_toast.dart';

class _Stage41FakeApi
    implements
        BiliApiService,
        BiliContentEcosystemApi,
        BiliLiveAudienceApi {
  int? lastOnlineRankRuid;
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
          uname: 'Stage41User',
          faceUrl: '',
          level: 6,
          isLogin: true,
        ),
      );

  @override
  Future<ApiResult<OmniLiveRoomInfo>> fetchLiveRoomInfo(int roomId) async =>
      ApiSuccess(
        OmniLiveRoomInfo(
          roomId: roomId,
          uid: 888,
          title: 'Stage41 直播 Mini-PiP 测试',
          uname: '主播S41',
          areaName: '科技',
          online: 5000,
          realOnlineCount: 1200,
          liveStatus: 1,
        ),
      );

  @override
  Future<ApiResult<OmniLivePlayStream>> fetchLivePlayUrl({
    required int roomId,
    int qn = 10000,
  }) async =>
      const ApiSuccess(
        OmniLivePlayStream(
          streamUrl: 'https://example.com/live.flv',
          currentQn: 10000,
          acceptQn: <int>[10000],
          qnDescMap: <int, String>{10000: '原画'},
        ),
      );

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
  Future<ApiResult<OmniLiveOnlineRankPage>> fetchLiveOnlineRank({
    required int roomId,
    required int ruid,
    int page = 1,
    int pageSize = 50,
  }) async {
    lastOnlineRankRuid = ruid;
    return const ApiSuccess(
      OmniLiveOnlineRankPage(
        onlineNum: 1200,
        items: <OmniLiveAudienceMember>[
          OmniLiveAudienceMember(uid: 301, uname: '观众甲', rank: 1, score: 500),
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
          totalCount: 0,
          items: <OmniLiveAudienceMember>[],
        ),
      );

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async =>
      ApiSuccess(
        OmniVideoDetail(
          bvid: bvid,
          aid: 101,
          cid: 201,
          title: '视频 $bvid',
          description: '',
          coverUrl: '',
          authorName: '测试UP',
          authorMid: 88,
          authorFace: '',
          viewCount: 1000,
          danmakuCount: 50,
          likeCount: 100,
          coinCount: 20,
          favoriteCount: 30,
          pages: const <OmniVideoPage>[
            OmniVideoPage(
              cid: 201,
              page: 1,
              partTitle: 'P1',
              durationSeconds: 300,
            ),
          ],
        ),
      );

  @override
  Future<ApiResult<OmniPlayUrlData>> fetchPlayUrl({
    required String bvid,
    required int cid,
    int qn = 80,
  }) async =>
      const ApiSuccess(
        OmniPlayUrlData(
          quality: 80,
          acceptQuality: <int>[80],
          acceptDescription: <String>['1080P'],
          videoStreams: <DashMediaStream>[],
          audioStreams: <DashMediaStream>[],
          durlFallbackUrl: 'https://example.com/v.mp4',
        ),
      );

  @override
  Future<String> selectOptimalCdnUrl({
    required String baseUrl,
    List<String> backupUrls = const <String>[],
  }) async =>
      baseUrl;

  @override
  Future<void> reportPlaybackHeartbeat({
    required String bvid,
    required int cid,
    required int playedTimeSeconds,
  }) async {}

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess(<DanmakuItem>[]);

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async =>
      const ApiSuccess(
        OmniCommentPage(items: <OmniCommentItem>[], totalCount: 0),
      );

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async =>
      const ApiSuccess(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess(OmniAuthorCard(mid: 88, name: '测试UP', faceUrl: ''));

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess(OmniVideoRelation());

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess(<OmniEmotePackage>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 20,
  }) async =>
      const ApiSuccess(<OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1s41aud01',
          aid: 1,
          cid: 11,
          title: 'Option A 音频测试曲目',
          coverUrl: '',
          authorName: '音乐UP',
          durationSeconds: 210,
        ),
      ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Stage41FakeWindowAdapter implements DesktopWindowAdapter {
  @override
  Future<void> destroy() async {}

  @override
  Future<void> focus() async {}

  @override
  Future<void> hide() async {}

  @override
  Future<void> setPreventClose(bool preventClose) async {}

  @override
  Future<void> setSkipTaskbar(bool skip) async {}

  @override
  Future<void> show() async {}
}

class _Stage41FakeTrayAdapter
    implements DesktopTrayAdapter, DesktopTrayMediaMenuAdapter {
  final List<TrayPlaybackStatus> statuses = <TrayPlaybackStatus>[];

  @override
  Future<void> destroyTray() async {}

  @override
  Future<void> initTray({
    required String iconPath,
    required String tooltip,
    required Future<void> Function(String key) onMenuItemClick,
    required Future<void> Function() onLeftClick,
  }) async {}

  @override
  Future<void> updatePlaybackStatus(TrayPlaybackStatus status) async {
    statuses.add(status);
  }
}

void main() {
  group('Stage 41 Desktop Productivity & Option A Alignment', () {
    testWidgets(
      'LiveRoomPage toggles Mini-PiP via button/KeyP/Escape and responds to physical media keys',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage41FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        addTearDown(bus.dispose);
        final player = NoopPlayerController();

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: LiveRoomPage(
              roomId: 7788,
              fallbackTitle: 'Stage41 直播 Mini-PiP 测试',
              fallbackUname: '主播S41',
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
        await tester.pump(const Duration(milliseconds: 150));

        expect(find.byKey(const Key('live_pip_button')), findsOneWidget);
        await tester.tap(find.byKey(const Key('live_pip_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byKey(const Key('live_pip_exit_button')), findsOneWidget);
        expect(
          find.byKey(const Key('live_pip_restore_button')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('live_realtime_online_pill')), findsNothing);
        expect(find.byType(OmniDanmakuOverlay), findsOneWidget);

        // Hardware media keys work in LiveRoomPage.
        expect(player.currentState.isPlaying, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
        await tester.pump();
        expect(player.currentState.isPlaying, isFalse);

        await tester.sendKeyEvent(LogicalKeyboardKey.audioVolumeMute);
        await tester.pump();
        expect(player.currentState.isMuted, isTrue);

        // Escape exits Mini-PiP cleanly without popping route.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('live_pip_exit_button')), findsNothing);
        expect(
          find.byKey(const Key('live_realtime_online_pill')),
          findsOneWidget,
        );

        // KeyP enters Mini-PiP and restore button exits it.
        await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          find.byKey(const Key('live_pip_restore_button')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('live_pip_restore_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('live_pip_exit_button')), findsNothing);
      },
    );

    testWidgets(
      'PlayerPage renders Option A Mini-PiP overlay and handles hardware media keys',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage41FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        addTearDown(bus.dispose);
        final player = NoopPlayerController();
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
            theme: OmniTheme.dark(),
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1s41vid01',
                aid: 101,
                cid: 201,
                title: '第1集',
                coverUrl: '',
                authorName: 'UP',
                durationSeconds: 300,
              ),
              initialPlaylist: const <OmniVideoItem>[
                OmniVideoItem(
                  bvid: 'BV1s41vid01',
                  aid: 101,
                  cid: 201,
                  title: '第1集',
                  coverUrl: '',
                  authorName: 'UP',
                  durationSeconds: 300,
                ),
                OmniVideoItem(
                  bvid: 'BV1s41vid02',
                  aid: 102,
                  cid: 202,
                  title: '第2集',
                  coverUrl: '',
                  authorName: 'UP',
                  durationSeconds: 300,
                ),
              ],
              apiService: api,
              playerController: player,
              moduleContext: ctx,
              registry: registry,
              appController: app,
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        await tester.tap(find.byKey(const Key('player_pip_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byKey(const Key('player_pip_exit_button')), findsOneWidget);
        expect(
          find.byKey(const Key('player_pip_restore_button')),
          findsOneWidget,
        );

        // Hardware media keys: playPause, mute, trackNext.
        await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
        await tester.pump();
        expect(player.currentState.isPlaying, isFalse);

        await tester.sendKeyEvent(LogicalKeyboardKey.audioVolumeMute);
        await tester.pump();
        expect(player.currentState.isMuted, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.mediaTrackNext);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(player.currentState.bvid, 'BV1s41vid02');

        await tester.tap(find.byKey(const Key('player_pip_restore_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('player_pip_exit_button')), findsNothing);
      },
    );

    test(
      'WindowTrayCoordinator dispatches tray media controls and updates playback status',
      () async {
        final trayAdapter = _Stage41FakeTrayAdapter();
        var playPauseCalls = 0;
        var muteCalls = 0;
        var nextCalls = 0;

        final coordinator = WindowTrayCoordinator(
          shouldExitOnClose: () => false,
          disposeActivePlayer: () async {},
          onDestroyCleanup: () async {},
          windowAdapter: _Stage41FakeWindowAdapter(),
          trayAdapter: trayAdapter,
        );
        await coordinator.ensureTrayInitialized();

        coordinator.bindMediaControls(
          onTogglePlayPause: () async => playPauseCalls++,
          onToggleMute: () async => muteCalls++,
          onPlayNext: () async => nextCalls++,
        );

        await coordinator.updatePlaybackStatus(
          const TrayPlaybackStatus(
            title: '正在听：桌面端高效率工作流',
            isPlaying: true,
            isMuted: false,
            hasActiveMedia: true,
            canNext: true,
          ),
        );
        expect(trayAdapter.statuses.length, 1);
        expect(trayAdapter.statuses.first.isPlaying, isTrue);
        expect(trayAdapter.statuses.first.canNext, isTrue);

        await coordinator.handleTrayMenuClick(
          WindowTrayCoordinator.togglePlayPauseKey,
        );
        await coordinator.handleTrayMenuClick(
          WindowTrayCoordinator.toggleMuteKey,
        );
        await coordinator.handleTrayMenuClick(
          WindowTrayCoordinator.playNextKey,
        );
        expect(playPauseCalls, 1);
        expect(muteCalls, 1);
        expect(nextCalls, 1);
      },
    );

    testWidgets(
      'OmniResumeToast uses BiliSvg close icon and AudioListenPage topbar fits 640x420 cleanly',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: Scaffold(
              body: OmniResumeToast(
                resumeSeconds: 252,
                onRestartFromZero: () {},
                onDismiss: () {},
              ),
            ),
          ),
        );
        expect(find.byType(Icon), findsNothing);
        expect(find.byType(BiliSvg), findsWidgets);

        tester.view.physicalSize = const Size(640, 420);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage41FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        addTearDown(bus.dispose);
        final hub = OmniAudioHubController(
          apiService: api,
          appController: app,
          eventBus: bus,
          playerControllerFactory: (_) => NoopPlayerController(),
          enableSmtc: false,
        );
        addTearDown(hub.dispose);
        await hub.loadRecommendPlaylist();

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: AudioListenPage(
                audioHub: hub,
                apiService: api,
                appController: app,
                onSwitchToVideo: (_) {},
                onLoginRequested: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byKey(const Key('audio_listen_topbar')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'WindowTrayCoordinator replays pending status queued before tray init completes',
      () async {
        final trayAdapter = _Stage41FakeTrayAdapter();
        final coordinator = WindowTrayCoordinator(
          shouldExitOnClose: () => false,
          disposeActivePlayer: () async {},
          onDestroyCleanup: () async {},
          windowAdapter: _Stage41FakeWindowAdapter(),
          trayAdapter: trayAdapter,
        );

        await coordinator.updatePlaybackStatus(
          const TrayPlaybackStatus(
            title: '启动瞬间缓存曲目',
            isPlaying: true,
            hasActiveMedia: true,
          ),
        );
        expect(trayAdapter.statuses, isEmpty);

        await coordinator.ensureTrayInitialized();
        expect(trayAdapter.statuses.length, 1);
        expect(trayAdapter.statuses.first.title, '启动瞬间缓存曲目');
      },
    );

    testWidgets(
      'OmniLiveRoomStatsDialog resolves anchor UID before requesting online rank when initial roomInfo is null',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final api = _Stage41FakeApi();
        const emptyInitial = OmniLiveRoomStatsSnapshot(
          realOnlineCount: 0,
          popularity: 0,
          watchedText: '',
          roomInfo: null,
        );
        const resolvedSnap = OmniLiveRoomStatsSnapshot(
          realOnlineCount: 1200,
          popularity: 5000,
          watchedText: '1.2万人看过',
          roomInfo: OmniLiveRoomInfo(
            roomId: 7788,
            uid: 946974,
            title: '延迟解析直播间',
            uname: '主播S41',
            liveStatus: 1,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: Scaffold(
              body: Center(
                child: OmniLiveRoomStatsDialog(
                  roomId: 7788,
                  title: '延迟解析直播间',
                  uname: '主播S41',
                  apiService: api,
                  initialSnapshot: emptyInitial,
                  onRefreshStats: () async => resolvedSnap,
                  onOpenUserSpace: (_, _) {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        expect(api.lastOnlineRankRuid, 946974);
        expect(find.text('观众甲'), findsOneWidget);
      },
    );

    testWidgets(
      'LiveRoomPage attaches/detaches ProxyOmniPlayerController and exposes room details menu on <720px compact width',
      (tester) async {
        tester.view.physicalSize = const Size(640, 420);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage41FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        addTearDown(bus.dispose);
        final proxy = ProxyOmniPlayerController();
        addTearDown(proxy.dispose);
        final player = NoopPlayerController();

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: LiveRoomPage(
              roomId: 7788,
              fallbackTitle: '半屏直播测试',
              fallbackUname: '主播S41',
              apiService: api,
              appController: app,
              eventBus: bus,
              playerController: player,
              activePlayerProxy: proxy,
              enableWebSocket: false,
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        expect(proxy.hasDelegate, isTrue);
        // Online pill is hidden below 720px, so fallback entry in More menu works.
        expect(find.byKey(const Key('live_realtime_online_pill')), findsNothing);
        await tester.tap(find.byKey(const Key('live_more_menu_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.text('房间详情与观众榜'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('live_room_stats_dialog')), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(proxy.hasDelegate, isFalse);
      },
    );
  });
}
