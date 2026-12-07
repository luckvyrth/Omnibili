import 'package:dio/dio.dart';

import '../../models/user_profile.dart';
import '../../player/danmaku_block_filter.dart';
import '../bili_api_service.dart';
import '../bili_endpoints.dart';
import '../omni_http_client.dart';

/// Modular write APIs for comments, danmaku blocklist sync, favorites CRUD,
/// history management, and watch-later management.
abstract interface class BiliAssetsWriteApi {
  Future<ApiResult<bool>> hateComment({
    required int aid,
    required int rpid,
    required bool hate,
  });

  Future<ApiResult<bool>> deleteComment({
    required int aid,
    required int rpid,
  });

  Future<ApiResult<List<OmniDanmakuBlockRule>>> fetchDanmakuBlockRules();

  Future<ApiResult<OmniDanmakuBlockRule>> addDanmakuBlockRule({
    required int type,
    required String filter,
  });

  Future<ApiResult<bool>> deleteDanmakuBlockRule(int ruleId);

  Future<ApiResult<OmniFavFolder>> createFavFolder({
    required String title,
    String intro = '',
    bool isPublic = true,
  });

  Future<ApiResult<bool>> editFavFolder({
    required int mediaId,
    required String title,
    String intro = '',
    bool isPublic = true,
  });

  Future<ApiResult<bool>> deleteFavFolder(int mediaId);

  Future<ApiResult<bool>> deleteHistoryItem({
    required String business,
    required int oid,
  });

  Future<ApiResult<bool>> clearHistory();

  Future<ApiResult<bool>> fetchHistoryPaused();

  Future<ApiResult<bool>> setHistoryPaused(bool paused);

  Future<ApiResult<bool>> addToWatchLater({required int aid});

  Future<ApiResult<bool>> removeFromWatchLater({required int aid});

  Future<ApiResult<bool>> clearWatchLater();
}

/// Safe extension on [BiliApiService] so existing test fakes remain compatible.
extension BiliApiServiceAssetsWriteExt on BiliApiService {
  Future<ApiResult<bool>> hateComment({
    required int aid,
    required int rpid,
    required bool hate,
  }) {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).hateComment(
        aid: aid,
        rpid: rpid,
        hate: hate,
      );
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<bool>> deleteComment({
    required int aid,
    required int rpid,
  }) {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).deleteComment(aid: aid, rpid: rpid);
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<List<OmniDanmakuBlockRule>>> fetchDanmakuBlockRules() {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).fetchDanmakuBlockRules();
    }
    return Future<ApiResult<List<OmniDanmakuBlockRule>>>.value(
      const ApiSuccess(<OmniDanmakuBlockRule>[]),
    );
  }

  Future<ApiResult<OmniDanmakuBlockRule>> addDanmakuBlockRule({
    required int type,
    required String filter,
  }) {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).addDanmakuBlockRule(
        type: type,
        filter: filter,
      );
    }
    return Future<ApiResult<OmniDanmakuBlockRule>>.value(
      ApiSuccess(OmniDanmakuBlockRule(type: type, filter: filter)),
    );
  }

  Future<ApiResult<bool>> deleteDanmakuBlockRule(int ruleId) {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).deleteDanmakuBlockRule(ruleId);
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<OmniFavFolder>> createFavFolder({
    required String title,
    String intro = '',
    bool isPublic = true,
  }) {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).createFavFolder(
        title: title,
        intro: intro,
        isPublic: isPublic,
      );
    }
    return Future<ApiResult<OmniFavFolder>>.value(
      ApiSuccess(OmniFavFolder(id: 1, title: title, mediaCount: 0)),
    );
  }

  Future<ApiResult<bool>> editFavFolder({
    required int mediaId,
    required String title,
    String intro = '',
    bool isPublic = true,
  }) {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).editFavFolder(
        mediaId: mediaId,
        title: title,
        intro: intro,
        isPublic: isPublic,
      );
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<bool>> deleteFavFolder(int mediaId) {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).deleteFavFolder(mediaId);
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<bool>> deleteHistoryItem({
    required String business,
    required int oid,
  }) {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).deleteHistoryItem(
        business: business,
        oid: oid,
      );
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<bool>> clearHistory() {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).clearHistory();
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<bool>> fetchHistoryPaused() {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).fetchHistoryPaused();
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(false));
  }

  Future<ApiResult<bool>> setHistoryPaused(bool paused) {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).setHistoryPaused(paused);
    }
    return Future<ApiResult<bool>>.value(ApiSuccess(paused));
  }

  Future<ApiResult<bool>> addToWatchLater({required int aid}) {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).addToWatchLater(aid: aid);
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<bool>> removeFromWatchLater({required int aid}) {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).removeFromWatchLater(aid: aid);
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<bool>> clearWatchLater() {
    if (this is BiliAssetsWriteApi) {
      return (this as BiliAssetsWriteApi).clearWatchLater();
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }
}

