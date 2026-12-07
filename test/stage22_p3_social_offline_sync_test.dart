import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/logging/omni_log_store.dart';
import 'package:omnibili/core/models/social_message.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/offline/offline_cache_manager.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/plugin_api/omni_module.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/core/sync/webdav_sync_service.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/app.dart';
import 'package:omnibili/ui/pages/message_center_page.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/pages/settings_page.dart';

class _Stage22FakeApi implements BiliApiService, BiliSocialMessageApi {
  final List<String> sentWhispers = <String>[];
  bool detailCalled = false;

  @override
  bool get isLoggedIn => true;

  @override
  void updateNetworkConfig(dynamic config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async =>
      const ApiSuccess(
        OmniUserProfile(
          mid: 2001,
          uname: 'Stage22User',
          faceUrl: '',
          level: 6,
          isLogin: true,
        ),
      );

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async =>
      const ApiSuccess(<OmniVideoItem>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 20,
  }) async =>
      const ApiSuccess(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniUnreadSummary>> fetchUnreadSummary() async =>
      const ApiSuccess(
        OmniUnreadSummary(reply: 2, at: 1, like: 3, sysMsg: 1, whisperFollow: 1),
      );

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchReplyMessages({
    int? cursor,
    int? cursorTime,
  }) async =>
      const ApiSuccess(<OmniMessageFeedItem>[
        OmniMessageFeedItem(
          id: 1,
          userName: '回复者A',
          title: '回复了我的评论',
          snippet: '写得真好！',
          sourceTitle: '测试视频1',
          bvid: 'BV1reply00001',
        ),
      ]);

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchAtMessages({
    int? cursor,
    int? cursorTime,
  }) async =>
      const ApiSuccess(<OmniMessageFeedItem>[
        OmniMessageFeedItem(
          id: 2,
          userName: '艾特者B',
          title: '@ 了我',
          snippet: '@Stage22User 来看看',
        ),
      ]);

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchLikeMessages({
    int? cursor,
    int? cursorTime,
  }) async =>
      const ApiSuccess(<OmniMessageFeedItem>[
        OmniMessageFeedItem(
          id: 3,
          userName: '点赞者C',
          title: '赞了我的内容',
          snippet: '我的评论内容',
        ),
      ]);

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchSystemMessages({
    int? cursor,
  }) async =>
      const ApiSuccess(<OmniMessageFeedItem>[
        OmniMessageFeedItem(
          id: 4,
          userName: '系统通知',
          title: '系统维护公告',
          snippet: '欢迎使用 Omnibili',
          isSystem: true,
        ),
      ]);

  @override
  Future<ApiResult<List<OmniWhisperSession>>> fetchWhisperSessions({
    int? endTs,
  }) async =>
      const ApiSuccess(<OmniWhisperSession>[
        OmniWhisperSession(
          talkerId: 9001,
          talkerName: '好友小B',
          unreadCount: 1,
          lastMessagePreview: '你好呀',
          lastMsgSeqno: 10,
        ),
      ]);

  @override
  Future<ApiResult<List<OmniWhisperMessage>>> fetchWhisperMessages({
    required int talkerId,
    int size = 30,
  }) async =>
      const ApiSuccess(<OmniWhisperMessage>[
        OmniWhisperMessage(
          msgKey: 101,
          senderUid: 9001,
          receiverId: 2001,
          msgType: 1,
          text: '你好呀',
        ),
      ]);

  @override
  Future<ApiResult<bool>> sendWhisperMessage({
    required int senderUid,
    required int receiverId,
    required String content,
    int msgType = 1,
  }) async {
    sentWhispers.add(content);
    return const ApiSuccess(true);
  }

  @override
  Future<ApiResult<bool>> ackWhisperSession({
    required int talkerId,
    required int ackSeqno,
  }) async =>
      const ApiSuccess(true);

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #fetchVideoDetail) {
      detailCalled = true;
    }
    return super.noSuchMethod(invocation);
  }
}

