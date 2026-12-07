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
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/player/playback_heartbeat_tracker.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/player_page.dart';

class _Stage5FakeApi implements BiliApiService {
  @override
  bool isLoggedIn = true;

  int likeCalls = 0;
  int coinCalls = 0;
  int favDealCalls = 0;
  int tripleCalls = 0;
  final List<({String bvid, int cid, int playedTimeSeconds})> heartbeats =
      <({String bvid, int cid, int playedTimeSeconds})>[];
  CommentSortMode? lastSort;
  String? lastSubmittedMessage;

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    return const ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: 'BV1stage5',
        aid: 5566,
        cid: 1001,
        title: '阶段5交互测试视频',
        description: '视频简介',
        coverUrl: '',
        authorName: '测试UP主',
        authorMid: 1,
        authorFace: '',
        viewCount: 12000,
        danmakuCount: 340,
        likeCount: 500,
        coinCount: 200,
        favoriteCount: 150,
        pages: <OmniVideoPage>[
          OmniVideoPage(cid: 1001, page: 1, partTitle: 'P1', durationSeconds: 180),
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
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async {
    return const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[]);
  }

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async {
    return const ApiSuccess<OmniVideoRelation>(OmniVideoRelation());
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(
    String bvid,
  ) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess<OmniAuthorCard>(
        OmniAuthorCard(mid: 1, name: '测试UP', faceUrl: ''),
      );

  @override
  Future<ApiResult<bool>> modifyRelation({
    required int fid,
    required bool follow,
  }) async =>
      ApiSuccess<bool>(follow);

  @override
  Future<ApiResult<bool>> likeVideo({
    required String bvid,
    required bool like,
  }) async {
    likeCalls++;
    return ApiSuccess<bool>(like);
  }

  @override
  Future<ApiResult<int>> coinVideo({
    required String bvid,
    int multiply = 1,
    bool alsoLike = false,
  }) async {
    coinCalls++;
    return ApiSuccess<int>(multiply);
  }

  @override
  Future<ApiResult<List<OmniFavFolder>>> fetchFavFolders(
    int mid, {
    int? rid,
  }) async {
    return const ApiSuccess<List<OmniFavFolder>>(<OmniFavFolder>[
      OmniFavFolder(id: 11, title: '默认收藏夹', mediaCount: 5, favState: false),
    ]);
  }

  @override
  Future<ApiResult<bool>> dealFavVideo({
    required int aid,
    List<int> addMediaIds = const <int>[],
    List<int> delMediaIds = const <int>[],
  }) async {
    favDealCalls++;
    return ApiSuccess<bool>(addMediaIds.isNotEmpty);
  }

  @override
  Future<ApiResult<OmniTripleResult>> tripleVideo(String bvid) async {
    tripleCalls++;
    return const ApiSuccess<OmniTripleResult>(
      OmniTripleResult(
        liked: true,
        coined: true,
        favorited: true,
        coinMultiply: 2,
      ),
    );
  }

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    lastSort = sort;
    return ApiSuccess<OmniCommentPage>(
      OmniCommentPage(
        totalCount: 2,
        hasMore: false,
        items: <OmniCommentItem>[
          OmniCommentItem(
            rpid: 101,
            oid: aid,
            authorName: sort == CommentSortMode.hot ? '热评用户' : '最新用户',
            authorLevel: 5,
            message: '第一条评论',
            likeCount: 12,
            replyCount: 2,
            timeDesc: '1小时前',
            location: '上海',
            isTop: true,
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
    int pageSize = 10,
  }) async {
    return ApiSuccess<List<OmniCommentItem>>(<OmniCommentItem>[
      OmniCommentItem(
        rpid: 201,
        oid: aid,
        root: rootRpid,
        parent: rootRpid,
        authorName: '楼中楼用户',
        message: '展开后的子回复',
      ),
    ]);
  }

  @override
  Future<ApiResult<bool>> likeComment({
    required int aid,
    required int rpid,
    required bool like,
  }) async {
    return ApiSuccess<bool>(like);
  }

  @override
  Future<ApiResult<OmniCommentItem>> addComment({
    required int aid,
    required String message,
    int? rootRpid,
    int? parentRpid,
    List<OmniCommentPicture> pictures = const <OmniCommentPicture>[],
  }) async {
    lastSubmittedMessage = message;
    return ApiSuccess<OmniCommentItem>(
      OmniCommentItem(
        rpid: 999,
        oid: aid,
        root: rootRpid ?? 0,
        parent: parentRpid ?? 0,
        authorName: '测试我',
        message: message,
        timeDesc: '刚刚',
      ),
    );
  }

  @override
  Future<void> reportPlaybackHeartbeat({
    required String bvid,
    required int cid,
    required int playedTimeSeconds,
  }) async {
    heartbeats.add((
      bvid: bvid,
      cid: cid,
      playedTimeSeconds: playedTimeSeconds,
    ));
  }

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess<List<OmniEmotePackage>>(<OmniEmotePackage>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SpyEventBus extends OmniEventBus {
  @override
  void emit(OmniEvent event) {}
}

void main() {
  group('Stage 5 Models & HeartbeatTracker', () {
    test('parses comment, relation, triple, and fav_state JSON cleanly', () {
      final comment = OmniCommentItem.fromJson(
        <String, dynamic>{
          'rpid': 888,
          'oid': 5566,
          'like': 42,
          'action': 1,
          'rcount': 3,
          'member': <String, dynamic>{
            'uname': '测试评论者',
            'mid': '12345',
            'avatar': '//i0.hdslb.com/bfs/face/test.jpg',
            'level_info': <String, dynamic>{'current_level': 6},
          },
          'content': <String, dynamic>{'message': '写的不错'},
          'reply_control': <String, dynamic>{
            'time_desc': '2小时前',
            'location': 'IP属地：北京',
          },
          'replies': <Map<String, dynamic>>[
            <String, dynamic>{
              'rpid': 889,
              'oid': 5566,
              'root': 888,
              'member': <String, dynamic>{'uname': '子回复'},
              'content': <String, dynamic>{'message': '附议'},
            },
          ],
        },
        isTop: true,
      );

      expect(comment.rpid, 888);
      expect(comment.isTop, isTrue);
      expect(comment.isLiked, isTrue);
      expect(comment.authorLevel, 6);
      expect(comment.location, '北京');
      expect(comment.previewReplies.length, 1);
      expect(comment.previewReplies.first.message, '附议');

      final rel = OmniVideoRelation.fromJson(
        <String, dynamic>{'like': true, 'coin': 2, 'favorite': false},
      );
      expect(rel.liked, isTrue);
      expect(rel.coined, isTrue);
      expect(rel.isTripled, isFalse);

      final triple = OmniTripleResult.fromJson(
        <String, dynamic>{'like': true, 'coin': true, 'fav': true, 'multiply': 2},
      );
      expect(triple.liked && triple.coined && triple.favorited, isTrue);

      final folder = OmniFavFolder.fromJson(
        <String, dynamic>{'id': 1, 'title': '默认', 'media_count': 3, 'fav_state': 1},
      );
      expect(folder.favState, isTrue);
    });

    test('PlaybackHeartbeatTracker throttles at 15s and flushes on pause',
        () async {
      var clock = DateTime(2026, 11, 26, 18, 0, 0);
      final sent = <({String bvid, int cid, int playedTimeSeconds})>[];
      final tracker = PlaybackHeartbeatTracker(
        interval: const Duration(seconds: 15),
        now: () => clock,
        reporter: ({
          required String bvid,
          required int cid,
          required int playedTimeSeconds,
        }) async {
          sent.add((
            bvid: bvid,
            cid: cid,
            playedTimeSeconds: playedTimeSeconds,
          ));
        },
      );

      await tracker.switchVideo(bvid: 'BV1hb', cid: 10);
      tracker.onPosition(
        bvid: 'BV1hb',
        cid: 10,
        position: const Duration(seconds: 2),
        isPlaying: true,
      );
      await Future<void>.delayed(Duration.zero);
      expect(sent.length, 1);
      expect(sent.last.playedTimeSeconds, 2);

      // Within 15s window -> throttled.
      clock = clock.add(const Duration(seconds: 10));
      tracker.onPosition(
        bvid: 'BV1hb',
        cid: 10,
        position: const Duration(seconds: 12),
        isPlaying: true,
      );
      await Future<void>.delayed(Duration.zero);
      expect(sent.length, 1);

      // Flush on pause reports 12s immediately.
      await tracker.flush();
      expect(sent.length, 2);
      expect(sent.last.playedTimeSeconds, 12);

      // Duplicate flush with unchanged seconds is suppressed.
      await tracker.flush();
      expect(sent.length, 2);
    });
  });

  group('Stage 5 PlayerPage Interactions, Comments & Auto-Hide', () {
    Widget buildTestPlayer({
      required _Stage5FakeApi api,
      required NoopPlayerController player,
      Duration autoHideDelay = const Duration(seconds: 3),
    }) {
      final storage = MemoryKeyValueStorage();
      final eventBus = _SpyEventBus();
      final ctx = OmniModuleContext(
        eventBus: eventBus,
        playerController: player,
        apiService: api,
        storage: storage,
      );
      final registry = ModuleRegistry(
        moduleContext: ctx,
        modules: const [],
      );
      return MaterialApp(
        home: PlayerPage(
          initialItem: const OmniVideoItem(
            bvid: 'BV1stage5',
            aid: 5566,
            cid: 1001,
            title: '阶段5交互测试视频',
            coverUrl: '',
            authorName: '测试UP主',
            durationSeconds: 180,
          ),
          apiService: api,
          playerController: player,
          moduleContext: ctx,
          registry: registry,
          enableNativeFullscreen: false,
          currentUserMid: 1,
          controlsAutoHideDelay: autoHideDelay,
        ),
      );
    }

    testWidgets('supports Like, Coin dialog, Favorite dialog, and Triple combo',
        (tester) async {
      final api = _Stage5FakeApi();
      final player = NoopPlayerController();
      addTearDown(player.dispose);

      await tester.pumpWidget(buildTestPlayer(api: api, player: player));
      await tester.pump(const Duration(milliseconds: 50));

      // Like
      await tester.tap(find.byKey(const Key('video_action_like')));
      await tester.pump();
      expect(api.likeCalls, 1);

      // Coin dialog -> confirm
      await tester.tap(find.byKey(const Key('video_action_coin')));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('确认投币'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(api.coinCalls, 1);

      // Favorite dialog -> select folder -> save
      await tester.tap(find.byKey(const Key('video_action_fav')));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('默认收藏夹'));
      await tester.pump();
      await tester.tap(find.text('保存'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(api.favDealCalls, 1);

      // Triple combo
      await tester.tap(find.byKey(const Key('video_action_triple')));
      await tester.pump();
      expect(api.tripleCalls, 1);
    });

    testWidgets(
        'Comments tab loads, sorts, expands replies, submits, and keeps typing safe from shortcuts',
        (tester) async {
      final api = _Stage5FakeApi();
      final player = NoopPlayerController();
      addTearDown(player.dispose);

      await tester.pumpWidget(buildTestPlayer(api: api, player: player));
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('评论'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.text('第一条评论', findRichText: true), findsOneWidget);

      // Expand sub-replies into < 详情 thread view, then return
      await tester.tap(find.text('展开 2 条回复'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.textContaining('展开后的子回复', findRichText: true),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('comment_thread_back')));
      await tester.pump();

      // Switch sort to latest via single toggle button
      await tester.tap(find.byKey(const Key('comment_sort_toggle')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(api.lastSort, CommentSortMode.latest);
      expect(find.text('按时间'), findsOneWidget);
      expect(find.text('最新用户'), findsOneWidget);

      // Focus comment field and send Space / F / D keys: must NOT pause/toggle!
      await tester.tap(find.byKey(const Key('comment_composer_field')));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.pump();
      expect(player.currentState.isPlaying, isTrue);

      // Submit comment
      await tester.enterText(
        find.byKey(const Key('comment_composer_field')),
        '好耶支持UP主',
      );
      await tester.tap(find.byKey(const Key('comment_send_button')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(api.lastSubmittedMessage, '好耶支持UP主');
      expect(find.text('好耶支持UP主', findRichText: true), findsOneWidget);
    });

    testWidgets(
        'Auto-hides controls when playing, reveals on hover, stays visible on pause, and flushes heartbeat',
        (tester) async {
      final api = _Stage5FakeApi();
      final player = NoopPlayerController();
      addTearDown(player.dispose);

      await tester.pumpWidget(
        buildTestPlayer(
          api: api,
          player: player,
          autoHideDelay: const Duration(milliseconds: 300),
        ),
      );
      await tester.pump(const Duration(milliseconds: 40));

      AnimatedOpacity opacityWidget() => tester.widget<AnimatedOpacity>(
            find.byKey(const Key('player_controls_opacity')),
          );

      expect(opacityWidget().opacity, 1.0);

      // Advance past autoHideDelay -> fades out while playing.
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 220));
      expect(opacityWidget().opacity, 0.0);

      // Hover stage -> reveals controls again (before 300ms re-hide).
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: const Offset(200, 200));
      await tester.pump();
      await gesture.moveTo(const Offset(240, 220));
      await tester.pump(const Duration(milliseconds: 220));
      expect(opacityWidget().opacity, 1.0);
      await gesture.removePointer();

      // Pause via Space -> keeps controls visible and flushes heartbeat.
      await player.seekTo(const Duration(seconds: 45));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(milliseconds: 250));
      expect(player.currentState.isPlaying, isFalse);
      expect(opacityWidget().opacity, 1.0);
      expect(
        api.heartbeats.any((h) => h.playedTimeSeconds == 45),
        isTrue,
      );
    });
  });
}
