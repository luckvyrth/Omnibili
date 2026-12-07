import 'package:dio/dio.dart';

/// Metadata for an available GitHub release update.
class OmniUpdateInfo {
  final String latestVersion;
  final String releaseUrl;
  final String notes;
  final bool hasUpdate;

  const OmniUpdateInfo({
    required this.latestVersion,
    required this.releaseUrl,
    required this.notes,
    required this.hasUpdate,
  });
}

/// Checks GitHub Releases for newer Omnibili desktop versions.
abstract final class OmniUpdateChecker {
  static const String currentVersion = '1.0.0';
  static const String latestReleaseApi =
      'https://api.github.com/repos/luckvyrth/Omnibili/releases/latest';

  /// Returns `> 0` if [b] is newer than [a], `0` if equal, `< 0` if older.
  static int compareVersions(String a, String b) {
    List<int> parseParts(String raw) {
      final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first;
      return cleaned
          .split('.')
          .map((seg) => int.tryParse(seg.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
          .toList();
    }

    final pa = parseParts(a);
    final pb = parseParts(b);
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (vb != va) return vb.compareTo(va);
    }
    return 0;
  }

  static Future<OmniUpdateInfo?> checkLatestRelease(
    Dio dio, {
    String current = currentVersion,
  }) async {
    final res = await dio.get<Map<String, dynamic>>(
      latestReleaseApi,
      options: Options(
        receiveTimeout: const Duration(seconds: 8),
        sendTimeout: const Duration(seconds: 8),
      ),
    );
    final data = res.data;
    if (data == null) return null;
    final tag = (data['tag_name'] ?? '').toString().trim();
    if (tag.isEmpty) return null;
    final htmlUrl = (data['html_url'] ?? '').toString().trim();
    final body = (data['body'] ?? '').toString().trim();
    return OmniUpdateInfo(
      latestVersion: tag,
      releaseUrl: htmlUrl,
      notes: body,
      hasUpdate: compareVersions(current, tag) > 0,
    );
  }
}
