import 'dart:collection';

import '../models/video_detail.dart';

class _VideoShotCacheEntry {
  final OmniVideoShotData? data;

  const _VideoShotCacheEntry(this.data);
}

/// Bounded LRU cache + in-flight request coalescer for video card hover sprite sheets.
class OmniVideoShotCache {
  final int maxEntries;
  final LinkedHashMap<String, _VideoShotCacheEntry> _cache =
      LinkedHashMap<String, _VideoShotCacheEntry>();
  final Map<String, Future<OmniVideoShotData?>> _inFlight =
      <String, Future<OmniVideoShotData?>>{};

  OmniVideoShotCache({this.maxEntries = 64}) : assert(maxEntries > 0);

  int get length => _cache.length;

  bool containsKey(String bvid) => _cache.containsKey(bvid.trim());

  /// Looks up [bvid] in memory without triggering network I/O and promotes it to MRU.
  OmniVideoShotData? peek(String bvid) {
    final key = bvid.trim();
    if (key.isEmpty) return null;
    final entry = _cache.remove(key);
    if (entry == null) return null;
    _cache[key] = entry;
    return entry.data;
  }

  /// Resolves [bvid] from cache, shares any in-flight request, or invokes [fetcher].
  Future<OmniVideoShotData?> fetchOrGet({
    required String bvid,
    required int cid,
    required Future<OmniVideoShotData?> Function(String bvid, int cid) fetcher,
  }) async {
    final key = bvid.trim();
    if (key.isEmpty) return null;

    if (_cache.containsKey(key)) {
      return peek(key);
    }

    final pending = _inFlight[key];
    if (pending != null) {
      return pending;
    }

    final future = () async {
      try {
        final data = await fetcher(key, cid);
        _put(key, data);
        return data;
      } catch (_) {
        _put(key, null);
        return null;
      } finally {
        _inFlight.remove(key);
      }
    }();
    _inFlight[key] = future;
    return future;
  }

  void _put(String key, OmniVideoShotData? data) {
    _cache.remove(key);
    if (_cache.length >= maxEntries && _cache.isNotEmpty) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = _VideoShotCacheEntry(data);
  }

  void clear() {
    _cache.clear();
    _inFlight.clear();
  }
}
