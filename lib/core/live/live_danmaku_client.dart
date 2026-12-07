import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../models/content_ecosystem.dart';
import '../models/video_item.dart';

/// Bilibili Live room WebSocket binary protocol client.
///
/// Supports 16-byte big-endian headers, authentication (`opCode = 7` with
/// `buvid3`), auth-ack (`opCode = 8`), 30-second heartbeats (`opCode = 2`),
/// popularity replies (`opCode = 3`), plain (`protover = 0/1`) and
/// zlib-compressed (`protover = 2`) frames, exponential-backoff auto-reconnect,
/// and full live event parsing (`DANMU_MSG`, `SUPER_CHAT_MESSAGE`,
/// `SUPER_CHAT_MESSAGE_DELETE`, `SEND_GIFT`, `COMBO_SEND`, `GUARD_BUY`,
/// `USER_TOAST_MSG`, `ANCHOR_LOT_*`, `POPULARITY_RED_POCKET_*`, `ROOM_CHANGE`,
/// `LIVE`, `PREPARING`, `PK_BATTLE_START_NEW`, `LIVE_INTERACTIVE_GAME`).
class LiveDanmakuClient {
  static final ZLibDecoder _zlib = ZLibDecoder();

  WebSocket? _socket;
  StreamSubscription<dynamic>? _sub;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  int _seq = 1;
  int _connectGen = 0;
  int _reconnectAttempts = 0;
  bool _disposed = false;

  int _lastRoomId = 0;
  int _lastUid = 0;
  String _lastToken = '';
  String _lastBuvid = '';
  List<String> _lastHosts = const <String>[];

  final StreamController<OmniLiveChatMessage> _msgController =
      StreamController<OmniLiveChatMessage>.broadcast();
  final StreamController<int> _popController =
      StreamController<int>.broadcast();
  final StreamController<int> _onlineCountController =
      StreamController<int>.broadcast();
  final StreamController<String> _watchedTextController =
      StreamController<String>.broadcast();
  final StreamController<List<int>> _deletedScController =
      StreamController<List<int>>.broadcast();
  final StreamController<OmniLiveAnchorLot> _anchorLotController =
      StreamController<OmniLiveAnchorLot>.broadcast();
  final StreamController<OmniLiveRedPocket> _redPocketController =
      StreamController<OmniLiveRedPocket>.broadcast();
  final StreamController<OmniLiveRoomEvent> _roomEventController =
      StreamController<OmniLiveRoomEvent>.broadcast();

  Stream<OmniLiveChatMessage> get messages => _msgController.stream;
  Stream<int> get popularity => _popController.stream;
  Stream<int> get onlineCount => _onlineCountController.stream;
  Stream<String> get watchedText => _watchedTextController.stream;
  Stream<List<int>> get deletedSuperChatIds => _deletedScController.stream;
  Stream<OmniLiveAnchorLot> get anchorLotEvents => _anchorLotController.stream;
  Stream<OmniLiveRedPocket> get redPocketEvents => _redPocketController.stream;
  Stream<OmniLiveRoomEvent> get roomEvents => _roomEventController.stream;

  /// Encodes a 16-byte Bilibili live WebSocket frame.
  static Uint8List encodePacket(
    int opCode,
    Uint8List body, {
    int protocolVer = 1,
    int seq = 1,
  }) {
    final totalLength = 16 + body.length;
    final header = ByteData(16)
      ..setUint32(0, totalLength, Endian.big)
      ..setUint16(4, 16, Endian.big)
      ..setUint16(6, protocolVer, Endian.big)
      ..setUint32(8, opCode, Endian.big)
      ..setUint32(12, seq, Endian.big);
    final builder = BytesBuilder(copy: false)
      ..add(header.buffer.asUint8List())
      ..add(body);
    return builder.toBytes();
  }

  /// Builds the room authentication packet (`opCode = 7`, `protover = 2`).
  static Uint8List buildAuthPacket({
    required int roomId,
    required int uid,
    required String token,
    String buvid = '',
  }) {
    final payload = jsonEncode(<String, Object?>{
      'uid': uid,
      'roomid': roomId,
      'protover': 2,
      'platform': 'web',
      'type': 2,
      if (buvid.isNotEmpty) 'buvid': buvid,
      if (token.isNotEmpty) 'key': token,
    });
    return encodePacket(
      7,
      Uint8List.fromList(utf8.encode(payload)),
      protocolVer: 1,
      seq: 1,
    );
  }

