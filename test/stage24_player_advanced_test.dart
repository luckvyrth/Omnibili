import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/desktop/smtc_bridge.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/models/video_interaction.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/danmaku_parser.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/danmaku_pipeline.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/player/playlist_scheduler.dart';
import 'package:omnibili/core/player/shutdown_timer_service.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/widgets/player/omni_pbp_progress_bar.dart';

class _Stage24RecordingPlayer extends NoopPlayerController {
  final List<({String videoUrl, String? audioUrl, String qualityLabel})>
      openedStreams =
      <({String videoUrl, String? audioUrl, String qualityLabel})>[];
  final List<Duration> seeks = <Duration>[];

  @override
  Future<void> openStream({
    required String videoUrl,
    String? audioUrl,
    required String bvid,
    required int cid,
    required String title,
    required Duration duration,
    String qualityLabel = '',
  }) async {
    openedStreams.add(
      (videoUrl: videoUrl, audioUrl: audioUrl, qualityLabel: qualityLabel),
    );
    await super.openStream(
      videoUrl: videoUrl,
      audioUrl: audioUrl,
      bvid: bvid,
      cid: cid,
      title: title,
      duration: duration,
      qualityLabel: qualityLabel,
    );
  }

  @override
  Future<void> seekTo(Duration position) async {
    seeks.add(position);
    await super.seekTo(position);
  }

  Future<void> emitCompleted() async {
    await seekTo(currentState.duration);
    await pause();
    // Trigger completed stream update via openStream/seek or internal helper?
    // NoopPlayerController sets isCompleted when position >= duration only if
    // implemented; let's verify or expose via test.
  }
}

class _Stage24FakeApi implements BiliApiService, BiliPlayerPlusApi {
  final List<({int cid, int dmid, int op})> likedDanmakus =
      <({int cid, int dmid, int op})>[];

  @override
  bool get isLoggedIn => true;

