import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/models/user_profile.dart';
import '../../core/models/video_detail.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/network/bili_endpoints.dart';
import '../../core/player/omni_audio_hub_controller.dart';
import '../../core/player/shutdown_timer_service.dart';
import '../../core/state/app_controller.dart';
import '../theme/omni_theme.dart';
import '../widgets/bili_icons.dart';
import '../widgets/glass/omni_glass.dart';
import '../widgets/omni_state_view.dart';

/// Phase 5「听视频」沉浸音频模式页面 — 对齐 Stitch 方案 A 效果图。
class AudioListenPage extends StatefulWidget {
  final OmniAudioHubController audioHub;
  final BiliApiService apiService;
  final AppController appController;
  final ValueChanged<OmniAudioTrack> onSwitchToVideo;
  final VoidCallback onLoginRequested;
  final void Function(int mid, String uname)? onOpenUserSpace;

  const AudioListenPage({
    super.key,
    required this.audioHub,
    required this.apiService,
    required this.appController,
    required this.onSwitchToVideo,
    required this.onLoginRequested,
    this.onOpenUserSpace,
  });

  @override
  State<AudioListenPage> createState() => _AudioListenPageState();
}

class _AudioListenPageState extends State<AudioListenPage>
    with SingleTickerProviderStateMixin {
  int _rightTabIndex = 0; // 0 = 字幕与歌词, 1 = 待播队列, 2 = B站歌单
  List<OmniFavFolder> _favFolders = const <OmniFavFolder>[];
  bool _loadingFavFolders = false;
  bool _loadingAction = false;

  late final AnimationController _vinylController;
  final ScrollController _lyricsScrollController = ScrollController();
  int _lastScrolledCueIndex = -1;
  DateTime _lastManualLyricsScroll = DateTime.fromMillisecondsSinceEpoch(0);
  double? _draggingSeekMs;

  @override
  void initState() {
    super.initState();
    _vinylController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
    widget.audioHub.addListener(_syncVinylSpin);
    _syncVinylSpin();
    if (widget.appController.isLoggedIn) {
      unawaited(_loadFavFolders());
    }
  }

  void _syncVinylSpin() {
    if (!mounted) return;
    final shouldSpin =
        widget.audioHub.isVinylMode && widget.audioHub.isPlaying;
    if (shouldSpin) {
      if (!_vinylController.isAnimating) {
        _vinylController.repeat();
      }
    } else if (_vinylController.isAnimating) {
      _vinylController.stop();
    }
  }

  @override
  void dispose() {
    widget.audioHub.removeListener(_syncVinylSpin);
    _vinylController.dispose();
    _lyricsScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadFavFolders() async {
    if (!widget.appController.isLoggedIn || _loadingFavFolders) return;
    setState(() => _loadingFavFolders = true);
    final res = await widget.apiService.fetchFavFolders(
      widget.appController.currentUser.mid,
    );
    if (!mounted) return;
    setState(() {
      _loadingFavFolders = false;
      if (res is ApiSuccess<List<OmniFavFolder>>) {
        _favFolders = res.data;
      }
    });
  }

  Future<void> _runPlaylistLoad(
    Future<bool> Function() loader,
    String emptyMsg,
  ) async {
    if (_loadingAction) return;
    setState(() => _loadingAction = true);
    final ok = await loader();
    if (!mounted) return;
    setState(() => _loadingAction = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(emptyMsg)),
      );
    }
  }

  Future<void> _openSleepTimerDialog() async {
    final timer = widget.audioHub.sleepTimer;
    var selectedPreset = timer.preset;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('定时关闭'),
          content: SizedBox(
            width: 300,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in OmniSleepTimerPreset.values)
                  ChoiceChip(
                    key: Key('audio_sleep_preset_${preset.name}'),
                    label: Text(preset.label),
                    selected: selectedPreset == preset,
                    onSelected: (_) =>
                        setDlgState(() => selectedPreset = preset),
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
              onPressed: () {
                timer.start(selectedPreset);
                Navigator.of(ctx).pop();
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
  }

  String _playModeSvg(OmniPlayMode mode) => switch (mode) {
        OmniPlayMode.sequential => 'ui/arrow_autoplay_line',
        OmniPlayMode.listLoop => 'ui/arrow_replay_line',
        OmniPlayMode.singleLoop => 'ui/arrow_singleplay_line',
        OmniPlayMode.shuffle => 'ui/arrow_shuffleplay_line',
        OmniPlayMode.reverse => 'ui/arrow_reverseplay_line',
      };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.audioHub,
        widget.appController,
      ]),
      builder: (context, _) {
        final track = widget.audioHub.currentTrack;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopCommandBar(context, track),
              const SizedBox(height: 14),
              Expanded(
                child: track == null
                    ? _buildEmptyHero(context)
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth >= 860) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: SingleChildScrollView(
                                    child: _buildLeftStage(context, track),
                                  ),
                                ),
                                const SizedBox(width: 18),
                                Expanded(
                                  flex: 6,
                                  child: _buildRightPanel(context, track),
                                ),
                              ],
                            );
                          }
                          return SingleChildScrollView(
                            child: Column(
                              children: [
                                _buildLeftStage(context, track),
                                const SizedBox(height: 16),
                                SizedBox(
                                  height: 420,
                                  child: _buildRightPanel(context, track),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopCommandBar(BuildContext context, OmniAudioTrack? track) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final timer = widget.audioHub.sleepTimer;

    return OmniGlassSurface(
      key: const Key('audio_listen_topbar'),
      enableBlur: false,
      borderRadius: BorderRadius.circular(10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
      child: Material(
        type: MaterialType.transparency,
        child: Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '听视频 · 沉浸音频模式',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (track != null) ...[
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    key: const Key('audio_switch_to_video_btn'),
                    onPressed: () => widget.onSwitchToVideo(track),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    icon: BiliSvg(
                      'ui/video_circle_line',
                      size: 15,
                      color: theme.colorScheme.onSurface,
                    ),
                    label: const Text('切换回视频画面'),
                  ),
                ],
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  key: const Key('audio_speed_btn'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => unawaited(widget.audioHub.cycleSpeed()),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: OmniThemeTokens.hairlineColor(context),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BiliSvg(
                          'ui/speed_line_square',
                          size: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${widget.audioHub.speed}x',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PopupMenuButton<OmniAudioQuality>(
                  key: const Key('audio_quality_selector'),
                  tooltip: '切换音频音质',
                  onSelected: (q) => unawaited(widget.audioHub.switchQuality(q)),
                  itemBuilder: (_) => [
                    for (final q in OmniAudioQuality.values)
                      PopupMenuItem<OmniAudioQuality>(
                        value: q,
                        child: Row(
                          children: [
                            Text(q.label),
                            if (widget.audioHub.selectedQuality == q) ...[
                              const Spacer(),
                              BiliSvg(
                                'ui/checkmark_line',
                                size: 15,
                                color: accent,
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BiliSvg(
                          'ui/sound_quality_sq_text_square_line',
                          size: 15,
                          color: accent,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          widget.audioHub.activeQualityLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  key: const Key('audio_sleep_timer_btn'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: _openSleepTimerDialog,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: timer.isActive
                          ? accent.withValues(alpha: 0.12)
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: timer.isActive
                            ? accent.withValues(alpha: 0.30)
                            : OmniThemeTokens.hairlineColor(context),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BiliSvg(
                          'ui/clock_timeoff_line',
                          size: 15,
                          color: timer.isActive
                              ? accent
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          timer.isActive
                              ? '定时关闭 · ${timer.statusLabel}'
                              : '定时关闭',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: timer.isActive
                                ? accent
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyHero(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: OmniGlassSurface(
          enableBlur: false,
          borderRadius: BorderRadius.circular(24),
          padding: const EdgeInsets.all(28),
          boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.12),
                ),
                child: Center(
                  child: BiliSvg(
                    'ui/headset_audio_line',
                    size: 34,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '开始沉浸听视频',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '拉取纯音频流后台连播，支持多 P 自动拆单、收藏夹歌单与同步 CC 字幕',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    key: const Key('audio_quick_start_recommend'),
                    onPressed: _loadingAction
                        ? null
                        : () => unawaited(
                              _runPlaylistLoad(
                                widget.audioHub.loadRecommendPlaylist,
                                '暂无可播放推荐音频',
                              ),
                            ),
                    icon: const BiliSvg(
                      'ui/play_fill',
                      size: 14,
                      color: Colors.white,
                    ),
                    label: Text(_loadingAction ? '加载中...' : '播放推荐歌单'),
                  ),
                  if (widget.appController.isLoggedIn)
                    OutlinedButton.icon(
                      key: const Key('audio_quick_start_watchlater'),
                      onPressed: _loadingAction
                          ? null
                          : () => unawaited(
                                _runPlaylistLoad(
                                  widget.audioHub.loadWatchLaterPlaylist,
                                  '稍后再看列表为空',
                                ),
                              ),
                      icon: BiliSvg(
                        'ui/clock_history_line',
                        size: 15,
                        color: theme.colorScheme.onSurface,
                      ),
                      label: const Text('播放稍后再看'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeftStage(BuildContext context, OmniAudioTrack track) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final state = widget.audioHub.currentState;
    final duration = state.duration.inSeconds > 0
        ? state.duration
        : Duration(seconds: track.durationSeconds);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 330),
            child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: OmniThemeTokens.hairlineColor(context),
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: accent.withValues(alpha: 0.16),
                      blurRadius: 36,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (widget.audioHub.isVinylMode)
                        Center(
                          child: RepaintBoundary(
                            child: RotationTransition(
                              turns: _vinylController,
                              child: Container(
                                width: 256,
                                height: 256,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF1A1D26),
                                  border: Border.all(
                                    color: accent.withValues(alpha: 0.45),
                                    width: 2,
                                  ),
                                ),
                                child: ClipOval(
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      track.coverUrl.isNotEmpty
                                          ? Image.network(
                                              track.coverUrl,
                                              fit: BoxFit.cover,
                                              cacheWidth: 512,
                                              headers: const <String, String>{
                                                'referer':
                                                    BiliEndpoints.biliReferer,
                                                'user-agent':
                                                    BiliEndpoints.pcUserAgent,
                                              },
                                              errorBuilder: (_, _, _) =>
                                                  _buildArtworkFallback(accent),
                                            )
                                          : _buildArtworkFallback(accent),
                                      Center(
                                        child: Container(
                                          width: 32,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: theme.colorScheme.surface,
                                            border: Border.all(
                                              color: accent,
                                              width: 2.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        )
                      else
                        RepaintBoundary(
                          child: track.coverUrl.isNotEmpty
                              ? Image.network(
                                  track.coverUrl,
                                  fit: BoxFit.cover,
                                  cacheWidth: 512,
                                  headers: const <String, String>{
                                    'referer': BiliEndpoints.biliReferer,
                                    'user-agent': BiliEndpoints.pcUserAgent,
                                  },
                                  errorBuilder: (_, _, _) =>
                                      _buildArtworkFallback(accent),
                                )
                              : _buildArtworkFallback(accent),
                        ),
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.52),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              BiliSvg(
                                'ui/headset_audio_line',
                                size: 12,
                                color: Colors.white,
                              ),
                              SizedBox(width: 5),
                              Text(
                                '沉浸纯享',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        top: 10,
                        right: 10,
                        child: InkWell(
                          key: const Key('audio_vinyl_toggle_btn'),
                          borderRadius: BorderRadius.circular(999),
                          onTap: widget.audioHub.toggleVinylMode,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.52),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              widget.audioHub.isVinylMode ? '切回封面' : '黑胶唱片',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          track.displayTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            height: 1.32,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: widget.onOpenUserSpace != null && track.authorMid > 0
                    ? () => widget.onOpenUserSpace!(
                          track.authorMid,
                          track.authorName,
                        )
                    : null,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: accent.withValues(alpha: 0.14),
                      backgroundImage: track.authorFace.isNotEmpty
                          ? NetworkImage(
                              track.authorFace,
                              headers: const <String, String>{
                                'referer': BiliEndpoints.biliReferer,
                                'user-agent': BiliEndpoints.pcUserAgent,
                              },
                            )
                          : null,
                      child: track.authorFace.isEmpty
                          ? BiliSvg(
                              'ui/person_me_line',
                              size: 15,
                              color: accent,
                            )
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        track.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _buildInfoChip(
                  context,
                  widget.audioHub.activeQualityLabel,
                  accent: accent,
                ),
                if (track.partTotal > 1)
                  _buildInfoChip(
                    context,
                    '分P ${track.partIndex}/${track.partTotal}',
                  ),
                _buildInfoChip(context, '省流纯音频'),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        OmniGlassSurface(
          key: const Key('audio_playback_dock'),
          enableBlur: false,
          borderRadius: BorderRadius.circular(20),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                StreamBuilder<Duration>(
                  stream: widget.audioHub.positionStream,
                  initialData: widget.audioHub.currentPosition,
                  builder: (context, posSnap) {
                    final pos = posSnap.data ?? Duration.zero;
                    final maxMs = duration.inMilliseconds > 0
                        ? duration.inMilliseconds.toDouble()
                        : 1.0;
                    final val = (_draggingSeekMs ??
                            pos.inMilliseconds.clamp(0, maxMs).toDouble())
                        .clamp(0.0, maxMs);
                    final displayPosSec = Duration(milliseconds: val.round()).inSeconds;
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SelectionContainer.disabled(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 4,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                            ),
                            child: Slider(
                              key: const Key('audio_progress_slider'),
                              value: val,
                              max: maxMs,
                              onChangeStart: (v) =>
                                  setState(() => _draggingSeekMs = v),
                              onChanged: (v) =>
                                  setState(() => _draggingSeekMs = v),
                              onChangeEnd: (v) {
                                setState(() => _draggingSeekMs = null);
                                unawaited(
                                  widget.audioHub.seekTo(
                                    Duration(milliseconds: v.round()),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                OmniVideoItem.formatDuration(displayPosSec),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: _draggingSeekMs != null
                                      ? accent
                                      : theme.colorScheme.onSurfaceVariant,
                                  fontWeight: _draggingSeekMs != null
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              Text(
                                OmniVideoItem.formatDuration(
                                  duration.inSeconds,
                                ),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      key: const Key('audio_play_mode_btn'),
                      tooltip: widget.audioHub.playMode.label,
                      icon: BiliSvg(
                        _playModeSvg(widget.audioHub.playMode),
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      onPressed: widget.audioHub.cyclePlayMode,
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          key: const Key('audio_prev_btn'),
                          tooltip: '上一首',
                          icon: BiliSvg(
                            'ui/previous_fill',
                            size: 22,
                            color: theme.colorScheme.onSurface,
                          ),
                          onPressed: () => unawaited(widget.audioHub.previous()),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          key: const Key('audio_play_pause_btn'),
                          borderRadius: BorderRadius.circular(999),
                          onTap: () =>
                              unawaited(widget.audioHub.togglePlayPause()),
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: OmniThemeTokens.accentGradient(accent),
                              boxShadow: OmniThemeTokens.accentGlowShadow(
                                accent,
                              ),
                            ),
                            child: Center(
                              child: widget.audioHub.isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : BiliSvg(
                                      widget.audioHub.isPlaying
                                          ? 'ui/pause_fill'
                                          : 'ui/play_fill',
                                      size: 22,
                                      color: Colors.white,
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          key: const Key('audio_next_btn'),
                          tooltip: '下一首',
                          icon: BiliSvg(
                            'ui/next_fill',
                            size: 22,
                            color: theme.colorScheme.onSurface,
                          ),
                          onPressed: () => unawaited(widget.audioHub.next()),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '点赞',
                          icon: BiliLikeIcon(
                            size: 20,
                            filled: widget.audioHub.relation.liked,
                            color: widget.audioHub.relation.liked
                                ? accent
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          onPressed: () {
                            if (!widget.appController.isLoggedIn) {
                              widget.onLoginRequested();
                              return;
                            }
                            unawaited(widget.audioHub.toggleLike());
                          },
                        ),
                        IconButton(
                          tooltip: '收藏',
                          icon: BiliFavIcon(
                            size: 20,
                            filled: widget.audioHub.relation.favorited,
                            color: widget.audioHub.relation.favorited
                                ? accent
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          onPressed: () {
                            if (!widget.appController.isLoggedIn) {
                              widget.onLoginRequested();
                              return;
                            }
                            unawaited(widget.audioHub.toggleFavorite());
                          },
                        ),
                      ],
                    ),
                  ],
                ),
                Row(
                  children: [
                    IconButton(
                      tooltip: widget.audioHub.isMuted ? '取消静音' : '静音',
                      icon: BiliVolumeIcon(
                        size: 18,
                        volume: widget.audioHub.volume,
                        muted: widget.audioHub.isMuted,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      onPressed: () => unawaited(widget.audioHub.toggleMute()),
                    ),
                    Expanded(
                      child: SelectionContainer.disabled(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3.5,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 5,
                            ),
                          ),
                          child: Slider(
                            value: widget.audioHub.isMuted
                                ? 0.0
                                : widget.audioHub.volume,
                            onChanged: (v) =>
                                unawaited(widget.audioHub.setVolume(v)),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 38,
                      child: Text(
                        '${((widget.audioHub.isMuted ? 0.0 : widget.audioHub.volume) * 100).round()}%',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.onSurfaceVariant,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (widget.audioHub.error != null) ...[
          const SizedBox(height: 8),
          Text(
            widget.audioHub.error!,
            style: TextStyle(color: theme.colorScheme.error, fontSize: 12),
          ),
        ],
      ],
    );
  }

  Widget _buildArtworkFallback(Color accent) {
    return Container(
      color: accent.withValues(alpha: 0.12),
      child: Center(
        child: BiliSvg(
          'ui/headset_audio_line',
          size: 58,
          color: accent,
        ),
      ),
    );
  }

  Widget _buildInfoChip(BuildContext context, String label, {Color? accent}) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accent != null
            ? accent.withValues(alpha: 0.12)
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: accent ?? theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildRightPanel(BuildContext context, OmniAudioTrack track) {
    final theme = Theme.of(context);
    final detail = widget.audioHub.currentDetail;
    final canSplitPages = (detail?.pages.length ?? 0) > 1;

    return OmniGlassSurface(
      enableBlur: false,
      borderRadius: BorderRadius.circular(20),
      padding: const EdgeInsets.all(16),
      boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              key: const Key('audio_right_tabs'),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: OmniThemeTokens.hairlineColor(context),
                  ),
                ),
              ),
              child: Row(
                children: [
                  _buildUnderlineTab(
                    context: context,
                    label: '字幕与歌词',
                    selected: _rightTabIndex == 0,
                    onTap: () => setState(() => _rightTabIndex = 0),
                  ),
                  const SizedBox(width: 20),
                  _buildUnderlineTab(
                    context: context,
                    label: '待播队列',
                    countSuffix: '(${widget.audioHub.queue.length})',
                    selected: _rightTabIndex == 1,
                    onTap: () => setState(() => _rightTabIndex = 1),
                  ),
                  const SizedBox(width: 20),
                  _buildUnderlineTab(
                    context: context,
                    label: 'B站歌单',
                    selected: _rightTabIndex == 2,
                    onTap: () => setState(() => _rightTabIndex = 2),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '音源:',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                ActionChip(
                  label: const Text('推荐歌单'),
                  onPressed: () => unawaited(
                    _runPlaylistLoad(
                      widget.audioHub.loadRecommendPlaylist,
                      '暂无推荐音频',
                    ),
                  ),
                ),
                if (widget.appController.isLoggedIn)
                  ActionChip(
                    label: const Text('稍后再看'),
                    onPressed: () => unawaited(
                      _runPlaylistLoad(
                        widget.audioHub.loadWatchLaterPlaylist,
                        '稍后再看为空',
                      ),
                    ),
                  ),
                if (canSplitPages)
                  ActionChip(
                    label: const Text('分P拆分'),
                    onPressed: () => unawaited(
                      _runPlaylistLoad(
                        widget.audioHub.splitCurrentVideoPages,
                        '当前视频无多分P',
                      ),
                    ),
                  ),
              ],
            ),
            const Divider(height: 18),
            Expanded(
              child: switch (_rightTabIndex) {
                0 => _buildLyricsTab(context),
                1 => _buildQueueTab(context),
                _ => _buildPlaylistTab(context),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLyricsTab(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final cues = widget.audioHub.subtitleCues;

    if (widget.audioHub.loadingSubtitles) {
      return const OmniStateView.loading(title: '正在同步 CC 字幕...');
    }
    if (cues.isEmpty) {
      return const OmniStateView(
        biliSvgName: 'ui/lyric_share_line',
        title: '暂无可用 CC 字幕',
        subtitle: '当前视频未提供字幕轨，可切换到「待播队列」或「B站歌单」继续选曲',
      );
    }

    return StreamBuilder<Duration>(
      stream: widget.audioHub.positionStream,
      initialData: widget.audioHub.currentPosition,
      builder: (context, snap) {
        final pos = snap.data ?? Duration.zero;
        final activeIdx = widget.audioHub.findActiveSubtitleIndex(pos);
        if (activeIdx >= 0 &&
            activeIdx != _lastScrolledCueIndex &&
            DateTime.now().difference(_lastManualLyricsScroll) >
                const Duration(seconds: 4)) {
          _lastScrolledCueIndex = activeIdx;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || !_lyricsScrollController.hasClients) return;
            final maxScroll = _lyricsScrollController.position.maxScrollExtent;
            final target = (activeIdx * 48.0 - 110.0).clamp(0.0, maxScroll);
            unawaited(
              _lyricsScrollController.animateTo(
                target,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
              ),
            );
          });
        }
        return NotificationListener<UserScrollNotification>(
          onNotification: (notification) {
            if (notification.direction.index != 0) {
              _lastManualLyricsScroll = DateTime.now();
            }
            return false;
          },
          child: ListView.builder(
            controller: _lyricsScrollController,
            itemCount: cues.length,
          itemBuilder: (context, index) {
            final cue = cues[index];
            final active = index == activeIdx;
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => unawaited(
                widget.audioHub.seekTo(
                  Duration(milliseconds: (cue.fromSeconds * 1000).round()),
                ),
              ),
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 3),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: active
                      ? accent.withValues(alpha: 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 46,
                      child: Text(
                        OmniVideoItem.formatDuration(cue.fromSeconds.floor()),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: active
                              ? accent
                              : theme.colorScheme.onSurfaceVariant,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        cue.content,
                        style: TextStyle(
                          fontSize: active ? 14.5 : 13.5,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w400,
                          color: active
                              ? accent
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
          ),
        );
      },
    );
  }

  Widget _buildUnderlineTab({
    required BuildContext context,
    required String label,
    String? countSuffix,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? accent : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (countSuffix != null) ...[
              const SizedBox(width: 4),
              Text(
                countSuffix,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? accent
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQueueTab(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final queue = widget.audioHub.queue;
    if (queue.isEmpty) {
      return const OmniStateView(
        biliSvgName: 'ui/list_select_line',
        title: '待播队列为空',
        subtitle: '从推荐或歌单选一首开始吧',
      );
    }

    final totalSecs = queue.fold<int>(0, (sum, t) => sum + t.durationSeconds);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '共 ${queue.length} 首${totalSecs > 0 ? ' · 总时长 ${OmniVideoItem.formatDuration(totalSecs)}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                key: const Key('audio_clear_queue_btn'),
                onPressed: () => unawaited(widget.audioHub.clearQueue()),
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                  minimumSize: const Size(0, 28),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text('清空队列', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: queue.length,
            onReorderItem: (oldIdx, newIdx) =>
                widget.audioHub.reorderQueue(oldIdx, newIdx, adjustIndex: false),
            itemBuilder: (context, index) {
              final item = queue[index];
              final active = index == widget.audioHub.currentIndex;
              return ListTile(
                key: ValueKey<String>(
                  'audio_queue_${item.bvid}_${item.cid}_$index',
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                selected: active,
                selectedTileColor: accent.withValues(alpha: 0.08),
                leading: SizedBox(
                  width: 24,
                  child: Center(
                    child: active
                        ? BiliSvg('ui/audio_play_line', size: 16, color: accent)
                        : Text(
                            '${index + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                  ),
                ),
                title: Text(
                  item.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  '${item.authorName} · ${OmniVideoItem.formatDuration(item.durationSeconds)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: '移出队列',
                      icon: BiliSvg(
                        'ui/xmark_close_line',
                        size: 14,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      onPressed: () => widget.audioHub.removeFromQueue(index),
                    ),
                    ReorderableDragStartListener(
                      index: index,
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: BiliSvg(
                          'ui/menu_line',
                          size: 15,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                onTap: () => unawaited(widget.audioHub.playTrackAt(index)),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPlaylistTab(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      children: [
        ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          leading: BiliSvg(
            'ui/headset_audio_line',
            size: 20,
            color: theme.colorScheme.primary,
          ),
          title: const Text('推荐精选歌单'),
          subtitle: const Text('从 B 站推荐流一键生成连续听视频队列'),
          onTap: () => unawaited(
            _runPlaylistLoad(
              widget.audioHub.loadRecommendPlaylist,
              '暂无推荐音频',
            ),
          ),
        ),
        if (!widget.appController.isLoggedIn)
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            leading: BiliSvg(
              'ui/qrcode_line',
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            title: const Text('登录以同步收藏夹与稍后再看'),
            subtitle: const Text('点击扫码登录后可将个人收藏夹作为歌单播放'),
            onTap: widget.onLoginRequested,
          )
        else ...[
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            leading: BiliSvg(
              'ui/clock_history_line',
              size: 20,
              color: theme.colorScheme.primary,
            ),
            title: const Text('稍后再看'),
            subtitle: const Text('一键导入稍后再看队列'),
            onTap: () => unawaited(
              _runPlaylistLoad(
                widget.audioHub.loadWatchLaterPlaylist,
                '稍后再看为空',
              ),
            ),
          ),
          if (_loadingFavFolders)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            for (final folder in _favFolders)
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                leading: BiliSvg(
                  'ui/star_favorite_line',
                  size: 19,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                title: Text(folder.title),
                subtitle: Text('${folder.mediaCount} 个视频'),
                onTap: () => unawaited(
                  _runPlaylistLoad(
                    () => widget.audioHub.loadFavFolderPlaylist(folder.id),
                    '该收藏夹暂无可播放视频',
                  ),
                ),
              ),
        ],
      ],
    );
  }
}
