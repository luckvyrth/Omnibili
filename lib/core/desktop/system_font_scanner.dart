import 'dart:io';

/// Scans installed Windows font family names via `reg query` with in-memory
/// caching so users can pick any local font in Settings.
abstract final class SystemFontScanner {
  static List<String>? _cached;

  static void setCachedForTest(List<String>? fonts) {
    _cached = fonts == null ? null : List<String>.unmodifiable(fonts);
  }

  static final RegExp _suffixExp = RegExp(
    r'\s*\((?:TrueType|OpenType|All res)\)\s*$',
    caseSensitive: false,
  );

  /// Parses raw `reg query` stdout into a sorted deduplicated list of font
  /// family names (exposed for unit testing).
  static List<String> parseRegOutput(String stdoutText) {
    final families = <String>{};
    for (final rawLine in stdoutText.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || !line.contains('REG_SZ')) continue;
      final idx = line.indexOf('REG_SZ');
      if (idx <= 0) continue;
      var name = line.substring(0, idx).trim();
      name = name.replaceAll(_suffixExp, '').trim();
      if (name.isEmpty || name.startsWith('@')) continue;
      if (name.contains('&')) {
        for (final part in name.split('&')) {
          final p = part.trim();
          if (p.isNotEmpty) families.add(p);
        }
      } else {
        families.add(name);
      }
    }
    final sorted = families.toList()..sort();
    return List<String>.unmodifiable(sorted);
  }

  /// Returns installed Windows font family names (or empty list off Windows).
  static Future<List<String>> listInstalledFonts() async {
    if (_cached != null) return _cached!;
    if (!Platform.isWindows) {
      _cached = const <String>[];
      return _cached!;
    }
    final merged = <String>{};
    for (final key in const <String>[
      r'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts',
      r'HKCU\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts',
    ]) {
      try {
        final res = await Process.run('reg', <String>['query', key]);
        if (res.exitCode == 0 && res.stdout is String) {
          merged.addAll(parseRegOutput(res.stdout as String));
        }
      } catch (_) {}
    }
    final sorted = merged.toList()..sort();
    _cached = List<String>.unmodifiable(sorted);
    return _cached!;
  }
}
