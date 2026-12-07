import 'dart:convert';
import 'dart:ui';

import '../storage/key_value_storage.dart';

/// Persisted desktop window geometry and maximized state.
class OmniWindowBounds {
  final double? x;
  final double? y;
  final double width;
  final double height;
  final bool maximized;

  const OmniWindowBounds({
    this.x,
    this.y,
    this.width = 1280,
    this.height = 820,
    this.maximized = false,
  });

  static const OmniWindowBounds defaults = OmniWindowBounds();

  OmniWindowBounds clamped() {
    final w = width.isFinite ? width.clamp(960.0, 3840.0) : 1280.0;
    final h = height.isFinite ? height.clamp(640.0, 2160.0) : 820.0;
    final safeX = x != null && x!.isFinite && x! >= -3840 && x! <= 7680
        ? x
        : null;
    final safeY = y != null && y!.isFinite && y! >= -2160 && y! <= 4320
        ? y
        : null;
    return OmniWindowBounds(
      x: safeX,
      y: safeY,
      width: w,
      height: h,
      maximized: maximized,
    );
  }

  Rect? get rectOrNull {
    if (x == null || y == null) return null;
    return Rect.fromLTWH(x!, y!, width, height);
  }

  Size get size => Size(width, height);

  Map<String, Object?> toJson() => <String, Object?>{
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'maximized': maximized,
      };

  factory OmniWindowBounds.fromJson(Map<String, dynamic> json) {
    return OmniWindowBounds(
      x: (json['x'] as num?)?.toDouble(),
      y: (json['y'] as num?)?.toDouble(),
      width: (json['width'] as num?)?.toDouble() ?? 1280,
      height: (json['height'] as num?)?.toDouble() ?? 820,
      maximized: json['maximized'] == true,
    ).clamped();
  }
}

/// Loads and persists desktop window bounds using [KeyValueStorage].
class WindowBoundsStore {
  static const String storageKey = 'desktop_window_bounds_v1';
  final KeyValueStorage storage;
  final String key;

  const WindowBoundsStore(
    this.storage, {
    this.key = storageKey,
  });

  /// Default cascaded window bounds for standalone player window slots (1..5).
  static OmniWindowBounds cascadedDefaults(int slot) {
    final offset = (slot - 1).clamp(0, 4) * 32.0;
    return OmniWindowBounds(
      x: 140.0 + offset,
      y: 76.0 + offset,
      width: 1280,
      height: 760,
    );
  }

  Future<OmniWindowBounds> load({OmniWindowBounds? fallback}) async {
    final raw = await storage.readString(key);
    if (raw == null || raw.isEmpty) {
      return fallback ?? OmniWindowBounds.defaults;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return OmniWindowBounds.fromJson(decoded);
      }
    } catch (_) {}
    return fallback ?? OmniWindowBounds.defaults;
  }

  Future<void> save(OmniWindowBounds bounds) async {
    await storage.writeString(key, jsonEncode(bounds.clamped().toJson()));
  }
}
