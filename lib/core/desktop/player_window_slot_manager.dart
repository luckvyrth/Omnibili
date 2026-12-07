import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'player_window_ipc.dart';
import 'window_focus_bridge.dart';

typedef PlayerWindowSpawner = Future<Process?> Function(List<String> args);

class _PlayerWindowSlot {
  final int slot;
  final String token;
  String targetKey;
  DateTime openedAt;
  OmniPlayerWindowLaunchPayload pendingPayload;
  Process? process;
  Socket? socket;
  StreamSubscription<String>? lineSub;
  final List<PlayerWindowIpcMessage> queuedMessages =
      <PlayerWindowIpcMessage>[];

  _PlayerWindowSlot({
    required this.slot,
    required this.token,
    required this.targetKey,
    required this.openedAt,
    required this.pendingPayload,
  });

  void send(PlayerWindowIpcMessage msg) {
    final s = socket;
    if (s == null) {
      queuedMessages.add(msg);
      return;
    }
    try {
      s.write(msg.encodeLine());
    } catch (_) {}
  }
}

/// Manages `1..5` standalone player window subprocesses from the main Omnibili
/// window via a local loopback NDJSON IPC server.
class PlayerWindowSlotManager {
  final int Function() getWindowLimit;
  final bool Function() getPauseOtherWindows;
  final void Function(String bvid, int cid, int positionSeconds)? onProgress;
  final PlayerWindowSpawner _spawner;

  final Map<int, _PlayerWindowSlot> _slots = <int, _PlayerWindowSlot>{};
  final Random _random = Random.secure();
  ServerSocket? _server;
  bool _disposed = false;

  final bool bindIpcServer;

  PlayerWindowSlotManager({
    required this.getWindowLimit,
    required this.getPauseOtherWindows,
    this.onProgress,
    PlayerWindowSpawner? spawner,
    this.bindIpcServer = true,
  }) : _spawner = spawner ?? _defaultSpawner;

  static Future<Process?> _defaultSpawner(List<String> args) async {
    return Process.start(
      Platform.resolvedExecutable,
      args,
      mode: ProcessStartMode.normal,
    );
  }

  int get ipcPort => _server?.port ?? 0;

  int get activeSlotCount => _slots.length;

  List<int> get activeSlots => _slots.keys.toList()..sort();

  String _generateToken() {
    const chars = 'abcdef0123456789';
    return List<String>.generate(
      32,
      (_) => chars[_random.nextInt(chars.length)],
    ).join();
  }

  Future<void> start() async {
    if (!bindIpcServer || _server != null || _disposed) return;
    _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(_handleIncomingSocket, onError: (_) {});
  }

  void _handleIncomingSocket(Socket socket) {
    if (_disposed) {
      socket.destroy();
      return;
    }
    StreamSubscription<String>? sub;
    _PlayerWindowSlot? boundSlot;

    sub = utf8.decoder
        .bind(socket)
        .transform(const LineSplitter())
        .listen(
      (line) {
        final msg = PlayerWindowIpcMessage.tryDecodeLine(line);
        if (msg == null) return;
        if (msg.type == 'hello') {
          final slotNum = (msg.data['slot'] as num?)?.toInt() ?? 0;
          final token = (msg.data['token'] ?? '').toString();
          final candidate = _slots[slotNum];
          if (candidate == null || candidate.token != token) {
            socket.destroy();
            return;
          }
          boundSlot = candidate;
          candidate.socket = socket;
          candidate.lineSub = sub;
          candidate.send(
            PlayerWindowIpcMessage(
              type: 'open',
              data: candidate.pendingPayload.toJson(),
            ),
          );
          if (candidate.queuedMessages.isNotEmpty) {
            final pending =
                List<PlayerWindowIpcMessage>.from(candidate.queuedMessages);
            candidate.queuedMessages.clear();
            for (final q in pending) {
              candidate.send(q);
            }
          }
        } else if (msg.type == 'progress' && boundSlot != null) {
          final bvid = (msg.data['bvid'] ?? '').toString();
          final cid = (msg.data['cid'] as num?)?.toInt() ?? 0;
          final pos = (msg.data['positionSeconds'] as num?)?.toInt() ?? 0;
          if (bvid.isNotEmpty && pos > 0) {
            onProgress?.call(bvid, cid, pos);
          }
        } else if (msg.type == 'closed' && boundSlot != null) {
          _releaseSlot(boundSlot!.slot);
        }
      },
      onError: (_) {
        if (boundSlot != null) _releaseSlot(boundSlot!.slot);
      },
      onDone: () {
        if (boundSlot != null) _releaseSlot(boundSlot!.slot);
      },
      cancelOnError: false,
    );
  }

  void _releaseSlot(int slotNum) {
    final removed = _slots.remove(slotNum);
    if (removed == null) return;
    unawaited(removed.lineSub?.cancel());
    try {
      removed.socket?.destroy();
    } catch (_) {}
  }

