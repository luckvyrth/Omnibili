import '../plugin_api/danmaku_filter.dart';

/// Single danmaku block rule (compatible with Bilibili `/x/dm/filter/user`).
///
/// [type]: `0` = keyword substring, `1` = regular expression, `2` = user `midHash`.
class OmniDanmakuBlockRule {
  final int id;
  final int type;
  final String filter;

  const OmniDanmakuBlockRule({
    this.id = 0,
    required this.type,
    required this.filter,
  });

  factory OmniDanmakuBlockRule.fromJson(Map<String, dynamic> json) {
    return OmniDanmakuBlockRule(
      id: (json['id'] as num?)?.toInt() ?? 0,
      type: (json['type'] as num?)?.toInt() ?? 0,
      filter: (json['filter'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'type': type,
        'filter': filter,
      };

  @override
  bool operator ==(Object other) =>
      other is OmniDanmakuBlockRule &&
      other.type == type &&
      other.filter == filter;

  @override
  int get hashCode => Object.hash(type, filter);
}

/// Pluggable [DanmakuFilter] enforcing keyword, regex, and user-hash rules.
class OmniDanmakuBlockFilter extends DanmakuFilter {
  List<OmniDanmakuBlockRule> _rules = const <OmniDanmakuBlockRule>[];
  List<String> _keywordsLower = const <String>[];
  List<RegExp> _regexps = const <RegExp>[];
  Set<String> _userHashes = const <String>{};

  @override
  String get id => 'builtin.danmaku_blocklist';

  List<OmniDanmakuBlockRule> get rules => _rules;

  void updateRules(List<OmniDanmakuBlockRule> rules) {
    _rules = List<OmniDanmakuBlockRule>.unmodifiable(rules);
    final keywords = <String>[];
    final regexps = <RegExp>[];
    final hashes = <String>{};
    for (final r in rules) {
      final f = r.filter.trim();
      if (f.isEmpty) continue;
      switch (r.type) {
        case 1:
          try {
            regexps.add(RegExp(f, caseSensitive: false));
          } catch (_) {
            // Ignore malformed user regex safely.
          }
        case 2:
          hashes.add(f.toLowerCase());
        case 0:
        default:
          keywords.add(f.toLowerCase());
      }
    }
    _keywordsLower = keywords;
    _regexps = regexps;
    _userHashes = hashes;
  }

  bool shouldBlock(DanmakuItem item) {
    if (_keywordsLower.isEmpty && _regexps.isEmpty && _userHashes.isEmpty) {
      return false;
    }
    if (_userHashes.isNotEmpty &&
        item.midHash.isNotEmpty &&
        _userHashes.contains(item.midHash.toLowerCase())) {
      return true;
    }
    final textLower = item.text.toLowerCase();
    for (final kw in _keywordsLower) {
      if (textLower.contains(kw)) return true;
    }
    for (final re in _regexps) {
      if (re.hasMatch(item.text)) return true;
    }
    return false;
  }

  @override
  List<DanmakuItem> apply(List<DanmakuItem> items) {
    if (_keywordsLower.isEmpty && _regexps.isEmpty && _userHashes.isEmpty) {
      return items;
    }
    return items.where((item) => !shouldBlock(item)).toList(growable: false);
  }
}
