import 'dart:convert';

import 'package:crypto/crypto.dart';

typedef WbiKeyFetcher = Future<({String imgUrl, String subUrl})> Function();

/// Bilibili Wbi request signer (`w_rid` & `wts`).
///
/// Uses the standard 32-entry mixin key permutation table and caches the daily
/// mixin key with concurrent request deduplication.
class WbiSigner {
  static final RegExp _chrFilter = RegExp(r"[!\'\(\)\*]");

  static const List<int> _mixinKeyEncTab = <int>[
    46, 47, 18, 2, 53, 8, 23, 32,
    15, 50, 10, 31, 58, 3, 45, 35,
    27, 43, 5, 49, 33, 9, 42, 19,
    29, 28, 14, 39, 12, 38, 41, 13,
  ];

  final WbiKeyFetcher fetcher;
  final DateTime Function() _now;

  String? _cachedMixinKey;
  DateTime? _cachedDate;
  Future<String>? _inFlightFetch;

  WbiSigner({
    required this.fetcher,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Permutes concatenated `imgKey + subKey` into the 32-char `mixinKey`.
  static String getMixinKey(String orig) {
    final buffer = StringBuffer();
    for (final index in _mixinKeyEncTab) {
      if (index < orig.length) {
        buffer.writeCharCode(orig.codeUnitAt(index));
      }
    }
    return buffer.toString();
  }

  /// Extracts the key segment (filename without extension) from a Wbi image URL.
  static String extractKeyFromUrl(String url) {
    final uri = Uri.tryParse(url);
    final path = uri?.path ?? url;
    final slash = path.lastIndexOf('/');
    final file = slash >= 0 ? path.substring(slash + 1) : path;
    final dot = file.lastIndexOf('.');
    return dot >= 0 ? file.substring(0, dot) : file;
  }

  /// Pure signing function using a known [mixinKey].
  static Map<String, String> signWithMixinKey(
    Map<String, Object?> params,
    String mixinKey, {
    int? timestampSeconds,
  }) {
    final ts =
        timestampSeconds ?? (DateTime.now().millisecondsSinceEpoch ~/ 1000);

    final normalized = <String, String>{};
    params.forEach((key, value) {
      if (value != null) {
        normalized[key] = value.toString();
      }
    });
    normalized['wts'] = ts.toString();

    final sortedKeys = normalized.keys.toList()..sort();
    final queryStr = sortedKeys.map((key) {
      final cleanValue = normalized[key]!.replaceAll(_chrFilter, '');
      return '${Uri.encodeQueryComponent(key)}='
          '${Uri.encodeQueryComponent(cleanValue)}';
    }).join('&');

    final wRid = md5.convert(utf8.encode(queryStr + mixinKey)).toString();
    return <String, String>{
      ...normalized,
      'w_rid': wRid,
    };
  }

  Future<String> getMixinKeyCached() async {
    final current = _now();
    if (_cachedMixinKey != null &&
        _cachedDate != null &&
        _cachedDate!.year == current.year &&
        _cachedDate!.month == current.month &&
        _cachedDate!.day == current.day) {
      return _cachedMixinKey!;
    }

    return _inFlightFetch ??= _refreshMixinKey(current);
  }

  Future<String> _refreshMixinKey(DateTime fetchDate) async {
    try {
      final keys = await fetcher();
      final imgKey = extractKeyFromUrl(keys.imgUrl);
      final subKey = extractKeyFromUrl(keys.subUrl);
      final mixinKey = getMixinKey(imgKey + subKey);
      if (mixinKey.isNotEmpty) {
        _cachedMixinKey = mixinKey;
        _cachedDate = fetchDate;
      }
      return mixinKey;
    } finally {
      _inFlightFetch = null;
    }
  }

  /// Signs [params] using the daily cached Wbi mixin key.
  Future<Map<String, String>> sign(Map<String, Object?> params) async {
    final mixinKey = await getMixinKeyCached();
    return signWithMixinKey(
      params,
      mixinKey,
      timestampSeconds: _now().millisecondsSinceEpoch ~/ 1000,
    );
  }
}
