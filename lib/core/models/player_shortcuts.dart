import 'dart:convert';

import 'package:flutter/services.dart';

/// Categories grouping player shortcuts in Settings and the in-player dialog.
enum OmniShortcutCategory {
  playback('播放控制'),
  seekVolume('进度与音量'),
  display('弹幕与画面'),
  interact('互动与选集');

  final String label;

  const OmniShortcutCategory(this.label);
}

/// Immutable keyboard shortcut binding supporting Ctrl / Alt / Shift modifiers.
class OmniKeyBinding {
  final int keyId;
  final bool ctrl;
  final bool shift;
  final bool alt;

  const OmniKeyBinding(
    this.keyId, {
    this.ctrl = false,
    this.shift = false,
    this.alt = false,
  });

  factory OmniKeyBinding.fromLogical(
    LogicalKeyboardKey key, {
    bool ctrl = false,
    bool shift = false,
    bool alt = false,
  }) =>
      OmniKeyBinding(key.keyId, ctrl: ctrl, shift: shift, alt: alt);

  String formatLabel() {
    final parts = <String>[];
    if (ctrl) parts.add('Ctrl');
    if (alt) parts.add('Alt');
    if (shift) parts.add('Shift');
    parts.add(_formatKeyId(keyId));
    return parts.join('+');
  }

  static String _formatKeyId(int id) {
    if (id == LogicalKeyboardKey.space.keyId) return 'Space';
    if (id == LogicalKeyboardKey.arrowLeft.keyId) return '←';
    if (id == LogicalKeyboardKey.arrowRight.keyId) return '→';
    if (id == LogicalKeyboardKey.arrowUp.keyId) return '↑';
    if (id == LogicalKeyboardKey.arrowDown.keyId) return '↓';
    if (id == LogicalKeyboardKey.enter.keyId ||
        id == LogicalKeyboardKey.numpadEnter.keyId) {
      return 'Enter';
    }
    if (id == LogicalKeyboardKey.backspace.keyId) return 'Backspace';
    if (id == LogicalKeyboardKey.delete.keyId) return 'Delete';
    if (id == LogicalKeyboardKey.pageUp.keyId) return 'PgUp';
    if (id == LogicalKeyboardKey.pageDown.keyId) return 'PgDn';
    if (id == LogicalKeyboardKey.bracketLeft.keyId) return '[';
    if (id == LogicalKeyboardKey.bracketRight.keyId) return ']';
    if (id == LogicalKeyboardKey.backslash.keyId) return '\\';
    if (id == LogicalKeyboardKey.comma.keyId) return ',';
    if (id == LogicalKeyboardKey.period.keyId) return '.';
    if (id == LogicalKeyboardKey.slash.keyId) return '/';
    if (id == LogicalKeyboardKey.minus.keyId) return '-';
    if (id == LogicalKeyboardKey.equal.keyId) return '=';
    final logical = LogicalKeyboardKey.findKeyByKeyId(id);
    if (logical != null && logical.keyLabel.trim().isNotEmpty) {
      return logical.keyLabel.toUpperCase();
    }
    return '0x${id.toRadixString(16)}';
  }

  bool matches(
    KeyEvent event, {
    required bool ctrlPressed,
    required bool shiftPressed,
    required bool altPressed,
  }) {
    return event.logicalKey.keyId == keyId &&
        ctrl == ctrlPressed &&
        shift == shiftPressed &&
        alt == altPressed;
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'keyId': keyId,
        'ctrl': ctrl,
        'shift': shift,
        'alt': alt,
      };

  static OmniKeyBinding? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final keyId = (raw['keyId'] as num?)?.toInt();
    if (keyId == null || keyId <= 0) return null;
    return OmniKeyBinding(
      keyId,
      ctrl: raw['ctrl'] == true,
      shift: raw['shift'] == true,
      alt: raw['alt'] == true,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OmniKeyBinding &&
        other.keyId == keyId &&
        other.ctrl == ctrl &&
        other.shift == shift &&
        other.alt == alt;
  }

  @override
  int get hashCode => Object.hash(keyId, ctrl, shift, alt);
}

