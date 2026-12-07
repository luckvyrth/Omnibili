import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bus/omni_event_bus.dart';
import '../../core/models/video_interaction.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/player/omni_player_controller.dart';
import '../../core/plugin_api/module_context.dart';
import '../../core/plugin_api/omni_module.dart';
import '../../ui/theme/omni_theme.dart';
import '../../ui/widgets/bili_icons.dart';
import '../../ui/widgets/glass/omni_glass.dart';
import '../../ui/widgets/omni_window_chrome.dart';
import '../../ui/widgets/settings/omni_settings_components.dart';
import 'local_sponsor_analyzer.dart';
import 'sponsor_block_service.dart';
import 'sponsor_segment.dart';
import 'sponsor_source_config.dart';

/// Active auto-skip undo notice shown briefly inside the 34px bottom control bar.
class SponsorUndoNotice {
  final SponsorSegment segment;
  final Duration previousPosition;
  final DateTime createdAt;
  final DateTime expiresAt;

  const SponsorUndoNotice({
    required this.segment,
    required this.previousPosition,
    required this.createdAt,
    required this.expiresAt,
  });
}

/// Zero-intrusion SponsorBlock module (`com.omnibili.sponsor_block`) combining
/// a built-in multi-signal local analyzer with Cookie-less community sources.
class SponsorBlockModule extends OmniModule {
  static const String _configStorageKeyV2 = 'module_sponsor_block_v2';
  static const String _legacyConfigStorageKeyV1 = 'module_sponsor_block_v1';
  static const Duration undoDisplayDuration = Duration(seconds: 5);

  static const List<String> allCategories = <String>[
    'sponsor',
    'selfpromo',
    'interaction',
    'intro',
    'outro',
    'filler',
  ];

  static final List<SponsorSourceConfig> defaultSources = <SponsorSourceConfig>[
    const SponsorSourceConfig(
      id: 'builtin_bsb_prts',
      name: 'BilibiliSponsorBlock 主站',
      baseUrl: SponsorBlockService.defaultServerUrl,
      builtIn: true,
    ),
    const SponsorSourceConfig(
      id: 'builtin_bsb_mirror',
      name: 'BilibiliSponsorBlock 镜像站',
      baseUrl: SponsorBlockService.mirrorServerUrl,
      builtIn: true,
    ),
  ];

  final SponsorBlockService? _injectedService;
  late SponsorBlockService _service;
  Dio? _ownedCookielessDio;
  OmniModuleContext? _context;
  StreamSubscription<VideoLoadedEvent>? _videoSub;
  StreamSubscription<VideoDanmakuLoadedEvent>? _danmakuSub;
  StreamSubscription<VideoChaptersLoadedEvent>? _chaptersSub;
  StreamSubscription<PlaybackPositionEvent>? _posSub;
  Timer? _undoDismissTimer;

  final ValueNotifier<int> _revision = ValueNotifier<int>(0);
  final Set<String> _skippedUuids = <String>{};
  final Set<String> _undoneUuids = <String>{};
  final Set<String> _disabledUuids = <String>{};

  bool _autoSkip = true;
  bool _autoSkipSuspect = false;
  bool _enableLocalAnalyzer = true;
  List<SponsorSourceConfig> _sources = List<SponsorSourceConfig>.from(defaultSources);
  Set<String> _enabledCategories = <String>{
    'sponsor',
    'selfpromo',
    'intro',
    'outro',
  };

  String _activeVideoKey = '';
  double _activeDurationSeconds = 0;
  List<SponsorSegment> _communitySegments = const <SponsorSegment>[];
  List<SponsorSegment> _danmakuSegments = const <SponsorSegment>[];
  List<SponsorSegment> _commentSegments = const <SponsorSegment>[];
  List<SponsorSegment> _chapterSegments = const <SponsorSegment>[];
  List<SponsorSegment> _segments = const <SponsorSegment>[];

  SponsorUndoNotice? _activeUndoNotice;
  bool _quickBarOpen = false;
  int _totalSkippedCount = 0;

  SponsorBlockModule({SponsorBlockService? service})
      : _injectedService = service;

  @override
  String get id => 'com.omnibili.sponsor_block';

  @override
  String get name => '空降助手';

  @override
  String get version => '2.0.0';

  @override
  String get description => '内置本地弹幕热评识别与社区空降源，自动标注并跳过商业恰饭与片头片尾';

  @override
  bool get hasSettingsPage => true;

  bool get autoSkip => _autoSkip;
  bool get autoSkipSuspect => _autoSkipSuspect;
  bool get enableLocalAnalyzer => _enableLocalAnalyzer;
  String get serverUrl =>
      _sources.isNotEmpty ? _sources.first.baseUrl : SponsorBlockService.defaultServerUrl;
  List<SponsorSourceConfig> get sources => List<SponsorSourceConfig>.unmodifiable(_sources);
  List<SponsorSegment> get currentSegments => _segments;
  Set<String> get enabledCategories => Set<String>.unmodifiable(_enabledCategories);
  int get totalSkippedCount => _totalSkippedCount;
  ValueListenable<int> get segmentsRevision => _revision;
  SponsorUndoNotice? get activeUndoNotice => _activeUndoNotice;
  bool get quickBarOpen => _quickBarOpen;
  bool get hasVisibleBottomBar => _activeUndoNotice != null || _quickBarOpen;

