import 'package:flutter/gestures.dart';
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
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/shell/desktop_shell.dart';

class _Stage7FakeApi implements BiliApiService {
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
      OmniUserProfile(
        mid: 1,
        uname: 'LuLuck',
        faceUrl: '',
        isLogin: true,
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
  Future<ApiResult<List<OmniVideoItem>>> searchVideos({
    required String keyword,
    int page = 1,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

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
        OmniAuthorCard(mid: 1, name: '测试UP主', faceUrl: ''),
      );

  @override
  Future<ApiResult<bool>> modifyRelation({
    required int fid,
    required bool follow,
  }) async =>
      ApiSuccess<bool>(follow);

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    return const ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: 'BV1stage7',
        aid: 7788,
        cid: 1001,
        title: '阶段7体验打磨测试',
        description: '视频简介',
        coverUrl: '',
        authorName: '测试UP主',
        authorMid: 1,
        authorFace: '',
        viewCount: 1000,
        danmakuCount: 50,
        likeCount: 100,
        coinCount: 20,
        favoriteCount: 10,
        pages: <OmniVideoPage>[
          OmniVideoPage(cid: 1001, page: 1, partTitle: 'P1', durationSeconds: 120),
          OmniVideoPage(cid: 1002, page: 2, partTitle: 'P2', durationSeconds: 90),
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
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async {
    return const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[]);
  }

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async {
    return const ApiSuccess<OmniVideoRelation>(OmniVideoRelation());
  }

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    return const ApiSuccess<OmniCommentPage>(
      OmniCommentPage(totalCount: 0, hasMore: false, items: <OmniCommentItem>[]),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Stage7DummyModule extends OmniModule {
  @override
  String get id => 'com.omnibili.stage7_dummy';

  @override
  String get name => '阶段七扩展';

  @override
  String get version => '1.0.0';

  @override
  Future<void> onInit(OmniModuleContext context) async {}

  @override
  Future<void> onDispose() async {}

  @override
  Widget? buildPlayerControlAction(BuildContext context, VideoState state) {
    return const Text('扩展按钮');
  }

  @override
  Widget? buildSidePanelTab(BuildContext context, VideoState state) {
    return const Center(child: Text('扩展面板内容'));
  }
}

void main() {
  group('Stage 7 UX Polish & Customization', () {
    test(
        'AppController persists font, accent, sidebar collapse, order, and visibility',
        () async {
      final storage = MemoryKeyValueStorage();
      final api = _Stage7FakeApi();
      final controller = AppController(storage: storage, apiService: api);
      await controller.init();

      await controller.setFontFamilyId('misans');
      await controller.setAccentColorValue(0xFF007AFF);
      await controller.setSidebarCollapsed(true);
      await controller.setSidebarSectionVisible('mine', false);
      await controller.reorderSidebarSection(0, 2);

      // Re-hydrate from same storage to confirm persistence.
      final restored = AppController(storage: storage, apiService: api);
      await restored.init();
      expect(restored.fontFamilyId, 'misans');
      expect(restored.accentColorValue, 0xFF007AFF);
      expect(restored.sidebarCollapsed, isTrue);
      expect(restored.hiddenSidebarIds, contains('mine'));
      expect(restored.visibleSidebarIds, isNot(contains('mine')));
      expect(restored.sidebarOrder.first, isNot('recommend'));
    });

    testWidgets('DesktopShell toggles sidebar collapse and top search capsule',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage7FakeApi();
      final appController = AppController(storage: storage, apiService: api);
      await appController.init();

      final eventBus = OmniEventBus();
      final player = NoopPlayerController();
      addTearDown(player.dispose);
      final ctx = OmniModuleContext(
        eventBus: eventBus,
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
          home: DesktopShell(
            appController: appController,
            apiService: api,
            eventBus: eventBus,
            moduleContext: ctx,
            registry: registry,
            playerControllerFactory: (_) => NoopPlayerController(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('关注动态'), findsWidgets);
      await tester.tap(find.byKey(const Key('sidebar_collapse_toggle')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(appController.sidebarCollapsed, isTrue);

      await tester.enterText(
        find.byKey(const Key('top_search_field')),
        'Bilibili',
      );
      await tester.tap(find.byKey(const Key('top_search_submit')));
      await tester.pump();
      expect(find.byKey(const Key('search_tab_video')), findsOneWidget);
      expect(find.byKey(const Key('search_tab_user')), findsOneWidget);

      await tester.tap(find.byKey(const Key('top_search_back')));
      await tester.pump();
      expect(find.byKey(const Key('search_tab_video')), findsNothing);
    });

    testWidgets(
        'PlayerPage reacts live to ModuleRegistry disable and handles mouse wheel volume',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage7FakeApi();
      final eventBus = OmniEventBus();
      final player = NoopPlayerController();
      addTearDown(player.dispose);
      final ctx = OmniModuleContext(
        eventBus: eventBus,
        playerController: player,
        apiService: api,
        storage: storage,
      );
      final dummy = _Stage7DummyModule();
      final registry = ModuleRegistry(
        moduleContext: ctx,
        modules: <OmniModule>[dummy],
      );
      await registry.initAll();

      await tester.pumpWidget(
        MaterialApp(
          home: PlayerPage(
            initialItem: const OmniVideoItem(
              bvid: 'BV1stage7',
              aid: 7788,
              cid: 1001,
              title: '阶段7体验打磨测试',
              coverUrl: '',
              authorName: '测试UP主',
              durationSeconds: 120,
            ),
            apiService: api,
            playerController: player,
            moduleContext: ctx,
            registry: registry,
            enableNativeFullscreen: false,
            currentUserMid: 1,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      // Module tab & control bar button are visible initially.
      expect(find.text('阶段七扩展'), findsOneWidget);
      expect(find.text('扩展按钮'), findsOneWidget);

      // Disabling module removes its tab and control bar action immediately.
      await registry.setEnabled(dummy.id, false);
      await tester.pump();
      expect(find.text('阶段七扩展'), findsNothing);
      expect(find.text('扩展按钮'), findsNothing);

      // Mouse wheel scroll down then up over video stage adjusts volume.
      expect(player.currentState.volume, closeTo(1.0, 0.001));
      final stageCenter = tester.getCenter(
        find.byKey(const Key('player_video_stage_listener')),
      );
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(stageCenter));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
      await tester.pump();
      expect(player.currentState.volume, closeTo(0.95, 0.001));

      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -120)));
      await tester.pump();
      expect(player.currentState.volume, closeTo(1.0, 0.001));
    });
  });
}
