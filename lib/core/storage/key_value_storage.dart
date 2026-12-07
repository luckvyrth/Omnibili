import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Lightweight key-value persistence abstraction for core settings and cookies.
abstract class KeyValueStorage {
  Future<String?> readString(String key);
  Future<void> writeString(String key, String value);
  Future<void> remove(String key);
  Future<Map<String, String>> readAll();
}

/// In-memory implementation for unit and widget tests.
class MemoryKeyValueStorage implements KeyValueStorage {
  final Map<String, String> _data = <String, String>{};

  @override
  Future<String?> readString(String key) async => _data[key];

  @override
  Future<void> writeString(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _data.remove(key);
  }

  @override
  Future<Map<String, String>> readAll() async =>
      Map<String, String>.from(_data);
}

/// File-backed JSON map storage under [getApplicationSupportDirectory].
///
/// All mutations are serialized through [_writeChain] so concurrent writes never
/// interleave or corrupt the JSON store.
class FileKeyValueStorage implements KeyValueStorage {
  final String fileName;
  Map<String, String>? _cache;
  Future<void> _writeChain = Future<void>.value();

  FileKeyValueStorage({this.fileName = 'omnibili_store.json'});

  Future<File> _resolveFile() async {
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}${Platform.pathSeparator}$fileName');
  }

  Future<Map<String, String>> _ensureLoaded() async {
    if (_cache != null) return _cache!;
    final file = await _resolveFile();
    if (!await file.exists()) {
      _cache = <String, String>{};
      return _cache!;
    }
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) {
        _cache = <String, String>{};
      } else {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _cache = decoded.map(
            (key, value) => MapEntry(key.toString(), value?.toString() ?? ''),
          );
        } else {
          _cache = <String, String>{};
        }
      }
    } catch (_) {
      _cache = <String, String>{};
    }
    return _cache!;
  }

  Future<void> _enqueueMutation(Future<void> Function() action) {
    final next = _writeChain.then((_) => action());
    _writeChain = next.catchError((Object _) {});
    return next;
  }

  @override
  Future<String?> readString(String key) async {
    final map = await _ensureLoaded();
    return map[key];
  }

  Future<void> _atomicWriteMap(Map<String, String> map) async {
    final file = await _resolveFile();
    final encoded = jsonEncode(map);
    final tmpFile = File('${file.path}.$pid.tmp');
    await tmpFile.writeAsString(encoded, flush: true);
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await tmpFile.rename(file.path);
        return;
      } on FileSystemException {
        if (attempt == 2) {
          await file.writeAsString(encoded, flush: true);
          try {
            if (await tmpFile.exists()) await tmpFile.delete();
          } catch (_) {}
          return;
        }
        await Future<void>.delayed(Duration(milliseconds: 25 * (attempt + 1)));
      }
    }
  }

  @override
  Future<void> writeString(String key, String value) {
    return _enqueueMutation(() async {
      final map = await _ensureLoaded();
      map[key] = value;
      await _atomicWriteMap(map);
    });
  }

  @override
  Future<void> remove(String key) {
    return _enqueueMutation(() async {
      final map = await _ensureLoaded();
      if (!map.containsKey(key)) return;
      map.remove(key);
      await _atomicWriteMap(map);
    });
  }

  @override
  Future<Map<String, String>> readAll() async {
    final map = await _ensureLoaded();
    return Map<String, String>.from(map);
  }
}