  bool isSegmentDisabled(String uuid) => _disabledUuids.contains(uuid);

  SponsorSourceHealth healthFor(String sourceId) => _service.healthFor(sourceId);

  List<SponsorSegment> get activeVisibleSegments => _segments
      .where(
        (s) =>
            _enabledCategories.contains(s.category) &&
            !_disabledUuids.contains(s.uuid),
      )
      .toList(growable: false);

  @override
  Future<void> onInit(OmniModuleContext context) async {
    _context = context;
    if (_injectedService != null) {
      _service = _injectedService;
    } else {
      final isolatedDio = SponsorBlockService.createCookielessDio();
      _ownedCookielessDio = isolatedDio;
      _service = SponsorBlockService(dio: isolatedDio);
    }

    await _loadSettings(context);

    _videoSub = context.eventBus.on<VideoLoadedEvent>().listen((event) {
      unawaited(
        loadSegmentsFor(
          bvid: event.bvid,
          cid: event.cid,
          aid: event.aid,
          durationSeconds: event.duration.inMilliseconds / 1000.0,
        ),
      );
    });
    _danmakuSub = context.eventBus.on<VideoDanmakuLoadedEvent>().listen((event) {
      if (!_enableLocalAnalyzer) return;
      if (_activeVideoKey != '${event.bvid}:${event.cid}') return;
      _danmakuSegments = LocalSponsorAnalyzer.analyzeDanmaku(
        event.items,
        durationSeconds: _activeDurationSeconds,
      );
      _rebuildMergedSegments();
    });
    _chaptersSub = context.eventBus.on<VideoChaptersLoadedEvent>().listen((event) {
      if (!_enableLocalAnalyzer) return;
      if (_activeVideoKey != '${event.bvid}:${event.cid}') return;
      _chapterSegments = LocalSponsorAnalyzer.analyzeChapters(
        event.chapters,
        durationSeconds: _activeDurationSeconds,
      );
      _rebuildMergedSegments();
    });
    _posSub = context.eventBus.on<PlaybackPositionEvent>().listen((event) {
      unawaited(handlePosition(event.position));
    });
  }

  Future<void> _loadSettings(OmniModuleContext context) async {
    final rawV2 = await context.loadPersistedSetting(_configStorageKeyV2);
    if (rawV2 != null && rawV2.isNotEmpty) {
      try {
        final map = jsonDecode(rawV2) as Map<String, dynamic>;
        _autoSkip = map['autoSkip'] != false;
        _autoSkipSuspect = map['autoSkipSuspect'] == true;
        _enableLocalAnalyzer = map['enableLocalAnalyzer'] != false;
        final cats = map['categories'];
        if (cats is List) {
          _enabledCategories = cats.map((e) => e.toString()).toSet();
        }
        final rawSources = map['sources'];
        if (rawSources is List && rawSources.isNotEmpty) {
          final parsed = rawSources
              .whereType<Map<String, dynamic>>()
              .map(SponsorSourceConfig.fromJson)
              .where((s) => s.baseUrl.isNotEmpty)
              .toList();
          if (parsed.isNotEmpty) {
            final hasDeadBuiltIn = parsed.any(
              (s) =>
                  s.id == 'builtin_bsbsb' ||
                  (s.builtIn && s.baseUrl.contains('bsbsb.top')),
            );
            if (hasDeadBuiltIn) {
              final customSources = parsed
                  .where(
                    (s) =>
                        !s.builtIn &&
                        s.id != 'builtin_bsbsb' &&
                        !s.baseUrl.contains('bsbsb.top'),
                  )
                  .toList();
              _sources = <SponsorSourceConfig>[
                ...defaultSources,
                ...customSources,
              ];
              unawaited(_saveSettings());
            } else {
              _sources = parsed;
            }
          }
        }
        return;
      } catch (_) {}
    }

    // Graceful migration from v1 config if present.
    final rawV1 = await context.loadPersistedSetting(_legacyConfigStorageKeyV1);
    if (rawV1 == null || rawV1.isEmpty) return;
    try {
      final map = jsonDecode(rawV1) as Map<String, dynamic>;
      _autoSkip = map['autoSkip'] != false;
      final url = (map['serverUrl'] ?? '').toString().trim();
      if (url.isNotEmpty && !url.contains('bsbsb.top')) {
        _sources = <SponsorSourceConfig>[
          defaultSources.first.copyWith(baseUrl: url),
          ...defaultSources.skip(1),
        ];
      }
      final cats = map['categories'];
      if (cats is List) {
        _enabledCategories = cats.map((e) => e.toString()).toSet();
      }
      unawaited(_saveSettings());
    } catch (_) {}
  }

  Future<void> _saveSettings() async {
    final ctx = _context;
    if (ctx == null) return;
    await ctx.savePersistedSetting(
      _configStorageKeyV2,
      jsonEncode(<String, Object?>{
        'autoSkip': _autoSkip,
        'autoSkipSuspect': _autoSkipSuspect,
        'enableLocalAnalyzer': _enableLocalAnalyzer,
        'categories': _enabledCategories.toList(),
        'sources': _sources.map((s) => s.toJson()).toList(),
      }),
    );
  }

