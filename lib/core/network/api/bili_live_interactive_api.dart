import 'package:dio/dio.dart';

import '../../models/content_ecosystem.dart';
import '../bili_api_service.dart';
import '../bili_endpoints.dart';
import '../omni_http_client.dart';

/// Additive live-room interactive API (SuperChat fetch, Anchor Lot lottery,
/// Popularity Red Pocket, Live Emoticons, Like reporting, and buvid3 access).
///
/// Kept as a separate interface + safe extension on [BiliApiService] so all
/// existing test fakes remain 100% backward-compatible.
abstract interface class BiliLiveInteractiveApi {
  String get liveBuvid;

  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveSuperChats(int roomId);

  Future<ApiResult<OmniLiveAnchorLot?>> fetchLiveAnchorLot(int roomId);

  Future<ApiResult<bool>> joinLiveAnchorLot({
    required int roomId,
    required int lotId,
  });

  Future<ApiResult<String>> drawLiveRedPocket({
    required int roomId,
    required int ruid,
    required int lotId,
  });

  Future<ApiResult<List<OmniLiveEmotePackage>>> fetchLiveEmoticons(int roomId);

  Future<ApiResult<bool>> reportLiveLike({
    required int roomId,
    required int anchorUid,
    required int uid,
    int clickTime = 1,
  });

  Future<ApiResult<bool>> sendLiveDanmakuRich({
    required int roomId,
    required String msg,
    int dmType = 0,
    int replyMid = 0,
  });
}

extension BiliApiServiceLiveInteractiveExt on BiliApiService {
  String get liveBuvid {
    if (this is BiliLiveInteractiveApi) {
      return (this as BiliLiveInteractiveApi).liveBuvid;
    }
    return '';
  }

  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveSuperChats(int roomId) {
    if (this is BiliLiveInteractiveApi) {
      return (this as BiliLiveInteractiveApi).fetchLiveSuperChats(roomId);
    }
    return Future<ApiResult<List<OmniLiveChatMessage>>>.value(
      const ApiSuccess(<OmniLiveChatMessage>[]),
    );
  }

  Future<ApiResult<OmniLiveAnchorLot?>> fetchLiveAnchorLot(int roomId) {
    if (this is BiliLiveInteractiveApi) {
      return (this as BiliLiveInteractiveApi).fetchLiveAnchorLot(roomId);
    }
    return Future<ApiResult<OmniLiveAnchorLot?>>.value(
      const ApiSuccess<OmniLiveAnchorLot?>(null),
    );
  }