  /// Builds a heartbeat packet (`opCode = 2`).
  static Uint8List buildHeartbeatPacket({int seq = 1}) {
    return encodePacket(2, Uint8List(0), protocolVer: 1, seq: seq);
  }

  /// Decodes one or more concatenated / zlib-compressed frames.
  static ({List<Map<String, dynamic>> commands, int? popularity}) decodePacket(
    Uint8List data,
  ) {
    final commands = <Map<String, dynamic>>[];
    int? popularity;

    void walkFrames(Uint8List buf) {
      var offset = 0;
      while (offset + 16 <= buf.length) {
        final view = ByteData.sublistView(buf, offset);
        final totalSize = view.getUint32(0, Endian.big);
        final headerSize = view.getUint16(4, Endian.big);
        final protoVer = view.getUint16(6, Endian.big);
        final opCode = view.getUint32(8, Endian.big);

        if (totalSize < 16 || headerSize < 16 || offset + totalSize > buf.length) {
          break;
        }
        final body = Uint8List.sublistView(
          buf,
          offset + headerSize,
          offset + totalSize,
        );

        if (opCode == 3 && body.length >= 4) {
          popularity = ByteData.sublistView(body).getUint32(0, Endian.big);
        } else if (opCode == 5) {
          if (protoVer == 0 || protoVer == 1) {
            try {
              final decoded = jsonDecode(utf8.decode(body));
              if (decoded is Map<String, dynamic>) {
                commands.add(decoded);
              }
            } catch (_) {}
          } else if (protoVer == 2) {
            try {
              final inflated = _zlib.convert(body);
              walkFrames(
                inflated is Uint8List ? inflated : Uint8List.fromList(inflated),
              );
            } catch (_) {}
          }
        }
        offset += totalSize;
      }
    }

    walkFrames(data);
    return (commands: commands, popularity: popularity);
  }

  static bool _containsAuthAck(Uint8List buf) {
    var offset = 0;
    while (offset + 16 <= buf.length) {
      final view = ByteData.sublistView(buf, offset);
      final totalSize = view.getUint32(0, Endian.big);
      final opCode = view.getUint32(8, Endian.big);
      if (totalSize < 16 || offset + totalSize > buf.length) break;
      if (opCode == 8) return true;
      offset += totalSize;
    }
    return false;
  }

  /// Parses `DANMU_MSG`, `SUPER_CHAT_MESSAGE(_JPN)`, `SEND_GIFT`, `COMBO_SEND`,
  /// `GUARD_BUY`, and `USER_TOAST_MSG` JSON payloads into [OmniLiveChatMessage].
  static OmniLiveChatMessage? parseCommand(Map<String, dynamic> json) {
    final cmd = (json['cmd'] ?? '').toString();
    if (cmd.startsWith('DANMU_MSG')) {
      return _parseDanmuMsg(json);
    }
    if (cmd == 'SUPER_CHAT_MESSAGE' || cmd == 'SUPER_CHAT_MESSAGE_JPN') {
      final data = json['data'];
      if (data is! Map<String, dynamic>) return null;
      return OmniLiveChatMessage.fromSuperChatJson(data);
    }
    if (cmd == 'SEND_GIFT') {
      return _parseSendGift(json);
    }
    if (cmd == 'COMBO_SEND') {
      return _parseComboSend(json);
    }
    if (cmd == 'GUARD_BUY') {
      return _parseGuardBuy(json);
    }
    if (cmd == 'USER_TOAST_MSG') {
      return _parseUserToast(json);
    }
    return null;
  }