  @override
  Future<void> initialize() async {}

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async =>
      const ApiSuccess(
        OmniUserProfile(
          mid: 1001,
          uname: 'Stage24User',
          faceUrl: '',
          level: 6,
          isLogin: true,
        ),
      );

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async =>
      ApiSuccess(
        OmniVideoDetail(
          bvid: bvid,
          aid: 9001,
          cid: 9101,
          title: 'Stage 24 测试视频',
          description: '支持章节跳转、TAG 搜索、听视频与弹幕交互',
          coverUrl: '',
          authorName: '测试UP',
          authorMid: 888,
          authorFace: '',
          viewCount: 12345,
          danmakuCount: 456,
          likeCount: 789,
          coinCount: 120,
          favoriteCount: 340,
          pages: const <OmniVideoPage>[
            OmniVideoPage(
              cid: 9101,
              page: 1,
              partTitle: '第一部分',
              durationSeconds: 300,
            ),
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
          acceptQuality: <int>[80],
          acceptDescription: <String>['1080P 高清'],
          videoStreams: <DashMediaStream>[
            DashMediaStream(
              id: 80,
              baseUrl: 'https://video.example.com/v.m4s',
              backupUrls: <String>[],
              bandwidth: 4000000,
              codecs: 'hev1',
            ),
          ],
          audioStreams: <DashMediaStream>[
            DashMediaStream(
              id: 30280,
              baseUrl: 'https://audio.example.com/a.m4s',
              backupUrls: <String>[],
              bandwidth: 192000,
              codecs: 'mp4a',
            ),
          ],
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
      const ApiSuccess(<DanmakuItem>[
        DanmakuItem(
          text: '前方高能',
          timeSeconds: 10.0,
          color: 0xFFFFFF,
          mode: 1,
          midHash: 'u1',
          dmid: 10001,
        ),
        DanmakuItem(
          text: '前方高能',
          timeSeconds: 11.2,
          color: 0xFFFFFF,
          mode: 1,
          midHash: 'u2',
          dmid: 10002,
        ),
        DanmakuItem(
          text: '好听哭了',
          timeSeconds: 45.0,
          color: 0xFF6699,
          mode: 5,
          midHash: 'u3',
          dmid: 10003,
        ),
      ]);

  @override
  Future<ApiResult<OmniPlayerInfoData>> fetchPlayerInfo({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess(
        OmniPlayerInfoData(
          chapters: <OmniVideoChapter>[
            OmniVideoChapter(fromSeconds: 0, toSeconds: 60, title: '开场引入'),
            OmniVideoChapter(fromSeconds: 60, toSeconds: 180, title: '核心演示'),
            OmniVideoChapter(fromSeconds: 180, toSeconds: 300, title: '总结'),
          ],
        ),
      );

  @override
  Future<ApiResult<List<OmniVideoTag>>> fetchVideoTags({
    required String bvid,
    int aid = 0,
  }) async =>
      const ApiSuccess(<OmniVideoTag>[
        OmniVideoTag(tagId: 1, tagName: 'Flutter'),
        OmniVideoTag(tagId: 2, tagName: '桌面端'),
      ]);

  @override
  Future<ApiResult<bool>> likeDanmaku({
    required int cid,
    required int dmid,
    int op = 1,
  }) async {
    likedDanmakus.add((cid: cid, dmid: dmid, op: op));
    return const ApiSuccess(true);
  }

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
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitleCues(String url) async =>
      const ApiSuccess(<SubtitleCue>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async =>
      const ApiSuccess(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess(
        OmniAuthorCard(mid: 888, name: '测试UP', faceUrl: '', fans: 12000),
      );

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess(OmniVideoRelation());

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async =>
      const ApiSuccess(
        OmniCommentPage(
          items: <OmniCommentItem>[],
          totalCount: 0,
          hasMore: false,
        ),
      );

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess(<OmniEmotePackage>[]);

  @override
  Future<void> reportPlaybackHeartbeat({
    required String bvid,
    required int cid,
    required int playedTimeSeconds,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Stage 24 Player Advanced Features', () {
    test('REQ-24-01: parses view_points chapters, TAGs, and XML dmid', () {
      final info = OmniPlayerInfoData.fromJson(<String, dynamic>{
        'view_points': <Map<String, dynamic>>[
          {'from': 120, 'to': 240, 'content': '第二章'},
          {'from': 0, 'to': 120, 'content': '第一章'},
        ],
      });
      expect(info.chapters.length, 2);
      expect(info.chapters.first.title, '第一章');
      expect(info.chapters.last.fromSeconds, 120);

      final tag = OmniVideoTag.fromJson(
        const <String, dynamic>{'tag_id': 42, 'tag_name': '科技评测'},
      );
      expect(tag.tagId, 42);
      expect(tag.tagName, '科技评测');

      final items = DanmakuParser.parseXml(
        '<i><d p="12.5,1,25,16777215,1700000000,0,abc123,987654321">测试弹幕</d></i>',
      );
      expect(items.single.dmid, 987654321);
    });

    test('REQ-24-02: AppController persists OmniPlayMode & PlaylistScheduler resolves all 5 modes', () async {
      final storage = MemoryKeyValueStorage();
      final api = _Stage24FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      expect(app.playMode, OmniPlayMode.sequential);

      await app.setPlayMode(OmniPlayMode.shuffle);
      final app2 = AppController(storage: storage, apiService: api);
      await app2.init();
      expect(app2.playMode, OmniPlayMode.shuffle);

      const queue = <OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1',
          aid: 1,
          cid: 11,
          title: '1',
          coverUrl: '',
          authorName: 'A',
          durationSeconds: 60,
        ),
        OmniVideoItem(
          bvid: 'BV2',
          aid: 2,
          cid: 22,
          title: '2',
          coverUrl: '',
          authorName: 'A',
          durationSeconds: 60,
        ),
        OmniVideoItem(
          bvid: 'BV3',
          aid: 3,
          cid: 33,
          title: '3',
          coverUrl: '',
          authorName: 'A',
          durationSeconds: 60,
        ),
      ];

      expect(
        PlaylistScheduler.resolveNext(
          mode: OmniPlayMode.singleLoop,
          queue: queue,
          currentBvid: 'BV2',
          currentCid: 22,
        )?.replayCurrent,
        isTrue,
      );
      expect(
        PlaylistScheduler.resolveNext(
          mode: OmniPlayMode.sequential,
          queue: queue,
          currentBvid: 'BV3',
          currentCid: 33,
        ),
        isNull,
      );
      expect(
        PlaylistScheduler.resolveNext(
          mode: OmniPlayMode.listLoop,
          queue: queue,
          currentBvid: 'BV3',
          currentCid: 33,
        )?.targetVideo?.bvid,
        'BV1',
      );
      expect(
        PlaylistScheduler.resolveNext(
          mode: OmniPlayMode.reverse,
          queue: queue,
          currentBvid: 'BV2',
          currentCid: 22,
        )?.targetVideo?.bvid,
        'BV1',
      );
      final shuffleStep = PlaylistScheduler.resolveNext(
        mode: OmniPlayMode.shuffle,
        queue: queue,
        currentBvid: 'BV2',
        currentCid: 22,
        random: Random(7),
      );
      expect(shuffleStep?.targetVideo?.bvid, isNot('BV2'));
    });

    test('REQ-24-03: ShutdownTimerService handles endOfEpisode and timed countdown', () async {
      final triggered = <OmniSleepTimerAction>[];
      final timerSvc = ShutdownTimerService(onTriggered: triggered.add);

      timerSvc.start(
        OmniSleepTimerPreset.endOfEpisode,
        action: OmniSleepTimerAction.pausePlayback,
      );
      expect(timerSvc.isActive, isTrue);
      expect(timerSvc.notifyEpisodeCompleted(), isTrue);
      expect(triggered, <OmniSleepTimerAction>[OmniSleepTimerAction.pausePlayback]);
      expect(timerSvc.isActive, isFalse);

      timerSvc.start(
        OmniSleepTimerPreset.minutes15,
        action: OmniSleepTimerAction.exitApp,
        overrideDuration: const Duration(seconds: 2),
      );
      expect(timerSvc.isActive, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2200));
      expect(triggered.last, OmniSleepTimerAction.exitApp);
      expect(timerSvc.isActive, isFalse);
      timerSvc.dispose();
    });

    test('REQ-24-04: OmniSmtcBridge invokes platform channel and handles incoming media keys', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('omnibili/smtc'),
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('omnibili/smtc'),
          null,
        );
      });

      var played = false;
      var nexted = false;
      final bridge = OmniSmtcBridge(
        enabled: true,
        onPlay: () => played = true,
        onNext: () => nexted = true,
      );
      await bridge.updateMetadata(
        title: 'Test Video',
        artist: 'Test UP',
        canNext: true,
      );
      await bridge.updatePlaybackStatus(isPlaying: true);
      await bridge.clear();

      expect(calls.map((c) => c.method), <String>[
        'updateMetadata',
        'updatePlaybackStatus',
        'clear',
      ]);

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        'omnibili/smtc',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('onAction', 'play'),
        ),
        (_) {},
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        'omnibili/smtc',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('onAction', 'next'),
        ),
        (_) {},
      );
      expect(played, isTrue);
      expect(nexted, isTrue);
      bridge.dispose();
    });

    test('REQ-24-05: DanmakuDuplicateMergerFilter collapses spam into ×N', () {
      final filter = DanmakuDuplicateMergerFilter(windowSeconds: 5.0);
      final merged = filter.apply(const <DanmakuItem>[
        DanmakuItem(
          text: '哈哈哈',
          timeSeconds: 1.0,
          color: 0xFFFFFF,
          mode: 1,
          midHash: 'a',
        ),
        DanmakuItem(
          text: '  哈哈哈  ',
          timeSeconds: 3.5,
          color: 0xFFFFFF,
          mode: 1,
          midHash: 'b',
        ),
        DanmakuItem(
          text: '哈哈哈',
          timeSeconds: 10.0,
          color: 0xFFFFFF,
          mode: 1,
          midHash: 'c',
        ),
      ]);
      expect(merged.length, 2);
      expect(merged.first.repeatCount, 2);
      expect(merged.first.displayText, '哈哈哈 ×2');
      expect(merged.last.repeatCount, 1);
    });

    testWidgets('REQ-24-01/03/05: OmniPbpProgressBar shows chapter title on hover & PlayerPage integrates all Stage 24 UI', (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage24FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      final player = _Stage24RecordingPlayer();
      final ctx = OmniModuleContext(
        eventBus: OmniEventBus(),
        playerController: player,
        apiService: api,
        storage: storage,
      );
      final registry = ModuleRegistry(moduleContext: ctx);
      String? searchedTag;

      // Test OmniPbpProgressBar hover chapter tooltip first
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: OmniPbpProgressBar(
                  position: const Duration(seconds: 20),
                  duration: const Duration(seconds: 300),
                  chapters: const <OmniVideoChapter>[
                    OmniVideoChapter(fromSeconds: 0, toSeconds: 100, title: '序章'),
                    OmniVideoChapter(fromSeconds: 100, toSeconds: 300, title: '正片'),
                  ],
                  onSeek: (_) {},
                  onInteract: () {},
                ),
              ),
            ),
          ),
        ),
      );
      final sliderBox = tester.getRect(find.byType(Slider));
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: sliderBox.center);
      await tester.pump();
      await gesture.moveTo(Offset(sliderBox.left + sliderBox.width * 0.6, sliderBox.center.dy));
      await tester.pump();
      expect(find.byKey(const Key('player_scrub_chapter_title')), findsOneWidget);
      expect(find.text('正片'), findsOneWidget);
      await gesture.removePointer();

      // Now mount full PlayerPage
      await tester.pumpWidget(
        MaterialApp(
          home: PlayerPage(
            initialItem: const OmniVideoItem(
              bvid: 'BV1stage24001',
              aid: 9001,
              cid: 9101,
              title: 'Stage 24 测试视频',
              coverUrl: '',
              authorName: '测试UP',
              durationSeconds: 300,
            ),
            apiService: api,
            playerController: player,
            moduleContext: ctx,
            registry: registry,
            appController: app,
            enableNativeFullscreen: false,
            onSearchTag: (tag) => searchedTag = tag,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // REQ-24-01: TAGs & Chapters
      expect(find.byKey(const Key('player_tag_list')), findsOneWidget);
      expect(find.byKey(const Key('player_chapters_strip')), findsOneWidget);
      await tester.tap(find.byKey(const Key('player_tag_Flutter')));
      await tester.pump();
      expect(searchedTag, 'Flutter');

      await tester.tap(find.byKey(const Key('player_chapter_60')));
      await tester.pump();
      expect(player.seeks.last, const Duration(seconds: 60));

      // REQ-24-03: Audio-Only Mode
      await tester.tap(find.byKey(const Key('player_audio_only_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('player_audio_only_stage')), findsOneWidget);
      expect(player.openedStreams.last.qualityLabel, '纯音频');
      expect(player.openedStreams.last.audioUrl, isNull);
      await tester.tap(find.byKey(const Key('player_exit_audio_only_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('player_audio_only_stage')), findsNothing);

      // REQ-24-05: Danmaku List & Search tab
      await tester.tap(find.byKey(const Key('player_tab_danmaku')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('danmaku_list_search_field')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('danmaku_list_search_field')),
        '好听',
      );
      await tester.pump();
      expect(find.text('好听哭了'), findsOneWidget);
      await tester.tap(find.byKey(const Key('danmaku_list_row_0')));
      await tester.pump();
      expect(player.seeks.last, const Duration(seconds: 45));
    });
  });
}