  Future<ApiResult<bool>> joinLiveAnchorLot({
    required int roomId,
    required int lotId,
  }) {
    if (this is BiliLiveInteractiveApi) {
      return (this as BiliLiveInteractiveApi).joinLiveAnchorLot(
        roomId: roomId,
        lotId: lotId,
      );
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<String>> drawLiveRedPocket({
    required int roomId,
    required int ruid,
    required int lotId,
  }) {
    if (this is BiliLiveInteractiveApi) {
      return (this as BiliLiveInteractiveApi).drawLiveRedPocket(
        roomId: roomId,
        ruid: ruid,
        lotId: lotId,
      );
    }
    return Future<ApiResult<String>>.value(const ApiSuccess('已参与抢红包'));
  }

  Future<ApiResult<List<OmniLiveEmotePackage>>> fetchLiveEmoticons(int roomId) {
    if (this is BiliLiveInteractiveApi) {
      return (this as BiliLiveInteractiveApi).fetchLiveEmoticons(roomId);
    }
    return Future<ApiResult<List<OmniLiveEmotePackage>>>.value(
      const ApiSuccess(<OmniLiveEmotePackage>[]),
    );
  }

  Future<ApiResult<bool>> reportLiveLike({
    required int roomId,
    required int anchorUid,
    required int uid,
    int clickTime = 1,
  }) {
    if (this is BiliLiveInteractiveApi) {
      return (this as BiliLiveInteractiveApi).reportLiveLike(
        roomId: roomId,
        anchorUid: anchorUid,
        uid: uid,
        clickTime: clickTime,
      );
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<bool>> sendLiveDanmakuRich({
    required int roomId,
    required String msg,
    int dmType = 0,
    int replyMid = 0,
  }) {
    if (this is BiliLiveInteractiveApi) {
      return (this as BiliLiveInteractiveApi).sendLiveDanmakuRich(
        roomId: roomId,
        msg: msg,
        dmType: dmType,
        replyMid: replyMid,
      );
    }
    return sendLiveDanmaku(roomId: roomId, msg: msg);
  }
}

/// Concrete HTTP implementation of [BiliLiveInteractiveApi].
class BiliLiveInteractiveApiHelper implements BiliLiveInteractiveApi {
  final OmniHttpClient _client;

  BiliLiveInteractiveApiHelper(this._client);

  @override
  String get liveBuvid => _client.cookieStore.buvid3;

  String _requireCsrf() => _client.cookieStore.csrf;

  bool _isAuthCode(int? code) => code == -101 || code == -111 || code == -403;

  static Options _liveOptions([int roomId = 0]) => Options(
        headers: <String, Object?>{
          'Referer': roomId > 0
              ? 'https://live.bilibili.com/$roomId'
              : BiliEndpoints.liveReferer,
          'Origin': 'https://live.bilibili.com',
        },
      );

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

  @override
  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveSuperChats(
    int roomId,
  ) =>
      _guarded('获取醒目留言失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.liveSuperChatList,
          queryParameters: <String, Object?>{'room_id': roomId},
          options: _liveOptions(roomId),
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取醒目留言失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取醒目留言失败').toString(),
            code: code,
          );
        }
        final rawList = body['data']?['list'] as List<dynamic>? ?? const [];
        final now = DateTime.now();
        final list = rawList
            .whereType<Map<String, dynamic>>()
            .map(OmniLiveChatMessage.fromSuperChatJson)
            .whereType<OmniLiveChatMessage>()
            .where((e) => !e.isExpiredAt(now))
            .toList(growable: false);
        return ApiSuccess(list);
      });

  @override
  Future<ApiResult<OmniLiveAnchorLot?>> fetchLiveAnchorLot(int roomId) =>
      _guarded('查询天选时刻失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.liveAnchorLotCheck,
          queryParameters: <String, Object?>{'roomid': roomId},
          options: _liveOptions(roomId),
        );
        final body = res.data;
        if (body == null) return const ApiSuccess<OmniLiveAnchorLot?>(null);
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return const ApiSuccess<OmniLiveAnchorLot?>(null);
        }
        final data = body['data'];
        if (data is! Map<String, dynamic>) {
          return const ApiSuccess<OmniLiveAnchorLot?>(null);
        }
        return ApiSuccess(OmniLiveAnchorLot.fromJson(data));
      });

  @override
  Future<ApiResult<bool>> joinLiveAnchorLot({
    required int roomId,
    required int lotId,
  }) =>
      _guarded('参与天选时刻失败', () async {
        final csrf = _requireCsrf();
        if (csrf.isEmpty) {
          return const ApiFailure('请先登录后参与抽奖', requiresLogin: true);
        }
        final res = await _client.dio.post<Map<String, dynamic>>(
          BiliEndpoints.liveAnchorLotJoin,
          data: <String, Object?>{
            'id': lotId,
            'platform': 'pc',
            'csrf_token': csrf,
            'csrf': csrf,
          },
          options: _liveOptions(roomId).copyWith(
            contentType: Headers.formUrlEncodedContentType,
          ),
        );
        final body = res.data;
        final code = (body?['code'] as num?)?.toInt();
        if (code == 0) return const ApiSuccess(true);
        return ApiFailure(
          (body?['message'] ?? '参与天选时刻失败').toString(),
          code: code,
          requiresLogin: _isAuthCode(code),
        );
      });

  @override
  Future<ApiResult<String>> drawLiveRedPocket({
    required int roomId,
    required int ruid,
    required int lotId,
  }) =>
      _guarded('参与人气红包失败', () async {
        final csrf = _requireCsrf();
        if (csrf.isEmpty) {
          return const ApiFailure('请先登录后抢红包', requiresLogin: true);
        }
        final res = await _client.dio.post<Map<String, dynamic>>(
          BiliEndpoints.liveRedPocketDraw,
          data: <String, Object?>{
            'lot_id': lotId,
            'room_id': roomId,
            'ruid': ruid,
            'spm_id': '444.8.red_envelope.extract',
            'jump_from': '',
            'session_id': '',
            'csrf_token': csrf,
            'csrf': csrf,
          },
          options: _liveOptions(roomId).copyWith(
            contentType: Headers.formUrlEncodedContentType,
          ),
        );
        final body = res.data;
        final code = (body?['code'] as num?)?.toInt();
        if (code == 0) {
          final joinMsg = (body?['data']?['join_status']?.toString() ?? '');
          return ApiSuccess(joinMsg.isNotEmpty ? '已参与人气红包抽奖' : '已参与人气红包');
        }
        return ApiFailure(
          (body?['message'] ?? '参与人气红包失败').toString(),
          code: code,
          requiresLogin: _isAuthCode(code),
        );
      });

  @override
  Future<ApiResult<List<OmniLiveEmotePackage>>> fetchLiveEmoticons(
    int roomId,
  ) =>
      _guarded('获取直播表情包失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.liveEmoticons,
          queryParameters: <String, Object?>{
            'platform': 'pc',
            'room_id': roomId,
          },
          options: _liveOptions(roomId),
        );
        final body = res.data;
        if (body == null) return const ApiSuccess(<OmniLiveEmotePackage>[]);
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) return const ApiSuccess(<OmniLiveEmotePackage>[]);
        final rawPkgs = body['data']?['data'] as List<dynamic>? ?? const [];
        final packages = <OmniLiveEmotePackage>[];
        for (final pkg in rawPkgs.whereType<Map<String, dynamic>>()) {
          final pkgId = (pkg['pkg_id'] as num?)?.toInt() ?? 0;
          final pkgType = (pkg['pkg_type'] as num?)?.toInt() ?? 0;
          final pkgName = (pkg['pkg_name'] ?? '').toString().trim();
          final rawEmotes = pkg['emoticons'] as List<dynamic>? ?? const [];
          final isBig = pkgType != 3; // pkg_type == 3 is standard small emoji
          final emotes = rawEmotes
              .whereType<Map<String, dynamic>>()
              .map((e) => OmniLiveEmoteItem.fromJson(e, isBigEmote: isBig))
              .where((e) => e.url.isNotEmpty && (e.emoji.isNotEmpty || e.uniqueId.isNotEmpty))
              .toList(growable: false);
          if (emotes.isNotEmpty) {
            packages.add(
              OmniLiveEmotePackage(
                pkgId: pkgId,
                pkgName: pkgName.isNotEmpty ? pkgName : '表情',
                coverUrl: (pkg['current_cover'] ?? '').toString(),
                emotes: emotes,
              ),
            );
          }
        }
        return ApiSuccess(packages);
      });

  @override
  Future<ApiResult<bool>> reportLiveLike({
    required int roomId,
    required int anchorUid,
    required int uid,
    int clickTime = 1,
  }) =>
      _guarded('直播间点赞失败', () async {
        final csrf = _requireCsrf();
        if (csrf.isEmpty) {
          return const ApiFailure('请先登录后点赞', requiresLogin: true);
        }
        final signed = await _client.wbiSigner.sign(<String, Object?>{
          'click_time': clickTime.clamp(1, 50),
          'room_id': roomId,
          'uid': uid,
          if (anchorUid > 0) 'anchor_id': anchorUid,
          'web_location': '444.8',
          'csrf': csrf,
        });
        final res = await _client.dio.post<Map<String, dynamic>>(
          BiliEndpoints.liveLikeReport,
          data: signed,
          options: _liveOptions(roomId).copyWith(
            contentType: Headers.formUrlEncodedContentType,
          ),
        );
        final body = res.data;
        final code = (body?['code'] as num?)?.toInt();
        if (code == 0) return const ApiSuccess(true);
        return ApiFailure(
          (body?['message'] ?? '直播间点赞失败').toString(),
          code: code,
          requiresLogin: _isAuthCode(code),
        );
      });

  @override
  Future<ApiResult<bool>> sendLiveDanmakuRich({
    required int roomId,
    required String msg,
    int dmType = 0,
    int replyMid = 0,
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
          options: _liveOptions(roomId),
          data: FormData.fromMap(<String, Object?>{
            'bubble': 0,
            'msg': msg,
            'color': 16777215,
            'mode': 1,
            if (dmType > 0) 'dm_type': dmType,
            'room_type': 0,
            'jumpfrom': 0,
            'reply_mid': replyMid,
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

/// Additive live-room audience rank & guard top-list API.
abstract interface class BiliLiveAudienceApi {
  Future<ApiResult<OmniLiveOnlineRankPage>> fetchLiveOnlineRank({
    required int roomId,
    required int ruid,
    int page = 1,
    int pageSize = 50,
  });

  Future<ApiResult<OmniLiveGuardListPage>> fetchLiveGuardList({
    required int roomId,
    required int ruid,
    int page = 1,
    int pageSize = 20,
  });
}

extension BiliApiServiceLiveAudienceExt on BiliApiService {
  Future<ApiResult<OmniLiveOnlineRankPage>> fetchLiveOnlineRank({
    required int roomId,
    required int ruid,
    int page = 1,
    int pageSize = 50,
  }) {
    if (this is BiliLiveAudienceApi) {
      return (this as BiliLiveAudienceApi).fetchLiveOnlineRank(
        roomId: roomId,
        ruid: ruid,
        page: page,
        pageSize: pageSize,
      );
    }
    return Future<ApiResult<OmniLiveOnlineRankPage>>.value(
      const ApiSuccess(
        OmniLiveOnlineRankPage(
          onlineNum: 0,
          items: <OmniLiveAudienceMember>[],
        ),
      ),
    );
  }

  Future<ApiResult<OmniLiveGuardListPage>> fetchLiveGuardList({
    required int roomId,
    required int ruid,
    int page = 1,
    int pageSize = 20,
  }) {
    if (this is BiliLiveAudienceApi) {
      return (this as BiliLiveAudienceApi).fetchLiveGuardList(
        roomId: roomId,
        ruid: ruid,
        page: page,
        pageSize: pageSize,
      );
    }
    return Future<ApiResult<OmniLiveGuardListPage>>.value(
      const ApiSuccess(
        OmniLiveGuardListPage(
          totalCount: 0,
          items: <OmniLiveAudienceMember>[],
        ),
      ),
    );
  }
}

/// Concrete HTTP implementation of [BiliLiveAudienceApi].
class BiliLiveAudienceApiHelper implements BiliLiveAudienceApi {
  final OmniHttpClient _client;

  BiliLiveAudienceApiHelper(this._client);

  static Options _liveOptions([int roomId = 0]) => Options(
        headers: <String, Object?>{
          'Referer': roomId > 0
              ? 'https://live.bilibili.com/$roomId'
              : BiliEndpoints.liveReferer,
          'Origin': 'https://live.bilibili.com',
        },
      );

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

  @override
  Future<ApiResult<OmniLiveOnlineRankPage>> fetchLiveOnlineRank({
    required int roomId,
    required int ruid,
    int page = 1,
    int pageSize = 50,
  }) =>
      _guarded('获取高能观众榜失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.liveOnlineGoldRank,
          queryParameters: <String, Object?>{
            'ruid': ruid,
            'roomId': roomId,
            'page': page,
            'pageSize': pageSize,
          },
          options: _liveOptions(roomId),
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取高能观众榜失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取高能观众榜失败').toString(),
            code: code,
          );
        }
        final data = body['data'] as Map<String, dynamic>? ?? const {};
        final onlineNum =
            (data['onlineNum'] as num?)?.toInt() ??
            (data['count'] as num?)?.toInt() ??
            0;
        final rawList =
            (data['OnlineRankItem'] ??
                    data['onlineRankItem'] ??
                    data['list'])
                as List<dynamic>? ??
            const [];
        final offset = (page - 1) * pageSize;
        final items = <OmniLiveAudienceMember>[];
        for (var i = 0; i < rawList.length; i++) {
          final entry = rawList[i];
          if (entry is Map<String, dynamic>) {
            final parsed = OmniLiveAudienceMember.fromOnlineRankJson(
              entry,
              fallbackRank: offset + i + 1,
            );
            if (parsed.uid > 0 || parsed.uname.isNotEmpty) {
              items.add(parsed);
            }
          }
        }
        return ApiSuccess(
          OmniLiveOnlineRankPage(
            onlineNum: onlineNum,
            items: items,
            hasMore: items.length >= pageSize,
          ),
        );
      });

  @override
  Future<ApiResult<OmniLiveGuardListPage>> fetchLiveGuardList({
    required int roomId,
    required int ruid,
    int page = 1,
    int pageSize = 20,
  }) =>
      _guarded('获取大航海列表失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.liveGuardTopList,
          queryParameters: <String, Object?>{
            'roomid': roomId,
            'ruid': ruid,
            'page': page,
            'page_size': pageSize,
          },
          options: _liveOptions(roomId),
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取大航海列表失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取大航海列表失败').toString(),
            code: code,
          );
        }
        final data = body['data'] as Map<String, dynamic>? ?? const {};
        final info = data['info'] as Map<String, dynamic>? ?? const {};
        final totalCount = (info['num'] as num?)?.toInt() ?? 0;
        final totalPages = (info['page'] as num?)?.toInt() ?? 1;

        final items = <OmniLiveAudienceMember>[];
        final seenUids = <int>{};
        void appendRaw(dynamic rawList) {
          if (rawList is! List) return;
          for (final entry in rawList) {
            if (entry is! Map<String, dynamic>) continue;
            final parsed = OmniLiveAudienceMember.fromGuardJson(
              entry,
              fallbackRank: items.length + 1,
            );
            if (parsed.uid > 0 && !seenUids.add(parsed.uid)) continue;
            if (parsed.uid > 0 || parsed.uname.isNotEmpty) {
              items.add(parsed);
            }
          }
        }

        if (page == 1) {
          appendRaw(data['top3']);
        }
        appendRaw(data['list']);
        return ApiSuccess(
          OmniLiveGuardListPage(
            totalCount: totalCount > 0 ? totalCount : items.length,
            items: items,
            hasMore: page < totalPages,
          ),
        );
      });
}