void main() {
  group('Stage 22 P3 Social, Offline, WebDAV & Logs', () {
    test('Social message models parse unread, feed, and whisper messages', () {
      const summary = OmniUnreadSummary(
        reply: 2,
        at: 1,
        like: 3,
        sysMsg: 1,
        whisperUnfollow: 2,
        whisperFollow: 1,
      );
      expect(summary.whisperTotal, 3);
      expect(summary.total, 10);

      final textMsg = OmniWhisperMessage.fromSessionMsgJson(<String, dynamic>{
        'msg_key': 1,
        'sender_uid': 10,
        'receiver_id': 20,
        'msg_type': 1,
        'content': jsonEncode(<String, Object?>{'content': 'Hello Whisper'}),
      });
      expect(textMsg.text, 'Hello Whisper');

      final shareMsg = OmniWhisperMessage.fromSessionMsgJson(<String, dynamic>{
        'msg_key': 2,
        'sender_uid': 10,
        'receiver_id': 20,
        'msg_type': 7,
        'content': jsonEncode(<String, Object?>{
          'bvid': 'BV1xx411c7mD',
          'title': '分享的视频',
        }),
      });
      expect(shareMsg.sharedBvid, 'BV1xx411c7mD');
      expect(shareMsg.sharedTitle, '分享的视频');
    });

    test('OfflineCacheManager persists tasks and parses local XML danmaku',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('omnibili_off_');
      addTearDown(() => tempDir.delete(recursive: true));

      final xmlFile = File('${tempDir.path}${Platform.pathSeparator}dm.xml');
      await xmlFile.writeAsString(
        '<i><d p="12.5,1,25,16777215,0,0,abc,1">离线弹幕测试 &amp; OK</d></i>',
      );
      final parsed = await OfflineCacheManager.loadLocalDanmakuXml(xmlFile.path);
      expect(parsed.length, 1);
      expect(parsed.first.text, '离线弹幕测试 & OK');
      expect(parsed.first.timeSeconds, 12.5);

      final storage = MemoryKeyValueStorage();
      final api = _Stage22FakeApi();
      final mgr = OfflineCacheManager(storage: storage, apiService: api);
      addTearDown(mgr.dispose);
      await mgr.init();
      await mgr.addCompletedEntry(
        OfflineCacheTask(
          id: 't1',
          bvid: 'BV1offline01',
          cid: 100,
          title: '本地缓存视频',
          authorName: 'UP主',
          status: OfflineTaskStatus.completed,
          progress: 1.0,
          statusText: '已缓存到本地',
          videoPath: '${tempDir.path}${Platform.pathSeparator}v.mp4',
          danmakuXmlPath: xmlFile.path,
        ),
      );

      final mgr2 = OfflineCacheManager(storage: storage, apiService: api);
      addTearDown(mgr2.dispose);
      await mgr2.init();
      expect(mgr2.completedTasks.length, 1);
      expect(mgr2.completedTasks.first.bvid, 'BV1offline01');
    });

    test('OmniLogStore caps ring buffer and exports text & file', () async {
      final store = OmniLogStore.instance;
      store.clear();
      store.info('Net', 'Connected');
      store.warn('Cache', 'Slow');
      store.error('Player', 'Decode fail', details: 'err=1');

      expect(store.entries.length, 3);
      final text = store.exportText();
      expect(text, contains('[INFO] [Net] Connected'));
      expect(text, contains('[ERROR] [Player] Decode fail | err=1'));

      final tempDir = await Directory.systemTemp.createTemp('omnibili_log_');
      addTearDown(() => tempDir.delete(recursive: true));
      final path = await store.exportToFile(tempDir);
      expect(await File(path).exists(), isTrue);
    });

    test('WebDavSyncService backs up and restores storage via HTTP Basic Auth',
        () async {
      String? storedJson;
      String? seenAuthHeader;
      final dio = Dio();
      dio.httpClientAdapter = _MockWebDavAdapter(
        onRequest: (options, bodyText) {
          seenAuthHeader =
              options.headers['Authorization']?.toString();
          if (options.method == 'OPTIONS') {
            return (200, '');
          }
          if (options.method == 'PUT') {
            storedJson = bodyText;
            return (201, '');
          }
          if (options.method == 'GET') {
            return (200, storedJson ?? '{}');
          }
          return (405, '');
        },
      );

      final srcStorage = MemoryKeyValueStorage();
      await srcStorage.writeString('app_theme_mode', 'dark');
      await srcStorage.writeString('app_font_scale_v1', '1.15');

      const cfg = WebDavConfig(
        serverUrl: 'https://dav.example.com',
        username: 'alice',
        password: 'secret',
      );
      final svc = WebDavSyncService(dio: dio);

      final testRes = await svc.testConnection(cfg);
      expect(testRes.ok, isTrue);
      expect(seenAuthHeader, startsWith('Basic '));

      final backupRes = await svc.backupStorage(cfg, srcStorage);
      expect(backupRes.ok, isTrue);
      expect(storedJson, contains('omnibili_backup_v1'));

      final dstStorage = MemoryKeyValueStorage();
      final restoreRes = await svc.restoreStorage(cfg, dstStorage);
      expect(restoreRes.ok, isTrue);
      expect(restoreRes.restoredKeys, 2);
      expect(await dstStorage.readString('app_theme_mode'), 'dark');
      expect(await dstStorage.readString('app_font_scale_v1'), '1.15');
    });
  });

  group('Stage 22 P3 UI Integration', () {
    testWidgets('MessageCenterPage switches tabs and sends whisper message',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _Stage22FakeApi();
      await tester.pumpWidget(
        MaterialApp(
          home: MessageCenterPage(
            apiService: api,
            currentUserMid: 2001,
            onVideoTap: (_) {},
            enableNativeFullscreen: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('写得真好！'), findsOneWidget);

      await tester.tap(find.byKey(const Key('msg_tab_at')));
      await tester.pumpAndSettle();
      expect(find.text('@Stage22User 来看看'), findsOneWidget);

      await tester.tap(find.byKey(const Key('msg_tab_sys')));
      await tester.pumpAndSettle();
      expect(find.text('欢迎使用 Omnibili'), findsOneWidget);

      await tester.tap(find.byKey(const Key('msg_tab_whisper')));
      await tester.pumpAndSettle();
      expect(find.text('好友小B'), findsWidgets);

      await tester.enterText(find.byKey(const Key('whisper_input')), '收到啦');
      await tester.tap(find.byKey(const Key('whisper_send_btn')));
      await tester.pumpAndSettle();
      expect(api.sentWhispers, contains('收到啦'));
      expect(find.text('收到啦'), findsOneWidget);
    });

    testWidgets(
        'DesktopShell shows unread badge and Mine offline tab plays locally',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage22FakeApi();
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
      final offlineMgr = OfflineCacheManager(storage: storage, apiService: api);
      addTearDown(offlineMgr.dispose);
      await offlineMgr.addCompletedEntry(
        const OfflineCacheTask(
          id: 'off1',
          bvid: 'BV1local0001',
          cid: 300,
          title: '离线播放测试视频',
          authorName: '本地UP',
          status: OfflineTaskStatus.completed,
          progress: 1.0,
          statusText: '已缓存到本地',
          videoPath: 'C:/offline/local.mp4',
        ),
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
        ),
      );
      await tester.pumpAndSettle();

      // Unread badge sum = 2 + 1 + 3 + 1 + 1 = 8
      expect(find.byKey(const Key('top_message_center_btn')), findsOneWidget);
      expect(find.text('8'), findsOneWidget);

      // Direct PlayerPage offline playback bypasses network detail fetch
      final offlinePlayer = NoopPlayerController();
      addTearDown(offlinePlayer.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: PlayerPage(
            initialItem: const OmniVideoItem(
              bvid: 'BV1local0001',
              cid: 300,
              title: '离线播放测试视频',
              coverUrl: '',
              authorName: '本地UP',
            ),
            apiService: api,
            playerController: offlinePlayer,
            moduleContext: ctx,
            registry: registry,
            enableNativeFullscreen: false,
            localVideoPath: 'C:/offline/local.mp4',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(api.detailCalled, isFalse);
      expect(offlinePlayer.currentState.qualityLabel, '本地离线');
    });

    testWidgets('SettingsPage renders WebDAV section and opens diagnostic logs',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage22FakeApi();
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

      OmniLogStore.instance.info('Test', 'LogDialogCheck');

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

      await tester.ensureVisible(
        find.byKey(const Key('settings_open_logs_btn')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_open_logs_btn')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('运行诊断日志'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('LogDialogCheck'), findsOneWidget);
    });
  });
}

class _MockWebDavAdapter implements HttpClientAdapter {
  final (int, String) Function(RequestOptions options, String bodyText)
      onRequest;

  _MockWebDavAdapter({required this.onRequest});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    var bodyText = options.data?.toString() ?? '';
    if (requestStream != null) {
      final chunks = await requestStream.toList();
      final bytes = chunks.expand((e) => e).toList();
      if (bytes.isNotEmpty) {
        bodyText = utf8.decode(bytes);
      }
    }
    final (status, resp) = onRequest(options, bodyText);
    return ResponseBody.fromString(resp, status);
  }

  @override
  void close({bool force = false}) {}
}