  /// Opens [payload] in a standalone player window according to the configured
  /// `playerWindowLimit` (0..5) and `pauseOtherWindowsOnOpen` rules.
  ///
  /// Returns `true` if handled externally; `false` if disabled (`limit == 0`)
  /// or subprocess spawning failed so caller can fall back to in-window playback.
  Future<bool> openVideo(OmniPlayerWindowLaunchPayload payload) async {
    if (_disposed) return false;
    final limit = getWindowLimit().clamp(0, 5);
    if (limit <= 0) return false;

    if (bindIpcServer && _server == null) {
      await start();
    }

    final targetKey = payload.targetKey;

    // 1. If already open in an active slot, focus it.
    for (final slot in _slots.values) {
      if (slot.targetKey == targetKey) {
        unawaited(OmniWindowFocusBridge.allowSetForeground(pid: slot.process?.pid));
        slot.send(const PlayerWindowIpcMessage(type: 'focus'));
        _maybePauseOthers(exceptSlot: slot.slot);
        return true;
      }
    }

    // 2. If active slots < limit, allocate the smallest free slot 1..limit.
    if (_slots.length < limit) {
      var freeSlot = 1;
      for (var i = 1; i <= limit; i++) {
        if (!_slots.containsKey(i)) {
          freeSlot = i;
          break;
        }
      }
      final token = _generateToken();
      final entry = _PlayerWindowSlot(
        slot: freeSlot,
        token: token,
        targetKey: targetKey,
        openedAt: DateTime.now(),
        pendingPayload: payload,
      );
      _slots[freeSlot] = entry;
      _maybePauseOthers(exceptSlot: freeSlot);

      try {
        final proc = await _spawner(<String>[
          '--player-window',
          '--slot=$freeSlot',
          '--ipc-port=$ipcPort',
          '--token=$token',
        ]);
        if (proc == null) {
          // Allow test fake spawners that return null to keep logical slot alive
          // only when explicitly running without real OS processes, or verify:
          return true;
        }
        entry.process = proc;
        unawaited(proc.stdout.drain<void>().catchError((Object _) {}));
        unawaited(proc.stderr.drain<void>().catchError((Object _) {}));
        unawaited(OmniWindowFocusBridge.allowSetForeground(pid: proc.pid));
        unawaited(
          proc.exitCode.then((_) {
            if (_slots[freeSlot] == entry) {
              _releaseSlot(freeSlot);
            }
          }),
        );
        return true;
      } catch (_) {
        _slots.remove(freeSlot);
        return false;
      }
    }

    // 3. Capacity full -> FIFO reuse the oldest opened slot.
    final oldest = _slots.values.reduce(
      (a, b) => a.openedAt.isBefore(b.openedAt) ? a : b,
    );
    oldest.targetKey = targetKey;
    oldest.openedAt = DateTime.now();
    oldest.pendingPayload = payload;
    unawaited(OmniWindowFocusBridge.allowSetForeground(pid: oldest.process?.pid));
    oldest.send(
      PlayerWindowIpcMessage(type: 'open', data: payload.toJson()),
    );
    _maybePauseOthers(exceptSlot: oldest.slot);
    return true;
  }

  void _maybePauseOthers({required int exceptSlot}) {
    if (!getPauseOtherWindows()) return;
    for (final slot in _slots.values) {
      if (slot.slot != exceptSlot) {
        slot.send(const PlayerWindowIpcMessage(type: 'pause'));
      }
    }
  }

  void broadcastTheme({
    required String themeModeName,
    required int accentColorValue,
    required String fontFamilyId,
    required double fontScale,
  }) {
    final msg = PlayerWindowIpcMessage(
      type: 'theme',
      data: <String, dynamic>{
        'themeMode': themeModeName,
        'accentColorValue': accentColorValue,
        'fontFamilyId': fontFamilyId,
        'fontScale': fontScale,
      },
    );
    for (final slot in _slots.values) {
      slot.send(msg);
    }
  }

  Future<void> closeAll() async {
    _disposed = true;
    final entries = List<_PlayerWindowSlot>.from(_slots.values);
    var hasLiveHandles = false;
    for (final entry in entries) {
      if (entry.process != null || entry.socket != null) {
        hasLiveHandles = true;
      }
      entry.send(const PlayerWindowIpcMessage(type: 'close'));
    }
    if (hasLiveHandles) {
      await Future<void>.delayed(const Duration(milliseconds: 220));
    }
    for (final entry in entries) {
      await entry.lineSub?.cancel();
      try {
        entry.socket?.destroy();
      } catch (_) {}
      try {
        entry.process?.kill();
      } catch (_) {}
    }
    _slots.clear();
    await _server?.close();
    _server = null;
  }
}
