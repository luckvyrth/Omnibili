import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../core/network/bili_endpoints.dart';
import '../../core/plugin_api/danmaku_filter.dart';
import 'danmaku_exporter.dart';

enum DanmakuExportFormat { none, xml, ass }

typedef FfmpegAvailabilityChecker = Future<bool> Function(String resolvedPath);

/// Lossless DASH video + audio downloader and FFmpeg muxer.
class DownloaderService {
  static const String defaultFfmpegPath = r'D:\FFmpeg\bin\ffmpeg.exe';

  final FfmpegAvailabilityChecker? ffmpegChecker;

  const DownloaderService({this.ffmpegChecker});

  /// Resolves the FFmpeg executable path, checking [configuredPath],
  /// executable-adjacent `ffmpeg`, [defaultFfmpegPath], and `ffmpeg` on PATH.
  static String resolveFfmpegPath(String configuredPath) {
    final trimmed = configuredPath.trim();
    if (trimmed.isNotEmpty && File(trimmed).existsSync()) {
      return trimmed;
    }
    try {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final sep = Platform.pathSeparator;
      final localName = Platform.isWindows ? 'ffmpeg.exe' : 'ffmpeg';
      final adjacent = '$exeDir$sep$localName';
      if (File(adjacent).existsSync()) {
        return adjacent;
      }
    } catch (_) {}
    if (File(defaultFfmpegPath).existsSync()) {
      return defaultFfmpegPath;
    }
    return trimmed.isEmpty ? 'ffmpeg' : trimmed;
  }

  /// Checks whether [resolvedPath] can execute `-version` before downloading.
  Future<bool> checkFfmpegAvailable(String resolvedPath) async {
    final checker = ffmpegChecker;
    if (checker != null) {
      return checker(resolvedPath);
    }
    try {
      final result = await Process.run(
        resolvedPath,
        const <String>['-version'],
        runInShell: false,
      ).timeout(const Duration(seconds: 5));
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Builds lossless stream-copy FFmpeg arguments.
  static List<String> buildMuxArgs({
    required String videoPath,
    required String audioPath,
    required String outputPath,
  }) {
    return <String>[
      '-y',
      '-i',
      videoPath,
      '-i',
      audioPath,
      '-c',
      'copy',
      outputPath,
    ];
  }

  static String sanitizeFileName(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return cleaned.isEmpty ? 'omnibili_video' : cleaned;
  }

  Future<String> downloadAndMux({
    required Dio dio,
    required String title,
    required String bvid,
    required int cid,
    required String videoUrl,
    String? audioUrl,
    required String outputDir,
    required String containerExt,
    required String ffmpegPath,
    DanmakuExportFormat danmakuFormat = DanmakuExportFormat.none,
    List<DanmakuItem> danmakuItems = const <DanmakuItem>[],
    CancelToken? cancelToken,
    void Function(String status, double progress)? onProgress,
  }) async {
    final needsMux = audioUrl != null && audioUrl.isNotEmpty;
    final resolvedFfmpeg = resolveFfmpegPath(ffmpegPath);
    if (needsMux) {
      onProgress?.call('正在检查 FFmpeg 环境...', 0.03);
      final ffmpegReady = await checkFfmpegAvailable(resolvedFfmpeg);
      if (!ffmpegReady) {
        throw StateError(
          '未检测到可用的 FFmpeg（$resolvedFfmpeg）。请先安装 FFmpeg，或在「插件中心 → 无损下载配置」中设置正确的 ffmpeg.exe 路径。',
        );
      }
    }

    final dir = Directory(outputDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final baseName = '${sanitizeFileName(title)}_$bvid';
    final sep = Platform.pathSeparator;
    final videoTmp = '${dir.path}$sep.${baseName}_video.m4s.tmp';
    final audioTmp = '${dir.path}$sep.${baseName}_audio.m4s.tmp';
    final ext = containerExt.startsWith('.')
        ? containerExt.substring(1)
        : containerExt;
    final outputPath = '${dir.path}$sep$baseName.$ext';

    const headers = <String, String>{
      'referer': BiliEndpoints.biliReferer,
      'user-agent': BiliEndpoints.pcUserAgent,
    };
    final downloadOptions = Options(
      headers: headers,
      receiveTimeout: Duration.zero,
      sendTimeout: const Duration(seconds: 30),
    );

    try {
      onProgress?.call('正在下载视频流...', 0.1);
      await dio.download(
        videoUrl,
        videoTmp,
        options: downloadOptions,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            onProgress?.call(
              '正在下载视频流 (${(received * 100 ~/ total)}%)...',
              0.1 + 0.55 * (received / total),
            );
          }
        },
      );

      if (needsMux) {
        onProgress?.call('正在下载音频流...', 0.68);
        await dio.download(
          audioUrl,
          audioTmp,
          options: downloadOptions,
          cancelToken: cancelToken,
          onReceiveProgress: (received, total) {
            if (total > 0) {
              onProgress?.call(
                '正在下载音频流 (${(received * 100 ~/ total)}%)...',
                0.68 + 0.2 * (received / total),
              );
            }
          },
        );

        onProgress?.call('正在调用 FFmpeg 无损混流...', 0.9);
        final result = await Process.run(
          resolvedFfmpeg,
          buildMuxArgs(
            videoPath: videoTmp,
            audioPath: audioTmp,
            outputPath: outputPath,
          ),
          runInShell: false,
        );
        if (result.exitCode != 0) {
          throw StateError('FFmpeg 混流失败 (${result.exitCode}): ${result.stderr}');
        }
      } else {
        final outFile = File(outputPath);
        if (await outFile.exists()) {
          await outFile.delete();
        }
        await File(videoTmp).rename(outputPath);
      }

      if (danmakuFormat != DanmakuExportFormat.none &&
          danmakuItems.isNotEmpty) {
        onProgress?.call('正在导出弹幕文件...', 0.96);
        if (danmakuFormat == DanmakuExportFormat.xml) {
          await File('${dir.path}$sep$baseName.xml')
              .writeAsString(DanmakuExporter.toXml(danmakuItems, cid: cid));
        } else {
          await File('${dir.path}$sep$baseName.ass')
              .writeAsString(DanmakuExporter.toAss(danmakuItems));
        }
      }

      onProgress?.call('下载并封装完成', 1.0);
      return outputPath;
    } finally {
      for (final tmp in <String>[videoTmp, audioTmp]) {
        final f = File(tmp);
        if (await f.exists()) {
          try {
            await f.delete();
          } catch (_) {}
        }
      }
    }
  }
}
