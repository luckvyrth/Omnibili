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
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/widgets/player/omni_pbp_progress_bar.dart';
import 'package:omnibili/ui/widgets/player/omni_subtitle_overlay.dart';

class _Stage18FakeApi implements BiliApiService, BiliPlayerPlusApi {
  String lastSwitchedDetailBvid = '';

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
      const ApiSuccess(OmniUserProfile.guest);

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    lastSwitchedDetailBvid = bvid;
    return ApiSuccess(
      OmniVideoDetail.fromViewJson(<String, dynamic>{
        'bvid': bvid,
        'aid': 1001,
        'cid': 2001,
        'title': '合集测试视频 ($bvid)',
        'desc': 'Stage 18 P0-A 测试简介',
        'pic': 'https://example.com/cover.jpg',
        'pubdate': 1732700000,
        'owner': {'mid': 42, 'name': 'TestUP', 'face': ''},
        'stat': {'view': 1234, 'danmaku': 56, 'like': 78, 'coin': 9, 'favorite': 10},
        'pages': [
          {'cid': 2001, 'page': 1, 'part': 'P1', 'duration': 600},
        ],
        'ugc_season': {
          'id': 77,
          'title': 'Flutter 桌面端实战合集',
          'mid': 42,
          'ep_count': 2,
          'sections': [
            {
              'id': 1,
              'title': '正片',
              'episodes': [
                {
                  'bvid': 'BV1stage18ep1',
                  'aid': 1001,
                  'cid': 2001,
                  'title': '第一集：字幕与高能条',
                  'arc': {'duration': 600, 'pic': ''},
                },
                {
                  'bvid': 'BV1stage18ep2',
                  'aid': 1002,
                  'cid': 2002,
                  'title': '第二集：合集连播',
                  'arc': {'duration': 420, 'pic': ''},
                },
              ],
            },
          ],
        },
      }),
    );
  }

  @override
  Future<ApiResult<OmniPlayUrlData>> fetchPlayUrl({
    required String bvid,
    required int cid,
    int qn = 80,
  }) async {
    return const ApiSuccess(
      OmniPlayUrlData(
        quality: 80,
        acceptQuality: [80, 64],
        acceptDescription: ['1080P 高清', '720P 高清'],
        videoStreams: [
          DashMediaStream(
            id: 80,
            baseUrl: 'https://example.com/v.m4s',
            backupUrls: [],
            bandwidth: 2000000,
            codecs: 'hev1.1.6.L120.90',
          ),
        ],
        audioStreams: [
          DashMediaStream(
            id: 30280,
            baseUrl: 'https://example.com/a.m4s',
            backupUrls: [],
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
  }) async {
    return ApiSuccess(
      OmniPlayerInfoData.fromJson(<String, dynamic>{
        'last_play_time': 125000,
        'last_play_cid': cid,
        'subtitle': {
          'subtitles': [
            {
              'id': 1,
              'lan': 'zh-CN',
              'lan_doc': '中文（简体）',
              'subtitle_url': 'https://example.com/zh.json',
              'ai_status': 0,
            },
          ],
        },
      }),
    );
  }

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitleCues(
    String subtitleUrl,
  ) async {
    return const ApiSuccess(<SubtitleCue>[
      SubtitleCue(
        fromSeconds: 120.0,
        toSeconds: 130.0,
        content: '你好，这是 Stage 18 同步 CC 字幕',
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniHighEnergyData?>> fetchHighEnergyCurve(int cid) async {
    return const ApiSuccess<OmniHighEnergyData?>(
      OmniHighEnergyData(
        stepSeconds: 10.0,
        events: [10.0, 45.0, 90.0, 30.0, 15.0],
      ),
    );
  }

  @override
  Future<ApiResult<OmniVideoShotData?>> fetchVideoShot({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess<OmniVideoShotData?>(null);

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess(<DanmakuItem>[]);

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitles({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess(<SubtitleCue>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async =>
      const ApiSuccess(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess(OmniAuthorCard(mid: 42, name: 'TestUP', faceUrl: ''));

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
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
        'Unexpected call: ${invocation.memberName}',
      );
}

void main() {
  group('Stage 18 P0-A Player+ Models & Presets', () {
    test('OmniPlayUrlData.pickVideoStream respects preferredCodec', () {
      const data = OmniPlayUrlData(
        quality: 80,
        acceptQuality: [80],
        acceptDescription: ['1080P'],
        videoStreams: [
          DashMediaStream(
            id: 80,
            baseUrl: 'https://avc',
            backupUrls: [],
            bandwidth: 3000,
            codecs: 'avc1.640032',
          ),
          DashMediaStream(
            id: 80,
            baseUrl: 'https://hevc',
            backupUrls: [],
            bandwidth: 2000,
            codecs: 'hev1.1.6.L120.90',
          ),
          DashMediaStream(
            id: 80,
            baseUrl: 'https://av1',
            backupUrls: [],
            bandwidth: 1500,
            codecs: 'av01.0.08M.08',
          ),
        ],
        audioStreams: [],
      );

      expect(data.pickVideoStream(80)?.baseUrl, 'https://hevc');
      expect(
        data.pickVideoStream(80, preferredCodec: 'av1')?.baseUrl,
        'https://av1',
      );
      expect(
        data.pickVideoStream(80, preferredCodec: 'avc')?.baseUrl,
        'https://avc',
      );
    });

    test('OmniVideoShotData.frameForSecond resolves sprite sheet col/row', () {
      final shot = OmniVideoShotData.fromJson(<String, dynamic>{
        'img_x_len': 2,
        'img_y_len': 2,
        'img_x_size': 160,
        'img_y_size': 90,
        'image': ['//i0.hdslb.com/shot0.jpg', '//i0.hdslb.com/shot1.jpg'],
        'index': [0, 10, 20, 30, 40],
      });

      final f0 = shot.frameForSecond(12);
      expect(f0?.imageUrl, 'https://i0.hdslb.com/shot0.jpg');
      expect(f0?.col, 1);
      expect(f0?.row, 0);

      final f4 = shot.frameForSecond(45);
      expect(f4?.imageUrl, 'https://i0.hdslb.com/shot1.jpg');
      expect(f4?.col, 0);
      expect(f4?.row, 0);
    });

    test('AppController persists P0-A player presets and resume LRU progress',
        () async {
      final storage = MemoryKeyValueStorage();
      final api = _Stage18FakeApi();
      final controller = AppController(storage: storage, apiService: api);

      await controller.setEnableResumePlayback(false);
      await controller.setShowHighEnergyBar(false);
      await controller.setDefaultQualityQn(120);
      await controller.setPreferredCodec('av1');
      await controller.setSubtitleFontSize(22.0);
      await controller.saveProgressSeconds('BV1test0001', 99, 145,
          durationSeconds: 600);
      expect(controller.getSavedProgressSeconds('BV1test0001', 99), 145);

      // Completing near end clears saved progress.
      await controller.saveProgressSeconds('BV1test0001', 99, 597,
          durationSeconds: 600);
      expect(controller.getSavedProgressSeconds('BV1test0001', 99), 0);

      final reloaded = AppController(storage: storage, apiService: api);
      await reloaded.init();
      expect(reloaded.enableResumePlayback, isFalse);
      expect(reloaded.showHighEnergyBar, isFalse);
      expect(reloaded.defaultQualityQn, 120);
      expect(reloaded.preferredCodec, 'av1');
      expect(reloaded.subtitleFontSize, 22.0);
    });
  });

  group('Stage 18 P0-A PlayerPage Integration', () {
    testWidgets(
      'loads CC subtitles, pbp high-energy waveform, resume toast, and UGC season episodes',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 760));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final storage = MemoryKeyValueStorage();
        final api = _Stage18FakeApi();
        final appController = AppController(storage: storage, apiService: api);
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
        final player = NoopPlayerController();

        await tester.pumpWidget(
          MaterialApp(
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1stage18ep1',
                aid: 1001,
                cid: 2001,
                title: '第一集：字幕与高能条',
                coverUrl: '',
                authorName: 'TestUP',
                authorMid: 42,
                durationSeconds: 600,
              ),
              apiService: api,
              playerController: player,
              moduleContext: moduleContext,
              registry: registry,
              appController: appController,
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // 1. Resume playback auto-seeked to 125s and displayed resume toast.
        expect(player.currentState.position.inSeconds, 125);
        expect(find.byKey(const Key('player_resume_toast')), findsOneWidget);

        // 2. CC subtitle overlay renders active cue at 125s.
        expect(find.byType(OmniSubtitleOverlay), findsOneWidget);
        expect(find.text('你好，这是 Stage 18 同步 CC 字幕'), findsOneWidget);
        expect(find.byKey(const Key('player_subtitle_button')), findsOneWidget);

        // 3. High-energy pbp waveform renders inside OmniPbpProgressBar.
        expect(find.byType(OmniPbpProgressBar), findsOneWidget);
        expect(find.byKey(const Key('player_pbp_waveform')), findsOneWidget);

        // 4. Restart from zero dismisses toast and seeks to 0.
        await tester.tap(find.byKey(const Key('player_resume_restart')));
        await tester.pump();
        expect(player.currentState.position, Duration.zero);
        expect(find.byKey(const Key('player_resume_toast')), findsNothing);

        // 5. UGC Season panel displays episodes and switches on tap.
        expect(find.byKey(const Key('player_season_panel')), findsOneWidget);
        final ep2Finder = find.byKey(const Key('season_episode_BV1stage18ep2'));
        expect(ep2Finder, findsOneWidget);
        await tester.ensureVisible(ep2Finder);
        await tester.tap(ep2Finder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(api.lastSwitchedDetailBvid, 'BV1stage18ep2');
      },
    );
  });
}
