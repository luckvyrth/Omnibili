import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/desktop/player_window_ipc.dart';
import 'package:omnibili/core/models/content_ecosystem.dart';
import 'package:omnibili/core/models/social_message.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/models/video_interaction.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/player/omni_audio_hub_controller.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/plugin_api/omni_module.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/state/feed_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/audio_listen_page.dart';
import 'package:omnibili/ui/pages/dynamic_detail_page.dart';
import 'package:omnibili/ui/pages/message_center_page.dart';
import 'package:omnibili/ui/pages/pgc_detail_page.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/pages/rich_dynamics_page.dart';
import 'package:omnibili/ui/pages/user_space_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/bili_icons.dart';
import 'package:omnibili/ui/widgets/omni_state_view.dart';

class _Stage40FakePlayer extends NoopPlayerController {
  final List<Duration> seekCalls = <Duration>[];
  final StreamController<VideoState> _stateCtrl =
      StreamController<VideoState>.broadcast();
  final StreamController<Duration> _posCtrl =
      StreamController<Duration>.broadcast();
  VideoState _state = VideoState.empty;
  bool _isDisposed = false;

  @override
  VideoState get currentState => _state;

  @override
  Stream<VideoState> get videoStateStream => _stateCtrl.stream;

  @override
  Stream<Duration> get positionStream => _posCtrl.stream;

  void emitState(VideoState next) {
    if (_isDisposed) return;
    _state = next;
    if (!_stateCtrl.isClosed) {
      _stateCtrl.add(next);
    }
    if (!_posCtrl.isClosed) {
      _posCtrl.add(next.position);
    }
  }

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
    emitState(
      _state.copyWith(
        bvid: bvid,
        cid: cid,
        title: title,
        position: Duration.zero,
        duration: duration,
        isPlaying: true,
        isCompleted: false,
        qualityLabel: qualityLabel,
      ),
    );
  }

  @override
  Future<void> play() async {
    emitState(_state.copyWith(isPlaying: true, isCompleted: false));
  }

  @override
  Future<void> pause() async {
    emitState(_state.copyWith(isPlaying: false));
  }

  @override
  Future<void> seekTo(Duration position) async {
    seekCalls.add(position);
    emitState(_state.copyWith(position: position, isCompleted: false));
  }

  @override
  Future<void> setSpeed(double speed) async {
    emitState(_state.copyWith(playbackSpeed: speed.clamp(0.25, 4.0)));
  }

  @override
  Future<void> setVolume(double volume) async {
    final v = volume.clamp(0.0, 1.0);
    emitState(_state.copyWith(volume: v, isMuted: v == 0.0));
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    await _stateCtrl.close();
    await _posCtrl.close();
    await super.dispose();
  }
}

