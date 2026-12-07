import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/models/video_interaction.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_audio_hub_controller.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/audio_listen_page.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/shell/desktop_shell.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/omni_card_action_scope.dart';
import 'package:omnibili/ui/widgets/omni_video_card.dart';

class _Phase5FakeApi implements BiliApiService, BiliPlayerPlusApi {
  @override
  bool isLoggedIn = true;

  int openQualityCalls = 0;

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
        bvid: 'BV1audio01',
        aid: 201,
        cid: 2001,
        title: '【精选歌回】星辰大海现场',
        coverUrl: '',
        authorName: '星海音乐台',
        authorMid: 88,
        durationSeconds: 240,
      ),
      OmniVideoItem(
        bvid: 'BV1audio02',
        aid: 202,
        cid: 2002,
        title: '深夜钢琴纯音乐',
        coverUrl: '',
        authorName: '钢琴菌',
        authorMid: 89,
        durationSeconds: 180,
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
        bvid: 'BV1wl01',
        aid: 301,
        cid: 3001,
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
      OmniFavFolder(id: 777, title: '听歌收藏夹', mediaCount: 2),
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
        aid: 401,
        cid: 4001,
        title: '收藏夹金曲',
        coverUrl: '',
        authorName: '歌姬',
        durationSeconds: 210,
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    if (bvid == 'BV1multiP') {
      return const ApiSuccess<OmniVideoDetail>(
        OmniVideoDetail(
          bvid: 'BV1multiP',
          aid: 500,
          cid: 5001,
          title: '多P歌回合集',
          description: '',
          coverUrl: '',
          authorName: '歌回UP',
          authorMid: 50,
          authorFace: '',
          viewCount: 5000,
          danmakuCount: 100,
          likeCount: 200,
          coinCount: 50,
          favoriteCount: 80,
          pages: <OmniVideoPage>[
            OmniVideoPage(
              cid: 5001,
              page: 1,
              partTitle: 'P1 第一首',
              durationSeconds: 150,
            ),
            OmniVideoPage(
              cid: 5002,
              page: 2,
              partTitle: 'P2 第二首',
              durationSeconds: 180,
            ),
          ],
        ),
      );
    }

    return ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: bvid,
        aid: 201,
        cid: 2001,
        title: bvid == 'BV1audio02' ? '深夜钢琴纯音乐' : '【精选歌回】星辰大海现场',
        description: '',
        coverUrl: '',
        authorName: bvid == 'BV1audio02' ? '钢琴菌' : '星海音乐台',
        authorMid: 88,
        authorFace: '',
        viewCount: 1000,
        danmakuCount: 20,
        likeCount: 50,
        coinCount: 10,
        favoriteCount: 5,
        pages: const <OmniVideoPage>[
          OmniVideoPage(
            cid: 2001,
            page: 1,
            partTitle: 'P1',
            durationSeconds: 240,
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
    openQualityCalls++;
    return const ApiSuccess<OmniPlayUrlData>(
      OmniPlayUrlData(
        quality: 80,
        acceptQuality: <int>[80],
        acceptDescription: <String>['1080P 高清'],
        videoStreams: <DashMediaStream>[
          DashMediaStream(
            id: 80,
            baseUrl: 'https://example.com/v.m4s',
            backupUrls: <String>[],
            bandwidth: 2000000,
            codecs: 'hev1',
          ),
        ],
        audioStreams: <DashMediaStream>[
          DashMediaStream(
            id: 30251,
            baseUrl: 'https://example.com/hires.flac',
            backupUrls: <String>[],
            bandwidth: 1400000,
            codecs: 'fLaC',
          ),
          DashMediaStream(
            id: 30280,
            baseUrl: 'https://example.com/192k.m4s',
            backupUrls: <String>[],
            bandwidth: 192000,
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
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitleCues(String url) async =>
      const ApiSuccess<List<SubtitleCue>>(<SubtitleCue>[
        SubtitleCue(fromSeconds: 0, toSeconds: 5, content: '第一句歌词：星辰大海'),
        SubtitleCue(fromSeconds: 6, toSeconds: 12, content: '第二句歌词：微光同行'),
      ]);

  @override
  Future<ApiResult<OmniHighEnergyData?>> fetchHighEnergyCurve(int cid) async =>
      const ApiSuccess<OmniHighEnergyData?>(null);

  @override
  Future<ApiResult<OmniVideoShotData?>> fetchVideoShot({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess<OmniVideoShotData?>(null);

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess<OmniVideoRelation>(OmniVideoRelation());

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[]);

  @override
  Future<ApiResult<List<OmniVideoTag>>> fetchVideoTags({
    required String bvid,
    int aid = 0,
  }) async =>
      const ApiSuccess<List<OmniVideoTag>>(<OmniVideoTag>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess<OmniAuthorCard>(
        OmniAuthorCard(mid: 88, name: '星海音乐台', faceUrl: ''),
      );

  Future<ApiResult<int>> fetchUnreadSummary() async =>
      const ApiSuccess<int>(0);

  Future<ApiResult<List<String>>> fetchHotSearchWords() async =>
      const ApiSuccess<List<String>>(<String>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 26 Phase 5 - 听视频沉浸音频模式', () {
    test(
      'OmniPlayUrlData parses dash.flac & dash.dolby and AppController persists preferredAudioQuality',
      () async {
        final playData = OmniPlayUrlData.fromJson(<String, dynamic>{
          'quality': 80,
          'dash': <String, dynamic>{
            'audio': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 30280,
                'baseUrl': 'https://a/192k.m4s',
                'bandwidth': 192000,
                'codecs': 'mp4a.40.2',
              },
              <String, dynamic>{
                'id': 30216,
                'baseUrl': 'https://a/64k.m4s',
                'bandwidth': 64000,
                'codecs': 'mp4a.40.2',
              },
            ],
            'flac': <String, dynamic>{
              'audio': <String, dynamic>{
                'id': 30251,
                'baseUrl': 'https://a/hires.flac',
                'bandwidth': 1400000,
                'codecs': 'fLaC',
              },
            },
            'dolby': <String, dynamic>{
              'audio': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 30250,
                  'baseUrl': 'https://a/dolby.m4s',
                  'bandwidth': 768000,
                  'codecs': 'ec-3',
                },
              ],
            },
          },
        });

        expect(playData.audioStreams.length, 4);
        expect(
          playData.pickAudioStream(preferred: OmniAudioQuality.hires)?.id,
          30251,
        );
        expect(
          playData.pickAudioStream(preferred: OmniAudioQuality.dolby)?.id,
          30250,
        );
        expect(
          playData.pickAudioStream(preferred: OmniAudioQuality.high192k)?.id,
          30280,
        );

        final storage = MemoryKeyValueStorage();
        final api = _Phase5FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init();
        expect(app.preferredAudioQuality, OmniAudioQuality.hires);

        await app.setPreferredAudioQuality(OmniAudioQuality.high192k);
        final reloaded = AppController(storage: storage, apiService: api);
        await reloaded.init(skipNetworkAuthRefresh: true);
        expect(reloaded.preferredAudioQuality, OmniAudioQuality.high192k);
      },
    );

    test(
      'OmniAudioHubController splits multi-P pages, switches quality preserving position, and binary-searches subtitles',
      () async {
        final storage = MemoryKeyValueStorage();
        final api = _Phase5FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init();
        final bus = OmniEventBus();
        final player = NoopPlayerController();

        final hub = OmniAudioHubController(
          apiService: api,
          appController: app,
          eventBus: bus,
          playerControllerFactory: (_) => player,
          enableSmtc: false,
        );

        await hub.playVideoItem(
          const OmniVideoItem(
            bvid: 'BV1multiP',
            aid: 500,
            cid: 5002,
            title: '多P歌回合集',
            coverUrl: '',
            authorName: '歌回UP',
          ),
        );

        expect(hub.queue.length, 2);
        expect(hub.currentIndex, 1);
        expect(hub.currentTrack?.fromMultiP, isTrue);
        expect(hub.currentTrack?.partTitle, 'P2 第二首');
        expect(hub.activeQualityLabel, OmniAudioQuality.hires.label);
        await Future<void>.delayed(Duration.zero);
        expect(hub.subtitleCues.length, 2);
        expect(hub.findActiveSubtitleIndex(const Duration(seconds: 2)), 0);
        expect(hub.findActiveSubtitleIndex(const Duration(seconds: 8)), 1);

        await hub.seekTo(const Duration(seconds: 45));
        await hub.switchQuality(OmniAudioQuality.high192k);
        expect(hub.activeQualityLabel, OmniAudioQuality.high192k.label);
        expect(hub.currentPosition, const Duration(seconds: 45));

        expect(hub.speed, 1.0);
        await hub.cycleSpeed();
        expect(hub.speed, 1.25);

        hub.enqueueVideoItem(
          const OmniVideoItem(
            bvid: 'BV1queued01',
            aid: 999,
            cid: 9991,
            title: '队列追加曲目',
            coverUrl: '',
            authorName: 'UP',
          ),
        );
        expect(hub.queue.length, 3);

        hub.dispose();
        bus.dispose();
      },
    );

    testWidgets(
      'AudioListenPage renders empty state, loads recommend playlist, shows lyrics/queue/playlist tabs without overflow on 1280x800 and 640x420',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Phase5FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init();
        final bus = OmniEventBus();
        final hub = OmniAudioHubController(
          apiService: api,
          appController: app,
          eventBus: bus,
          playerControllerFactory: (_) => NoopPlayerController(),
          enableSmtc: false,
        );
        addTearDown(() {
          hub.dispose();
          bus.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: AudioListenPage(
                audioHub: hub,
                apiService: api,
                appController: app,
                onSwitchToVideo: (_) {},
                onLoginRequested: () {},
              ),
            ),
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const Key('audio_quick_start_recommend')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('audio_quick_start_recommend')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byKey(const Key('audio_playback_dock')), findsOneWidget);
        expect(
          find.byKey(const Key('audio_switch_to_video_btn')),
          findsOneWidget,
        );
        expect(find.text('第一句歌词：星辰大海'), findsOneWidget);

        await tester.tap(find.byKey(const Key('audio_speed_btn')));
        await tester.pump();
        expect(find.text('1.25x'), findsOneWidget);

        await tester.tap(find.byKey(const Key('audio_vinyl_toggle_btn')));
        await tester.pump();
        expect(hub.isVinylMode, isTrue);
        expect(find.text('切回封面'), findsOneWidget);

        await tester.tap(find.text('待播队列'));
        await tester.pump();
        expect(find.text('深夜钢琴纯音乐'), findsOneWidget);

        await tester.tap(find.text('B站歌单'));
        await tester.pump();
        expect(find.text('听歌收藏夹'), findsOneWidget);

        // Compact 640x420 viewport overflow check
        tester.view.physicalSize = const Size(640, 420);
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'DesktopShell integrates Listen Mode rail, bottom-right OmniAudioMiniBar, and PlayerPage handoff',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Phase5FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init();
        final bus = OmniEventBus();
        final player = NoopPlayerController();
        final ctx = OmniModuleContext(
          apiService: api,
          eventBus: bus,
          playerController: player,
          storage: storage,
        );
        final reg = ModuleRegistry(moduleContext: ctx);
        addTearDown(bus.dispose);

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

        // Enter Listen Mode from left rail
        await tester.tap(find.text('听视频'));
        await tester.pump();
        await tester.tap(find.byKey(const Key('audio_quick_start_recommend')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        // Switch away to 关注 -> bottom-right OmniAudioMiniBar appears
        await tester.tap(find.text('关注'));
        await tester.pump();
        expect(find.byKey(const Key('audio_mini_bar')), findsOneWidget);

        // Expand back to Listen Mode
        await tester.tap(find.byKey(const Key('audio_mini_expand')));
        await tester.pump();
        expect(find.byKey(const Key('audio_listen_topbar')), findsOneWidget);
        expect(find.byKey(const Key('audio_mini_bar')), findsNothing);

        // Switch to Video PlayerPage
        await tester.tap(find.byKey(const Key('audio_switch_to_video_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(PlayerPage), findsOneWidget);
      },
    );

    testWidgets(
      'SettingsPage includes listen and swipe in sidebar ordering and exposes default audio quality selector',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Phase5FakeApi();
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
        addTearDown(bus.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: SettingsPage(
                appController: app,
                registry: reg,
                onLoginRequested: () {},
              ),
            ),
          ),
        );
        await tester.pump();

        final audioQualityBtn = find.byKey(
          const Key('setting_default_audio_quality'),
        );
        await tester.scrollUntilVisible(
          audioQualityBtn,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(audioQualityBtn, findsOneWidget);

        final listenRow = find.byKey(const ValueKey<String>('sidebar_order_listen'));
        await tester.scrollUntilVisible(
          listenRow,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(listenRow, findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('sidebar_order_swipe')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'OmniVideoCard exposes listen_audio and enqueue_audio quick menu actions via OmniCardActionScope',
      (tester) async {
        OmniVideoItem? listened;
        OmniVideoItem? enqueued;
        const item = OmniVideoItem(
          bvid: 'BV1cardAudio',
          aid: 11,
          cid: 22,
          title: '卡片音频快捷测试',
          coverUrl: '',
          authorName: 'UP',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: OmniCardActionScope(
                onListenAudio: (v) => listened = v,
                onEnqueueAudio: (v) => enqueued = v,
                child: SizedBox(
                  width: 300,
                  height: 300,
                  child: OmniVideoCard(item: item, onTap: (_) {}),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('card_more_BV1cardAudio')));
        await tester.pumpAndSettle();
        expect(find.text('纯音频播放'), findsOneWidget);
        expect(find.text('加入听视频队列'), findsOneWidget);

        await tester.tap(find.text('加入听视频队列'));
        await tester.pumpAndSettle();
        expect(enqueued?.bvid, 'BV1cardAudio');

        await tester.tap(find.byKey(const Key('card_more_BV1cardAudio')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('纯音频播放'));
        await tester.pumpAndSettle();
        expect(listened?.bvid, 'BV1cardAudio');
      },
    );
  });
}
