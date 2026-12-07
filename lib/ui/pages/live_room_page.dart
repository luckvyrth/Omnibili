import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart' hide VideoState;
import 'package:window_manager/window_manager.dart';

import '../../core/bus/omni_event_bus.dart';
import '../../core/live/live_danmaku_client.dart';
import '../../core/models/content_ecosystem.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/network/bili_endpoints.dart';
import '../../core/player/media_kit_player_controller.dart';
import '../../core/player/omni_player_controller.dart';
import '../../core/plugin_api/danmaku_filter.dart';
import '../../core/state/app_controller.dart';
import '../theme/omni_theme.dart';
import '../widgets/bili_icons.dart';
import '../widgets/live/omni_live_audience_dialog.dart';
import '../widgets/live/omni_live_room_widgets.dart';
import '../widgets/omni_card_action_scope.dart';
import '../widgets/omni_danmaku_overlay.dart';
import '../widgets/omni_window_chrome.dart';
import '../widgets/player/omni_cinema_control_bar.dart';
import '../widgets/player/omni_danmaku_settings_popover.dart';
import '../widgets/player/omni_mini_pip_overlay.dart';
import 'user_space_page.dart';

/// PiliPlus-aligned & Cinema Pro immersive dark-theater live room page with
/// parallel room init, real-time SuperChats with countdown, gift/guard banners,
/// Anchor Lot & Red Pocket widgets, Live Emoticons, @reply, and Template B
/// overlay danmaku settings.
class LiveRoomPage extends StatefulWidget {
  final int roomId;
  final String? fallbackTitle;
  final String? fallbackUname;
  final BiliApiService apiService;
  final AppController appController;
  final OmniEventBus eventBus;
  final OmniPlayerController? playerController;
  final LiveDanmakuClient? danmakuClient;
  final bool enableWebSocket;
  final bool enableNativeFullscreen;
  final void Function(String url)? onOpenExternalUrl;
  final ValueChanged<OmniVideoItem>? onVideoTap;
  final VoidCallback? onLoginRequested;
  final OmniPlayerController? activePlayerProxy;

  const LiveRoomPage({
    super.key,
    required this.roomId,
    this.fallbackTitle,
    this.fallbackUname,
    required this.apiService,
    required this.appController,
    required this.eventBus,
    this.playerController,
    this.danmakuClient,
    this.enableWebSocket = true,
    this.enableNativeFullscreen = true,
    this.onOpenExternalUrl,
    this.onVideoTap,
    this.onLoginRequested,
    this.activePlayerProxy,
  });

  @override
  State<LiveRoomPage> createState() => _LiveRoomPageState();
}

typedef _ThemeCacheKey = ({
  int accentColorValue,
  String fontFamilyId,
  bool liquidGlassEnabled,
  OmniGlassStrength glassStrength,
  double glassOpacity,
  double glassRefraction,
});

class _LiveRoomPageState extends State<LiveRoomPage> {
  static const int _maxChatMessages = 200;
  static const int _maxSuperChats = 50;
  static const int _maxGiftBanners = 3;
  static const Duration _giftBannerTtl = Duration(milliseconds: 3500);
  static const Duration _echoDedupWindow = Duration(seconds: 6);

  late final OmniPlayerController _player;
  late final bool _ownsPlayer;
  late final LiveDanmakuClient _wsClient;
  late final bool _ownsWsClient;
  final OmniDanmakuController _danmakuOverlayController =
      OmniDanmakuController();
  final OmniDanmakuSettingsPopoverController _danmakuPopover =
      OmniDanmakuSettingsPopoverController();
  final TextEditingController _chatInputController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final GlobalKey _videoStageAnchorKey = GlobalKey();
  final GlobalKey _danmakuSettingsBtnAnchorKey = GlobalKey();

  final ValueNotifier<bool> _controlsVisible = ValueNotifier<bool>(true);
  final ValueNotifier<DateTime> _clockNotifier =
      ValueNotifier<DateTime>(DateTime.now());

  OmniLiveRoomInfo? _roomInfo;
  OmniLivePlayStream? _playStream;
  final List<OmniLiveChatMessage> _messages = <OmniLiveChatMessage>[];
  final List<OmniLiveChatMessage> _superChats = <OmniLiveChatMessage>[];
  OmniLiveChatMessage? _latestSuperChat;

  final List<OmniLiveGiftBannerItem> _giftBanners = <OmniLiveGiftBannerItem>[];
  bool _showGiftBanners = true;

  OmniLiveAnchorLot? _anchorLot;
  bool _anchorLotCollapsed = false;
  bool _joiningAnchorLot = false;

  OmniLiveRedPocket? _redPocket;
  bool _drawingRedPocket = false;

  List<OmniLiveEmotePackage> _emotePackages = const <OmniLiveEmotePackage>[];
  bool _showEmotePicker = false;
  int _replyTargetUid = 0;
  String _replyTargetName = '';
  int _sessionLikeCount = 0;
  int _pendingLikesToReport = 0;

  final List<({String text, DateTime sentAt})> _recentSentDanmaku =
      <({String text, DateTime sentAt})>[];

  int _popularity = 0;
  int _realOnlineCount = 0;
  String _watchedText = '';
  bool _showDanmaku = true;
  late OmniDanmakuSettings _danmakuSettings;
  bool _showDanmakuSettings = false;
  bool _pointerOverControls = false;
  bool _isSending = false;
  bool _loading = true;
  String? _error;

  bool _isFollowing = false;
  bool _followBusy = false;
  bool _isTheaterMode = false;
  bool _isFullscreen = false;
  bool _isMiniPip = false;
  bool _wasMaximizedBeforePip = false;
  bool _miniPipBusy = false;
  Rect? _savedNormalBounds;
  bool _isAlwaysOnTop = false;
  bool _disableAutoScroll = false;
  bool _showingSuperChatTab = false;
  BoxFit _videoFit = BoxFit.contain;

  ThemeData? _cachedDarkTheme;
  _ThemeCacheKey? _cachedThemeKey;

  Timer? _hideControlsTimer;
  Timer? _roomPollTimer;
  Timer? _countdownTimer;
  Timer? _likeDebounceTimer;
  Timer? _giftCleanupTimer;

  StreamSubscription<OmniLiveChatMessage>? _msgSub;
  StreamSubscription<int>? _popSub;
  StreamSubscription<int>? _onlineSub;
  StreamSubscription<String>? _watchedSub;
  StreamSubscription<List<int>>? _scDelSub;
  StreamSubscription<OmniLiveAnchorLot>? _lotSub;
  StreamSubscription<OmniLiveRedPocket>? _rpSub;
  StreamSubscription<OmniLiveRoomEvent>? _roomEventSub;

  int get _realRoomId =>
      (_roomInfo?.roomId ?? 0) > 0 ? _roomInfo!.roomId : widget.roomId;

