import 'package:dio/dio.dart';

import '../../models/content_ecosystem.dart';
import '../../models/video_detail.dart';
import '../../models/video_interaction.dart';
import '../../models/video_item.dart';
import '../bili_api_service.dart';
import '../bili_endpoints.dart';
import '../omni_http_client.dart';

/// Modular P2 content ecosystem APIs: Popular/Rank/Weekly/Precious,
/// Search+, Rich Dynamics, PGC Bangumi, and Live Rooms.
abstract interface class BiliContentEcosystemApi {
  // --- Popular / Rank / Weekly / Precious ---
  Future<ApiResult<List<OmniVideoItem>>> fetchPopularVideos({
    int page = 1,
    int pageSize = 20,
  });

  Future<ApiResult<List<OmniVideoItem>>> fetchRankingVideos({int rid = 0});

  Future<ApiResult<List<OmniWeeklySeriesItem>>> fetchWeeklySeriesList();

  Future<ApiResult<List<OmniVideoItem>>> fetchWeeklySeriesVideos(int number);

  Future<ApiResult<List<OmniVideoItem>>> fetchPreciousVideos();

  // --- Search+ ---
  Future<ApiResult<List<OmniHotSearchWord>>> fetchHotSearchWords();

  Future<ApiResult<List<OmniVideoItem>>> searchVideosFiltered({
    required String keyword,
    int page = 1,
    OmniSearchOrder order = OmniSearchOrder.totalrank,
    OmniSearchDuration duration = OmniSearchDuration.all,
  });

  Future<ApiResult<List<OmniSearchPgcItem>>> searchPgc({
    required String keyword,
    int page = 1,
  });

  Future<ApiResult<List<OmniSearchLiveItem>>> searchLiveRooms({
    required String keyword,
    int page = 1,
  });

  Future<ApiResult<List<OmniSearchArticleItem>>> searchArticles({
    required String keyword,
    int page = 1,
  });

  // --- Rich Dynamics ---
  Future<ApiResult<List<OmniDynamicItem>>> fetchRichDynamics({
    String type = 'all',
    String? offset,
  });

  Future<ApiResult<OmniDynamicItem>> fetchDynamicDetail(String dynamicId);

  Future<ApiResult<bool>> thumbDynamic({
    required String dynamicId,
    required bool like,
  });

  Future<ApiResult<OmniCommentPage>> fetchTypedComments({
    required int oid,
    required int type,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  });

  Future<ApiResult<OmniCommentItem>> addTypedComment({
    required int oid,
    required int type,
    required String message,
    int? rootRpid,
    int? parentRpid,
  });

  // --- PGC ---
  Future<ApiResult<List<OmniPgcCardItem>>> fetchPgcIndex({
    int seasonType = 1,
    int page = 1,
  });

  Future<ApiResult<List<OmniPgcTimelineDay>>> fetchPgcTimeline({
    int types = 1,
  });

  Future<ApiResult<List<OmniPgcCardItem>>> fetchMyFollowPgc({
    required int mid,
    int type = 1,
    int page = 1,
  });

  Future<ApiResult<OmniPgcSeasonDetail>> fetchPgcSeasonDetail({
    int? seasonId,
    int? epId,
  });

  Future<ApiResult<bool>> followPgcSeason({
    required int seasonId,
    required bool follow,
  });

  Future<ApiResult<OmniPlayUrlData>> fetchPgcPlayUrl({
    required int epId,
    required int cid,
    int qn = 80,
  });

  // --- Live ---
  Future<ApiResult<List<OmniLiveRoomCard>>> fetchFollowingLiveRooms({
    int page = 1,
  });

  Future<ApiResult<List<OmniLiveRoomCard>>> fetchRecommendLiveRooms({
    int page = 1,
    int parentAreaId = 0,
    int areaId = 0,
  });

  Future<ApiResult<List<OmniLiveArea>>> fetchLiveAreas();

  Future<ApiResult<OmniLiveRoomInfo>> fetchLiveRoomInfo(int roomId);

  Future<ApiResult<OmniLivePlayStream>> fetchLivePlayUrl({
    required int roomId,
    int qn = 10000,
  });

  Future<ApiResult<OmniLiveDanmakuToken>> fetchLiveDanmakuToken(int roomId);

  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveDanmakuHistory(
    int roomId,
  );

  Future<ApiResult<bool>> sendLiveDanmaku({
    required int roomId,
    required String msg,
  });
}

/// Safe extension on [BiliApiService] keeping existing test fakes compatible.
extension BiliApiServiceContentEcosystemExt on BiliApiService {
  Future<ApiResult<List<OmniVideoItem>>> fetchPopularVideos({
    int page = 1,
    int pageSize = 20,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchPopularVideos(
        page: page,
        pageSize: pageSize,
      );
    }
    return Future<ApiResult<List<OmniVideoItem>>>.value(
      const ApiSuccess(<OmniVideoItem>[]),
    );
  }