  static OmniLiveChatMessage? _parseDanmuMsg(Map<String, dynamic> json) {
    final info = json['info'];
    if (info is! List || info.length < 3) return null;
    final text = (info[1] ?? '').toString().trim();
    if (text.isEmpty) return null;

    var color = 0xFFFFFFFF;
    var uid = 0;
    var uname = '观众';
    var medalName = '';
    var medalLevel = 0;
    var replyUname = '';
    var emoteUrl = '';
    final inlineEmotes = <String, String>{};

    final meta = info[0];
    if (meta is List) {
      if (meta.length > 3 && meta[3] is num) {
        color = 0xFF000000 | (meta[3] as num).toInt();
      }
      // Big room emoticon (`info[0][13]`)
      if (meta.length > 13 && meta[13] is Map) {
        final rawUrl = (meta[13] as Map)['url']?.toString() ?? '';
        emoteUrl = OmniVideoItem.normalizeCoverUrl(rawUrl);
      }
      // New v2 envelope (`info[0][15]`) carrying uinfo, medal, reply & inline emotes
      if (meta.length > 15 && meta[15] is Map) {
        final v2 = meta[15] as Map;
        final user = v2['user'];
        if (user is Map) {
          uid = (user['uid'] as num?)?.toInt() ?? uid;
          final base = user['base'];
          if (base is Map) {
            final baseName = (base['name'] ?? '').toString().trim();
            if (baseName.isNotEmpty) uname = baseName;
          }
          final medal = user['medal'];
          if (medal is Map) {
            final mName = (medal['name'] ?? '').toString().trim();
            final mLevel = (medal['level'] as num?)?.toInt() ?? 0;
            if (mName.isNotEmpty) {
              medalName = mName;
              medalLevel = mLevel;
            }
          }
        }
        final rawExtra = v2['extra'];
        Map<String, dynamic>? extraMap;
        if (rawExtra is String && rawExtra.isNotEmpty) {
          try {
            final decoded = jsonDecode(rawExtra);
            if (decoded is Map<String, dynamic>) extraMap = decoded;
          } catch (_) {}
        } else if (rawExtra is Map<String, dynamic>) {
          extraMap = rawExtra;
        }
        if (extraMap != null) {
          if (extraMap['color'] is num) {
            color = 0xFF000000 | (extraMap['color'] as num).toInt();
          }
          final replyName = (extraMap['reply_uname'] ?? '').toString().trim();
          if (replyName.isNotEmpty) replyUname = replyName;
          final rawEmots = extraMap['emots'];
          if (rawEmots is Map) {
            rawEmots.forEach((k, v) {
              if (v is Map) {
                final u = OmniVideoItem.normalizeCoverUrl(
                  (v['url'] ?? '').toString(),
                );
                if (u.isNotEmpty) {
                  inlineEmotes[k.toString()] = u;
                }
              }
            });
          }
        }
      }
    }

    // Legacy user fallback (`info[2]`)
    final user = info[2];
    if (user is List && user.length >= 2) {
      if (uid <= 0) uid = (user[0] as num?)?.toInt() ?? 0;
      if (uname == '观众') {
        final legacyName = (user[1] ?? '').toString().trim();
        if (legacyName.isNotEmpty) uname = legacyName;
      }
    }

    // Legacy medal fallback (`info[3]`)
    if (medalName.isEmpty &&
        info.length > 3 &&
        info[3] is List &&
        (info[3] as List).length >= 2) {
      final medal = info[3] as List;
      medalLevel = (medal[0] as num?)?.toInt() ?? 0;
      medalName = (medal[1] ?? '').toString();
    }

    return OmniLiveChatMessage(
      kind: OmniLiveMessageKind.chat,
      uid: uid,
      uname: uname,
      text: text,
      medalName: medalName,
      medalLevel: medalLevel,
      replyUname: replyUname,
      emoteUrl: emoteUrl,
      inlineEmotes: inlineEmotes,
      color: color,
      timestamp: DateTime.now(),
    );
  }

  static OmniLiveChatMessage? _parseSendGift(Map<String, dynamic> json) {
    final data = json['data'];
    if (data is! Map<String, dynamic>) return null;
    final giftName = (data['giftName'] ?? data['gift_name'] ?? '').toString().trim();
    if (giftName.isEmpty) return null;
    final uname = (data['uname'] ?? '观众').toString().trim();
    final numCount = (data['num'] as num?)?.toInt() ?? 1;
    final action = (data['action'] ?? '投喂').toString().trim();
    final coinType = (data['coin_type'] ?? '').toString();
    final rawPrice = (data['price'] as num?)?.toInt() ?? 0;
    final yuan = coinType == 'gold' ? (rawPrice * numCount) ~/ 1000 : 0;

    return OmniLiveChatMessage(
      kind: OmniLiveMessageKind.gift,
      uid: (data['uid'] as num?)?.toInt() ?? 0,
      uname: uname,
      avatarUrl: OmniVideoItem.normalizeCoverUrl((data['face'] ?? '').toString()),
      text: '${action.isEmpty ? '投喂' : action} $giftName ×$numCount',
      giftName: giftName,
      giftNum: numCount,
      giftPrice: yuan,
      timestamp: DateTime.now(),
    );
  }

