import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../models/content_ecosystem.dart';
import '../models/social_message.dart';
import '../models/user_profile.dart';
import '../models/video_detail.dart';
import '../models/video_interaction.dart';
import '../models/video_item.dart';
import '../player/danmaku_block_filter.dart';
import '../plugin_api/danmaku_filter.dart';
import 'api/bili_account_vault_api.dart';
import 'api/bili_assets_write_api.dart';
import 'api/bili_content_ecosystem_api.dart';
import 'api/bili_live_interactive_api.dart';
import 'api/bili_player_plus_api.dart';
import 'api/bili_social_message_api.dart';
import 'bili_endpoints.dart';
import 'danmaku_parser.dart';
import 'network_config.dart';
import 'omni_cookie_store.dart';
import 'omni_http_client.dart';
import '../desktop/update_checker.dart';

export 'api/bili_account_vault_api.dart';
export 'api/bili_assets_write_api.dart';
export 'api/bili_content_ecosystem_api.dart';
export 'api/bili_live_interactive_api.dart';
export 'api/bili_player_plus_api.dart';
export 'api/bili_social_message_api.dart';

/// Sealed result wrapper for all Bilibili API calls.
sealed class ApiResult<T> {
  const ApiResult();
}

class ApiSuccess<T> extends ApiResult<T> {
  final T data;
  final String? nextCursor;
  final bool hasMore;

  const ApiSuccess(
    this.data, {
    this.nextCursor,
    this.hasMore = false,
  });
}

class ApiFailure<T> extends ApiResult<T> {
  final String message;
  final int? code;
  final bool requiresLogin;

  const ApiFailure(
    this.message, {
    this.code,
    this.requiresLogin = false,
  });
}

/// Abstract Bilibili API service consumed by core controllers and tests.
abstract class BiliApiService {
  bool get isLoggedIn;

  Future<void> initialize();
  Future<ApiResult<QrCodeSession>> generateQrCode();
  Future<ApiResult<QrPollResult>> pollQrCode(String qrcodeKey);
  Future<ApiResult<OmniUserProfile>> fetchUserProfile();
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset});
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 20,
  });
  Future<ApiResult<List<OmniVideoItem>>> fetchWatchLater({
    int page = 1,
    int ps = 20,
  });
  Future<ApiResult<List<OmniVideoItem>>> fetchHistory({
    int max = 0,
    int viewAt = 0,
    int ps = 20,
  });
  Future<ApiResult<List<OmniFavFolder>>> fetchFavFolders(int mid, {int? rid});
  Future<ApiResult<List<OmniVideoItem>>> fetchFavResources({
    required int mediaId,
    int page = 1,
    int ps = 20,
  });
  Future<ApiResult<List<OmniVideoItem>>> searchVideos({
    required String keyword,
    int page = 1,
  });
  Future<ApiResult<List<OmniUserSearchItem>>> searchUsers({
    required String keyword,
    int page = 1,
  });
  Future<ApiResult<List<OmniVideoItem>>> fetchUserSpaceVideos({
    required int mid,
    int page = 1,
    int ps = 20,
    String keyword = '',
  });
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid);
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid);
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid);
  Future<ApiResult<bool>> modifyRelation({
    required int fid,
    required bool follow,
  });
  Future<ApiResult<OmniPlayUrlData>> fetchPlayUrl({
    required String bvid,
    required int cid,
    int qn = 80,
  });
  Future<String> selectOptimalCdnUrl({
    required String baseUrl,
    List<String> backupUrls = const <String>[],
  });
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid);
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitles({
    required String bvid,
    required int cid,
  });
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid);
  Future<ApiResult<bool>> likeVideo({
    required String bvid,
    required bool like,
  });
  Future<ApiResult<int>> coinVideo({
    required String bvid,
    int multiply = 1,
    bool alsoLike = false,
  });
  Future<ApiResult<bool>> dealFavVideo({
    required int aid,
    List<int> addMediaIds = const <int>[],
    List<int> delMediaIds = const <int>[],
  });
  Future<ApiResult<OmniTripleResult>> tripleVideo(String bvid);
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  });
  Future<ApiResult<List<OmniCommentItem>>> fetchSubComments({
    required int aid,
    required int rootRpid,
    int page = 1,
    int pageSize = 10,
  });
  Future<ApiResult<bool>> likeComment({
    required int aid,
    required int rpid,
    required bool like,
  });
  Future<ApiResult<OmniCommentItem>> addComment({
    required int aid,
    required String message,
    int? rootRpid,
    int? parentRpid,
    List<OmniCommentPicture> pictures = const <OmniCommentPicture>[],
  });
  Future<ApiResult<bool>> sendDanmaku({
    required String bvid,
    required int cid,
    required String message,
    required int progressMs,
    int mode = 1,
    int color = 0xFFFFFF,
    int fontSize = 25,
  });
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages();
  Future<ApiResult<OmniCommentPicture>> uploadCommentImage(String filePath);
  Future<void> reportPlaybackHeartbeat({
    required String bvid,
    required int cid,
    required int playedTimeSeconds,
  });
  Future<void> logout();
  void updateNetworkConfig(NetworkConfig config);
  Future<void> dispose();
}

/// Optional capability interface for Bilibili comment conversation threads
/// (`/x/v2/reply/dialog/cursor`).
abstract interface class BiliCommentDialogApi {
  Future<ApiResult<List<OmniCommentItem>>> fetchCommentDialog({
    required int aid,
    required int rootRpid,
    required int dialogId,
    int type = 1,
    int size = 20,
  });
}