  @override
  void initState() {
    super.initState();
    _danmakuSettings = widget.appController.danmakuSettings;
    _ownsPlayer = widget.playerController == null;
    _player = widget.playerController ??
        MediaKitPlayerController(
          eventBus: widget.eventBus,
          hwdecMode: widget.appController.hwdecMode,
        );
    final proxy = widget.activePlayerProxy;
    if (proxy is ProxyOmniPlayerController) {
      proxy.attach(_player);
    }
    _ownsWsClient = widget.danmakuClient == null;
    _wsClient = widget.danmakuClient ?? LiveDanmakuClient();

    _msgSub = _wsClient.messages.listen(_onIncomingMessage);
    _popSub = _wsClient.popularity.listen((pop) {
      if (mounted) setState(() => _popularity = pop);
    });
    _onlineSub = _wsClient.onlineCount.listen((count) {
      if (mounted && count > 0) setState(() => _realOnlineCount = count);
    });
    _watchedSub = _wsClient.watchedText.listen((text) {
      if (mounted && text.isNotEmpty) setState(() => _watchedText = text);
    });
    _scDelSub = _wsClient.deletedSuperChatIds.listen(_onDeletedSuperChats);
    _lotSub = _wsClient.anchorLotEvents.listen(_onAnchorLotEvent);
    _rpSub = _wsClient.redPocketEvents.listen(_onRedPocketEvent);
    _roomEventSub = _wsClient.roomEvents.listen(_onRoomEvent);
    _chatScrollController.addListener(_onChatScroll);

    _initRoom();
    _scheduleHideControls();
    if (widget.enableWebSocket) {
      _roomPollTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => unawaited(_refreshRoomStats()),
      );
    }
  }

  ThemeData _resolveDarkTheme() {
    final app = widget.appController;
    final key = (
      accentColorValue: app.accentColorValue,
      fontFamilyId: app.fontFamilyId,
      liquidGlassEnabled: app.liquidGlassEnabled,
      glassStrength: app.glassStrength,
      glassOpacity: app.glassOpacity,
      glassRefraction: app.glassRefraction,
    );
    if (_cachedDarkTheme != null && _cachedThemeKey == key) {
      return _cachedDarkTheme!;
    }
    _cachedThemeKey = key;
    _cachedDarkTheme = OmniTheme.dark(
      accentColor: Color(app.accentColorValue),
      fontFamily: OmniThemeTokens.resolveFontFamily(app.fontFamilyId),
      liquidGlassEnabled: app.liquidGlassEnabled,
      glassStrength: app.glassStrength,
      glassOpacity: app.glassOpacity,
      glassRefraction: app.glassRefraction,
    );
    return _cachedDarkTheme!;
  }

  Future<void> _refreshRoomStats() async {
    final infoRes = await widget.apiService.fetchLiveRoomInfo(_realRoomId);
    if (!mounted) return;
    if (infoRes is ApiSuccess<OmniLiveRoomInfo>) {
      setState(() {
        _roomInfo = infoRes.data;
        if (infoRes.data.online > 0) {
          _popularity = infoRes.data.online;
        }
        if (infoRes.data.realOnlineCount > 0) {
          _realOnlineCount = infoRes.data.realOnlineCount;
        }
        if (infoRes.data.watchedText.isNotEmpty) {
          _watchedText = infoRes.data.watchedText;
        }
      });
    }
  }

  void _onChatScroll() {
    if (!_chatScrollController.hasClients) return;
    final pos = _chatScrollController.position;
    final awayFromBottom = (pos.maxScrollExtent - pos.pixels) > 48.0;
    if (awayFromBottom != _disableAutoScroll) {
      setState(() => _disableAutoScroll = awayFromBottom);
    }
  }

  void _jumpToBottom() {
    setState(() => _disableAutoScroll = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScrollController.hasClients) {
        _chatScrollController.jumpTo(
          _chatScrollController.position.maxScrollExtent,
        );
      }
    });
  }

  void _revealControls({bool scheduleHide = true}) {
    if (!_controlsVisible.value) {
      _controlsVisible.value = true;
    }
    if (scheduleHide) {
      _scheduleHideControls();
    } else {
      _hideControlsTimer?.cancel();
    }
  }

  void _scheduleHideControls() {
    _hideControlsTimer?.cancel();
    if (!_player.currentState.isPlaying ||
        _showDanmakuSettings ||
        _pointerOverControls) {
      return;
    }
    _hideControlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted &&
          _player.currentState.isPlaying &&
          !_showDanmakuSettings &&
          !_pointerOverControls) {
        _controlsVisible.value = false;
      }
    });
  }

  Future<void> _initRoom() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final results = await Future.wait<Object>(<Future<Object>>[
      widget.apiService.fetchLiveRoomInfo(widget.roomId),
      widget.apiService.fetchLivePlayUrl(roomId: widget.roomId),
      widget.apiService.fetchLiveDanmakuHistory(widget.roomId),
      widget.apiService.fetchLiveSuperChats(widget.roomId),
      widget.apiService.fetchLiveAnchorLot(widget.roomId),
    ]);

    if (!mounted) return;
    final infoRes = results[0] as ApiResult<OmniLiveRoomInfo>;
    final streamRes = results[1] as ApiResult<OmniLivePlayStream>;
    final histRes = results[2] as ApiResult<List<OmniLiveChatMessage>>;
    final scRes = results[3] as ApiResult<List<OmniLiveChatMessage>>;
    final lotRes = results[4] as ApiResult<OmniLiveAnchorLot?>;

    final now = DateTime.now();
    _clockNotifier.value = now;

    setState(() {
      _loading = false;
      if (infoRes is ApiSuccess<OmniLiveRoomInfo>) {
        _roomInfo = infoRes.data;
        _popularity = infoRes.data.online;
        if (infoRes.data.realOnlineCount > 0) {
          _realOnlineCount = infoRes.data.realOnlineCount;
        }
        if (infoRes.data.watchedText.isNotEmpty) {
          _watchedText = infoRes.data.watchedText;
        }
      } else if (infoRes is ApiFailure<OmniLiveRoomInfo>) {
        _error = infoRes.message;
      }
      if (streamRes is ApiSuccess<OmniLivePlayStream>) {
        _playStream = streamRes.data;
      }
      _messages.clear();
      _superChats.clear();
      _latestSuperChat = null;

      if (histRes is ApiSuccess<List<OmniLiveChatMessage>>) {
        _messages.addAll(histRes.data.take(_maxChatMessages));
        for (final m in histRes.data) {
          if ((m.isSuperChat || m.kind == OmniLiveMessageKind.superChat) &&
              !m.isExpiredAt(now)) {
            _upsertSuperChat(m);
          }
        }
      }
      if (scRes is ApiSuccess<List<OmniLiveChatMessage>>) {
        for (final sc in scRes.data) {
          if (!sc.isExpiredAt(now)) {
            _upsertSuperChat(sc);
          }
        }
      }
      if (_superChats.isNotEmpty) {
        _latestSuperChat = _superChats.first;
      }
      if (lotRes is ApiSuccess<OmniLiveAnchorLot?> && lotRes.data != null) {
        _anchorLot = lotRes.data;
      }
    });
    _syncCountdownTimer();

    final roomId = _realRoomId;
    unawaited(_loadEmoticons(roomId));

    final url = _playStream?.streamUrl ?? '';
    if (url.isNotEmpty) {
      await _player.openStream(
        videoUrl: url,
        bvid: 'live_$roomId',
        cid: roomId,
        duration: Duration.zero,
        title: _roomInfo?.title ?? widget.fallbackTitle ?? '直播间',
      );
      _scheduleHideControls();
    }

    if (widget.enableWebSocket) {
      final tokenRes = await widget.apiService.fetchLiveDanmakuToken(roomId);
      if (!mounted) return;
      if (tokenRes is ApiSuccess<OmniLiveDanmakuToken>) {
        await _wsClient.connect(
          roomId: roomId,
          uid: widget.appController.currentUser.mid,
          token: tokenRes.data.token,
          hosts: tokenRes.data.hosts,
          buvid: widget.apiService.liveBuvid,
        );
      }
    }
  }

  Future<void> _loadEmoticons(int roomId) async {
    final res = await widget.apiService.fetchLiveEmoticons(roomId);
    if (!mounted) return;
    if (res is ApiSuccess<List<OmniLiveEmotePackage>>) {
      setState(() => _emotePackages = res.data);
    }
  }

  void _upsertSuperChat(OmniLiveChatMessage sc) {
    if (sc.id > 0) {
      _superChats.removeWhere((e) => e.id == sc.id);
    }
    _superChats.insert(0, sc);
    if (_superChats.length > _maxSuperChats) {
      _superChats.removeLast();
    }
  }

  bool _consumeSelfEchoIfMatched(OmniLiveChatMessage msg) {
    if (msg.kind != OmniLiveMessageKind.chat) return false;
    final myMid = widget.appController.currentUser.mid;
    if (myMid <= 0 || msg.uid != myMid) return false;
    final now = DateTime.now();
    _recentSentDanmaku.removeWhere(
      (e) => now.difference(e.sentAt) > _echoDedupWindow,
    );
    final idx = _recentSentDanmaku.indexWhere((e) => e.text == msg.text);
    if (idx >= 0) {
      _recentSentDanmaku.removeAt(idx);
      return true;
    }
    return false;
  }

  void _pushGiftBanner(OmniLiveChatMessage msg) {
    final now = DateTime.now();
    final expiresAt = now.add(_giftBannerTtl);
    if (msg.kind == OmniLiveMessageKind.guard) {
      final key =
          'guard_${msg.uid}_${msg.guardLevel}_${now.millisecondsSinceEpoch}';
      _giftBanners.insert(
        0,
        OmniLiveGiftBannerItem(
          mergeKey: key,
          kind: OmniLiveMessageKind.guard,
          uname: msg.uname,
          giftName: msg.guardRankLabel,
          count: 1,
          guardLevel: msg.guardLevel,
          guardLabel: msg.guardRankLabel,
          summaryText: msg.text,
          expiresAt: expiresAt,
        ),
      );
    } else {
      final giftName = msg.giftName.isNotEmpty ? msg.giftName : '礼物';
      final key = 'gift_${msg.uid}_$giftName';
      final existingIdx = _giftBanners.indexWhere((e) => e.mergeKey == key);
      final delta = msg.giftNum > 0 ? msg.giftNum : 1;
      if (existingIdx >= 0) {
        final existing = _giftBanners.removeAt(existingIdx);
        _giftBanners.insert(
          0,
          existing.copyWith(
            count: existing.count + delta,
            expiresAt: expiresAt,
          ),
        );
      } else {
        _giftBanners.insert(
          0,
          OmniLiveGiftBannerItem(
            mergeKey: key,
            kind: OmniLiveMessageKind.gift,
            uname: msg.uname,
            giftName: giftName,
            count: delta,
            expiresAt: expiresAt,
          ),
        );
      }
    }
    while (_giftBanners.length > _maxGiftBanners) {
      _giftBanners.removeLast();
    }
    _scheduleGiftCleanup();
  }

  void _scheduleGiftCleanup() {
    _giftCleanupTimer?.cancel();
    if (_giftBanners.isEmpty) return;
    _giftCleanupTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      final now = DateTime.now();
      final before = _giftBanners.length;
      _giftBanners.removeWhere((b) => !b.expiresAt.isAfter(now));
      if (_giftBanners.length != before) {
        setState(() {});
      }
      if (_giftBanners.isNotEmpty) {
        _scheduleGiftCleanup();
      }
    });
  }

  void _onIncomingMessage(OmniLiveChatMessage msg) {
    if (!mounted) return;
    if (_consumeSelfEchoIfMatched(msg)) return;

    var needsCountdownSync = false;
    setState(() {
      _messages.add(msg);
      if (_messages.length > _maxChatMessages) {
        _messages.removeAt(0);
      }
      if (msg.isSuperChat || msg.kind == OmniLiveMessageKind.superChat) {
        _upsertSuperChat(msg);
        _latestSuperChat = msg;
        needsCountdownSync = true;
      } else if (msg.kind == OmniLiveMessageKind.gift ||
          msg.kind == OmniLiveMessageKind.guard) {
        _pushGiftBanner(msg);
      }
    });
    if (needsCountdownSync) {
      _syncCountdownTimer();
    }

    if (_showDanmaku &&
        (msg.kind == OmniLiveMessageKind.chat ||
            msg.kind == OmniLiveMessageKind.superChat)) {
      _danmakuOverlayController.addItems(<DanmakuItem>[
        DanmakuItem(
          timeSeconds: _player.currentState.position.inMilliseconds / 1000.0,
          mode: 1,
          color: msg.color,
          text: msg.text,
          midHash: msg.uid.toString(),
        ),
      ]);
    }
    if (!_disableAutoScroll) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_chatScrollController.hasClients) {
          _chatScrollController.jumpTo(
            _chatScrollController.position.maxScrollExtent,
          );
        }
      });
    }
  }

  void _onDeletedSuperChats(List<int> ids) {
    if (!mounted || ids.isEmpty) return;
    final idSet = ids.toSet();
    setState(() {
      _superChats.removeWhere((sc) => sc.id > 0 && idSet.contains(sc.id));
      if (_latestSuperChat != null && idSet.contains(_latestSuperChat!.id)) {
        _latestSuperChat = _superChats.isNotEmpty ? _superChats.first : null;
      }
    });
    _syncCountdownTimer();
  }

  void _onAnchorLotEvent(OmniLiveAnchorLot lot) {
    if (!mounted) return;
    setState(() {
      _anchorLot = lot;
      if (lot.status == 0) {
        _anchorLotCollapsed = false;
      }
      if (lot.status == 2 && lot.winners.isNotEmpty) {
        _appendSystemMessage(
          '天选时刻「${lot.awardName}」已开奖，恭喜：${lot.winners.take(4).join('、')}',
        );
      }
    });
    _syncCountdownTimer();
  }

  void _onRedPocketEvent(OmniLiveRedPocket rp) {
    if (!mounted) return;
    setState(() {
      _redPocket = rp;
      if (rp.ended && rp.winners.isNotEmpty) {
        _appendSystemMessage(
          '人气红包已开奖，恭喜：${rp.winners.take(4).join('、')}',
        );
      }
    });
    _syncCountdownTimer();
  }

  void _onRoomEvent(OmniLiveRoomEvent evt) {
    if (!mounted) return;
    setState(() {
      switch (evt.type) {
        case OmniLiveRoomEventType.titleChanged:
          if (evt.title.isNotEmpty && _roomInfo != null) {
            _roomInfo = _roomInfo!.copyWith(title: evt.title);
          }
          if (evt.message.isNotEmpty) _appendSystemMessage(evt.message);
        case OmniLiveRoomEventType.liveStarted:
          if (_roomInfo != null) {
            _roomInfo = _roomInfo!.copyWith(liveStatus: 1);
          }
          if (evt.message.isNotEmpty) _appendSystemMessage(evt.message);
        case OmniLiveRoomEventType.liveStopped:
          if (_roomInfo != null) {
            _roomInfo = _roomInfo!.copyWith(liveStatus: 0);
          }
          if (evt.message.isNotEmpty) _appendSystemMessage(evt.message);
        case OmniLiveRoomEventType.interactiveNotice:
          if (evt.message.isNotEmpty) _appendSystemMessage(evt.message);
      }
    });
  }

  void _appendSystemMessage(String text) {
    _messages.add(
      OmniLiveChatMessage(
        kind: OmniLiveMessageKind.system,
        uname: '系统提示',
        text: text,
        timestamp: DateTime.now(),
      ),
    );
    if (_messages.length > _maxChatMessages) {
      _messages.removeAt(0);
    }
  }

  bool _hasActiveCountdowns() {
    if (_superChats.any((sc) => sc.scEndTime > 0)) return true;
    final lot = _anchorLot;
    if (lot != null && !lot.isEnded && lot.endTime > 0) return true;
    final rp = _redPocket;
    if (rp != null && !rp.ended && rp.endTime > 0) return true;
    return false;
  }

  void _syncCountdownTimer() {
    if (_hasActiveCountdowns()) {
      _countdownTimer ??= Timer.periodic(
        const Duration(seconds: 1),
        _onCountdownTick,
      );
    } else {
      _countdownTimer?.cancel();
      _countdownTimer = null;
    }
  }

  void _onCountdownTick(Timer timer) {
    if (!mounted) {
      timer.cancel();
      return;
    }
    final now = DateTime.now();
    _clockNotifier.value = now;

    final expiredSc = _superChats.any((sc) => sc.isExpiredAt(now));
    if (expiredSc) {
      setState(() {
        _superChats.removeWhere((sc) => sc.isExpiredAt(now));
        if (_latestSuperChat != null && _latestSuperChat!.isExpiredAt(now)) {
          _latestSuperChat = _superChats.isNotEmpty ? _superChats.first : null;
        }
      });
    }
    if (!_hasActiveCountdowns()) {
      timer.cancel();
      _countdownTimer = null;
    }
  }

  Future<void> _switchQuality(int qn) async {
    final roomId = _realRoomId;
    final res = await widget.apiService.fetchLivePlayUrl(
      roomId: roomId,
      qn: qn,
    );
    if (!mounted) return;
    if (res is ApiSuccess<OmniLivePlayStream>) {
      setState(() => _playStream = res.data);
      if (res.data.streamUrl.isNotEmpty) {
        await _player.openStream(
          videoUrl: res.data.streamUrl,
          bvid: 'live_$roomId',
          cid: roomId,
          duration: Duration.zero,
          title: _roomInfo?.title ?? widget.fallbackTitle ?? '直播间',
        );
      }
    }
  }

  Future<void> _toggleFollowAnchor() async {
    final uid = _roomInfo?.uid ?? 0;
    if (uid <= 0 || _followBusy) return;
    setState(() => _followBusy = true);
    final next = !_isFollowing;
    final res = await widget.apiService.modifyRelation(fid: uid, follow: next);
    if (!mounted) return;
    setState(() {
      _followBusy = false;
      if (res is ApiSuccess<bool>) {
        _isFollowing = next;
      } else if (res is ApiFailure<bool>) {
        _showSnack(res.message);
      }
    });
  }

  Future<void> _toggleFullscreen() async {
    _danmakuPopover.hide();
    if (_isMiniPip) {
      await _toggleMiniPip();
    }
    final next = !_isFullscreen;
    setState(() => _isFullscreen = next);
    if (widget.enableNativeFullscreen) {
      try {
        await windowManager.setFullScreen(next);
      } catch (_) {}
    }
  }

  Future<void> _toggleMiniPip() async {
    if (_miniPipBusy) return;
    _miniPipBusy = true;
    try {
      _danmakuPopover.hide();
      if (_showEmotePicker) {
        setState(() => _showEmotePicker = false);
      }
      if (_isFullscreen) {
        await _toggleFullscreen();
      }
      final next = !_isMiniPip;
      if (widget.enableNativeFullscreen) {
        try {
          if (next) {
            _wasMaximizedBeforePip = await windowManager.isMaximized();
            if (_wasMaximizedBeforePip) {
              await windowManager.unmaximize();
            } else {
              _savedNormalBounds = await windowManager.getBounds();
            }
            await windowManager.setMinimumSize(const Size(320, 180));
            await windowManager.setAlwaysOnTop(true);
            await windowManager.setSize(const Size(480, 270));
          } else {
            await windowManager.setAlwaysOnTop(_isAlwaysOnTop);
            await windowManager.setMinimumSize(const Size(960, 640));
            if (_wasMaximizedBeforePip) {
              _wasMaximizedBeforePip = false;
              await windowManager.maximize();
            } else {
              final prev = _savedNormalBounds;
              if (prev != null) {
                await windowManager.setBounds(prev);
              } else {
                await windowManager.setSize(const Size(1280, 820));
              }
            }
          }
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _isMiniPip = next);
      _revealControls();
    } finally {
      _miniPipBusy = false;
    }
  }

  Future<void> _toggleAlwaysOnTop() async {
    final next = !_isAlwaysOnTop;
    setState(() => _isAlwaysOnTop = next);
    if (widget.enableNativeFullscreen) {
      try {
        await windowManager.setAlwaysOnTop(next);
      } catch (_) {}
    }
  }

  void _toggleTheaterMode() {
    _danmakuPopover.hide();
    setState(() => _isTheaterMode = !_isTheaterMode);
  }

  void _appendLocalDanmakuBubble({
    required String text,
    String emoteUrl = '',
    String replyUname = '',
  }) {
    final myUser = widget.appController.currentUser;
    final localMsg = OmniLiveChatMessage(
      uid: myUser.mid,
      uname: myUser.uname.isNotEmpty ? myUser.uname : '我',
      text: text,
      emoteUrl: emoteUrl,
      replyUname: replyUname,
      timestamp: DateTime.now(),
    );
    setState(() {
      _messages.add(localMsg);
      if (_messages.length > _maxChatMessages) {
        _messages.removeAt(0);
      }
    });
    if (_showDanmaku) {
      _danmakuOverlayController.addItems(<DanmakuItem>[
        DanmakuItem(
          timeSeconds: _player.currentState.position.inMilliseconds / 1000.0,
          mode: 1,
          color: localMsg.color,
          text: text,
          midHash: localMsg.uid.toString(),
        ),
      ]);
    }
    if (!_disableAutoScroll) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_chatScrollController.hasClients) {
          _chatScrollController.jumpTo(
            _chatScrollController.position.maxScrollExtent,
          );
        }
      });
    }
  }

  Future<void> _sendChat() async {
    final text = _chatInputController.text.trim();
    if (text.isEmpty || _isSending) return;
    setState(() => _isSending = true);
    final replyUid = _replyTargetUid;
    final replyName = _replyTargetName;
    final res = await widget.apiService.sendLiveDanmakuRich(
      roomId: _realRoomId,
      msg: text,
      replyMid: replyUid,
    );
    if (!mounted) return;
    setState(() => _isSending = false);
    if (res is ApiSuccess<bool>) {
      _recentSentDanmaku.add((text: text, sentAt: DateTime.now()));
      _chatInputController.clear();
      setState(() {
        _replyTargetUid = 0;
        _replyTargetName = '';
      });
      _appendLocalDanmakuBubble(text: text, replyUname: replyName);
    } else if (res is ApiFailure<bool>) {
      _showSnack(res.message);
    }
  }

  Future<void> _joinAnchorLot(OmniLiveAnchorLot lot) async {
    if (_joiningAnchorLot) return;
    setState(() => _joiningAnchorLot = true);
    final ApiResult<bool> res;
    if (lot.danmu.isNotEmpty) {
      res = await widget.apiService.sendLiveDanmakuRich(
        roomId: _realRoomId,
        msg: lot.danmu,
      );
      if (res is ApiSuccess<bool>) {
        _recentSentDanmaku.add((text: lot.danmu, sentAt: DateTime.now()));
      }
    } else {
      res = await widget.apiService.joinLiveAnchorLot(
        roomId: _realRoomId,
        lotId: lot.id,
      );
    }
    if (!mounted) return;
    setState(() => _joiningAnchorLot = false);
    if (res is ApiSuccess<bool>) {
      if (lot.danmu.isNotEmpty) {
        _appendLocalDanmakuBubble(text: lot.danmu);
      }
      _showSnack(
        lot.danmu.isNotEmpty ? '已发送口令「${lot.danmu}」参与天选' : '已参与天选时刻抽奖',
      );
    } else if (res is ApiFailure<bool>) {
      _showSnack(res.message);
    }
  }

  Future<void> _drawRedPocket(OmniLiveRedPocket rp) async {
    if (_drawingRedPocket) return;
    setState(() => _drawingRedPocket = true);
    final res = await widget.apiService.drawLiveRedPocket(
      roomId: _realRoomId,
      ruid: _roomInfo?.uid ?? 0,
      lotId: rp.lotId,
    );
    if (!mounted) return;
    setState(() => _drawingRedPocket = false);
    switch (res) {
      case ApiSuccess<String>(:final data):
        _showSnack(data);
      case ApiFailure<String>(:final message):
        _showSnack(message);
    }
  }

  void _handleLikeTap() {
    setState(() {
      _sessionLikeCount += 1;
      _pendingLikesToReport += 1;
    });
    _likeDebounceTimer?.cancel();
    _likeDebounceTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted || _pendingLikesToReport <= 0) return;
      final count = _pendingLikesToReport;
      _pendingLikesToReport = 0;
      unawaited(
        widget.apiService.reportLiveLike(
          roomId: _realRoomId,
          anchorUid: _roomInfo?.uid ?? 0,
          uid: widget.appController.currentUser.mid,
          clickTime: count,
        ),
      );
    });
  }

  Future<void> _handleSelectEmote(OmniLiveEmoteItem emote) async {
    if (emote.isBigEmote && emote.uniqueId.isNotEmpty) {
      if (_isSending) return;
      setState(() {
        _showEmotePicker = false;
        _isSending = true;
      });
      final replyUid = _replyTargetUid;
      final replyName = _replyTargetName;
      final res = await widget.apiService.sendLiveDanmakuRich(
        roomId: _realRoomId,
        msg: emote.uniqueId,
        dmType: 1,
        replyMid: replyUid,
      );
      if (!mounted) return;
      setState(() => _isSending = false);
      if (res is ApiSuccess<bool>) {
        _recentSentDanmaku.add((text: emote.uniqueId, sentAt: DateTime.now()));
        setState(() {
          _replyTargetUid = 0;
          _replyTargetName = '';
        });
        _appendLocalDanmakuBubble(
          text: emote.emoji.isNotEmpty ? emote.emoji : emote.uniqueId,
          emoteUrl: emote.url,
          replyUname: replyName,
        );
      } else if (res is ApiFailure<bool>) {
        _showSnack(res.message);
      }
      return;
    }

    final insert = emote.emoji.isNotEmpty ? emote.emoji : emote.uniqueId;
    if (insert.isEmpty) return;
    final ctrl = _chatInputController;
    final sel = ctrl.selection;
    final text = ctrl.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final nextText = text.replaceRange(start, end, insert);
    ctrl.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + insert.length),
    );
  }

  void _openLiveWebRoom() {
    final url = 'https://live.bilibili.com/$_realRoomId';
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'live.bilibili.com' ||
        !RegExp(r'^/\d+$').hasMatch(uri.path)) {
      _showSnack('无效的直播间链接');
      return;
    }
    final customLauncher = widget.onOpenExternalUrl;
    if (customLauncher != null) {
      customLauncher(url);
      return;
    }
    if (Platform.isWindows) {
      unawaited(
        Process.start('cmd', <String>['/c', 'start', '', url], runInShell: false),
      );
    }
  }

  void _toggleDanmakuSettingsPopover() {
    _danmakuPopover.toggle(
      context: context,
      triggerKey: _danmakuSettingsBtnAnchorKey,
      stageKey: _videoStageAnchorKey,
      settingsGetter: () => _danmakuSettings,
      onSettingsChanged: (next, {bool persist = true}) {
        setState(() => _danmakuSettings = next);
        _danmakuPopover.markNeedsBuild();
        if (persist) {
          unawaited(widget.appController.setDanmakuSettings(next));
        }
      },
      onVisibilityChanged: (open) {
        if (!mounted) return;
        if (_showDanmakuSettings != open) {
          setState(() => _showDanmakuSettings = open);
        }
        _revealControls(scheduleHide: !open);
      },
      onPointerHoverChanged: (hovering) {
        _pointerOverControls = hovering;
        if (!hovering) {
          _revealControls();
        }
      },
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final primaryFocus = FocusManager.instance.primaryFocus;
    final isTypingInInput = primaryFocus != null &&
        primaryFocus != _focusNode &&
        primaryFocus.context?.widget is EditableText;

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (_danmakuPopover.isOpen) {
        _danmakuPopover.hide();
        return KeyEventResult.handled;
      }
      if (_showEmotePicker) {
        setState(() => _showEmotePicker = false);
        return KeyEventResult.handled;
      }
      if (isTypingInInput) {
        primaryFocus.unfocus();
        _focusNode.requestFocus();
        return KeyEventResult.handled;
      }
      if (_isMiniPip) {
        unawaited(_toggleMiniPip());
        return KeyEventResult.handled;
      }
      if (_isFullscreen) {
        unawaited(_toggleFullscreen());
        return KeyEventResult.handled;
      }
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.mediaPlayPause) {
      if (_player.currentState.isPlaying) {
        _player.pause();
      } else {
        _player.play();
      }
      _revealControls();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaPlay) {
      _player.play();
      _revealControls();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaPause || key == LogicalKeyboardKey.mediaStop) {
      _player.pause();
      _revealControls();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.audioVolumeMute) {
      _player.toggleMute();
      _revealControls();
      return KeyEventResult.handled;
    }

    if (isTypingInInput) return KeyEventResult.ignored;

    if (key == LogicalKeyboardKey.keyP) {
      unawaited(_toggleMiniPip());
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.space) {
      if (_player.currentState.isPlaying) {
        _player.pause();
      } else {
        _player.play();
      }
      _revealControls();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyM) {
      _player.toggleMute();
      _revealControls();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyD) {
      setState(() => _showDanmaku = !_showDanmaku);
      _revealControls();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyF) {
      unawaited(_toggleFullscreen());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _fitLabel(BoxFit fit) => switch (fit) {
        BoxFit.cover => '填充',
        BoxFit.fill => '拉伸',
        _ => '适应',
      };

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    _roomPollTimer?.cancel();
    _countdownTimer?.cancel();
    _likeDebounceTimer?.cancel();
    _giftCleanupTimer?.cancel();
    _msgSub?.cancel();
    _popSub?.cancel();
    _onlineSub?.cancel();
    _watchedSub?.cancel();
    _scDelSub?.cancel();
    _lotSub?.cancel();
    _rpSub?.cancel();
    _roomEventSub?.cancel();
    if (_isFullscreen && widget.enableNativeFullscreen) {
      unawaited(windowManager.setFullScreen(false));
    }
    if (_isMiniPip && widget.enableNativeFullscreen) {
      unawaited(windowManager.setAlwaysOnTop(false).catchError((Object _) {}));
      unawaited(
        windowManager
            .setMinimumSize(const Size(960, 640))
            .catchError((Object _) {}),
      );
      if (_wasMaximizedBeforePip) {
        unawaited(windowManager.maximize().catchError((Object _) {}));
      } else {
        final prev = _savedNormalBounds;
        if (prev != null) {
          unawaited(windowManager.setBounds(prev).catchError((Object _) {}));
        }
      }
    } else if (_isAlwaysOnTop && widget.enableNativeFullscreen) {
      unawaited(windowManager.setAlwaysOnTop(false));
    }
    final proxy = widget.activePlayerProxy;
    if (proxy is ProxyOmniPlayerController) {
      proxy.detach(_player);
    }
    if (_ownsWsClient) {
      _wsClient.disconnect();
    }
    if (_ownsPlayer) {
      _player.dispose();
    }
    _danmakuPopover.dispose();
    _danmakuOverlayController.dispose();
    _controlsVisible.dispose();
    _clockNotifier.dispose();
    _focusNode.dispose();
    _chatInputController.dispose();
    _chatScrollController.removeListener(_onChatScroll);
    _chatScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final darkTheme = _resolveDarkTheme();
    final title = _roomInfo?.title ?? widget.fallbackTitle ?? '直播间';
    final uname = _roomInfo?.uname ?? widget.fallbackUname ?? '主播';
    final bgUrl = (_roomInfo?.appBackground.isNotEmpty ?? false)
        ? _roomInfo!.appBackground
        : (_roomInfo?.coverUrl ?? '');
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final chatWidth = viewportWidth < 840 ? 250.0 : 360.0;

    return Theme(
      data: darkTheme,
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Scaffold(
          backgroundColor: const Color(0xFF0B0C10),
          body: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Color(0xFF0B0C10)),
              if (bgUrl.isNotEmpty)
                Opacity(
                  opacity: 0.35,
                  child: Image.network(
                    bgUrl,
                    fit: BoxFit.cover,
                    cacheWidth: 1280,
                    headers: const <String, String>{
                      'Referer': BiliEndpoints.liveReferer,
                      'User-Agent': BiliEndpoints.pcUserAgent,
                    },
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      Color(0xB80B0C10),
                      Color(0xDD0B0C10),
                      Color(0xF20B0C10),
                    ],
                  ),
                ),
              ),
              Column(
                children: [
                  if (!_isFullscreen && !_isMiniPip)
                    _buildAnchorAppBar(
                      darkTheme,
                      title,
                      uname,
                      viewportWidth,
                    ),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(child: _buildVideoStage(darkTheme, title)),
                        if (!_isTheaterMode && !_isFullscreen && !_isMiniPip)
                          Container(
                            width: chatWidth,
                            decoration: const BoxDecoration(
                              border: Border(
                                left: BorderSide(color: Color(0x18FFFFFF)),
                              ),
                            ),
                            child: Column(
                              children: [
                                Expanded(
                                  child: ValueListenableBuilder<DateTime>(
                                    valueListenable: _clockNotifier,
                                    builder: (context, now, _) =>
                                        OmniLiveChatPanel(
                                      messages: _messages,
                                      superChats: _superChats,
                                      anchorUid: _roomInfo?.uid ?? 0,
                                      scrollController: _chatScrollController,
                                      disableAutoScroll: _disableAutoScroll,
                                      onJumpToBottom: _jumpToBottom,
                                      showingSuperChatTab: _showingSuperChatTab,
                                      onToggleSuperChatTab: (v) => setState(
                                        () => _showingSuperChatTab = v,
                                      ),
                                      now: now,
                                      onReplyToMessage: (m) => setState(() {
                                        _replyTargetUid = m.uid;
                                        _replyTargetName = m.uname;
                                      }),
                                    ),
                                  ),
                                ),
                                OmniLiveBottomInput(
                                  controller: _chatInputController,
                                  showDanmaku: _showDanmaku,
                                  isSending: _isSending,
                                  onToggleDanmaku: () => setState(
                                    () => _showDanmaku = !_showDanmaku,
                                  ),
                                  onSend: _sendChat,
                                  replyTargetName: _replyTargetName,
                                  onClearReply: () => setState(() {
                                    _replyTargetUid = 0;
                                    _replyTargetName = '';
                                  }),
                                  onLikeTap: _handleLikeTap,
                                  sessionLikeCount: _sessionLikeCount,
                                  emotePackages: _emotePackages,
                                  showEmotePicker: _showEmotePicker,
                                  onToggleEmotePicker: () => setState(
                                    () => _showEmotePicker = !_showEmotePicker,
                                  ),
                                  onSelectEmote: _handleSelectEmote,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAnchorAppBar(
    ThemeData theme,
    String title,
    String uname,
    double viewportWidth,
  ) {
    final accent = theme.colorScheme.primary;
    final faceUrl = _roomInfo?.faceUrl ?? '';
    final areaName = _roomInfo?.areaName ?? '';
    final watchedText =
        _watchedText.isNotEmpty ? _watchedText : (_roomInfo?.watchedText ?? '');
    final subInfo = <String>[
      if (watchedText.isNotEmpty) watchedText,
      if (_realOnlineCount > 0)
        '在线 ${OmniVideoItem.formatCount(_realOnlineCount)}',
    ].join(' · ');

    final webBtnLabel = viewportWidth >= 960
        ? '竞猜 / 送礼（网页）'
        : (viewportWidth >= 720 ? '网页' : '');

    return OmniWindowTitleBar(
      useGlass: true,
      height: 54,
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      borderRadius: BorderRadius.circular(20),
      boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
      enableNativeWindowControls: widget.enableNativeFullscreen,
      leading: OmniBackButton(
        color: Colors.white,
        darkSurface: true,
        onPressed: () {
          _danmakuPopover.hide();
          Navigator.of(context).pop();
        },
      ),
      center: Row(
        children: [
          ClipOval(
            child: Container(
              width: 36,
              height: 36,
              color: const Color(0x28FFFFFF),
              child: faceUrl.isNotEmpty
                  ? Image.network(
                      faceUrl,
                      fit: BoxFit.cover,
                      cacheWidth: 96,
                      headers: const <String, String>{
                        'Referer': BiliEndpoints.liveReferer,
                        'User-Agent': BiliEndpoints.pcUserAgent,
                      },
                      errorBuilder: (_, _, _) => Center(
                        child: Text(
                          uname.isNotEmpty ? uname.characters.first : '主',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    )
                  : Center(
                      child: Text(
                        uname.isNotEmpty ? uname.characters.first : '主',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        uname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (areaName.isNotEmpty && viewportWidth >= 720) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x22FFFFFF),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          areaName,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                InkWell(
                  onTap: (_roomInfo?.uid ?? 0) > 0
                      ? () => _openUserSpace(_roomInfo!.uid, uname)
                      : null,
                  borderRadius: BorderRadius.circular(4),
                  child: Text(
                    subInfo.isNotEmpty ? '$subInfo · $title' : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if ((_roomInfo?.uid ?? 0) > 0) ...[
            const SizedBox(width: 12),
            FilledButton(
              onPressed: _followBusy ? null : _toggleFollowAnchor,
              style: FilledButton.styleFrom(
                backgroundColor:
                    _isFollowing ? const Color(0x28FFFFFF) : accent,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              child: Text(
                _isFollowing ? '已关注' : '+ 关注',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: '前往网页版直播间参与预言竞猜 / 送礼互动',
            child: InkWell(
              key: const Key('live_open_web_btn'),
              borderRadius: BorderRadius.circular(999),
              onTap: _openLiveWebRoom,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: webBtnLabel.isEmpty ? 8 : 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0x22FFFFFF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BiliSvg(
                      'ui/gamepad_game_line',
                      size: 13.5,
                      color: Colors.white,
                    ),
                    if (webBtnLabel.isNotEmpty) ...[
                      const SizedBox(width: 5),
                      Text(
                        webBtnLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (viewportWidth >= 720) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: '点击查看直播间详情、高能观众榜与大航海',
              child: InkWell(
                key: const Key('live_realtime_online_pill'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => _showRoomDetailsDialog(title, uname),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x22FFFFFF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.16),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: (_roomInfo?.liveStatus ?? 1) == 1
                              ? OmniThemeTokens.iosGreen
                              : Colors.white54,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _realOnlineCount > 0
                            ? '在线 ${OmniVideoItem.formatCount(_realOnlineCount)}'
                            : (watchedText.isNotEmpty ? watchedText : '直播中'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFeatures: <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 4),
          IconButton(
            key: const Key('live_refresh_stats_btn'),
            tooltip: '刷新实时人数',
            icon: const BiliSvg(
              'ui/arrow_refresh_line',
              size: 16,
              color: Colors.white70,
            ),
            onPressed: () => unawaited(_refreshRoomStats()),
          ),
          PopupMenuButton<String>(
            key: const Key('live_more_menu_btn'),
            tooltip: '更多',
            icon: const BiliSvg(
              'ui/more_vertical_fill',
              size: 18,
              color: Colors.white70,
            ),
            color: const Color(0xEE1E2026),
            onSelected: (action) async {
              final url = 'https://live.bilibili.com/$_realRoomId';
              if (action == 'room_details') {
                unawaited(_showRoomDetailsDialog(title, uname));
              } else if (action == 'copy_url') {
                await Clipboard.setData(ClipboardData(text: url));
                _showSnack('已复制直播间链接');
              } else if (action == 'copy_id') {
                await Clipboard.setData(
                  ClipboardData(text: _realRoomId.toString()),
                );
                _showSnack('已复制房间号 $_realRoomId');
              } else if (action == 'refresh') {
                unawaited(_initRoom());
              }
            },
            itemBuilder: (_) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'room_details',
                child: Text('房间详情与观众榜'),
              ),
              PopupMenuItem<String>(
                value: 'copy_url',
                child: Text('复制直播间链接'),
              ),
              PopupMenuItem<String>(
                value: 'copy_id',
                child: Text('复制房间号'),
              ),
              PopupMenuItem<String>(
                value: 'refresh',
                child: Text('刷新直播流'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _openUserSpace(int mid, String uname) {
    if (mid <= 0) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (spaceCtx) => OmniCardActionScope.wrapIfPresent(
          context,
          child: UserSpacePage(
            apiService: widget.apiService,
            mid: mid,
            uname: uname,
            enableNativeWindowControls: widget.enableNativeFullscreen,
            onLoginRequested:
                widget.onLoginRequested ?? () => _showSnack('请先在首页左下角扫码登录'),
            onVideoTap: (item) {
              Navigator.of(spaceCtx).pop();
              if (widget.onVideoTap != null) {
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                }
                widget.onVideoTap!(item);
              } else {
                _showSnack('已选择视频：${item.title}');
              }
            },
          ),
        ),
      ),
    );
  }

  Future<void> _showRoomDetailsDialog(String title, String uname) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (_) => OmniLiveRoomStatsDialog(
        roomId: _realRoomId,
        title: title,
        uname: uname,
        apiService: widget.apiService,
        initialSnapshot: OmniLiveRoomStatsSnapshot(
          realOnlineCount: _realOnlineCount,
          popularity: _popularity,
          watchedText: _watchedText,
          roomInfo: _roomInfo,
        ),
        onRefreshStats: () async {
          await _refreshRoomStats();
          return OmniLiveRoomStatsSnapshot(
            realOnlineCount: _realOnlineCount,
            popularity: _popularity,
            watchedText: _watchedText,
            roomInfo: _roomInfo,
          );
        },
        onOpenUserSpace: _openUserSpace,
        onFeedback: _showSnack,
      ),
    );
  }

  Widget _buildVideoStage(ThemeData theme, String title) {
    final playerCtrl = _player;
    final accent = theme.colorScheme.primary;
    final hasGiftBanners = _showGiftBanners && _giftBanners.isNotEmpty;

    return MouseRegion(
      onHover: (_) => _revealControls(),
      onEnter: (_) => _revealControls(),
      child: Container(
        key: _videoStageAnchorKey,
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (playerCtrl is MediaKitPlayerController)
              RepaintBoundary(
                child: Video(
                  controller: playerCtrl.videoController,
                  controls: NoVideoControls,
                  fit: _videoFit,
                ),
              )
            else
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'LIVE',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _revealControls,
                onDoubleTap: _toggleFullscreen,
              ),
            ),
            OmniDanmakuOverlay(
              controller: _danmakuOverlayController,
              enabled: _showDanmaku,
              isPlaying: true,
              settings: _danmakuSettings,
            ),
              if (_loading)
                const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              if (_error != null)
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _error!,
                          style: const TextStyle(color: Colors.white),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: _initRoom,
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (!_isMiniPip && (_anchorLot != null || _redPocket != null))
                Positioned(
                  top: 62,
                  left: 14,
                  child: ValueListenableBuilder<DateTime>(
                    valueListenable: _clockNotifier,
                    builder: (context, now, _) => OmniLiveActivityStack(
                      anchorLot: _anchorLot,
                      anchorLotCollapsed: _anchorLotCollapsed,
                      joiningAnchorLot: _joiningAnchorLot,
                      redPocket: _redPocket,
                      drawingRedPocket: _drawingRedPocket,
                      now: now,
                      onToggleAnchorLotCollapsed: () => setState(
                        () => _anchorLotCollapsed = !_anchorLotCollapsed,
                      ),
                      onDismissAnchorLot: () {
                        setState(() => _anchorLot = null);
                        _syncCountdownTimer();
                      },
                      onJoinAnchorLot: _joinAnchorLot,
                      onDrawRedPocket: _drawRedPocket,
                      onDismissRedPocket: () {
                        setState(() => _redPocket = null);
                        _syncCountdownTimer();
                      },
                      onOpenWebRoom: _openLiveWebRoom,
                    ),
                  ),
                ),
              if (!_isMiniPip &&
                  (hasGiftBanners ||
                      ((_isTheaterMode || _isFullscreen) &&
                          _latestSuperChat != null)))
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 66,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if ((_isTheaterMode || _isFullscreen) &&
                          _latestSuperChat != null)
                        SizedBox(
                          width: 290,
                          child: ValueListenableBuilder<DateTime>(
                            valueListenable: _clockNotifier,
                            builder: (context, now, _) =>
                                OmniLiveSuperChatCard(
                              item: _latestSuperChat!,
                              now: now,
                              onRemove: () =>
                                  setState(() => _latestSuperChat = null),
                            ),
                          ),
                        ),
                      if ((_isTheaterMode || _isFullscreen) &&
                          _latestSuperChat != null &&
                          hasGiftBanners)
                        const SizedBox(height: 8),
                      if (hasGiftBanners)
                        OmniLiveGiftBannerStack(banners: _giftBanners),
                    ],
                  ),
                ),
              if (_isMiniPip)
                Positioned.fill(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _controlsVisible,
                    builder: (context, visible, _) => AnimatedOpacity(
                      opacity: visible ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      child: IgnorePointer(
                        ignoring: !visible,
                        child: StreamBuilder<VideoState>(
                          stream: _player.videoStateStream,
                          initialData: _player.currentState,
                          builder: (context, snap) {
                            final st = snap.data ?? _player.currentState;
                            return OmniMiniPipOverlay(
                              badgeLabel: '直播 Mini-PiP',
                              showLiveDot: true,
                              isPlaying: st.isPlaying,
                              isMuted: st.isMuted,
                              showDanmaku: _showDanmaku,
                              enableNativeDrag: widget.enableNativeFullscreen,
                              exitButtonKey: const Key('live_pip_exit_button'),
                              restoreButtonKey:
                                  const Key('live_pip_restore_button'),
                              restoreLabel: '还原直播间',
                              onHoverChanged: (hovering) {
                                _pointerOverControls = hovering;
                                if (hovering) {
                                  _revealControls(scheduleHide: false);
                                } else {
                                  _scheduleHideControls();
                                }
                              },
                              onTogglePlayPause: () {
                                if (st.isPlaying) {
                                  _player.pause();
                                } else {
                                  _player.play();
                                }
                                _revealControls();
                              },
                              onToggleMute: () {
                                _player.toggleMute();
                                _revealControls();
                              },
                              onToggleDanmaku: () {
                                setState(() => _showDanmaku = !_showDanmaku);
                                _revealControls();
                              },
                              onRefresh: _initRoom,
                              onExitMiniPip: () => unawaited(_toggleMiniPip()),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              if (!_isMiniPip)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _controlsVisible,
                    builder: (context, visible, child) => AnimatedOpacity(
                      opacity: visible ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      child: IgnorePointer(
                        ignoring: !visible,
                        child: child,
                      ),
                    ),
                    child: _buildTopOverlay(title, accent),
                  ),
                ),
              if (!_isMiniPip)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _controlsVisible,
                    builder: (context, visible, child) => AnimatedOpacity(
                      opacity: visible ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      child: IgnorePointer(
                        ignoring: !visible,
                        child: child,
                      ),
                    ),
                    child: _buildBottomOverlay(accent),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopOverlay(String title, Color accent) {
    return MouseRegion(
      onEnter: (_) => _pointerOverControls = true,
      onExit: (_) {
        _pointerOverControls = false;
        _scheduleHideControls();
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 14, 22),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xB8000000), Colors.transparent],
          ),
        ),
        child: Row(
          children: [
            if (_isFullscreen) ...[
              OmniCinemaIconButton(
                tooltip: '退出全屏',
                icon: const BiliSvg(
                  'ui/arrow_left_line',
                  size: 16,
                  color: Colors.white,
                ),
                onPressed: _toggleFullscreen,
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OmniCinemaIconButton(
              key: const Key('live_gift_banner_toggle'),
              tooltip: _showGiftBanners ? '隐藏礼物/上舰横幅' : '显示礼物/上舰横幅',
              active: _showGiftBanners,
              activeColor: accent,
              icon: BiliSvg(
                'ui/gift_lottery_line',
                size: 16,
                color: _showGiftBanners ? Colors.white : Colors.white60,
              ),
              onPressed: () =>
                  setState(() => _showGiftBanners = !_showGiftBanners),
            ),
            if (widget.enableNativeFullscreen) ...[
              const SizedBox(width: 6),
              OmniCinemaIconButton(
                tooltip: _isAlwaysOnTop ? '取消置顶' : '窗口置顶',
                active: _isAlwaysOnTop,
                activeColor: accent,
                icon: BiliSvg(
                  _isAlwaysOnTop
                      ? 'ui/arrow_to_top_off_line'
                      : 'ui/arrow_to_top_up_line',
                  size: 16,
                  color: _isAlwaysOnTop ? Colors.white : Colors.white70,
                ),
                onPressed: _toggleAlwaysOnTop,
              ),
            ],
            if (!_isFullscreen) ...[
              const SizedBox(width: 6),
              OmniCinemaIconButton(
                key: const Key('live_pip_button'),
                tooltip: _isMiniPip ? '退出置顶小窗 (P)' : '置顶小窗 (P)',
                active: _isMiniPip,
                activeColor: accent,
                icon: BiliSvg(
                  'ui/miniplayer_line',
                  size: 16,
                  color: _isMiniPip ? Colors.white : Colors.white70,
                ),
                onPressed: () => unawaited(_toggleMiniPip()),
              ),
              const SizedBox(width: 6),
              OmniCinemaIconButton(
                tooltip: _isTheaterMode ? '显示聊天室' : '剧场模式',
                active: _isTheaterMode,
                activeColor: accent,
                icon: BiliSvg(
                  _isTheaterMode
                      ? 'ui/arrow_fullscreen_windows_exit_line'
                      : 'ui/arrow_fullscreen_windows_line',
                  size: 16,
                  color: Colors.white,
                ),
                onPressed: _toggleTheaterMode,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBottomOverlay(Color accent) {
    return MouseRegion(
      onEnter: (_) => _pointerOverControls = true,
      onExit: (_) {
        _pointerOverControls = false;
        _scheduleHideControls();
      },
      child: SelectionContainer.disabled(
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 22, 12, 10),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: <Color>[Color(0xD6000000), Colors.transparent],
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showLivePill = constraints.maxWidth >= 460;
              return StreamBuilder<VideoState>(
                stream: _player.videoStateStream,
                initialData: _player.currentState,
                builder: (context, snapshot) {
                  final st = snapshot.data ?? _player.currentState;
                  return Row(
                    children: [
                      OmniCinemaIconButton(
                        tooltip: st.isPlaying ? '暂停 (Space)' : '播放 (Space)',
                        icon: BiliSvg(
                          st.isPlaying ? 'ui/pause_fill' : 'ui/play_fill',
                          size: 15,
                          color: Colors.white,
                        ),
                        onPressed: () {
                          if (st.isPlaying) {
                            _player.pause();
                          } else {
                            _player.play();
                          }
                          _scheduleHideControls();
                        },
                      ),
                      const SizedBox(width: 6),
                      OmniCinemaIconButton(
                        tooltip: '刷新直播流',
                        icon: const BiliSvg(
                          'ui/arrow_refresh_line',
                          size: 15.5,
                          color: Colors.white,
                        ),
                        onPressed: _initRoom,
                      ),
                      const SizedBox(width: 6),
                      OmniCinemaVolumeControl(
                        volume: st.volume,
                        isMuted: st.isMuted,
                        onToggleMute: () => _player.toggleMute(),
                        onVolumeChanged: (v) => _player.setVolume(v),
                        onPopoverVisibilityChanged: (open) {
                          _pointerOverControls = open;
                          if (!open) _scheduleHideControls();
                        },
                      ),
                      if (showLivePill) ...[
                        const SizedBox(width: 8),
                        Container(
                          height: 24,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.085),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                              width: 0.85,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: (_roomInfo?.liveStatus ?? 1) == 1
                                      ? OmniThemeTokens.iosGreen
                                      : Colors.white54,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              const Text(
                                'LIVE · 实时流',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const Spacer(),
                      OmniCinemaIconButton(
                        key: const Key('live_danmaku_toggle_btn'),
                        tooltip: _showDanmaku ? '关闭弹幕 (D)' : '开启弹幕 (D)',
                        active: _showDanmaku,
                        activeColor: accent,
                        icon: BiliSvg(
                          _showDanmaku
                              ? 'ui/brandtv_danmu_on_line'
                              : 'ui/brandtv_danmu_off_line',
                          size: 16.5,
                          color: _showDanmaku ? Colors.white : Colors.white70,
                        ),
                        onPressed: () =>
                            setState(() => _showDanmaku = !_showDanmaku),
                      ),
                      const SizedBox(width: 6),
                      TapRegion(
                        groupId: _danmakuPopover.tapRegionGroupId,
                        child: KeyedSubtree(
                          key: _danmakuSettingsBtnAnchorKey,
                          child: OmniCinemaIconButton(
                            key: const Key('live_danmaku_settings_button'),
                            tooltip: '弹幕设置',
                            active: _showDanmakuSettings,
                            activeColor: accent,
                            icon: BiliSvg(
                              'ui/brandtv_danmu_setting_line',
                              size: 16.5,
                              color: Colors.white,
                            ),
                            onPressed: _toggleDanmakuSettingsPopover,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      PopupMenuButton<BoxFit>(
                        tooltip: '画面比例',
                        color: const Color(0xEE1E2026),
                        initialValue: _videoFit,
                        onSelected: (fit) => setState(() => _videoFit = fit),
                        itemBuilder: (_) => const <PopupMenuEntry<BoxFit>>[
                          PopupMenuItem<BoxFit>(
                            value: BoxFit.contain,
                            child: Text('适应'),
                          ),
                          PopupMenuItem<BoxFit>(
                            value: BoxFit.cover,
                            child: Text('填充'),
                          ),
                          PopupMenuItem<BoxFit>(
                            value: BoxFit.fill,
                            child: Text('拉伸'),
                          ),
                        ],
                        child: OmniCinemaBadgeButton(
                          label: _fitLabel(_videoFit),
                          active: _videoFit != BoxFit.contain,
                          activeColor: accent,
                        ),
                      ),
                      if (_playStream != null &&
                          _playStream!.acceptQn.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        PopupMenuButton<int>(
                          tooltip: '直播画质',
                          color: const Color(0xEE1E2026),
                          onSelected: _switchQuality,
                          itemBuilder: (_) => <PopupMenuEntry<int>>[
                            for (final qn in _playStream!.acceptQn)
                              PopupMenuItem<int>(
                                value: qn,
                                child:
                                    Text(_playStream!.qnDescMap[qn] ?? 'QN $qn'),
                              ),
                          ],
                          child: OmniCinemaBadgeButton(
                            label: _playStream!
                                    .qnDescMap[_playStream!.currentQn] ??
                                '原画',
                            activeColor: accent,
                          ),
                        ),
                      ],
                      const SizedBox(width: 4),
                      const OmniCinemaBarDivider(),
                      const SizedBox(width: 4),
                      OmniCinemaIconButton(
                        tooltip: _isFullscreen ? '退出全屏 (F)' : '全屏 (F)',
                        active: _isFullscreen,
                        activeColor: accent,
                        icon: BiliSvg(
                          _isFullscreen
                              ? 'ui/arrow_collapse_fullscreen_double_line'
                              : 'ui/arrow_expand_fullscreen_double_line',
                          size: 16.5,
                          color: Colors.white,
                        ),
                        onPressed: _toggleFullscreen,
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
