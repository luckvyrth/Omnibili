import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/desktop/player_window_ipc.dart';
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
import 'package:omnibili/modules/builtin_modules.dart';
import 'package:omnibili/ui/pages/audio_listen_page.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/pages/plugin_center_page.dart';
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/pages/swipe_feed_page.dart';
import 'package:omnibili/ui/pages/user_space_page.dart';
import 'package:omnibili/ui/shell/desktop_shell.dart';
import 'package:omnibili/ui/shell/player_window_shell.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/audio/omni_audio_mini_bar.dart';
import 'package:omnibili/ui/widgets/omni_card_action_scope.dart';

class _E2EFakeApi implements BiliApiService, BiliPlayerPlusApi {
  @override
  bool isLoggedIn = true;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async =>
      const ApiSuccess<OmniUserProfile>(
        OmniUserProfile(
          mid: 1001,
          uname: '测试用户',
          faceUrl: '',
          level: 5,
          isLogin: true,
        ),
      );

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 16,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1e2e001',
        aid: 1001,
        cid: 2001,
        title: '【精选】星辰大海技术电台',
        coverUrl: '',
        authorName: '星海电台',
        authorMid: 5001,
        durationSeconds: 320,
        viewCount: 88000,
        replyCount: 42,
      ),
      OmniVideoItem(
        bvid: 'BV1e2e002',
        aid: 1002,
        cid: 2002,
        title: '深夜钢琴白噪音合集',
        coverUrl: '',
        authorName: '白噪音君',
        authorMid: 5002,
        durationSeconds: 240,
        viewCount: 54000,
        replyCount: 15,
      ),
      OmniVideoItem(
        bvid: 'BV1e2eAd',
        aid: 1003,
        cid: 2003,
        title: '【好物推荐】百亿补贴数码专场直降',
        coverUrl: '',
        authorName: '带货号',
        authorMid: 5003,
        durationSeconds: 60,
        viewCount: 12000,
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
        bvid: 'BV1wl001',
        aid: 3001,
        cid: 4001,
        title: '稍后再看播客',
        coverUrl: '',
        authorName: '播客主',
        durationSeconds: 600,
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniFavFolder>>> fetchFavFolders(
    int mid, {
    int? rid,
  }) async {
    return const ApiSuccess<List<OmniFavFolder>>(<OmniFavFolder>[
      OmniFavFolder(id: 777, title: '听歌收藏夹', mediaCount: 1),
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
        aid: 3002,
        cid: 4002,
        title: '收藏夹金曲',
        coverUrl: '',
        authorName: '收藏UP',
        durationSeconds: 210,
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    return ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: bvid,
        aid: 1001,
        cid: 2001,
        title: '【精选】星辰大海技术电台',
        description: '视频简介测试文本',
        coverUrl: '',
        authorName: '星海电台',
        authorMid: 5001,
        authorFace: '',
        viewCount: 88000,
        danmakuCount: 10,
        likeCount: 100,
        coinCount: 20,
        favoriteCount: 30,
        replyCount: 42,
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
    return const ApiSuccess<OmniPlayUrlData>(
      OmniPlayUrlData(
        quality: 80,
        acceptQuality: <int>[80, 64],
        acceptDescription: <String>['1080P 高清', '720P 高清'],
        videoStreams: <DashMediaStream>[
          DashMediaStream(
            id: 80,
            baseUrl: 'https://upos.example.com/v1080.m4s',
            backupUrls: <String>[],
            bandwidth: 2000000,
            codecs: 'hev1',
          ),
        ],
        audioStreams: <DashMediaStream>[
          DashMediaStream(
            id: 30280,
            baseUrl: 'https://upos.example.com/a192.m4s',
            backupUrls: <String>[],
            bandwidth: 192000,
            codecs: 'mp4a.40.2',
          ),
          DashMediaStream(
            id: 30232,
            baseUrl: 'https://upos.example.com/a132.m4s',
            backupUrls: <String>[],
            bandwidth: 132000,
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
  }) async =>
      baseUrl;

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitles({
    required String bvid,
    required int cid,
  }) async {
    return const ApiSuccess<List<SubtitleCue>>(<SubtitleCue>[
      SubtitleCue(fromSeconds: 0, toSeconds: 10, content: '第一句字幕：星辰大海'),
    ]);
  }

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[]);

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess<OmniVideoRelation>(OmniVideoRelation());

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      ApiSuccess<OmniAuthorCard>(
        OmniAuthorCard(mid: mid, name: '测试UP_$mid', faceUrl: ''),
      );

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchUserSpaceVideos({
    required int mid,
    int page = 1,
    int ps = 20,
    String keyword = '',
  }) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    return const ApiSuccess<OmniCommentPage>(
      OmniCommentPage(
        items: <OmniCommentItem>[
          OmniCommentItem(
            rpid: 1,
            oid: 1001,
            authorMid: 9001,
            authorName: '正常评论者',
            message: '讲得非常好！',
            timeDesc: '刚刚',
          ),
          OmniCommentItem(
            rpid: 2,
            oid: 1001,
            authorMid: 9002,
            authorName: '带货水军',
            message: '领券下单立减50！点击下方链接',
            timeDesc: '刚刚',
          ),
        ],
        totalCount: 42,
        hasMore: false,
      ),
    );
  }

  @override
  Future<ApiResult<OmniPlayerInfoData>> fetchPlayerInfo({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess<OmniPlayerInfoData>(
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

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitleCues(
    String subtitleUrl,
  ) async =>
      const ApiSuccess<List<SubtitleCue>>(<SubtitleCue>[
        SubtitleCue(fromSeconds: 0, toSeconds: 10, content: '第一句字幕：星辰大海'),
      ]);

  @override
  Future<ApiResult<OmniVideoShotData?>> fetchVideoShot({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess<OmniVideoShotData?>(null);

  @override
  Future<ApiResult<OmniHighEnergyData?>> fetchHighEnergyCurve(int cid) async =>
      const ApiSuccess<OmniHighEnergyData?>(null);

  @override
  Future<ApiResult<List<OmniVideoTag>>> fetchVideoTags({
    required String bvid,
    int? aid,
  }) async =>
      const ApiSuccess<List<OmniVideoTag>>(<OmniVideoTag>[]);

  @override
  Future<ApiResult<bool>> likeDanmaku({
    required int cid,
    required int dmid,
    int op = 1,
  }) async =>
      const ApiSuccess<bool>(true);

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess<List<OmniEmotePackage>>(<OmniEmotePackage>[]);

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
  testWidgets(
    'Stage 28 Layer 2 - Full DesktopShell end-to-end user journey across Phase 4.6, 5, and 6',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _E2EFakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      await app.setPureMode(false);
      await app.setSidebarSectionVisible('recommend', true);

      final bus = OmniEventBus();
      final player = NoopPlayerController();
      final ctx = OmniModuleContext(
        apiService: api,
        eventBus: bus,
        playerController: player,
        storage: storage,
      );
      final reg = ModuleRegistry(
        moduleContext: ctx,
        modules: createBuiltinModules(),
      );
      await tester.runAsync(() => reg.initAll());
      addTearDown(() async {
        await tester.runAsync(() => reg.disposeAll());
        app.dispose();
        await bus.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: OmniTheme.light(),
          home: DesktopShell(
            appController: app,
            apiService: api,
            eventBus: bus,
            moduleContext: ctx,
            registry: reg,
            playerControllerFactory: (_) => NoopPlayerController(),
            enableNativeFullscreen: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Switch to 推荐 tab (default pure-mode initial section is 关注)
      await tester.tap(find.text('推荐'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // --- 1. Recommend Feed & ContentFilter default commercial ad hiding ---
      expect(find.text('【精选】星辰大海技术电台'), findsOneWidget);
      expect(find.text('深夜钢琴白噪音合集'), findsOneWidget);
      // Commercial ad BV1e2eAd should be filtered automatically
      expect(find.text('【好物推荐】百亿补贴数码专场直降'), findsNothing);

      // Open ⋮ menu on second card -> 不感兴趣 -> Undo -> restores card
      final menus = find.byType(PopupMenuButton<String>);
      expect(menus, findsNWidgets(2));
      await tester.tap(menus.at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('不感兴趣').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('深夜钢琴白噪音合集'), findsNothing);
      await tester.tap(find.text('撤销').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('深夜钢琴白噪音合集'), findsOneWidget);

      // Open ⋮ menu on second card -> 屏蔽该 UP 主 -> card hidden
      await tester.tap(find.byType(PopupMenuButton<String>).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('屏蔽该 UP 主').last);
      await tester.pump();
      expect(find.text('深夜钢琴白噪音合集'), findsNothing);

      // Open ⋮ menu on first card -> 加入听视频队列 -> 纯音频播放
      await tester.tap(find.byType(PopupMenuButton<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('加入听视频队列').last);
      await tester.pump();

      await tester.tap(find.byType(PopupMenuButton<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('纯音频播放').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // --- 2. Phase 5 AudioListenPage + MiniBar + Handoff to PlayerPage ---
      expect(find.byType(AudioListenPage), findsOneWidget);
      expect(find.text('第一句字幕：星辰大海'), findsOneWidget);

      await tester.tap(find.byKey(const Key('audio_speed_btn')));
      await tester.pump();
      expect(find.text('1.25x'), findsOneWidget);

      await tester.tap(find.byKey(const Key('audio_vinyl_toggle_btn')));
      await tester.pump();
      expect(find.text('切回封面'), findsOneWidget);

      await tester.tap(find.text('待播队列'));
      await tester.pump();
      await tester.tap(find.text('B站歌单'));
      await tester.pump();
      expect(find.text('听歌收藏夹'), findsOneWidget);

      // Switch to 推荐 -> OmniAudioMiniBar appears at bottom
      await tester.tap(find.text('推荐'));
      await tester.pump();
      expect(find.byType(OmniAudioMiniBar), findsOneWidget);

      // Clear all queued SnackBars and pump exit animation, then tap mini bar
      ScaffoldMessenger.of(
        tester.element(find.byType(OmniAudioMiniBar)),
      ).clearSnackBars();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const Key('audio_mini_expand')));
      await tester.pump();
      expect(find.byType(AudioListenPage), findsOneWidget);

      await tester.tap(find.byKey(const Key('audio_switch_to_video_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // --- 3. PlayerPage Cross-Route Filtering, Full-Width Tabs & Avatar Nav ---
      expect(find.byType(PlayerPage), findsOneWidget);
      expect(find.byKey(const Key('player_side_capsule_tabs')), findsOneWidget);

      await tester.tap(find.textContaining('评论'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Spam comment filtered via cross-route OmniCardActionScope
      expect(find.text('讲得非常好！'), findsOneWidget);
      expect(find.text('领券下单立减50！点击下方链接'), findsNothing);

      // Tap commenter name -> UserSpacePage
      await tester.tap(find.text('正常评论者'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(UserSpacePage), findsOneWidget);

      // Pop UserSpacePage and PlayerPage back to DesktopShell
      Navigator.of(tester.element(find.byType(UserSpacePage))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      Navigator.of(tester.element(find.byType(PlayerPage))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // --- 4. SwipeFeedPage Journey ---
      await tester.tap(find.text('刷视频'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(SwipeFeedPage), findsOneWidget);

      await tester.tap(find.byKey(const Key('swipe_comment_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('swipe_comments_drawer')), findsOneWidget);
      expect(find.text('讲得非常好！'), findsOneWidget);
      expect(find.text('领券下单立减50！点击下方链接'), findsNothing);

      // --- 5. PluginCenterPage Full Flow ---
      await tester.tap(find.text('插件'));
      await tester.pump();
      expect(find.byType(PluginCenterPage), findsOneWidget);
      expect(find.byKey(const Key('plugin_card_content_filter')), findsOneWidget);
      expect(
        find.byKey(const Key('plugin_card_com.omnibili.sponsor_block')),
        findsOneWidget,
      );

      // Add keyword + regex + UID rules
      await tester.enterText(
        find.byKey(const Key('filter_keyword_input')),
        '/测试正则.*/i',
      );
      await tester.tap(find.byKey(const Key('filter_keyword_add_btn')));
      await tester.pump();
      final scope = OmniCardActionScope.maybeOf(
        tester.element(find.byType(PluginCenterPage)),
      );
      expect(scope, isNotNull);
      expect(
        scope!.contentFilter!.rules.blockedKeywords,
        contains('/测试正则.*/i'),
      );

      await tester.enterText(
        find.byKey(const Key('filter_uid_input')),
        '778899',
      );
      await tester.tap(find.byKey(const Key('filter_uid_add_btn')));
      await tester.pump();
      expect(scope.contentFilter!.rules.blockedUpMids, contains(778899));

      // JSON Export -> Import dialog smoke
      await tester.tap(find.byKey(const Key('plugin_import_export_btn')));
      await tester.pumpAndSettle();
      expect(find.text('导入 / 导出过滤规则'), findsOneWidget);
      await tester.tap(find.text('导入规则'));
      await tester.pumpAndSettle();

      // --- 6. SettingsPage Sync & Shortcut ---
      ScaffoldMessenger.of(
        tester.element(find.byType(PluginCenterPage)),
      ).clearSnackBars();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('设置'));
      await tester.pump();
      expect(find.byType(SettingsPage), findsOneWidget);

      final pluginsOrderRow = find.byKey(
        const ValueKey<String>('sidebar_order_plugins'),
      );
      await tester.ensureVisible(pluginsOrderRow);
      await tester.pump();
      expect(pluginsOrderRow, findsOneWidget);

      final openPluginsBtn = find.byKey(
        const Key('settings_open_plugin_center_btn'),
      );
      await Scrollable.ensureVisible(
        tester.element(openPluginsBtn),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(openPluginsBtn);
      await tester.pumpAndSettle();
      expect(find.byType(PluginCenterPage), findsOneWidget);

      // Drain 800ms filter stats debounce timer before test exit
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets(
    'Stage 28 Layer 2 - PlayerWindowShell provides OmniCardActionScope for standalone window',
    (tester) async {
      final storage = MemoryKeyValueStorage();
      final api = _E2EFakeApi();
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
      final ipc = _FakePlayerWindowIpcClient();
      addTearDown(() async {
        await ipc.dispose();
        app.dispose();
        await bus.dispose();
      });

      await tester.pumpWidget(
        PlayerWindowShell(
          appController: app,
          apiService: api,
          eventBus: bus,
          moduleContext: ctx,
          registry: reg,
          ipcClient: ipc,
          playerControllerFactory: (_) => NoopPlayerController(),
          enableNativeFullscreen: false,
        ),
      );
      await tester.pump();
      expect(find.text('正在载入独立播放窗口...'), findsOneWidget);

      const payload = OmniPlayerWindowLaunchPayload(
        item: OmniVideoItem(
          bvid: 'BV1win01',
          aid: 1001,
          cid: 2001,
          title: '独立窗口视频',
          coverUrl: '',
          authorName: '测试UP',
          authorMid: 5001,
        ),
        currentUserMid: 1001,
      );
      ipc.emit(
        PlayerWindowIpcMessage(type: 'open', data: payload.toJson()),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(PlayerPage), findsOneWidget);
      final scope = OmniCardActionScope.maybeOf(
        tester.element(find.byType(PlayerPage)),
      );
      expect(scope, isNotNull);
      expect(scope!.contentFilter, isNotNull);
    },
  );
}

class _FakePlayerWindowIpcClient extends PlayerWindowIpcClient {
  final StreamController<PlayerWindowIpcMessage> _ctrl =
      StreamController<PlayerWindowIpcMessage>.broadcast();

  _FakePlayerWindowIpcClient() : super(port: 0, slot: 0, token: 'test');

  @override
  Stream<PlayerWindowIpcMessage> get incoming => _ctrl.stream;

  @override
  List<PlayerWindowIpcMessage> drainBufferedIncoming() =>
      const <PlayerWindowIpcMessage>[];

  @override
  Future<void> connect() async {}

  @override
  void sendProgress(String bvid, int cid, int playedTimeSeconds) {}

  @override
  void sendClosed() {}

  void emit(PlayerWindowIpcMessage msg) {
    if (!_ctrl.isClosed) _ctrl.add(msg);
  }

  @override
  Future<void> dispose() async {
    await _ctrl.close();
  }
}
