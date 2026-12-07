import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/models/video_interaction.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/offline/offline_cache_manager.dart';
import 'package:omnibili/core/player/omni_audio_hub_controller.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/modules/downloader/downloader_service.dart';
import 'package:omnibili/modules/sponsor_block/sponsor_block_module.dart';
import 'package:omnibili/modules/sponsor_block/sponsor_block_service.dart';
import 'package:omnibili/ui/pages/player_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';

class _Stage36FakeApi implements BiliApiService {
  final List<String> cdnRequests = <String>[];

  @override
  bool isLoggedIn = false;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<String> selectOptimalCdnUrl({
    required String baseUrl,
    List<String> backupUrls = const <String>[],
  }) async {
    cdnRequests.add(baseUrl);
    return backupUrls.isNotEmpty ? backupUrls.first : baseUrl;
  }

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    return ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: bvid,
        aid: 9001,
        cid: 2001,
        title: '双P测试视频',
        description: 'desc',
        coverUrl: '',
        authorName: '测试UP',
        authorFace: '',
        authorMid: 88,
        viewCount: 1000,
        danmakuCount: 50,
        likeCount: 100,
        coinCount: 20,
        favoriteCount: 30,
        pages: const <OmniVideoPage>[
          OmniVideoPage(cid: 2001, page: 1, partTitle: '第一集', durationSeconds: 120),
          OmniVideoPage(cid: 2002, page: 2, partTitle: '第二集', durationSeconds: 150),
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
        acceptDescription: <String>['1080P'],
        videoStreams: <DashMediaStream>[
          DashMediaStream(
            id: 80,
            baseUrl: 'https://primary.cdn.example/video.m4s',
            backupUrls: <String>['https://fast.cdn.example/video.m4s'],
            bandwidth: 1000000,
            codecs: 'hev1',
          ),
        ],
        audioStreams: <DashMediaStream>[
          DashMediaStream(
            id: 30280,
            baseUrl: 'https://primary.cdn.example/audio.m4s',
            backupUrls: <String>['https://fast.cdn.example/audio.m4s'],
            bandwidth: 192000,
            codecs: 'mp4a.40.2',
          ),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess<OmniVideoRelation>(OmniVideoRelation());

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    String nextOffset = '',
    CommentSortMode sort = CommentSortMode.hot,
  }) async =>
      const ApiSuccess<OmniCommentPage>(
        OmniCommentPage(items: <OmniCommentItem>[], hasMore: false, totalCount: 0),
      );

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitles({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess<List<SubtitleCue>>(<SubtitleCue>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess<OmniAuthorCard>(
        OmniAuthorCard(mid: 88, name: '测试UP', faceUrl: ''),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CapturingDownloaderService extends DownloaderService {
  String? capturedVideoUrl;
  String? capturedAudioUrl;
  String? capturedFfmpegPath;
  CancelToken? capturedCancelToken;

  _CapturingDownloaderService()
      : super(ffmpegChecker: (_) async => true);

  @override
  Future<String> downloadAndMux({
    required Dio dio,
    required String title,
    required String bvid,
    required int cid,
    required String videoUrl,
    String? audioUrl,
    required String outputDir,
    required String containerExt,
    required String ffmpegPath,
    DanmakuExportFormat danmakuFormat = DanmakuExportFormat.none,
    List<DanmakuItem> danmakuItems = const <DanmakuItem>[],
    CancelToken? cancelToken,
    void Function(String status, double progress)? onProgress,
  }) async {
    capturedVideoUrl = videoUrl;
    capturedAudioUrl = audioUrl;
    capturedFfmpegPath = ffmpegPath;
    capturedCancelToken = cancelToken;
    onProgress?.call('完成', 1.0);
    return '$outputDir${Platform.pathSeparator}captured.mp4';
  }
}

void main() {
  group('Stage 36 - 全功能可用性排查、Bug 修复与流畅度优化', () {
    test(
      'SponsorBlockService sends recommended headers, bounds LRU cache to 100, and SponsorBlockModule notifies revision on dispose',
      () async {
        final capturedHeaders = <Map<String, dynamic>>[];
        final capturedTimeouts = <Duration?>[];
        final dio = Dio();
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              capturedHeaders.add(Map<String, dynamic>.from(options.headers));
              capturedTimeouts.add(options.receiveTimeout);
              handler.resolve(
                Response<dynamic>(
                  requestOptions: options,
                  statusCode: 200,
                  data: <Map<String, dynamic>>[
                    <String, dynamic>{
                      'UUID': 'u-${options.queryParameters['videoID']}',
                      'category': 'sponsor',
                      'segment': <num>[5, 25],
                    },
                  ],
                ),
              );
            },
          ),
        );

        final service = SponsorBlockService(dio: dio);
        for (var i = 0; i < 120; i++) {
          final segs = await service.fetchSegments(bvid: 'BV1test$i', cid: i + 1);
          expect(segs.length, 1);
        }
        expect(service.cacheLength, SponsorBlockService.maxCacheEntries);
        expect(capturedHeaders.first['origin'], 'Omnibili');
        expect(capturedHeaders.first['x-ext-version'], '1.0.0');
        expect(capturedTimeouts.first, const Duration(seconds: 8));

        // SponsorBlockModule increments segmentsRevision on dispose
        final bus = OmniEventBus();
        final player = NoopPlayerController();
        final ctx = OmniModuleContext(
          eventBus: bus,
          playerController: player,
          storage: MemoryKeyValueStorage(),
        );
        final mod = SponsorBlockModule(service: service);
        await mod.onInit(ctx);
        await mod.loadSegmentsFor(bvid: 'BV1test0', cid: 1);
        final revBefore = mod.segmentsRevision.value;
        await mod.onDispose();
        expect(mod.segmentsRevision.value, greaterThan(revBefore));
        expect(mod.currentSegments, isEmpty);

        dio.close(force: true);
        await player.dispose();
        await bus.dispose();
      },
    );

    test(
      'DownloaderService pre-checks FFmpeg before downloading (0 HTTP calls on missing FFmpeg) and overrides receiveTimeout to Duration.zero',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('omnibili_s36_dl_');
        addTearDown(() => tempDir.delete(recursive: true));

        var httpCalls = 0;
        Duration? observedReceiveTimeout;
        final dio = Dio(
          BaseOptions(receiveTimeout: const Duration(seconds: 12)),
        );
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              httpCalls++;
              observedReceiveTimeout = options.receiveTimeout;
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.cancel,
                ),
              );
            },
          ),
        );

