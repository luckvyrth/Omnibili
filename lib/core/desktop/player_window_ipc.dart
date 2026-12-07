import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/video_item.dart';

/// Parsed CLI arguments for a standalone `--player-window` subprocess.
class OmniPlayerWindowArgs {
  final int slot;
  final int ipcPort;
  final String token;

  const OmniPlayerWindowArgs({
    required this.slot,
    required this.ipcPort,
    required this.token,
  });

  static OmniPlayerWindowArgs? tryParse(List<String> args) {
    if (!args.contains('--player-window')) return null;
    var slot = 1;
    var ipcPort = 0;
    var token = '';
    for (final arg in args) {
      if (arg.startsWith('--slot=')) {
        slot = int.tryParse(arg.substring('--slot='.length)) ?? 1;
      } else if (arg.startsWith('--ipc-port=')) {
        ipcPort = int.tryParse(arg.substring('--ipc-port='.length)) ?? 0;
      } else if (arg.startsWith('--token=')) {
        token = arg.substring('--token='.length);
      }
    }
    if (ipcPort <= 0 || token.isEmpty) return null;
    return OmniPlayerWindowArgs(
      slot: slot.clamp(1, 5),
      ipcPort: ipcPort,
      token: token,
    );
  }
}

/// Per-episode PGC metadata used to preserve episode ID and OP/ED skip windows
/// across multi-episode playback inside [PlayerPage] or standalone windows.
typedef OmniPgcEpisodeMeta = ({
  int epId,
  int opStart,
  int opEnd,
  int edStart,
  int edEnd,
});

/// Serializable video launch payload sent from Main Window to a Player Window.
class OmniPlayerWindowLaunchPayload {
  final OmniVideoItem item;
  final List<OmniVideoItem> playlist;
  final int? initialPgcEpId;
  final ({int opStart, int opEnd, int edStart, int edEnd})? pgcSkipWindow;
  final Map<String, OmniPgcEpisodeMeta> pgcEpisodeMeta;
  final int initialSeekSeconds;
  final String? localVideoPath;
  final String? localDanmakuPath;
  final int currentUserMid;

  const OmniPlayerWindowLaunchPayload({
    required this.item,
    this.playlist = const <OmniVideoItem>[],
    this.initialPgcEpId,
    this.pgcSkipWindow,
    this.pgcEpisodeMeta = const <String, OmniPgcEpisodeMeta>{},
    this.initialSeekSeconds = 0,
    this.localVideoPath,
    this.localDanmakuPath,
    this.currentUserMid = 0,
  });

  /// Unique key identifying the exact video/file target for focus deduplication.
  String get targetKey =>
      localVideoPath?.isNotEmpty == true ? 'local:$localVideoPath' : item.bvid;

  static Map<String, Object?> _encodeVideo(OmniVideoItem v) => <String, Object?>{
        'bvid': v.bvid,
        'aid': v.aid,
        'cid': v.cid,
        'title': v.title,
        'coverUrl': v.coverUrl,
        'authorName': v.authorName,
        'authorMid': v.authorMid,
        'durationSeconds': v.durationSeconds,
        'viewCount': v.viewCount,
        'danmakuCount': v.danmakuCount,
        'pubDateText': v.pubDateText,
        'tagText': v.tagText,
      };