/// All customizable player keyboard actions.
enum OmniPlayerShortcutAction {
  playPause('play_pause', '播放 / 暂停', OmniShortcutCategory.playback, false),
  seekForward('seek_forward', '快进 5 秒', OmniShortcutCategory.seekVolume, true),
  seekBackward('seek_backward', '快退 5 秒', OmniShortcutCategory.seekVolume, true),
  volumeUp('volume_up', '音量 +5%', OmniShortcutCategory.seekVolume, true),
  volumeDown('volume_down', '音量 -5%', OmniShortcutCategory.seekVolume, true),
  toggleMute('toggle_mute', '静音 / 取消静音', OmniShortcutCategory.seekVolume, false),
  toggleFullscreen('toggle_fullscreen', '进入 / 退出全屏', OmniShortcutCategory.display, false),
  toggleDanmaku('toggle_danmaku', '开启 / 关闭弹幕', OmniShortcutCategory.display, false),
  speedUp('speed_up', '提高倍速', OmniShortcutCategory.playback, true),
  speedDown('speed_down', '降低倍速', OmniShortcutCategory.playback, true),
  speedReset('speed_reset', '恢复 1.0x 倍速', OmniShortcutCategory.playback, false),
  likeVideo('like_video', '点赞视频', OmniShortcutCategory.interact, false),
  coinVideo('coin_video', '投币支持', OmniShortcutCategory.interact, false),
  favoriteVideo('favorite_video', '收藏视频', OmniShortcutCategory.interact, false),
  screenshot('screenshot', '截取画面', OmniShortcutCategory.display, false),
  prevPart('prev_part', '上一集 / 上一P', OmniShortcutCategory.interact, false),
  nextPart('next_part', '下一集 / 下一P', OmniShortcutCategory.interact, false),
  undoSponsorSkip(
    'undo_sponsor_skip',
    '撤销空降跳过',
    OmniShortcutCategory.playback,
    false,
  );

  final String storageId;
  final String label;
  final OmniShortcutCategory category;
  final bool repeatable;

  const OmniPlayerShortcutAction(
    this.storageId,
    this.label,
    this.category,
    this.repeatable,
  );

  OmniKeyBinding get defaultBinding => switch (this) {
        OmniPlayerShortcutAction.playPause =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.space),
        OmniPlayerShortcutAction.seekForward =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.arrowRight),
        OmniPlayerShortcutAction.seekBackward =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.arrowLeft),
        OmniPlayerShortcutAction.volumeUp =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.arrowUp),
        OmniPlayerShortcutAction.volumeDown =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.arrowDown),
        OmniPlayerShortcutAction.toggleMute =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyM),
        OmniPlayerShortcutAction.toggleFullscreen =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyF),
        OmniPlayerShortcutAction.toggleDanmaku =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyD),
        OmniPlayerShortcutAction.speedUp =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.bracketRight),
        OmniPlayerShortcutAction.speedDown =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.bracketLeft),
        OmniPlayerShortcutAction.speedReset =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.backslash),
        OmniPlayerShortcutAction.likeVideo =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyQ),
        OmniPlayerShortcutAction.coinVideo =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyW),
        OmniPlayerShortcutAction.favoriteVideo =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyE),
        OmniPlayerShortcutAction.screenshot =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyS),
        OmniPlayerShortcutAction.prevPart =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyP),
        OmniPlayerShortcutAction.nextPart =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyN),
        OmniPlayerShortcutAction.undoSponsorSkip =>
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyU),
      };

  static OmniPlayerShortcutAction? fromStorageId(String id) {
    for (final a in values) {
      if (a.storageId == id) return a;
    }
    return null;
  }
}

/// Curated desktop player keymap presets.
enum OmniShortcutPreset {
  bilibili('bilibili', 'B站默认', '贴合 B 站网页版习惯（Space/方向键/F/D/M/Q/W/E）'),
  mpv('mpv', 'mpv 风格', 'mpv 经典键位（9/0 调音量、Backspace 重置倍速、V 弹幕、,/ . 切集）'),
  potplayer('potplayer', 'PotPlayer 风格', 'PotPlayer 习惯（X/C 调倍速、Z 重置倍速、Enter 全屏、PgUp/PgDn 切集）');

  final String id;
  final String label;
  final String description;

  const OmniShortcutPreset(this.id, this.label, this.description);

  static OmniShortcutPreset? fromId(String? id) {
    if (id == null) return null;
    for (final p in values) {
      if (p.id == id) return p;
    }
    return null;
  }