  static OmniLiveChatMessage? _parseComboSend(Map<String, dynamic> json) {
    final data = json['data'];
    if (data is! Map<String, dynamic>) return null;
    final giftName = (data['gift_name'] ?? '').toString().trim();
    if (giftName.isEmpty) return null;
    final uname = (data['uname'] ?? '观众').toString().trim();
    final comboNum = (data['combo_num'] as num?)?.toInt() ??
        (data['total_num'] as num?)?.toInt() ??
        1;
    final action = (data['action'] ?? '投喂').toString().trim();
    final rawTotal = (data['combo_total_coin'] as num?)?.toInt() ?? 0;
    final coinType = (data['coin_type'] ?? '').toString();
    final yuan = coinType == 'gold' ? rawTotal ~/ 1000 : 0;

    return OmniLiveChatMessage(
      kind: OmniLiveMessageKind.gift,
      uid: (data['uid'] as num?)?.toInt() ?? 0,
      uname: uname,
      text: '${action.isEmpty ? '投喂' : action} $giftName ×$comboNum',
      giftName: giftName,
      giftNum: comboNum,
      giftPrice: yuan,
      timestamp: DateTime.now(),
    );
  }

  static OmniLiveChatMessage? _parseGuardBuy(Map<String, dynamic> json) {
    final data = json['data'];
    if (data is! Map<String, dynamic>) return null;
    final uname = (data['username'] ?? '大航海').toString().trim();
    final level = (data['guard_level'] as num?)?.toInt() ?? 3;
    final numMonths = (data['num'] as num?)?.toInt() ?? 1;
    final rankName = switch (level) {
      1 => '总督',
      2 => '提督',
      _ => '舰长',
    };
    return OmniLiveChatMessage(
      kind: OmniLiveMessageKind.guard,
      uid: (data['uid'] as num?)?.toInt() ?? 0,
      uname: uname,
      text: '开通了 $numMonths 个月 $rankName',
      giftName: rankName,
      giftNum: numMonths,
      guardLevel: level,
      timestamp: DateTime.now(),
    );
  }

  static OmniLiveChatMessage? _parseUserToast(Map<String, dynamic> json) {
    final data = json['data'];
    if (data is! Map<String, dynamic>) return null;
    final uname = (data['username'] ?? '大航海').toString().trim();
    final level = (data['guard_level'] as num?)?.toInt() ?? 3;
    final numVal = (data['num'] as num?)?.toInt() ?? 1;
    final unit = (data['unit'] ?? '月').toString().trim();
    final rankName = switch (level) {
      1 => '总督',
      2 => '提督',
      _ => '舰长',
    };
    final toastMsg = (data['toast_msg'] ?? '').toString().trim();
    return OmniLiveChatMessage(
      kind: OmniLiveMessageKind.guard,
      uid: (data['uid'] as num?)?.toInt() ?? 0,
      uname: uname,
      text: toastMsg.isNotEmpty ? toastMsg : '开通了 $numVal $unit $rankName',
      giftName: rankName,
      giftNum: numVal,
      guardLevel: level,
      timestamp: DateTime.now(),
    );
  }

  /// Connects to the first reachable live danmaku WebSocket server with
  /// exponential-backoff auto-reconnect on drop.
  Future<void> connect({
    required int roomId,
    required int uid,
    required String token,
    required List<String> hosts,
    String buvid = '',
  }) async {
    _lastRoomId = roomId;
    _lastUid = uid;
    _lastToken = token;
    _lastBuvid = buvid;
    _lastHosts = List<String>.from(hosts);
    _reconnectAttempts = 0;
    await _connectInternal();
  }

