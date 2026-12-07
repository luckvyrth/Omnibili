import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/models/video_detail.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/player/omni_player_controller.dart';
import '../../core/plugin_api/danmaku_filter.dart';
import '../../core/plugin_api/module_context.dart';
import '../../core/plugin_api/omni_module.dart';
import '../../ui/theme/omni_theme.dart';
import '../../ui/widgets/bili_icons.dart';
import '../../ui/widgets/player/omni_cinema_control_bar.dart';
import '../../ui/widgets/glass/omni_glass.dart';
import '../../ui/widgets/omni_window_chrome.dart';
import '../../ui/widgets/settings/omni_settings_components.dart';
import 'downloader_service.dart';

/// Zero-intrusion lossless DASH downloader & FFmpeg muxer module.
class DownloaderModule extends OmniModule {
  static const String _configStorageKey = 'module_downloader_v1';

  final DownloaderService _service = DownloaderService();
  OmniModuleContext? _context;

  String _outputDir = '';
  String _ffmpegPath = DownloaderService.defaultFfmpegPath;
  String _containerExt = 'mp4';
  DanmakuExportFormat _danmakuFormat = DanmakuExportFormat.xml;

  @override
  String get id => 'com.omnibili.downloader';

  @override
  String get name => '无损下载';

  @override
  String get version => '1.0.0';

  @override
  String get description => '可选 AV1/HEVC/AVC 与 Hi-Res 音质，调用 FFmpeg 无损混流与导出弹幕';

  @override
  bool get hasSettingsPage => true;

  @override
  Future<void> onInit(OmniModuleContext context) async {
    _context = context;
    await _loadSettings(context);
    if (_outputDir.isEmpty) {
      try {
        final dlDir = await getDownloadsDirectory();
        if (dlDir != null) {
          _outputDir = '${dlDir.path}${Platform.pathSeparator}Omnibili';
        }
      } catch (_) {}
    }
  }

  Future<void> _loadSettings(OmniModuleContext context) async {
    final raw = await context.loadPersistedSetting(_configStorageKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _outputDir = (map['outputDir'] ?? _outputDir).toString();
      _ffmpegPath = (map['ffmpegPath'] ?? _ffmpegPath).toString();
      _containerExt = (map['containerExt'] ?? 'mp4').toString();
      _danmakuFormat = switch (map['danmakuFormat']) {
        'ass' => DanmakuExportFormat.ass,
        'none' => DanmakuExportFormat.none,
        _ => DanmakuExportFormat.xml,
      };
    } catch (_) {}
  }

  Future<void> _saveSettings() async {
    final ctx = _context;
    if (ctx == null) return;
    await ctx.savePersistedSetting(
      _configStorageKey,
      jsonEncode(<String, Object?>{
        'outputDir': _outputDir,
        'ffmpegPath': _ffmpegPath,
        'containerExt': _containerExt,
        'danmakuFormat': _danmakuFormat.name,
      }),
    );
  }

  @override
  Future<void> onDispose() async {
    _context = null;
  }

  @override
  Widget? buildPlayerControlAction(BuildContext context, VideoState state) {
    if (!state.hasVideo || _context == null) return null;
    return OmniCinemaIconButton(
      tooltip: '无损下载',
      icon: BiliSvg(
        'ui/arrow_download_down_line',
        size: 18,
        color: Colors.white.withValues(alpha: 0.92),
      ),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => _DownloadDialog(
          videoState: state,
          moduleContext: _context!,
          service: _service,
          defaultOutputDir: _outputDir,
          defaultFfmpegPath: _ffmpegPath,
          defaultContainer: _containerExt,
          defaultDanmakuFormat: _danmakuFormat,
        ),
      ),
    );
  }

  @override
  Widget? buildSettingsPage(BuildContext context) {
    return _DownloaderSettingsPage(
      outputDir: _outputDir,
      ffmpegPath: _ffmpegPath,
      containerExt: _containerExt,
      danmakuFormat: _danmakuFormat,
      onSave: ({
        required String outputDir,
        required String ffmpegPath,
        required String containerExt,
        required DanmakuExportFormat danmakuFormat,
      }) async {
        _outputDir = outputDir;
        _ffmpegPath = ffmpegPath;
        _containerExt = containerExt;
        _danmakuFormat = danmakuFormat;
        await _saveSettings();
      },
    );
  }
}

