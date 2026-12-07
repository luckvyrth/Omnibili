/// Centralized Bilibili Web API endpoints and desktop headers.
abstract final class BiliEndpoints {
  static const String webBaseUrl = 'https://www.bilibili.com';
  static const String apiBaseUrl = 'https://api.bilibili.com';
  static const String passportBaseUrl = 'https://passport.bilibili.com';
  static const String liveApiBaseUrl = 'https://api.live.bilibili.com';
  static const String vcApiBaseUrl = 'https://api.vc.bilibili.com';
  static const String messageBaseUrl = 'https://message.bilibili.com';

  static const String nav = '/x/web-interface/nav';
  static const String navStat = '/x/web-interface/nav/stat';
  static const String fingerSpi = '/x/frontend/finger/spi';

  static const String qrGenerate =
      '$passportBaseUrl/x/passport-login/web/qrcode/generate';
  static const String qrPoll =
      '$passportBaseUrl/x/passport-login/web/qrcode/poll';

  static const String followDynamic = '/x/polymer/web-dynamic/v1/feed/all';
  static const String recommendWeb = '/x/web-interface/wbi/index/top/feed/rcmd';
  static const String watchLater = '/x/v2/history/toview/web';
  static const String historyCursor = '/x/web-interface/history/cursor';
  static const String favFolders = '/x/v3/fav/folder/created/list-all';
  static const String favResources = '/x/v3/fav/resource/list';
  static const String favFolderAdd = '/x/v3/fav/folder/add';
  static const String favFolderEdit = '/x/v3/fav/folder/edit';
  static const String favFolderDel = '/x/v3/fav/folder/del';

  static const String historyDelete = '/x/v2/history/delete';
  static const String historyClear = '/x/v2/history/clear';
  static const String historyShadow = '/x/v2/history/shadow';
  static const String historyShadowSet = '/x/v2/history/shadow/set';

  static const String toViewAdd = '/x/v2/history/toview/add';
  static const String toViewDel = '/x/v2/history/toview/del';
  static const String toViewClear = '/x/v2/history/toview/clear';
  static const String searchByType = '/x/web-interface/wbi/search/type';
  static const String videoView = '/x/web-interface/wbi/view';
  static const String videoTags = '/x/web-interface/view/detail/tag';
  static const String videoRelated = '/x/web-interface/archive/related';
  static const String authorCard = '/x/web-interface/card';
  static const String relationModify = '/x/relation/modify';
  static const String spaceArchiveSearch = '/x/space/wbi/arc/search';
  static const String playUrl = '/x/player/wbi/playurl';
  static const String playInfo = '/x/player/wbi/v2';
  static const String videoShot = '/x/player/videoshot';

  static String pbpDataUrl(int cid) =>
      'https://bvc.bilivideo.com/pbp/data?cid=$cid';

  static const String videoRelation = '/x/web-interface/archive/relation';
  static const String likeVideo = '/x/web-interface/archive/like';
  static const String coinVideo = '/x/web-interface/coin/add';
  static const String favDeal = '/x/v3/fav/resource/deal';
  static const String tripleVideo = '/x/web-interface/archive/like/triple';

  static const String replyMain = '/x/v2/reply/wbi/main';
  static const String replySub = '/x/v2/reply/reply';
  static const String replyDialog = '/x/v2/reply/dialog/cursor';
  static const String replyLike = '/x/v2/reply/action';
  static const String replyHate = '/x/v2/reply/hate';
  static const String replyDel = '/x/v2/reply/del';
  static const String replyAdd = '/x/v2/reply/add';
  static const String myEmote = '/x/emote/user/panel/web';
  static const String uploadBfs = '/x/dynamic/feed/draw/upload_bfs';
  static const String shootDanmaku = '/x/v2/dm/post';
  static const String danmakuLike = '/x/v2/dm/thumbup/add';
  static const String danmakuFilterList = '/x/dm/filter/user';
  static const String danmakuFilterAdd = '/x/dm/filter/user/add';
  static const String danmakuFilterDel = '/x/dm/filter/user/del';
  static const String webHeartbeat = '/x/click-interface/web/heartbeat';

  // Stage 21 (P2): Popular, Rank, Search+, Rich Dynamics, PGC, and Live.
  static const String popular = '/x/web-interface/popular';
  static const String rankingV2 = '/x/web-interface/ranking/v2';
  static const String popularSeriesList = '/x/web-interface/popular/series/list';
  static const String popularSeriesOne = '/x/web-interface/popular/series/one';
  static const String popularPrecious = '/x/web-interface/popular/precious';

