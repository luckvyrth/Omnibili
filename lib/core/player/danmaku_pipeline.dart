import '../plugin_api/danmaku_filter.dart';

/// Manages filtered danmaku entries and O(log N) time-window dispatch.
class DanmakuPipeline {
  List<DanmakuItem> _items = const <DanmakuItem>[];

  List<DanmakuItem> get items => _items;

  /// Applies all [filters] sequentially (with per-filter error isolation) and
  /// stores the resulting items sorted ascending by [DanmakuItem.timeSeconds].
  void load(
    List<DanmakuItem> rawItems, {
    List<DanmakuFilter> filters = const <DanmakuFilter>[],
  }) {
    var current = List<DanmakuItem>.from(rawItems);
    for (final filter in filters) {
      try {
        current = List<DanmakuItem>.from(filter.apply(current));
      } catch (_) {
        // Isolate buggy module filters so core danmaku rendering continues.
      }
    }
    current.sort((a, b) => a.timeSeconds.compareTo(b.timeSeconds));
    _items = List<DanmakuItem>.unmodifiable(current);
  }

  /// Processes [rawItems] asynchronously through all [filters] (allowing
  /// filters such as [DanmakuDenoiseFilter] to run inside a background
  /// `Isolate`) and returns an unmodifiable, timestamp-sorted list.
  static Future<List<DanmakuItem>> processAsync(
    List<DanmakuItem> rawItems, {
    List<DanmakuFilter> filters = const <DanmakuFilter>[],
  }) async {
    var current = List<DanmakuItem>.from(rawItems);
    for (final filter in filters) {
      try {
        current = List<DanmakuItem>.from(await filter.applyAsync(current));
      } catch (_) {
        // Isolate buggy module filters so core danmaku rendering continues.
      }
    }
    current.sort((a, b) => a.timeSeconds.compareTo(b.timeSeconds));
    return List<DanmakuItem>.unmodifiable(current);
  }

  /// Stores a pre-processed, sorted list of danmaku items produced by
  /// [processAsync].
  void loadProcessed(List<DanmakuItem> processed) {
    _items = List<DanmakuItem>.unmodifiable(processed);
  }

  /// Convenience helper that runs [processAsync] and commits the result.
  Future<void> loadAsync(
    List<DanmakuItem> rawItems, {
    List<DanmakuFilter> filters = const <DanmakuFilter>[],
  }) async {
    final processed = await processAsync(rawItems, filters: filters);
    loadProcessed(processed);
  }

  /// Clears loaded danmaku items.
  void clear() {
    _items = const <DanmakuItem>[];
  }

  /// Returns items whose timestamp falls in `(startSeconds, endSeconds]`.
  List<DanmakuItem> itemsInRange(double startSeconds, double endSeconds) {
    if (_items.isEmpty || endSeconds < startSeconds) {
      return const <DanmakuItem>[];
    }

    var low = 0;
    var high = _items.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_items[mid].timeSeconds <= startSeconds) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }

    final result = <DanmakuItem>[];
    for (var i = low; i < _items.length; i++) {
      final item = _items[i];
      if (item.timeSeconds > endSeconds) break;
      result.add(item);
    }
    return result;
  }
}

/// Collapses repeated/spam danmaku with identical normalized text occurring
/// within [windowSeconds] into a single representative item with `repeatCount`.
class DanmakuDuplicateMergerFilter extends DanmakuFilter {
  final double windowSeconds;

  DanmakuDuplicateMergerFilter({this.windowSeconds = 6.0});

  @override
  String get id => 'builtin.danmaku_duplicate_merger';

  static final RegExp _wsExp = RegExp(r'\s+');

  static String _normalize(String text) =>
      text.trim().toLowerCase().replaceAll(_wsExp, ' ');

  @override
  List<DanmakuItem> apply(List<DanmakuItem> items) {
    if (items.length <= 1) return items;
    final sorted = List<DanmakuItem>.from(items)
      ..sort((a, b) => a.timeSeconds.compareTo(b.timeSeconds));

    final result = <DanmakuItem>[];
    final activeGroups = <String, int>{};

    for (final item in sorted) {
      final key = _normalize(item.text);
      if (key.isEmpty) {
        result.add(item);
        continue;
      }
      final existingIdx = activeGroups[key];
      if (existingIdx != null) {
        final anchor = result[existingIdx];
        if ((item.timeSeconds - anchor.timeSeconds) <= windowSeconds) {
          result[existingIdx] = anchor.copyWith(
            repeatCount: anchor.repeatCount + item.repeatCount,
          );
          continue;
        }
      }
      activeGroups[key] = result.length;
      result.add(item);
    }
    return result;
  }
}