  OmniPlayerShortcuts toShortcuts() {
    switch (this) {
      case OmniShortcutPreset.bilibili:
        return const OmniPlayerShortcuts();
      case OmniShortcutPreset.mpv:
        return OmniPlayerShortcuts(
          presetId: id,
          overrides: Map<OmniPlayerShortcutAction, OmniKeyBinding?>.unmodifiable({
            OmniPlayerShortcutAction.volumeDown:
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.digit9),
            OmniPlayerShortcutAction.volumeUp:
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.digit0),
            OmniPlayerShortcutAction.speedReset:
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.backspace),
            OmniPlayerShortcutAction.toggleDanmaku:
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyV),
            OmniPlayerShortcutAction.prevPart:
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.comma),
            OmniPlayerShortcutAction.nextPart:
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.period),
          }),
        );
      case OmniShortcutPreset.potplayer:
        return OmniPlayerShortcuts(
          presetId: id,
          overrides: Map<OmniPlayerShortcutAction, OmniKeyBinding?>.unmodifiable({
            OmniPlayerShortcutAction.speedDown:
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyX),
            OmniPlayerShortcutAction.speedUp:
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyC),
            OmniPlayerShortcutAction.speedReset:
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyZ),
            OmniPlayerShortcutAction.toggleFullscreen:
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.enter),
            OmniPlayerShortcutAction.prevPart:
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.pageUp),
            OmniPlayerShortcutAction.nextPart:
                OmniKeyBinding.fromLogical(LogicalKeyboardKey.pageDown),
          }),
        );
    }
  }
}

final Set<int> _modifierOnlyKeyIds = <int>{
  LogicalKeyboardKey.shiftLeft.keyId,
  LogicalKeyboardKey.shiftRight.keyId,
  LogicalKeyboardKey.controlLeft.keyId,
  LogicalKeyboardKey.controlRight.keyId,
  LogicalKeyboardKey.altLeft.keyId,
  LogicalKeyboardKey.altRight.keyId,
  LogicalKeyboardKey.metaLeft.keyId,
  LogicalKeyboardKey.metaRight.keyId,
  LogicalKeyboardKey.capsLock.keyId,
  LogicalKeyboardKey.numLock.keyId,
  LogicalKeyboardKey.scrollLock.keyId,
  LogicalKeyboardKey.fn.keyId,
};

final Set<int> _reservedSystemKeyIds = <int>{
  LogicalKeyboardKey.escape.keyId,
  LogicalKeyboardKey.tab.keyId,
  LogicalKeyboardKey.goBack.keyId,
  LogicalKeyboardKey.power.keyId,
  LogicalKeyboardKey.contextMenu.keyId,
};

final Set<int> _textEditingKeyIds = <int>{
  LogicalKeyboardKey.keyA.keyId,
  LogicalKeyboardKey.keyC.keyId,
  LogicalKeyboardKey.keyV.keyId,
  LogicalKeyboardKey.keyX.keyId,
  LogicalKeyboardKey.keyZ.keyId,
  LogicalKeyboardKey.keyY.keyId,
};

/// Returns `null` if [binding] is valid, or a localized error message if not.
String? validateShortcutBinding(OmniKeyBinding binding) {
  if (_modifierOnlyKeyIds.contains(binding.keyId)) {
    return '请按下具体按键，不能仅按修饰键';
  }
  if (_reservedSystemKeyIds.contains(binding.keyId)) {
    return '该按键为系统保留键，无法绑定';
  }
  if (binding.ctrl &&
      !binding.alt &&
      !binding.shift &&
      _textEditingKeyIds.contains(binding.keyId)) {
    return '该组合键为系统文本编辑快捷键，无法占用';
  }
  return null;
}

/// Persistent player keyboard shortcut map with collision-free swap semantics.
class OmniPlayerShortcuts {
  /// Suspends player shortcut dispatch while a key-capture dialog is open.
  static bool isCapturingShortcut = false;

  static const String exportPrefix = 'omnibili-shortcuts:v1:';

  final Map<OmniPlayerShortcutAction, OmniKeyBinding?> overrides;
  final String presetId;

  const OmniPlayerShortcuts({
    this.overrides = const <OmniPlayerShortcutAction, OmniKeyBinding?>{},
    this.presetId = 'bilibili',
  });

  OmniKeyBinding? bindingFor(OmniPlayerShortcutAction action) {
    if (overrides.containsKey(action)) {
      return overrides[action];
    }
    return action.defaultBinding;
  }

  bool isCustomized(OmniPlayerShortcutAction action) =>
      overrides.containsKey(action);

  bool get isDefault => overrides.isEmpty && presetId == 'bilibili';

  OmniPlayerShortcutAction? findConflict(
    OmniPlayerShortcutAction target,
    OmniKeyBinding candidate,
  ) {
    for (final a in OmniPlayerShortcutAction.values) {
      if (a == target) continue;
      if (bindingFor(a) == candidate) return a;
    }
    return null;
  }

