import 'video_item.dart';

/// Logged-in Bilibili account profile.
class OmniUserProfile {
  final int mid;
  final String uname;
  final String faceUrl;
  final bool isLogin;
  final int level;
  final double coins;
  final double bcoin;
  final int dynamicCount;
  final int followingCount;
  final int followerCount;
  final String vipLabel;

  const OmniUserProfile({
    required this.mid,
    required this.uname,
    required this.faceUrl,
    required this.isLogin,
    this.level = 0,
    this.coins = 0,
    this.bcoin = 0,
    this.dynamicCount = 0,
    this.followingCount = 0,
    this.followerCount = 0,
    this.vipLabel = '',
  });

  OmniUserProfile copyWith({
    double? bcoin,
    int? dynamicCount,
    int? followingCount,
    int? followerCount,
  }) {
    return OmniUserProfile(
      mid: mid,
      uname: uname,
      faceUrl: faceUrl,
      isLogin: isLogin,
      level: level,
      coins: coins,
      bcoin: bcoin ?? this.bcoin,
      dynamicCount: dynamicCount ?? this.dynamicCount,
      followingCount: followingCount ?? this.followingCount,
      followerCount: followerCount ?? this.followerCount,
      vipLabel: vipLabel,
    );
  }

  static const OmniUserProfile guest = OmniUserProfile(
    mid: 0,
    uname: '未登录',
    faceUrl: '',
    isLogin: false,
  );

  factory OmniUserProfile.fromNavJson(Map<String, dynamic> json) {
    final isLogin = json['isLogin'] == true;
    if (!isLogin) return guest;

    final levelInfo = json['level_info'];
    final levelMap = levelInfo is Map<String, dynamic> ? levelInfo : const {};
    final vip = json['vip'];
    final vipMap = vip is Map<String, dynamic> ? vip : const {};
    final vipLabelMap = vipMap['label'];
    final labelText = vipLabelMap is Map<String, dynamic>
        ? (vipLabelMap['text'] ?? '').toString()
        : '';

    final wallet = json['wallet'];
    final walletMap = wallet is Map<String, dynamic> ? wallet : const {};

    return OmniUserProfile(
      mid: (json['mid'] as num?)?.toInt() ?? 0,
      uname: (json['uname'] ?? '').toString(),
      faceUrl: OmniVideoItem.normalizeCoverUrl(json['face']?.toString()),
      isLogin: true,
      level: (levelMap['current_level'] as num?)?.toInt() ?? 0,
      coins: (json['money'] as num?)?.toDouble() ?? 0,
      bcoin: (walletMap['bcoin_balance'] as num?)?.toDouble() ?? 0,
      vipLabel: labelText,
    );
  }
}

/// User favorite folder metadata.
class OmniFavFolder {
  final int id;
  final String title;
  final int mediaCount;
  final bool favState;

  const OmniFavFolder({
    required this.id,
    required this.title,
    required this.mediaCount,
    this.favState = false,
  });

  factory OmniFavFolder.fromJson(Map<String, dynamic> json) {
    return OmniFavFolder(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? '').toString(),
      mediaCount: (json['media_count'] as num?)?.toInt() ?? 0,
      favState: (json['fav_state'] as num?)?.toInt() == 1,
    );
  }
}

/// QR login session returned by `/x/passport-login/web/qrcode/generate`.
class QrCodeSession {
  final String url;
  final String qrcodeKey;

  const QrCodeSession({
    required this.url,
    required this.qrcodeKey,
  });
}

enum QrPollStatus {
  waiting,
  scanned,
  expired,
  confirmed,
  error,
}

class QrPollResult {
  final QrPollStatus status;
  final String message;

  const QrPollResult({
    required this.status,
    required this.message,
  });
}

/// Search result entry for Bilibili UP/user search (`search_type=bili_user`).
class OmniUserSearchItem {
  final int mid;
  final String uname;
  final String usign;
  final String faceUrl;
  final int fans;
  final int videos;
  final int level;
  final String verifyInfo;
  final bool isLive;

  const OmniUserSearchItem({
    required this.mid,
    required this.uname,
    required this.faceUrl,
    this.usign = '',
    this.fans = 0,
    this.videos = 0,
    this.level = 0,
    this.verifyInfo = '',
    this.isLive = false,
  });

  factory OmniUserSearchItem.fromSearchUserJson(Map<String, dynamic> json) {
    final official = json['official_verify'];
    final officialDesc = official is Map<String, dynamic>
        ? (official['desc'] ?? '').toString().trim()
        : '';
    final verify = (json['verify_info'] ?? '').toString().trim();
    return OmniUserSearchItem(
      mid: (json['mid'] as num?)?.toInt() ?? 0,
      uname: OmniVideoItem.stripHtmlTags((json['uname'] ?? '').toString()),
      usign: (json['usign'] ?? '').toString().trim(),
      faceUrl: OmniVideoItem.normalizeCoverUrl(json['upic']?.toString()),
      fans: (json['fans'] as num?)?.toInt() ?? 0,
      videos: (json['videos'] as num?)?.toInt() ?? 0,
      level: (json['level'] as num?)?.toInt() ?? 0,
      verifyInfo: verify.isNotEmpty ? verify : officialDesc,
      isLive: (json['is_live'] as num?)?.toInt() == 1,
    );
  }
}

/// Author profile summary returned by `/x/web-interface/card`.
class OmniAuthorCard {
  final int mid;
  final String name;
  final String faceUrl;
  final String sign;
  final int fans;
  final int archiveCount;
  final int likeNum;
  final bool isFollowing;

  const OmniAuthorCard({
    required this.mid,
    required this.name,
    required this.faceUrl,
    this.sign = '',
    this.fans = 0,
    this.archiveCount = 0,
    this.likeNum = 0,
    this.isFollowing = false,
  });

  OmniAuthorCard copyWith({bool? isFollowing, int? fans}) {
    return OmniAuthorCard(
      mid: mid,
      name: name,
      faceUrl: faceUrl,
      sign: sign,
      fans: fans ?? this.fans,
      archiveCount: archiveCount,
      likeNum: likeNum,
      isFollowing: isFollowing ?? this.isFollowing,
    );
  }

  factory OmniAuthorCard.fromCardApiJson(Map<String, dynamic> json) {
    final card = json['card'] as Map<String, dynamic>? ?? const {};
    final midRaw = card['mid'];
    final parsedMid = midRaw is num
        ? midRaw.toInt()
        : int.tryParse((midRaw ?? '').toString()) ?? 0;
    final fans = (json['follower'] as num?)?.toInt() ??
        (card['fans'] as num?)?.toInt() ??
        0;
    return OmniAuthorCard(
      mid: parsedMid,
      name: (card['name'] ?? '').toString().trim(),
      faceUrl: OmniVideoItem.normalizeCoverUrl(card['face']?.toString()),
      sign: (card['sign'] ?? '').toString().trim(),
      fans: fans,
      archiveCount: (json['archive_count'] as num?)?.toInt() ?? 0,
      likeNum: (json['like_num'] as num?)?.toInt() ?? 0,
      isFollowing: json['following'] == true,
    );
  }
}
