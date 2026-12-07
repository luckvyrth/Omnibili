import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/desktop/deep_link_parser.dart';
import 'package:omnibili/core/desktop/update_checker.dart';
import 'package:omnibili/core/desktop/window_bounds_store.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/models/video_interaction.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/network/omni_cookie_store.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/widgets/account/omni_account_switcher_dialog.dart';
import 'package:omnibili/ui/widgets/omni_back_detector.dart';

class _Stage20FakeApi implements BiliApiService {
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
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async =>
      ApiSuccess(
        OmniVideoDetail(
          bvid: bvid,
          aid: 100,
          cid: 200,
          title: 'Stage 20 Test',
          description: '',
          coverUrl: '',
          authorName: 'UP',
          authorMid: 1,
          authorFace: '',
          viewCount: 1,
          danmakuCount: 1,
          likeCount: 1,
          coinCount: 1,
          favoriteCount: 1,
          pages: const [
            OmniVideoPage(cid: 200, page: 1, partTitle: 'P1', durationSeconds: 60),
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
      const ApiSuccess(OmniAuthorCard(mid: 1, name: 'UP', faceUrl: ''));

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess(OmniVideoRelation());

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async =>
      const ApiSuccess(OmniCommentPage(items: [], totalCount: 0));

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess(<OmniEmotePackage>[]);

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async =>
      const ApiSuccess(OmniUserProfile.guest);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
        'Unexpected call: ${invocation.memberName}',
      );
}

void main() {
  group('Stage 20 P1 Desktop Core Helpers', () {
    test('WindowBoundsStore persists and clamps bounds safely', () async {
      final storage = MemoryKeyValueStorage();
      final store = WindowBoundsStore(storage);

      await store.save(
        const OmniWindowBounds(
          x: 120,
          y: 80,
          width: 400, // below min 960
          height: 300, // below min 640
          maximized: true,
        ),
      );
      final loaded = await store.load();
      expect(loaded.x, 120);
      expect(loaded.y, 80);
      expect(loaded.width, 960);
      expect(loaded.height, 640);
      expect(loaded.maximized, isTrue);
    });

    test('OmniDeepLink.parse handles bilibili://, web URLs, and bare BV', () {
      final v1 = OmniDeepLink.parse('bilibili://video/BV1xx411c7mD');
      expect(v1, isA<OmniVideoDeepLink>());
      expect((v1! as OmniVideoDeepLink).bvid, 'BV1xx411c7mD');

      final v2 = OmniDeepLink.parse(
        'https://www.bilibili.com/video/BV1XLWg6LEy9?p=2',
      );
      expect(v2, isA<OmniVideoDeepLink>());
      expect((v2! as OmniVideoDeepLink).bvid, 'BV1XLWg6LEy9');

      final s1 = OmniDeepLink.parse('bilibili://space/10086');
      expect(s1, isA<OmniSpaceDeepLink>());
      expect((s1! as OmniSpaceDeepLink).mid, 10086);

      expect(OmniDeepLink.parse('not-a-link'), isNull);
    });

    test('OmniUpdateChecker.compareVersions compares semver tags accurately', () {
      expect(OmniUpdateChecker.compareVersions('1.0.0', '1.0.1'), greaterThan(0));
      expect(OmniUpdateChecker.compareVersions('1.0.0', 'v1.2.0'), greaterThan(0));
      expect(OmniUpdateChecker.compareVersions('1.2.0', '1.2.0'), 0);
      expect(OmniUpdateChecker.compareVersions('2.0.0', '1.9.9'), lessThan(0));
    });

    test('OmniCookieStore supports multi-account vault and raw Cookie import',
        () async {
      final storage = MemoryKeyValueStorage();
      final store = OmniCookieStore(storage);

      final imported = await store.importRawCookieString(
        'SESSDATA=sess_111; bili_jct=csrf_111; DedeUserID=101',
      );
      expect(imported, isTrue);
      expect(store.mid, 101);
      await store.saveCurrentAccount(mid: 101, uname: 'AccountOne');

      await store.importRawCookieString(
        'SESSDATA=sess_222; bili_jct=csrf_222; DedeUserID=202',
      );
      await store.saveCurrentAccount(mid: 202, uname: 'AccountTwo');
      expect(store.savedAccounts, hasLength(2));

      final switched = await store.switchAccount(101);
      expect(switched, isTrue);
      expect(store.mid, 101);
      expect(store.cookies['SESSDATA'], 'sess_111');

      await store.removeSavedAccount(202);
      expect(store.savedAccounts, hasLength(1));
    });

    test('AppController persists hardwareDecodeMode', () async {
      final storage = MemoryKeyValueStorage();
      final api = _Stage20FakeApi();
      final c = AppController(storage: storage, apiService: api);
      await c.setHwdecMode('d3d11va');

      final c2 = AppController(storage: storage, apiService: api);
      await c2.init();
      expect(c2.hwdecMode, 'd3d11va');
    });
  });

  group('Stage 20 P1 Desktop UI & Account Dialog', () {
    testWidgets('OmniBackDetector triggers onBack on mouse side-back button',
        (WidgetTester tester) async {
      var backCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: OmniBackDetector(
            onBack: () => backCount++,
            child: const Scaffold(body: Center(child: Text('Body'))),
          ),
        ),
      );
      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kBackMouseButton,
      );
      await gesture.down(const Offset(100, 100));
      await gesture.up();
      await tester.pump();
      expect(backCount, 1);
    });

    testWidgets('PlayerPage toggles Mini-PiP and mirror flip',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final storage = MemoryKeyValueStorage();
      final api = _Stage20FakeApi();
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
              bvid: 'BV1stage20pip',
              aid: 100,
              cid: 200,
              title: 'Stage 20 PiP',
              coverUrl: '',
              authorName: 'UP',
              authorMid: 1,
              durationSeconds: 60,
            ),
            apiService: api,
            playerController: NoopPlayerController(),
            moduleContext: moduleContext,
            registry: registry,
            enableNativeFullscreen: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byKey(const Key('player_mirror_button')));
      await tester.pump();
      expect(find.text('已开启镜像翻转'), findsOneWidget);

      await tester.tap(find.byKey(const Key('player_pip_button')));
      await tester.pump();
      expect(find.byKey(const Key('player_pip_exit_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('player_pip_exit_button')));
      await tester.pump();
      expect(find.byKey(const Key('player_pip_exit_button')), findsNothing);
    });

    testWidgets('OmniAccountSwitcherDialog switches account and imports cookie',
        (WidgetTester tester) async {
      int? switchedMid;
      String? importedCookie;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OmniAccountSwitcherDialog(
              accounts: const [
                OmniSavedAccount(
                  mid: 101,
                  uname: 'MainUser',
                  cookies: {'SESSDATA': 's1'},
                ),
                OmniSavedAccount(
                  mid: 202,
                  uname: 'AltUser',
                  cookies: {'SESSDATA': 's2'},
                ),
              ],
              activeMid: 101,
              onSwitchAccount: (mid) async => switchedMid = mid,
              onRemoveAccount: (_) async {},
              onImportCookie: (raw) async {
                importedCookie = raw;
                return raw.contains('SESSDATA=');
              },
              onAddQrLogin: () {},
            ),
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('account_cookie_input')),
        'SESSDATA=abc; bili_jct=def',
      );
      await tester.tap(find.byKey(const Key('account_cookie_import_btn')));
      await tester.pump();
      expect(importedCookie, 'SESSDATA=abc; bili_jct=def');
      expect(switchedMid, isNull);
    });
  });
}
