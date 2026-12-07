import 'package:dio/dio.dart';

import '../../models/video_detail.dart';
import '../../models/video_item.dart';
import '../bili_api_service.dart';
import '../bili_endpoints.dart';
import '../omni_http_client.dart';

/// Modular Player+ APIs (CC subtitle tracks, resume timestamp, high-energy pbp
/// waveform, and videoshot sprite sheets) separated from `bili_api_service.dart`.
abstract interface class BiliPlayerPlusApi {
  Future<ApiResult<OmniPlayerInfoData>> fetchPlayerInfo({
    required String bvid,
    required int cid,
  });

  Future<ApiResult<List<SubtitleCue>>> fetchSubtitleCues(String subtitleUrl);

  Future<ApiResult<OmniVideoShotData?>> fetchVideoShot({
    required String bvid,
    required int cid,
  });

  Future<ApiResult<OmniHighEnergyData?>> fetchHighEnergyCurve(int cid);

  Future<ApiResult<List<OmniVideoTag>>> fetchVideoTags({
    required String bvid,
    int aid = 0,
  });

  Future<ApiResult<bool>> likeDanmaku({
    required int cid,
    required int dmid,
    int op = 1,
  });
}

/// Safe extension on [BiliApiService] so existing mocks/fakes continue to work
/// seamlessly without requiring boilerplate overrides.
extension BiliApiServicePlayerPlusExt on BiliApiService {
  Future<ApiResult<OmniPlayerInfoData>> fetchPlayerInfo({
    required String bvid,
    required int cid,
  }) {
    if (this is BiliPlayerPlusApi) {
      return (this as BiliPlayerPlusApi).fetchPlayerInfo(bvid: bvid, cid: cid);
    }
    return Future<ApiResult<OmniPlayerInfoData>>.value(
      const ApiSuccess(OmniPlayerInfoData()),
    );
  }

  Future<ApiResult<List<SubtitleCue>>> fetchSubtitleCues(String subtitleUrl) {
    if (this is BiliPlayerPlusApi) {
      return (this as BiliPlayerPlusApi).fetchSubtitleCues(subtitleUrl);
    }
    return Future<ApiResult<List<SubtitleCue>>>.value(
      const ApiSuccess(<SubtitleCue>[]),
    );
  }

  Future<ApiResult<OmniVideoShotData?>> fetchVideoShot({
    required String bvid,
    required int cid,
  }) {
    if (this is BiliPlayerPlusApi) {
      return (this as BiliPlayerPlusApi).fetchVideoShot(bvid: bvid, cid: cid);
    }
    return Future<ApiResult<OmniVideoShotData?>>.value(
      const ApiSuccess<OmniVideoShotData?>(null),
    );
  }

  Future<ApiResult<OmniHighEnergyData?>> fetchHighEnergyCurve(int cid) {
    if (this is BiliPlayerPlusApi) {
      return (this as BiliPlayerPlusApi).fetchHighEnergyCurve(cid);
    }
    return Future<ApiResult<OmniHighEnergyData?>>.value(
      const ApiSuccess<OmniHighEnergyData?>(null),
    );
  }

  Future<ApiResult<List<OmniVideoTag>>> fetchVideoTags({
    required String bvid,
    int aid = 0,
  }) async {
    if (this is BiliPlayerPlusApi) {
      try {
        return await (this as BiliPlayerPlusApi).fetchVideoTags(
          bvid: bvid,
          aid: aid,
        );
      } on UnimplementedError {
        return const ApiSuccess<List<OmniVideoTag>>(<OmniVideoTag>[]);
      }
    }
    return const ApiSuccess<List<OmniVideoTag>>(<OmniVideoTag>[]);
  }

  Future<ApiResult<bool>> likeDanmaku({
    required int cid,
    required int dmid,
    int op = 1,
  }) async {
    if (this is BiliPlayerPlusApi) {
      try {
        return await (this as BiliPlayerPlusApi).likeDanmaku(
          cid: cid,
          dmid: dmid,
          op: op,
        );
      } on UnimplementedError {
        return const ApiSuccess<bool>(true);
      }
    }
    return const ApiSuccess<bool>(true);
  }
}

/// Concrete [BiliPlayerPlusApi] implementation backed by [OmniHttpClient].
class BiliPlayerPlusApiHelper implements BiliPlayerPlusApi {
  final OmniHttpClient _client;

  const BiliPlayerPlusApiHelper(this._client);