  Future<void> _connectInternal() async {
    final gen = ++_connectGen;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _closeSocketOnly();
    if (_disposed || gen != _connectGen) return;

    final targets = _lastHosts.isNotEmpty
        ? _lastHosts
        : const <String>['wss://broadcastlv.chat.bilibili.com:443/sub'];

    WebSocket? socket;
    for (final url in targets) {
      if (_disposed || gen != _connectGen) return;
      try {
        socket = await WebSocket.connect(url).timeout(
          const Duration(seconds: 6),
        );
        break;
      } catch (_) {}
    }
    if (socket == null || _disposed || gen != _connectGen) {
      await socket?.close();
      if (!_disposed && gen == _connectGen) {
        _scheduleReconnect(gen);
      }
      return;
    }

    _socket = socket;
    _reconnectAttempts = 0;
    _sub = socket.listen(
      (raw) => _onData(raw, gen),
      onError: (_) {
        if (!_disposed && gen == _connectGen) {
          _scheduleReconnect(gen);
        }
      },
      onDone: () {
        _heartbeatTimer?.cancel();
        if (!_disposed && gen == _connectGen) {
          _scheduleReconnect(gen);
        }
      },
      cancelOnError: false,
    );

    socket.add(
      buildAuthPacket(
        roomId: _lastRoomId,
        uid: _lastUid,
        token: _lastToken,
        buvid: _lastBuvid,
      ),
    );
    _startHeartbeat(gen);
  }

