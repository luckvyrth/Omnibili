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

class _FakeBiliApiService implements BiliApiService {
  @override
  bool isLoggedIn = false;

  NetworkConfig lastConfig = const NetworkConfig();

  @override
  Future<void> initialize() async {}

  @override
  void updateNetworkConfig(NetworkConfig config) {
    lastConfig = config;
  }

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async {
    return const ApiSuccess<OmniUserProfile>(OmniUserProfile.guest);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async {
    return const ApiSuccess<List<OmniVideoItem>>(
      <OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1dyn001',
          cid: 101,
          title: '关注动态测试视频',
          coverUrl: '',
          authorName: '测试UP主',
          durationSeconds: 185,
          viewCount: 15200,
          pubDateText: '1小时前',
        ),
      ],
      hasMore: false,
    );
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 20,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(
      <OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1rcmd001',
          title: '推荐流测试视频',
          coverUrl: '',
          authorName: '推荐UP',
        ),
      ],
    );
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchWatchLater({
    int page = 1,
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
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

  @override
  Future<ApiResult<List<OmniFavFolder>>> fetchFavFolders(
    int mid, {
    int? rid,
  }) async {
    return const ApiSuccess<List<OmniFavFolder>>(<OmniFavFolder>[]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchFavResources({
    required int mediaId,
    int page = 1,
    int ps = 20,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> searchVideos({
    required String keyword,
    int page = 1,
  }) async {
    return ApiSuccess<List<OmniVideoItem>>(
      <OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1search001',
          title: '搜索结果: $keyword',
          coverUrl: '',
          authorName: '搜索UP',
        ),
      ],
    );
  }

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    return ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: bvid,
        aid: 100,
        cid: 101,
        title: '关注动态测试视频',
        description: '视频简介测试',
        coverUrl: '',
        authorName: '测试UP主',
        authorMid: 1,
        authorFace: '',
        viewCount: 15200,
        danmakuCount: 120,
        likeCount: 800,
        coinCount: 200,
        favoriteCount: 300,
        pages: const <OmniVideoPage>[
          OmniVideoPage(
            cid: 101,
            page: 1,
            partTitle: '第一集',
            durationSeconds: 185,
          ),
          OmniVideoPage(
            cid: 102,
            page: 2,
            partTitle: '第二集',
            durationSeconds: 200,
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
    return const ApiSuccess<OmniPlayUrlData>(
      OmniPlayUrlData(
        quality: 80,
        acceptQuality: <int>[80, 64],
        acceptDescription: <String>['1080P 高清', '720P 高清'],
        videoStreams: <DashMediaStream>[
          DashMediaStream(
            id: 80,
            baseUrl: 'https://cdn.example.com/v1080.m4s',
            backupUrls: <String>[],
            bandwidth: 2000000,
            codecs: 'hev1',
          ),
        ],
        audioStreams: <DashMediaStream>[
          DashMediaStream(
            id: 30280,
            baseUrl: 'https://cdn.example.com/a192.m4s',
            backupUrls: <String>[],
            bandwidth: 192000,
            codecs: 'mp4a.40.2',
          ),
        ],
      ),
    );
  }

  @override
  Future<String> selectOptimalCdnUrl({
    required String baseUrl,
    List<String> backupUrls = const <String>[],
  }) async {
    return baseUrl;
  }

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async {
    return const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[
      DanmakuItem(
        text: '测试弹幕',
        timeSeconds: 1.0,
        color: 0xFFFFFF,
        mode: 1,
        midHash: 'u1',
      ),
    ]);
  }

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitles({
    required String bvid,
    required int cid,
  }) async {
    return const ApiSuccess<List<SubtitleCue>>(<SubtitleCue>[]);
  }

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess<OmniVideoRelation>(OmniVideoRelation());

  @override
  Future<ApiResult<List<OmniUserSearchItem>>> searchUsers({
    required String keyword,
    int page = 1,
  }) async =>
      const ApiSuccess<List<OmniUserSearchItem>>(<OmniUserSearchItem>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchUserSpaceVideos({
    required int mid,
    int page = 1,
    int ps = 20,
    String keyword = '',
  }) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(
    String bvid,
  ) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess<OmniAuthorCard>(
        OmniAuthorCard(
          mid: 1,
          name: '测试UP主',
          faceUrl: '',
          fans: 12000,
          likeNum: 85000,
        ),
      );

  @override
  Future<ApiResult<bool>> modifyRelation({
    required int fid,
    required bool follow,
  }) async =>
      ApiSuccess<bool>(follow);

  @override
  Future<ApiResult<bool>> likeVideo({
    required String bvid,
    required bool like,
  }) async =>
      ApiSuccess<bool>(like);

  @override
  Future<ApiResult<int>> coinVideo({
    required String bvid,
    int multiply = 1,
    bool alsoLike = false,
  }) async =>
      ApiSuccess<int>(multiply);

  @override
  Future<ApiResult<bool>> dealFavVideo({
    required int aid,
    List<int> addMediaIds = const <int>[],
    List<int> delMediaIds = const <int>[],
  }) async =>
      ApiSuccess<bool>(addMediaIds.isNotEmpty);

  @override
  Future<ApiResult<OmniTripleResult>> tripleVideo(String bvid) async =>
      const ApiSuccess<OmniTripleResult>(
        OmniTripleResult(liked: true, coined: true, favorited: true),
      );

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
  Future<ApiResult<List<OmniCommentItem>>> fetchSubComments({
    required int aid,
    required int rootRpid,
    int page = 1,
    int pageSize = 10,
  }) async =>
      const ApiSuccess<List<OmniCommentItem>>(<OmniCommentItem>[]);

  @override
  Future<ApiResult<bool>> likeComment({
    required int aid,
    required int rpid,
    required bool like,
  }) async =>
      ApiSuccess<bool>(like);

  @override
  Future<ApiResult<OmniCommentItem>> addComment({
    required int aid,
    required String message,
    int? rootRpid,
    int? parentRpid,
    List<OmniCommentPicture> pictures = const <OmniCommentPicture>[],
  }) async =>
      ApiSuccess<OmniCommentItem>(
        OmniCommentItem(
          rpid: 1,
          oid: aid,
          authorName: 'Test',
          message: message,
        ),
      );

  @override
  Future<ApiResult<bool>> sendDanmaku({
    required String bvid,
    required int cid,
    required String message,
    required int progressMs,
    int mode = 1,
    int color = 0xFFFFFF,
    int fontSize = 25,
  }) async =>
      const ApiSuccess<bool>(true);

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess<List<OmniEmotePackage>>(<OmniEmotePackage>[]);

  @override
  Future<ApiResult<OmniCommentPicture>> uploadCommentImage(
    String filePath,
  ) async =>
      const ApiFailure<OmniCommentPicture>('not implemented');

  @override
  Future<void> reportPlaybackHeartbeat({
    required String bvid,
    required int cid,
    required int playedTimeSeconds,
  }) async {}

  @override
  Future<ApiResult<QrCodeSession>> generateQrCode() async {
    return const ApiSuccess<QrCodeSession>(
      QrCodeSession(
        url: 'https://passport.bilibili.com/h5-app/passport/login',
        qrcodeKey: 'k1',
      ),
    );
  }

  @override
  Future<ApiResult<QrPollResult>> pollQrCode(String qrcodeKey) async {
    return const ApiSuccess<QrPollResult>(
      QrPollResult(status: QrPollStatus.waiting, message: '等待扫码'),
    );
  }

  @override
  Future<void> logout() async {
    isLoggedIn = false;
  }

  @override
  Future<void> dispose() async {}
}

class _MockModule extends OmniModule {
  int initCount = 0;
  int disposeCount = 0;
  int settingsBuildCount = 0;
  final bool failInit;

  _MockModule({
    String? customId,
    this.failInit = false,
  }) : _customId = customId ?? 'com.omnibili.mock';

  final String _customId;

  @override
  String get id => _customId;

  @override
  String get name => 'Mock Module';

  @override
  String get version => '1.0.0';

  @override
  bool get hasSettingsPage => true;

  @override
  Future<void> onInit(OmniModuleContext context) async {
    if (failInit) {
      throw StateError('Simulated init failure');
    }
    initCount++;
  }

  @override
  Future<void> onDispose() async {
    disposeCount++;
  }

  @override
  Widget? buildPlayerControlAction(BuildContext context, VideoState state) {
    return const Icon(Icons.extension, key: Key('mock_player_action'));
  }

  @override
  Widget? buildProgressBarOverlay(BuildContext context, VideoState state) {
    return const SizedBox.shrink(key: Key('mock_progress_overlay'));
  }

  @override
  Widget? buildSidePanelTab(BuildContext context, VideoState state) {
    return const Center(child: Text('Mock Module Tab Content'));
  }

  @override
  Widget? buildSettingsPage(BuildContext context) {
    settingsBuildCount++;
    return const Scaffold(body: Center(child: Text('Mock Settings')));
  }
}

class _SpyEventBus extends OmniEventBus {
  final List<OmniEvent> emitted = <OmniEvent>[];

  @override
  void emit(OmniEvent event) {
    emitted.add(event);
    super.emit(event);
  }
}

Future<({
  AppController appController,
  _FakeBiliApiService apiService,
  _SpyEventBus eventBus,
  NoopPlayerController contextPlayer,
  OmniModuleContext moduleContext,
  ModuleRegistry registry,
})> _createTestHarness({List<OmniModule> modules = const <OmniModule>[]}) async {
  final storage = MemoryKeyValueStorage();
  final apiService = _FakeBiliApiService();
  final appController = AppController(storage: storage, apiService: apiService);
  await appController.init();

  final eventBus = _SpyEventBus();
  final contextPlayer = NoopPlayerController();
  final moduleContext = OmniModuleContext(
    eventBus: eventBus,
    playerController: contextPlayer,
  );
  final registry = ModuleRegistry(
    moduleContext: moduleContext,
    modules: modules,
  );
  await registry.initAll();

  return (
    appController: appController,
    apiService: apiService,
    eventBus: eventBus,
    contextPlayer: contextPlayer,
    moduleContext: moduleContext,
    registry: registry,
  );
}

Future<void> _disposeTestHarness(
  ({
    AppController appController,
    _FakeBiliApiService apiService,
    _SpyEventBus eventBus,
    NoopPlayerController contextPlayer,
    OmniModuleContext moduleContext,
    ModuleRegistry registry,
  }) harness,
) async {
  await harness.registry.disposeAll();
  harness.registry.dispose();
  harness.appController.dispose();
  await harness.apiService.dispose();
  await harness.contextPlayer.dispose();
  await harness.eventBus.dispose();
}

void main() {
  testWidgets(
      'OmnibiliApp boots in Pure Mode, opens PlayerPage with module hooks & shortcuts',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final mockModule = _MockModule();
    final h = await _createTestHarness(modules: <OmniModule>[mockModule]);
    NoopPlayerController? activePlayer;

    await tester.pumpWidget(
      OmnibiliApp(
        appController: h.appController,
        apiService: h.apiService,
        eventBus: h.eventBus,
        moduleContext: h.moduleContext,
        registry: h.registry,
        enableNativeFullscreen: false,
        playerControllerFactory: (_) {
          activePlayer = NoopPlayerController();
          return activePlayer!;
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('关注动态测试视频'), findsOneWidget);
    expect(find.byKey(const Key('nav_section_recommend')), findsNothing);

    await tester.tap(find.text('关注动态测试视频'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final loadedEvents =
        h.eventBus.emitted.whereType<VideoLoadedEvent>().toList();
    expect(loadedEvents.length, 1);
    expect(loadedEvents.first.bvid, 'BV1dyn001');

    // PlayerPage is open with dynamic module hooks and multi-P list.
    expect(find.byKey(const Key('mock_player_action')), findsOneWidget);
    expect(find.byKey(const Key('mock_progress_overlay')), findsOneWidget);
    expect(find.text('Mock Module'), findsOneWidget);
    expect(find.textContaining('分P选集 (2P'), findsOneWidget);
    expect(activePlayer, isNotNull);
    expect(activePlayer!.currentState.isPlaying, isTrue);

    // Keyboard shortcuts: Space pauses, ] increases speed, D toggles danmaku.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(activePlayer!.currentState.isPlaying, isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.bracketRight);
    await tester.pump();
    expect(activePlayer!.currentState.playbackSpeed, 1.25);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
    await tester.pump();
    expect(find.text('弹幕: 关'), findsOneWidget);

    // Wait out HUD timer so no pending timers remain.
    await tester.pump(const Duration(seconds: 1));

    // Escape pops PlayerPage.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('分P选集 (2)'), findsNothing);

    // Toggle Pure Mode off in Settings -> Recommend icon appears.
    await tester.tap(find.byKey(const Key('nav_section_settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('首页纯净模式'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nav_section_recommend')), findsOneWidget);

    await _disposeTestHarness(h);
  });

  testWidgets('Settings updates ProxyMode & CdnStrategy via AppController',
      (WidgetTester tester) async {
    final h = await _createTestHarness();

    await tester.pumpWidget(
      OmnibiliApp(
        appController: h.appController,
        apiService: h.apiService,
        eventBus: h.eventBus,
        moduleContext: h.moduleContext,
        registry: h.registry,
        enableNativeFullscreen: false,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav_section_settings')));
    await tester.pumpAndSettle();

    final settingsScroll = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('自定义代理'),
      300,
      scrollable: settingsScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义代理'));
    await tester.pumpAndSettle();
    expect(h.appController.networkConfig.proxyMode, ProxyMode.custom);
    expect(h.apiService.lastConfig.proxyMode, ProxyMode.custom);

    await tester.scrollUntilVisible(
      find.text('自定义镜像域名'),
      300,
      scrollable: settingsScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义镜像域名'));
    await tester.pumpAndSettle();
    expect(h.appController.networkConfig.cdnStrategy, CdnStrategy.customRegex);

    await _disposeTestHarness(h);
  });

  test('ModuleRegistry toggles module lifecycle and isolates errors', () async {
    final storage = MemoryKeyValueStorage();
    final apiService = _FakeBiliApiService();
    final eventBus = OmniEventBus();
    final player = NoopPlayerController();
    final moduleContext = OmniModuleContext(
      eventBus: eventBus,
      playerController: player,
    );

    expect(
      () => ModuleRegistry(
        moduleContext: moduleContext,
        modules: <OmniModule>[_MockModule(), _MockModule()],
      ),
      throwsArgumentError,
    );

    final failing = _MockModule(customId: 'com.omnibili.bad', failInit: true);
    final healthy = _MockModule(customId: 'com.omnibili.good');
    final registry = ModuleRegistry(
      moduleContext: moduleContext,
      modules: <OmniModule>[failing, healthy],
    );

    await registry.initAll();
    expect(registry.isEnabled(failing.id), isFalse);
    expect(registry.lastErrorFor(failing.id), isNotNull);
    expect(registry.isEnabled(healthy.id), isTrue);

    await registry.setEnabled(healthy.id, false);
    expect(healthy.disposeCount, 1);

    await registry.disposeAll();
    registry.dispose();
    await apiService.dispose();
    await player.dispose();
    await eventBus.dispose();
    await storage.remove('unused');
  });

  testWidgets('Settings avoids eager buildSettingsPage and hides it when disabled',
      (WidgetTester tester) async {
    final mock = _MockModule();
    final h = await _createTestHarness(modules: <OmniModule>[mock]);

    await tester.pumpWidget(
      OmnibiliApp(
        appController: h.appController,
        apiService: h.apiService,
        eventBus: h.eventBus,
        moduleContext: h.moduleContext,
        registry: h.registry,
        enableNativeFullscreen: false,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav_section_settings')));
    await tester.pumpAndSettle();

    final settingsScroll = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byTooltip('模块配置'),
      300,
      scrollable: settingsScroll,
    );
    await tester.pumpAndSettle();
    expect(mock.settingsBuildCount, 0);
    expect(find.byTooltip('模块配置'), findsOneWidget);

    await tester.tap(find.text('Mock Module (1.0.0)'));
    await tester.pumpAndSettle();
    expect(h.registry.isEnabled(mock.id), isFalse);
    expect(find.byTooltip('模块配置'), findsNothing);

    await tester.tap(find.text('Mock Module (1.0.0)'));
    await tester.pumpAndSettle();
    expect(h.registry.isEnabled(mock.id), isTrue);
    expect(find.byTooltip('模块配置'), findsOneWidget);

    await tester.tap(find.byTooltip('模块配置'));
    await tester.pumpAndSettle();
    expect(mock.settingsBuildCount, 1);
    expect(find.text('Mock Settings'), findsOneWidget);

    await _disposeTestHarness(h);
  });

  testWidgets('DesktopShell renders cleanly in compact 640x420 window',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(640, 420);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final h = await _createTestHarness();

    await tester.pumpWidget(
      OmnibiliApp(
        appController: h.appController,
        apiService: h.apiService,
        eventBus: h.eventBus,
        moduleContext: h.moduleContext,
        registry: h.registry,
        enableNativeFullscreen: false,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav_section_settings')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await _disposeTestHarness(h);
  });
}
