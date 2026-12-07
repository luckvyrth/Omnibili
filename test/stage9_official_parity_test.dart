import 'package:flutter/gestures.dart';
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
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/widgets/omni_comments_panel.dart';

class _Stage9FakeApi implements BiliApiService {
  @override
  bool isLoggedIn = true;

  String? lastSentDanmaku;
  int? lastSentDanmakuCid;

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
        coins: 120,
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
        bvid: 'BV1stage9',
        aid: 9900,
        cid: 1001,
        title: '阶段9原版对齐测试',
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
  Future<ApiResult<bool>> sendDanmaku({
    required String bvid,
    required int cid,
    required String message,
    required int progressMs,
    int mode = 1,
    int color = 0xFFFFFF,
    int fontSize = 25,
  }) async {
    lastSentDanmaku = message;
    lastSentDanmakuCid = cid;
    return const ApiSuccess<bool>(true);
  }

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async {
    return const ApiSuccess<List<OmniEmotePackage>>(<OmniEmotePackage>[
      OmniEmotePackage(
        id: 1,
        text: '小黄脸',
        url: '',
        emotes: <OmniCommentEmote>[
          OmniCommentEmote(
            text: '[滑稽]',
            url: 'https://i0.hdslb.com/bfs/emote/huaji.png',
          ),
        ],
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    return const ApiSuccess<OmniCommentPage>(
      OmniCommentPage(
        totalCount: 1,
        hasMore: false,
        items: <OmniCommentItem>[
          OmniCommentItem(
            rpid: 1,
            oid: 9900,
            authorMid: 888,
            authorName: '极客小明',
            authorLevel: 6,
            message: '太强了 [滑稽]',
            likeCount: 12,
            timeDesc: '1小时前',
            emotes: <String, OmniCommentEmote>{
              '[滑稽]': OmniCommentEmote(
                text: '[滑稽]',
                url: 'https://i0.hdslb.com/bfs/emote/huaji.png',
              ),
            },
            pictures: <OmniCommentPicture>[
              OmniCommentPicture(
                imgSrc: 'https://i0.hdslb.com/bfs/archive/pic.png',
                width: 640,
                height: 480,
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Stage9AiModule extends OmniModule {
  @override
  String get id => 'com.omnibili.ai_assistant';

  @override
  String get name => 'AI 助手';

  @override
  String get version => '1.0.0';

  @override
  Future<void> onInit(OmniModuleContext context) async {}

  @override
  Future<void> onDispose() async {}
}

void main() {
  group('Stage 9 Official Parity, Persistence & Bug Fixes', () {
    test('ModuleRegistry persists disabled state across restarts', () async {
      final storage = MemoryKeyValueStorage();
      final api = _Stage9FakeApi();
      final bus = OmniEventBus();
      final player = NoopPlayerController();
      addTearDown(player.dispose);

      final ctx = OmniModuleContext(
        eventBus: bus,
        playerController: player,
        apiService: api,
        storage: storage,
      );

      final reg1 = ModuleRegistry(
        moduleContext: ctx,
        modules: <OmniModule>[_Stage9AiModule()],
      );
      await reg1.initAll();
      expect(reg1.isEnabled('com.omnibili.ai_assistant'), isTrue);

      await reg1.setEnabled('com.omnibili.ai_assistant', false);
      expect(reg1.isEnabled('com.omnibili.ai_assistant'), isFalse);

      // Simulate cold restart with a fresh ModuleRegistry sharing storage.
      final reg2 = ModuleRegistry(
        moduleContext: ctx,
        modules: <OmniModule>[_Stage9AiModule()],
      );
      await reg2.initAll();
      expect(reg2.isEnabled('com.omnibili.ai_assistant'), isFalse);
      expect(reg2.activeModules, isEmpty);
    });

    testWidgets(
        'SettingsPage font wheel does not scroll page and RGB inputs update color',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage9FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();

      final bus = OmniEventBus();
      final player = NoopPlayerController();
      addTearDown(player.dispose);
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

      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ).first,
      );
      final offsetBefore = scrollable.position.pixels;

      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(tester.getCenter(fontBox)));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
      await tester.pump();

      expect(app.fontFamilyId, isNot(equals(initialFont)));
      expect(scrollable.position.pixels, equals(offsetBefore));

      // Open custom color picker and enter R/G/B = 18 / 52 / 86 (#123456)
      final colorBtn = find.byKey(const Key('custom_color_picker_btn'));
      await tester.ensureVisible(colorBtn);
      await tester.pump();
      await tester.tap(colorBtn);
      await tester.pump(const Duration(milliseconds: 250));

      await tester.enterText(find.byKey(const Key('color_r_input')), '18');
      await tester.enterText(find.byKey(const Key('color_g_input')), '52');
      await tester.enterText(find.byKey(const Key('color_b_input')), '86');
      await tester.pump();
      await tester.tap(find.text('应用颜色'));
      await tester.pump(const Duration(milliseconds: 250));

      expect(app.accentColorValue, 0xFF123456);
    });

    testWidgets(
        'PlayerPage sends danmaku inline and opens right-click context menu & stats',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? clipboardText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final storage = MemoryKeyValueStorage();
      final api = _Stage9FakeApi();
      final bus = OmniEventBus();
      final player = NoopPlayerController();
      addTearDown(player.dispose);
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
          home: PlayerPage(
            initialItem: const OmniVideoItem(
              bvid: 'BV1stage9',
              aid: 9900,
              cid: 1001,
              title: '阶段9原版对齐测试',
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

      // Send inline danmaku
      await tester.enterText(
        find.byKey(const Key('danmaku_input_field')),
        '前方高能！',
      );
      await tester.tap(find.byKey(const Key('danmaku_send_button')));
      await tester.pump();
      expect(api.lastSentDanmaku, '前方高能！');
      expect(api.lastSentDanmakuCid, 1001);

      // Right-click on video stage -> 复制视频地址（精准空降）
      final stageCenter = tester.getCenter(
        find.byKey(const Key('player_video_stage_listener')),
      );
      await tester.tapAt(stageCenter, buttons: kSecondaryMouseButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('复制视频地址（精准空降）'), findsOneWidget);
      await tester.tap(find.text('复制视频地址（精准空降）'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(clipboardText, contains('https://www.bilibili.com/video/BV1stage9?t='));

      // Right-click again -> 视频统计信息
      await tester.tapAt(stageCenter, buttons: kSecondaryMouseButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('视频统计信息'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('player_stats_overlay')), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets(
        'OmniCommentsPanel renders inline emotes, picture thumbnails, and opens Lightbox',
        (tester) async {
      final api = _Stage9FakeApi();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 420,
              height: 700,
              child: OmniCommentsPanel(
                aid: 9900,
                videoAuthorMid: 888,
                apiService: api,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      // Emote & picture render as Image widgets inside comment item.
      expect(find.byType(Image), findsNWidgets(2));

      // Tap picture thumbnail to open fullscreen Lightbox viewer.
      await tester.tap(find.byType(Image).last);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });
  });
}
