import '../../core/plugin_api/danmaku_filter.dart';

/// Exports [DanmakuItem] lists to standard Bilibili XML or ASS subtitle scripts.
abstract final class DanmakuExporter {
  static String _escapeXml(String raw) {
    return raw
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  /// Generates standard Bilibili XML danmaku content.
  static String toXml(List<DanmakuItem> items, {int cid = 0}) {
    final buffer = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<i>')
      ..writeln('  <chatserver>chat.bilibili.com</chatserver>')
      ..writeln('  <chatid>$cid</chatid>');

    for (final item in items) {
      final attr = '${item.timeSeconds.toStringAsFixed(3)},'
          '${item.mode},25,${item.color},0,0,${item.midHash},0';
      buffer.writeln('  <d p="$attr">${_escapeXml(item.text)}</d>');
    }
    buffer.writeln('</i>');
    return buffer.toString();
  }

  static String _formatAssTime(double seconds) {
    final clamped = seconds < 0 ? 0.0 : seconds;
    final totalCs = (clamped * 100).round();
    final cs = totalCs % 100;
    final totalSecs = totalCs ~/ 100;
    final s = totalSecs % 60;
    final totalMins = totalSecs ~/ 60;
    final m = totalMins % 60;
    final h = totalMins ~/ 60;
    return '$h:${m.toString().padLeft(2, '0')}:'
        '${s.toString().padLeft(2, '0')}.${cs.toString().padLeft(2, '0')}';
  }

  static String _rgbToAssColor(int rgb) {
    final r = (rgb >> 16) & 0xFF;
    final g = (rgb >> 8) & 0xFF;
    final b = rgb & 0xFF;
    return '&H00'
        '${b.toRadixString(16).padLeft(2, '0').toUpperCase()}'
        '${g.toRadixString(16).padLeft(2, '0').toUpperCase()}'
        '${r.toRadixString(16).padLeft(2, '0').toUpperCase()}';
  }

  /// Generates an ASS subtitle file compatible with mpv / VLC / FFmpeg.
  static String toAss(
    List<DanmakuItem> items, {
    int playResX = 1920,
    int playResY = 1080,
  }) {
    final buffer = StringBuffer()
      ..writeln('[Script Info]')
      ..writeln('Title: Omnibili Danmaku')
      ..writeln('ScriptType: v4.00+')
      ..writeln('PlayResX: $playResX')
      ..writeln('PlayResY: $playResY')
      ..writeln()
      ..writeln('[V4+ Styles]')
      ..writeln(
        'Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, '
        'OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, '
        'ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, '
        'Alignment, MarginL, MarginR, MarginV, Encoding',
      )
      ..writeln(
        'Style: Default,Microsoft YaHei,42,&H00FFFFFF,&H00FFFFFF,'
        '&H00000000,&H64000000,-1,0,0,0,100,100,0,0,1,2,1,2,20,20,20,1',
      )
      ..writeln()
      ..writeln('[Events]')
      ..writeln(
        'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, '
        'Effect, Text',
      );

    var lane = 0;
    for (final item in items) {
      final start = item.timeSeconds;
      final isFixed = item.mode == 4 || item.mode == 5;
      final duration = isFixed ? 4.0 : 8.0;
      final startStr = _formatAssTime(start);
      final endStr = _formatAssTime(start + duration);
      final colorTag = '\\c${_rgbToAssColor(item.color)}';
      final y = 60 + (lane % 12) * 52;
      lane++;

      final cleanText = item.text
          .replaceAll('\r', ' ')
          .replaceAll('\n', ' ')
          .replaceAll('{', '(')
          .replaceAll('}', ')');

      final overrideTag = switch (item.mode) {
        5 => '{\\an8\\pos(${playResX ~/ 2},$y)$colorTag}',
        4 => '{\\an2\\pos(${playResX ~/ 2},${playResY - y})$colorTag}',
        _ =>
          '{\\an7\\move(${playResX + 80},$y,-${cleanText.length * 42 + 80},$y)$colorTag}',
      };

      buffer.writeln(
        'Dialogue: 0,$startStr,$endStr,Default,,0,0,0,,$overrideTag$cleanText',
      );
    }

    return buffer.toString();
  }
}