  static OmniVideoItem _decodeVideo(Map<String, dynamic> json) => OmniVideoItem(
        bvid: (json['bvid'] ?? '').toString(),
        aid: (json['aid'] as num?)?.toInt() ?? 0,
        cid: (json['cid'] as num?)?.toInt() ?? 0,
        title: (json['title'] ?? '').toString(),
        coverUrl: (json['coverUrl'] ?? '').toString(),
        authorName: (json['authorName'] ?? '').toString(),
        authorMid: (json['authorMid'] as num?)?.toInt() ?? 0,
        durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
        viewCount: (json['viewCount'] as num?)?.toInt() ?? 0,
        danmakuCount: (json['danmakuCount'] as num?)?.toInt() ?? 0,
        pubDateText: (json['pubDateText'] ?? '').toString(),
        tagText: (json['tagText'] ?? '').toString(),
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'item': _encodeVideo(item),
        'playlist': playlist.map(_encodeVideo).toList(growable: false),
        if (initialPgcEpId != null) 'initialPgcEpId': initialPgcEpId,
        if (pgcSkipWindow != null)
          'pgcSkipWindow': <String, int>{
            'opStart': pgcSkipWindow!.opStart,
            'opEnd': pgcSkipWindow!.opEnd,
            'edStart': pgcSkipWindow!.edStart,
            'edEnd': pgcSkipWindow!.edEnd,
          },
        if (pgcEpisodeMeta.isNotEmpty)
          'pgcEpisodeMeta': <String, Object?>{
            for (final entry in pgcEpisodeMeta.entries)
              entry.key: <String, int>{
                'epId': entry.value.epId,
                'opStart': entry.value.opStart,
                'opEnd': entry.value.opEnd,
                'edStart': entry.value.edStart,
                'edEnd': entry.value.edEnd,
              },
          },
        if (initialSeekSeconds > 0) 'initialSeekSeconds': initialSeekSeconds,
        if (localVideoPath != null) 'localVideoPath': localVideoPath,
        if (localDanmakuPath != null) 'localDanmakuPath': localDanmakuPath,
        if (currentUserMid > 0) 'currentUserMid': currentUserMid,
      };

  factory OmniPlayerWindowLaunchPayload.fromJson(Map<String, dynamic> json) {
    final itemJson = json['item'] as Map<String, dynamic>? ?? const {};
    final rawList = json['playlist'] as List<dynamic>? ?? const [];
    final skipRaw = json['pgcSkipWindow'] as Map<String, dynamic>?;
    final rawMeta = json['pgcEpisodeMeta'] as Map<String, dynamic>?;
    final parsedMeta = <String, OmniPgcEpisodeMeta>{};
    if (rawMeta != null) {
      for (final entry in rawMeta.entries) {
        final v = entry.value;
        if (v is Map<String, dynamic>) {
          parsedMeta[entry.key] = (
            epId: (v['epId'] as num?)?.toInt() ?? 0,
            opStart: (v['opStart'] as num?)?.toInt() ?? 0,
            opEnd: (v['opEnd'] as num?)?.toInt() ?? 0,
            edStart: (v['edStart'] as num?)?.toInt() ?? 0,
            edEnd: (v['edEnd'] as num?)?.toInt() ?? 0,
          );
        }
      }
    }
    return OmniPlayerWindowLaunchPayload(
      item: _decodeVideo(itemJson),
      playlist: rawList
          .whereType<Map<String, dynamic>>()
          .map(_decodeVideo)
          .toList(growable: false),
      initialPgcEpId: (json['initialPgcEpId'] as num?)?.toInt(),
      pgcSkipWindow: skipRaw == null
          ? null
          : (
              opStart: (skipRaw['opStart'] as num?)?.toInt() ?? 0,
              opEnd: (skipRaw['opEnd'] as num?)?.toInt() ?? 0,
              edStart: (skipRaw['edStart'] as num?)?.toInt() ?? 0,
              edEnd: (skipRaw['edEnd'] as num?)?.toInt() ?? 0,
            ),
      pgcEpisodeMeta: parsedMeta,
      initialSeekSeconds: (json['initialSeekSeconds'] as num?)?.toInt() ?? 0,
      localVideoPath: json['localVideoPath']?.toString(),
      localDanmakuPath: json['localDanmakuPath']?.toString(),
      currentUserMid: (json['currentUserMid'] as num?)?.toInt() ?? 0,
    );
  }
}

/// NDJSON IPC message exchanged between Main Window and standalone Player Windows.
class PlayerWindowIpcMessage {
  final String type;
  final Map<String, dynamic> data;

