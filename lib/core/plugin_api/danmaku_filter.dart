/// Lightweight danmaku entry processed by the core danmaku pipeline.
class DanmakuItem {
  final String text;
  final double timeSeconds;
  final int color;
  final int mode;
  final String midHash;
  final int dmid;
  final int repeatCount;

  const DanmakuItem({
    required this.text,
    required this.timeSeconds,
    required this.color,
    required this.mode,
    required this.midHash,
    this.dmid = 0,
    this.repeatCount = 1,
  });

  String get displayText => repeatCount > 1 ? '$text ×$repeatCount' : text;

  DanmakuItem copyWith({
    String? text,
    double? timeSeconds,
    int? color,
    int? mode,
    String? midHash,
    int? dmid,
    int? repeatCount,
  }) {
    return DanmakuItem(
      text: text ?? this.text,
      timeSeconds: timeSeconds ?? this.timeSeconds,
      color: color ?? this.color,
      mode: mode ?? this.mode,
      midHash: midHash ?? this.midHash,
      dmid: dmid ?? this.dmid,
      repeatCount: repeatCount ?? this.repeatCount,
    );
  }
}

/// Filter contract for modules (such as AI danmaku denoise) to transform or
/// collapse danmaku streams before rendering.
abstract class DanmakuFilter {
  String get id;

  List<DanmakuItem> apply(List<DanmakuItem> items);

  /// Asynchronous variant that subclasses can override to offload heavy
  /// filtering (e.g. regex matching + deduplication) to a background `Isolate`.
  Future<List<DanmakuItem>> applyAsync(List<DanmakuItem> items) async =>
      apply(items);
}
