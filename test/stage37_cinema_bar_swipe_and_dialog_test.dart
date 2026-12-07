import 'dart:convert';
import 'dart:io';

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
import 'package:omnibili/modules/downloader/downloader_module.dart';
import 'package:omnibili/modules/mpv_shaders/mpv_shaders_module.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/pages/swipe_feed_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/bili_icons.dart';
import 'package:omnibili/ui/widgets/omni_comments_panel.dart';
import 'package:omnibili/ui/widgets/player/omni_cinema_control_bar.dart';
import 'package:omnibili/ui/widgets/player/omni_pbp_progress_bar.dart';

class _OfflineSponsorStubModule extends OmniModule {
  @override
  String get id => 'com.omnibili.sponsor_block';

  @override
  String get name => '空降助手';

  @override
  String get version => '1.0.0';

  @override
  String get description => '离线测试空降模块';

  @override
  Future<void> onInit(OmniModuleContext context) async {}

  @override
  Future<void> onDispose() async {}

  @override
  Widget? buildPlayerControlAction(BuildContext context, VideoState state) {
    return OmniCinemaIconButton(
      key: const Key('player_sponsor_stub_btn'),
      tooltip: '空降助手',
      active: true,
      icon: BiliSvg(
        'ui/umbrella_protect_on_line',
        size: 17.5,
        color: Theme.of(context).colorScheme.primary,
      ),
      onPressed: () {},
    );
  }
}

