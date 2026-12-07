import 'dart:async';

typedef HeartbeatReporter = Future<void> Function({
  required String bvid,
  required int cid,
  required int playedTimeSeconds,
});

/// Throttles Bilibili web playback heartbeat reports during playback and
/// flushes the latest position on pause, episode switch, or player disposal.
class PlaybackHeartbeatTracker {
  final HeartbeatReporter reporter;
  final Duration interval;
  final DateTime Function() _now;

  String _bvid = '';
  int _cid = 0;
  int _latestSeconds = 0;

  int _lastReportedCid = 0;
  int _lastReportedSeconds = -1;
  DateTime? _lastReportedAt;

  PlaybackHeartbeatTracker({
    required this.reporter,
    this.interval = const Duration(seconds: 15),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Flushes any pending progress for the previous video (when switching) and
  /// resets tracking to `(bvid, cid)`.
  Future<void> switchVideo({
    required String bvid,
    required int cid,
  }) async {
    if (_bvid.isNotEmpty && _cid > 0 && (_bvid != bvid || _cid != cid)) {
      await flush();
    }
    _bvid = bvid;
    _cid = cid;
    _latestSeconds = 0;
    _lastReportedAt = null;
  }

  /// Records the current playback [position] and triggers a throttled report
  /// every [interval] while [isPlaying] is true.
  void onPosition({
    required String bvid,
    required int cid,
    required Duration position,
    required bool isPlaying,
  }) {
    if (bvid.isEmpty || cid <= 0) return;
    _bvid = bvid;
    _cid = cid;
    final secs = position.inSeconds < 0 ? 0 : position.inSeconds;
    _latestSeconds = secs;

    if (!isPlaying) return;
    final now = _now();
    final elapsed = _lastReportedAt == null
        ? interval
        : now.difference(_lastReportedAt!);
    if (elapsed >= interval &&
        (_lastReportedCid != cid || _lastReportedSeconds != secs)) {
      _lastReportedCid = cid;
      _lastReportedSeconds = secs;
      _lastReportedAt = now;
      unawaited(_safeReport(bvid: bvid, cid: cid, playedTimeSeconds: secs));
    }
  }

  /// Immediately reports the latest playback position if it changed since the
  /// last report (or when [force] is true).
  Future<void> flush({bool force = false}) async {
    if (_bvid.isEmpty || _cid <= 0) return;
    if (!force &&
        _lastReportedCid == _cid &&
        _lastReportedSeconds == _latestSeconds) {
      return;
    }
    final bvid = _bvid;
    final cid = _cid;
    final secs = _latestSeconds < 0 ? 0 : _latestSeconds;
    _lastReportedCid = cid;
    _lastReportedSeconds = secs;
    _lastReportedAt = _now();
    await _safeReport(bvid: bvid, cid: cid, playedTimeSeconds: secs);
  }

  Future<void> _safeReport({
    required String bvid,
    required int cid,
    required int playedTimeSeconds,
  }) async {
    try {
      await reporter(
        bvid: bvid,
        cid: cid,
        playedTimeSeconds: playedTimeSeconds,
      );
    } catch (_) {
      // Heartbeat sync is best-effort and must never interrupt playback.
    }
  }
}