  /// Loads community and local hot-comment SponsorBlock segments for [bvid] / [cid].
  Future<void> loadSegmentsFor({
    required String bvid,
    required int cid,
    int aid = 0,
    double durationSeconds = 0,
  }) async {
    final key = '$bvid:$cid';
    _activeVideoKey = key;
    _activeDurationSeconds = durationSeconds;
    _skippedUuids.clear();
    _undoneUuids.clear();
    _disabledUuids.clear();
    _clearUndoNotice(notify: false);
    _quickBarOpen = false;
    _communitySegments = const <SponsorSegment>[];
    _danmakuSegments = const <SponsorSegment>[];
    _commentSegments = const <SponsorSegment>[];
    _chapterSegments = const <SponsorSegment>[];
    _segments = const <SponsorSegment>[];
    _revision.value++;

    final commentFuture = (_enableLocalAnalyzer && aid > 0 && _context?.apiService != null)
        ? _context!.apiService!.fetchComments(
            aid: aid,
            sort: CommentSortMode.hot,
          )
        : Future<ApiResult<dynamic>>.value(const ApiFailure<dynamic>('skip'));

    final sourceFuture = _injectedService != null
        ? _service.fetchSegments(
            bvid: bvid,
            cid: cid,
            serverUrl: serverUrl,
          )
        : _service.fetchFromSources(
            bvid: bvid,
            cid: cid,
            sources: _sources,
          );

    final results = await Future.wait<dynamic>(<Future<dynamic>>[
      sourceFuture,
      commentFuture,
    ]);
    if (_activeVideoKey != key) return;

    _communitySegments = results[0] as List<SponsorSegment>;
    final commentRes = results[1];
    if (_enableLocalAnalyzer && commentRes is ApiSuccess<OmniCommentPage>) {
      _commentSegments = LocalSponsorAnalyzer.analyzeHotComments(
        commentRes.data.items,
        durationSeconds: _activeDurationSeconds,
      );
    }
    _rebuildMergedSegments();
  }

  void _rebuildMergedSegments() {
    final combined = <SponsorSegment>[
      ..._communitySegments,
      if (_enableLocalAnalyzer) ...<SponsorSegment>[
        ..._chapterSegments,
        ..._danmakuSegments,
        ..._commentSegments,
      ],
    ];
    _segments = LocalSponsorAnalyzer.mergeSegments(combined);
    _revision.value++;
  }

  /// Processes a playback position update for auto-skip.
  ///
  /// High-confidence segments auto-skip when [autoSkip] is true.
  /// Medium-confidence ("疑似推广") segments NEVER auto-popup when
  /// [autoSkipSuspect] is false; they only auto-skip when [autoSkipSuspect] is true.
  Future<void> handlePosition(Duration position) async {
    final ctx = _context;
    if (ctx == null || _segments.isEmpty) return;

    final secs = position.inMilliseconds / 1000.0;
    SponsorSegment? matched;
    for (final seg in _segments) {
      if (_enabledCategories.contains(seg.category) &&
          !_disabledUuids.contains(seg.uuid) &&
          !_undoneUuids.contains(seg.uuid) &&
          seg.containsSecond(secs)) {
        matched = seg;
        break;
      }
    }

    if (matched == null) return;
    if (_skippedUuids.contains(matched.uuid)) return;

    final shouldAutoSkip = matched.isSuspect
        ? (_autoSkip && _autoSkipSuspect)
        : _autoSkip;
    if (!shouldAutoSkip) return;

    _skippedUuids.add(matched.uuid);
    _totalSkippedCount++;
    _setUndoNotice(matched, previousPosition: position);
    await ctx.playerController.seekTo(
      Duration(milliseconds: (matched.endSeconds * 1000).round()),
    );
  }

  void _setUndoNotice(
    SponsorSegment segment, {
    required Duration previousPosition,
  }) {
    _undoDismissTimer?.cancel();
    final now = DateTime.now();
    _quickBarOpen = false;
    _activeUndoNotice = SponsorUndoNotice(
      segment: segment,
      previousPosition: previousPosition,
      createdAt: now,
      expiresAt: now.add(undoDisplayDuration),
    );
    _undoDismissTimer = Timer(undoDisplayDuration, () {
      _clearUndoNotice(notify: true);
    });
    _revision.value++;
  }

  void _clearUndoNotice({required bool notify}) {
    _undoDismissTimer?.cancel();
    _undoDismissTimer = null;
    if (_activeUndoNotice != null) {
      _activeUndoNotice = null;
      if (notify) _revision.value++;
    }
  }

  /// Undoes the most recent auto-skip and prevents that segment from looping.
  Future<bool> undoLastSkip() async {
    final notice = _activeUndoNotice;
    final ctx = _context;
    if (notice == null || ctx == null) return false;

    _undoneUuids.add(notice.segment.uuid);
    _skippedUuids.add(notice.segment.uuid);
    _clearUndoNotice(notify: true);
    await ctx.playerController.seekTo(notice.previousPosition);
    return true;
  }

  void toggleQuickBar([bool? open]) {
    final next = open ?? !_quickBarOpen;
    if (next) {
      _clearUndoNotice(notify: false);
    }
    if (_quickBarOpen != next) {
      _quickBarOpen = next;
      _revision.value++;
    }
  }

  void dismissBar() {
    final changed = _activeUndoNotice != null || _quickBarOpen;
    _clearUndoNotice(notify: false);
    _quickBarOpen = false;
    if (changed) {
      _revision.value++;
    }
  }