class _Stage37FakeApi
    implements BiliApiService, BiliPlayerPlusApi, BiliCommentDialogApi {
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

  int dialogFetchCount = 0;
  int lastDialogId = 0;
  String? lastReplyPosted;
  int? lastReplyRoot;
  int? lastReplyParent;

  @override
  Future<ApiResult<List<OmniCommentItem>>> fetchCommentDialog({
    required int aid,
    required int rootRpid,
    required int dialogId,
    int type = 1,
    int size = 20,
  }) async {
    dialogFetchCount++;
    lastDialogId = dialogId;
    return const ApiSuccess(<OmniCommentItem>[
      OmniCommentItem(
        rpid: 201,
        oid: 1001,
        root: 100,
        parent: 100,
        dialog: 9001,
        authorName: '林间听雨',
        authorMid: 11,
        authorLevel: 5,
        message: '02:15 那个转场是用达芬奇做的吗？',
        likeCount: 128,
        timeDesc: '2小时前',
      ),
      OmniCommentItem(
        rpid: 202,
        oid: 1001,
        root: 100,
        parent: 201,
        dialog: 9001,
        authorName: '影视飓风',
        authorMid: 888,
        authorLevel: 6,
        message: '回复 @林间听雨 :对的！先匀速推轨再叠加速度曲线~',
        likeCount: 542,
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
    return const ApiSuccess(
      OmniCommentPage(
        totalCount: 1,
        items: <OmniCommentItem>[
          OmniCommentItem(
            rpid: 100,
            oid: 1001,
            authorName: '主楼楼主',
            authorMid: 10,
            authorLevel: 4,
            message: '这期画面质感拉满了！',
            replyCount: 2,
            previewReplies: <OmniCommentItem>[
              OmniCommentItem(
                rpid: 202,
                oid: 1001,
                root: 100,
                parent: 201,
                dialog: 9001,
                authorName: '影视飓风',
                authorMid: 888,
                authorLevel: 6,
                message: '回复 @林间听雨 :对的！先匀速推轨再叠加速度曲线~',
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
    return const ApiSuccess(<OmniCommentItem>[
      OmniCommentItem(
        rpid: 201,
        oid: 1001,
        root: 100,
        parent: 100,
        dialog: 9001,
        authorName: '林间听雨',
        authorMid: 11,
        authorLevel: 5,
        message: '02:15 那个转场是用达芬奇做的吗？',
      ),
      OmniCommentItem(
        rpid: 202,
        oid: 1001,
        root: 100,
        parent: 201,
        dialog: 9001,
        authorName: '影视飓风',
        authorMid: 888,
        authorLevel: 6,
        message: '回复 @林间听雨 :对的！先匀速推轨再叠加速度曲线~',
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniCommentItem>> addComment({
    required int aid,
    required String message,
    int? rootRpid,
    int? parentRpid,
    List<OmniCommentPicture> pictures = const <OmniCommentPicture>[],
  }) async {
    lastReplyPosted = message;
    lastReplyRoot = rootRpid;
    lastReplyParent = parentRpid;
    return ApiSuccess(
      OmniCommentItem(
        rpid: 203,
        oid: aid,
        root: rootRpid ?? 0,
        parent: parentRpid ?? 0,
        dialog: 9001,
        authorName: '当前用户',
        authorMid: 1,
        authorLevel: 5,
        message: message,
        timeDesc: '刚刚',
      ),
    );
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 16,
  }) async {
    return const ApiSuccess(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1stage37a',
        aid: 1001,
        cid: 2001,
        title: 'Cinema Pro 刷视频全功能测试',
        coverUrl: '',
        authorName: '影视飓风',
        authorMid: 888,
        durationSeconds: 320,
      ),
      OmniVideoItem(
        bvid: 'BV1stage37b',
        aid: 1002,
        cid: 2002,
        title: '下一个推荐视频',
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
        aid: 1001,
        cid: 2001,
        title: 'Cinema Pro 全控测试视频',
        description: '测试简介',
        coverUrl: '',
        authorName: '影视飓风',
        authorMid: 888,
        authorFace: '',
        viewCount: 50000,
        danmakuCount: 1200,
        likeCount: 1200,
        coinCount: 400,
        favoriteCount: 600,
        replyCount: 32,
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
        acceptQuality: <int>[112, 80, 64, 32],
        acceptDescription: <String>['1080P+', '高清 1080P', '高清 720P', '清晰 480P'],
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
  }) async {
    return const ApiSuccess(
      OmniPlayerInfoData(
        subtitles: <OmniSubtitleTrack>[
          OmniSubtitleTrack(
            id: 1,
            lan: 'zh-CN',
            lanDoc: '中文',
            subtitleUrl: 'https://example.com/sub.json',
          ),
        ],
      ),
    );
  }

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
  Future<ApiResult<bool>> likeComment({
    required int aid,
    required int rpid,
    required bool like,
  }) async =>
      const ApiSuccess(true);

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
      const ApiSuccess(true);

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
  group('Stage 37: View Conversation (A), Cinema Pro Bar (B), SwipeFeed Parity & Auto-Hide',
      () {
    testWidgets(
      'OmniCommentsPanel 查看对话 opens Edition A floating dialog, loads dialog API, and posts reply',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final api = _Stage37FakeApi();
        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: SizedBox(
                width: 440,
                height: 760,
                child: OmniCommentsPanel(
                  aid: 1001,
                  videoAuthorMid: 888,
                  currentUserMid: 1,
                  apiService: api,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Expand sub-reply thread first
        await tester.tap(find.textContaining('展开 2 条回复'));
        await tester.pumpAndSettle();

        // Click 查看对话 on sub-comment 202
        final viewDialogBtn = find.byKey(const Key('comment_view_dialog_202'));
        expect(viewDialogBtn, findsOneWidget);
        await tester.tap(viewDialogBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('comment_dialog_modal')), findsOneWidget);
        expect(api.dialogFetchCount, 1);
        expect(api.lastDialogId, 9001);
        expect(find.text('当前查看'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('comment_dialog_modal')),
            matching: find.textContaining('02:15 那个转场'),
          ),
          findsOneWidget,
        );

        // Post reply directly inside the conversation dialog
        await tester.enterText(
          find.byKey(const Key('comment_dialog_reply_input')),
          '学到了太强了！',
        );
        await tester.tap(find.byKey(const Key('comment_dialog_send_btn')));
        await tester.pumpAndSettle();

        expect(api.lastReplyRoot, 100);
        expect(api.lastReplyParent, 202);
        expect(api.lastReplyPosted, contains('学到了太强了！'));
        expect(
          find.descendant(
            of: find.byKey(const Key('comment_dialog_modal')),
            matching: find.textContaining('学到了太强了！'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('comment_dialog_close_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('comment_dialog_modal')), findsNothing);
      },
    );

    testWidgets(
      'PlayerPage Cinema Pro bar renders ALL 14 controls without overlap and expands danmaku dock on focus',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage37FakeApi();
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
        final tmpDir = Directory.systemTemp.createTempSync('stage37_mod_');
        addTearDown(() {
          if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
        });
        await storage.writeString(
          'module_mpv_shaders_v1',
          jsonEncode(<String, Object?>{'shaderDir': tmpDir.path}),
        );
        await storage.writeString(
          'module_downloader_v1',
          jsonEncode(<String, Object?>{'outputDir': tmpDir.path}),
        );
        final registry = ModuleRegistry(
          moduleContext: ctx,
          modules: <OmniModule>[
            _OfflineSponsorStubModule(),
            DownloaderModule(),
            MpvShadersModule(),
          ],
        );
        await tester.runAsync(() => registry.initAll());

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1stage37a',
                aid: 1001,
                cid: 2001,
                title: 'Cinema Pro 全控测试',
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
        expect(dockFinder, findsOneWidget);
        final collapsedRect = tester.getRect(dockFinder);

        // Verify key right controls are all visible and NEVER overlapped by collapsed danmaku dock
        for (final key in const <Key>[
          Key('player_subtitle_button'),
          Key('player_sponsor_stub_btn'),
          Key('player_shader_action_btn'),
          Key('player_play_mode_button'),
          Key('player_audio_only_button'),
          Key('player_sleep_timer_button'),
          Key('player_mirror_button'),
          Key('player_screenshot_button'),
          Key('player_pip_button'),
          Key('player_fullscreen_button'),
        ]) {
          final finder = find.byKey(key);
          expect(finder, findsOneWidget, reason: 'Missing control $key');
          final btnRect = tester.getRect(finder);
          expect(
            btnRect.left,
            greaterThanOrEqualTo(collapsedRect.right - 0.5),
            reason: 'Control $key overlapped danmaku dock',
          );
        }

        // Focus danmaku input -> Edition B full-width glowing dock expands across controls!
        await tester.tap(find.byKey(const Key('danmaku_input_field')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final expandedRect = tester.getRect(dockFinder);
        expect(expandedRect.width, greaterThan(collapsedRect.width * 2.0));
        expect(find.text('滚动'), findsOneWidget);
        expect(find.text('顶部'), findsOneWidget);
        expect(find.text('底部'), findsOneWidget);
        expect(find.byKey(const Key('cinema_danmaku_collapse_btn')), findsOneWidget);
        expect(find.byKey(const Key('danmaku_send_button')), findsOneWidget);

        // Collapse back smoothly via Esc 收起 button
        await tester.tap(find.byKey(const Key('cinema_danmaku_collapse_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          tester.getRect(dockFinder).width,
          closeTo(collapsedRect.width, 2.0),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.runAsync(() => registry.disposeAll());
        registry.dispose();
        await tester.runAsync(() => bus.dispose());
      },
    );

    testWidgets(
      'SwipeFeedPage has full Cinema Pro bar parity and auto-hides after 3s idle playback with bottom hairline',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage37FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        final ctx = OmniModuleContext(
          apiService: api,
          eventBus: bus,
          playerController: ProxyOmniPlayerController(),
          storage: storage,
        );
        final tmpDir = Directory.systemTemp.createTempSync('stage37_mod_');
        addTearDown(() {
          if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
        });
        await storage.writeString(
          'module_mpv_shaders_v1',
          jsonEncode(<String, Object?>{'shaderDir': tmpDir.path}),
        );
        await storage.writeString(
          'module_downloader_v1',
          jsonEncode(<String, Object?>{'outputDir': tmpDir.path}),
        );
        final registry = ModuleRegistry(
          moduleContext: ctx,
          modules: <OmniModule>[
            _OfflineSponsorStubModule(),
            DownloaderModule(),
            MpvShadersModule(),
          ],
        );
        await tester.runAsync(() => registry.initAll());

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

        // Full parity controls present initially
        expect(find.byKey(const Key('swipe_control_bar_glass')), findsOneWidget);
        expect(find.byKey(const Key('danmaku_input_field')), findsOneWidget);
        expect(
          find.byKey(const Key('swipe_danmaku_settings_button')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('player_shader_action_btn')), findsOneWidget);
        expect(find.byKey(const Key('swipe_fullscreen_button')), findsOneWidget);

        AnimatedOpacity controlsOpacity() => tester.widget<AnimatedOpacity>(
              find.byKey(const Key('swipe_controls_opacity')),
            );

        expect(controlsOpacity().opacity, 1.0);

        // Idle for > 3 seconds during active playback -> auto-hides + 2px hairline appears!
        await tester.pump(const Duration(seconds: 4));
        await tester.pump(const Duration(milliseconds: 300));
        expect(controlsOpacity().opacity, 0.0);
        expect(find.byType(OmniBottomHairlineProgressBar), findsOneWidget);

        // Mouse hover wakes the control bar smoothly!
        final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);
        await gesture.moveTo(
          tester.getCenter(find.byKey(const Key('swipe_feed_stage'))),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(controlsOpacity().opacity, 1.0);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.runAsync(() => registry.disposeAll());
        registry.dispose();
        await tester.runAsync(() => bus.dispose());
      },
    );
  });
}
