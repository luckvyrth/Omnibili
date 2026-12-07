import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/desktop/player_window_ipc.dart';
import 'package:omnibili/core/desktop/player_window_slot_manager.dart';
import 'package:omnibili/core/desktop/window_bounds_store.dart';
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
import 'package:omnibili/ui/app.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/pages/settings_page.dart';

class _Stage24FakeApi implements BiliApiService {
  @override
  bool get isLoggedIn => true;
  @override
  void updateNetworkConfig(NetworkConfig config) {}
  @override
  Future<void> initialize() async {}
  @override
  Future<void> logout() async {}
  @override
  Future<void> dispose() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async =>
      const ApiSuccess(
        OmniUserProfile(
          mid: 1001,
          uname: 'MultiWinUser',
          faceUrl: '',
          level: 6,
          isLogin: true,
        ),
      );

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async =>
      const ApiSuccess(<OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1mw0000001',
          aid: 101,
          cid: 201,
          title: '多窗口测试视频1',
          coverUrl: '',
          authorName: 'UP主1',
          durationSeconds: 180,
        ),
      ]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 20,
  }) async =>
      fetchDynamics();

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async =>
      ApiSuccess(
        OmniVideoDetail(
          bvid: bvid,
          aid: 101,
          cid: 201,
          title: '多窗口测试视频 ($bvid)',
          description: '',
          coverUrl: '',
          authorName: 'UP主1',
          authorMid: 1,
          authorFace: '',
          viewCount: 100,
          danmakuCount: 10,
          likeCount: 5,
          coinCount: 2,
          favoriteCount: 3,
          pages: const [
            OmniVideoPage(cid: 201, page: 1, partTitle: 'P1', durationSeconds: 180),
          ],
        ),
      );

  @override
  Future<ApiResult<OmniPlayUrlData>> fetchPlayUrl({
    required String bvid,
    required int cid,
    int qn = 80,
  }) async =>
      const ApiFailure('mock');

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess(<DanmakuItem>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async =>
      const ApiSuccess(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess(OmniAuthorCard(mid: 1, name: 'UP主1', faceUrl: ''));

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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

OmniPlayerWindowLaunchPayload _payload(String bvid) =>
    OmniPlayerWindowLaunchPayload(
      item: OmniVideoItem(
        bvid: bvid,
        aid: 10,
        cid: 20,
        title: 'Title $bvid',
        coverUrl: '',
        authorName: 'UP',
        durationSeconds: 120,
      ),
    );

void main() {
  group('Stage 24-0 Multi-Window Mode', () {
    test('AppController persists & clamps playerWindowLimit (0..5) and pauseOtherWindowsOnOpen',
        () async {
      final storage = MemoryKeyValueStorage();
      final api = _Stage24FakeApi();
      final app1 = AppController(storage: storage, apiService: api);
      await app1.init();

      expect(app1.playerWindowLimit, 0);
      expect(app1.pauseOtherWindowsOnOpen, isTrue);

      await app1.setPlayerWindowLimit(-3);
      expect(app1.playerWindowLimit, 0);

      await app1.setPlayerWindowLimit(99);
      expect(app1.playerWindowLimit, 5);

      await app1.setPlayerWindowLimit(3);
      await app1.setPauseOtherWindowsOnOpen(false);

      final app2 = AppController(storage: storage, apiService: api);
      await app2.init();
      expect(app2.playerWindowLimit, 3);
      expect(app2.pauseOtherWindowsOnOpen, isFalse);
    });

    test('OmniPlayerWindowArgs, LaunchPayload, IpcMessage & WindowBoundsStore round-trip',
        () async {
      final args = OmniPlayerWindowArgs.tryParse(const <String>[
        '--player-window',
        '--slot=4',
        '--ipc-port=54321',
        '--token=abcdef',
      ]);
      expect(args, isNotNull);
      expect(args!.slot, 4);
      expect(args.ipcPort, 54321);
      expect(args.token, 'abcdef');
      expect(OmniPlayerWindowArgs.tryParse(const <String>[]), isNull);

      final p = OmniPlayerWindowLaunchPayload(
        item: const OmniVideoItem(
          bvid: 'BV1roundtrip1',
          aid: 11,
          cid: 22,
          title: '测试标题',
          coverUrl: 'https://example.com/c.jpg',
          authorName: '测试UP',
          durationSeconds: 300,
        ),
        initialPgcEpId: 9001,
        pgcSkipWindow: (opStart: 5, opEnd: 85, edStart: 1200, edEnd: 1290),
      );
      final encoded = PlayerWindowIpcMessage(type: 'open', data: p.toJson())
          .encodeLine();
      final decoded = PlayerWindowIpcMessage.tryDecodeLine(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.type, 'open');
      final p2 = OmniPlayerWindowLaunchPayload.fromJson(decoded.data);
      expect(p2.item.bvid, 'BV1roundtrip1');
      expect(p2.initialPgcEpId, 9001);
      expect(p2.pgcSkipWindow?.opEnd, 85);

      final bounds = WindowBoundsStore.cascadedDefaults(3);
      expect(bounds.x, 140.0 + 64.0);
      expect(bounds.y, 76.0 + 64.0);
    });

    test('PlayerWindowSlotManager enforces limit 0/1/3, FIFO reuse, focus & pause-others IPC',
        () async {
      var limit = 0;
      var pauseOthers = true;
      final spawnedArgs = <List<String>>[];
      final clients = <int, PlayerWindowIpcClient>{};
      final received = <int, List<PlayerWindowIpcMessage>>{};
      final progressEvents = <(String, int, int)>[];

      late PlayerWindowSlotManager manager;
      manager = PlayerWindowSlotManager(
        getWindowLimit: () => limit,
        getPauseOtherWindows: () => pauseOthers,
        onProgress: (bvid, cid, sec) => progressEvents.add((bvid, cid, sec)),
        spawner: (args) async {
          spawnedArgs.add(args);
          final parsed = OmniPlayerWindowArgs.tryParse(args)!;
          final client = PlayerWindowIpcClient(
            port: parsed.ipcPort,
            slot: parsed.slot,
            token: parsed.token,
          );
          clients[parsed.slot] = client;
          received[parsed.slot] = <PlayerWindowIpcMessage>[];
          client.incoming.listen((msg) => received[parsed.slot]!.add(msg));
          await client.connect();
          return null;
        },
      );
      await manager.start();
      addTearDown(() async {
        for (final c in clients.values) {
          await c.dispose();
        }
        await manager.closeAll();
      });

      // Limit 0: disabled
      expect(await manager.openVideo(_payload('BV1a00000001')), isFalse);
      expect(spawnedArgs, isEmpty);

      // Limit 3: open 3 windows, then 4th FIFO-reuses slot 1
      limit = 3;
      expect(await manager.openVideo(_payload('BV1a00000001')), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(await manager.openVideo(_payload('BV1a00000002')), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(await manager.openVideo(_payload('BV1a00000003')), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 25));

      expect(manager.activeSlots, <int>[1, 2, 3]);
      expect(spawnedArgs.length, 3);
      // Opening slot 2 & 3 should have sent pause to slot 1
      expect(received[1]!.where((m) => m.type == 'pause').length, 2);

      // Clicking already-open BV1a00000002 focuses slot 2 without spawning
      expect(await manager.openVideo(_payload('BV1a00000002')), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(spawnedArgs.length, 3);
      expect(received[2]!.any((m) => m.type == 'focus'), isTrue);

      // Opening 4th distinct video FIFO-reuses slot 1 (oldest)
      pauseOthers = false;
      final pauseCountBefore = received[2]!.where((m) => m.type == 'pause').length;
      expect(await manager.openVideo(_payload('BV1a00000004')), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(spawnedArgs.length, 3);
      expect(
        received[1]!.where((m) => m.type == 'open').last.data['item']['bvid'],
        'BV1a00000004',
      );
      // pauseOtherWindowsOnOpen == false -> no new pause sent
      expect(
        received[2]!.where((m) => m.type == 'pause').length,
        pauseCountBefore,
      );

      // Child progress forwarding
      clients[1]!.sendProgress('BV1a00000004', 20, 95);
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(progressEvents, contains(('BV1a00000004', 20, 95)));

      // Child closed frees slot 1
      clients[1]!.sendClosed();
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(manager.activeSlots, <int>[2, 3]);
    });

    testWidgets('SettingsPage renders 0..5 segmented bar & pause-others switch',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage24FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      final bus = OmniEventBus();
      final ctx = OmniModuleContext(
        eventBus: bus,
        playerController: NoopPlayerController(),
        apiService: api,
        storage: storage,
      );
      final registry = ModuleRegistry(moduleContext: ctx);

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
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('setting_player_window_limit')), findsOneWidget);
      expect(find.byKey(const Key('setting_pause_other_windows')), findsOneWidget);

      await tester.tap(find.text('3').first);
      await tester.pumpAndSettle();
      expect(app.playerWindowLimit, 3);

      await tester.tap(find.byKey(const Key('setting_pause_other_windows')));
      await tester.pumpAndSettle();
      expect(app.pauseOtherWindowsOnOpen, isFalse);
    });

    testWidgets(
        'DesktopShell keeps main window on feed when playerWindowLimit > 0 and opens in-window when 0',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage24FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      await app.setPlayerWindowLimit(2);

      final bus = OmniEventBus();
      final ctx = OmniModuleContext(
        eventBus: bus,
        playerController: NoopPlayerController(),
        apiService: api,
        storage: storage,
      );
      final registry = ModuleRegistry(moduleContext: ctx);

      final spawned = <List<String>>[];
      final slotMgr = PlayerWindowSlotManager(
        getWindowLimit: () => app.playerWindowLimit,
        getPauseOtherWindows: () => app.pauseOtherWindowsOnOpen,
        bindIpcServer: false,
        spawner: (args) async {
          spawned.add(args);
          return null;
        },
      );

      await tester.pumpWidget(
        OmnibiliApp(
          appController: app,
          apiService: api,
          eventBus: bus,
          moduleContext: ctx,
          registry: registry,
          enableNativeFullscreen: false,
          playerControllerFactory: (_) => NoopPlayerController(),
          playerWindowManager: slotMgr,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('多窗口测试视频1'));
      await tester.pumpAndSettle();
      expect(spawned.length, 1);
      expect(find.byType(PlayerPage), findsNothing);
      expect(find.text('多窗口测试视频1'), findsOneWidget);

      // Now switch to 0 (single-window mode) -> opens PlayerPage in main window
      await app.setPlayerWindowLimit(0);
      await tester.tap(find.text('多窗口测试视频1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(PlayerPage), findsOneWidget);
      await tester.runAsync(slotMgr.closeAll);
    });
  });
}
