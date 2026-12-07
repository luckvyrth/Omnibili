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
import 'package:omnibili/core/player/danmaku_block_filter.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/shell/desktop_shell.dart';
import 'package:omnibili/ui/widgets/omni_comments_panel.dart';

class _Stage19FakeApi implements BiliApiService, BiliAssetsWriteApi {
  final List<int> hatedRpids = <int>[];
  final List<int> deletedRpids = <int>[];
  final List<String> addedBlockFilters = <String>[];
  bool historyPaused = false;
  bool historyCleared = false;
  bool watchLaterCleared = false;
  String? createdFavTitle;
  String? deletedFavId;
  int? addedWatchLaterAid;

  final List<OmniFavFolder> _folders = <OmniFavFolder>[
    const OmniFavFolder(id: 501, title: '默认收藏夹', mediaCount: 1),
  ];

  @override
  bool get isLoggedIn => true;

  @override
  Future<void> initialize() async {}

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> logout() async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async =>
      const ApiSuccess(
        OmniUserProfile(
          mid: 999,
          uname: 'Stage19User',
          faceUrl: '',
          level: 6,
          isLogin: true,
        ),
      );

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async =>
      const ApiSuccess(<OmniVideoItem>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchHistory({
    int max = 0,
    int viewAt = 0,
    int ps = 20,
  }) async {
    if (historyCleared) return const ApiSuccess(<OmniVideoItem>[]);
    return const ApiSuccess(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1hist000001',
        aid: 11,
        cid: 110,
        title: '历史记录测试视频',
        coverUrl: '',
        authorName: 'UP1',
        durationSeconds: 120,
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchWatchLater({
    int page = 1,
    int ps = 20,
  }) async {
    if (watchLaterCleared) return const ApiSuccess(<OmniVideoItem>[]);
    return const ApiSuccess(<OmniVideoItem>[
      OmniVideoItem(
        bvid: 'BV1later00001',
        aid: 21,
        cid: 210,
        title: '稍后再看第一集',
        coverUrl: '',
        authorName: 'UP1',
        durationSeconds: 180,
      ),
      OmniVideoItem(
        bvid: 'BV1later00002',
        aid: 22,
        cid: 220,
        title: '稍后再看第二集',
        coverUrl: '',
        authorName: 'UP2',
        durationSeconds: 200,
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniFavFolder>>> fetchFavFolders(
    int mid, {
    int? rid,
  }) async =>
      ApiSuccess(List<OmniFavFolder>.from(_folders));

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchFavResources({
    required int mediaId,
    int page = 1,
    int ps = 20,
  }) async =>
      const ApiSuccess(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async =>
      ApiSuccess(
        OmniVideoDetail(
          bvid: bvid,
          aid: 100,
          cid: 200,
          title: 'Video $bvid',
          description: '',
          coverUrl: '',
          authorName: 'Author',
          authorMid: 1,
          authorFace: '',
          viewCount: 10,
          danmakuCount: 1,
          likeCount: 1,
          coinCount: 1,
          favoriteCount: 1,
          pages: const [
            OmniVideoPage(cid: 200, page: 1, partTitle: 'P1', durationSeconds: 120),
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
          acceptQuality: [80],
          acceptDescription: ['1080P'],
          videoStreams: [
            DashMediaStream(
              id: 80,
              baseUrl: 'https://example.com/v.m4s',
              backupUrls: [],
              bandwidth: 1000,
              codecs: 'hev1.1.6.L120.90',
            ),
          ],
          audioStreams: [],
        ),
      );

  @override
  Future<String> selectOptimalCdnUrl({
    required String baseUrl,
    List<String> backupUrls = const <String>[],
  }) async =>
      baseUrl;

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess(<DanmakuItem>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async =>
      const ApiSuccess(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess(OmniAuthorCard(mid: 1, name: 'Author', faceUrl: ''));

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess(OmniVideoRelation());

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    return const ApiSuccess(
      OmniCommentPage(
        totalCount: 2,
        items: [
          OmniCommentItem(
            rpid: 7001,
            oid: 100,
            authorMid: 999,
            authorName: 'Stage19User',
            authorFace: '',
            authorLevel: 6,
            message: '我自己的测试评论',
            likeCount: 3,
            timeDesc: '刚刚',
            location: '北京',
          ),
          OmniCommentItem(
            rpid: 7002,
            oid: 100,
            authorMid: 888,
            authorName: 'OtherUser',
            authorFace: '',
            authorLevel: 4,
            message: '别人的评论内容',
            likeCount: 1,
            timeDesc: '1分钟前',
            location: '上海',
          ),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess(<OmniEmotePackage>[]);

  @override
  Future<ApiResult<bool>> hateComment({
    required int aid,
    required int rpid,
    required bool hate,
  }) async {
    hatedRpids.add(rpid);
    return const ApiSuccess(true);
  }

  @override
  Future<ApiResult<bool>> deleteComment({
    required int aid,
    required int rpid,
  }) async {
    deletedRpids.add(rpid);
    return const ApiSuccess(true);
  }

  @override
  Future<ApiResult<List<OmniDanmakuBlockRule>>> fetchDanmakuBlockRules() async =>
      const ApiSuccess(<OmniDanmakuBlockRule>[
        OmniDanmakuBlockRule(id: 1, type: 0, filter: '云端剧透'),
      ]);

  @override
  Future<ApiResult<OmniDanmakuBlockRule>> addDanmakuBlockRule({
    required int type,
    required String filter,
  }) async {
    addedBlockFilters.add(filter);
    return ApiSuccess(OmniDanmakuBlockRule(id: 99, type: type, filter: filter));
  }

  @override
  Future<ApiResult<bool>> deleteDanmakuBlockRule(int ruleId) async =>
      const ApiSuccess(true);

  @override
  Future<ApiResult<OmniFavFolder>> createFavFolder({
    required String title,
    String intro = '',
    bool isPublic = true,
  }) async {
    createdFavTitle = title;
    final folder = OmniFavFolder(id: 502, title: title, mediaCount: 0);
    _folders.add(folder);
    return ApiSuccess(folder);
  }

  @override
  Future<ApiResult<bool>> editFavFolder({
    required int mediaId,
    required String title,
    String intro = '',
    bool isPublic = true,
  }) async =>
      const ApiSuccess(true);

  @override
  Future<ApiResult<bool>> deleteFavFolder(int mediaId) async {
    deletedFavId = mediaId.toString();
    _folders.removeWhere((f) => f.id == mediaId);
    return const ApiSuccess(true);
  }

  @override
  Future<ApiResult<bool>> deleteHistoryItem({
    required String business,
    required int oid,
  }) async =>
      const ApiSuccess(true);

  @override
  Future<ApiResult<bool>> clearHistory() async {
    historyCleared = true;
    return const ApiSuccess(true);
  }

  @override
  Future<ApiResult<bool>> fetchHistoryPaused() async =>
      ApiSuccess(historyPaused);

  @override
  Future<ApiResult<bool>> setHistoryPaused(bool paused) async {
    historyPaused = paused;
    return ApiSuccess(paused);
  }

  @override
  Future<ApiResult<bool>> addToWatchLater({required int aid}) async {
    addedWatchLaterAid = aid;
    return const ApiSuccess(true);
  }

  @override
  Future<ApiResult<bool>> removeFromWatchLater({required int aid}) async =>
      const ApiSuccess(true);

  @override
  Future<ApiResult<bool>> clearWatchLater() async {
    watchLaterCleared = true;
    return const ApiSuccess(true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
        'Unexpected call: ${invocation.memberName}',
      );
}

void main() {
  group('Stage 19 P0-B DanmakuBlockFilter', () {
    test('blocks keyword, regex, and userHash while ignoring invalid regex', () {
      final filter = OmniDanmakuBlockFilter()
        ..updateRules(const <OmniDanmakuBlockRule>[
          OmniDanmakuBlockRule(type: 0, filter: '剧透'),
          OmniDanmakuBlockRule(type: 1, filter: r'^\d{5,}$'),
          OmniDanmakuBlockRule(type: 1, filter: '[unclosed_regex'),
          OmniDanmakuBlockRule(type: 2, filter: 'badhash'),
        ]);

      expect(
        filter.shouldBlock(
          const DanmakuItem(
            text: '前方剧透注意',
            timeSeconds: 1.0,
            color: 0xFFFFFF,
            mode: 1,
            midHash: 'u1',
          ),
        ),
        isTrue,
      );
      expect(
        filter.shouldBlock(
          const DanmakuItem(
            text: '123456',
            timeSeconds: 2.0,
            color: 0xFFFFFF,
            mode: 1,
            midHash: 'u2',
          ),
        ),
        isTrue,
      );
      expect(
        filter.shouldBlock(
          const DanmakuItem(
            text: '正常弹幕',
            timeSeconds: 3.0,
            color: 0xFFFFFF,
            mode: 1,
            midHash: 'badHash',
          ),
        ),
        isTrue,
      );
      expect(
        filter.shouldBlock(
          const DanmakuItem(
            text: '好看极了',
            timeSeconds: 4.0,
            color: 0xFFFFFF,
            mode: 1,
            midHash: 'good',
          ),
        ),
        isFalse,
      );
    });
  });

  group('Stage 19 P0-B Comments & Player Write Actions', () {
    testWidgets('OmniCommentsPanel supports dislike, copy, and own-comment delete',
        (WidgetTester tester) async {
      final api = _Stage19FakeApi();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OmniCommentsPanel(
              aid: 100,
              currentUserMid: 999,
              apiService: api,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('我自己的测试评论'), findsOneWidget);
      expect(find.text('别人的评论内容'), findsOneWidget);

      // Delete icon appears ONLY for own comment (7001), not other user (7002).
      expect(find.byKey(const Key('comment_delete_7001')), findsOneWidget);
      expect(find.byKey(const Key('comment_delete_7002')), findsNothing);

      // Dislike comment 7002.
      await tester.tap(find.byKey(const Key('comment_dislike_7002')));
      await tester.pump();
      expect(api.hatedRpids, contains(7002));

      // Copy comment 7002.
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.tap(find.byKey(const Key('comment_copy_7002')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(copiedText, '别人的评论内容');
      expect(find.text('已复制评论内容'), findsOneWidget);

      // Delete own comment 7001 via confirmation dialog.
      await tester.tap(find.byKey(const Key('comment_delete_7001')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('comment_delete_confirm_btn')));
      await tester.pumpAndSettle();

      expect(api.deletedRpids, contains(7001));
      expect(find.text('我自己的测试评论'), findsNothing);
    });

    testWidgets(
      'PlayerPage opens danmaku block dialog, adds rule, and adds to watch later',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 760));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final storage = MemoryKeyValueStorage();
        final api = _Stage19FakeApi();
        final eventBus = OmniEventBus();
        final moduleContext = OmniModuleContext(
          eventBus: eventBus,
          playerController: NoopPlayerController(),
          storage: storage,
        );
        final registry = ModuleRegistry(
          moduleContext: moduleContext,
          modules: const [],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1stage19p0b',
                aid: 100,
                cid: 200,
                title: 'Stage 19 Player Test',
                coverUrl: '',
                authorName: 'Author',
                authorMid: 1,
                durationSeconds: 120,
              ),
              apiService: api,
              playerController: NoopPlayerController(),
              moduleContext: moduleContext,
              registry: registry,
              enableNativeFullscreen: false,
              currentUserMid: 999,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Watch later quick-add button in info tab.
        final wlBtn = find.byKey(const Key('player_watch_later_btn'));
        await tester.ensureVisible(wlBtn);
        await tester.tap(wlBtn);
        await tester.pump();
        expect(api.addedWatchLaterAid, 100);

        // Open danmaku settings -> blocklist dialog -> add keyword.
        await tester.tap(find.byKey(const Key('player_danmaku_settings_button')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('player_danmaku_block_btn')));
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byKey(const Key('danmaku_block_dialog')), findsOneWidget);
        expect(find.text('云端剧透'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('danmaku_block_input')),
          '自定义屏蔽',
        );
        await tester.tap(find.byKey(const Key('danmaku_block_add_btn')));
        await tester.pump(const Duration(milliseconds: 250));
        expect(api.addedBlockFilters, contains('自定义屏蔽'));
        expect(find.text('自定义屏蔽'), findsOneWidget);
      },
    );
  });

  group('Stage 19 P0-B DesktopShell Mine Assets CRUD', () {
    testWidgets(
      'supports history pause/clear, favorite folder create/delete, and watch-later play-all',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 760));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final storage = MemoryKeyValueStorage();
        final api = _Stage19FakeApi();
        final appController = AppController(storage: storage, apiService: api);
        await appController.refreshUser();
        final eventBus = OmniEventBus();
        final moduleContext = OmniModuleContext(
          eventBus: eventBus,
          playerController: NoopPlayerController(),
          storage: storage,
        );
        final registry = ModuleRegistry(
          moduleContext: moduleContext,
          modules: const [],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: DesktopShell(
              appController: appController,
              apiService: api,
              eventBus: eventBus,
              moduleContext: moduleContext,
              registry: registry,
              playerControllerFactory: (_) => NoopPlayerController(),
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pump();

        // Go to Mine -> History tab.
        await tester.tap(find.byKey(const Key('nav_section_mine')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        await tester.tap(find.byKey(const Key('mine_history_pause_btn')));
        await tester.pump();
        expect(api.historyPaused, isTrue);

        await tester.tap(find.byKey(const Key('mine_history_clear_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('mine_clear_confirm_btn')));
        await tester.pumpAndSettle();
        expect(api.historyCleared, isTrue);

        // Switch to Favorites tab -> create folder.
        await tester.tap(find.byKey(const Key('mine_tab_favorites')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        await tester.tap(find.byKey(const Key('mine_fav_create_btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('fav_folder_title_input')),
          'Stage19精选',
        );
        await tester.tap(find.byKey(const Key('fav_folder_submit_btn')));
        await tester.pumpAndSettle();
        expect(api.createdFavTitle, 'Stage19精选');
        expect(find.text('Stage19精选 (0)'), findsOneWidget);

        // Switch to Watch Later tab -> Play All launches PlayerPage.
        await tester.tap(find.byKey(const Key('mine_tab_watch_later')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        await tester.tap(find.byKey(const Key('mine_watch_later_play_all_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byType(PlayerPage), findsOneWidget);
      },
    );
  });
}
