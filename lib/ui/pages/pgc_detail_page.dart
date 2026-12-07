import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/bus/omni_event_bus.dart';
import '../../core/desktop/player_window_ipc.dart';
import '../../core/models/content_ecosystem.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/network/bili_endpoints.dart';
import '../../core/player/media_kit_player_controller.dart';
import '../../core/player/omni_player_controller.dart';
import '../../core/plugin_api/module_context.dart';
import '../../core/state/app_controller.dart';
import '../../module_registry.dart';
import '../theme/omni_theme.dart';
import '../widgets/omni_page_transitions.dart';
import '../widgets/omni_state_view.dart';
import '../widgets/omni_window_chrome.dart';
import 'player_page.dart';

/// PGC / Bangumi season detail page using Option A (Editorial Clean) layout:
/// typographic metadata line, multi-season underline tabs, one-click resume,
/// OP/ED skip toggle, and per-episode playback metadata.
class PgcDetailPage extends StatefulWidget {
  final int seasonId;
  final int? initialEpId;
  final String? fallbackTitle;
  final BiliApiService apiService;
  final AppController appController;
  final OmniEventBus eventBus;
  final OmniModuleContext moduleContext;
  final ModuleRegistry registry;
  final OmniPlayerController Function(OmniEventBus eventBus)?
      playerControllerFactory;
  final bool enableNativeFullscreen;
  final Future<bool> Function(OmniPlayerWindowLaunchPayload payload)?
      onOpenExternalPlayer;

  const PgcDetailPage({
    super.key,
    required this.seasonId,
    this.initialEpId,
    this.fallbackTitle,
    required this.apiService,
    required this.appController,
    required this.eventBus,
    required this.moduleContext,
    required this.registry,
    this.playerControllerFactory,
    this.enableNativeFullscreen = true,
    this.onOpenExternalPlayer,
  });

  @override
  State<PgcDetailPage> createState() => _PgcDetailPageState();
}

class _PgcDetailPageState extends State<PgcDetailPage> {
  OmniPgcSeasonDetail? _detail;
  late int _activeSeasonId;
  int? _activeInitialEpId;
  bool _isLoading = true;
  String? _error;
  bool _followBusy = false;
  bool _followStateChanged = false;