class _Stage40FakeApi
    implements
        BiliApiService,
        BiliContentEcosystemApi,
        BiliSocialMessageApi,
        BiliPlayerPlusApi {
  final List<int> requestedPgcEpIds = <int>[];
  final List<int> requestedSeasonIds = <int>[];
  int replyMsgFetchCount = 0;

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
          mid: 1001,
          uname: 'Stage40User',
          faceUrl: '',
          level: 6,
          isLogin: true,
        ),
      );

  @override
  Future<ApiResult<OmniPgcSeasonDetail>> fetchPgcSeasonDetail({
    int? seasonId,
    int? epId,
  }) async {
    final sid = seasonId ?? 5001;
    requestedSeasonIds.add(sid);
    return ApiSuccess(
      OmniPgcSeasonDetail(
        seasonId: sid,
        title: sid == 5002 ? '葬送的芙莉莲 第二季' : '葬送的芙莉莲',
        score: '9.9',
        totalText: '全28话',
        styles: const <String>['奇幻', '治愈'],
        evaluate: '勇者一行打倒魔王之后的故事。',
        isFollowed: true,
        lastEpId: sid == 5001 ? 8002 : 0,
        lastEpIndex: sid == 5001 ? '第2话' : '',
        lastWatchTimeSec: sid == 5001 ? 125 : 0,
        seasons: const <OmniPgcRelatedSeason>[
          OmniPgcRelatedSeason(seasonId: 5001, seasonTitle: '第一季'),
          OmniPgcRelatedSeason(seasonId: 5002, seasonTitle: '第二季'),
        ],
        episodes: sid == 5002
            ? const <OmniPgcEpisode>[
                OmniPgcEpisode(
                  epId: 9001,
                  aid: 201,
                  cid: 301,
                  bvid: 'BV1s2ep00001',
                  title: '第1话',
                  longTitle: '新的旅程',
                ),
              ]
            : const <OmniPgcEpisode>[
                OmniPgcEpisode(
                  epId: 8001,
                  aid: 101,
                  cid: 201,
                  bvid: 'BV1pgc000001',
                  title: '第1话',
                  longTitle: '冒险的终点',
                  durationMs: 1400000,
                  skipOpStart: 10,
                  skipOpEnd: 90,
                  skipEdStart: 1200,
                  skipEdEnd: 1320,
                ),
                OmniPgcEpisode(
                  epId: 8002,
                  aid: 102,
                  cid: 202,
                  bvid: 'BV1pgc000002',
                  title: '第2话',
                  longTitle: '并非魔法使',
                  durationMs: 1400000,
                  skipOpStart: 5,
                  skipOpEnd: 75,
                  skipEdStart: 1210,
                  skipEdEnd: 1330,
                ),
              ],
      ),
    );
  }

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async =>
      ApiSuccess(
        OmniVideoDetail(
          bvid: bvid,
          aid: 101,
          cid: 201,
          title: '视频 $bvid',
          description: '',
          coverUrl: '',
          authorName: '测试UP',
          authorMid: 88,
          authorFace: '',
          viewCount: 1000,
          danmakuCount: 50,
          likeCount: 100,
          coinCount: 20,
          favoriteCount: 30,
          pages: const <OmniVideoPage>[
            OmniVideoPage(
              cid: 201,
              page: 1,
              partTitle: 'P1',
              durationSeconds: 1400,
            ),
          ],
        ),
      );

  @override
  Future<ApiResult<OmniPlayUrlData>> fetchPlayUrl({
    required String bvid,
    required int cid,
    int qn = 80,
  }) async {
    if (bvid.startsWith('BV1pgc')) {
      return const ApiFailure('use pgc playurl');
    }
    return const ApiSuccess(
      OmniPlayUrlData(
        quality: 80,
        acceptQuality: <int>[80],
        acceptDescription: <String>['1080P'],
        videoStreams: <DashMediaStream>[],
        audioStreams: <DashMediaStream>[],
        durlFallbackUrl: 'https://example.com/audio.mp4',
      ),
    );
  }

  @override
  Future<ApiResult<OmniPlayUrlData>> fetchPgcPlayUrl({
    required int epId,
    required int cid,
    int qn = 80,
  }) async {
    requestedPgcEpIds.add(epId);
    return const ApiSuccess(
      OmniPlayUrlData(
        quality: 80,
        acceptQuality: <int>[80],
        acceptDescription: <String>['1080P'],
        videoStreams: <DashMediaStream>[],
        audioStreams: <DashMediaStream>[],
        durlFallbackUrl: 'https://example.com/pgc.mp4',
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
  Future<void> reportPlaybackHeartbeat({
    required String bvid,
    required int cid,
    required int playedTimeSeconds,
  }) async {}

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitles({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess(<SubtitleCue>[]);

  @override
  Future<ApiResult<OmniPlayerInfoData>> fetchPlayerInfo({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess(OmniPlayerInfoData());

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitleCues(String url) async =>
      const ApiSuccess(<SubtitleCue>[]);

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
      const ApiSuccess(OmniAuthorCard(mid: 88, name: '测试UP', faceUrl: ''));

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess(OmniVideoRelation());

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess(<DanmakuItem>[]);

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async =>
      const ApiSuccess(
        OmniCommentPage(items: <OmniCommentItem>[], totalCount: 0),
      );

  @override
  Future<ApiResult<OmniCommentPage>> fetchTypedComments({
    required int oid,
    required int type,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async =>
      const ApiSuccess(
        OmniCommentPage(items: <OmniCommentItem>[], totalCount: 0),
      );

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess(<OmniEmotePackage>[]);

  @override
  Future<ApiResult<List<OmniFavFolder>>> fetchFavFolders(
    int mid, {
    int? rid,
  }) async =>
      const ApiSuccess(<OmniFavFolder>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 20,
  }) async =>
      const ApiSuccess(<OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1aud000001',
          aid: 1,
          cid: 11,
          title: '第一首音频',
          coverUrl: '',
          authorName: '音乐UP',
          durationSeconds: 180,
        ),
        OmniVideoItem(
          bvid: 'BV1aud000002',
          aid: 2,
          cid: 22,
          title: '第二首音频',
          coverUrl: '',
          authorName: '音乐UP',
          durationSeconds: 200,
        ),
        OmniVideoItem(
          bvid: 'BV1aud000003',
          aid: 3,
          cid: 33,
          title: '第三首音频',
          coverUrl: '',
          authorName: '音乐UP',
          durationSeconds: 220,
        ),
      ]);

  @override
  Future<ApiResult<List<OmniDynamicItem>>> fetchRichDynamics({
    String type = 'all',
    String? offset,
  }) async =>
      const ApiSuccess(<OmniDynamicItem>[
        OmniDynamicItem(
          id: 'dyn40',
          type: OmniDynamicType.draw,
          commentIdStr: '40001',
          commentType: 11,
          authorMid: 88,
          authorName: '插画师小陈',
          pubTimeText: '12分钟前',
          text: 'Stage40 动态图文测试',
          imageUrls: <String>[
            'https://i0.hdslb.com/a.jpg',
            'https://i0.hdslb.com/b.jpg',
          ],
          voteTitle: '最喜欢哪张？',
          voteOptions: <String>['第一张', '第二张'],
        ),
      ]);

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchReplyMessages({
    int? cursor,
    int? cursorTime,
  }) async {
    replyMsgFetchCount++;
    return const ApiSuccess(<OmniMessageFeedItem>[
      OmniMessageFeedItem(
        id: 1,
        userName: '评论水友',
        title: '回复了我的评论',
        snippet: '缓存测试消息',
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchAtMessages({
    int? cursor,
    int? cursorTime,
  }) async =>
      const ApiSuccess(<OmniMessageFeedItem>[
        OmniMessageFeedItem(id: 2, userName: '水友B', title: '@了我'),
      ]);

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchLikeMessages({
    int? cursor,
    int? cursorTime,
  }) async =>
      const ApiSuccess(<OmniMessageFeedItem>[]);

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchSystemMessages({
    int? cursor,
  }) async =>
      const ApiSuccess(<OmniMessageFeedItem>[]);

  @override
  Future<ApiResult<List<OmniWhisperSession>>> fetchWhisperSessions({
    int? endTs,
  }) async =>
      const ApiSuccess(<OmniWhisperSession>[
        OmniWhisperSession(
          talkerId: 88,
          talkerName: '私信好友',
          lastMessagePreview: '你好呀',
        ),
      ]);

  @override
  Future<ApiResult<List<OmniWhisperMessage>>> fetchWhisperMessages({
    required int talkerId,
    int size = 30,
  }) async =>
      const ApiSuccess(<OmniWhisperMessage>[
        OmniWhisperMessage(
          msgKey: 1,
          senderUid: 88,
          receiverId: 1001,
          msgType: 1,
          text: '历史私信内容',
          timestamp: 1700000000,
        ),
      ]);

  @override
  Future<ApiResult<bool>> sendWhisperMessage({
    required int senderUid,
    required int receiverId,
    required String content,
    int msgType = 1,
  }) async =>
      const ApiSuccess(true);

  @override
  Future<ApiResult<bool>> ackWhisperSession({
    required int talkerId,
    required int ackSeqno,
  }) async =>
      const ApiSuccess(true);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchUserSpaceVideos({
    required int mid,
    int page = 1,
    int ps = 20,
    String keyword = '',
  }) async =>
      const ApiSuccess(<OmniVideoItem>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 40 PGC Multi-Season, Resume & Per-Episode Skip', () {
    test('OmniPgcSeasonDetail.fromJson parses seasons and watch progress', () {
      final parsed = OmniPgcSeasonDetail.fromJson(<String, dynamic>{
        'season_id': 5001,
        'season_title': '第一季',
        'seasons': <dynamic>[
          <String, dynamic>{'season_id': 5001, 'season_title': '第一季'},
          <String, dynamic>{'season_id': 5002, 'season_title': '第二季'},
        ],
        'user_status': <String, dynamic>{
          'follow': 1,
          'progress': <String, dynamic>{
            'last_ep_id': 8002,
            'last_ep_index': '第2话',
            'last_time': 125,
          },
        },
        'episodes': const <dynamic>[],
      });
      expect(parsed.seasons.length, 2);
      expect(parsed.seasons[1].seasonId, 5002);
      expect(parsed.lastEpId, 8002);
      expect(parsed.lastEpIndex, '第2话');
      expect(parsed.lastWatchTimeSec, 125);
      expect(parsed.copyWith(isFollowed: false).lastEpId, 8002);
    });

    testWidgets(
      'PgcDetailPage renders Option A metadata without Chips and switches seasons',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage40FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init();
        await app.setAutoSkipPgcOpEd(true);
        final bus = OmniEventBus();
        addTearDown(bus.dispose);
        final player = _Stage40FakePlayer();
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
            theme: OmniTheme.light(),
            home: PgcDetailPage(
              seasonId: 5001,
              apiService: api,
              appController: app,
              eventBus: bus,
              moduleContext: ctx,
              registry: registry,
              playerControllerFactory: (_) => player,
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(Chip), findsNothing);
        expect(find.byKey(const Key('pgc_continue_btn')), findsOneWidget);
        expect(find.textContaining('上次观看到：第2话'), findsOneWidget);
        expect(find.byKey(const Key('pgc_season_tab_5002')), findsOneWidget);

        await tester.tap(find.byKey(const Key('pgc_season_tab_5002')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(api.requestedSeasonIds, containsAll(<int>[5001, 5002]));
        expect(find.text('葬送的芙莉莲 第二季'), findsWidgets);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'PlayerPage uses per-episode epId and performs one-shot ED auto-skip',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage40FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        await app.setAutoSkipPgcOpEd(true);
        final bus = OmniEventBus();
        addTearDown(bus.dispose);
        final playerEp = _Stage40FakePlayer();
        final ctx = OmniModuleContext(
          eventBus: bus,
          playerController: playerEp,
          apiService: api,
          storage: storage,
        );
        final registry = ModuleRegistry(
          moduleContext: ctx,
          modules: const <OmniModule>[],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1pgc000001',
                aid: 101,
                cid: 201,
                title: '第1话',
                coverUrl: '',
                authorName: '番剧',
                durationSeconds: 1400,
              ),
              apiService: api,
              playerController: playerEp,
              moduleContext: ctx,
              registry: registry,
              appController: app,
              enableNativeFullscreen: false,
              autoPlayNext: true,
              initialPlaylist: const <OmniVideoItem>[
                OmniVideoItem(
                  bvid: 'BV1pgc000001',
                  aid: 101,
                  cid: 201,
                  title: '第1话',
                  coverUrl: '',
                  authorName: '番剧',
                  durationSeconds: 1400,
                ),
                OmniVideoItem(
                  bvid: 'BV1pgc000002',
                  aid: 102,
                  cid: 202,
                  title: '第2话',
                  coverUrl: '',
                  authorName: '番剧',
                  durationSeconds: 1400,
                ),
              ],
              initialPgcEpId: 8001,
              pgcSkipWindow: (
                opStart: 10,
                opEnd: 90,
                edStart: 1200,
                edEnd: 1320,
              ),
              pgcEpisodeMeta: const <String, OmniPgcEpisodeMeta>{
                'BV1pgc000001': (
                  epId: 8001,
                  opStart: 10,
                  opEnd: 90,
                  edStart: 1200,
                  edEnd: 1320,
                ),
                'BV1pgc000002': (
                  epId: 8002,
                  opStart: 5,
                  opEnd: 75,
                  edStart: 1210,
                  edEnd: 1330,
                ),
              },
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        expect(api.requestedPgcEpIds, contains(8001));
        expect(playerEp.seekCalls, contains(const Duration(seconds: 90)));

        playerEp.emitState(
          VideoState.empty.copyWith(
            isPlaying: true,
            position: const Duration(seconds: 1205),
            duration: const Duration(seconds: 1400),
          ),
        );
        await tester.pump();
        expect(playerEp.seekCalls, contains(const Duration(seconds: 1320)));

        playerEp.emitState(
          VideoState.empty.copyWith(
            isPlaying: false,
            isCompleted: true,
            position: const Duration(seconds: 1400),
            duration: const Duration(seconds: 1400),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(api.requestedPgcEpIds, contains(8002));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });

  group('Stage 40 Audio Scrub, Queue Reorder & Clear', () {
    test('OmniAudioHubController.reorderQueue updates currentIndex accurately', () async {
      final storage = MemoryKeyValueStorage();
      final api = _Stage40FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      final bus = OmniEventBus();
      addTearDown(bus.dispose);
      final hub = OmniAudioHubController(
        apiService: api,
        appController: app,
        eventBus: bus,
        playerControllerFactory: (_) => _Stage40FakePlayer(),
        enableSmtc: false,
      );
      addTearDown(hub.dispose);

      await hub.loadRecommendPlaylist();
      expect(hub.queue.length, 3);
      expect(hub.currentIndex, 0);

      hub.reorderQueue(0, 2);
      expect(hub.queue[1].bvid, 'BV1aud000001');
      expect(hub.currentIndex, 1);

      hub.reorderQueue(2, 0, adjustIndex: false);
      expect(hub.queue[0].bvid, 'BV1aud000003');
      expect(hub.currentIndex, 2);

      await hub.clearQueue();
      expect(hub.queue, isEmpty);
      expect(hub.hasTrack, isFalse);
    });

    testWidgets(
      'AudioListenPage previews seek on drag without calling seekTo until end, and clears queue',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage40FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init();
        final bus = OmniEventBus();
        addTearDown(bus.dispose);
        final fakePlayer = _Stage40FakePlayer();
        final hub = OmniAudioHubController(
          apiService: api,
          appController: app,
          eventBus: bus,
          playerControllerFactory: (_) => fakePlayer,
          enableSmtc: false,
        );
        addTearDown(hub.dispose);

        await hub.loadRecommendPlaylist();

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
        await tester.pump(const Duration(milliseconds: 80));

        final sliderFinder = find.byKey(const Key('audio_progress_slider'));
        expect(sliderFinder, findsOneWidget);
        final sliderRect = tester.getRect(sliderFinder);
        final gesture = await tester.startGesture(sliderRect.centerLeft);
        await gesture.moveTo(sliderRect.center);
        await tester.pump();
        expect(fakePlayer.seekCalls, isEmpty);

        await gesture.up();
        await tester.pump();
        expect(fakePlayer.seekCalls.length, 1);

        await tester.tap(find.text('待播队列'));
        await tester.pump();
        expect(find.byType(ReorderableListView), findsOneWidget);
        await tester.tap(find.byKey(const Key('audio_clear_queue_btn')));
        await tester.pump();
        expect(hub.queue, isEmpty);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });

  group('Stage 40 Community Pages, Lightbox & Zero Material Icons', () {
    testWidgets(
      'RichDynamicsHostPage opens lightbox & navigates images, and DynamicDetailPage adapts to 640x420',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage40FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init();
        final dynCtrl = FeedController((_) => api.fetchRecommend());
        addTearDown(dynCtrl.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: RichDynamicsHostPage(
                videoDynamicsController: dynCtrl,
                apiService: api,
                appController: app,
                onVideoTap: (_) {},
                onLoginRequested: () {},
                enableNativeFullscreen: false,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('dynamics_mode_all')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        await tester.tap(find.byKey(const Key('dyn_img_dyn40_0')));
        await tester.pump();
        expect(find.byKey(const Key('omni_image_lightbox')), findsOneWidget);
        expect(find.text('原图预览 · 1 / 2'), findsOneWidget);

        await tester.tap(find.byKey(const Key('lightbox_next_btn')));
        await tester.pump();
        expect(find.text('原图预览 · 2 / 2'), findsOneWidget);

        await tester.tap(find.byKey(const Key('lightbox_close_btn')));
        await tester.pump();
        expect(find.byKey(const Key('omni_image_lightbox')), findsNothing);

        tester.view.physicalSize = const Size(640, 420);
        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: DynamicDetailPage(
              item: const OmniDynamicItem(
                id: 'dyn40',
                type: OmniDynamicType.draw,
                commentIdStr: '40001',
                commentType: 11,
                authorMid: 88,
                authorName: '插画师小陈',
                text: '详情文本',
                voteTitle: '投票测试',
                voteOptions: <String>['A', 'B'],
                origDynamic: OmniDynamicItem(
                  id: 'orig1',
                  type: OmniDynamicType.word,
                  authorName: '原作者',
                  text: '原动态正文',
                ),
              ),
              apiService: api,
              currentUserMid: 1001,
              onVideoTap: (_) {},
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(find.textContaining('原作者'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MessageCenterPage caches feed tabs and renders cleanly on 640x420 alongside UserSpaceView',
      (tester) async {
        tester.view.physicalSize = const Size(640, 420);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final api = _Stage40FakeApi();
        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: MessageCenterPage(
              apiService: api,
              currentUserMid: 1001,
              onVideoTap: (_) {},
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(api.replyMsgFetchCount, 1);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('msg_tab_at')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));

        await tester.tap(find.byKey(const Key('msg_tab_reply')));
        await tester.pump();
        expect(api.replyMsgFetchCount, 1);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: UserSpaceView(
                apiService: api,
                mid: 88,
                uname: '测试UP',
                onVideoTap: (_) {},
                onLoginRequested: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('OmniStateView renders official BiliSvg instead of Material Icon',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OmniStateView(
              title: '提示标题',
              subtitle: '提示副标题',
            ),
          ),
        ),
      );
      expect(find.byType(BiliSvg), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
    });
  });
}
