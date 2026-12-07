import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';

import '../../models/social_message.dart';
import '../bili_api_service.dart';
import '../bili_endpoints.dart';
import '../omni_http_client.dart';

/// Modular P3 social notification & whisper IM APIs.
abstract interface class BiliSocialMessageApi {
  Future<ApiResult<OmniUnreadSummary>> fetchUnreadSummary();

  Future<ApiResult<List<OmniMessageFeedItem>>> fetchReplyMessages({
    int? cursor,
    int? cursorTime,
  });

  Future<ApiResult<List<OmniMessageFeedItem>>> fetchAtMessages({
    int? cursor,
    int? cursorTime,
  });

  Future<ApiResult<List<OmniMessageFeedItem>>> fetchLikeMessages({
    int? cursor,
    int? cursorTime,
  });

  Future<ApiResult<List<OmniMessageFeedItem>>> fetchSystemMessages({
    int? cursor,
  });

  Future<ApiResult<List<OmniWhisperSession>>> fetchWhisperSessions({
    int? endTs,
  });

  Future<ApiResult<List<OmniWhisperMessage>>> fetchWhisperMessages({
    required int talkerId,
    int size = 30,
  });

  Future<ApiResult<bool>> sendWhisperMessage({
    required int senderUid,
    required int receiverId,
    required String content,
    int msgType = 1,
  });

  Future<ApiResult<bool>> ackWhisperSession({
    required int talkerId,
    required int ackSeqno,
  });
}

/// Safe extension on [BiliApiService] keeping existing test fakes compatible.
extension BiliApiServiceSocialMessageExt on BiliApiService {
  Future<ApiResult<OmniUnreadSummary>> fetchUnreadSummary() {
    if (this is BiliSocialMessageApi) {
      return (this as BiliSocialMessageApi).fetchUnreadSummary();
    }
    return Future<ApiResult<OmniUnreadSummary>>.value(
      const ApiSuccess(OmniUnreadSummary()),
    );
  }

  Future<ApiResult<List<OmniMessageFeedItem>>> fetchReplyMessages({
    int? cursor,
    int? cursorTime,
  }) {
    if (this is BiliSocialMessageApi) {
      return (this as BiliSocialMessageApi).fetchReplyMessages(
        cursor: cursor,
        cursorTime: cursorTime,
      );
    }
    return Future<ApiResult<List<OmniMessageFeedItem>>>.value(
      const ApiSuccess(<OmniMessageFeedItem>[]),
    );
  }

  Future<ApiResult<List<OmniMessageFeedItem>>> fetchAtMessages({
    int? cursor,
    int? cursorTime,
  }) {
    if (this is BiliSocialMessageApi) {
      return (this as BiliSocialMessageApi).fetchAtMessages(
        cursor: cursor,
        cursorTime: cursorTime,
      );
    }
    return Future<ApiResult<List<OmniMessageFeedItem>>>.value(
      const ApiSuccess(<OmniMessageFeedItem>[]),
    );
  }

  Future<ApiResult<List<OmniMessageFeedItem>>> fetchLikeMessages({
    int? cursor,
    int? cursorTime,
  }) {
    if (this is BiliSocialMessageApi) {
      return (this as BiliSocialMessageApi).fetchLikeMessages(
        cursor: cursor,
        cursorTime: cursorTime,
      );
    }
    return Future<ApiResult<List<OmniMessageFeedItem>>>.value(
      const ApiSuccess(<OmniMessageFeedItem>[]),
    );
  }

  Future<ApiResult<List<OmniMessageFeedItem>>> fetchSystemMessages({
    int? cursor,
  }) {
    if (this is BiliSocialMessageApi) {
      return (this as BiliSocialMessageApi)
          .fetchSystemMessages(cursor: cursor);
    }
    return Future<ApiResult<List<OmniMessageFeedItem>>>.value(
      const ApiSuccess(<OmniMessageFeedItem>[]),
    );
  }