class _DownloadDialog extends StatefulWidget {
  final VideoState videoState;
  final OmniModuleContext moduleContext;
  final DownloaderService service;
  final String defaultOutputDir;
  final String defaultFfmpegPath;
  final String defaultContainer;
  final DanmakuExportFormat defaultDanmakuFormat;

  const _DownloadDialog({
    required this.videoState,
    required this.moduleContext,
    required this.service,
    required this.defaultOutputDir,
    required this.defaultFfmpegPath,
    required this.defaultContainer,
    required this.defaultDanmakuFormat,
  });

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  bool _loadingStreams = true;
  bool _downloading = false;
  CancelToken? _cancelToken;
  String? _error;
  String _statusText = '正在解析可用音画流...';
  double _progress = 0.0;

  OmniPlayUrlData? _playUrl;
  DashMediaStream? _selectedVideo;
  DashMediaStream? _selectedAudio;
  late String _container;
  late DanmakuExportFormat _danmakuFormat;

  @override
  void initState() {
    super.initState();
    _container = widget.defaultContainer;
    _danmakuFormat = widget.defaultDanmakuFormat;
    _loadStreams();
  }

  @override
  void dispose() {
    if (_cancelToken != null && !_cancelToken!.isCancelled) {
      _cancelToken!.cancel('下载窗口已关闭');
    }
    super.dispose();
  }

  Future<void> _loadStreams() async {
    final api = widget.moduleContext.apiService;
    if (api == null) {
      setState(() {
        _loadingStreams = false;
        _error = 'API 服务不可用';
      });
      return;
    }

    final res = await api.fetchPlayUrl(
      bvid: widget.videoState.bvid,
      cid: widget.videoState.cid,
      qn: 120,
    );
    if (!mounted) return;

    switch (res) {
      case ApiFailure<OmniPlayUrlData>(:final message):
        setState(() {
          _loadingStreams = false;
          _error = message;
        });
      case ApiSuccess<OmniPlayUrlData>(:final data):
        setState(() {
          _loadingStreams = false;
          _playUrl = data;
          _selectedVideo = data.pickVideoStream(null);
          _selectedAudio = data.pickBestAudioStream();
        });
    }
  }