/// Concrete [BiliAssetsWriteApi] implementation backed by [OmniHttpClient].
class BiliAssetsWriteApiHelper implements BiliAssetsWriteApi {
  final OmniHttpClient _client;

  const BiliAssetsWriteApiHelper(this._client);

  Future<ApiResult<Map<String, dynamic>>> _postForm(
    String path,
    Map<String, Object?> data,
  ) async {
    final csrf = _client.cookieStore.csrf;
    if (!_client.cookieStore.isLoggedIn || csrf.isEmpty) {
      return const ApiFailure('请先扫码登录后操作', requiresLogin: true);
    }
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        path,
        data: <String, Object?>{...data, 'csrf': csrf},
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final body = res.data;
      if (body == null) return const ApiFailure('请求失败，未返回数据');
      final code = (body['code'] as num?)?.toInt();
      if (code != 0) {
        return ApiFailure(
          (body['message'] ?? '操作失败').toString(),
          code: code,
          requiresLogin: code == -101 || code == -111,
        );
      }
      return ApiSuccess(body);
    } on DioException catch (e) {
      return ApiFailure(e.message ?? '网络请求异常');
    } catch (e) {
      return ApiFailure('操作异常: $e');
    }
  }

  @override
  Future<ApiResult<bool>> hateComment({
    required int aid,
    required int rpid,
    required bool hate,
  }) async {
    final res = await _postForm(BiliEndpoints.replyHate, <String, Object?>{
      'type': 1,
      'oid': aid,
      'rpid': rpid,
      'action': hate ? 1 : 0,
    });
    return switch (res) {
      ApiSuccess() => const ApiSuccess(true),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }

  @override
  Future<ApiResult<bool>> deleteComment({
    required int aid,
    required int rpid,
  }) async {
    final res = await _postForm(BiliEndpoints.replyDel, <String, Object?>{
      'type': 1,
      'oid': aid,
      'rpid': rpid,
    });
    return switch (res) {
      ApiSuccess() => const ApiSuccess(true),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }

  @override
  Future<ApiResult<List<OmniDanmakuBlockRule>>> fetchDanmakuBlockRules() async {
    if (!_client.cookieStore.isLoggedIn) {
      return const ApiSuccess(<OmniDanmakuBlockRule>[]);
    }
    try {
      final res = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.danmakuFilterList,
      );
      final body = res.data;
      if (body == null || body['code'] != 0) {
        return ApiFailure(
          (body?['message'] ?? '获取弹幕屏蔽词失败').toString(),
          code: (body?['code'] as num?)?.toInt(),
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final rawList = data['rule'] as List<dynamic>? ?? const [];
      final rules = rawList
          .whereType<Map<String, dynamic>>()
          .map(OmniDanmakuBlockRule.fromJson)
          .where((r) => r.filter.isNotEmpty)
          .toList(growable: false);
      return ApiSuccess(rules);
    } on DioException catch (e) {
      return ApiFailure(e.message ?? '获取弹幕屏蔽词异常');
    } catch (e) {
      return ApiFailure('解析弹幕屏蔽词异常: $e');
    }
  }

  @override
  Future<ApiResult<OmniDanmakuBlockRule>> addDanmakuBlockRule({
    required int type,
    required String filter,
  }) async {
    final res = await _postForm(BiliEndpoints.danmakuFilterAdd, <String, Object?>{
      'type': type,
      'filter': filter,
    });
    return switch (res) {
      ApiSuccess(:final data) => ApiSuccess(
          OmniDanmakuBlockRule.fromJson(
            data['data'] as Map<String, dynamic>? ??
                <String, dynamic>{'type': type, 'filter': filter},
          ),
        ),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }

  @override
  Future<ApiResult<bool>> deleteDanmakuBlockRule(int ruleId) async {
    final res = await _postForm(BiliEndpoints.danmakuFilterDel, <String, Object?>{
      'ids': ruleId,
    });
    return switch (res) {
      ApiSuccess() => const ApiSuccess(true),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }

  @override
  Future<ApiResult<OmniFavFolder>> createFavFolder({
    required String title,
    String intro = '',
    bool isPublic = true,
  }) async {
    final res = await _postForm(BiliEndpoints.favFolderAdd, <String, Object?>{
      'title': title,
      'intro': intro,
      'privacy': isPublic ? 0 : 1,
      'cover': '',
    });
    return switch (res) {
      ApiSuccess(:final data) => ApiSuccess(
          OmniFavFolder.fromJson(data['data'] as Map<String, dynamic>? ?? const {}),
        ),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }

  @override
  Future<ApiResult<bool>> editFavFolder({
    required int mediaId,
    required String title,
    String intro = '',
    bool isPublic = true,
  }) async {
    final res = await _postForm(BiliEndpoints.favFolderEdit, <String, Object?>{
      'media_id': mediaId,
      'title': title,
      'intro': intro,
      'privacy': isPublic ? 0 : 1,
      'cover': '',
    });
    return switch (res) {
      ApiSuccess() => const ApiSuccess(true),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }

  @override
  Future<ApiResult<bool>> deleteFavFolder(int mediaId) async {
    final res = await _postForm(BiliEndpoints.favFolderDel, <String, Object?>{
      'media_ids': mediaId.toString(),
      'platform': 'web',
    });
    return switch (res) {
      ApiSuccess() => const ApiSuccess(true),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }

  @override
  Future<ApiResult<bool>> deleteHistoryItem({
    required String business,
    required int oid,
  }) async {
    final res = await _postForm(BiliEndpoints.historyDelete, <String, Object?>{
      'kid': '${business}_$oid',
      'jsonp': 'jsonp',
    });
    return switch (res) {
      ApiSuccess() => const ApiSuccess(true),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }

  @override
  Future<ApiResult<bool>> clearHistory() async {
    final res = await _postForm(BiliEndpoints.historyClear, <String, Object?>{
      'jsonp': 'jsonp',
    });
    return switch (res) {
      ApiSuccess() => const ApiSuccess(true),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }

  @override
  Future<ApiResult<bool>> fetchHistoryPaused() async {
    if (!_client.cookieStore.isLoggedIn) return const ApiSuccess(false);
    try {
      final res = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.historyShadow,
        queryParameters: const <String, Object?>{'jsonp': 'jsonp'},
      );
      final body = res.data;
      if (body == null || body['code'] != 0) return const ApiSuccess(false);
      return ApiSuccess(body['data'] == true);
    } catch (_) {
      return const ApiSuccess(false);
    }
  }

  @override
  Future<ApiResult<bool>> setHistoryPaused(bool paused) async {
    final res = await _postForm(BiliEndpoints.historyShadowSet, <String, Object?>{
      'switch': paused,
      'jsonp': 'jsonp',
    });
    return switch (res) {
      ApiSuccess() => ApiSuccess(paused),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }

  @override
  Future<ApiResult<bool>> addToWatchLater({required int aid}) async {
    final res = await _postForm(BiliEndpoints.toViewAdd, <String, Object?>{
      'aid': aid,
    });
    return switch (res) {
      ApiSuccess() => const ApiSuccess(true),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }

  @override
  Future<ApiResult<bool>> removeFromWatchLater({required int aid}) async {
    final res = await _postForm(BiliEndpoints.toViewDel, <String, Object?>{
      'resources': aid.toString(),
    });
    return switch (res) {
      ApiSuccess() => const ApiSuccess(true),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }

  @override
  Future<ApiResult<bool>> clearWatchLater() async {
    final res = await _postForm(BiliEndpoints.toViewClear, const <String, Object?>{});
    return switch (res) {
      ApiSuccess() => const ApiSuccess(true),
      ApiFailure(:final message, :final code, :final requiresLogin) =>
        ApiFailure(message, code: code, requiresLogin: requiresLogin),
    };
  }
}