  @override
  Future<ApiResult<OmniPlayerInfoData>> fetchPlayerInfo({
    required String bvid,
    required int cid,
  }) async {
    if (cid <= 0) return const ApiSuccess(OmniPlayerInfoData());
    try {
      final signed = await _client.wbiSigner.sign(<String, Object?>{
        'bvid': bvid,
        'cid': cid,
      });
      final res = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.playInfo,
        queryParameters: signed,
      );
      final body = res.data;
      if (body == null || body['code'] != 0) {
        return ApiFailure(
          (body?['message'] ?? '获取播放器信息失败').toString(),
          code: (body?['code'] as num?)?.toInt(),
        );
      }
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      return ApiSuccess(OmniPlayerInfoData.fromJson(data));
    } on DioException catch (e) {
      return ApiFailure(e.message ?? '获取播放器信息网络异常');
    } catch (e) {
      return ApiFailure('解析播放器信息异常: $e');
    }
  }

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitleCues(
    String subtitleUrl,
  ) async {
    final normalized = OmniVideoItem.normalizeCoverUrl(subtitleUrl);
    if (normalized.isEmpty) return const ApiSuccess(<SubtitleCue>[]);
    try {
      final res = await _client.dio.get<dynamic>(normalized);
      final data = res.data;
      final List<dynamic> rawList;
      if (data is Map<String, dynamic>) {
        rawList = data['body'] as List<dynamic>? ?? const [];
      } else if (data is List<dynamic>) {
        rawList = data;
      } else {
        rawList = const [];
      }
      final cues = <SubtitleCue>[];
      for (final raw in rawList) {
        if (raw is Map<String, dynamic>) {
          final from = (raw['from'] as num?)?.toDouble() ?? 0.0;
          final to = (raw['to'] as num?)?.toDouble() ?? from;
          final content = (raw['content'] ?? '').toString().trim();
          if (content.isNotEmpty) {
            cues.add(
              SubtitleCue(fromSeconds: from, toSeconds: to, content: content),
            );
          }
        }
      }
      return ApiSuccess(cues);
    } on DioException catch (e) {
      return ApiFailure(e.message ?? '加载字幕文件失败');
    } catch (e) {
      return ApiFailure('解析字幕文件异常: $e');
    }
  }

  @override
  Future<ApiResult<OmniVideoShotData?>> fetchVideoShot({
    required String bvid,
    required int cid,
  }) async {
    if (bvid.trim().isEmpty && cid <= 0) {
      return const ApiSuccess<OmniVideoShotData?>(null);
    }
    try {
      final res = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.videoShot,
        queryParameters: <String, Object?>{
          'bvid': bvid,
          'index': 1,
          if (cid > 0) 'cid': cid,
        },
        options: Options(
          headers: <String, String>{
            'referer': 'https://www.bilibili.com/video/$bvid',
          },
        ),
      );
      final body = res.data;
      if (body == null || body['code'] != 0) {
        return const ApiSuccess<OmniVideoShotData?>(null);
      }
      final data = body['data'] as Map<String, dynamic>?;
      if (data == null) return const ApiSuccess<OmniVideoShotData?>(null);
      final shot = OmniVideoShotData.fromJson(data);
      if (shot.images.isEmpty || shot.indexSeconds.isEmpty) {
        return const ApiSuccess<OmniVideoShotData?>(null);
      }
      return ApiSuccess<OmniVideoShotData?>(shot);
    } catch (_) {
      return const ApiSuccess<OmniVideoShotData?>(null);
    }
  }

  @override
  Future<ApiResult<OmniHighEnergyData?>> fetchHighEnergyCurve(int cid) async {
    if (cid <= 0) return const ApiSuccess<OmniHighEnergyData?>(null);
    try {
      final res = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.pbpDataUrl(cid),
      );
      final body = res.data;
      if (body == null) return const ApiSuccess<OmniHighEnergyData?>(null);
      final parsed = OmniHighEnergyData.fromJson(body);
      if (parsed.events.isEmpty) {
        return const ApiSuccess<OmniHighEnergyData?>(null);
      }
      return ApiSuccess<OmniHighEnergyData?>(parsed);
    } catch (_) {
      return const ApiSuccess<OmniHighEnergyData?>(null);
    }
  }

  @override
  Future<ApiResult<List<OmniVideoTag>>> fetchVideoTags({
    required String bvid,
    int aid = 0,
  }) async {
    if (bvid.isEmpty && aid <= 0) {
      return const ApiSuccess<List<OmniVideoTag>>(<OmniVideoTag>[]);
    }
    try {
      final res = await _client.dio.get<Map<String, dynamic>>(
        BiliEndpoints.videoTags,
        queryParameters: <String, Object?>{
          if (bvid.isNotEmpty) 'bvid': bvid,
          if (aid > 0) 'aid': aid,
        },
      );
      final body = res.data;
      if (body == null || body['code'] != 0) {
        return const ApiSuccess<List<OmniVideoTag>>(<OmniVideoTag>[]);
      }
      final raw = body['data'] as List<dynamic>? ?? const [];
      final tags = raw
          .whereType<Map<String, dynamic>>()
          .map(OmniVideoTag.fromJson)
          .where((t) => t.tagName.isNotEmpty)
          .toList(growable: false);
      return ApiSuccess<List<OmniVideoTag>>(tags);
    } catch (_) {
      return const ApiSuccess<List<OmniVideoTag>>(<OmniVideoTag>[]);
    }
  }

  @override
  Future<ApiResult<bool>> likeDanmaku({
    required int cid,
    required int dmid,
    int op = 1,
  }) async {
    if (cid <= 0 || dmid <= 0) {
      return const ApiFailure<bool>('无效的弹幕标识');
    }
    final csrf = _client.cookieStore.csrf;
    if (csrf.isEmpty) {
      return const ApiFailure<bool>('请先登录后再点赞弹幕', requiresLogin: true);
    }
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        BiliEndpoints.danmakuLike,
        data: <String, Object?>{
          'oid': cid,
          'dmid': dmid,
          'op': op,
          'platform': 'web_player',
          'csrf': csrf,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      final body = res.data;
      if (body == null || body['code'] != 0) {
        return ApiFailure<bool>(
          (body?['message'] ?? '弹幕点赞失败').toString(),
          code: (body?['code'] as num?)?.toInt(),
        );
      }
      return const ApiSuccess<bool>(true);
    } on DioException catch (e) {
      return ApiFailure<bool>(e.message ?? '弹幕点赞网络异常');
    } catch (e) {
      return ApiFailure<bool>('弹幕点赞异常: $e');
    }
  }
}