  @override
  void initState() {
    super.initState();
    _activeSeasonId = widget.seasonId;
    _activeInitialEpId = widget.initialEpId;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final res = await widget.apiService.fetchPgcSeasonDetail(
      seasonId: _activeSeasonId > 0 ? _activeSeasonId : null,
      epId: _activeInitialEpId,
    );
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      switch (res) {
        case ApiSuccess<OmniPgcSeasonDetail>(:final data):
          _detail = data;
          if (data.seasonId > 0) {
            _activeSeasonId = data.seasonId;
          }
        case ApiFailure<OmniPgcSeasonDetail>(:final message):
          _error = message;
      }
    });
  }

  void _switchSeason(int seasonId) {
    if (seasonId <= 0 || seasonId == _activeSeasonId) return;
    setState(() {
      _activeSeasonId = seasonId;
      _activeInitialEpId = null;
    });
    unawaited(_load());
  }

  Future<void> _toggleFollow() async {
    final detail = _detail;
    if (detail == null || _followBusy) return;
    setState(() => _followBusy = true);
    final next = !detail.isFollowed;
    final res = await widget.apiService.followPgcSeason(
      seasonId: detail.seasonId,
      follow: next,
    );
    if (!mounted) return;
    setState(() => _followBusy = false);
    switch (res) {
      case ApiSuccess<bool>():
        _followStateChanged = true;
        setState(() => _detail = detail.copyWith(isFollowed: next));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(next ? '已追番' : '已取消追番')),
        );
      case ApiFailure<bool>(:final message):
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  OmniPgcEpisode? _resolveResumeEpisode(OmniPgcSeasonDetail detail) {
    if (detail.episodes.isEmpty) return null;
    if (detail.lastEpId > 0) {
      final matched =
          detail.episodes.where((e) => e.epId == detail.lastEpId).firstOrNull;
      if (matched != null) return matched;
    }
    return detail.episodes.first;
  }

  void _playEpisode(OmniPgcEpisode ep, {Duration? initialSeekPosition}) {
    final detail = _detail;
    final eps = detail?.episodes ?? const <OmniPgcEpisode>[];
    final episodeMeta = <String, OmniPgcEpisodeMeta>{
      for (final e in eps)
        (e.bvid.isNotEmpty ? e.bvid : 'ep_${e.epId}'): (
          epId: e.epId,
          opStart: e.skipOpStart,
          opEnd: e.skipOpEnd,
          edStart: e.skipEdStart,
          edEnd: e.skipEdEnd,
        ),
    };

    final playlist = eps
        .where((e) => e.bvid.isNotEmpty)
        .map(
          (e) => OmniVideoItem(
            bvid: e.bvid,
            aid: e.aid,
            cid: e.cid,
            title: '${detail?.title ?? ''} ${e.title} ${e.longTitle}'.trim(),
            coverUrl: e.coverUrl.isNotEmpty
                ? e.coverUrl
                : (detail?.coverUrl ?? ''),
            authorName: detail?.title ?? '',
            durationSeconds: e.durationMs ~/ 1000,
          ),
        )
        .toList(growable: false);

    final item = OmniVideoItem(
      bvid: ep.bvid.isNotEmpty ? ep.bvid : 'ep_${ep.epId}',
      aid: ep.aid,
      cid: ep.cid,
      title: '${detail?.title ?? ''} ${ep.title} ${ep.longTitle}'.trim(),
      coverUrl: ep.coverUrl.isNotEmpty ? ep.coverUrl : (detail?.coverUrl ?? ''),
      authorName: detail?.title ?? '',
      durationSeconds: ep.durationMs ~/ 1000,
    );

    final hasSkip = ep.skipOpEnd > ep.skipOpStart ||
        ep.skipEdEnd > ep.skipEdStart ||
        ep.skipEdStart > 0;
    final skipWin = hasSkip
        ? (
            opStart: ep.skipOpStart,
            opEnd: ep.skipOpEnd,
            edStart: ep.skipEdStart,
            edEnd: ep.skipEdEnd,
          )
        : null;

    final externalOpener = widget.onOpenExternalPlayer;
    if (externalOpener != null && widget.appController.playerWindowLimit > 0) {
      final payload = OmniPlayerWindowLaunchPayload(
        item: item,
        playlist: playlist,
        initialPgcEpId: ep.epId,
        pgcSkipWindow: skipWin,
        pgcEpisodeMeta: episodeMeta,
        initialSeekSeconds: initialSeekPosition?.inSeconds ?? 0,
      );
      unawaited(
        _openPgcExternalOrFallback(
          externalOpener,
          payload,
          item,
          playlist,
          ep.epId,
          skipWin,
          episodeMeta,
          initialSeekPosition,
        ),
      );
      return;
    }

    _pushPgcPlayer(
      item,
      playlist,
      ep.epId,
      skipWin,
      episodeMeta,
      initialSeekPosition,
    );
  }

  Future<void> _openPgcExternalOrFallback(
    Future<bool> Function(OmniPlayerWindowLaunchPayload payload) opener,
    OmniPlayerWindowLaunchPayload payload,
    OmniVideoItem item,
    List<OmniVideoItem> playlist,
    int epId,
    ({int opStart, int opEnd, int edStart, int edEnd})? skipWin,
    Map<String, OmniPgcEpisodeMeta> episodeMeta,
    Duration? initialSeekPosition,
  ) async {
    final opened = await opener(payload);
    if (opened || !mounted) return;
    _pushPgcPlayer(
      item,
      playlist,
      epId,
      skipWin,
      episodeMeta,
      initialSeekPosition,
    );
  }

  void _pushPgcPlayer(
    OmniVideoItem item,
    List<OmniVideoItem> playlist,
    int epId,
    ({int opStart, int opEnd, int edStart, int edEnd})? skipWin,
    Map<String, OmniPgcEpisodeMeta> episodeMeta,
    Duration? initialSeekPosition,
  ) {
    final player = widget.playerControllerFactory?.call(widget.eventBus) ??
        MediaKitPlayerController(
          eventBus: widget.eventBus,
          hwdecMode: widget.appController.hwdecMode,
        );

    Navigator.of(context).push(
      buildOmniVideoPageRoute<void>(
        style: widget.appController.videoTransitionStyle,
        durationMs: widget.appController.videoTransitionDurationMs,
        builder: (_) => PlayerPage(
          initialItem: item,
          apiService: widget.apiService,
          playerController: player,
          moduleContext: widget.moduleContext,
          registry: widget.registry,
          appController: widget.appController,
          enableNativeFullscreen: widget.enableNativeFullscreen,
          currentUserMid: widget.appController.currentUser.mid,
          showEndRecommendations: widget.appController.showEndRecommendations,
          autoPlayNext: widget.appController.autoPlayNext,
          initialPlaylist: playlist,
          initialPgcEpId: epId,
          pgcSkipWindow: skipWin,
          pgcEpisodeMeta: episodeMeta,
          initialSeekPosition: initialSeekPosition,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hairline = OmniThemeTokens.hairlineColor(context);
    final detail = _detail;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_followStateChanged);
      },
      child: Scaffold(
        body: Column(
          children: [
            OmniWindowTitleBar(
              useGlass: true,
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              borderRadius: BorderRadius.circular(20),
              boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
              enableNativeWindowControls: widget.enableNativeFullscreen,
              leading: OmniBackButton(
                onPressed: () =>
                    Navigator.of(context).pop(_followStateChanged),
              ),
              center: Text(
                detail?.title ?? widget.fallbackTitle ?? '番剧详情',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const OmniStateView.loading(title: '正在加载番剧详情...')
                  : (_error != null || detail == null)
                      ? OmniStateView(
                          biliSvgName: 'ui/brandtv_error_line',
                          title: '加载失败',
                          subtitle: _error ?? '未找到番剧信息',
                          actionLabel: '重试',
                          onAction: _load,
                        )
                      : _buildDetailBody(context, theme, hairline, detail),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailBody(
    BuildContext context,
    ThemeData theme,
    Color hairline,
    OmniPgcSeasonDetail detail,
  ) {
    final accent = theme.colorScheme.primary;
    final resumeEp = _resolveResumeEpisode(detail);
    final hasProgress = detail.lastEpId > 0;
    final progressLabel = detail.lastEpIndex.isNotEmpty
        ? detail.lastEpIndex
        : (resumeEp?.title ?? '');
    final metaSegments = <String>[
      if (detail.totalText.isNotEmpty) detail.totalText,
      if (detail.styles.isNotEmpty) detail.styles.take(3).join(' / '),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 600;
              final poster = ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: compact ? 110 : 148,
                  height: compact ? 148 : 198,
                  color: OmniThemeTokens.softFillColor(context),
                  child: detail.coverUrl.isNotEmpty
                      ? Image.network(
                          detail.coverUrl,
                          fit: BoxFit.cover,
                          cacheWidth: 320,
                          headers: const <String, String>{
                            'Referer': 'https://www.bilibili.com/',
                            'User-Agent': BiliEndpoints.pcUserAgent,
                          },
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        )
                      : const SizedBox.shrink(),
                ),
              );

              final infoCol = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    detail.title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text.rich(
                    TextSpan(
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      children: [
                        if (detail.score.isNotEmpty) ...[
                          TextSpan(
                            text: '${detail.score} 分',
                            style: const TextStyle(
                              color: Color(0xFFD97706),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (metaSegments.isNotEmpty) const TextSpan(text: ' · '),
                        ],
                        if (metaSegments.isNotEmpty)
                          TextSpan(text: metaSegments.join(' · ')),
                      ],
                    ),
                  ),
                  if (detail.evaluate.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      detail.evaluate,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ],
                  if (hasProgress && progressLabel.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.only(left: 10),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(color: accent, width: 3),
                        ),
                      ),
                      child: Text(
                        detail.lastWatchTimeSec > 0
                            ? '上次观看到：$progressLabel · ${OmniVideoItem.formatDuration(detail.lastWatchTimeSec)}'
                            : '上次观看到：$progressLabel',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (resumeEp != null)
                        FilledButton(
                          key: const Key('pgc_continue_btn'),
                          onPressed: () => _playEpisode(
                            resumeEp,
                            initialSeekPosition: hasProgress &&
                                    detail.lastWatchTimeSec > 0
                                ? Duration(seconds: detail.lastWatchTimeSec)
                                : null,
                          ),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Text(
                            hasProgress
                                ? '继续观看 ${resumeEp.title}'
                                : '立即播放 ${resumeEp.title}',
                          ),
                        ),
                      OutlinedButton(
                        key: const Key('pgc_follow_btn'),
                        onPressed: _followBusy ? null : _toggleFollow,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          side: BorderSide(
                            color: detail.isFollowed ? accent : hairline,
                          ),
                          foregroundColor: detail.isFollowed
                              ? accent
                              : theme.colorScheme.onSurface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(detail.isFollowed ? '已追番' : '追番'),
                      ),
                      ListenableBuilder(
                        listenable: widget.appController,
                        builder: (context, _) {
                          final enabled = widget.appController.autoSkipPgcOpEd;
                          return InkWell(
                            key: const Key('pgc_skip_oped_toggle'),
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => widget.appController
                                .setAutoSkipPgcOpEd(!enabled),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 6,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '自动跳过片头片尾',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: enabled
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: enabled
                                          ? theme.colorScheme.onSurface
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    width: 30,
                                    height: 17,
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      color: enabled
                                          ? accent
                                          : theme.colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.3),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: AnimatedAlign(
                                      duration:
                                          const Duration(milliseconds: 160),
                                      alignment: enabled
                                          ? Alignment.centerRight
                                          : Alignment.centerLeft,
                                      child: Container(
                                        width: 13,
                                        height: 13,
                                        decoration: const BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    poster,
                    const SizedBox(height: 14),
                    infoCol,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  poster,
                  const SizedBox(width: 20),
                  Expanded(child: infoCol),
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: hairline)),
            ),
            child: Row(
              children: [
                if (detail.seasons.length > 1)
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final season in detail.seasons)
                            InkWell(
                              key: Key('pgc_season_tab_${season.seasonId}'),
                              onTap: () => _switchSeason(season.seasonId),
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
                                margin: const EdgeInsets.only(right: 22),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: season.seasonId == detail.seasonId
                                          ? accent
                                          : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  season.seasonTitle,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight:
                                        season.seasonId == detail.seasonId
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                    color: season.seasonId == detail.seasonId
                                        ? theme.colorScheme.onSurface
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '正片选集',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '共 ${detail.episodes.length} 话',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (detail.episodes.isEmpty)
            Text(
              '暂无可播放分集',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final cardWidth = constraints.maxWidth >= 720
                    ? ((constraints.maxWidth - 30) / 4).clamp(150.0, 220.0)
                    : ((constraints.maxWidth - 10) / 2).clamp(140.0, 240.0);
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final ep in detail.episodes)
                      _buildEpisodeCard(
                        context,
                        theme,
                        hairline,
                        accent,
                        ep,
                        isLastWatched:
                            detail.lastEpId > 0 && ep.epId == detail.lastEpId,
                        width: cardWidth,
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildEpisodeCard(
    BuildContext context,
    ThemeData theme,
    Color hairline,
    Color accent,
    OmniPgcEpisode ep, {
    required bool isLastWatched,
    required double width,
  }) {
    return SizedBox(
      width: width,
      child: Material(
        color: isLastWatched
            ? accent.withValues(alpha: 0.06)
            : OmniThemeTokens.softFillColor(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: isLastWatched ? accent.withValues(alpha: 0.55) : hairline,
          ),
        ),
        child: InkWell(
          key: Key('pgc_ep_${ep.epId}'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => _playEpisode(ep),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: isLastWatched
                ? BoxDecoration(
                    border: Border(
                      left: BorderSide(color: accent, width: 3.5),
                    ),
                  )
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ep.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isLastWatched ? accent : null,
                        ),
                      ),
                    ),
                    if (isLastWatched)
                      Text(
                        '上次看到',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      )
                    else if (ep.badge.isNotEmpty)
                      Text(
                        ep.badge,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                if (ep.longTitle.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    ep.longTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
