import 'dart:io';

import 'package:flutter/foundation.dart';

enum OmniLogLevel { info, warn, error }

/// Single structured diagnostic log entry.
class OmniLogEntry {
  final DateTime timestamp;
  final OmniLogLevel level;
  final String tag;
  final String message;
  final String details;

  const OmniLogEntry({
    required this.timestamp,
    required this.level,
    required this.tag,
    required this.message,
    this.details = '',
  });

  String formatLine() {
    final ts = timestamp.toIso8601String();
    final lvl = level.name.toUpperCase();
    final extra = details.isNotEmpty ? ' | $details' : '';
    return '[$ts] [$lvl] [$tag] $message$extra';
  }
}

/// In-memory ring-buffer diagnostic & crash log store (up to 300 entries).
class OmniLogStore extends ChangeNotifier {
  static final OmniLogStore instance = OmniLogStore();
  static const int maxEntries = 300;

  final List<OmniLogEntry> _entries = <OmniLogEntry>[];

  List<OmniLogEntry> get entries => List<OmniLogEntry>.unmodifiable(_entries);

  void log(
    OmniLogLevel level,
    String tag,
    String message, {
    String details = '',
  }) {
    _entries.insert(
      0,
      OmniLogEntry(
        timestamp: DateTime.now(),
        level: level,
        tag: tag,
        message: message,
        details: details,
      ),
    );
    if (_entries.length > maxEntries) {
      _entries.removeRange(maxEntries, _entries.length);
    }
    notifyListeners();
  }

  void info(String tag, String message, {String details = ''}) =>
      log(OmniLogLevel.info, tag, message, details: details);

  void warn(String tag, String message, {String details = ''}) =>
      log(OmniLogLevel.warn, tag, message, details: details);

  void error(String tag, String message, {String details = ''}) =>
      log(OmniLogLevel.error, tag, message, details: details);

  void clear() {
    if (_entries.isEmpty) return;
    _entries.clear();
    notifyListeners();
  }

  String exportText() =>
      _entries.reversed.map((e) => e.formatLine()).join('\n');

  Future<String> exportToFile(Directory dir) async {
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final ts = DateTime.now().millisecondsSinceEpoch;
    final file = File(
      '${dir.path}${Platform.pathSeparator}omnibili_diag_$ts.log',
    );
    await file.writeAsString(exportText(), flush: true);
    return file.path;
  }
}
