import 'dart:convert';

import 'video_item.dart';

int _parseInt(Object? raw, {int fallback = 0}) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim()) ?? fallback;
  return fallback;
}

/// Combined unread message summary (feed notifications + whisper IM).
class OmniUnreadSummary {
  final int reply;
  final int at;
  final int like;
  final int sysMsg;
  final int whisperUnfollow;
  final int whisperFollow;

  const OmniUnreadSummary({
    this.reply = 0,
    this.at = 0,
    this.like = 0,
    this.sysMsg = 0,
    this.whisperUnfollow = 0,
    this.whisperFollow = 0,
  });

  int get whisperTotal => whisperUnfollow + whisperFollow;
  int get total => reply + at + like + sysMsg + whisperTotal;

  OmniUnreadSummary copyWith({
    int? reply,
    int? at,
    int? like,
    int? sysMsg,
    int? whisperUnfollow,
    int? whisperFollow,
  }) {
    return OmniUnreadSummary(
      reply: reply ?? this.reply,
      at: at ?? this.at,
      like: like ?? this.like,
      sysMsg: sysMsg ?? this.sysMsg,
      whisperUnfollow: whisperUnfollow ?? this.whisperUnfollow,
      whisperFollow: whisperFollow ?? this.whisperFollow,
    );
  }
}

/// Notification feed item for Reply / @Me / Like / System messages.
class OmniMessageFeedItem {
  final int id;
  final String userName;
  final int userMid;
  final String userFace;
  final String title;
  final String snippet;
  final String sourceTitle;
  final int timeSeconds;
  final String bvid;
  final int oid;
  final bool isSystem;

  const OmniMessageFeedItem({
    required this.id,
    this.userName = '',
    this.userMid = 0,
    this.userFace = '',
    this.title = '',
    this.snippet = '',
    this.sourceTitle = '',
    this.timeSeconds = 0,
    this.bvid = '',
    this.oid = 0,
    this.isSystem = false,
  });

  factory OmniMessageFeedItem.fromReplyJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>? ?? const {};
    final item = json['item'] as Map<String, dynamic>? ?? const {};
    final uri = (item['uri'] ?? '').toString();
    return OmniMessageFeedItem(
      id: _parseInt(json['id']),
      userName: (user['nickname'] ?? '').toString().trim(),
      userMid: _parseInt(user['mid']),
      userFace: OmniVideoItem.normalizeCoverUrl(user['avatar']?.toString()),
      title: '回复了我的评论',
      snippet: (item['source_content'] ?? item['target_reply_content'] ?? '')
          .toString()
          .trim(),
      sourceTitle: (item['title'] ?? '').toString().trim(),
      timeSeconds: _parseInt(json['reply_time']),
      bvid: _extractBvid(uri),
      oid: _parseInt(item['subject_id']),
    );
  }

  factory OmniMessageFeedItem.fromAtJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>? ?? const {};
    final item = json['item'] as Map<String, dynamic>? ?? const {};
    final uri = (item['uri'] ?? '').toString();
    return OmniMessageFeedItem(
      id: _parseInt(json['id']),
      userName: (user['nickname'] ?? '').toString().trim(),
      userMid: _parseInt(user['mid']),
      userFace: OmniVideoItem.normalizeCoverUrl(user['avatar']?.toString()),
      title: '@ 了我',
      snippet: (item['source_content'] ?? '').toString().trim(),
      sourceTitle: (item['title'] ?? '').toString().trim(),
      timeSeconds: _parseInt(json['at_time']),
      bvid: _extractBvid(uri),
      oid: _parseInt(item['subject_id']),
    );
  }

  factory OmniMessageFeedItem.fromLikeJson(Map<String, dynamic> json) {
    final users = json['users'] as List<dynamic>? ?? const [];
    final firstUser = users.isNotEmpty && users.first is Map<String, dynamic>
        ? users.first as Map<String, dynamic>
        : const <String, dynamic>{};
    final item = json['item'] as Map<String, dynamic>? ?? const {};
    final counts = _parseInt(json['counts'], fallback: users.length);
    final nick = (firstUser['nickname'] ?? '用户').toString().trim();
    final uri = (item['uri'] ?? '').toString();
    return OmniMessageFeedItem(
      id: _parseInt(json['id']),
      userName: counts > 1 ? '$nick 等 $counts 人' : nick,
      userMid: _parseInt(firstUser['mid']),
      userFace:
          OmniVideoItem.normalizeCoverUrl(firstUser['avatar']?.toString()),
      title: '赞了我的内容',
      snippet: (item['title'] ?? item['desc'] ?? '').toString().trim(),
      sourceTitle: (item['business'] ?? '').toString().trim(),
      timeSeconds: _parseInt(json['like_time']),
      bvid: _extractBvid(uri),
      oid: _parseInt(item['item_id']),
    );
  }

  factory OmniMessageFeedItem.fromSystemJson(Map<String, dynamic> json) {
    return OmniMessageFeedItem(
      id: _parseInt(json['id']),
      userName: '系统通知',
      title: (json['title'] ?? '系统消息').toString().trim(),
      snippet: OmniVideoItem.stripHtmlTags((json['content'] ?? '').toString()),
      timeSeconds: _parseInt(json['time_at']),
      isSystem: true,
    );
  }

  static String _extractBvid(String raw) {
    final m = RegExp(r'BV[0-9A-Za-z]{10}').firstMatch(raw);
    return m?.group(0) ?? '';
  }
}