  Future<ApiResult<List<OmniVideoItem>>> fetchRankingVideos({int rid = 0}) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchRankingVideos(rid: rid);
    }
    return Future<ApiResult<List<OmniVideoItem>>>.value(
      const ApiSuccess(<OmniVideoItem>[]),
    );
  }

  Future<ApiResult<List<OmniWeeklySeriesItem>>> fetchWeeklySeriesList() {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchWeeklySeriesList();
    }
    return Future<ApiResult<List<OmniWeeklySeriesItem>>>.value(
      const ApiSuccess(<OmniWeeklySeriesItem>[]),
    );
  }

  Future<ApiResult<List<OmniVideoItem>>> fetchWeeklySeriesVideos(int number) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchWeeklySeriesVideos(number);
    }
    return Future<ApiResult<List<OmniVideoItem>>>.value(
      const ApiSuccess(<OmniVideoItem>[]),
    );
  }

  Future<ApiResult<List<OmniVideoItem>>> fetchPreciousVideos() {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchPreciousVideos();
    }
    return Future<ApiResult<List<OmniVideoItem>>>.value(
      const ApiSuccess(<OmniVideoItem>[]),
    );
  }

  Future<ApiResult<List<OmniHotSearchWord>>> fetchHotSearchWords() {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchHotSearchWords();
    }
    return Future<ApiResult<List<OmniHotSearchWord>>>.value(
      const ApiSuccess(<OmniHotSearchWord>[]),
    );
  }

  Future<ApiResult<List<OmniVideoItem>>> searchVideosFiltered({
    required String keyword,
    int page = 1,
    OmniSearchOrder order = OmniSearchOrder.totalrank,
    OmniSearchDuration duration = OmniSearchDuration.all,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).searchVideosFiltered(
        keyword: keyword,
        page: page,
        order: order,
        duration: duration,
      );
    }
    return searchVideos(keyword: keyword, page: page);
  }

  Future<ApiResult<List<OmniSearchPgcItem>>> searchPgc({
    required String keyword,
    int page = 1,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).searchPgc(
        keyword: keyword,
        page: page,
      );
    }
    return Future<ApiResult<List<OmniSearchPgcItem>>>.value(
      const ApiSuccess(<OmniSearchPgcItem>[]),
    );
  }

  Future<ApiResult<List<OmniSearchLiveItem>>> searchLiveRooms({
    required String keyword,
    int page = 1,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).searchLiveRooms(
        keyword: keyword,
        page: page,
      );
    }
    return Future<ApiResult<List<OmniSearchLiveItem>>>.value(
      const ApiSuccess(<OmniSearchLiveItem>[]),
    );
  }

  Future<ApiResult<List<OmniSearchArticleItem>>> searchArticles({
    required String keyword,
    int page = 1,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).searchArticles(
        keyword: keyword,
        page: page,
      );
    }
    return Future<ApiResult<List<OmniSearchArticleItem>>>.value(
      const ApiSuccess(<OmniSearchArticleItem>[]),
    );
  }

  Future<ApiResult<List<OmniDynamicItem>>> fetchRichDynamics({
    String type = 'all',
    String? offset,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchRichDynamics(
        type: type,
        offset: offset,
      );
    }
    return Future<ApiResult<List<OmniDynamicItem>>>.value(
      const ApiSuccess(<OmniDynamicItem>[]),
    );
  }

  Future<ApiResult<OmniDynamicItem>> fetchDynamicDetail(String dynamicId) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchDynamicDetail(dynamicId);
    }
    return Future<ApiResult<OmniDynamicItem>>.value(
      const ApiFailure('当前接口未实现动态详情'),
    );
  }

  Future<ApiResult<bool>> thumbDynamic({
    required String dynamicId,
    required bool like,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).thumbDynamic(
        dynamicId: dynamicId,
        like: like,
      );
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<OmniCommentPage>> fetchTypedComments({
    required int oid,
    required int type,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchTypedComments(
        oid: oid,
        type: type,
        sort: sort,
        nextOffset: nextOffset,
      );
    }
    return fetchComments(aid: oid, sort: sort, nextOffset: nextOffset);
  }

  Future<ApiResult<OmniCommentItem>> addTypedComment({
    required int oid,
    required int type,
    required String message,
    int? rootRpid,
    int? parentRpid,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).addTypedComment(
        oid: oid,
        type: type,
        message: message,
        rootRpid: rootRpid,
        parentRpid: parentRpid,
      );
    }
    return addComment(
      aid: oid,
      message: message,
      rootRpid: rootRpid,
      parentRpid: parentRpid,
    );
  }

  Future<ApiResult<List<OmniPgcCardItem>>> fetchPgcIndex({
    int seasonType = 1,
    int page = 1,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchPgcIndex(
        seasonType: seasonType,
        page: page,
      );
    }
    return Future<ApiResult<List<OmniPgcCardItem>>>.value(
      const ApiSuccess(<OmniPgcCardItem>[]),
    );
  }

  Future<ApiResult<List<OmniPgcTimelineDay>>> fetchPgcTimeline({
    int types = 1,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchPgcTimeline(types: types);
    }
    return Future<ApiResult<List<OmniPgcTimelineDay>>>.value(
      const ApiSuccess(<OmniPgcTimelineDay>[]),
    );
  }

  Future<ApiResult<List<OmniPgcCardItem>>> fetchMyFollowPgc({
    required int mid,
    int type = 1,
    int page = 1,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchMyFollowPgc(
        mid: mid,
        type: type,
        page: page,
      );
    }
    return Future<ApiResult<List<OmniPgcCardItem>>>.value(
      const ApiSuccess(<OmniPgcCardItem>[]),
    );
  }

  Future<ApiResult<OmniPgcSeasonDetail>> fetchPgcSeasonDetail({
    int? seasonId,
    int? epId,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchPgcSeasonDetail(
        seasonId: seasonId,
        epId: epId,
      );
    }
    return Future<ApiResult<OmniPgcSeasonDetail>>.value(
      const ApiFailure('当前接口未实现番剧详情'),
    );
  }

  Future<ApiResult<bool>> followPgcSeason({
    required int seasonId,
    required bool follow,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).followPgcSeason(
        seasonId: seasonId,
        follow: follow,
      );
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<OmniPlayUrlData>> fetchPgcPlayUrl({
    required int epId,
    required int cid,
    int qn = 80,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchPgcPlayUrl(
        epId: epId,
        cid: cid,
        qn: qn,
      );
    }
    return Future<ApiResult<OmniPlayUrlData>>.value(
      const ApiFailure('当前接口未实现番剧播放地址'),
    );
  }

  Future<ApiResult<List<OmniLiveRoomCard>>> fetchFollowingLiveRooms({
    int page = 1,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi)
          .fetchFollowingLiveRooms(page: page);
    }
    return Future<ApiResult<List<OmniLiveRoomCard>>>.value(
      const ApiSuccess(<OmniLiveRoomCard>[]),
    );
  }

  Future<ApiResult<List<OmniLiveRoomCard>>> fetchRecommendLiveRooms({
    int page = 1,
    int parentAreaId = 0,
    int areaId = 0,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchRecommendLiveRooms(
        page: page,
        parentAreaId: parentAreaId,
        areaId: areaId,
      );
    }
    return Future<ApiResult<List<OmniLiveRoomCard>>>.value(
      const ApiSuccess(<OmniLiveRoomCard>[]),
    );
  }

  Future<ApiResult<List<OmniLiveArea>>> fetchLiveAreas() {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchLiveAreas();
    }
    return Future<ApiResult<List<OmniLiveArea>>>.value(
      const ApiSuccess(<OmniLiveArea>[]),
    );
  }

  Future<ApiResult<OmniLiveRoomInfo>> fetchLiveRoomInfo(int roomId) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchLiveRoomInfo(roomId);
    }
    return Future<ApiResult<OmniLiveRoomInfo>>.value(
      const ApiFailure('当前接口未实现直播间详情'),
    );
  }

  Future<ApiResult<OmniLivePlayStream>> fetchLivePlayUrl({
    required int roomId,
    int qn = 10000,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchLivePlayUrl(
        roomId: roomId,
        qn: qn,
      );
    }
    return Future<ApiResult<OmniLivePlayStream>>.value(
      const ApiFailure('当前接口未实现直播流地址'),
    );
  }

  Future<ApiResult<OmniLiveDanmakuToken>> fetchLiveDanmakuToken(int roomId) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).fetchLiveDanmakuToken(roomId);
    }
    return Future<ApiResult<OmniLiveDanmakuToken>>.value(
      const ApiSuccess(OmniLiveDanmakuToken(token: '')),
    );
  }

  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveDanmakuHistory(
    int roomId,
  ) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi)
          .fetchLiveDanmakuHistory(roomId);
    }
    return Future<ApiResult<List<OmniLiveChatMessage>>>.value(
      const ApiSuccess(<OmniLiveChatMessage>[]),
    );
  }

  Future<ApiResult<bool>> sendLiveDanmaku({
    required int roomId,
    required String msg,
  }) {
    if (this is BiliContentEcosystemApi) {
      return (this as BiliContentEcosystemApi).sendLiveDanmaku(
        roomId: roomId,
        msg: msg,
      );
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }
}