  const PlayerWindowIpcMessage({
    required this.type,
    this.data = const <String, dynamic>{},
  });

  String encodeLine() => '${jsonEncode(<String, Object?>{'type': type, 'data': data})}\n';

  static PlayerWindowIpcMessage? tryDecodeLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, dynamic>) return null;
      final type = (decoded['type'] ?? '').toString();
      if (type.isEmpty) return null;
      final rawData = decoded['data'];
      return PlayerWindowIpcMessage(
        type: type,
        data: rawData is Map<String, dynamic> ? rawData : const <String, dynamic>{},
      );
    } catch (_) {
      return null;
    }
  }
}

/// Loopback TCP NDJSON client running inside a standalone `--player-window` process.
class PlayerWindowIpcClient {
  final int port;
  final int slot;
  final String token;

  Socket? _socket;
  StreamSubscription<String>? _lineSub;
  final StreamController<PlayerWindowIpcMessage> _incomingCtrl =
      StreamController<PlayerWindowIpcMessage>.broadcast();
  final List<PlayerWindowIpcMessage> _bufferedIncoming =
      <PlayerWindowIpcMessage>[];
  Future<void>? _connectFuture;
  bool _disposed = false;

  PlayerWindowIpcClient({
    required this.port,
    required this.slot,
    required this.token,
  });

  Stream<PlayerWindowIpcMessage> get incoming => _incomingCtrl.stream;

  List<PlayerWindowIpcMessage> drainBufferedIncoming() {
    if (_bufferedIncoming.isEmpty) return const <PlayerWindowIpcMessage>[];
    final copy = List<PlayerWindowIpcMessage>.from(_bufferedIncoming);
    _bufferedIncoming.clear();
    return copy;
  }

  Future<void> connect() {
    return _connectFuture ??= _doConnect();
  }

  Future<void> _doConnect() async {
    if (_disposed || _socket != null) return;
    final socket = await Socket.connect(
      InternetAddress.loopbackIPv4,
      port,
      timeout: const Duration(seconds: 5),
    );
    if (_disposed) {
      await socket.close();
      return;
    }
    _socket = socket;
    _lineSub = utf8.decoder
        .bind(socket)
        .transform(const LineSplitter())
        .listen(
      (line) {
        final msg = PlayerWindowIpcMessage.tryDecodeLine(line);
        if (msg != null && !_incomingCtrl.isClosed) {
          if (_incomingCtrl.hasListener) {
            _incomingCtrl.add(msg);
          } else {
            _bufferedIncoming.add(msg);
          }
        }
      },
      onError: (_) {},
      onDone: () {
        if (!_incomingCtrl.isClosed) {
          const closeMsg = PlayerWindowIpcMessage(type: 'close');
          if (_incomingCtrl.hasListener) {
            _incomingCtrl.add(closeMsg);
          } else {
            _bufferedIncoming.add(closeMsg);
          }
        }
      },
      cancelOnError: false,
    );

    _send(
      PlayerWindowIpcMessage(
        type: 'hello',
        data: <String, dynamic>{'slot': slot, 'token': token},
      ),
    );
  }

  void _send(PlayerWindowIpcMessage msg) {
    final s = _socket;
    if (s == null || _disposed) return;
    try {
      s.write(msg.encodeLine());
    } catch (_) {}
  }

  void sendProgress(String bvid, int cid, int positionSeconds) {
    _send(
      PlayerWindowIpcMessage(
        type: 'progress',
        data: <String, dynamic>{
          'bvid': bvid,
          'cid': cid,
          'positionSeconds': positionSeconds,
        },
      ),
    );
  }

  void sendClosed() {
    _send(
      PlayerWindowIpcMessage(
        type: 'closed',
        data: <String, dynamic>{'slot': slot},
      ),
    );
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _lineSub?.cancel();
    _lineSub = null;
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
    await _incomingCtrl.close();
  }
}
