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
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/pages/swipe_feed_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/glass/omni_glass.dart';
import 'package:omnibili/ui/widgets/omni_comments_panel.dart';
import 'package:omnibili/ui/widgets/player/omni_danmaku_settings_popover.dart';

class _Stage38FakeApi
    implements BiliApiService, BiliPlayerPlusApi, BiliCommentDialogApi {
  int? lastSentMode;
  int? lastSentColor;
  String? lastSentText;

  @override
  bool get isLoggedIn => false;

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
  Future<ApiResult<List<OmniCommentItem>>> fetchCommentDialog({
    required int aid,
    required int rootRpid,
    required int dialogId,
    int type = 1,
    int size = 20,
  }) async {
    return const ApiSuccess(<OmniCommentItem>[
      OmniCommentItem(
        rpid: 201,
        oid: 1001,
        root: 100,
        parent: 100,
        dialog: 9001,
        authorName: '扭扭7捏捏',
        authorMid: 11,
        authorLevel: 5,
        message: '谁说没有完美的犯罪',
        likeCount: 12,
        timeDesc: '2小时前',
      ),
      OmniCommentItem(
        rpid: 202,
        oid: 1001,
        root: 100,
        parent: 201,
        dialog: 9001,
        authorName: '万花筒的瞳孔',
        authorMid: 12,
        authorLevel: 6,
        message: '回复 @扭扭7捏捏 :哈哈哈哈哈',
        likeCount: 34,
        timeDesc: '1小时前',
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    return ApiSuccess(
      OmniCommentPage(
        totalCount: 1,
        items: <OmniCommentItem>[
          OmniCommentItem(
            rpid: 100,
            oid: aid,
            authorName: '主楼楼主',
            authorMid: 10,
            authorLevel: 4,
            message: '视频 $aid 的高赞主楼评论',
            replyCount: 2,
            previewReplies: <OmniCommentItem>[
              OmniCommentItem(
                rpid: 202,
                oid: aid,
                root: 100,
                parent: 201,
                dialog: 9001,
                authorName: '万花筒的瞳孔',
                authorMid: 12,
                authorLevel: 6,
                message: '回复 @扭扭7捏捏 :哈哈哈哈哈',
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<List<OmniCommentItem>>> fetchSubComments({
    required int aid,
    required int rootRpid,
    int page = 1,
    int pageSize = 10,
  }) async {
    return ApiSuccess(<OmniCommentItem>[
      OmniCommentItem(
        rpid: 201,
        oid: aid,
        root: 100,
        parent: 100,
        dialog: 9001,
        authorName: '扭扭7捏捏',
        authorMid: 11,
        authorLevel: 5,
        message: '谁说没有完美的犯罪',
      ),
      OmniCommentItem(
        rpid: 202,
        oid: aid,
        root: 100,
        parent: 201,
        dialog: 9001,
        authorName: '万花筒的瞳孔',
        authorMid: 12,
        authorLevel: 6,
        message: '回复 @扭扭7捏捏 :哈哈哈哈哈',
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 16,
  }) async {
    return const ApiSuccess(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1stage38a',
        aid: 1001,
        cid: 2001,
        title: 'Stage 38 刷视频顶层弹窗与透明悬浮图标测试长标题验证是否遮挡',
        coverUrl: '',
        authorName: '影视飓风',
        authorMid: 888,
        durationSeconds: 320,
      ),
      OmniVideoItem(
        bvid: 'BV1stage38b',
        aid: 1002,
        cid: 2002,
        title: '第二个刷视频测试条目',
        coverUrl: '',
        authorName: 'UP2',
        authorMid: 889,
        durationSeconds: 180,
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    return ApiSuccess(
      OmniVideoDetail(
        bvid: bvid,
        aid: bvid == 'BV1stage38b' ? 1002 : 1001,
        cid: bvid == 'BV1stage38b' ? 2002 : 2001,
        title: 'Stage 38 测试视频详情标题',
        description: '测试简介',
        coverUrl: '',
        authorName: '影视飓风',
        authorMid: 888,
        authorFace: '',
        viewCount: 50000,
        danmakuCount: 1200,
        likeCount: 138,
        coinCount: 24,
        favoriteCount: 45,
        replyCount: 17,
        pubDate: 1700000000,
        pages: const <OmniVideoPage>[
          OmniVideoPage(
            cid: 2001,
            page: 1,
            partTitle: 'P1',
            durationSeconds: 320,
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
    return const ApiSuccess(
      OmniPlayUrlData(
        quality: 80,
        acceptQuality: <int>[80, 64],
        acceptDescription: <String>['高清 1080P', '高清 720P'],
        videoStreams: <DashMediaStream>[
          DashMediaStream(
            id: 80,
            baseUrl: 'https://example.com/v.m4s',
            backupUrls: <String>[],
            bandwidth: 2000000,
            codecs: 'avc1.640028',
            width: 1920,
            height: 1080,
          ),
        ],
        audioStreams: <DashMediaStream>[
          DashMediaStream(
            id: 30280,
            baseUrl: 'https://example.com/a.m4s',
            backupUrls: <String>[],
            bandwidth: 192000,
            codecs: 'mp4a.40.2',
          ),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<OmniPlayerInfoData>> fetchPlayerInfo({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess(OmniPlayerInfoData());

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitleCues(String url) async =>
      const ApiSuccess(<SubtitleCue>[]);

  @override
  Future<ApiResult<OmniHighEnergyData?>> fetchHighEnergyCurve(int cid) async =>
      const ApiSuccess(null);

  @override
  Future<ApiResult<OmniVideoShotData?>> fetchVideoShot({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess(null);

  @override
  Future<ApiResult<List<OmniVideoTag>>> fetchVideoTags({
    required String bvid,
    int? aid,
  }) async =>
      const ApiSuccess(<OmniVideoTag>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async =>
      const ApiSuccess(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess(OmniAuthorCard(mid: 888, name: '影视飓风', faceUrl: ''));

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess(<DanmakuItem>[]);

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess(OmniVideoRelation());

  @override
  Future<ApiResult<bool>> sendDanmaku({
    required String bvid,
    required int cid,
    required String message,
    required int progressMs,
    int mode = 1,
    int color = 0xFFFFFF,
    int fontSize = 25,
  }) async {
    lastSentText = message;
    lastSentMode = mode;
    lastSentColor = color;
    return const ApiSuccess(true);
  }

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess(<OmniEmotePackage>[]);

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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 38: Danmaku Popover (Template B), Dock Focus, Scoped Dialog & Transparent Swipe Icons',
      () {
    test('OmniDanmakuPopoverPlacement clamps left, center, right, and compact viewports accurately',
        () {
      const stage = Rect.fromLTWH(20, 60, 900, 600);
      const overlay = Size(1280, 800);

      // Left trigger -> clamps to stage.left + 12
      final leftPlacement = OmniDanmakuPopoverPlacement.compute(
        triggerRect: const Rect.fromLTWH(70, 620, 30, 30),
        stageRect: stage,
        overlaySize: overlay,
      );
      expect(leftPlacement.width, 324.0);
      expect(leftPlacement.left, 32.0);
      expect(leftPlacement.arrowCenterX, closeTo(85.0 - 32.0, 0.01));

      // Center trigger -> centers directly over button
      final centerPlacement = OmniDanmakuPopoverPlacement.compute(
        triggerRect: const Rect.fromLTWH(455, 620, 30, 30),
        stageRect: stage,
        overlaySize: overlay,
      );
      expect(centerPlacement.left, closeTo(470.0 - 162.0, 0.01));
      expect(centerPlacement.arrowCenterX, closeTo(162.0, 0.01));

      // Right trigger -> clamps to stage.right - width - 12
      final rightPlacement = OmniDanmakuPopoverPlacement.compute(
        triggerRect: const Rect.fromLTWH(870, 620, 30, 30),
        stageRect: stage,
        overlaySize: overlay,
      );
      expect(rightPlacement.left + rightPlacement.width, closeTo(stage.right - 12.0, 0.01));
      expect(
        rightPlacement.arrowCenterX,
        closeTo(885.0 - rightPlacement.left, 0.01),
      );

      // Compact stage (310px wide, 340px tall) -> shrinks safely without overflow
      final compactPlacement = OmniDanmakuPopoverPlacement.compute(
        triggerRect: const Rect.fromLTWH(50, 320, 30, 30),
        stageRect: const Rect.fromLTWH(0, 40, 310, 340),
        overlaySize: const Size(310, 380),
      );
      expect(compactPlacement.width, lessThanOrEqualTo(286.0));
      expect(compactPlacement.left, 12.0);
      expect(compactPlacement.maxCardHeight, lessThanOrEqualTo(260.0));
    });

    testWidgets(
      'Issue 4: Expanded danmaku dock stays open when switching mode and color, sends chosen style, and collapses on outside tap',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage38FakeApi();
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
        final registry = ModuleRegistry(
          moduleContext: ctx,
          modules: const <OmniModule>[],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1stage38a',
                aid: 1001,
                cid: 2001,
                title: '弹幕切色防缩回测试',
                coverUrl: '',
                authorName: '影视飓风',
                durationSeconds: 320,
              ),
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
        await tester.pump(const Duration(milliseconds: 200));

        final dockFinder = find.byKey(const Key('cinema_danmaku_dock'));
        final collapsedWidth = tester.getRect(dockFinder).width;

        // Expand dock by tapping input field
        await tester.tap(find.byKey(const Key('danmaku_input_field')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final expandedWidth = tester.getRect(dockFinder).width;
        expect(expandedWidth, greaterThan(collapsedWidth * 2.0));

        // Tap 顶部 mode pill -> dock MUST stay expanded!
        await tester.tap(find.byKey(const Key('cinema_danmaku_mode_5')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(
          tester.getRect(dockFinder).width,
          closeTo(expandedWidth, 2.0),
          reason: 'Clicking mode pill must NOT collapse danmaku dock',
        );

        // Tap 天蓝 color swatch -> dock MUST still stay expanded!
        await tester.tap(find.byKey(const Key('cinema_danmaku_color_38bdf8')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(
          tester.getRect(dockFinder).width,
          closeTo(expandedWidth, 2.0),
          reason: 'Clicking color swatch must NOT collapse danmaku dock',
        );

        // Send danmaku with the newly chosen mode (5) and color (0x38BDF8)
        await tester.enterText(
          find.byKey(const Key('danmaku_input_field')),
          '顶部天蓝弹幕测试',
        );
        await tester.tap(find.byKey(const Key('danmaku_send_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(api.lastSentText, '顶部天蓝弹幕测试');
        expect(api.lastSentMode, 5);
        expect(api.lastSentColor, 0x38BDF8);
        expect(
          tester.getRect(dockFinder).width,
          closeTo(collapsedWidth, 2.0),
          reason: 'Sending danmaku should cleanly collapse the dock',
        );

        // Re-open dock, then tap outside -> collapses smoothly
        await tester.tap(find.byKey(const Key('danmaku_input_field')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.getRect(dockFinder).width, closeTo(expandedWidth, 2.0));

        final stageTopLeft = tester.getTopLeft(
          find.byKey(const Key('player_video_stage_listener')),
        );
        await tester.tapAt(stageTopLeft + const Offset(40, 40));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.getRect(dockFinder).width, closeTo(collapsedWidth, 2.0));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        registry.dispose();
        await tester.runAsync(() => bus.dispose());
      },
    );

    testWidgets(
      'Issues 1 & 5 (PlayerPage): Template B Overlay popover edge-clamps above trigger, renders 3 dual-row sliders without wrap/overflow, and dismisses via Esc',
      (tester) async {
        tester.view.physicalSize = const Size(800, 600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage38FakeApi();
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
        final registry = ModuleRegistry(
          moduleContext: ctx,
          modules: const <OmniModule>[],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1stage38a',
                aid: 1001,
                cid: 2001,
                title: '样板B弹窗测试',
                coverUrl: '',
                authorName: '影视飓风',
                durationSeconds: 320,
              ),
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
        await tester.pump(const Duration(milliseconds: 200));

        final triggerFinder =
            find.byKey(const Key('player_danmaku_settings_button'));
        final stageRect = tester.getRect(
          find.byKey(const Key('player_video_stage_listener')),
        );
        final triggerRect = tester.getRect(triggerFinder);

        await tester.tap(triggerFinder);
        await tester.pump();

        final panelFinder =
            find.byKey(const Key('player_danmaku_settings_panel'));
        expect(panelFinder, findsOneWidget);
        expect(
          find.ancestor(of: panelFinder, matching: find.byType(Overlay)),
          findsWidgets,
        );
        expect(
          find.byKey(const Key('danmaku_settings_popover_arrow')),
          findsOneWidget,
        );

        final panelRect = tester.getRect(panelFinder);
        // Strictly within video stage horizontal bounds with >= 11px safety margin
        expect(panelRect.left, greaterThanOrEqualTo(stageRect.left + 11.5));
        expect(panelRect.right, lessThanOrEqualTo(stageRect.right - 11.5));
        // Positioned cleanly ABOVE trigger button
        expect(panelRect.bottom, lessThan(triggerRect.top));

        // Verify Template B "label above slider" layout with single-line non-wrapping labels
        for (final pair in const <(String, Key)>[
          ('不透明度', Key('danmaku_slider_opacity')),
          ('弹幕字号', Key('danmaku_slider_font_size')),
          ('弹幕速度', Key('danmaku_slider_speed')),
        ]) {
          final labelFinder = find.descendant(
            of: panelFinder,
            matching: find.text(pair.$1),
          );
          final sliderFinder = find.byKey(pair.$2);
          await tester.ensureVisible(sliderFinder);
          await tester.pump();
          final labelRect = tester.getRect(labelFinder);
          final sliderRect = tester.getRect(sliderFinder);
          // Single-line height check (never wrapped to 2 lines!)
          expect(labelRect.height, lessThan(24.0));
          // Label sits strictly above its full-width slider
          expect(labelRect.bottom, lessThanOrEqualTo(sliderRect.top + 2.0));
          expect(sliderRect.width, greaterThan(220.0));
        }

        // Pressing Esc closes the danmaku popover without popping PlayerPage
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(panelFinder, findsNothing);
        expect(find.byType(PlayerPage), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        registry.dispose();
        await tester.runAsync(() => bus.dispose());
      },
    );

    testWidgets(
      'Issues 3 & 5 (SwipeFeedPage): Top-level danmaku Overlay renders above @UP/title and right-side action buttons have pure transparent style without OmniGlassSurface',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage38FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        final ctx = OmniModuleContext(
          apiService: api,
          eventBus: bus,
          playerController: ProxyOmniPlayerController(),
          storage: storage,
        );
        final registry = ModuleRegistry(
          moduleContext: ctx,
          modules: const <OmniModule>[],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: Scaffold(
              body: SwipeFeedPage(
                apiService: api,
                appController: app,
                eventBus: bus,
                moduleContext: ctx,
                registry: registry,
                playerControllerFactory: (_) => NoopPlayerController(),
                onOpenFullPlayer: (_) {},
                onLoginRequested: () {},
                enableNativeFullscreen: false,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        // Issue 3: Verify NONE of the right-rail action or up/down nav buttons use OmniGlassSurface
        for (final key in const <Key>[
          Key('swipe_like_btn'),
          Key('swipe_coin_btn'),
          Key('swipe_fav_btn'),
          Key('swipe_comment_btn'),
          Key('swipe_open_full_btn'),
          Key('swipe_prev_btn'),
          Key('swipe_next_btn'),
        ]) {
          final btnFinder = find.byKey(key);
          expect(btnFinder, findsOneWidget, reason: 'Missing swipe button $key');
          expect(
            find.descendant(
              of: btnFinder,
              matching: find.byType(OmniGlassSurface),
            ),
            findsNothing,
            reason: '$key should not wrap icon in dark OmniGlassSurface',
          );
          expect(
            find.ancestor(
              of: btnFinder,
              matching: find.byType(OmniGlassSurface),
            ),
            findsNothing,
            reason: '$key should not sit inside a dark pill OmniGlassSurface',
          );
        }

        // Issue 5: Open danmaku settings popover in SwipeFeedPage -> top-level Overlay above @UP/title
        final stageRect = tester.getRect(find.byKey(const Key('swipe_feed_stage')));
        final triggerFinder =
            find.byKey(const Key('swipe_danmaku_settings_button'));
        final triggerRect = tester.getRect(triggerFinder);

        await tester.tap(triggerFinder);
        await tester.pump();

        final panelFinder =
            find.byKey(const Key('player_danmaku_settings_panel'));
        expect(panelFinder, findsOneWidget);
        // Rendered inside Overlay above the stage stack (never obscured by @UP/title)
        expect(
          find.ancestor(of: panelFinder, matching: find.byType(Overlay)),
          findsWidgets,
        );
        expect(
          find.ancestor(
            of: panelFinder,
            matching: find.byKey(const Key('swipe_feed_stage')),
          ),
          findsNothing,
        );

        final panelRect = tester.getRect(panelFinder);
        expect(panelRect.left, greaterThanOrEqualTo(stageRect.left + 11.5));
        expect(panelRect.right, lessThanOrEqualTo(stageRect.right - 11.5));
        expect(panelRect.bottom, lessThan(triggerRect.top));

        // Tapping '半屏' inside the popover succeeds without occlusion and persists
        await tester.tap(
          find.descendant(of: panelFinder, matching: find.text('半屏')),
        );
        await tester.pump();
        expect(app.danmakuSettings.displayArea, closeTo(0.5, 0.01));

        // Clicking trigger button a second time cleanly toggles the popover closed
        await tester.tap(triggerFinder);
        await tester.pump();
        expect(panelFinder, findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        registry.dispose();
        await tester.runAsync(() => bus.dispose());
      },
    );

    testWidgets(
      'Issue 2: OmniCommentsPanel 查看对话 stays strictly inside comments panel bounds without overlapping video and clears on aid change',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final api = _Stage38FakeApi();
        var currentAid = 1001;
        late StateSetter setHostState;

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  setHostState = setState;
                  return Row(
                    children: [
                      const Expanded(
                        child: SizedBox.expand(
                          key: Key('mock_left_video_stage'),
                          child: ColoredBox(color: Colors.black),
                        ),
                      ),
                      SizedBox(
                        key: const Key('mock_right_comments_panel'),
                        width: 380,
                        height: 800,
                        child: OmniCommentsPanel(
                          aid: currentAid,
                          videoAuthorMid: 888,
                          currentUserMid: 1,
                          apiService: api,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open thread detail and click 查看对话
        await tester.tap(find.textContaining('展开 2 条回复'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('comment_view_dialog_202')));
        await tester.pumpAndSettle();

        final videoRect = tester.getRect(
          find.byKey(const Key('mock_left_video_stage')),
        );
        final panelRect = tester.getRect(
          find.byKey(const Key('mock_right_comments_panel')),
        );
        final modalFinder = find.byKey(const Key('comment_dialog_modal'));
        expect(modalFinder, findsOneWidget);

        final modalRect = tester.getRect(modalFinder);
        // Strictly bounded within OmniCommentsPanel -> NEVER covers left video!
        expect(modalRect.left, greaterThanOrEqualTo(panelRect.left));
        expect(modalRect.right, lessThanOrEqualTo(panelRect.right));
        expect(modalRect.top, greaterThanOrEqualTo(panelRect.top));
        expect(modalRect.bottom, lessThanOrEqualTo(panelRect.bottom));
        expect(
          modalRect.left,
          greaterThanOrEqualTo(videoRect.right),
          reason: 'Conversation modal must not overlap the left video stage',
        );

        // Clicking local scrim dismisses cleanly
        final scrimRect = tester.getRect(
          find.byKey(const Key('comment_dialog_scrim')),
        );
        await tester.tapAt(Offset(scrimRect.left + 4, scrimRect.top + 4));
        await tester.pumpAndSettle();
        expect(modalFinder, findsNothing);

        // Re-open, then switch video aid -> active dialog automatically clears
        await tester.tap(find.byKey(const Key('comment_view_dialog_202')));
        await tester.pumpAndSettle();
        expect(modalFinder, findsOneWidget);

        setHostState(() => currentAid = 1002);
        await tester.pumpAndSettle();
        expect(modalFinder, findsNothing);
      },
    );

    testWidgets(
      'Compact 640x420 viewport renders Template B danmaku popover and transparent swipe rail with zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(640, 420);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage38FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        final ctx = OmniModuleContext(
          apiService: api,
          eventBus: bus,
          playerController: ProxyOmniPlayerController(),
          storage: storage,
        );
        final registry = ModuleRegistry(
          moduleContext: ctx,
          modules: const <OmniModule>[],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: Scaffold(
              body: SwipeFeedPage(
                apiService: api,
                appController: app,
                eventBus: bus,
                moduleContext: ctx,
                registry: registry,
                playerControllerFactory: (_) => NoopPlayerController(),
                onOpenFullPlayer: (_) {},
                onLoginRequested: () {},
                enableNativeFullscreen: false,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        await tester.tap(find.byKey(const Key('swipe_danmaku_settings_button')));
        await tester.pump();
        expect(
          find.byKey(const Key('player_danmaku_settings_panel')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        registry.dispose();
        await tester.runAsync(() => bus.dispose());
      },
    );
  });
}
