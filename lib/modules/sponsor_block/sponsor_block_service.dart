import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'local_sponsor_analyzer.dart';
import 'sponsor_segment.dart';
import 'sponsor_source_config.dart';

/// Cookie-less community SponsorBlock client with LRU cache and circuit breaker.
class SponsorBlockService {
  static const String defaultServerUrl = 'https://bsb.prts.cc';
  static const String mirrorServerUrl = 'https://bsb.mugendaimewtype.com';
  static const int maxCacheEntries = 100;

  final Dio? dio;
  final Map<String, List<SponsorSegment>> _cache =
      <String, List<SponsorSegment>>{};
  final Map<String, SponsorSourceHealth> _healthMap =
      <String, SponsorSourceHealth>{};

  SponsorBlockService({this.dio});

  /// Creates an isolated Cookie-less Dio instance so third-party SponsorBlock
  /// requests never carry user Bilibili cookies (`SESSDATA` / `bili_jct`).
  static Dio createCookielessDio() {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 8),
        sendTimeout: const Duration(seconds: 5),
      ),
    );
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        return HttpClient()..findProxy = HttpClient.findProxyFromEnvironment;
      },
    );
    return dio;
  }

  int get cacheLength => _cache.length;

  SponsorSourceHealth healthFor(String sourceId) =>
      _healthMap.putIfAbsent(sourceId, SponsorSourceHealth.new);

  void _putCache(String key, List<SponsorSegment> segments) {
    _cache.remove(key);
    while (_cache.length >= maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = segments;
  }

  Future<List<SponsorSegment>> fetchSegments({
    required String bvid,
    required int cid,
    String serverUrl = defaultServerUrl,
  }) async {
    return _fetchSingleUrl(
      bvid: bvid,
      cid: cid,
      baseUrl: serverUrl,
      queryPath: '/api/skipSegments',
      sourceName: '',
    );
  }

  /// Queries all enabled, non-cooldown community sources in parallel.
  Future<List<SponsorSegment>> fetchFromSources({
    required String bvid,
    required int cid,
    required List<SponsorSourceConfig> sources,
  }) async {
    if (bvid.isEmpty || sources.isEmpty) return const <SponsorSegment>[];
    final now = DateTime.now();
    final active = sources
        .where((s) => s.enabled && s.baseUrl.isNotEmpty && !healthFor(s.id).isInCooldown(now))
        .toList(growable: false);
    if (active.isEmpty) return const <SponsorSegment>[];

    final lists = await Future.wait<List<SponsorSegment>>(
      active.map((src) async {
        final health = healthFor(src.id);
        final sw = Stopwatch()..start();
        final result = await _fetchSingleUrl(
          bvid: bvid,
          cid: cid,
          baseUrl: src.baseUrl,
          queryPath: src.queryPath,
          sourceName: src.name,
          onNetworkSuccess: () {
            sw.stop();
            health.recordSuccess(latencyMs: sw.elapsedMilliseconds);
          },
          onNetworkFailure: () {
            sw.stop();
            health.recordFailure();
          },
        );
        return result;
      }),
    );

    final combined = <SponsorSegment>[];
    for (final list in lists) {
      combined.addAll(list);
    }
    return LocalSponsorAnalyzer.mergeSegments(combined);
  }

  /// Actively probes a source to update its connectivity status.
  Future<bool> probeSource(SponsorSourceConfig source) async {
    final client = dio;
    if (client == null || source.baseUrl.isEmpty) return false;
    final health = healthFor(source.id);
    final url = _buildEndpointUrl(
      baseUrl: source.baseUrl,
      queryPath: source.queryPath,
      bvid: 'BV1xx411c7mD',
    );
    final sw = Stopwatch()..start();
    try {
      final res = await client.get<dynamic>(
        url,
        queryParameters: _buildQueryParameters(
          queryPath: source.queryPath,
          bvid: 'BV1xx411c7mD',
          cid: 0,
        ),
        options: Options(
          receiveTimeout: const Duration(seconds: 6),
          headers: const <String, String>{
            'origin': 'Omnibili',
            'x-ext-version': '1.0.0',
          },
          validateStatus: (status) =>
              status != null && (status == 200 || status == 404),
        ),
      );
      sw.stop();
      if (res.statusCode == 200 || res.statusCode == 404) {
        health.recordSuccess(latencyMs: sw.elapsedMilliseconds);
        return true;
      }
      health.recordFailure();
      return false;
    } catch (_) {
      sw.stop();
      health.recordFailure();
      return false;
    }
  }

  Future<List<SponsorSegment>> _fetchSingleUrl({
    required String bvid,
    required int cid,
    required String baseUrl,
    required String queryPath,
    required String sourceName,
    void Function()? onNetworkSuccess,
    void Function()? onNetworkFailure,
  }) async {
    if (bvid.isEmpty) return const <SponsorSegment>[];
    final normalizedBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final key = '$normalizedBase|$bvid:$cid';
    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached;
      onNetworkSuccess?.call();
      return cached;
    }

    final client = dio;
    if (client == null) return const <SponsorSegment>[];

    final url = _buildEndpointUrl(
      baseUrl: normalizedBase,
      queryPath: queryPath,
      bvid: bvid,
    );

    try {
      final response = await client.get<dynamic>(
        url,
        queryParameters: _buildQueryParameters(
          queryPath: queryPath,
          bvid: bvid,
          cid: cid,
        ),
        options: Options(
          receiveTimeout: const Duration(seconds: 8),
          headers: const <String, String>{
            'origin': 'Omnibili',
            'x-ext-version': '1.0.0',
          },
          validateStatus: (status) =>
              status != null && (status == 200 || status == 404),
        ),
      );
      onNetworkSuccess?.call();
      if (response.statusCode == 404 || response.data is! List) {
        _putCache(key, const <SponsorSegment>[]);
        return const <SponsorSegment>[];
      }
      final list = response.data as List<dynamic>;
      final parsed = list
          .whereType<Map<String, dynamic>>()
          .map((item) => SponsorSegment.fromJson(item, sourceDetail: sourceName))
          .where(
            (s) =>
                s.endSeconds > s.startSeconds &&
                s.actionType != 'full' &&
                s.actionType != 'poi',
          )
          .toList(growable: false);
      _putCache(key, parsed);
      return parsed;
    } catch (_) {
      onNetworkFailure?.call();
      return const <SponsorSegment>[];
    }
  }

  String _buildEndpointUrl({
    required String baseUrl,
    required String queryPath,
    required String bvid,
  }) {
    final normalizedPath =
        queryPath.startsWith('/') ? queryPath : '/$queryPath';
    final pathOnly = normalizedPath.split('?').first.replaceAll('{bvid}', bvid);
    return '$baseUrl$pathOnly';
  }

  Map<String, Object?> _buildQueryParameters({
    required String queryPath,
    required String bvid,
    required int cid,
  }) {
    if (queryPath.contains('{bvid}') && !queryPath.contains('videoID=')) {
      return <String, Object?>{
        if (cid > 0) 'cid': cid,
      };
    }
    return <String, Object?>{
      'videoID': bvid,
      if (cid > 0) 'cid': cid,
    };
  }

  void clearCache() => _cache.clear();
}