  void toggleSegmentDisabled(String uuid) {
    if (_disabledUuids.contains(uuid)) {
      _disabledUuids.remove(uuid);
    } else {
      _disabledUuids.add(uuid);
    }
    _revision.value++;
  }

  Future<void> skipSegmentManually(SponsorSegment segment) async {
    final ctx = _context;
    if (ctx == null) return;
    _skippedUuids.add(segment.uuid);
    _totalSkippedCount++;
    _quickBarOpen = false;
    _clearUndoNotice(notify: false);
    _revision.value++;
    await ctx.playerController.seekTo(
      Duration(milliseconds: (segment.endSeconds * 1000).round()),
    );
  }

  @override
  Future<void> onDispose() async {
    _undoDismissTimer?.cancel();
    _undoDismissTimer = null;
    await _videoSub?.cancel();
    await _danmakuSub?.cancel();
    await _chaptersSub?.cancel();
    await _posSub?.cancel();
    _videoSub = null;
    _danmakuSub = null;
    _chaptersSub = null;
    _posSub = null;
    _ownedCookielessDio?.close(force: true);
    _ownedCookielessDio = null;
    _communitySegments = const <SponsorSegment>[];
    _danmakuSegments = const <SponsorSegment>[];
    _commentSegments = const <SponsorSegment>[];
    _chapterSegments = const <SponsorSegment>[];
    _segments = const <SponsorSegment>[];
    _activeUndoNotice = null;
    _quickBarOpen = false;
    _skippedUuids.clear();
    _undoneUuids.clear();
    _disabledUuids.clear();
    _context = null;
    _revision.value++;
  }

