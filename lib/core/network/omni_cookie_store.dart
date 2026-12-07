import 'dart:convert';

import 'package:dio/dio.dart';

import '../storage/key_value_storage.dart';
import 'proxy_router.dart';

/// Saved Bilibili account snapshot for multi-account switching.
class OmniSavedAccount {
  final int mid;
  final String uname;
  final String faceUrl;
  final Map<String, String> cookies;

  const OmniSavedAccount({
    required this.mid,
    required this.uname,
    this.faceUrl = '',
    required this.cookies,
  });

  Map<String, Object?> toJson() => <String, Object?>{
        'mid': mid,
        'uname': uname,
        'faceUrl': faceUrl,
        'cookies': cookies,
      };

  factory OmniSavedAccount.fromJson(Map<String, dynamic> json) {
    final rawCookies = json['cookies'] as Map? ?? const {};
    final parsedCookies = <String, String>{};
    rawCookies.forEach((k, v) {
      final key = k.toString().trim();
      final val = v?.toString() ?? '';
      if (key.isNotEmpty && val.isNotEmpty) {
        parsedCookies[key] = val;
      }
    });
    return OmniSavedAccount(
      mid: (json['mid'] as num?)?.toInt() ?? 0,
      uname: (json['uname'] ?? '').toString(),
      faceUrl: (json['faceUrl'] ?? '').toString(),
      cookies: parsedCookies,
    );
  }
}

/// Persisted Bilibili cookie store managing auth tokens, `buvid3/buvid4`,
/// and a multi-account vault.
class OmniCookieStore {
  static const String storageKey = 'bili_cookies_v1';
  static const String accountsVaultKey = 'bili_accounts_vault_v1';

  final KeyValueStorage _storage;
  final Map<String, String> _cookies = <String, String>{};
  final List<OmniSavedAccount> _savedAccounts = <OmniSavedAccount>[];

  OmniCookieStore(this._storage);

  Map<String, String> get cookies => Map<String, String>.unmodifiable(_cookies);

  bool get isLoggedIn => (_cookies['SESSDATA'] ?? '').isNotEmpty;

  String get csrf => _cookies['bili_jct'] ?? '';

  int get mid => int.tryParse(_cookies['DedeUserID'] ?? '') ?? 0;

  String get buvid3 => _cookies['buvid3'] ?? '';

  String get buvid4 => _cookies['buvid4'] ?? '';

  List<OmniSavedAccount> get savedAccounts =>
      List<OmniSavedAccount>.unmodifiable(_savedAccounts);