  Future<ApiResult<List<OmniWhisperSession>>> fetchWhisperSessions({
    int? endTs,
  }) {
    if (this is BiliSocialMessageApi) {
      return (this as BiliSocialMessageApi)
          .fetchWhisperSessions(endTs: endTs);
    }
    return Future<ApiResult<List<OmniWhisperSession>>>.value(
      const ApiSuccess(<OmniWhisperSession>[]),
    );
  }

  Future<ApiResult<List<OmniWhisperMessage>>> fetchWhisperMessages({
    required int talkerId,
    int size = 30,
  }) {
    if (this is BiliSocialMessageApi) {
      return (this as BiliSocialMessageApi).fetchWhisperMessages(
        talkerId: talkerId,
        size: size,
      );
    }
    return Future<ApiResult<List<OmniWhisperMessage>>>.value(
      const ApiSuccess(<OmniWhisperMessage>[]),
    );
  }

  Future<ApiResult<bool>> sendWhisperMessage({
    required int senderUid,
    required int receiverId,
    required String content,
    int msgType = 1,
  }) {
    if (this is BiliSocialMessageApi) {
      return (this as BiliSocialMessageApi).sendWhisperMessage(
        senderUid: senderUid,
        receiverId: receiverId,
        content: content,
        msgType: msgType,
      );
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }

  Future<ApiResult<bool>> ackWhisperSession({
    required int talkerId,
    required int ackSeqno,
  }) {
    if (this is BiliSocialMessageApi) {
      return (this as BiliSocialMessageApi).ackWhisperSession(
        talkerId: talkerId,
        ackSeqno: ackSeqno,
      );
    }
    return Future<ApiResult<bool>>.value(const ApiSuccess(true));
  }
}

/// Concrete [BiliSocialMessageApi] backed by [OmniHttpClient].
class BiliSocialMessageApiHelper implements BiliSocialMessageApi {
  final OmniHttpClient _client;
  static final Random _rand = Random();

  BiliSocialMessageApiHelper(this._client);

  String _csrf() => _client.cookieStore.csrf;
  bool _isAuthCode(int? code) => code == -101 || code == -111 || code == -403;

  Future<ApiResult<T>> _guarded<T>(
    String fallback,
    Future<ApiResult<T>> Function() run,
  ) async {
    try {
      return await run();
    } on DioException catch (e) {
      return ApiFailure('$fallback: ${e.message ?? e.type.name}');
    } catch (e) {
      return ApiFailure('$fallback: $e');
    }
  }

  String _newDevId() {
    String hex(int len) => List<String>.generate(
          len,
          (_) => _rand.nextInt(16).toRadixString(16).toUpperCase(),
        ).join();
    return '${hex(8)}-${hex(4)}-4${hex(3)}-8${hex(3)}-${hex(12)}';
  }

  @override
  Future<ApiResult<OmniUnreadSummary>> fetchUnreadSummary() =>
      _guarded('获取未读消息失败', () async {
        final feedRes = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.msgFeedUnread,
          queryParameters: const <String, Object?>{
            'build': 0,
            'mobi_app': 'web',
          },
        );
        final feedBody = feedRes.data;
        final feedCode = (feedBody?['code'] as num?)?.toInt();
        if (feedCode != 0) {
          return ApiFailure(
            (feedBody?['message'] ?? '获取未读消息失败').toString(),
            code: feedCode,
            requiresLogin: _isAuthCode(feedCode),
          );
        }
        final fd = feedBody?['data'] as Map<String, dynamic>? ?? const {};
        var summary = OmniUnreadSummary(
          reply: (fd['reply'] as num?)?.toInt() ?? 0,
          at: (fd['at'] as num?)?.toInt() ?? 0,
          like: (fd['like'] as num?)?.toInt() ?? 0,
          sysMsg: (fd['sys_msg'] as num?)?.toInt() ?? 0,
        );

        try {
          final imRes = await _client.dio.get<Map<String, dynamic>>(
            BiliEndpoints.msgSingleUnread,
            queryParameters: const <String, Object?>{
              'unread_type': 0,
              'show_unfollow_list': 1,
              'build': 0,
              'mobi_app': 'web',
            },
          );
          final imBody = imRes.data;
          if ((imBody?['code'] as num?)?.toInt() == 0) {
            final im = imBody?['data'] as Map<String, dynamic>? ?? const {};
            summary = summary.copyWith(
              whisperUnfollow:
                  (im['unfollow_unread'] as num?)?.toInt() ?? 0,
              whisperFollow: (im['follow_unread'] as num?)?.toInt() ?? 0,
            );
          }
        } catch (_) {}

        return ApiSuccess(summary);
      });