/// Private whisper chat session summary.
class OmniWhisperSession {
  final int talkerId;
  final String talkerName;
  final String talkerFace;
  final int unreadCount;
  final String lastMessagePreview;
  final int lastMsgSeqno;
  final int lastTimestamp;
  final bool isTop;

  const OmniWhisperSession({
    required this.talkerId,
    this.talkerName = '',
    this.talkerFace = '',
    this.unreadCount = 0,
    this.lastMessagePreview = '',
    this.lastMsgSeqno = 0,
    this.lastTimestamp = 0,
    this.isTop = false,
  });

  OmniWhisperSession copyWith({
    String? talkerName,
    String? talkerFace,
    int? unreadCount,
    String? lastMessagePreview,
    int? lastMsgSeqno,
    int? lastTimestamp,
  }) {
    return OmniWhisperSession(
      talkerId: talkerId,
      talkerName: talkerName ?? this.talkerName,
      talkerFace: talkerFace ?? this.talkerFace,
      unreadCount: unreadCount ?? this.unreadCount,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
      lastMsgSeqno: lastMsgSeqno ?? this.lastMsgSeqno,
      lastTimestamp: lastTimestamp ?? this.lastTimestamp,
      isTop: isTop,
    );
  }

  factory OmniWhisperSession.fromJson(Map<String, dynamic> json) {
    final talkerId = _parseInt(json['talker_id']);
    final accountInfo =
        json['account_info'] as Map<String, dynamic>? ?? const {};
    final lastMsg = json['last_msg'] as Map<String, dynamic>? ?? const {};
    final parsedLast = lastMsg.isNotEmpty
        ? OmniWhisperMessage.fromSessionMsgJson(lastMsg)
        : null;
    final preview = parsedLast == null
        ? ''
        : (parsedLast.text.isNotEmpty
            ? parsedLast.text
            : (parsedLast.sharedTitle.isNotEmpty
                ? '[分享] ${parsedLast.sharedTitle}'
                : (parsedLast.imageUrl.isNotEmpty ? '[图片]' : '[消息]')));
    return OmniWhisperSession(
      talkerId: talkerId,
      talkerName: (accountInfo['name'] ?? 'UID $talkerId').toString().trim(),
      talkerFace:
          OmniVideoItem.normalizeCoverUrl(accountInfo['pic_url']?.toString()),
      unreadCount: _parseInt(json['unread_count']),
      lastMessagePreview: preview,
      lastMsgSeqno: _parseInt(json['max_seqno']),
      lastTimestamp: _parseInt(lastMsg['timestamp']),
      isTop: _parseInt(json['top_ts']) > 0,
    );
  }
}

/// Single whisper message inside a direct chat thread.
class OmniWhisperMessage {
  final int msgKey;
  final int senderUid;
  final int receiverId;
  final int msgType;
  final String text;
  final String imageUrl;
  final String sharedBvid;
  final String sharedTitle;
  final int timestamp;

  const OmniWhisperMessage({
    required this.msgKey,
    required this.senderUid,
    required this.receiverId,
    required this.msgType,
    this.text = '',
    this.imageUrl = '',
    this.sharedBvid = '',
    this.sharedTitle = '',
    this.timestamp = 0,
  });

  factory OmniWhisperMessage.fromSessionMsgJson(Map<String, dynamic> json) {
    final msgType = _parseInt(json['msg_type'], fallback: 1);
    final rawContent = (json['content'] ?? '').toString();
    var text = '';
    var imageUrl = '';
    var sharedBvid = '';
    var sharedTitle = '';

    Map<String, dynamic>? contentMap;
    try {
      final decoded = jsonDecode(rawContent);
      if (decoded is Map<String, dynamic>) {
        contentMap = decoded;
      }
    } catch (_) {}

    if (msgType == 1) {
      text = (contentMap?['content'] ?? rawContent).toString();
    } else if (msgType == 2) {
      imageUrl = OmniVideoItem.normalizeCoverUrl(
        (contentMap?['url'] ?? '').toString(),
      );
      if (imageUrl.isEmpty) text = '[图片]';
    } else if (msgType == 7) {
      sharedBvid = (contentMap?['bvid'] ?? '').toString().trim();
      sharedTitle = (contentMap?['title'] ?? '视频分享').toString().trim();
    } else {
      text = (contentMap?['content'] ??
              contentMap?['title'] ??
              (rawContent.isNotEmpty ? rawContent : '[暂不支持的消息类型 $msgType]'))
          .toString();
    }

    return OmniWhisperMessage(
      msgKey: _parseInt(json['msg_key']),
      senderUid: _parseInt(json['sender_uid']),
      receiverId: _parseInt(json['receiver_id']),
      msgType: msgType,
      text: text,
      imageUrl: imageUrl,
      sharedBvid: sharedBvid,
      sharedTitle: sharedTitle,
      timestamp: _parseInt(json['timestamp']),
    );
  }
}