  void _startHeartbeat(int gen, {bool sendImmediate = false}) {
    _heartbeatTimer?.cancel();
    if (sendImmediate) {
      _sendHeartbeatNow(gen);
    }
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _sendHeartbeatNow(gen);
    });
  }

  void _sendHeartbeatNow(int gen) {
    if (_disposed || gen != _connectGen) return;
    final s = _socket;
    if (s == null) return;
    try {
      s.add(buildHeartbeatPacket(seq: ++_seq));
    } catch (_) {}
  }

  void _scheduleReconnect(int gen) {
    if (_disposed || gen != _connectGen || _lastRoomId <= 0) return;
    _heartbeatTimer?.cancel();
    _reconnectTimer?.cancel();
    final delaySec = math.min(16, 2 << _reconnectAttempts.clamp(0, 3));
    _reconnectAttempts++;
    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      if (!_disposed && gen == _connectGen) {
        unawaited(_connectInternal());
      }
    });
  }

  void _onData(dynamic raw, int gen) {
    if (_disposed || gen != _connectGen) return;
    final Uint8List bytes;
    if (raw is Uint8List) {
      bytes = raw;
    } else if (raw is List<int>) {
      bytes = Uint8List.fromList(raw);
    } else {
      return;
    }
    if (_containsAuthAck(bytes)) {
      _startHeartbeat(gen, sendImmediate: true);
    }
    processRawPacket(bytes);
  }

  /// Processes a raw binary WebSocket packet and dispatches parsed events to
  /// all broadcast streams. Also usable in tests without opening a socket.
  void processRawPacket(Uint8List bytes) {
    if (_disposed) return;
    final parsed = decodePacket(bytes);
    if (parsed.popularity != null && !_popController.isClosed) {
      _popController.add(parsed.popularity!);
    }
    for (final cmd in parsed.commands) {
      _dispatchCommand(cmd);
    }
  }

  void _dispatchCommand(Map<String, dynamic> cmd) {
    final cmdName = (cmd['cmd'] ?? '').toString();
    switch (cmdName) {
      case 'ONLINE_RANK_COUNT':
        final data = cmd['data'];
        if (data is Map<String, dynamic>) {
          final count = (data['online_count'] as num?)?.toInt() ??
              (data['count'] as num?)?.toInt() ??
              0;
          if (count > 0 && !_onlineCountController.isClosed) {
            _onlineCountController.add(count);
          }
        }
        return;
      case 'WATCHED_CHANGE':
        final data = cmd['data'];
        if (data is Map<String, dynamic>) {
          final rawText = (data['text_large'] ?? '').toString().trim();
          final numVal = (data['num'] as num?)?.toInt() ?? 0;
          final text = rawText.isNotEmpty
              ? rawText
              : (numVal > 0 ? '$numVal人看过' : '');
          if (text.isNotEmpty && !_watchedTextController.isClosed) {
            _watchedTextController.add(text);
          }
        }
        return;
      case 'SUPER_CHAT_MESSAGE_DELETE':
        final rawIds = cmd['data']?['ids'];
        if (rawIds is List && !_deletedScController.isClosed) {
          final ids = rawIds
              .map((e) => (e as num?)?.toInt() ?? int.tryParse('$e') ?? 0)
              .where((e) => e > 0)
              .toList(growable: false);
          if (ids.isNotEmpty) {
            _deletedScController.add(ids);
          }
        }
        return;
      case 'ANCHOR_LOT_START':
      case 'ANCHOR_LOT_CHECKSTATUS':
        final data = cmd['data'];
        if (data is Map<String, dynamic> && !_anchorLotController.isClosed) {
          final lot = OmniLiveAnchorLot.fromJson(data, status: 0);
          if (lot != null) _anchorLotController.add(lot);
        }
        return;
      case 'ANCHOR_LOT_END':
        final data = cmd['data'];
        if (data is Map<String, dynamic> && !_anchorLotController.isClosed) {
          final lot = OmniLiveAnchorLot.fromJson(data, status: 1);
          if (lot != null) _anchorLotController.add(lot.copyWith(status: 1));
        }
        return;
      case 'ANCHOR_LOT_AWARD':
        final data = cmd['data'];
        if (data is Map<String, dynamic> && !_anchorLotController.isClosed) {
          final lot = OmniLiveAnchorLot.fromJson(data, status: 2);
          if (lot != null) _anchorLotController.add(lot.copyWith(status: 2));
        }
        return;
      case 'POPULARITY_RED_POCKET_NEW':
      case 'POPULARITY_RED_POCKET_START':
        final data = cmd['data'];
        if (data is Map<String, dynamic> && !_redPocketController.isClosed) {
          final rp = OmniLiveRedPocket.fromJson(data);
          if (rp != null) _redPocketController.add(rp);
        }
        return;
      case 'POPULARITY_RED_POCKET_WINNER_LIST':
        final data = cmd['data'];
        if (data is Map<String, dynamic> && !_redPocketController.isClosed) {
          final lotId = (data['lot_id'] as num?)?.toInt() ?? 0;
          final rawWinners = data['winner_info'] as List<dynamic>? ?? const [];
          final names = <String>[];
          for (final w in rawWinners) {
            if (w is List && w.length >= 2) {
              final n = (w[1] ?? '').toString().trim();
              if (n.isNotEmpty) names.add(n);
            }
          }
          if (lotId > 0) {
            _redPocketController.add(
              OmniLiveRedPocket(
                lotId: lotId,
                ended: true,
                winners: names,
              ),
            );
          }
        }
        return;
      case 'ROOM_CHANGE':
        final title = (cmd['data']?['title'] ?? '').toString().trim();
        if (title.isNotEmpty && !_roomEventController.isClosed) {
          _roomEventController.add(
            OmniLiveRoomEvent(
              type: OmniLiveRoomEventType.titleChanged,
              title: title,
            ),
          );
        }
        return;
      case 'LIVE':
        if (!_roomEventController.isClosed) {
          _roomEventController.add(
            const OmniLiveRoomEvent(
              type: OmniLiveRoomEventType.liveStarted,
              message: '主播已开播',
            ),
          );
        }
        return;
      case 'PREPARING':
        if (!_roomEventController.isClosed) {
          _roomEventController.add(
            const OmniLiveRoomEvent(
              type: OmniLiveRoomEventType.liveStopped,
              message: '主播已下播',
            ),
          );
        }
        return;
      case 'PK_BATTLE_START_NEW':
      case 'LIVE_INTERACTIVE_GAME':
        if (!_roomEventController.isClosed) {
          _roomEventController.add(
            OmniLiveRoomEvent(
              type: OmniLiveRoomEventType.interactiveNotice,
              message: cmdName == 'PK_BATTLE_START_NEW'
                  ? '房间正在进行 PK 互动，可点击顶栏「竞猜 / 送礼（网页）」参与'
                  : '房间有新互动玩法，可点击顶栏「竞猜 / 送礼（网页）」参与',
            ),
          );
        }
        return;
      default:
        break;
    }

    final msg = parseCommand(cmd);
    if (msg != null && !_msgController.isClosed) {
      _msgController.add(msg);
    }
  }

  Future<void> _closeSocketOnly() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    await _sub?.cancel();
    _sub = null;
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
  }

  Future<void> disconnect({bool closeStreams = true}) async {
    _connectGen++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _closeSocketOnly();
    if (closeStreams && !_disposed) {
      _disposed = true;
      await _msgController.close();
      await _popController.close();
      await _onlineCountController.close();
      await _watchedTextController.close();
      await _deletedScController.close();
      await _anchorLotController.close();
      await _redPocketController.close();
      await _roomEventController.close();
    }
  }
}
