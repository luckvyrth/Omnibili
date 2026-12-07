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
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/widgets/omni_comments_panel.dart';

class _Stage8FakeApi implements BiliApiService {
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
        mid: 10086,
        uname: 'LuLuck',
        faceUrl: '',
        isLogin: true,
        level: 6,
        coins: 248.5,
        vipLabel: '年度大会员',
      ),
    );
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(
    String bvid,
  ) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess<OmniAuthorCard>(
        OmniAuthorCard(mid: 888, name: '测试UP主', faceUrl: ''),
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
        bvid: 'BV1stage8',
        aid: 8899,
        cid: 1001,
        title: '阶段8高清矢量体验测试',
        description: '简介',
        coverUrl: '',
        authorName: '测试UP主',
        authorMid: 888,
        authorFace: '',
        viewCount: 1000,
        danmakuCount: 50,
        likeCount: 100,
        coinCount: 20,
        favoriteCount: 10,
        pages: <OmniVideoPage>[
          OmniVideoPage(cid: 1001, page: 1, partTitle: 'P1', durationSeconds: 120),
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
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[]);

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess<OmniVideoRelation>(OmniVideoRelation());

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    return const ApiSuccess<OmniCommentPage>(
      OmniCommentPage(
        totalCount: 12,
        hasMore: false,
        items: <OmniCommentItem>[
          OmniCommentItem(
            rpid: 101,
            oid: 8899,
            authorMid: 888,
            authorName: '极客小明',
            authorLevel: 6,
            message: '主楼评论内容',
            likeCount: 42,
            replyCount: 3,
            timeDesc: '1小时前',
            previewReplies: <OmniCommentItem>[
              OmniCommentItem(
                rpid: 201,
                oid: 8899,
                root: 101,
                authorName: '路人甲',
                authorLevel: 3,
                message: '回复 @极客小明 : 原来是这样！',
                timeDesc: '3-21',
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
    int pageSize = 20,
  }) async {
    return const ApiSuccess<List<OmniCommentItem>>(<OmniCommentItem>[
      OmniCommentItem(
        rpid: 201,
        oid: 8899,
        root: 101,
        authorName: '路人甲',
        authorLevel: 3,
        message: '回复 @极客小明 : 原来是这样！',
        likeCount: 8,
        timeDesc: '3-21',
      ),
      OmniCommentItem(
        rpid: 202,
        oid: 8899,
        root: 101,
        authorMid: 888,
        authorName: '极客小明',
        authorLevel: 6,
        message: '回复 @路人甲 : 谢谢支持！',
        likeCount: 15,
        timeDesc: '3-22',
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess<List<OmniEmotePackage>>(<OmniEmotePackage>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 8 HD Vector Icons, Font Scale, Color Picker & Reply Detail', () {
    test('OmniVideoItem parses recommend pubdate into pubDateText', () {
      final now = DateTime(2026, 11, 26, 20, 0, 0);
      final twoHoursAgo =
          now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch ~/
              1000;
      final item = OmniVideoItem.tryFromRecommendJson(<String, dynamic>{
        'goto': 'av',
        'bvid': 'BV1rec8',
        'id': 123,
        'cid': 456,
        'title': '推荐测试视频',
        'pic': '//i0.hdslb.com/bfs/archive/test.jpg',
        'duration': 180,
        'pubdate': twoHoursAgo,
        'owner': <String, dynamic>{'name': 'UP主', 'mid': 99},
        'stat': <String, dynamic>{'view': 1200, 'danmaku': 30},
      });
      expect(item, isNotNull);
      expect(item!.pubDateText, isNotEmpty);
    });

    test('AppController persists fontScale and supports reorderSidebarSection',
        () async {
      final storage = MemoryKeyValueStorage();
      final api = _Stage8FakeApi();
      final controller = AppController(storage: storage, apiService: api);
      await controller.init();

      await controller.setFontScale(1.15);
      await controller.reorderSidebarSection(0, 2);

      final restored = AppController(storage: storage, apiService: api);
      await restored.init();
      expect(restored.fontScale, closeTo(1.15, 0.001));
      expect(restored.sidebarOrder[2], 'recommend');
    });

    testWidgets(
        'SettingsPage cycles font on mouse wheel and applies custom color picker',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage8FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();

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
          home: Scaffold(
            body: SettingsPage(
              appController: app,
              registry: registry,
              onLoginRequested: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      final initialFont = app.fontFamilyId;
      final fontBox = find.byKey(const Key('font_selector_box'));
      await tester.ensureVisible(fontBox);
      await tester.pump();
      final center = tester.getCenter(fontBox);
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(center));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
      await tester.pump();
      expect(app.fontFamilyId, isNot(equals(initialFont)));

      final colorBtn = find.byKey(const Key('custom_color_picker_btn'));
      await tester.ensureVisible(colorBtn);
      await tester.pumpAndSettle();
      await tester.tap(colorBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('custom_color_hex_input')),
        '#123456',
      );
      await tester.pump();
      await tester.tap(find.text('应用颜色'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(app.accentColorValue, 0xFF123456);
    });

    testWidgets('PlayerPage displays centered numeric volume HUD on wheel scroll',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage8FakeApi();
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
          home: PlayerPage(
            initialItem: const OmniVideoItem(
              bvid: 'BV1stage8',
              aid: 8899,
              cid: 1001,
              title: '阶段8高清矢量体验测试',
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

      final stageCenter = tester.getCenter(
        find.byKey(const Key('player_video_stage_listener')),
      );
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(stageCenter));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
      await tester.pump();

      expect(find.byKey(const Key('player_center_hud')), findsOneWidget);
      expect(find.text('95%'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('player_center_hud')), findsNothing);
    });

    testWidgets(
        'OmniCommentsPanel opens < 详情 reply detail view and navigates back',
        (tester) async {
      final api = _Stage8FakeApi();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 700,
              child: OmniCommentsPanel(
                aid: 8899,
                videoAuthorMid: 888,
                apiService: api,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('主楼评论内容', findRichText: true), findsOneWidget);
      await tester.tap(find.text('展开 3 条回复'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('详情'), findsOneWidget);
      expect(find.text('相关回复共 3 条'), findsOneWidget);
      expect(
        find.text('回复 @路人甲 : 谢谢支持！', findRichText: true),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('comment_thread_back')));
      await tester.pump();
      expect(find.text('相关回复共 3 条'), findsNothing);
    });
  });
}