  /// Assigns [candidate] to [action] and atomically swaps with any conflicting
  /// action so every non-disabled action keeps a unique binding (bijection).
  OmniPlayerShortcuts withBinding(
    OmniPlayerShortcutAction action,
    OmniKeyBinding candidate,
  ) {
    final previous = bindingFor(action);
    final next = Map<OmniPlayerShortcutAction, OmniKeyBinding?>.from(overrides);
    final conflict = findConflict(action, candidate);
    if (conflict != null) {
      if (previous == conflict.defaultBinding) {
        next.remove(conflict);
      } else {
        next[conflict] = previous;
      }
    }
    if (candidate == action.defaultBinding) {
      next.remove(action);
    } else {
      next[action] = candidate;
    }
    return OmniPlayerShortcuts(
      overrides: Map<OmniPlayerShortcutAction, OmniKeyBinding?>.unmodifiable(next),
      presetId: next.isEmpty ? 'bilibili' : 'custom',
    );
  }

  OmniPlayerShortcuts withDisabled(OmniPlayerShortcutAction action) {
    final next = Map<OmniPlayerShortcutAction, OmniKeyBinding?>.from(overrides);
    next[action] = null;
    return OmniPlayerShortcuts(
      overrides: Map<OmniPlayerShortcutAction, OmniKeyBinding?>.unmodifiable(next),
      presetId: 'custom',
    );
  }

  OmniPlayerShortcuts resetAction(OmniPlayerShortcutAction action) {
    if (!overrides.containsKey(action)) return this;
    final swapped = withBinding(action, action.defaultBinding);
    if (swapped.overrides.isEmpty) {
      return const OmniPlayerShortcuts();
    }
    return swapped;
  }

  OmniPlayerShortcutAction? matchEvent(
    KeyEvent event, {
    required bool ctrlPressed,
    required bool shiftPressed,
    required bool altPressed,
  }) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return null;
    final isRepeat = event is KeyRepeatEvent;
    for (final action in OmniPlayerShortcutAction.values) {
      if (isRepeat && !action.repeatable) continue;
      final b = bindingFor(action);
      if (b != null &&
          b.matches(
            event,
            ctrlPressed: ctrlPressed,
            shiftPressed: shiftPressed,
            altPressed: altPressed,
          )) {
        return action;
      }
    }
    return null;
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'presetId': presetId,
        'overrides': <String, Object?>{
          for (final entry in overrides.entries)
            entry.key.storageId: entry.value?.toJson(),
        },
      };

  factory OmniPlayerShortcuts.fromJson(Map<String, dynamic> json) {
    final rawPreset = json['presetId']?.toString().trim();
    final presetId =
        (rawPreset != null && rawPreset.isNotEmpty) ? rawPreset : 'bilibili';
    final rawOverrides = json['overrides'];
    var result = OmniPlayerShortcuts(presetId: presetId);
    if (rawOverrides is Map) {
      final map = <OmniPlayerShortcutAction, OmniKeyBinding?>{};
      for (final entry in rawOverrides.entries) {
        final action =
            OmniPlayerShortcutAction.fromStorageId(entry.key.toString());
        if (action == null) continue;
        if (entry.value == null) {
          map[action] = null;
          continue;
        }
        final binding = OmniKeyBinding.fromJson(entry.value);
        if (binding == null || validateShortcutBinding(binding) != null) {
          continue;
        }
        if (binding != action.defaultBinding) {
          map[action] = binding;
        }
      }
      // Deduplicate any corrupted duplicate bindings while preserving order.
      final seen = <OmniKeyBinding>{};
      final deduped = <OmniPlayerShortcutAction, OmniKeyBinding?>{};
      for (final action in OmniPlayerShortcutAction.values) {
        final effective =
            map.containsKey(action) ? map[action] : action.defaultBinding;
        if (effective == null) {
          deduped[action] = null;
        } else if (seen.add(effective)) {
          if (effective != action.defaultBinding) {
            deduped[action] = effective;
          }
        } else {
          deduped[action] = null;
        }
      }
      result = OmniPlayerShortcuts(
        overrides:
            Map<OmniPlayerShortcutAction, OmniKeyBinding?>.unmodifiable(deduped),
        presetId: deduped.isEmpty ? 'bilibili' : presetId,
      );
    }
    return result;
  }

  String exportText() => '$exportPrefix${jsonEncode(toJson())}';

  static OmniPlayerShortcuts? importText(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || !trimmed.startsWith(exportPrefix)) return null;
    final payload = trimmed.substring(exportPrefix.length);
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map<String, dynamic>) return null;
      return OmniPlayerShortcuts.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! OmniPlayerShortcuts) return false;
    if (other.presetId != presetId ||
        other.overrides.length != overrides.length) {
      return false;
    }
    for (final entry in overrides.entries) {
      if (!other.overrides.containsKey(entry.key) ||
          other.overrides[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        presetId,
        Object.hashAllUnordered(
          overrides.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );
}