        // 1. Missing FFmpeg fails fast BEFORE any HTTP download
        final failingService = DownloaderService(
          ffmpegChecker: (_) async => false,
        );
        await expectLater(
          failingService.downloadAndMux(
            dio: dio,
            title: 'Test',
            bvid: 'BV1fail',
            cid: 1,
            videoUrl: 'https://cdn.example/v.m4s',
            audioUrl: 'https://cdn.example/a.m4s',
            outputDir: tempDir.path,
            containerExt: 'mp4',
            ffmpegPath: 'missing_ffmpeg',
          ),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('FFmpeg'),
            ),
          ),
        );
        expect(httpCalls, 0);

        // 2. When FFmpeg is ready, download receives Duration.zero timeout & CancelToken
        final readyService = DownloaderService(
          ffmpegChecker: (_) async => true,
        );
        final cancelToken = CancelToken();
        await expectLater(
          readyService.downloadAndMux(
            dio: dio,
            title: 'Test',
            bvid: 'BV1ok',
            cid: 1,
            videoUrl: 'https://cdn.example/v.m4s',
            audioUrl: 'https://cdn.example/a.m4s',
            outputDir: tempDir.path,
            containerExt: 'mp4',
            ffmpegPath: 'ffmpeg',
            cancelToken: cancelToken,
          ),
          throwsA(isA<DioException>()),
        );
        expect(httpCalls, 1);
        expect(observedReceiveTimeout, Duration.zero);

        dio.close(force: true);
      },
    );

    test(
      'OfflineCacheManager uses CDN optimization, reads configured ffmpegPath, and disposes owned Dio cleanly',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('omnibili_s36_off_');
        addTearDown(() => tempDir.delete(recursive: true));

        final storage = MemoryKeyValueStorage();
        await storage.writeString(
          'module_downloader_v1',
          '{"ffmpegPath":"C:/tools/ffmpeg.exe"}',
        );
        final api = _Stage36FakeApi();
        final downloader = _CapturingDownloaderService();
        final mgr = OfflineCacheManager(
          storage: storage,
          apiService: api,
          downloaderService: downloader,
          outputDirResolver: () async => tempDir.path,
        );
        await mgr.init();
        await mgr.enqueue(
          const OmniVideoItem(
            bvid: 'BV1cdn001',
            aid: 1,
            cid: 2001,
            title: '离线测试',
            coverUrl: '',
            authorName: 'UP',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(api.cdnRequests.length, 2);
        expect(downloader.capturedVideoUrl, 'https://fast.cdn.example/video.m4s');
        expect(downloader.capturedAudioUrl, 'https://fast.cdn.example/audio.m4s');
        expect(downloader.capturedFfmpegPath, 'C:/tools/ffmpeg.exe');
        expect(downloader.capturedCancelToken, isNotNull);

        mgr.dispose();
      },
    );

    test(
      'OmniAudioHubController suppresses notifyListeners on pure position ticks while notifying on structural changes',
      () async {
        final storage = MemoryKeyValueStorage();
        final api = _Stage36FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        late NoopPlayerController audioPlayer;

        final hub = OmniAudioHubController(
          apiService: api,
          appController: app,
          eventBus: bus,
          enableSmtc: false,
          playerControllerFactory: (_) {
            audioPlayer = NoopPlayerController();
            return audioPlayer;
          },
        );

        await hub.playVideoItem(
          const OmniVideoItem(
            bvid: 'BV1aud001',
            aid: 1,
            cid: 2001,
            title: '音频防重建测试',
            coverUrl: '',
            authorName: 'UP',
            durationSeconds: 120,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        var notifyCount = 0;
        hub.addListener(() => notifyCount++);

        // 10 pure position updates should trigger 0 ChangeNotifier rebuilds
        for (var sec = 1; sec <= 10; sec++) {
          await audioPlayer.seekTo(Duration(seconds: sec));
        }
        await Future<void>.delayed(Duration.zero);
        expect(notifyCount, 0);

        // Structural play/pause change MUST notify immediately
        await audioPlayer.pause();
        await Future<void>.delayed(Duration.zero);
        expect(notifyCount, 1);

        // reattachSmtc is safe with active track
        hub.reattachSmtc();

        hub.dispose();
        app.dispose();
        await bus.dispose();
      },
    );

    testWidgets(
      'PlayerPage emits VideoLoadedEvent with real cid on load and multi-P switch (standalone/in-window parity)',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage36FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await tester.runAsync(() => app.init(skipNetworkAuthRefresh: true));
        final bus = OmniEventBus();
        final loadedEvents = <VideoLoadedEvent>[];
        final eventSub = bus.on<VideoLoadedEvent>().listen(loadedEvents.add);

        final proxy = ProxyOmniPlayerController();
        final player = NoopPlayerController();
        final ctx = OmniModuleContext(
          eventBus: bus,
          playerController: proxy,
          apiService: api,
          storage: storage,
        );
        final registry = ModuleRegistry(
          moduleContext: ctx,
          modules: const [],
        );
        await tester.runAsync(() => registry.initAll());

        addTearDown(() async {
          await eventSub.cancel();
          await tester.runAsync(() => registry.disposeAll());
          registry.dispose();
          await proxy.dispose();
          app.dispose();
          await bus.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: PlayerPage(
              initialItem: const OmniVideoItem(
                bvid: 'BV1multip',
                aid: 9001,
                cid: 0, // Card initially has cid=0!
                title: '双P测试视频',
                coverUrl: '',
                authorName: '测试UP',
              ),
              apiService: api,
              playerController: player,
              moduleContext: ctx,
              registry: registry,
              appController: app,
              enableNativeFullscreen: false,
              isStandaloneWindow: true,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(loadedEvents.length, 1);
        expect(loadedEvents.first.bvid, 'BV1multip');
        expect(loadedEvents.first.cid, 2001);

        // Switch to P2 -> emits second VideoLoadedEvent with cid=2002
        final p2Tile = find.textContaining('第二集');
        await tester.ensureVisible(p2Tile);
        await tester.tap(p2Tile);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(loadedEvents.length, 2);
        expect(loadedEvents.last.cid, 2002);
      },
    );
  });
}