  static const String hotSearchList = '/x/web-interface/wbi/search/square';

  static const String dynamicDetail = '/x/polymer/web-dynamic/v1/detail';
  static const String dynamicThumb = '/x/dynamic/feed/dyn/thumb';

  static const String pgcIndexResult = '/pgc/season/index/result';
  static const String pgcTimeline = '/pgc/web/timeline';
  static const String pgcSeasonDetail = '/pgc/view/web/season';
  static const String pgcPlayUrl = '/pgc/player/web/v2/playurl';
  static const String pgcFollowAdd = '/pgc/web/follow/add';
  static const String pgcFollowDel = '/pgc/web/follow/del';
  static const String pgcFollowList = '/x/space/bangumi/follow/list';

  static const String liveUserRecommend =
      '$liveApiBaseUrl/xlive/web-interface/v1/second/getUserRecommend';
  static const String liveWebMainList =
      '$liveApiBaseUrl/xlive/web-interface/v1/webMain/getList';
  static const String liveMoreRecommend =
      '$liveApiBaseUrl/xlive/web-interface/v1/webMain/getMoreRecList';
  static const String liveAreaRoomListV3 =
      '$liveApiBaseUrl/room/v3/area/getRoomList';
  static const String liveFollowing =
      '$liveApiBaseUrl/xlive/web-ucenter/user/following';
  static const String liveAreaList = '$liveApiBaseUrl/room/v1/Area/getList';
  static const String liveAreaRooms =
      '$liveApiBaseUrl/xlive/web-interface/v1/second/getList';
  static const String liveReferer = 'https://live.bilibili.com/';
  static const String liveRoomPlayInfo =
      '$liveApiBaseUrl/xlive/web-room/v2/index/getRoomPlayInfo';
  static const String liveRoomInfoH5 =
      '$liveApiBaseUrl/xlive/web-room/v1/index/getH5InfoByRoom';
  static const String liveOnlineGoldRank =
      '$liveApiBaseUrl/xlive/general-interface/v1/rank/getOnlineGoldRank';
  static const String liveGuardTopList =
      '$liveApiBaseUrl/xlive/app-room/v2/guardTab/topList';
  static const String liveDanmuInfo =
      '$liveApiBaseUrl/xlive/web-room/v1/index/getDanmuInfo';
  static const String liveDmHistory =
      '$liveApiBaseUrl/xlive/web-room/v1/dM/gethistory';
  static const String liveSendMsg = '$liveApiBaseUrl/msg/send';
  static const String liveSuperChatList =
      '$liveApiBaseUrl/av/v1/SuperChat/getMessageList';
  static const String liveAnchorLotCheck =
      '$liveApiBaseUrl/xlive/lottery-interface/v1/Anchor/Check';
  static const String liveAnchorLotJoin =
      '$liveApiBaseUrl/xlive/lottery-interface/v1/Anchor/Join';
  static const String liveRedPocketDraw =
      '$liveApiBaseUrl/xlive/lottery-interface/v1/popularityRedPocket/RedPocketDraw';
  static const String liveEmoticons =
      '$liveApiBaseUrl/xlive/web-ucenter/v2/emoticon/GetEmoticons';
  static const String liveLikeReport =
      '$liveApiBaseUrl/xlive/app-ucenter/v1/like_info_v3/like/likeReportV3';

  // Stage 22 (P3): Social Message Center & Whisper IM.
  static const String msgFeedUnread = '/x/msgfeed/unread';
  static const String msgSingleUnread =
      '$vcApiBaseUrl/session_svr/v1/session_svr/single_unread';
  static const String msgFeedReply = '/x/msgfeed/reply';
  static const String msgFeedAt = '/x/msgfeed/at';
  static const String msgFeedLike = '/x/msgfeed/like';
  static const String msgSysNotify =
      '$messageBaseUrl/x/sys-msg/query_notify_list';
  static const String whisperSessions =
      '$vcApiBaseUrl/session_svr/v1/session_svr/get_sessions';
  static const String whisperFetchMsgs =
      '$vcApiBaseUrl/svr_sync/v1/svr_sync/fetch_session_msgs';
  static const String whisperSendMsg =
      '$vcApiBaseUrl/web_im/v1/web_im/send_msg';
  static const String whisperAck =
      '$vcApiBaseUrl/session_svr/v1/session_svr/update_ack';
  static const String imUserCards = '$vcApiBaseUrl/account/v1/user/cards';

  static String danmakuXmlUrl(int cid) =>
      'https://comment.bilibili.com/$cid.xml';

  static const String pcUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const String biliReferer = 'https://www.bilibili.com/';
}