  /// Builds the 34px bottom-bar pull-up micro-bar matching Danmaku Dock expanded width.
  Widget? buildBottomBarOverlay(
    BuildContext context, {
    String undoShortcutLabel = 'U',
    VoidCallback? onOpenSettings,
  }) {
    final notice = _activeUndoNotice;
    final accent = Theme.of(context).colorScheme.primary;
    if (notice == null && !_quickBarOpen) return null;

    if (notice != null) {
      final seg = notice.segment;
      final dotColor = SponsorSegment.displayColorForSegment(seg);
      final title = seg.isSuspect
          ? '已跳过疑似推广'
          : '已跳过${SponsorSegment.labelForCategory(seg.category)}';
      return _SponsorMicroBarShell(
        key: const Key('sponsor_bottom_undo_bar'),
        accent: accent,
        showCountdown: true,
        countdownKey: ValueKey<DateTime>(notice.createdAt),
        countdownDuration: undoDisplayDuration,
        child: Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$title ',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(
                      text:
                          '${_fmtSeconds(seg.startSeconds)}→${_fmtSeconds(seg.endSeconds)}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    TextSpan(
                      text: ' · ${seg.displaySourceLabel}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.58),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            _MicroBarActionPill(
              key: const Key('sponsor_undo_bar_btn'),
              label: '$undoShortcutLabel 撤销',
              accent: accent,
              highlighted: true,
              onTap: () => unawaited(undoLastSkip()),
            ),
            const SizedBox(width: 4),
            _MicroBarCloseIcon(onTap: dismissBar),
          ],
        ),
      );
    }

    final segs = _segments
        .where((s) => _enabledCategories.contains(s.category))
        .toList(growable: false);

    return _SponsorMicroBarShell(
      key: const Key('sponsor_bottom_manage_bar'),
      accent: accent,
      showCountdown: false,
      child: Row(
        children: [
          BiliSvg(
            'ui/umbrella_protect_on_line',
            size: 14,
            color: accent,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: segs.isEmpty
                ? Text(
                    '当前视频暂无识别片段',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
                      fontSize: 11.5,
                    ),
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const ClampingScrollPhysics(),
                    itemCount: segs.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 5),
                    itemBuilder: (_, index) {
                      final seg = segs[index];
                      final disabled = _disabledUuids.contains(seg.uuid);
                      final dotColor = SponsorSegment.displayColorForSegment(seg);
                      final shortLabel = seg.isSuspect
                          ? '疑似推广'
                          : SponsorSegment.labelForCategory(seg.category);
                      return _SponsorSegmentChip(
                        label:
                            '$shortLabel ${_fmtSeconds(seg.startSeconds)}→${_fmtSeconds(seg.endSeconds)}',
                        dotColor: dotColor,
                        disabled: disabled,
                        onTap: () => unawaited(skipSegmentManually(seg)),
                        onToggleDisable: () => toggleSegmentDisabled(seg.uuid),
                      );
                    },
                  ),
          ),
          if (onOpenSettings != null) ...[
            const SizedBox(width: 6),
            _MicroBarActionPill(
              key: const Key('sponsor_bar_settings_btn'),
              label: '设置',
              accent: accent,
              onTap: () {
                dismissBar();
                onOpenSettings();
              },
            ),
          ],
          const SizedBox(width: 4),
          _MicroBarCloseIcon(onTap: dismissBar),
        ],
      ),
    );
  }

  @override
  Widget? buildProgressBarOverlay(BuildContext context, VideoState state) {
    return ValueListenableBuilder<int>(
      valueListenable: _revision,
      builder: (context, _, _) {
        final durationSecs = state.duration.inMilliseconds / 1000.0;
        final visible = activeVisibleSegments;
        if (durationSecs <= 0 || visible.isEmpty) {
          return const SizedBox.shrink();
        }
        return IgnorePointer(
          child: CustomPaint(
            size: const Size(double.infinity, 4),
            painter: _SponsorOverlayPainter(
              segments: visible,
              durationSeconds: durationSecs,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget? buildPlayerControlAction(BuildContext context, VideoState state) {
    return ValueListenableBuilder<int>(
      valueListenable: _revision,
      builder: (context, _, _) {
        final count = activeVisibleSegments.length;
        if (count == 0) return const SizedBox.shrink();
        return _SponsorTriggerButton(
          key: const Key('sponsor_quick_bar_trigger'),
          count: count,
          active: _quickBarOpen,
          onTap: () => toggleQuickBar(),
        );
      },
    );
  }

  @override
  Widget? buildSettingsPage(BuildContext context) {
    return _SponsorBlockSettingsPage(
      autoSkip: _autoSkip,
      autoSkipSuspect: _autoSkipSuspect,
      enableLocalAnalyzer: _enableLocalAnalyzer,
      sources: _sources,
      enabledCategories: _enabledCategories,
      healthLookup: _service.healthFor,
      onProbeSource: _service.probeSource,
      onSave: ({
        required bool autoSkip,
        required bool autoSkipSuspect,
        required bool enableLocalAnalyzer,
        required List<SponsorSourceConfig> sources,
        required Set<String> categories,
      }) async {
        _autoSkip = autoSkip;
        _autoSkipSuspect = autoSkipSuspect;
        _enableLocalAnalyzer = enableLocalAnalyzer;
        _sources = List<SponsorSourceConfig>.from(sources);
        _enabledCategories = Set<String>.from(categories);
        _service.clearCache();
        _rebuildMergedSegments();
        await _saveSettings();
      },
    );
  }

  static String _fmtSeconds(double seconds) {
    final s = math.max(0, seconds.round());
    final m = s ~/ 60;
    final r = s % 60;
    return '${m.toString().padLeft(2, '0')}:${r.toString().padLeft(2, '0')}';
  }
}

class _SponsorMicroBarShell extends StatelessWidget {
  final Color accent;
  final bool showCountdown;
  final Key? countdownKey;
  final Duration countdownDuration;
  final Widget child;

  const _SponsorMicroBarShell({
    super.key,
    required this.accent,
    required this.showCountdown,
    this.countdownKey,
    this.countdownDuration = const Duration(seconds: 5),
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xF5121621),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accent.withValues(alpha: 0.48),
          width: 1.0,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            blurRadius: 14,
            color: Colors.black.withValues(alpha: 0.36),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: child,
            ),
          ),
          if (showCountdown)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 2,
              child: TweenAnimationBuilder<double>(
                key: countdownKey,
                tween: Tween<double>(begin: 1.0, end: 0.0),
                duration: countdownDuration,
                builder: (_, value, _) {
                  return FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: value.clamp(0.0, 1.0),
                    child: ColoredBox(color: accent.withValues(alpha: 0.9)),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _MicroBarActionPill extends StatelessWidget {
  final String label;
  final Color accent;
  final bool highlighted;
  final VoidCallback onTap;

  const _MicroBarActionPill({
    super.key,
    required this.label,
    required this.accent,
    this.highlighted = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: highlighted
                ? accent.withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(6.5),
            border: Border.all(
              color: highlighted
                  ? accent.withValues(alpha: 0.52)
                  : Colors.white.withValues(alpha: 0.16),
              width: 0.85,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: highlighted ? const Color(0xFFFDA4AF) : Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _MicroBarCloseIcon extends StatelessWidget {
  final VoidCallback onTap;

  const _MicroBarCloseIcon({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: SizedBox(
          width: 22,
          height: 22,
          child: Center(
            child: BiliSvg(
              'ui/xmark_close_line',
              size: 13,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
        ),
      ),
    );
  }
}

class _SponsorSegmentChip extends StatelessWidget {
  final String label;
  final Color dotColor;
  final bool disabled;
  final VoidCallback onTap;
  final VoidCallback onToggleDisable;

  const _SponsorSegmentChip({
    required this.label,
    required this.dotColor,
    required this.disabled,
    required this.onTap,
    required this.onToggleDisable,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Opacity(
        opacity: disabled ? 0.45 : 1.0,
        child: Container(
          height: 23,
          padding: const EdgeInsets.only(left: 7, right: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.065),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.14),
              width: 0.85,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6.5,
                        height: 6.5,
                        decoration: BoxDecoration(
                          color: dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        label,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          decoration:
                              disabled ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                width: 1,
                height: 12,
                color: Colors.white.withValues(alpha: 0.14),
              ),
              const SizedBox(width: 2),
              Tooltip(
                message: disabled ? '恢复本集跳过' : '本集禁用该片段',
                waitDuration: const Duration(milliseconds: 350),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onToggleDisable,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: BiliSvg(
                        disabled
                            ? 'ui/checkmark_circle_line'
                            : 'ui/xmark_close_line',
                        size: 11,
                        color: Colors.white.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SponsorTriggerButton extends StatefulWidget {
  final int count;
  final bool active;
  final VoidCallback onTap;

  const _SponsorTriggerButton({
    super.key,
    required this.count,
    required this.active,
    required this.onTap,
  });

  @override
  State<_SponsorTriggerButton> createState() => _SponsorTriggerButtonState();
}

class _SponsorTriggerButtonState extends State<_SponsorTriggerButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final bgColor = widget.active
        ? accent.withValues(alpha: _hovered ? 0.28 : 0.18)
        : Colors.white.withValues(alpha: _hovered ? 0.18 : 0.085);
    final borderColor = widget.active
        ? accent.withValues(alpha: 0.55)
        : Colors.white.withValues(alpha: _hovered ? 0.28 : 0.13);

    return Tooltip(
      message: '查看或管理本视频空降片段',
      waitDuration: const Duration(milliseconds: 450),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 8.5),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor, width: 0.85),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                BiliSvg(
                  'ui/umbrella_protect_on_line',
                  size: 13.5,
                  color: widget.active
                      ? accent
                      : Colors.white.withValues(alpha: 0.92),
                ),
                const SizedBox(width: 4.5),
                Text(
                  '空降 ${widget.count}',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: widget.active
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.94),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SponsorOverlayPainter extends CustomPainter {
  final List<SponsorSegment> segments;
  final double durationSeconds;

  _SponsorOverlayPainter({
    required this.segments,
    required this.durationSeconds,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (durationSeconds <= 0) return;
    const horizontalInset = 24.0;
    final trackWidth = (size.width - horizontalInset * 2).clamp(1.0, size.width);
    final top = (size.height - 4.0) / 2;

    for (final seg in segments) {
      final startRatio = (seg.startSeconds / durationSeconds).clamp(0.0, 1.0);
      final endRatio = (seg.endSeconds / durationSeconds).clamp(0.0, 1.0);
      if (endRatio <= startRatio) continue;
      final left = horizontalInset + trackWidth * startRatio;
      final width = (trackWidth * (endRatio - startRatio)).clamp(2.0, trackWidth);
      final paint = Paint()
        ..color =
            SponsorSegment.displayColorForSegment(seg).withValues(alpha: 0.85);
      canvas.drawRect(Rect.fromLTWH(left, top, width, 4.0), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SponsorOverlayPainter oldDelegate) {
    return oldDelegate.segments != segments ||
        oldDelegate.durationSeconds != durationSeconds;
  }
}

class _SponsorBlockSettingsPage extends StatefulWidget {
  final bool autoSkip;
  final bool autoSkipSuspect;
  final bool enableLocalAnalyzer;
  final List<SponsorSourceConfig> sources;
  final Set<String> enabledCategories;
  final SponsorSourceHealth Function(String sourceId) healthLookup;
  final Future<bool> Function(SponsorSourceConfig source) onProbeSource;
  final Future<void> Function({
    required bool autoSkip,
    required bool autoSkipSuspect,
    required bool enableLocalAnalyzer,
    required List<SponsorSourceConfig> sources,
    required Set<String> categories,
  }) onSave;

  const _SponsorBlockSettingsPage({
    required this.autoSkip,
    required this.autoSkipSuspect,
    required this.enableLocalAnalyzer,
    required this.sources,
    required this.enabledCategories,
    required this.healthLookup,
    required this.onProbeSource,
    required this.onSave,
  });

  @override
  State<_SponsorBlockSettingsPage> createState() =>
      _SponsorBlockSettingsPageState();
}

class _SponsorBlockSettingsPageState extends State<_SponsorBlockSettingsPage> {
  late bool _autoSkip;
  late bool _autoSkipSuspect;
  late bool _enableLocalAnalyzer;
  late List<SponsorSourceConfig> _sources;
  late Set<String> _categories;
  bool _probing = false;

  @override
  void initState() {
    super.initState();
    _autoSkip = widget.autoSkip;
    _autoSkipSuspect = widget.autoSkipSuspect;
    _enableLocalAnalyzer = widget.enableLocalAnalyzer;
    _sources = List<SponsorSourceConfig>.from(widget.sources);
    _categories = Set<String>.from(widget.enabledCategories);
  }

  Future<void> _persistNow() async {
    await widget.onSave(
      autoSkip: _autoSkip,
      autoSkipSuspect: _autoSkipSuspect,
      enableLocalAnalyzer: _enableLocalAnalyzer,
      sources: _sources,
      categories: _categories,
    );
  }

  Future<void> _openJsonEditorDialog([SponsorSourceConfig? initial]) async {
    final controller = TextEditingController(
      text: initial == null
          ? ''
          : const JsonEncoder.withIndent('  ').convert(initial.toJson()),
    );
    String? errorText;
    String? validName = initial?.name;

    void revalidate(String raw, void Function(void Function()) setModalState) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) {
        setModalState(() {
          errorText = null;
          validName = null;
        });
        return;
      }
      final parsed = SponsorSourceConfig.parseUserJson(trimmed);
      setModalState(() {
        errorText = parsed.error;
        validName = parsed.config?.name;
      });
    }

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) {
            final theme = Theme.of(ctx);
            final cs = theme.colorScheme;
            return AlertDialog(
              key: const Key('sponsor_json_editor_dialog'),
              scrollable: true,
              title: Row(
                children: [
                  BiliSvg('ui/pen_edit_line', size: 18, color: cs.primary),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('在线编辑空降源 JSON')),
                  TextButton(
                    key: const Key('sponsor_json_fill_preset_btn'),
                    onPressed: () {
                      controller.text = SponsorSourceConfig.presetTemplateJson;
                      revalidate(controller.text, setModalState);
                    },
                    child: const Text('填入示例模板'),
                  ),
                ],
              ),
              content: SizedBox(
                width: math.min(
                  520.0,
                  math.max(280.0, MediaQuery.sizeOf(ctx).width - 80.0),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const Key('sponsor_json_editor_input'),
                      controller: controller,
                      maxLines: 10,
                      onChanged: (v) => revalidate(v, setModalState),
                      style: const TextStyle(
                        fontFamily: 'Consolas',
                        fontSize: 12,
                        height: 1.45,
                      ),
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        hintText: SponsorSourceConfig.presetTemplateJson,
                        hintStyle: TextStyle(
                          fontFamily: 'Consolas',
                          fontSize: 12,
                          height: 1.45,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.55),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      errorText ??
                          (validName != null
                              ? '校验通过 · $validName'
                              : '留空可参考灰色模板格式，输入后实时校验'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: errorText != null
                            ? cs.error
                            : (validName != null
                                ? const Color(0xFF16A34A)
                                : cs.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  key: const Key('sponsor_json_save_btn'),
                  onPressed: () {
                    final raw = controller.text.trim();
                    final parsed = SponsorSourceConfig.parseUserJson(raw);
                    if (parsed.config == null) {
                      setModalState(() {
                        errorText = parsed.error ?? '请输入有效的 JSON 配置';
                      });
                      return;
                    }
                    _upsertSource(parsed.config!);
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('保存并启用'),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _pasteShareCodeOrUrl() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isNotEmpty) {
      final parsed = SponsorSourceConfig.parseUserInput(text);
      if (parsed.config != null) {
        _upsertSource(parsed.config!);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已添加空降源：${parsed.config!.name}')),
        );
        return;
      }
    }

    final controller = TextEditingController(text: text);
    String? err;
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => AlertDialog(
            key: const Key('sponsor_share_import_dialog'),
            scrollable: true,
            title: const Text('添加分享码或服务器地址'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    key: const Key('sponsor_share_import_input'),
                    controller: controller,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: '支持 omnibili-sb:// 分享码或 https:// 服务器地址',
                    ),
                  ),
                  if (err != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      err!,
                      style: TextStyle(
                        color: Theme.of(ctx).colorScheme.error,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () {
                  final parsed =
                      SponsorSourceConfig.parseUserInput(controller.text);
                  if (parsed.config == null) {
                    setModalState(() => err = parsed.error ?? '输入格式无效');
                    return;
                  }
                  _upsertSource(parsed.config!);
                  Navigator.of(ctx).pop();
                },
                child: const Text('添加'),
              ),
            ],
          ),
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  void _upsertSource(SponsorSourceConfig config) {
    setState(() {
      final idx = _sources.indexWhere(
        (s) => s.id == config.id || s.baseUrl == config.baseUrl,
      );
      if (idx >= 0) {
        _sources[idx] = config.copyWith(builtIn: _sources[idx].builtIn);
      } else {
        _sources.add(config);
      }
    });
    unawaited(_persistNow());
  }

  Future<void> _probeAllSources() async {
    if (_probing) return;
    setState(() => _probing = true);
    await Future.wait(_sources.map(widget.onProbeSource));
    if (mounted) {
      setState(() => _probing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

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
                '空降助手设置',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: FilledButton(
                key: const Key('sponsor_settings_save_btn'),
                onPressed: () async {
                  await _persistNow();
                  if (context.mounted) Navigator.of(context).pop();
                },
                child: const Text('完成'),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      OmniSettingsSectionCard(
                        title: '识别与跳过策略',
                        iconSvg: 'ui/playtime_square_line',
                        children: [
                          SwitchListTile(
                            title: Text(
                              '自动跳过高置信片段',
                              style: OmniSettingsTypography.titleStyle(context),
                            ),
                            subtitle: Text(
                              '自动跳过社区与多人弹幕确认的恰饭与片头片尾',
                              style:
                                  OmniSettingsTypography.subtitleStyle(context),
                            ),
                            value: _autoSkip,
                            onChanged: (v) {
                              setState(() => _autoSkip = v);
                              unawaited(_persistNow());
                            },
                          ),
                          SwitchListTile(
                            title: Text(
                              '疑似推广也自动跳过',
                              style: OmniSettingsTypography.titleStyle(context),
                            ),
                            subtitle: Text(
                              '关闭时仅在进度条上标记位置，不打断播放',
                              style:
                                  OmniSettingsTypography.subtitleStyle(context),
                            ),
                            value: _autoSkipSuspect,
                            onChanged: (v) {
                              setState(() => _autoSkipSuspect = v);
                              unawaited(_persistNow());
                            },
                          ),
                          SwitchListTile(
                            title: Text(
                              '启用内置本地识别',
                              style: OmniSettingsTypography.titleStyle(context),
                            ),
                            subtitle: Text(
                              '离线分析弹幕指路聚类、热评课代表与 UP 章节标记',
                              style:
                                  OmniSettingsTypography.subtitleStyle(context),
                            ),
                            value: _enableLocalAnalyzer,
                            onChanged: (v) {
                              setState(() => _enableLocalAnalyzer = v);
                              unawaited(_persistNow());
                            },
                          ),
                          ListTile(
                            leading: BiliSvg(
                              'ui/keyboard_line',
                              size: 18,
                              color: cs.primary,
                            ),
                            title: Text(
                              '撤销跳过快捷键',
                              style: OmniSettingsTypography.titleStyle(context),
                            ),
                            subtitle: Text(
                              '可在设置中心的播放器快捷键中自定义',
                              style:
                                  OmniSettingsTypography.subtitleStyle(context),
                            ),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: cs.outlineVariant),
                              ),
                              child: const Text(
                                'U',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      OmniSettingsSectionCard(
                        title: '社区空降源',
                        iconSvg: 'ui/umbrella_protect_on_line',
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  key: const Key(
                                    'sponsor_open_json_editor_btn',
                                  ),
                                  onPressed: _openJsonEditorDialog,
                                  icon: BiliSvg(
                                    'ui/pen_edit_line',
                                    size: 15,
                                    color: cs.primary,
                                  ),
                                  label: const Text('在线编辑 JSON'),
                                ),
                                OutlinedButton.icon(
                                  key: const Key('sponsor_paste_share_btn'),
                                  onPressed: _pasteShareCodeOrUrl,
                                  icon: BiliSvg(
                                    'ui/chain_link_line',
                                    size: 15,
                                    color: cs.primary,
                                  ),
                                  label: const Text('粘贴分享码'),
                                ),
                                OutlinedButton.icon(
                                  key: const Key('sponsor_probe_all_btn'),
                                  onPressed: _probing ? null : _probeAllSources,
                                  icon: BiliSvg(
                                    'ui/arrow_refresh_line',
                                    size: 15,
                                    color: cs.primary,
                                  ),
                                  label: Text(_probing ? '检测中...' : '检测连通性'),
                                ),
                              ],
                            ),
                          ),
                          for (var i = 0; i < _sources.length; i++) ...[
                            Builder(
                              builder: (context) {
                                final src = _sources[i];
                                final health = widget.healthLookup(src.id);
                                final statusText = health.statusLabel();
                                final isCoolDown =
                                    health.isInCooldown(DateTime.now());
                                final isHealthy =
                                    !isCoolDown && health.lastSuccessAt != null;
                                final badgeBg = isCoolDown
                                    ? const Color(0xFFF59E0B)
                                        .withValues(alpha: 0.14)
                                    : (isHealthy
                                        ? const Color(0xFF16A34A)
                                            .withValues(alpha: 0.14)
                                        : cs.surfaceContainerHighest);
                                final badgeFg = isCoolDown
                                    ? const Color(0xFFD97706)
                                    : (isHealthy
                                        ? const Color(0xFF15803D)
                                        : cs.onSurfaceVariant);
                                return ListTile(
                                  title: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          src.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              OmniSettingsTypography.titleStyle(
                                            context,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: badgeBg,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          statusText,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: badgeFg,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: Text(
                                    src.baseUrl,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: OmniSettingsTypography.subtitleStyle(
                                      context,
                                    ),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: '复制分享码',
                                        icon: BiliSvg(
                                          'ui/chain_link_line',
                                          size: 16,
                                          color: cs.onSurfaceVariant,
                                        ),
                                        onPressed: () async {
                                          await Clipboard.setData(
                                            ClipboardData(
                                              text: src.toShareCode(),
                                            ),
                                          );
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              const SnackBar(
                                                content: Text('已复制空降源分享码'),
                                              ),
                                            );
                                          }
                                        },
                                      ),
                                      if (!src.builtIn) ...[
                                        IconButton(
                                          tooltip: '编辑 JSON',
                                          icon: BiliSvg(
                                            'ui/pen_edit_line',
                                            size: 16,
                                            color: cs.onSurfaceVariant,
                                          ),
                                          onPressed: () =>
                                              _openJsonEditorDialog(src),
                                        ),
                                        IconButton(
                                          tooltip: '移除',
                                          icon: BiliSvg(
                                            'ui/trash_delete_line',
                                            size: 16,
                                            color: cs.error,
                                          ),
                                          onPressed: () {
                                            setState(() {
                                              _sources.removeAt(i);
                                            });
                                            unawaited(_persistNow());
                                          },
                                        ),
                                      ],
                                      Switch(
                                        value: src.enabled,
                                        onChanged: (v) {
                                          setState(() {
                                            _sources[i] =
                                                src.copyWith(enabled: v);
                                          });
                                          unawaited(_persistNow());
                                        },
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 18),
                      OmniSettingsSectionCard(
                        title: '启用的片段类型',
                        iconSvg: 'ui/list_sort_line',
                        children: [
                          for (final cat in SponsorBlockModule.allCategories)
                            CheckboxListTile(
                              title: Text(
                                SponsorSegment.labelForCategory(cat),
                                style: OmniSettingsTypography.titleStyle(context),
                              ),
                              secondary: CircleAvatar(
                                radius: 8,
                                backgroundColor:
                                    SponsorSegment.colorForCategory(cat),
                              ),
                              value: _categories.contains(cat),
                              onChanged: (checked) {
                                setState(() {
                                  if (checked == true) {
                                    _categories.add(cat);
                                  } else {
                                    _categories.remove(cat);
                                  }
                                });
                                unawaited(_persistNow());
                              },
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
