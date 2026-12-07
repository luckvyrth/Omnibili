import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../plugin_api/danmaku_filter.dart';

/// Pure Dart parser for Bilibili XML danmaku payloads (deflate/gzip/plain).
abstract final class DanmakuParser {
  static final RegExp _entryExp = RegExp(
    r'<d\s+p="([^"]+)"[^>]*>(.*?)</d>',
    dotAll: true,
  );

  /// Decompresses (raw deflate / gzip / plain UTF-8) and parses danmaku XML.
  static List<DanmakuItem> parseBytes(Uint8List bytes) {
    if (bytes.isEmpty) return const <DanmakuItem>[];

    String xml = '';
    try {
      final decoded = ZLibDecoder(raw: true).convert(bytes);
      xml = utf8.decode(decoded, allowMalformed: true);
    } catch (_) {
      try {
        final decoded = gzip.decode(bytes);
        xml = utf8.decode(decoded, allowMalformed: true);
      } catch (_) {
        xml = utf8.decode(bytes, allowMalformed: true);
      }
    }

    return parseXml(xml);
  }

  /// Parses Bilibili XML `<d p="...">text</d>` entries sorted by timestamp.
  static List<DanmakuItem> parseXml(String xml) {
    if (xml.isEmpty) return const <DanmakuItem>[];

    final items = <DanmakuItem>[];
    for (final match in _entryExp.allMatches(xml)) {
      final attr = match.group(1);
      final rawText = match.group(2);
      if (attr == null || rawText == null) continue;

      final parts = attr.split(',');
      if (parts.length < 7) continue;

      final timeSeconds = double.tryParse(parts[0]);
      final mode = int.tryParse(parts[1]);
      final color = int.tryParse(parts[3]);
      if (timeSeconds == null || mode == null || color == null) continue;

      final text = _unescapeXml(rawText).trim();
      if (text.isEmpty) continue;

      final dmid = parts.length > 7 ? (int.tryParse(parts[7]) ?? 0) : 0;
      items.add(
        DanmakuItem(
          text: text,
          timeSeconds: timeSeconds,
          color: color,
          mode: mode,
          midHash: parts[6],
          dmid: dmid,
        ),
      );
    }

    items.sort((a, b) => a.timeSeconds.compareTo(b.timeSeconds));
    return items;
  }

  static String _unescapeXml(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'");
  }
}
