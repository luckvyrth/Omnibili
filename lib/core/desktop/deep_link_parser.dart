/// Parsed Bilibili deep-link / CLI target (`bilibili://...`, web URL, or BV).
sealed class OmniDeepLink {
  const OmniDeepLink();

  /// Parses CLI arguments or a `bilibili://` / `https://www.bilibili.com/...` URI.
  static OmniDeepLink? parseArgs(List<String> args) {
    for (final arg in args) {
      final parsed = parse(arg);
      if (parsed != null) return parsed;
    }
    return null;
  }

  static final RegExp _bvRegex = RegExp(r'(BV[0-9A-Za-z]{10})');
  static final RegExp _spaceRegex =
      RegExp(r'(?:bilibili://space/|space\.bilibili\.com/)(\d+)');

  static OmniDeepLink? parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    final bvMatch = _bvRegex.firstMatch(text);
    if (bvMatch != null) {
      return OmniVideoDeepLink(bvMatch.group(1)!);
    }

    final spaceMatch = _spaceRegex.firstMatch(text);
    if (spaceMatch != null) {
      final mid = int.tryParse(spaceMatch.group(1)!) ?? 0;
      if (mid > 0) return OmniSpaceDeepLink(mid);
    }

    return null;
  }
}

class OmniVideoDeepLink extends OmniDeepLink {
  final String bvid;
  const OmniVideoDeepLink(this.bvid);
}

class OmniSpaceDeepLink extends OmniDeepLink {
  final int mid;
  const OmniSpaceDeepLink(this.mid);
}