  Future<void> _startDownload() async {
    final api = widget.moduleContext.apiService;
    final dio = widget.moduleContext.externalDio;
    final video = _selectedVideo;
    if (api == null || dio == null || video == null) return;

    final cancelToken = CancelToken();
    _cancelToken = cancelToken;
    setState(() {
      _downloading = true;
      _error = null;
      _progress = 0.05;
      _statusText = '正在优选 CDN 节点...';
    });

    try {
      final videoUrl = await api.selectOptimalCdnUrl(
        baseUrl: video.baseUrl,
        backupUrls: video.backupUrls,
      );
      String? audioUrl;
      if (_selectedAudio != null) {
        audioUrl = await api.selectOptimalCdnUrl(
          baseUrl: _selectedAudio!.baseUrl,
          backupUrls: _selectedAudio!.backupUrls,
        );
      }

      List<DanmakuItem> danmaku = const <DanmakuItem>[];
      if (_danmakuFormat != DanmakuExportFormat.none) {
        final dmRes = await api.fetchDanmaku(widget.videoState.cid);
        if (dmRes is ApiSuccess<List<DanmakuItem>>) {
          danmaku = dmRes.data;
        }
      }

      final outputDir = widget.defaultOutputDir.isEmpty
          ? Directory.current.path
          : widget.defaultOutputDir;

      final savedPath = await widget.service.downloadAndMux(
        dio: dio,
        title: widget.videoState.title,
        bvid: widget.videoState.bvid,
        cid: widget.videoState.cid,
        videoUrl: videoUrl,
        audioUrl: audioUrl,
        outputDir: outputDir,
        containerExt: _container,
        ffmpegPath: widget.defaultFfmpegPath,
        danmakuFormat: _danmakuFormat,
        danmakuItems: danmaku,
        cancelToken: cancelToken,
        onProgress: (status, progress) {
          if (!mounted) return;
          setState(() {
            _statusText = status;
            _progress = progress;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _cancelToken = null;
        _statusText = '已保存至: $savedPath';
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _cancelToken = null;
        if (e.type == DioExceptionType.cancel) {
          _statusText = '已取消下载';
          _progress = 0.0;
        } else {
          _error = e.message ?? e.toString();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _cancelToken = null;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('无损音画分离下载'),
      content: SizedBox(
        width: 440,
        child: _loadingStreams
            ? const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()),
              )
            : _error != null && _playUrl == null
                ? Text(_error!)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_playUrl != null && _playUrl!.videoStreams.isNotEmpty)
                        DropdownButtonFormField<DashMediaStream>(
                          initialValue: _selectedVideo,
                          decoration: const InputDecoration(
                            labelText: '视频流 (清晰度 & 编码)',
                            border: OutlineInputBorder(),
                          ),
                          items: _playUrl!.videoStreams
                              .map(
                                (s) => DropdownMenuItem<DashMediaStream>(
                                  value: s,
                                  child: Text(
                                    '${_playUrl!.qualityLabelFor(s.id)} · ${s.codecs} · ${(s.bandwidth / 1000).round()}kbps',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _downloading
                              ? null
                              : (v) => setState(() => _selectedVideo = v),
                        ),
                      const SizedBox(height: 12),
                      if (_playUrl != null && _playUrl!.audioStreams.isNotEmpty)
                        DropdownButtonFormField<DashMediaStream>(
                          initialValue: _selectedAudio,
                          decoration: const InputDecoration(
                            labelText: '音频流 (音质)',
                            border: OutlineInputBorder(),
                          ),
                          items: _playUrl!.audioStreams
                              .map(
                                (s) => DropdownMenuItem<DashMediaStream>(
                                  value: s,
                                  child: Text(
                                    'ID:${s.id} · ${s.codecs} · ${(s.bandwidth / 1000).round()}kbps',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _downloading
                              ? null
                              : (v) => setState(() => _selectedAudio = v),
                        ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _container,
                              decoration: const InputDecoration(
                                labelText: '封装格式',
                                border: OutlineInputBorder(),
                              ),
                              items: const [
                                DropdownMenuItem(value: 'mp4', child: Text('.mp4')),
                                DropdownMenuItem(value: 'mkv', child: Text('.mkv')),
                              ],
                              onChanged: _downloading
                                  ? null
                                  : (v) {
                                      if (v != null) {
                                        setState(() => _container = v);
                                      }
                                    },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<DanmakuExportFormat>(
                              initialValue: _danmakuFormat,
                              decoration: const InputDecoration(
                                labelText: '弹幕导出',
                                border: OutlineInputBorder(),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: DanmakuExportFormat.none,
                                  child: Text('不导出'),
                                ),
                                DropdownMenuItem(
                                  value: DanmakuExportFormat.xml,
                                  child: Text('XML 弹幕'),
                                ),
                                DropdownMenuItem(
                                  value: DanmakuExportFormat.ass,
                                  child: Text('ASS 字幕'),
                                ),
                              ],
                              onChanged: _downloading
                                  ? null
                                  : (v) {
                                      if (v != null) {
                                        setState(() => _danmakuFormat = v);
                                      }
                                    },
                            ),
                          ),
                        ],
                      ),
                      if (_downloading || _progress > 0) ...[
                        const SizedBox(height: 14),
                        LinearProgressIndicator(value: _progress),
                        const SizedBox(height: 6),
                        Text(_statusText, style: Theme.of(context).textTheme.bodySmall),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
      ),
      actions: [
        TextButton(
          onPressed: _downloading
              ? () {
                  if (_cancelToken != null && !_cancelToken!.isCancelled) {
                    _cancelToken!.cancel('用户取消下载');
                  }
                }
              : () => Navigator.of(context).pop(),
          child: Text(_downloading ? '取消下载' : '关闭'),
        ),
        FilledButton(
          onPressed: _loadingStreams || _downloading || _selectedVideo == null
              ? null
              : _startDownload,
          child: const Text('开始下载并混流'),
        ),
      ],
    );
  }
}

class _DownloaderSettingsPage extends StatefulWidget {
  final String outputDir;
  final String ffmpegPath;
  final String containerExt;
  final DanmakuExportFormat danmakuFormat;
  final Future<void> Function({
    required String outputDir,
    required String ffmpegPath,
    required String containerExt,
    required DanmakuExportFormat danmakuFormat,
  }) onSave;

  const _DownloaderSettingsPage({
    required this.outputDir,
    required this.ffmpegPath,
    required this.containerExt,
    required this.danmakuFormat,
    required this.onSave,
  });

  @override
  State<_DownloaderSettingsPage> createState() =>
      _DownloaderSettingsPageState();
}

class _DownloaderSettingsPageState extends State<_DownloaderSettingsPage> {
  late final TextEditingController _dirController;
  late final TextEditingController _ffmpegController;
  late String _containerExt;
  late DanmakuExportFormat _danmakuFormat;

  @override
  void initState() {
    super.initState();
    _dirController = TextEditingController(text: widget.outputDir);
    _ffmpegController = TextEditingController(text: widget.ffmpegPath);
    _containerExt = widget.containerExt;
    _danmakuFormat = widget.danmakuFormat;
  }

  @override
  void dispose() {
    _dirController.dispose();
    _ffmpegController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: OmniAmbientBackdrop(
        subtle: true,
        child: Column(
          children: [
            OmniWindowTitleBar(
              useGlass: true,
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              borderRadius: BorderRadius.circular(20),
              boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
              leading: OmniBackButton(
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              center: Text(
                '无损下载器设置',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: FilledButton(
                onPressed: () async {
                  await widget.onSave(
                    outputDir: _dirController.text.trim(),
                    ffmpegPath: _ffmpegController.text.trim(),
                    containerExt: _containerExt,
                    danmakuFormat: _danmakuFormat,
                  );
                  if (context.mounted) Navigator.of(context).pop();
                },
                child: const Text('保存'),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      OmniSettingsSectionCard(
                        title: '输出与转码参数',
                        iconSvg: 'ui/arrow_download_down_line',
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                TextField(
                                  controller: _dirController,
                                  decoration: const InputDecoration(
                                    labelText: '下载输出目录',
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _ffmpegController,
                                  decoration: const InputDecoration(
                                    labelText: 'FFmpeg 可执行文件路径',
                                    hintText: DownloaderService.defaultFfmpegPath,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  initialValue: _containerExt,
                                  decoration: const InputDecoration(
                                    labelText: '默认封装格式',
                                  ),
                                  items: const [
                                    DropdownMenuItem(value: 'mp4', child: Text('.mp4')),
                                    DropdownMenuItem(value: 'mkv', child: Text('.mkv')),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) setState(() => _containerExt = v);
                                  },
                                ),
                                const SizedBox(height: 12),
                                DropdownButtonFormField<DanmakuExportFormat>(
                                  initialValue: _danmakuFormat,
                                  decoration: const InputDecoration(
                                    labelText: '默认弹幕导出格式',
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: DanmakuExportFormat.none,
                                      child: Text('不导出'),
                                    ),
                                    DropdownMenuItem(
                                      value: DanmakuExportFormat.xml,
                                      child: Text('XML 弹幕'),
                                    ),
                                    DropdownMenuItem(
                                      value: DanmakuExportFormat.ass,
                                      child: Text('ASS 字幕'),
                                    ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) setState(() => _danmakuFormat = v);
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
