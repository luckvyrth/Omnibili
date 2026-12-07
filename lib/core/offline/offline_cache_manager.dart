import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../modules/downloader/downloader_service.dart';
import '../models/video_detail.dart';
import '../models/video_item.dart';
import '../network/bili_api_service.dart';
import '../plugin_api/danmaku_filter.dart';
import '../storage/key_value_storage.dart';

enum OfflineTaskStatus {
  queued,
  downloading,
  muxing,
  completed,
  failed,
  cancelled,
}

/// Persistent offline download / cached playback task.
class OfflineCacheTask {
  final String id;
  final String bvid;
  final int cid;
  final String title;
  final String authorName;
  final String coverUrl;
  final int durationSeconds;
  final OfflineTaskStatus status;
  final double progress;
  final String statusText;
  final String videoPath;
  final String danmakuXmlPath;
  final String subtitlePath;
  final String errorMessage;
  final int createdAt;

  const OfflineCacheTask({
    required this.id,
    required this.bvid,
    this.cid = 0,
    required this.title,
    this.authorName = '',
    this.coverUrl = '',
    this.durationSeconds = 0,
    this.status = OfflineTaskStatus.queued,
    this.progress = 0.0,
    this.statusText = '等待下载',
    this.videoPath = '',
    this.danmakuXmlPath = '',
    this.subtitlePath = '',
    this.errorMessage = '',
    this.createdAt = 0,
  });

  bool get isCompleted =>
      status == OfflineTaskStatus.completed && videoPath.isNotEmpty;

  OfflineCacheTask copyWith({
    int? cid,
    OfflineTaskStatus? status,
    double? progress,
    String? statusText,
    String? videoPath,
    String? danmakuXmlPath,
    String? subtitlePath,
    String? errorMessage,
  }) {
    return OfflineCacheTask(
      id: id,
      bvid: bvid,
      cid: cid ?? this.cid,
      title: title,
      authorName: authorName,
      coverUrl: coverUrl,
      durationSeconds: durationSeconds,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      statusText: statusText ?? this.statusText,
      videoPath: videoPath ?? this.videoPath,
      danmakuXmlPath: danmakuXmlPath ?? this.danmakuXmlPath,
      subtitlePath: subtitlePath ?? this.subtitlePath,
      errorMessage: errorMessage ?? this.errorMessage,
      createdAt: createdAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'bvid': bvid,
        'cid': cid,
        'title': title,
        'authorName': authorName,
        'coverUrl': coverUrl,
        'durationSeconds': durationSeconds,
        'status': status.name,
        'progress': progress,
        'statusText': statusText,
        'videoPath': videoPath,
        'danmakuXmlPath': danmakuXmlPath,
        'subtitlePath': subtitlePath,
        'errorMessage': errorMessage,
        'createdAt': createdAt,
      };

  factory OfflineCacheTask.fromJson(Map<String, dynamic> json) {
    final statusName = (json['status'] ?? 'queued').toString();
    final status = OfflineTaskStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => OfflineTaskStatus.queued,
    );
    return OfflineCacheTask(
      id: (json['id'] ?? '').toString(),
      bvid: (json['bvid'] ?? '').toString(),
      cid: (json['cid'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? '').toString(),
      authorName: (json['authorName'] ?? '').toString(),
      coverUrl: (json['coverUrl'] ?? '').toString(),
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      status: status,
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      statusText: (json['statusText'] ?? '').toString(),
      videoPath: (json['videoPath'] ?? '').toString(),
      danmakuXmlPath: (json['danmakuXmlPath'] ?? '').toString(),
      subtitlePath: (json['subtitlePath'] ?? '').toString(),
      errorMessage: (json['errorMessage'] ?? '').toString(),
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Multi-task persistent offline cache queue and local playback library.
class OfflineCacheManager extends ChangeNotifier {
  static const String storageKey = 'omni_offline_cache_v1';
  static const int maxConcurrent = 2;

  final KeyValueStorage storage;
  final BiliApiService apiService;
  final Dio _dio;
  final bool _ownsDio;
  final DownloaderService _downloader;
  final Future<String> Function()? outputDirResolver;

  final List<OfflineCacheTask> _tasks = <OfflineCacheTask>[];
  final Map<String, CancelToken> _cancelTokens = <String, CancelToken>{};
  int _activeWorkers = 0;
  bool _initialized = false;
  bool _disposed = false;

  OfflineCacheManager({
    required this.storage,
    required this.apiService,
    Dio? dio,
    DownloaderService? downloaderService,
    this.outputDirResolver,
  })  : _dio = dio ?? Dio(),
        _ownsDio = dio == null,
        _downloader = downloaderService ?? const DownloaderService();

  List<OfflineCacheTask> get tasks => List<OfflineCacheTask>.unmodifiable(_tasks);
  List<OfflineCacheTask> get completedTasks => _tasks
      .where((t) => t.status == OfflineTaskStatus.completed)
      .toList(growable: false);
  List<OfflineCacheTask> get activeOrPendingTasks => _tasks
      .where((t) => t.status != OfflineTaskStatus.completed)
      .toList(growable: false);

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final raw = await storage.readString(storageKey);
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _tasks.clear();
          for (final item in decoded.whereType<Map<String, dynamic>>()) {
            var task = OfflineCacheTask.fromJson(item);
            if (task.status == OfflineTaskStatus.downloading ||
                task.status == OfflineTaskStatus.muxing) {
              task = task.copyWith(
                status: OfflineTaskStatus.failed,
                statusText: '下载被中断，可点击重试',
                errorMessage: '应用退出导致任务中断',
              );
            }
            if (task.id.isNotEmpty && task.bvid.isNotEmpty) {
              _tasks.add(task);
            }
          }
        }
      } catch (_) {}
    }
    _safeNotify();
  }