  Future<void> load() async {
    final raw = await _storage.readString(storageKey);
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _cookies.clear();
          decoded.forEach((key, value) {
            final k = key.toString().trim();
            final v = value?.toString() ?? '';
            if (k.isNotEmpty && v.isNotEmpty) {
              _cookies[k] = v;
            }
          });
        }
      } catch (_) {}
    }

    final vaultRaw = await _storage.readString(accountsVaultKey);
    if (vaultRaw != null && vaultRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(vaultRaw);
        if (decoded is List) {
          _savedAccounts.clear();
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final acc = OmniSavedAccount.fromJson(item);
              if (acc.mid > 0 && (acc.cookies['SESSDATA'] ?? '').isNotEmpty) {
                _savedAccounts.add(acc);
              }
            }
          }
        }
      } catch (_) {}
    }
  }

  Future<void> _saveVault() async {
    await _storage.writeString(
      accountsVaultKey,
      jsonEncode(_savedAccounts.map((a) => a.toJson()).toList(growable: false)),
    );
  }

  /// Saves or updates the currently logged-in account inside the vault.
  Future<void> saveCurrentAccount({
    required int mid,
    required String uname,
    String faceUrl = '',
  }) async {
    if (!isLoggedIn || mid <= 0) return;
    final snapshot = OmniSavedAccount(
      mid: mid,
      uname: uname,
      faceUrl: faceUrl,
      cookies: Map<String, String>.from(_cookies),
    );
    final idx = _savedAccounts.indexWhere((a) => a.mid == mid);
    if (idx >= 0) {
      _savedAccounts[idx] = snapshot;
    } else {
      _savedAccounts.add(snapshot);
    }
    await _saveVault();
  }

  /// Switches active cookies to a saved account in the vault.
  Future<bool> switchAccount(int mid) async {
    final target = _savedAccounts.where((a) => a.mid == mid).firstOrNull;
    if (target == null) return false;
    final preservedBuvid3 = buvid3;
    final preservedBuvid4 = buvid4;
    _cookies
      ..clear()
      ..addAll(target.cookies);
    if ((_cookies['buvid3'] ?? '').isEmpty && preservedBuvid3.isNotEmpty) {
      _cookies['buvid3'] = preservedBuvid3;
    }
    if ((_cookies['buvid4'] ?? '').isEmpty && preservedBuvid4.isNotEmpty) {
      _cookies['buvid4'] = preservedBuvid4;
    }
    await _save();
    return true;
  }

  /// Removes a saved account from the vault.
  Future<void> removeSavedAccount(int mid) async {
    final before = _savedAccounts.length;
    _savedAccounts.removeWhere((a) => a.mid == mid);
    if (_savedAccounts.length != before) {
      await _saveVault();
    }
  }

  /// Imports a raw semicolon-separated Cookie string (`SESSDATA=...; bili_jct=...`).
  Future<bool> importRawCookieString(String raw) async {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    final parsed = <String, String>{};
    for (final part in trimmed.split(';')) {
      final seg = part.trim();
      final eq = seg.indexOf('=');
      if (eq <= 0) continue;
      final k = seg.substring(0, eq).trim();
      final v = seg.substring(eq + 1).trim();
      if (k.isNotEmpty && v.isNotEmpty) {
        parsed[k] = v;
      }
    }
    if ((parsed['SESSDATA'] ?? '').isEmpty) return false;
    final preservedBuvid3 = buvid3;
    final preservedBuvid4 = buvid4;
    _cookies
      ..clear()
      ..addAll(parsed);
    if ((_cookies['buvid3'] ?? '').isEmpty && preservedBuvid3.isNotEmpty) {
      _cookies['buvid3'] = preservedBuvid3;
    }
    if ((_cookies['buvid4'] ?? '').isEmpty && preservedBuvid4.isNotEmpty) {
      _cookies['buvid4'] = preservedBuvid4;
    }
    await _save();
    return true;
  }

  Future<void> _save() async {
    await _storage.writeString(storageKey, jsonEncode(_cookies));
  }

  Future<void> setCookie(String name, String value) async {
    final k = name.trim();
    if (k.isEmpty) return;
    if (value.isEmpty) {
      _cookies.remove(k);
    } else {
      _cookies[k] = value;
    }
    await _save();
  }

  /// Parses `Set-Cookie` response headers and persists updated cookies.
  Future<void> updateFromSetCookieHeaders(List<String> headers) async {
    if (headers.isEmpty) return;
    var changed = false;

    for (final line in headers) {
      final segments = line.split(';');
      if (segments.isEmpty) continue;
      final first = segments.first;
      final eqIndex = first.indexOf('=');
      if (eqIndex <= 0) continue;

      final name = first.substring(0, eqIndex).trim();
      final value = first.substring(eqIndex + 1).trim();
      if (name.isEmpty) continue;

      final isMaxAgeZero = segments.skip(1).any((attr) {
        final lower = attr.trim().toLowerCase();
        return lower == 'max-age=0' || lower.startsWith('max-age=-');
      });

      if (value.isEmpty || isMaxAgeZero) {
        if (_cookies.remove(name) != null) {
          changed = true;
        }
      } else if (_cookies[name] != value) {
        _cookies[name] = value;
        changed = true;
      }
    }

    if (changed) {
      await _save();
    }
  }

  /// Clears all persisted cookies (while preserving nothing on logout).
  Future<void> clear() async {
    _cookies.clear();
    await _storage.remove(storageKey);
  }

  /// Formats the `Cookie` HTTP header string.
  String buildCookieHeader() {
    if (_cookies.isEmpty) return '';
    return _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
  }
}

/// Dio interceptor that attaches Bilibili cookies and persists `Set-Cookie`.
class OmniCookieInterceptor extends Interceptor {
  final OmniCookieStore _store;

  OmniCookieInterceptor(this._store);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (isBilibiliDomain(options.uri.host)) {
      final header = _store.buildCookieHeader();
      if (header.isNotEmpty) {
        options.headers['cookie'] = header;
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    try {
      if (isBilibiliDomain(response.requestOptions.uri.host)) {
        final setCookies = response.headers['set-cookie'];
        if (setCookies != null && setCookies.isNotEmpty) {
          await _store.updateFromSetCookieHeaders(setCookies);
        }
      }
    } finally {
      handler.next(response);
    }
  }
}