  Future<ApiResult<List<OmniMessageFeedItem>>> _fetchFeed({
    required String path,
    required String timeKey,
    required OmniMessageFeedItem Function(Map<String, dynamic>) mapper,
    int? cursor,
    int? cursorTime,
  }) =>
      _guarded('获取消息列表失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          path,
          queryParameters: <String, Object?>{
            'id': ?cursor,
            timeKey: ?cursorTime,
            'platform': 'web',
            'mobi_app': 'web',
            'build': 0,
          },
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取消息列表失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取消息列表失败').toString(),
            code: code,
            requiresLogin: _isAuthCode(code),
          );
        }
        final data = body['data'] as Map<String, dynamic>? ?? const {};
        final list = data['items'] as List<dynamic>? ??
            (data['total']?['items'] as List<dynamic>? ?? const []);
        final items = list
            .whereType<Map<String, dynamic>>()
            .map(mapper)
            .toList(growable: false);
        return ApiSuccess(items);
      });

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchReplyMessages({
    int? cursor,
    int? cursorTime,
  }) =>
      _fetchFeed(
        path: BiliEndpoints.msgFeedReply,
        timeKey: 'reply_time',
        mapper: OmniMessageFeedItem.fromReplyJson,
        cursor: cursor,
        cursorTime: cursorTime,
      );

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchAtMessages({
    int? cursor,
    int? cursorTime,
  }) =>
      _fetchFeed(
        path: BiliEndpoints.msgFeedAt,
        timeKey: 'at_time',
        mapper: OmniMessageFeedItem.fromAtJson,
        cursor: cursor,
        cursorTime: cursorTime,
      );

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchLikeMessages({
    int? cursor,
    int? cursorTime,
  }) =>
      _fetchFeed(
        path: BiliEndpoints.msgFeedLike,
        timeKey: 'like_time',
        mapper: OmniMessageFeedItem.fromLikeJson,
        cursor: cursor,
        cursorTime: cursorTime,
      );

  @override
  Future<ApiResult<List<OmniMessageFeedItem>>> fetchSystemMessages({
    int? cursor,
  }) =>
      _guarded('获取系统通知失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.msgSysNotify,
          queryParameters: <String, Object?>{
            'cursor': ?cursor,
            'page_size': 20,
            'mobi_app': 'web',
            'build': 0,
          },
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取系统通知失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取系统通知失败').toString(),
            code: code,
            requiresLogin: _isAuthCode(code),
          );
        }
        final list = body['data'] as List<dynamic>? ?? const [];
        final items = list
            .whereType<Map<String, dynamic>>()
            .map(OmniMessageFeedItem.fromSystemJson)
            .toList(growable: false);
        return ApiSuccess(items);
      });

  @override
  Future<ApiResult<List<OmniWhisperSession>>> fetchWhisperSessions({
    int? endTs,
  }) =>
      _guarded('获取私信会话失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.whisperSessions,
          queryParameters: <String, Object?>{
            'session_type': 1,
            'group_fold': 1,
            'unfollow_fold': 0,
            'sort_rule': 2,
            'end_ts': ?endTs,
            'build': 0,
            'mobi_app': 'web',
          },
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取私信会话失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取私信会话失败').toString(),
            code: code,
            requiresLogin: _isAuthCode(code),
          );
        }
        final list =
            body['data']?['session_list'] as List<dynamic>? ?? const [];
        final sessions = list
            .whereType<Map<String, dynamic>>()
            .map(OmniWhisperSession.fromJson)
            .where((s) => s.talkerId > 0)
            .toList(growable: false);
        return ApiSuccess(sessions);
      });

  @override
  Future<ApiResult<List<OmniWhisperMessage>>> fetchWhisperMessages({
    required int talkerId,
    int size = 30,
  }) =>
      _guarded('获取私信记录失败', () async {
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.whisperFetchMsgs,
          queryParameters: <String, Object?>{
            'talker_id': talkerId,
            'session_type': 1,
            'size': size,
            'sender_device_id': 1,
            'build': 0,
            'mobi_app': 'web',
          },
        );
        final body = res.data;
        if (body == null) return const ApiFailure('获取私信记录失败');
        final code = (body['code'] as num?)?.toInt();
        if (code != 0) {
          return ApiFailure(
            (body['message'] ?? '获取私信记录失败').toString(),
            code: code,
            requiresLogin: _isAuthCode(code),
          );
        }
        final raw = body['data']?['messages'] as List<dynamic>? ?? const [];
        final msgs = raw
            .whereType<Map<String, dynamic>>()
            .map(OmniWhisperMessage.fromSessionMsgJson)
            .toList()
            .reversed
            .toList(growable: false);
        return ApiSuccess(msgs);
      });

  @override
  Future<ApiResult<bool>> sendWhisperMessage({
    required int senderUid,
    required int receiverId,
    required String content,
    int msgType = 1,
  }) =>
      _guarded('发送私信失败', () async {
        final csrf = _csrf();
        if (csrf.isEmpty || senderUid <= 0) {
          return const ApiFailure('请先登录后发送私信', requiresLogin: true);
        }
        final devId = _newDevId();
        final payload = <String, Object?>{
          'msg[sender_uid]': senderUid,
          'msg[receiver_id]': receiverId,
          'msg[receiver_type]': 1,
          'msg[msg_type]': msgType,
          'msg[msg_status]': 0,
          'msg[dev_id]': devId,
          'msg[timestamp]': DateTime.now().millisecondsSinceEpoch ~/ 1000,
          'msg[new_face_version]': 1,
          'msg[content]': jsonEncode(<String, Object?>{'content': content}),
          'from_firework': 0,
          'build': 0,
          'mobi_app': 'web',
          'csrf_token': csrf,
          'csrf': csrf,
        };
        final signed = await _client.wbiSigner.sign(<String, Object?>{
          'w_sender_uid': senderUid,
          'w_receiver_id': receiverId,
          'w_dev_id': devId,
        });
        final res = await _client.dio.post<Map<String, dynamic>>(
          BiliEndpoints.whisperSendMsg,
          queryParameters: <String, Object?>{
            'w_sender_uid': senderUid,
            'w_receiver_id': receiverId,
            'w_dev_id': devId,
            'w_rid': signed['w_rid'],
            'wts': signed['wts'],
          },
          data: payload,
          options: Options(contentType: Headers.formUrlEncodedContentType),
        );
        final body = res.data;
        final code = (body?['code'] as num?)?.toInt();
        if (code == 0) return const ApiSuccess(true);
        return ApiFailure(
          (body?['message'] ?? '发送私信失败').toString(),
          code: code,
          requiresLogin: _isAuthCode(code),
        );
      });

  @override
  Future<ApiResult<bool>> ackWhisperSession({
    required int talkerId,
    required int ackSeqno,
  }) =>
      _guarded('标记私信已读失败', () async {
        final csrf = _csrf();
        if (csrf.isEmpty) return const ApiSuccess(false);
        final signed = await _client.wbiSigner.sign(<String, Object?>{
          'talker_id': talkerId,
          'session_type': 1,
          'ack_seqno': ackSeqno,
          'build': 0,
          'mobi_app': 'web',
          'csrf_token': csrf,
          'csrf': csrf,
        });
        final res = await _client.dio.get<Map<String, dynamic>>(
          BiliEndpoints.whisperAck,
          queryParameters: signed,
        );
        final code = (res.data?['code'] as num?)?.toInt();
        return ApiSuccess(code == 0);
      });
}