  Future<void> _persist() async {
    await storage.writeString(
      storageKey,
      jsonEncode(_tasks.map((t) => t.toJson()).toList(growable: false)),
    );
  }

  Future<OfflineCacheTask> enqueue(
    OmniVideoItem item, {
    int qn = 80,
    bool autoStart = true,
  }) async {
    await init();
    final existingIdx = _tasks.indexWhere((t) => t.bvid == item.bvid);
    if (existingIdx >= 0 &&
        _tasks[existingIdx].status == OfflineTaskStatus.completed) {
      return _tasks[existingIdx];
    }
    final task = OfflineCacheTask(
      id: '${item.bvid}_${DateTime.now().millisecondsSinceEpoch}',
      bvid: item.bvid,
      cid: item.cid,
      title: item.title,
      authorName: item.authorName,
      coverUrl: item.coverUrl,
      durationSeconds: item.durationSeconds,
      status: OfflineTaskStatus.queued,
      progress: 0.0,
      statusText: '排队中...',
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    if (existingIdx >= 0) {
      _tasks[existingIdx] = task;
    } else {
      _tasks.insert(0, task);
    }
    _safeNotify();
    await _persist();
    if (autoStart) {
      _pumpQueue(qn: qn);
    }
    return task;
  }

  Future<void> addCompletedEntry(OfflineCacheTask task) async {
    await init();
    _tasks.removeWhere((t) => t.id == task.id || t.bvid == task.bvid);
    _tasks.insert(0, task);
    _safeNotify();
    await _persist();
  }

  Future<void> retryTask(String id, {int qn = 80}) async {
    final idx = _tasks.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    _tasks[idx] = _tasks[idx].copyWith(
      status: OfflineTaskStatus.queued,
      progress: 0.0,
      statusText: '等待重试...',
      errorMessage: '',
    );
    _safeNotify();
    await _persist();
    _pumpQueue(qn: qn);
  }

  Future<void> removeTask(String id, {bool deleteFiles = false}) async {
    final token = _cancelTokens.remove(id);
    if (token != null && !token.isCancelled) {
      token.cancel('离线任务已移除');
    }
    final idx = _tasks.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    final removed = _tasks.removeAt(idx);
    _safeNotify();
    await _persist();
    if (deleteFiles) {
      for (final p in <String>[
        removed.videoPath,
        removed.danmakuXmlPath,
        removed.subtitlePath,
      ]) {
        if (p.isNotEmpty) {
          final f = File(p);
          if (await f.exists()) {
            try {
              await f.delete();
            } catch (_) {}
          }
        }
      }
    }
  }

  void _pumpQueue({int qn = 80}) {
    while (_activeWorkers < maxConcurrent) {
      final nextIdx =
          _tasks.indexWhere((t) => t.status == OfflineTaskStatus.queued);
      if (nextIdx < 0) break;
      final taskId = _tasks[nextIdx].id;
      _activeWorkers++;
      unawaited(_runTask(taskId, qn: qn));
    }
  }

  Future<String> _resolveOutputDir() async {
    if (outputDirResolver != null) return outputDirResolver!();
    final docs = await getApplicationDocumentsDirectory();
    final sep = Platform.pathSeparator;
    final dir = Directory('${docs.path}${sep}Omnibili${sep}OfflineCache');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  void _updateTask(String id, OfflineCacheTask Function(OfflineCacheTask) fn) {
    final idx = _tasks.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    _tasks[idx] = fn(_tasks[idx]);
    _safeNotify();
  }

  Future<void> _runTask(String id, {int qn = 80}) async {
    try {
      final idx = _tasks.indexWhere((t) => t.id == id);
      if (idx < 0) return;
      var task = _tasks[idx];
      _updateTask(
        id,
        (t) => t.copyWith(
          status: OfflineTaskStatus.downloading,
          statusText: '获取视频信息...',
          progress: 0.05,
        ),
      );

      var cid = task.cid;
      if (cid <= 0) {
        final detailRes = await apiService.fetchVideoDetail(task.bvid);
        if (detailRes is ApiSuccess<OmniVideoDetail>) {
          cid = detailRes.data.cid;
        }
      }
      if (cid <= 0) {
        throw StateError('无法解析视频 CID');
      }

      final playRes = await apiService.fetchPlayUrl(
        bvid: task.bvid,
        cid: cid,
        qn: qn,
      );
      if (playRes is! ApiSuccess<OmniPlayUrlData>) {
        final msg = playRes is ApiFailure<OmniPlayUrlData>
            ? playRes.message
            : '获取播放地址失败';
        throw StateError(msg);
      }

      final videoStream = playRes.data.pickVideoStream(qn);
      final audioStream = playRes.data.pickBestAudioStream();
      final cdnResolved = await Future.wait<String?>(<Future<String?>>[
        if (videoStream != null)
          apiService.selectOptimalCdnUrl(
            baseUrl: videoStream.baseUrl,
            backupUrls: videoStream.backupUrls,
          )
        else
          Future<String?>.value(playRes.data.durlFallbackUrl),
        if (audioStream != null)
          apiService.selectOptimalCdnUrl(
            baseUrl: audioStream.baseUrl,
            backupUrls: audioStream.backupUrls,
          )
        else
          Future<String?>.value(null),
      ]);
      final videoUrl = cdnResolved[0] ?? playRes.data.durlFallbackUrl;
      final audioUrl = cdnResolved[1];
      if (videoUrl.isEmpty) {
        throw StateError('未获取到可用视频流');
      }

      var configuredFfmpegPath = '';
      final dlCfgRaw = await storage.readString('module_downloader_v1');
      if (dlCfgRaw != null && dlCfgRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(dlCfgRaw);
          if (decoded is Map<String, dynamic>) {
            configuredFfmpegPath = (decoded['ffmpegPath'] ?? '').toString();
          }
        } catch (_) {}
      }

      List<DanmakuItem> danmakuItems = const <DanmakuItem>[];
      final dmRes = await apiService.fetchDanmaku(cid);
      if (dmRes is ApiSuccess<List<DanmakuItem>>) {
        danmakuItems = dmRes.data;
      }

      if (_disposed || _tasks.every((t) => t.id != id)) return;
      final cancelToken = CancelToken();
      _cancelTokens[id] = cancelToken;

      final outDir = await _resolveOutputDir();
      final outPath = await _downloader.downloadAndMux(
        dio: _dio,
        title: task.title,
        bvid: task.bvid,
        cid: cid,
        videoUrl: videoUrl,
        audioUrl: audioUrl,
        outputDir: outDir,
        containerExt: 'mp4',
        ffmpegPath: configuredFfmpegPath,
        danmakuFormat: DanmakuExportFormat.xml,
        danmakuItems: danmakuItems,
        cancelToken: cancelToken,
        onProgress: (statusText, progress) {
          _updateTask(
            id,
            (t) => t.copyWith(
              status: progress >= 0.88
                  ? OfflineTaskStatus.muxing
                  : OfflineTaskStatus.downloading,
              statusText: statusText,
              progress: progress,
            ),
          );
        },
      );

      final baseName = '${DownloaderService.sanitizeFileName(task.title)}_${task.bvid}';
      final xmlFile =
          File('$outDir${Platform.pathSeparator}$baseName.xml');
      final xmlExists = await xmlFile.exists();
      _updateTask(
        id,
        (t) => t.copyWith(
          cid: cid,
          status: OfflineTaskStatus.completed,
          progress: 1.0,
          statusText: '已缓存到本地',
          videoPath: outPath,
          danmakuXmlPath: xmlExists ? xmlFile.path : '',
        ),
      );
    } on DioException catch (e) {
      if (e.type != DioExceptionType.cancel) {
        _updateTask(
          id,
          (t) => t.copyWith(
            status: OfflineTaskStatus.failed,
            statusText: '缓存失败',
            errorMessage: e.message ?? e.toString(),
          ),
        );
      }
    } catch (e) {
      _updateTask(
        id,
        (t) => t.copyWith(
          status: OfflineTaskStatus.failed,
          statusText: '缓存失败',
          errorMessage: e.toString(),
        ),
      );
    } finally {
      _cancelTokens.remove(id);
      _activeWorkers--;
      if (!_disposed) {
        await _persist();
        _pumpQueue(qn: qn);
      }
    }
  }

  /// Parses locally saved Bilibili XML danmaku offline without network.
  static Future<List<DanmakuItem>> loadLocalDanmakuXml(String xmlPath) async {
    if (xmlPath.isEmpty) return const <DanmakuItem>[];
    final file = File(xmlPath);
    if (!await file.exists()) return const <DanmakuItem>[];
    try {
      final raw = await file.readAsString();
      final items = <DanmakuItem>[];
      final reg = RegExp(r'<d\s+p="([^"]+)">([^<]*)</d>');
      for (final m in reg.allMatches(raw)) {
        final parts = (m.group(1) ?? '').split(',');
        if (parts.length < 4) continue;
        final timeSec = double.tryParse(parts[0]) ?? 0.0;
        final mode = int.tryParse(parts[1]) ?? 1;
        final color = int.tryParse(parts[3]) ?? 0xFFFFFF;
        final midHash = parts.length > 6 ? parts[6] : '';
        final text = (m.group(2) ?? '')
            .replaceAll('&amp;', '&')
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&quot;', '"')
            .replaceAll('&apos;', "'")
            .trim();
        if (text.isNotEmpty) {
          items.add(
            DanmakuItem(
              text: text,
              timeSeconds: timeSec,
              color: 0xFF000000 | color,
              mode: mode,
              midHash: midHash,
            ),
          );
        }
      }
      items.sort((a, b) => a.timeSeconds.compareTo(b.timeSeconds));
      return items;
    } catch (_) {
      return const <DanmakuItem>[];
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final token in _cancelTokens.values) {
      if (!token.isCancelled) {
        token.cancel('离线管理器已释放');
      }
    }
    _cancelTokens.clear();
    if (_ownsDio) {
      _dio.close(force: true);
    }
    super.dispose();
  }
}