/// Helper implementing [BiliContentEcosystemApi] using [OmniHttpClient].
class BiliContentEcosystemApiHelper implements BiliContentEcosystemApi {
  final OmniHttpClient _client;

  BiliContentEcosystemApiHelper(this._client);

  String _requireCsrf() => _client.cookieStore.csrf;

  bool _isAuthCode(int? code) => code == -101 || code == -111 || code == -403;

  Future<ApiResult<T>> _guarded<T>(
    String fallbackMsg,
    Future<ApiResult<T>> Function() run,
  ) async {
    try {
      return await run();
    } on DioException catch (e) {
      return ApiFailure('$fallbackMsg: ${e.message ?? e.type.name}');
    } catch (e) {
      return ApiFailure('$fallbackMsg: $e');
    }
  }

  List<OmniVideoItem> _parseArchiveList(List<dynamic> raw) {
    return raw
        .whereType<Map<String, dynamic>>()
        .map(OmniVideoItem.fromRelatedJson)
        .where((e) => e.bvid.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchPopularVideos({
    int page = 1,
    int pageSize = 20,
  }) =>
      _guarded('获取热门视频失败', () async {
        final params = await _client.wbiSigner.sign(<String, Object?>{
          'pn': page,
          'ps': pageSize,
          'web_location': 333.934,
        });
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.popular,
          queryParameters: params,
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取热门视频失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取热门视频失败').toString(),
            code: code,
          );
        }
        final data = body['data'] as Map<String, dynamic>? ?? const {};
        final list = data['list'] as List<dynamic>? ?? const [];
        final items = _parseArchiveList(list);
        final noMore = data['no_more'] == true;
        return ApiSuccess(
          items,
          nextCursor: '${page + 1}',
          hasMore: !noMore && items.isNotEmpty,
        );
      });

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRankingVideos({int rid = 0}) =>
      _guarded('获取排行榜失败', () async {
        final params = await _client.wbiSigner.sign(<String, Object?>{
          'rid': rid,
          'type': 'all',
        });
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.rankingV2,
          queryParameters: params,
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取排行榜失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取排行榜失败').toString(),
            code: code,
          );
        }
        final data = body['data'] as Map<String, dynamic>? ?? const {};
        final list = data['list'] as List<dynamic>? ?? const [];
        return ApiSuccess(_parseArchiveList(list), hasMore: false);
      });

  @override
  Future<ApiResult<List<OmniWeeklySeriesItem>>> fetchWeeklySeriesList() =>
      _guarded('获取每周必看期数失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.popularSeriesList,
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取每周必看期数失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取每周必看期数失败').toString(),
            code: code,
          );
        }
        final list = body['data']?['list'] as List<dynamic>? ?? const [];
        final items = list
            .whereType<Map<String, dynamic>>()
            .map(OmniWeeklySeriesItem.fromJson)
            .where((e) => e.number > 0)
            .toList(growable: false);
        return ApiSuccess(items);
      });

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchWeeklySeriesVideos(int number) =>
      _guarded('获取每周必看内容失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.popularSeriesOne,
          queryParameters: <String, Object?>{'number': number},
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取每周必看内容失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取每周必看内容失败').toString(),
            code: code,
          );
        }
        final list = body['data']?['list'] as List<dynamic>? ?? const [];
        return ApiSuccess(_parseArchiveList(list), hasMore: false);
      });

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchPreciousVideos() =>
      _guarded('获取入站必刷失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.popularPrecious,
          queryParameters: const <String, Object?>{'page_size': 100, 'page': 1},
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取入站必刷失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取入站必刷失败').toString(),
            code: code,
          );
        }
        final list = body['data']?['list'] as List<dynamic>? ?? const [];
        return ApiSuccess(_parseArchiveList(list), hasMore: false);
      });

  @override
  Future<ApiResult<List<OmniHotSearchWord>>> fetchHotSearchWords() =>
      _guarded('获取热搜失败', () async {
        final params = await _client.wbiSigner.sign(
          const <String, Object?>{'limit': 20},
        );
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.hotSearchList,
          queryParameters: params,
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取热搜失败');
        final list = (body['data']?['trending']?['list'] as List<dynamic>?) ??
            (body['list'] as List<dynamic>? ?? const []);
        final words = list
            .whereType<Map<String, dynamic>>()
            .map(OmniHotSearchWord.fromJson)
            .where((e) => e.keyword.isNotEmpty)
            .toList(growable: false);
        return ApiSuccess(words);
      });

  Future<ApiResult<List<T>>> _searchTypeRaw<T>({
    required String searchType,
    required String keyword,
    required int page,
    required T Function(Map<String, dynamic>) mapper,
    Map<String, Object?> extraParams = const <String, Object?>{},
  }) =>
      _guarded('搜索失败', () async {
        final params = await _client.wbiSigner.sign(<String, Object?>{
          'search_type': searchType,
          'keyword': keyword,
          'page': page,
          'page_size': 20,
          'platform': 'pc',
          ...extraParams,
        });
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.searchByType,
          queryParameters: params,
        );
        final body = res.data;
        if (body == null) return const ApiFailure('搜索失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure((body['message'] ?? '搜索失败').toString(), code: code);
        }
        final data = body['data'] as Map<String, dynamic>? ?? const {};
        final raw = data['result'] as List<dynamic>? ?? const [];
        final items =
            raw.whereType<Map<String, dynamic>>().map(mapper).toList(growable: false);
        final numPages = (data['numPages'] as num?)?.toInt() ?? 1;
        return ApiSuccess(
          items,
          nextCursor: '${page + 1}',
          hasMore: page < numPages && items.isNotEmpty,
        );
      });

  @override
  Future<ApiResult<List<OmniVideoItem>>> searchVideosFiltered({
    required String keyword,
    int page = 1,
    OmniSearchOrder order = OmniSearchOrder.totalrank,
    OmniSearchDuration duration = OmniSearchDuration.all,
  }) =>
      _searchTypeRaw<OmniVideoItem>(
        searchType: 'video',
        keyword: keyword,
        page: page,
        extraParams: <String, Object?>{
          'order': order.paramValue,
          if (duration != OmniSearchDuration.all) 'duration': duration.paramValue,
        },
        mapper: OmniVideoItem.fromSearchVideoJson,
      );

  @override
  Future<ApiResult<List<OmniSearchPgcItem>>> searchPgc({
    required String keyword,
    int page = 1,
  }) =>
      _searchTypeRaw<OmniSearchPgcItem>(
        searchType: 'media_bangumi',
        keyword: keyword,
        page: page,
        mapper: OmniSearchPgcItem.fromJson,
      );

  @override
  Future<ApiResult<List<OmniSearchLiveItem>>> searchLiveRooms({
    required String keyword,
    int page = 1,
  }) =>
      _searchTypeRaw<OmniSearchLiveItem>(
        searchType: 'live_room',
        keyword: keyword,
        page: page,
        mapper: OmniSearchLiveItem.fromJson,
      );

  @override
  Future<ApiResult<List<OmniSearchArticleItem>>> searchArticles({
    required String keyword,
    int page = 1,
  }) =>
      _searchTypeRaw<OmniSearchArticleItem>(
        searchType: 'article',
        keyword: keyword,
        page: page,
        mapper: OmniSearchArticleItem.fromJson,
      );

  @override
  Future<ApiResult<List<OmniDynamicItem>>> fetchRichDynamics({
    String type = 'all',
    String? offset,
  }) =>
      _guarded('获取动态失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.followDynamic,
          queryParameters: <String, Object?>{
            'type': type,
            'timezone_offset': '-480',
            'features': 'itemOpusStyle',
            if (offset == null || offset.isEmpty) 'page': 1,
            if (offset != null && offset.isNotEmpty) 'offset': offset,
          },
          options: Options(headers: const {'Cache-Control': 'no-cache'}),
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取动态失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取动态失败').toString(),
            code: code,
            requiresLogin: _isAuthCode(code),
          );
        }
        final data = body['data'] as Map<String, dynamic>? ?? const {};
        final rawItems = data['items'] as List<dynamic>? ?? const [];
        final items = rawItems
            .whereType<Map<String, dynamic>>()
            .map(OmniDynamicItem.fromWebJson)
            .where((e) => e.id.isNotEmpty)
            .toList(growable: false);
        final nextOffset = (data['offset'] ?? '').toString();
        final hasMore = data['has_more'] == true && nextOffset.isNotEmpty;
        return ApiSuccess(items, nextCursor: nextOffset, hasMore: hasMore);
      });

  @override
  Future<ApiResult<OmniDynamicItem>> fetchDynamicDetail(String dynamicId) =>
      _guarded('获取动态详情失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.dynamicDetail,
          queryParameters: <String, Object?>{
            'id': dynamicId,
            'timezone_offset': '-480',
            'features': 'itemOpusStyle',
          },
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取动态详情失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取动态详情失败').toString(),
            code: code,
          );
        }
        final item = body['data']?['item'];
        if (item is! Map<String, dynamic>) {
          return const ApiFailure('动态数据为空');
        }
        return ApiSuccess(OmniDynamicItem.fromWebJson(item));
      });

  @override
  Future<ApiResult<bool>> thumbDynamic({
    required String dynamicId,
    required bool like,
  }) =>
      _guarded('动态点赞失败', () async {
        final csrf = _requireCsrf();
        if (csrf.isEmpty) {
          return const ApiFailure('请先登录后点赞', requiresLogin: true);
        }
        final res = await _client.dio.post<Map<String, dynamic>>(
          BiliEndpoints.dynamicThumb,
          queryParameters: <String, Object?>{'csrf': csrf},
          data: <String, Object?>{
            'dyn_id_str': dynamicId,
            'up': like ? 1 : 2,
          },
        );
        final body = res.data;
        final code = (body?['code'] as num?)?.toInt();
        if (code == 0) return const ApiSuccess(true);
        return ApiFailure(
          (body?['message'] ?? '动态点赞失败').toString(),
          code: code,
          requiresLogin: _isAuthCode(code),
        );
      });

  @override
  Future<ApiResult<OmniCommentPage>> fetchTypedComments({
    required int oid,
    required int type,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) =>
      _guarded('获取评论失败', () async {
        final paginationStr =
            '{"offset":"${nextOffset.replaceAll('"', '\\"')}"}';
        final params = await _client.wbiSigner.sign(<String, Object?>{
          'oid': oid,
          'type': type,
          'mode': sort == CommentSortMode.hot ? 3 : 2,
          'pagination_str': paginationStr,
          'plat': 1,
          'web_location': 1315875,
        });
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.replyMain,
          queryParameters: params,
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取评论失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取评论失败').toString(),
            code: code,
          );
        }
        final data = body['data'] as Map<String, dynamic>? ?? const {};
        final cursor = data['cursor'] as Map<String, dynamic>? ?? const {};
        final pagination =
            cursor['pagination_reply'] as Map<String, dynamic>? ?? const {};
        final totalCount = (cursor['all_count'] as num?)?.toInt() ?? 0;
        final isEnd = cursor['is_end'] == true;
        final nextCursor = (pagination['next_offset'] ?? '').toString();
        final rawReplies = data['replies'] as List<dynamic>? ?? const [];
        final items = rawReplies
            .whereType<Map<String, dynamic>>()
            .map(OmniCommentItem.fromJson)
            .toList(growable: false);
        return ApiSuccess(
          OmniCommentPage(
            items: items,
            totalCount: totalCount,
            nextOffset: nextCursor,
            hasMore: !isEnd && nextCursor.isNotEmpty,
          ),
        );
      });

  @override
  Future<ApiResult<OmniCommentItem>> addTypedComment({
    required int oid,
    required int type,
    required String message,
    int? rootRpid,
    int? parentRpid,
  }) =>
      _guarded('发表评论失败', () async {
        final csrf = _requireCsrf();
        if (csrf.isEmpty) {
          return const ApiFailure('请先登录后发表评论', requiresLogin: true);
        }
        final res = await _client.dio.post<Map<String, dynamic>>(
          BiliEndpoints.replyAdd,
          data: <String, Object?>{
            'oid': oid,
            'type': type,
            'message': message,
            'plat': 1,
            'root': ?rootRpid,
            'parent': ?parentRpid,
            'csrf': csrf,
          },
          options: Options(contentType: Headers.formUrlEncodedContentType),
        );
        final body = res.data;
        final code = (body?['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body?['message'] ?? '发表评论失败').toString(),
            code: code,
            requiresLogin: _isAuthCode(code),
          );
        }
        final reply = body?['data']?['reply'] as Map<String, dynamic>? ?? const {};
        return ApiSuccess(OmniCommentItem.fromJson(reply));
      });

  @override
  Future<ApiResult<List<OmniPgcCardItem>>> fetchPgcIndex({
    int seasonType = 1,
    int page = 1,
  }) =>
      _guarded('获取番剧索引失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.pgcIndexResult,
          queryParameters: <String, Object?>{
            'season_type': seasonType,
            'type': 1,
            'order': 3,
            'sort': 0,
            'page': page,
            'pagesize': 21,
          },
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取番剧索引失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取番剧索引失败').toString(),
            code: code,
          );
        }
        final data = body['data'] as Map<String, dynamic>? ?? const {};
        final list = data['list'] as List<dynamic>? ?? const [];
        final items = list
            .whereType<Map<String, dynamic>>()
            .map(OmniPgcCardItem.fromJson)
            .where((e) => e.seasonId > 0)
            .toList(growable: false);
        final hasNext = (data['has_next'] as num?)?.toInt() == 1;
        return ApiSuccess(items, nextCursor: '${page + 1}', hasMore: hasNext);
      });

  @override
  Future<ApiResult<List<OmniPgcTimelineDay>>> fetchPgcTimeline({
    int types = 1,
  }) =>
      _guarded('获取新番时间表失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.pgcTimeline,
          queryParameters: <String, Object?>{
            'types': types,
            'before': 3,
            'after': 3,
          },
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取新番时间表失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取新番时间表失败').toString(),
            code: code,
          );
        }
        final list = body['result'] as List<dynamic>? ?? const [];
        final days = list
            .whereType<Map<String, dynamic>>()
            .map(OmniPgcTimelineDay.fromJson)
            .toList(growable: false);
        return ApiSuccess(days);
      });

  @override
  Future<ApiResult<List<OmniPgcCardItem>>> fetchMyFollowPgc({
    required int mid,
    int type = 1,
    int page = 1,
  }) =>
      _guarded('获取我的追番失败', () async {
        if (mid <= 0) {
          return const ApiFailure('请先登录后查看追番', requiresLogin: true);
        }
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.pgcFollowList,
          queryParameters: <String, Object?>{
            'vmid': mid,
            'type': type,
            'pn': page,
            'ps': 20,
          },
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取我的追番失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取我的追番失败').toString(),
            code: code,
            requiresLogin: _isAuthCode(code),
          );
        }
        final data = body['data'] as Map<String, dynamic>? ?? const {};
        final list = data['list'] as List<dynamic>? ?? const [];
        final items = list
            .whereType<Map<String, dynamic>>()
            .map(OmniPgcCardItem.fromJson)
            .where((e) => e.seasonId > 0)
            .toList(growable: false);
        final total = (data['total'] as num?)?.toInt() ?? 0;
        return ApiSuccess(
          items,
          nextCursor: '${page + 1}',
          hasMore: page * 20 < total,
        );
      });

  @override
  Future<ApiResult<OmniPgcSeasonDetail>> fetchPgcSeasonDetail({
    int? seasonId,
    int? epId,
  }) =>
      _guarded('获取番剧详情失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.pgcSeasonDetail,
          queryParameters: <String, Object?>{
            if (seasonId != null && seasonId > 0) 'season_id': seasonId,
            if (epId != null && epId > 0) 'ep_id': epId,
          },
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取番剧详情失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取番剧详情失败').toString(),
            code: code,
          );
        }
        final result = body['result'];
        if (result is! Map<String, dynamic>) {
          return const ApiFailure('番剧详情为空');
        }
        return ApiSuccess(OmniPgcSeasonDetail.fromJson(result));
      });

  @override
  Future<ApiResult<bool>> followPgcSeason({
    required int seasonId,
    required bool follow,
  }) =>
      _guarded('追番操作失败', () async {
        final csrf = _requireCsrf();
        if (csrf.isEmpty) {
          return const ApiFailure('请先登录后追番', requiresLogin: true);
        }
        final res = await _client.dio.post<Map<String, dynamic>>(
          follow ? BiliEndpoints.pgcFollowAdd : BiliEndpoints.pgcFollowDel,
          data: <String, Object?>{
            'season_id': seasonId,
            'csrf': csrf,
          },
          options: Options(contentType: Headers.formUrlEncodedContentType),
        );
        final body = res.data;
        final code = (body?['code'] as num?)?.toInt();
        if (code == 0) return const ApiSuccess(true);
        return ApiFailure(
          (body?['message'] ?? '追番操作失败').toString(),
          code: code,
          requiresLogin: _isAuthCode(code),
        );
      });

  @override
  Future<ApiResult<OmniPlayUrlData>> fetchPgcPlayUrl({
    required int epId,
    required int cid,
    int qn = 80,
  }) =>
      _guarded('获取番剧播放地址失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.pgcPlayUrl,
          queryParameters: <String, Object?>{
            'ep_id': epId,
            'cid': cid,
            'qn': qn,
            'fnval': 4048,
            'fnver': 0,
            'fourk': 1,
            'support_multi_audio': true,
          },
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取番剧播放地址失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取番剧播放地址失败').toString(),
            code: code,
          );
        }
        final result = body['result'] as Map<String, dynamic>? ?? const {};
        final videoInfo =
            result['video_info'] as Map<String, dynamic>? ?? result;
        return ApiSuccess(OmniPlayUrlData.fromJson(videoInfo));
      });

  static Options _liveOptions() => Options(
        headers: const <String, Object?>{
          'Referer': BiliEndpoints.liveReferer,
          'Origin': 'https://live.bilibili.com',
        },
      );

  List<OmniLiveRoomCard> _parseLiveRoomList(dynamic rawList) {
    if (rawList is! List) return const <OmniLiveRoomCard>[];
    return rawList
        .whereType<Map<String, dynamic>>()
        .map(OmniLiveRoomCard.fromJson)
        .where((e) => e.roomId > 0)
        .toList(growable: false);
  }

  @override
  Future<ApiResult<List<OmniLiveRoomCard>>> fetchFollowingLiveRooms({
    int page = 1,
  }) =>
      _guarded('获取关注开播列表失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.liveFollowing,
          queryParameters: <String, Object?>{
            'page': page,
            'page_size': 20,
            'ignoreRecord': 1,
            'hit_ab': true,
          },
          options: _liveOptions(),
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取关注开播列表失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取关注开播列表失败').toString(),
            code: code,
            requiresLogin: _isAuthCode(code),
          );
        }
        final list = body['data']?['list'] as List<dynamic>? ?? const [];
        final rooms = list
            .whereType<Map<String, dynamic>>()
            .map(OmniLiveRoomCard.fromJson)
            .where((e) => e.roomId > 0 && e.isLive)
            .toList(growable: false);
        return ApiSuccess(rooms);
      });

  @override
  Future<ApiResult<List<OmniLiveRoomCard>>> fetchRecommendLiveRooms({
    int page = 1,
    int parentAreaId = 0,
    int areaId = 0,
  }) =>
      _guarded('获取直播列表失败', () async {
        final useArea = parentAreaId > 0 || areaId > 0;
        final liveOpts = _liveOptions();
        if (useArea) {
          final v3Res = await _client.dio.get<Map<String, dynamic>>(
            BiliEndpoints.liveAreaRoomListV3,
            queryParameters: <String, Object?>{
              'platform': 'web',
              'parent_area_id': parentAreaId,
              if (areaId > 0) 'area_id': areaId,
              'page': page,
              'page_size': 20,
              'sort_type': 'online',
            },
            options: liveOpts,
          );
          final v3Body = v3Res.data;
          final v3Code = (v3Body?['code'] as num?)?.toInt();
          if (v3Code == 0) {
            final rooms = _parseLiveRoomList(v3Body?['data']?['list']);
            return ApiSuccess(
              rooms,
              nextCursor: '${page + 1}',
              hasMore: rooms.length >= 20,
            );
          }

          final signedParams = await _client.wbiSigner.sign(<String, Object?>{
            'platform': 'web',
            'parent_area_id': parentAreaId,
            if (areaId > 0) 'area_id': areaId,
            'page': page,
            'page_size': 20,
            'web_location': 444.43,
          });
          final fallbackRes = await _client.dio.get<Map<String, dynamic>>(
            BiliEndpoints.liveAreaRooms,
            queryParameters: signedParams,
            options: liveOpts,
          );
          final fbBody = fallbackRes.data;
          if (fbBody == null) return const ApiFailure('获取直播列表失败');
          final fbCode = (fbBody['code'] as num?)?.toInt();
          if (fbCode != 0) {
            return ApiFailure(
              (fbBody['message'] ?? '获取直播列表失败').toString(),
              code: fbCode,
            );
          }
          final rooms = _parseLiveRoomList(fbBody['data']?['list']);
          return ApiSuccess(
            rooms,
            nextCursor: '${page + 1}',
            hasMore: rooms.length >= 20,
          );
        }

        final recEndpoint = page <= 1
            ? BiliEndpoints.liveWebMainList
            : BiliEndpoints.liveMoreRecommend;
        final res = await _client.dio.get<Map<String, dynamic>>(
          recEndpoint,
          queryParameters: <String, Object?>{
            'platform': 'web',
            'page': page,
          },
          options: liveOpts,
        );
        final body = res.data;
        final code = (body?['code'] as num?)?.toInt();
        if (code == 0) {
          final data = body?['data'] as Map<String, dynamic>? ?? const {};
          final rawList = data['recommend_room_list'] ?? data['list'];
          final rooms = _parseLiveRoomList(rawList);
          if (rooms.isNotEmpty) {
            return ApiSuccess(
              rooms,
              nextCursor: '${page + 1}',
              hasMore: true,
            );
          }
        }

        final fallbackRes = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.liveAreaRoomListV3,
          queryParameters: <String, Object?>{
            'platform': 'web',
            'parent_area_id': 0,
            'page': page,
            'page_size': 20,
            'sort_type': 'online',
          },
          options: liveOpts,
        );
        final fbBody = fallbackRes.data;
        if (fbBody == null) return const ApiFailure('获取直播列表失败');
        final fbCode = (fbBody['code'] as num?)?.toInt();
        if (fbCode != 0) {
          return ApiFailure(
            (fbBody['message'] ?? body?['message'] ?? '获取直播列表失败').toString(),
            code: fbCode,
          );
        }
        final rooms = _parseLiveRoomList(fbBody['data']?['list']);
        return ApiSuccess(
          rooms,
          nextCursor: '${page + 1}',
          hasMore: rooms.length >= 20,
        );
      });

  @override
  Future<ApiResult<List<OmniLiveArea>>> fetchLiveAreas() =>
      _guarded('获取直播分区失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.liveAreaList,
          options: _liveOptions(),
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取直播分区失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取直播分区失败').toString(),
            code: code,
          );
        }
        final raw = body['data'] as List<dynamic>? ?? const [];
        final areas = <OmniLiveArea>[];
        for (final parent in raw.whereType<Map<String, dynamic>>()) {
          final id = (parent['id'] as num?)?.toInt() ?? 0;
          final name = (parent['name'] ?? '').toString().trim();
          if (id > 0 && name.isNotEmpty) {
            areas.add(OmniLiveArea(id: id, parentId: id, name: name));
          }
        }
        return ApiSuccess(areas);
      });

  @override
  Future<ApiResult<OmniLiveRoomInfo>> fetchLiveRoomInfo(int roomId) =>
      _guarded('获取直播间信息失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.liveRoomInfoH5,
          queryParameters: <String, Object?>{'room_id': roomId},
          options: _liveOptions(),
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取直播间信息失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取直播间信息失败').toString(),
            code: code,
          );
        }
        final data = body['data'];
        if (data is! Map<String, dynamic>) {
          return const ApiFailure('直播间信息为空');
        }
        var info = OmniLiveRoomInfo.fromH5Json(data);
        if (info.uid > 0 && info.roomId > 0) {
          try {
            final rankRes = await _client.dio.get<Map<String, dynamic>>(
              BiliEndpoints.liveOnlineGoldRank,
              queryParameters: <String, Object?>{
                'ruid': info.uid,
                'roomId': info.roomId,
                'page': 1,
                'pageSize': 1,
              },
              options: _liveOptions().copyWith(
                receiveTimeout: const Duration(seconds: 3),
              ),
            );
            final rankBody = rankRes.data;
            if (rankBody != null && (rankBody['code'] as num?)?.toInt() == 0) {
              final rankData = rankBody['data'];
              if (rankData is Map<String, dynamic>) {
                final onlineNum =
                    (rankData['onlineNum'] as num?)?.toInt() ??
                    (rankData['count'] as num?)?.toInt() ??
                    0;
                if (onlineNum > 0) {
                  info = info.copyWith(realOnlineCount: onlineNum);
                }
              }
            }
          } catch (_) {}
        }
        return ApiSuccess(info);
      });

  @override
  Future<ApiResult<OmniLivePlayStream>> fetchLivePlayUrl({
    required int roomId,
    int qn = 10000,
  }) =>
      _guarded('获取直播流失败', () async {
        final params = await _client.wbiSigner.sign(<String, Object?>{
          'room_id': roomId,
          'protocol': '0,1',
          'format': '0,1,2',
          'codec': '0,1',
          'qn': qn,
          'platform': 'web',
          'ptype': 8,
          'dolby': 5,
          'panorama': 1,
        });
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.liveRoomPlayInfo,
          queryParameters: params,
          options: _liveOptions(),
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取直播流失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取直播流失败').toString(),
            code: code,
          );
        }
        final data = body['data'] as Map<String, dynamic>? ?? const {};
        return ApiSuccess(OmniLivePlayStream.fromPlayInfoJson(data));
      });

  @override
  Future<ApiResult<OmniLiveDanmakuToken>> fetchLiveDanmakuToken(int roomId) =>
      _guarded('获取直播弹幕令牌失败', () async {
        final params = await _client.wbiSigner.sign(<String, Object?>{
          'id': roomId,
          'type': 0,
        });
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.liveDanmuInfo,
          queryParameters: params,
          options: _liveOptions(),
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取直播弹幕令牌失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取直播弹幕令牌失败').toString(),
            code: code,
          );
        }
        final data = body['data'] as Map<String, dynamic>? ?? const {};
        return ApiSuccess(OmniLiveDanmakuToken.fromJson(data));
      });

  @override
  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveDanmakuHistory(
    int roomId,
  ) =>
      _guarded('获取直播历史弹幕失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.liveDmHistory,
          queryParameters: <String, Object?>{'roomid': roomId},
          options: _liveOptions(),
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取直播历史弹幕失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取直播历史弹幕失败').toString(),
            code: code,
          );
        }
        final roomList = body['data']?['room'] as List<dynamic>? ?? const [];
        final msgs = <OmniLiveChatMessage>[];
        for (final item in roomList.whereType<Map<String, dynamic>>()) {
          final text = (item['text'] ?? '').toString().trim();
          if (text.isEmpty) continue;
          final userMap = item['user'] as Map<String, dynamic>?;
          final userBase = userMap?['base'] as Map<String, dynamic>?;
          final userMedal = userMap?['medal'] as Map<String, dynamic>?;
          final legacyMedal = item['medal'] is List ? item['medal'] as List : null;
          final medalName = (userMedal?['name'] ?? '').toString().trim().isNotEmpty
              ? userMedal!['name'].toString().trim()
              : (legacyMedal != null && legacyMedal.length >= 2
                  ? (legacyMedal[1] ?? '').toString()
                  : '');
          final medalLevel = (userMedal?['level'] as num?)?.toInt() ??
              (legacyMedal != null && legacyMedal.isNotEmpty
                  ? ((legacyMedal[0] as num?)?.toInt() ?? 0)
                  : 0);
          final emoteMap = item['emoticon'] as Map<String, dynamic>?;
          final emoteUrl = OmniVideoItem.normalizeCoverUrl(
            (emoteMap?['url'] ?? '').toString(),
          );
          final inlineEmotes = <String, String>{};
          final rawEmots = item['emots'];
          if (rawEmots is Map) {
            rawEmots.forEach((k, v) {
              if (v is Map) {
                final u = OmniVideoItem.normalizeCoverUrl(
                  (v['url'] ?? '').toString(),
                );
                if (u.isNotEmpty) inlineEmotes[k.toString()] = u;
              }
            });
          }
          final replyMap = item['reply'] as Map<String, dynamic>?;
          final replyUname = (replyMap?['reply_uname'] ?? '').toString().trim();
          final uname = (userBase?['name'] ?? '').toString().trim().isNotEmpty
              ? userBase!['name'].toString().trim()
              : (item['nickname'] ?? '观众').toString();
          msgs.add(
            OmniLiveChatMessage(
              uid: (userMap?['uid'] as num?)?.toInt() ??
                  (item['uid'] as num?)?.toInt() ??
                  0,
              uname: uname,
              text: text,
              medalName: medalName,
              medalLevel: medalLevel,
              replyUname: replyUname,
              emoteUrl: emoteUrl,
              inlineEmotes: inlineEmotes,
              timestamp: DateTime.now(),
            ),
          );
        }
        return ApiSuccess(msgs);
      });

  @override
  Future<ApiResult<bool>> sendLiveDanmaku({
    required int roomId,
    required String msg,
  }) =>
      _guarded('发送直播弹幕失败', () async {
        final csrf = _requireCsrf();
        if (csrf.isEmpty) {
          return const ApiFailure('请先登录后发送弹幕', requiresLogin: true);
        }
        final signedQuery = await _client.wbiSigner.sign(
          const <String, Object?>{'web_location': 444.8},
        );
        final res = await _client.dio.post<Map<String, dynamic>>(
          BiliEndpoints.liveSendMsg,
          queryParameters: signedQuery,
          options: _liveOptions(),
          data: FormData.fromMap(<String, Object?>{
            'bubble': 0,
            'msg': msg,
            'color': 16777215,
            'mode': 1,
            'room_type': 0,
            'jumpfrom': 0,
            'reply_mid': 0,
            'reply_attr': 0,
            'replay_dmid': '',
            'statistics': '{"appId":100,"platform":5}',
            'reply_type': 0,
            'reply_uname': '',
            'fontsize': 25,
            'rnd': DateTime.now().millisecondsSinceEpoch ~/ 1000,
            'roomid': roomId,
            'csrf': csrf,
            'csrf_token': csrf,
          }),
        );
        final body = res.data;
        final code = (body?['code'] as num?)?.toInt();
        if (code == 0) return const ApiSuccess(true);
        return ApiFailure(
          (body?['message'] ?? '发送直播弹幕失败').toString(),
          code: code,
          requiresLogin: _isAuthCode(code),
        );
      });
}