/// Concrete Bilibili Web API implementation backed by [OmniHttpClient].
class OmniBiliApiService
    implements
        BiliApiService,
        BiliCommentDialogApi,
        BiliPlayerPlusApi,
        BiliAssetsWriteApi,
        BiliAccountVaultApi,
        BiliContentEcosystemApi,
        BiliLiveInteractiveApi,
        BiliLiveAudienceApi,
        BiliSocialMessageApi {
  final OmniHttpClient _client;
  late final BiliPlayerPlusApiHelper _playerPlusHelper =
      BiliPlayerPlusApiHelper(_client);
  late final BiliAssetsWriteApiHelper _assetsWriteHelper =
      BiliAssetsWriteApiHelper(_client);
  late final BiliAccountVaultApiHelper _accountVaultHelper =
      BiliAccountVaultApiHelper(_client);
  late final BiliContentEcosystemApiHelper _ecosystemHelper =
      BiliContentEcosystemApiHelper(_client);
  late final BiliLiveInteractiveApiHelper _liveInteractiveHelper =
      BiliLiveInteractiveApiHelper(_client);
  late final BiliLiveAudienceApiHelper _liveAudienceHelper =
      BiliLiveAudienceApiHelper(_client);
  late final BiliSocialMessageApiHelper _socialMessageHelper =
      BiliSocialMessageApiHelper(_client);

  OmniBiliApiService(this._client);

  @override
  List<OmniSavedAccount> get savedAccounts => _accountVaultHelper.savedAccounts;

  @override
  Future<void> saveCurrentAccountToVault({
    required int mid,
    required String uname,
    String faceUrl = '',
  }) =>
      _accountVaultHelper.saveCurrentAccountToVault(
        mid: mid,
        uname: uname,
        faceUrl: faceUrl,
      );

  @override
  Future<bool> switchAccountInVault(int mid) =>
      _accountVaultHelper.switchAccountInVault(mid);

  @override
  Future<void> removeSavedAccount(int mid) =>
      _accountVaultHelper.removeSavedAccount(mid);

  @override
  Future<bool> importCookieString(String rawCookie) =>
      _accountVaultHelper.importCookieString(rawCookie);

  @override
  Future<void> activateBuvid() => _accountVaultHelper.activateBuvid();

  @override
  Future<OmniUpdateInfo?> checkLatestUpdate() =>
      _accountVaultHelper.checkLatestUpdate();

  @override
  Future<ApiResult<bool>> hateComment({
    required int aid,
    required int rpid,
    required bool hate,
  }) =>
      _assetsWriteHelper.hateComment(aid: aid, rpid: rpid, hate: hate);

  @override
  Future<ApiResult<bool>> deleteComment({
    required int aid,
    required int rpid,
  }) =>
      _assetsWriteHelper.deleteComment(aid: aid, rpid: rpid);

  @override
  Future<ApiResult<List<OmniDanmakuBlockRule>>> fetchDanmakuBlockRules() =>
      _assetsWriteHelper.fetchDanmakuBlockRules();

  @override
  Future<ApiResult<OmniDanmakuBlockRule>> addDanmakuBlockRule({
    required int type,
    required String filter,
  }) =>
      _assetsWriteHelper.addDanmakuBlockRule(type: type, filter: filter);

  @override
  Future<ApiResult<bool>> deleteDanmakuBlockRule(int ruleId) =>
      _assetsWriteHelper.deleteDanmakuBlockRule(ruleId);

  @override
  Future<ApiResult<OmniFavFolder>> createFavFolder({
    required String title,
    String intro = '',
    bool isPublic = true,
  }) =>
      _assetsWriteHelper.createFavFolder(
        title: title,
        intro: intro,
        isPublic: isPublic,
      );

  @override
  Future<ApiResult<bool>> editFavFolder({
    required int mediaId,
    required String title,
    String intro = '',
    bool isPublic = true,
  }) =>
      _assetsWriteHelper.editFavFolder(
        mediaId: mediaId,
        title: title,
        intro: intro,
        isPublic: isPublic,
      );

  @override
  Future<ApiResult<bool>> deleteFavFolder(int mediaId) =>
      _assetsWriteHelper.deleteFavFolder(mediaId);

  @override
  Future<ApiResult<bool>> deleteHistoryItem({
    required String business,
    required int oid,
  }) =>
      _assetsWriteHelper.deleteHistoryItem(business: business, oid: oid);

  @override
  Future<ApiResult<bool>> clearHistory() => _assetsWriteHelper.clearHistory();

  @override
  Future<ApiResult<bool>> fetchHistoryPaused() =>
      _assetsWriteHelper.fetchHistoryPaused();

  @override
  Future<ApiResult<bool>> setHistoryPaused(bool paused) =>
      _assetsWriteHelper.setHistoryPaused(paused);

  @override
  Future<ApiResult<bool>> addToWatchLater({required int aid}) =>
      _assetsWriteHelper.addToWatchLater(aid: aid);

  @override
  Future<ApiResult<bool>> removeFromWatchLater({required int aid}) =>
      _assetsWriteHelper.removeFromWatchLater(aid: aid);

  @override
  Future<ApiResult<bool>> clearWatchLater() =>
      _assetsWriteHelper.clearWatchLater();

  @override
  Future<ApiResult<OmniPlayerInfoData>> fetchPlayerInfo({
    required String bvid,
    required int cid,
  }) =>
      _playerPlusHelper.fetchPlayerInfo(bvid: bvid, cid: cid);

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitleCues(String subtitleUrl) =>
      _playerPlusHelper.fetchSubtitleCues(subtitleUrl);

  @override
  Future<ApiResult<OmniVideoShotData?>> fetchVideoShot({
    required String bvid,
    required int cid,
  }) =>
      _playerPlusHelper.fetchVideoShot(bvid: bvid, cid: cid);

  @override
  Future<ApiResult<OmniHighEnergyData?>> fetchHighEnergyCurve(int cid) =>
      _playerPlusHelper.fetchHighEnergyCurve(cid);

  @override
  Future<ApiResult<List<OmniVideoTag>>> fetchVideoTags({
    required String bvid,
    int aid = 0,
  }) =>
      _playerPlusHelper.fetchVideoTags(bvid: bvid, aid: aid);

  @override
  Future<ApiResult<bool>> likeDanmaku({
    required int cid,
    required int dmid,
    int op = 1,
  }) =>
      _playerPlusHelper.likeDanmaku(cid: cid, dmid: dmid, op: op);

  @override
  bool get isLoggedIn => _client.cookieStore.isLoggedIn;

  @override
  Future<void> initialize() async {
    await _client.cookieStore.load();
    await _client.ensureBuvid();
  }

  @override
  void updateNetworkConfig(NetworkConfig config) {
    _client.updateConfig(config);
  }

  @override
  Future<void> logout() async {
    await _client.cookieStore.clear();
    await _client.ensureBuvid();
  }

  @override
  Future<void> dispose() => _client.dispose();

  static String _formatDioError(DioException err) {
    return switch (err.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        '网络请求超时，请检查网络连接或代理设置',
      DioExceptionType.connectionError => '网络连接失败，请检查网络或代理设置',
      _ => err.message ?? '网络请求异常',
    };
  }

  static bool _isAuthErrorCode(int? code) => code == -101 || code == -111;

  @override
  Future<ApiResult<QrCodeSession>> generateQrCode() async {
    try {
      final response =
          await _client.dio.get<Map<String, dynamic>>(BiliEndpoints.qrGenerate);
      final body = response.data;
      if (body == null || body['code'] != 0) {
        return ApiFailure((body?['message'] ?? '获取登录二维码失败').toString());
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final url = (data['url'] ?? '').toString();
      final key = (data['qrcode_key'] ?? '').toString();
      if (url.isEmpty || key.isEmpty) {
        return const ApiFailure('二维码数据为空');
      }
      return ApiSuccess(QrCodeSession(url: url, qrcodeKey: key));
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('获取登录二维码异常: $e');
    }
  }

  @override
  Future<ApiResult<QrPollResult>> pollQrCode(String qrcodeKey) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.qrPoll,
        queryParameters: <String, Object?>{'qrcode_key': qrcodeKey},
      );
      final body = response.data;
      if (body == null || body['code'] != 0) {
        return ApiFailure((body?['message'] ?? '轮询登录状态失败').toString());
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final code = (data['code'] as num?)?.toInt() ?? -1;
      final message = (data['message'] ?? '').toString();
      return switch (code) {
        0 => const ApiSuccess(
            QrPollResult(status: QrPollStatus.confirmed, message: '登录成功'),
          ),
        86038 => const ApiSuccess(
            QrPollResult(status: QrPollStatus.expired, message: '二维码已失效，请刷新'),
          ),
        86090 => const ApiSuccess(
            QrPollResult(
              status: QrPollStatus.scanned,
              message: '已扫码，请在手机端确认登录',
            ),
          ),
        86101 => const ApiSuccess(
            QrPollResult(status: QrPollStatus.waiting, message: '请使用哔哩哔哩 App 扫码'),
          ),
        _ => ApiSuccess(
            QrPollResult(
              status: QrPollStatus.error,
              message: message.isEmpty ? '未知状态 ($code)' : message,
            ),
          ),
      };
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('轮询登录状态异常: $e');
    }
  }

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async {
    try {
      final response =
          await _client.dio.get<Map<String, dynamic>>(BiliEndpoints.nav);
      final body = response.data;
      if (body == null) {
        return const ApiFailure('获取用户信息失败');
      }
      final code = (body['code'] as num?)?.toInt();
      if (code == -101) {
        return const ApiSuccess(OmniUserProfile.guest);
      }
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取用户信息失败').toString(),
          code: code,
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      var profile = OmniUserProfile.fromNavJson(data);
      if (profile.isLogin) {
        try {
          final statRes = await _client.dio.get<Map<String, dynamic>>(
            BiliEndpoints.navStat,
          );
          final statBody = statRes.data;
          if (statBody != null && (statBody['code'] as num?)?.toInt() == 0) {
            final statData =
                statBody['data'] as Map<String, dynamic>? ?? const {};
            profile = profile.copyWith(
              dynamicCount: (statData['dynamic_count'] as num?)?.toInt() ?? 0,
              followingCount: (statData['following'] as num?)?.toInt() ?? 0,
              followerCount: (statData['follower'] as num?)?.toInt() ?? 0,
            );
          }
        } catch (_) {
          // Non-fatal: keep base profile if nav/stat is unavailable.
        }
      }
      return ApiSuccess(profile);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析用户信息异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.followDynamic,
        queryParameters: <String, Object?>{
          'type': 'video',
          'timezone_offset': '-480',
          'features': 'itemOpusStyle',
          if (offset == null || offset.isEmpty) 'page': 1,
          if (offset != null && offset.isNotEmpty) 'offset': offset,
        },
        options: Options(headers: const {'Cache-Control': 'no-cache'}),
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取关注动态失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取关注动态失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final rawItems = data['items'] as List<dynamic>? ?? const [];
      final items = <OmniVideoItem>[];
      for (final raw in rawItems) {
        if (raw is Map<String, dynamic>) {
          final parsed = OmniVideoItem.tryFromDynamicJson(raw);
          if (parsed != null) items.add(parsed);
        }
      }
      final nextOffset = (data['offset'] ?? '').toString();
      final hasMore = data['has_more'] == true && nextOffset.isNotEmpty;
      return ApiSuccess(items, nextCursor: nextOffset, hasMore: hasMore);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析关注动态异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 20,
  }) async {
    try {
      final signed = await _client.wbiSigner.sign(<String, Object?>{
        'version': 1,
        'feed_version': 'V8',
        'homepage_ver': 1,
        'ps': ps,
        'fresh_idx': freshIdx,
        'brush': freshIdx,
        'fresh_type': freshIdx <= 1 ? 0 : 4,
      });
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.recommendWeb,
        queryParameters: signed,
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取推荐视频失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取推荐视频失败').toString(),
          code: code,
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final rawItems = data['item'] as List<dynamic>? ?? const [];
      final items = <OmniVideoItem>[];
      for (final raw in rawItems) {
        if (raw is Map<String, dynamic>) {
          final parsed = OmniVideoItem.tryFromRecommendJson(raw);
          if (parsed != null) items.add(parsed);
        }
      }
      return ApiSuccess(
        items,
        nextCursor: '${freshIdx + 1}',
        hasMore: rawItems.isNotEmpty,
      );
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析推荐视频异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchWatchLater({
    int page = 1,
    int ps = 20,
  }) async {
    try {
      final signed = await _client.wbiSigner.sign(<String, Object?>{
        'pn': page,
        'ps': ps,
        'viewed': 0,
        'key': '',
        'asc': false,
        'need_split': true,
        'web_location': 333.881,
      });
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.watchLater,
        queryParameters: signed,
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取稍后再看失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取稍后再看失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final rawList = data['list'] as List<dynamic>? ?? const [];
      final items = rawList
          .whereType<Map<String, dynamic>>()
          .map(OmniVideoItem.fromWatchLaterJson)
          .where((e) => e.bvid.isNotEmpty)
          .toList(growable: false);
      final count = (data['count'] as num?)?.toInt() ?? 0;
      final hasMore = page * ps < count;
      return ApiSuccess(items, nextCursor: '${page + 1}', hasMore: hasMore);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析稍后再看异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchHistory({
    int max = 0,
    int viewAt = 0,
    int ps = 20,
  }) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.historyCursor,
        queryParameters: <String, Object?>{
          'type': 'archive',
          'ps': ps,
          'max': max,
          'view_at': viewAt,
        },
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取历史记录失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取历史记录失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final rawList = data['list'] as List<dynamic>? ?? const [];
      final items = <OmniVideoItem>[];
      for (final raw in rawList) {
        if (raw is Map<String, dynamic>) {
          final parsed = OmniVideoItem.tryFromHistoryJson(raw);
          if (parsed != null) items.add(parsed);
        }
      }
      final cursor = data['cursor'] as Map<String, dynamic>? ?? const {};
      final nextMax = (cursor['max'] as num?)?.toInt() ?? 0;
      final nextViewAt = (cursor['view_at'] as num?)?.toInt() ?? 0;
      final hasMore = rawList.isNotEmpty && nextMax > 0;
      return ApiSuccess(
        items,
        nextCursor: '$nextMax:$nextViewAt',
        hasMore: hasMore,
      );
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析历史记录异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniFavFolder>>> fetchFavFolders(
    int mid, {
    int? rid,
  }) async {
    if (mid <= 0) {
      return const ApiFailure('请先登录后查看收藏夹', requiresLogin: true);
    }
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.favFolders,
        queryParameters: <String, Object?>{
          'up_mid': mid,
          'type': 2,
          if (rid != null && rid > 0) 'rid': rid,
        },
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取收藏夹列表失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取收藏夹列表失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final rawList = data['list'] as List<dynamic>? ?? const [];
      final folders = rawList
          .whereType<Map<String, dynamic>>()
          .map(OmniFavFolder.fromJson)
          .toList(growable: false);
      return ApiSuccess(folders);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析收藏夹列表异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchFavResources({
    required int mediaId,
    int page = 1,
    int ps = 20,
  }) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.favResources,
        queryParameters: <String, Object?>{
          'media_id': mediaId,
          'pn': page,
          'ps': ps,
          'keyword': '',
          'order': 'mtime',
          'type': 0,
          'tid': 0,
          'platform': 'web',
        },
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取收藏夹内容失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取收藏夹内容失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final medias = data['medias'] as List<dynamic>? ?? const [];
      final items = medias
          .whereType<Map<String, dynamic>>()
          .map(OmniVideoItem.fromFavResourceJson)
          .where((e) => e.bvid.isNotEmpty)
          .toList(growable: false);
      final hasMore = data['has_more'] == true;
      return ApiSuccess(items, nextCursor: '${page + 1}', hasMore: hasMore);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析收藏夹内容异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> searchVideos({
    required String keyword,
    int page = 1,
  }) async {
    final query = keyword.trim();
    if (query.isEmpty) {
      return const ApiSuccess(<OmniVideoItem>[]);
    }
    try {
      final signed = await _client.wbiSigner.sign(<String, Object?>{
        'search_type': 'video',
        'keyword': query,
        'page': page,
        'page_size': 20,
        'platform': 'pc',
        'web_location': 1430654,
      });
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.searchByType,
        queryParameters: signed,
        options: Options(
          headers: <String, Object?>{
            'origin': 'https://search.bilibili.com',
            'referer':
                'https://search.bilibili.com/video?keyword=${Uri.encodeComponent(query)}',
          },
        ),
      );
      final body = response.data;
      if (body == null) return const ApiFailure('搜索失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '搜索失败').toString(),
          code: code,
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      if (data['v_voucher'] != null) {
        return const ApiFailure('搜索触发风控校验，请稍后重试或先扫码登录');
      }
      final rawResult = data['result'] as List<dynamic>? ?? const [];
      final items = rawResult
          .whereType<Map<String, dynamic>>()
          .map(OmniVideoItem.fromSearchVideoJson)
          .where((e) => e.bvid.isNotEmpty)
          .toList(growable: false);
      final numPages = (data['numPages'] as num?)?.toInt() ?? 1;
      return ApiSuccess(
        items,
        nextCursor: '${page + 1}',
        hasMore: page < numPages,
      );
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析搜索结果异常: $e');
    }
  }

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    try {
      final signed = await _client.wbiSigner.sign(<String, Object?>{
        'bvid': bvid,
      });
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.videoView,
        queryParameters: signed,
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取视频详情失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取视频详情失败').toString(),
          code: code,
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      return ApiSuccess(OmniVideoDetail.fromViewJson(data));
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析视频详情异常: $e');
    }
  }

  @override
  Future<ApiResult<OmniPlayUrlData>> fetchPlayUrl({
    required String bvid,
    required int cid,
    int qn = 80,
  }) async {
    try {
      final signed = await _client.wbiSigner.sign(<String, Object?>{
        'bvid': bvid,
        'cid': cid,
        'qn': qn,
        'fnval': 4048,
        'fourk': 1,
        'fnver': 0,
        'web_location': 1315873,
      });
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.playUrl,
        queryParameters: signed,
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取播放地址失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取播放地址失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      return ApiSuccess(OmniPlayUrlData.fromJson(data));
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析播放地址异常: $e');
    }
  }

  @override
  Future<String> selectOptimalCdnUrl({
    required String baseUrl,
    List<String> backupUrls = const <String>[],
  }) {
    return _client.cdnOptimizer.selectBestUrl(
      baseUrl: baseUrl,
      backupUrls: backupUrls,
      config: _client.config,
    );
  }

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async {
    if (cid <= 0) {
      return const ApiSuccess(<DanmakuItem>[]);
    }
    try {
      final response = await _client.dio.get<List<int>>(
        BiliEndpoints.danmakuXmlUrl(cid),
        options: Options(responseType: ResponseType.bytes),
      );
      final raw = response.data;
      if (raw == null || raw.isEmpty) {
        return const ApiSuccess(<DanmakuItem>[]);
      }
      final bytes = Uint8List.fromList(raw);
      final items = await Isolate.run(() => DanmakuParser.parseBytes(bytes));
      return ApiSuccess(items);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析弹幕异常: $e');
    }
  }

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitles({
    required String bvid,
    required int cid,
  }) async {
    if (cid <= 0) return const ApiSuccess(<SubtitleCue>[]);
    try {
      final signed = await _client.wbiSigner.sign(<String, Object?>{
        'bvid': bvid,
        'cid': cid,
      });
      final infoRes = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.playInfo,
        queryParameters: signed,
      );
      final infoBody = infoRes.data;
      if (infoBody == null || infoBody['code'] != 0) {
        return ApiFailure(
          (infoBody?['message'] ?? '获取字幕列表失败').toString(),
          code: (infoBody?['code'] as num?)?.toInt(),
        );
      }
      final data = infoBody['data'] as Map<String, dynamic>? ?? const {};
      final subtitleMap = data['subtitle'] as Map<String, dynamic>? ?? const {};
      final rawList = subtitleMap['subtitles'] as List<dynamic>? ?? const [];
      final tracks = rawList.whereType<Map<String, dynamic>>().toList();
      if (tracks.isEmpty) {
        return const ApiSuccess(<SubtitleCue>[]);
      }

      final preferred = tracks.firstWhere(
        (t) {
          final lan = (t['lan'] ?? '').toString().toLowerCase();
          return lan == 'zh-cn' || lan == 'ai-zh';
        },
        orElse: () => tracks.first,
      );

      final subtitleUrl = OmniVideoItem.normalizeCoverUrl(
        preferred['subtitle_url']?.toString(),
      );
      if (subtitleUrl.isEmpty) {
        return const ApiSuccess(<SubtitleCue>[]);
      }

      final subRes = await _client.dio.get<Map<String, dynamic>>(subtitleUrl);
      final body = subRes.data?['body'] as List<dynamic>? ?? const [];
      final cues = <SubtitleCue>[];
      for (final raw in body) {
        if (raw is Map<String, dynamic>) {
          final from = (raw['from'] as num?)?.toDouble() ?? 0.0;
          final to = (raw['to'] as num?)?.toDouble() ?? from;
          final content = (raw['content'] ?? '').toString().trim();
          if (content.isNotEmpty) {
            cues.add(
              SubtitleCue(
                fromSeconds: from,
                toSeconds: to,
                content: content,
              ),
            );
          }
        }
      }
      return ApiSuccess(cues);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析 CC 字幕异常: $e');
    }
  }

  ApiFailure<T>? _requireCsrfFailure<T>() {
    if (_client.cookieStore.csrf.isEmpty) {
      return ApiFailure<T>('请先扫码登录后再执行该操作', requiresLogin: true);
    }
    return null;
  }

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async {
    if (!isLoggedIn || bvid.isEmpty) {
      return const ApiSuccess(OmniVideoRelation());
    }
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.videoRelation,
        queryParameters: <String, Object?>{'bvid': bvid},
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取视频互动状态失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取视频互动状态失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      return ApiSuccess(OmniVideoRelation.fromJson(data));
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析视频互动状态异常: $e');
    }
  }

  @override
  Future<ApiResult<bool>> likeVideo({
    required String bvid,
    required bool like,
  }) async {
    final authErr = _requireCsrfFailure<bool>();
    if (authErr != null) return authErr;
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        BiliEndpoints.likeVideo,
        data: <String, Object?>{
          'bvid': bvid,
          'like': like ? 1 : 2,
          'csrf': _client.cookieStore.csrf,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final body = response.data;
      final code = (body?['code'] as num?)?.toInt();
      if (code == 0 || (like && code == 65006)) {
        return ApiSuccess(like);
      }
      return ApiFailure(
        (body?['message'] ?? '点赞操作失败').toString(),
        code: code,
        requiresLogin: _isAuthErrorCode(code),
      );
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('点赞操作异常: $e');
    }
  }

  @override
  Future<ApiResult<int>> coinVideo({
    required String bvid,
    int multiply = 1,
    bool alsoLike = false,
  }) async {
    final authErr = _requireCsrfFailure<int>();
    if (authErr != null) return authErr;
    final count = multiply.clamp(1, 2);
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        BiliEndpoints.coinVideo,
        data: <String, Object?>{
          'bvid': bvid,
          'multiply': count,
          'select_like': alsoLike ? 1 : 0,
          'csrf': _client.cookieStore.csrf,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final body = response.data;
      final code = (body?['code'] as num?)?.toInt();
      if (code == 0) {
        return ApiSuccess(count);
      }
      return ApiFailure(
        (body?['message'] ?? '投币失败').toString(),
        code: code,
        requiresLogin: _isAuthErrorCode(code),
      );
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('投币异常: $e');
    }
  }

  @override
  Future<ApiResult<bool>> dealFavVideo({
    required int aid,
    List<int> addMediaIds = const <int>[],
    List<int> delMediaIds = const <int>[],
  }) async {
    final authErr = _requireCsrfFailure<bool>();
    if (authErr != null) return authErr;
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        BiliEndpoints.favDeal,
        data: <String, Object?>{
          'rid': aid,
          'type': 2,
          'add_media_ids': addMediaIds.join(','),
          'del_media_ids': delMediaIds.join(','),
          'csrf': _client.cookieStore.csrf,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final body = response.data;
      final code = (body?['code'] as num?)?.toInt();
      if (code == 0) {
        return ApiSuccess(addMediaIds.isNotEmpty);
      }
      return ApiFailure(
        (body?['message'] ?? '收藏操作失败').toString(),
        code: code,
        requiresLogin: _isAuthErrorCode(code),
      );
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('收藏操作异常: $e');
    }
  }

  @override
  Future<ApiResult<OmniTripleResult>> tripleVideo(String bvid) async {
    final authErr = _requireCsrfFailure<OmniTripleResult>();
    if (authErr != null) return authErr;
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        BiliEndpoints.tripleVideo,
        data: <String, Object?>{
          'bvid': bvid,
          'csrf': _client.cookieStore.csrf,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final body = response.data;
      final code = (body?['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body?['message'] ?? '一键三连失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      final data = body?['data'] as Map<String, dynamic>? ?? const {};
      return ApiSuccess(OmniTripleResult.fromJson(data));
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('一键三连异常: $e');
    }
  }

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    if (aid <= 0) {
      return const ApiSuccess(OmniCommentPage(items: [], totalCount: 0));
    }
    try {
      final signed = await _client.wbiSigner.sign(<String, Object?>{
        'type': 1,
        'oid': aid,
        'mode': sort == CommentSortMode.hot ? 3 : 2,
        'pagination_str': jsonEncode(<String, String>{'offset': nextOffset}),
        'plat': 1,
        'web_location': 1315875,
      });
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.replyMain,
        queryParameters: signed,
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取评论列表失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取评论列表失败').toString(),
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

      final items = <OmniCommentItem>[];
      final seenRpids = <int>{};
      if (nextOffset.isEmpty) {
        final topReplies = data['top_replies'] as List<dynamic>? ?? const [];
        for (final raw in topReplies) {
          if (raw is Map<String, dynamic>) {
            final parsed = OmniCommentItem.fromJson(raw, isTop: true);
            if (parsed.rpid > 0 && seenRpids.add(parsed.rpid)) {
              items.add(parsed);
            }
          }
        }
      }

      final rawReplies = data['replies'] as List<dynamic>? ?? const [];
      for (final raw in rawReplies) {
        if (raw is Map<String, dynamic>) {
          final parsed = OmniCommentItem.fromJson(raw);
          if (parsed.rpid == 0 || seenRpids.add(parsed.rpid)) {
            items.add(parsed);
          }
        }
      }

      return ApiSuccess(
        OmniCommentPage(
          items: items,
          totalCount: totalCount,
          nextOffset: nextCursor,
          hasMore: !isEnd && nextCursor.isNotEmpty,
        ),
      );
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析评论列表异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniCommentItem>>> fetchSubComments({
    required int aid,
    required int rootRpid,
    int page = 1,
    int pageSize = 10,
  }) async {
    if (aid <= 0 || rootRpid <= 0) {
      return const ApiSuccess(<OmniCommentItem>[]);
    }
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.replySub,
        queryParameters: <String, Object?>{
          'type': 1,
          'oid': aid,
          'root': rootRpid,
          'pn': page,
          'ps': pageSize,
        },
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取楼中楼回复失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取楼中楼回复失败').toString(),
          code: code,
        );
      }

      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final rawReplies = data['replies'] as List<dynamic>? ?? const [];
      final items = rawReplies
          .whereType<Map<String, dynamic>>()
          .map(OmniCommentItem.fromJson)
          .toList(growable: false);
      final pageMap = data['page'] as Map<String, dynamic>? ?? const {};
      final count = (pageMap['count'] as num?)?.toInt() ?? items.length;
      return ApiSuccess(
        items,
        nextCursor: '${page + 1}',
        hasMore: page * pageSize < count,
      );
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析楼中楼回复异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniCommentItem>>> fetchCommentDialog({
    required int aid,
    required int rootRpid,
    required int dialogId,
    int type = 1,
    int size = 20,
  }) async {
    if (aid <= 0 || rootRpid <= 0 || dialogId <= 0) {
      return const ApiSuccess(<OmniCommentItem>[]);
    }
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.replyDialog,
        queryParameters: <String, Object?>{
          'type': type,
          'oid': aid,
          'root': rootRpid,
          'dialog': dialogId,
          'size': size,
        },
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取评论对话失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取评论对话失败').toString(),
          code: code,
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final rawReplies = data['replies'] as List<dynamic>? ?? const [];
      final items = rawReplies
          .whereType<Map<String, dynamic>>()
          .map(OmniCommentItem.fromJson)
          .where((e) => e.rpid > 0 || e.message.isNotEmpty)
          .toList(growable: false);
      return ApiSuccess(items);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析评论对话异常: $e');
    }
  }

  @override
  Future<ApiResult<bool>> likeComment({
    required int aid,
    required int rpid,
    required bool like,
  }) async {
    final authErr = _requireCsrfFailure<bool>();
    if (authErr != null) return authErr;
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        BiliEndpoints.replyLike,
        data: <String, Object?>{
          'type': 1,
          'oid': aid,
          'rpid': rpid,
          'action': like ? 1 : 0,
          'csrf': _client.cookieStore.csrf,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final body = response.data;
      final code = (body?['code'] as num?)?.toInt();
      if (code == 0) {
        return ApiSuccess(like);
      }
      return ApiFailure(
        (body?['message'] ?? '评论点赞失败').toString(),
        code: code,
        requiresLogin: _isAuthErrorCode(code),
      );
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('评论点赞异常: $e');
    }
  }

  @override
  Future<ApiResult<OmniCommentItem>> addComment({
    required int aid,
    required String message,
    int? rootRpid,
    int? parentRpid,
    List<OmniCommentPicture> pictures = const <OmniCommentPicture>[],
  }) async {
    final authErr = _requireCsrfFailure<OmniCommentItem>();
    if (authErr != null) return authErr;
    final trimmed = message.trim();
    if (trimmed.isEmpty && pictures.isEmpty) {
      return const ApiFailure('评论内容不能为空');
    }
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        BiliEndpoints.replyAdd,
        data: <String, Object?>{
          'type': 1,
          'oid': aid,
          'message': trimmed,
          if (rootRpid != null && rootRpid > 0) 'root': rootRpid,
          if (parentRpid != null && parentRpid > 0) 'parent': parentRpid,
          if (pictures.isNotEmpty)
            'pictures': jsonEncode(
              pictures.map((p) => p.toUploadJson()).toList(growable: false),
            ),
          'plat': 1,
          'csrf': _client.cookieStore.csrf,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final body = response.data;
      final code = (body?['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body?['message'] ?? '发送评论失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      final data = body?['data'] as Map<String, dynamic>? ?? const {};
      final replyMap = data['reply'];
      if (replyMap is Map<String, dynamic>) {
        return ApiSuccess(OmniCommentItem.fromJson(replyMap));
      }
      return ApiSuccess(
        OmniCommentItem(
          rpid: (data['rpid'] as num?)?.toInt() ??
              DateTime.now().millisecondsSinceEpoch,
          oid: aid,
          root: rootRpid ?? 0,
          parent: parentRpid ?? 0,
          authorName: '我',
          message: trimmed,
          timeDesc: '刚刚',
          pictures: pictures,
        ),
      );
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('发送评论异常: $e');
    }
  }

  @override
  Future<ApiResult<bool>> sendDanmaku({
    required String bvid,
    required int cid,
    required String message,
    required int progressMs,
    int mode = 1,
    int color = 0xFFFFFF,
    int fontSize = 25,
  }) async {
    final authErr = _requireCsrfFailure<bool>();
    if (authErr != null) return authErr;
    final trimmed = message.trim();
    if (trimmed.isEmpty) {
      return const ApiFailure('弹幕内容不能为空');
    }
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        BiliEndpoints.shootDanmaku,
        data: <String, Object?>{
          'type': 1,
          'oid': cid,
          'msg': trimmed,
          'mode': mode,
          'bvid': bvid,
          'progress': progressMs < 0 ? 0 : progressMs,
          'color': color,
          'fontsize': fontSize,
          'pool': 0,
          'rnd': DateTime.now().microsecondsSinceEpoch,
          'csrf': _client.cookieStore.csrf,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final body = response.data;
      final code = (body?['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body?['message'] ?? '发送弹幕失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      return const ApiSuccess(true);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('发送弹幕异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.myEmote,
        queryParameters: const <String, Object?>{
          'business': 'reply',
          'web_location': '333.1245',
        },
      );
      final body = response.data;
      final code = (body?['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body?['message'] ?? '获取表情包失败').toString(),
          code: code,
        );
      }
      final data = body?['data'] as Map<String, dynamic>? ?? const {};
      final rawPackages = data['packages'] as List<dynamic>? ?? const [];
      final packages = rawPackages
          .whereType<Map<String, dynamic>>()
          .map(OmniEmotePackage.fromJson)
          .where((p) => p.emotes.isNotEmpty)
          .toList(growable: false);
      return ApiSuccess(packages);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('获取表情包异常: $e');
    }
  }

  @override
  Future<ApiResult<OmniCommentPicture>> uploadCommentImage(
    String filePath,
  ) async {
    final authErr = _requireCsrfFailure<OmniCommentPicture>();
    if (authErr != null) return authErr;
    try {
      final form = FormData.fromMap(<String, Object?>{
        'file_up': await MultipartFile.fromFile(filePath),
        'category': 'daily',
        'biz': 'new_dyn',
        'csrf': _client.cookieStore.csrf,
      });
      final response = await _client.dio.post<Map<String, dynamic>>(
        BiliEndpoints.uploadBfs,
        data: form,
      );
      final body = response.data;
      final code = (body?['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body?['message'] ?? '上传图片失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      final data = body?['data'] as Map<String, dynamic>? ?? const {};
      final pic = OmniCommentPicture.fromJson(data);
      if (pic.imgSrc.isEmpty) {
        return const ApiFailure('图片上传未返回有效地址');
      }
      return ApiSuccess(pic);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('上传图片异常: $e');
    }
  }

  @override
  Future<void> reportPlaybackHeartbeat({
    required String bvid,
    required int cid,
    required int playedTimeSeconds,
  }) async {
    final csrf = _client.cookieStore.csrf;
    if (!isLoggedIn || csrf.isEmpty || bvid.isEmpty || cid <= 0) {
      return;
    }
    try {
      await _client.dio.post<Map<String, dynamic>>(
        BiliEndpoints.webHeartbeat,
        data: <String, Object?>{
          'bvid': bvid,
          'cid': cid,
          'played_time': playedTimeSeconds < 0 ? 0 : playedTimeSeconds,
          'type': 3,
          'csrf': csrf,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
    } catch (_) {
      // Best-effort progress sync.
    }
  }

  @override
  Future<ApiResult<List<OmniUserSearchItem>>> searchUsers({
    required String keyword,
    int page = 1,
  }) async {
    final query = keyword.trim();
    if (query.isEmpty) {
      return const ApiSuccess(<OmniUserSearchItem>[]);
    }
    try {
      final signed = await _client.wbiSigner.sign(<String, Object?>{
        'search_type': 'bili_user',
        'keyword': query,
        'page': page,
        'page_size': 20,
        'platform': 'pc',
        'web_location': 1430654,
      });
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.searchByType,
        queryParameters: signed,
        options: Options(
          headers: <String, Object?>{
            'origin': 'https://search.bilibili.com',
            'referer':
                'https://search.bilibili.com/upuser?keyword=${Uri.encodeComponent(query)}',
          },
        ),
      );
      final body = response.data;
      if (body == null) return const ApiFailure('搜索用户失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '搜索用户失败').toString(),
          code: code,
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      if (data['v_voucher'] != null) {
        return const ApiFailure('搜索触发风控校验，请稍后重试或先扫码登录');
      }
      final rawResult = data['result'] as List<dynamic>? ?? const [];
      final items = rawResult
          .whereType<Map<String, dynamic>>()
          .map(OmniUserSearchItem.fromSearchUserJson)
          .where((e) => e.mid > 0)
          .toList(growable: false);
      final numPages = (data['numPages'] as num?)?.toInt() ?? 1;
      return ApiSuccess(
        items,
        nextCursor: '${page + 1}',
        hasMore: page < numPages,
      );
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析用户搜索结果异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchUserSpaceVideos({
    required int mid,
    int page = 1,
    int ps = 20,
    String keyword = '',
  }) async {
    if (mid <= 0) {
      return const ApiSuccess(<OmniVideoItem>[]);
    }
    try {
      final query = keyword.trim();
      final signed = await _client.wbiSigner.sign(<String, Object?>{
        'mid': mid,
        'pn': page,
        'ps': ps,
        'tid': 0,
        if (query.isNotEmpty) 'keyword': query,
        'order': 'pubdate',
        'platform': 'web',
        'web_location': '1550101',
      });
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.spaceArchiveSearch,
        queryParameters: signed,
        options: Options(
          headers: <String, Object?>{
            'origin': 'https://space.bilibili.com',
            'referer': 'https://space.bilibili.com/$mid',
          },
        ),
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取 UP 主投稿失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取 UP 主投稿失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final list = data['list'] as Map<String, dynamic>? ?? const {};
      final vlist = list['vlist'] as List<dynamic>? ?? const [];
      final items = vlist
          .whereType<Map<String, dynamic>>()
          .map(OmniVideoItem.fromSpaceArchiveJson)
          .where((e) => e.bvid.isNotEmpty)
          .toList(growable: false);
      final pageInfo = data['page'] as Map<String, dynamic>? ?? const {};
      final count = (pageInfo['count'] as num?)?.toInt() ?? 0;
      return ApiSuccess(
        items,
        nextCursor: '${page + 1}',
        hasMore: page * ps < count,
      );
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析 UP 主投稿异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(String bvid) async {
    if (bvid.trim().isEmpty) {
      return const ApiSuccess(<OmniVideoItem>[]);
    }
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.videoRelated,
        queryParameters: <String, Object?>{'bvid': bvid.trim()},
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取相关推荐失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取相关推荐失败').toString(),
          code: code,
        );
      }
      final rawList = body['data'] as List<dynamic>? ?? const [];
      final items = rawList
          .whereType<Map<String, dynamic>>()
          .map(OmniVideoItem.fromRelatedJson)
          .where((e) => e.bvid.isNotEmpty)
          .toList(growable: false);
      return ApiSuccess(items);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析相关推荐异常: $e');
    }
  }

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async {
    if (mid <= 0) {
      return const ApiFailure('无效的 UP 主 ID');
    }
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.authorCard,
        queryParameters: <String, Object?>{'mid': mid, 'photo': false},
      );
      final body = response.data;
      if (body == null) return const ApiFailure('获取 UP 主信息失败');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '获取 UP 主信息失败').toString(),
          code: code,
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      return ApiSuccess(OmniAuthorCard.fromCardApiJson(data));
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('解析 UP 主信息异常: $e');
    }
  }

  @override
  Future<ApiResult<bool>> modifyRelation({
    required int fid,
    required bool follow,
  }) async {
    final authErr = _requireCsrfFailure<bool>();
    if (authErr != null) return authErr;
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        BiliEndpoints.relationModify,
        data: <String, Object?>{
          'fid': fid,
          'act': follow ? 1 : 2,
          're_src': 11,
          'csrf': _client.cookieStore.csrf,
          'gaia_source': 'web_main',
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final body = response.data;
      final code = (body?['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body?['message'] ?? '关注操作失败').toString(),
          code: code,
          requiresLogin: _isAuthErrorCode(code),
        );
      }
      return ApiSuccess(follow);
    } on DioException catch (e) {
      return ApiFailure(_formatDioError(e));
    } catch (e) {
      return ApiFailure('关注操作异常: $e');
    }
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchPopularVideos({
    int page = 1,
    int pageSize = 20,
  }) =>
      _ecosystemHelper.fetchPopularVideos(page: page, pageSize: pageSize);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRankingVideos({int rid = 0}) =>
      _ecosystemHelper.fetchRankingVideos(rid: rid);

  @override
  Future<ApiResult<List<OmniWeeklySeriesItem>>> fetchWeeklySeriesList() =>
      _ecosystemHelper.fetchWeeklySeriesList();

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchWeeklySeriesVideos(int number) =>
      _ecosystemHelper.fetchWeeklySeriesVideos(number);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchPreciousVideos() =>
      _ecosystemHelper.fetchPreciousVideos();

  @override
  Future<ApiResult<List<OmniHotSearchWord>>> fetchHotSearchWords() =>
      _ecosystemHelper.fetchHotSearchWords();

  @override
  Future<ApiResult<List<OmniVideoItem>>> searchVideosFiltered({
    required String keyword,
    int page = 1,
    OmniSearchOrder order = OmniSearchOrder.totalrank,
    OmniSearchDuration duration = OmniSearchDuration.all,
  }) =>
      _ecosystemHelper.searchVideosFiltered(
        keyword: keyword,
        page: page,
        order: order,
        duration: duration,
      );

  @override
  Future<ApiResult<List<OmniSearchPgcItem>>> searchPgc({
    required String keyword,
    int page = 1,
  }) =>
      _ecosystemHelper.searchPgc(keyword: keyword, page: page);

  @override
  Future<ApiResult<List<OmniSearchLiveItem>>> searchLiveRooms({
    required String keyword,
    int page = 1,
  }) =>
      _ecosystemHelper.searchLiveRooms(keyword: keyword, page: page);

  @override
  Future<ApiResult<List<OmniSearchArticleItem>>> searchArticles({
    required String keyword,
    int page = 1,
  }) =>
      _ecosystemHelper.searchArticles(keyword: keyword, page: page);

  @override
  Future<ApiResult<List<OmniDynamicItem>>> fetchRichDynamics({
    String type = 'all',
    String? offset,
  }) =>
      _ecosystemHelper.fetchRichDynamics(type: type, offset: offset);

  @override
  Future<ApiResult<OmniDynamicItem>> fetchDynamicDetail(String dynamicId) =>
      _ecosystemHelper.fetchDynamicDetail(dynamicId);

  @override
  Future<ApiResult<bool>> thumbDynamic({
    required String dynamicId,
    required bool like,
  }) =>
      _ecosystemHelper.thumbDynamic(dynamicId: dynamicId, like: like);

  @override
  Future<ApiResult<OmniCommentPage>> fetchTypedComments({
    required int oid,
    required int type,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) =>
      _ecosystemHelper.fetchTypedComments(
        oid: oid,
        type: type,
        sort: sort,
        nextOffset: nextOffset,
      );

  @override
  Future<ApiResult<OmniCommentItem>> addTypedComment({
    required int oid,
    required int type,
    required String message,
    int? rootRpid,
    int? parentRpid,
  }) =>
      _ecosystemHelper.addTypedComment(
        oid: oid,
        type: type,
        message: message,
        rootRpid: rootRpid,
        parentRpid: parentRpid,
      );

  @override
  Future<ApiResult<List<OmniPgcCardItem>>> fetchPgcIndex({
    int seasonType = 1,
    int page = 1,
  }) =>
      _ecosystemHelper.fetchPgcIndex(seasonType: seasonType, page: page);

  @override
  Future<ApiResult<List<OmniPgcTimelineDay>>> fetchPgcTimeline({
    int types = 1,
  }) =>
      _ecosystemHelper.fetchPgcTimeline(types: types);

  @override
  Future<ApiResult<List<OmniPgcCardItem>>> fetchMyFollowPgc({
    required int mid,
    int type = 1,
    int page = 1,
  }) =>
      _ecosystemHelper.fetchMyFollowPgc(mid: mid, type: type, page: page);

  @override
  Future<ApiResult<OmniPgcSeasonDetail>> fetchPgcSeasonDetail({
    int? seasonId,
    int? epId,
  }) =>
      _ecosystemHelper.fetchPgcSeasonDetail(seasonId: seasonId, epId: epId);

  @override
  Future<ApiResult<bool>> followPgcSeason({
    required int seasonId,
    required bool follow,
  }) =>
      _ecosystemHelper.followPgcSeason(seasonId: seasonId, follow: follow);

  @override
  Future<ApiResult<OmniPlayUrlData>> fetchPgcPlayUrl({
    required int epId,
    required int cid,
    int qn = 80,
  }) =>
      _ecosystemHelper.fetchPgcPlayUrl(epId: epId, cid: cid, qn: qn);

  @override
  Future<ApiResult<List<OmniLiveRoomCard>>> fetchFollowingLiveRooms({
    int page = 1,
  }) =>
      _ecosystemHelper.fetchFollowingLiveRooms(page: page);

  @override
  Future<ApiResult<List<OmniLiveRoomCard>>> fetchRecommendLiveRooms({
    int page = 1,
    int parentAreaId = 0,
    int areaId = 0,
  }) =>
      _ecosystemHelper.fetchRecommendLiveRooms(
        page: page,
        parentAreaId: parentAreaId,
        areaId: areaId,
      );

  @override
  Future<ApiResult<List<OmniLiveArea>>> fetchLiveAreas() =>
      _ecosystemHelper.fetchLiveAreas();

  @override
  Future<ApiResult<OmniLiveRoomInfo>> fetchLiveRoomInfo(int roomId) =>
      _ecosystemHelper.fetchLiveRoomInfo(roomId);

  @override
  Future<ApiResult<OmniLivePlayStream>> fetchLivePlayUrl({
    required int roomId,
    int qn = 10000,
  }) =>
      _ecosystemHelper.fetchLivePlayUrl(roomId: roomId, qn: qn);

  @override
  Future<ApiResult<OmniLiveDanmakuToken>> fetchLiveDanmakuToken(int roomId) =>
      _ecosystemHelper.fetchLiveDanmakuToken(roomId);

  @override
  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveDanmakuHistory(
    int roomId,
  ) =>
      _ecosystemHelper.fetchLiveDanmakuHistory(roomId);

  @override
  Future<ApiResult<bool>> sendLiveDanmaku({
    required int roomId,
    required String msg,
  }) =>
      _ecosystemHelper.sendLiveDanmaku(roomId: roomId, msg: msg);

  @override
  String get liveBuvid => _liveInteractiveHelper.liveBuvid;

  @override
  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveSuperChats(
    int roomId,
  ) =>
      _liveInteractiveHelper.fetchLiveSuperChats(roomId);

  @override
  Future<ApiResult<OmniLiveAnchorLot?>> fetchLiveAnchorLot(int roomId) =>
      _liveInteractiveHelper.fetchLiveAnchorLot(roomId);

  @override
  Future<ApiResult<bool>> joinLiveAnchorLot({
    required int roomId,
    required int lotId,
  }) =>
      _liveInteractiveHelper.joinLiveAnchorLot(roomId: roomId, lotId: lotId);

  @override
  Future<ApiResult<String>> drawLiveRedPocket({
    required int roomId,
    required int ruid,
    required int lotId,
  }) =>
      _liveInteractiveHelper.drawLiveRedPocket(
        roomId: roomId,
        ruid: ruid,
        lotId: lotId,
      );

  @override
  Future<ApiResult<List<OmniLiveEmotePackage>>> fetchLiveEmoticons(
    int roomId,
  ) =>
      _liveInteractiveHelper.fetchLiveEmoticons(roomId);

  @override
  Future<ApiResult<bool>> reportLiveLike({
    required int roomId,
    required int anchorUid,
    required int uid,
    int clickTime = 1,
  }) =>
      _liveInteractiveHelper.reportLiveLike(
        roomId: roomId,
        anchorUid: anchorUid,
        uid: uid,
        clickTime: clickTime,
      );

  @override
  Future<ApiResult<bool>> sendLiveDanmakuRich({
    required int roomId,
    required String msg,
    int dmType = 0,
    int replyMid = 0,
  }) =>
      _liveInteractiveHelper.sendLiveDanmakuRich(
        roomId: roomId,
        msg: msg,
        dmType: dmType,
        replyMid: replyMid,
      );

  @override
  Future<ApiResult<OmniLiveOnlineRankPage>> fetchLiveOnlineRank({
    required int roomId,
    required int ruid,
    int page = 1,
    int pageSize = 50,
  }) =>
      _liveAudienceHelper.fetchLiveOnlineRank(
        roomId: roomId,
        ruid: ruid,
        page: page,
        pageSize: pageSize,
      );

  @override
  Future<ApiResult<OmniLiveGuardListPage>> fetchLiveGuardList({
    required int roomId,
    required int ruid,
    int page = 1,
    int pageSize = 20,
  }) =>
      _liveAudienceHelper.fetchLiveGuardList(
        roomId: roomId,
        ruid: ruid,
        page: page,
        pageSize: pageSize,
      );

  @override
  Future<ApiResult<OmniUnreadSummary>> fetchUnreadSummary() =>
      _socialMessageHelper.fetchUnreadSummary();

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchReplyMessages({
    int? cursor,
    int? cursorTime,
  }) =>
      _socialMessageHelper.fetchReplyMessages(
        cursor: cursor,
        cursorTime: cursorTime,
      );

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchAtMessages({
    int? cursor,
    int? cursorTime,
  }) =>
      _socialMessageHelper.fetchAtMessages(
        cursor: cursor,
        cursorTime: cursorTime,
      );

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchLikeMessages({
    int? cursor,
    int? cursorTime,
  }) =>
      _socialMessageHelper.fetchLikeMessages(
        cursor: cursor,
        cursorTime: cursorTime,
      );

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchSystemMessages({
    int? cursor,
  }) =>
      _socialMessageHelper.fetchSystemMessages(cursor: cursor);

  @override
  Future<ApiResult<List<OmniWhisperSession>>> fetchWhisperSessions({
    int? endTs,
  }) =>
      _socialMessageHelper.fetchWhisperSessions(endTs: endTs);

  @override
  Future<ApiResult<List<OmniWhisperMessage>>> fetchWhisperMessages({
    required int talkerId,
    int size = 30,
  }) =>
      _socialMessageHelper.fetchWhisperMessages(talkerId: talkerId, size: size);

  @override
  Future<ApiResult<bool>> sendWhisperMessage({
    required int senderUid,
    required int receiverId,
    required String content,
    int msgType = 1,
  }) =>
      _socialMessageHelper.sendWhisperMessage(
        senderUid: senderUid,
        receiverId: receiverId,
        content: content,
        msgType: msgType,
      );

  @override
  Future<ApiResult<bool>> ackWhisperSession({
    required int talkerId,
    required int ackSeqno,
  }) =>
      _socialMessageHelper.ackWhisperSession(
        talkerId: talkerId,
        ackSeqno: ackSeqno,
      );
}
