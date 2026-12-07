import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/video_detail.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_endpoints.dart';
import '../../core/state/app_controller.dart';
import '../theme/omni_glass_theme.dart';
import '../theme/omni_theme.dart';
import 'bili_icons.dart';
import 'omni_card_action_scope.dart';

/// BiliPai-style elevated desktop 16:9 video card:
/// crisp rounded cover with smooth elastic hover, scrim stats (views, danmaku,
/// duration), colored tag pill, author/date metadata, and compact `⋮` menu.
/// Uses zero [BackdropFilter]s so grid scrolling stays at 60fps.
class OmniVideoCard extends StatefulWidget {
  final OmniVideoItem item;
  final ValueChanged<OmniVideoItem> onTap;
  final String? actionTooltip;
  final String? actionSvgName;
  final ValueChanged<OmniVideoItem>? onActionTap;
  final bool showMoreMenu;
  final ValueChanged<String>? onQuickMenuAction;
  final OmniCardDensity? densityOverride;
  final bool? hoverPreviewEnabledOverride;
  final Duration hoverPreviewDelay;

  const OmniVideoCard({
    super.key,
    required this.item,
    required this.onTap,
    this.actionTooltip,
    this.actionSvgName,
    this.onActionTap,
    this.showMoreMenu = true,
    this.onQuickMenuAction,
    this.densityOverride,
    this.hoverPreviewEnabledOverride,
    this.hoverPreviewDelay = const Duration(milliseconds: 260),
  });

  @override
  State<OmniVideoCard> createState() => _OmniVideoCardState();
}

class _OmniVideoCardState extends State<OmniVideoCard> {
  final ValueNotifier<bool> _hovered = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _pressed = ValueNotifier<bool>(false);
  final ValueNotifier<double?> _scrubRatio = ValueNotifier<double?>(null);
  final ValueNotifier<OmniVideoShotData?> _shotData =
      ValueNotifier<OmniVideoShotData?>(null);
  late final Listenable _interactionListenable =
      Listenable.merge(<Listenable>[_hovered, _pressed]);
  late final Listenable _previewListenable =
      Listenable.merge(<Listenable>[_scrubRatio, _shotData]);

  Timer? _hoverPreviewTimer;
  bool _shotRequested = false;

  @override
  void didUpdateWidget(covariant OmniVideoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.bvid != widget.item.bvid) {
      _hoverPreviewTimer?.cancel();
      _hoverPreviewTimer = null;
      _scrubRatio.value = null;
      _shotData.value = null;
      _shotRequested = false;
    }
  }

  @override
  void dispose() {
    _hoverPreviewTimer?.cancel();
    _hovered.dispose();
    _pressed.dispose();
    _scrubRatio.dispose();
    _shotData.dispose();
    super.dispose();
  }

  void _scheduleHoverPreview(OmniCardActionScope? scope) {
    final enabled =
        widget.hoverPreviewEnabledOverride ??
        scope?.cardHoverPreviewEnabled ??
        true;
    if (!enabled ||
        widget.item.bvid.isEmpty ||
        widget.item.durationSeconds <= 0 ||
        scope?.resolveVideoShot == null) {
      return;
    }
    if (_shotData.value != null) return;
    final cached = scope!.peekVideoShot?.call(widget.item.bvid);
    if (cached != null) {
      _shotData.value = cached;
      _shotRequested = true;
      return;
    }
    if (_shotRequested) return;
    _hoverPreviewTimer?.cancel();
    _hoverPreviewTimer = Timer(
      widget.hoverPreviewDelay,
      () => unawaited(_fetchHoverShot(scope)),
    );
  }

  Future<void> _fetchHoverShot(OmniCardActionScope scope) async {
    if (!mounted || !_hovered.value || _shotRequested) return;
    _shotRequested = true;
    final data = await scope.resolveVideoShot!(
      widget.item.bvid,
      widget.item.cid,
    );
    if (mounted && _hovered.value && data != null) {
      _shotData.value = data;
    }
  }

  void _handleQuickMenu(String action) {
    if (widget.onQuickMenuAction != null) {
      widget.onQuickMenuAction!(action);
      return;
    }
    if (action == 'copy_bvid' && widget.item.bvid.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: widget.item.bvid));
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        SnackBar(content: Text('已复制 ${widget.item.bvid}')),
      );
      return;
    }
    final scope = OmniCardActionScope.maybeOf(context);
    if (scope == null) return;
    if (action == 'listen_audio') {
      scope.onListenAudio?.call(widget.item);
    } else if (action == 'enqueue_audio') {
      scope.onEnqueueAudio?.call(widget.item);
    } else if (action == 'not_interested') {
      scope.onNotInterested?.call(widget.item);
    } else if (action == 'block_up') {
      scope.onBlockUp?.call(widget.item);
    } else if (action == 'block_keyword') {
      scope.onBlockKeyword?.call(widget.item);
    }
  }

  static const List<Color> _avatarPalette = <Color>[
    Color(0xFFFA7298),
    Color(0xFF23ABE0),
    Color(0xFF5B7FFF),
    Color(0xFF34C759),
    Color(0xFFFF9500),
    Color(0xFFAF52DE),
    Color(0xFF00BFA5),
  ];

  Color _avatarTintFor(String name) {
    if (name.isEmpty) return _avatarPalette.first;
    var hash = 0;
    for (final unit in name.codeUnits) {
      hash = (hash * 31 + unit) & 0x7FFFFFFF;
    }
    return _avatarPalette[hash % _avatarPalette.length];
  }

  String _avatarInitialFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'UP';
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final item = widget.item;
    final scope = OmniCardActionScope.maybeOf(context);
    final density =
        widget.densityOverride ?? scope?.cardDensity ?? OmniCardDensity.standard;
    final hoverPreviewEnabled =
        widget.hoverPreviewEnabledOverride ??
        scope?.cardHoverPreviewEnabled ??
        true;
    final mutedColor = isDark
        ? OmniThemeTokens.textSecondaryDark
        : OmniThemeTokens.textSecondaryLight;
    final subtleMetaColor = isDark
        ? OmniThemeTokens.textTertiaryDark
        : OmniThemeTokens.textTertiaryLight;
    final avatarTint = _avatarTintFor(item.authorName);

    final cardContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            density.coverInset,
            density.coverInset,
            density.coverInset,
            0,
          ),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: LayoutBuilder(
              builder: (context, coverConstraints) {
                final coverW = coverConstraints.maxWidth;
                return MouseRegion(
                  onEnter: (event) {
                    if (!hoverPreviewEnabled) return;
                    _scheduleHoverPreview(scope);
                    if (coverW > 0) {
                      _scrubRatio.value =
                          (event.localPosition.dx / coverW).clamp(0.0, 1.0);
                    }
                  },
                  onHover: (event) {
                    if (!hoverPreviewEnabled) return;
                    if (coverW > 0) {
                      _scrubRatio.value =
                          (event.localPosition.dx / coverW).clamp(0.0, 1.0);
                    }
                  },
                  onExit: (_) {
                    _hoverPreviewTimer?.cancel();
                    _hoverPreviewTimer = null;
                    _scrubRatio.value = null;
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(
                      OmniThemeTokens.mediaRadius,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ValueListenableBuilder<bool>(
                          valueListenable: _hovered,
                          builder: (context, isHovered, child) {
                            return AnimatedScale(
                              scale: isHovered ? 1.04 : 1.0,
                              duration: OmniMotion.medium,
                              curve: OmniMotion.continuity,
                              child: child,
                            );
                          },
                          child: _CoverImage(url: item.coverUrl),
                        ),
                        RepaintBoundary(
                          child: ListenableBuilder(
                            listenable: _previewListenable,
                            builder: (context, _) {
                              if (!hoverPreviewEnabled) {
                                return const SizedBox.shrink();
                              }
                              final ratio = _scrubRatio.value;
                              final shot = _shotData.value;
                              if (ratio == null ||
                                  shot == null ||
                                  item.durationSeconds <= 0) {
                                return const SizedBox.shrink();
                              }
                              final sec = (ratio * item.durationSeconds)
                                  .round()
                                  .clamp(0, item.durationSeconds);
                              final frame = shot.frameForSecond(sec);
                              if (frame == null) {
                                return const SizedBox.shrink();
                              }
                              return Stack(
                                fit: StackFit.expand,
                                children: [
                                  _CardSpriteFrame(
                                    key: Key('card_hover_sprite_${item.bvid}'),
                                    shot: shot,
                                    frame: frame,
                                  ),
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: 0,
                                    height: 3,
                                    child: Container(
                                      key: Key(
                                        'card_hover_scrub_bar_${item.bvid}',
                                      ),
                                      color: Colors.white24,
                                      alignment: Alignment.centerLeft,
                                      child: FractionallySizedBox(
                                        widthFactor: ratio,
                                        heightFactor: 1,
                                        child: ColoredBox(
                                          color: colorScheme.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: <double>[0.58, 1.0],
                          colors: <Color>[
                            Color(0x00000000),
                            Color(0x660F1219),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (item.tagText.isNotEmpty)
                    Positioned(
                      top: 7,
                      left: 7,
                      child: Container(
                        key: Key('card_tag_${item.bvid}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.90),
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color:
                                  colorScheme.primary.withValues(alpha: 0.30),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          item.tagText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            height: 1.1,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  if (widget.onActionTap != null)
                    ValueListenableBuilder<bool>(
                      valueListenable: _hovered,
                      builder: (context, isHovered, _) {
                        if (!isHovered) return const SizedBox.shrink();
                        return Positioned(
                          top: 6,
                          right: 6,
                          child: Tooltip(
                            message: widget.actionTooltip ?? '移除',
                            child: Material(
                              color: const Color(0xCC121316),
                              borderRadius: BorderRadius.circular(999),
                              child: InkWell(
                                key: Key('card_action_${item.bvid}'),
                                borderRadius: BorderRadius.circular(999),
                                onTap: () => widget.onActionTap!(item),
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: BiliSvg(
                                    widget.actionSvgName ??
                                        'ui/trash_delete_line',
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  if (item.durationSeconds > 0)
                              Positioned(
                                right: 7,
                                bottom: 7,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xBA0F1219),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: ListenableBuilder(
                                    listenable: _previewListenable,
                                    builder: (context, _) {
                                      final ratio = _scrubRatio.value;
                                      final shot = _shotData.value;
                                      final totalText =
                                          OmniVideoItem.formatDuration(
                                        item.durationSeconds,
                                      );
                                      final labelText = (hoverPreviewEnabled &&
                                              ratio != null &&
                                              shot != null)
                                          ? '${OmniVideoItem.formatDuration((ratio * item.durationSeconds).round().clamp(0, item.durationSeconds))} / $totalText'
                                          : totalText;
                                      return Text(
                                        labelText,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: <FontFeature>[
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                  ),
                ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        density.bodyPaddingH,
                        density.bodyPaddingV,
                        density.bodyPaddingH - 2,
                        density.bodyPaddingV,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: density.avatarSize,
                            height: density.avatarSize,
                            margin: const EdgeInsets.only(top: 1),
                            decoration: BoxDecoration(
                              color: avatarTint.withValues(
                                alpha: isDark ? 0.24 : 0.14,
                              ),
                              shape: BoxShape.circle,
                            ),
                            clipBehavior: Clip.antiAlias,
                            alignment: Alignment.center,
                            child: item.authorFace.isNotEmpty
                                ? Image.network(
                                    item.authorFace,
                                    width: density.avatarSize,
                                    height: density.avatarSize,
                                    fit: BoxFit.cover,
                                    cacheWidth: 96,
                                    isAntiAlias: true,
                                    filterQuality: FilterQuality.medium,
                                    headers: const <String, String>{
                                      'referer': BiliEndpoints.biliReferer,
                                      'user-agent': BiliEndpoints.pcUserAgent,
                                    },
                                    errorBuilder: (_, _, _) => Center(
                                      child: Text(
                                        _avatarInitialFor(item.authorName),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: avatarTint,
                                        ),
                                      ),
                                    ),
                                  )
                                : Text(
                                    _avatarInitialFor(item.authorName),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: avatarTint,
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.topLeft,
                                    child: ValueListenableBuilder<bool>(
                                      valueListenable: _hovered,
                                      builder: (context, isHovered, _) {
                                        return Text(
                                          item.title.isEmpty
                                              ? item.bvid
                                              : item.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.bodyMedium?.copyWith(
                                            fontSize: density.titleFontSize,
                                            fontWeight: FontWeight.w600,
                                            height: 1.35,
                                            color: isHovered
                                                ? colorScheme.primary
                                                : colorScheme.onSurface,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.authorName.isEmpty
                                            ? '未知 UP 主'
                                            : item.authorName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodySmall?.copyWith(
                                          fontSize: 12,
                                          color: mutedColor,
                                        ),
                                      ),
                                    ),
                                    if (widget.showMoreMenu)
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () {},
                                        child: SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: PopupMenuButton<String>(
                                            key: Key('card_more_${item.bvid}'),
                                            tooltip: '更多操作',
                                            padding: EdgeInsets.zero,
                                            iconSize: 14,
                                            onSelected: _handleQuickMenu,
                                            itemBuilder: (context) {
                                              final scope =
                                                  OmniCardActionScope.maybeOf(
                                                context,
                                              );
                                              return <PopupMenuEntry<String>>[
                                                if (scope?.onListenAudio !=
                                                    null)
                                                  const PopupMenuItem<String>(
                                                    value: 'listen_audio',
                                                    child: Text('纯音频播放'),
                                                  ),
                                                if (scope?.onEnqueueAudio !=
                                                    null)
                                                  const PopupMenuItem<String>(
                                                    value: 'enqueue_audio',
                                                    child: Text('加入听视频队列'),
                                                  ),
                                                if (scope?.onNotInterested !=
                                                    null)
                                                  const PopupMenuItem<String>(
                                                    value: 'not_interested',
                                                    child: Text('不感兴趣'),
                                                  ),
                                                if (scope?.onBlockUp != null &&
                                                    item.authorMid > 0)
                                                  const PopupMenuItem<String>(
                                                    value: 'block_up',
                                                    child: Text('屏蔽该 UP 主'),
                                                  ),
                                                if (scope?.onBlockKeyword !=
                                                    null)
                                                  const PopupMenuItem<String>(
                                                    value: 'block_keyword',
                                                    child: Text('按关键词屏蔽'),
                                                  ),
                                                const PopupMenuItem<String>(
                                                  value: 'copy_bvid',
                                                  child: Text('复制 BV 号'),
                                                ),
                                              ];
                                            },
                                            child: Center(
                                              child: BiliSvg(
                                                'ui/more_vertical_fill',
                                                size: 14,
                                                color: mutedColor,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                if (item.viewCount > 0 ||
                                    item.danmakuCount > 0 ||
                                    item.pubDateText.isNotEmpty)
                                  Row(
                                    children: [
                                      if (item.viewCount > 0) ...[
                                        BiliSvg(
                                          'bilibili/view-count',
                                          size: 12,
                                          color: subtleMetaColor,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          OmniVideoItem.formatCount(
                                            item.viewCount,
                                          ),
                                          style: textTheme.bodySmall?.copyWith(
                                            fontSize: 11,
                                            color: subtleMetaColor,
                                            fontFeatures: const <FontFeature>[
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                      if (item.danmakuCount > 0) ...[
                                        const SizedBox(width: 8),
                                        BiliSvg(
                                          'ui/playdata_square_line',
                                          size: 11.5,
                                          color: subtleMetaColor,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          OmniVideoItem.formatCount(
                                            item.danmakuCount,
                                          ),
                                          style: textTheme.bodySmall?.copyWith(
                                            fontSize: 11,
                                            color: subtleMetaColor,
                                            fontFeatures: const <FontFeature>[
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                      if (item.pubDateText.isNotEmpty) ...[
                                        const Spacer(),
                                        Text(
                                          item.pubDateText,
                                          style: textTheme.bodySmall?.copyWith(
                                            fontSize: 11,
                                            color: subtleMetaColor,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );

    final normalBorderColor = OmniThemeTokens.hairlineColor(context);
    final hoverBorderColor =
        colorScheme.primary.withValues(alpha: isDark ? 0.45 : 0.36);
    final normalShadow = OmniThemeTokens.cardShadow(theme.brightness);
    final hoverShadow = OmniThemeTokens.cardHoverShadow(theme.brightness);

    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) => _hovered.value = true,
        onExit: (_) {
          _hovered.value = false;
          _pressed.value = false;
        },
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _pressed.value = true,
          onTapUp: (_) => _pressed.value = false,
          onTapCancel: () => _pressed.value = false,
          onTap: () => widget.onTap(item),
          child: ListenableBuilder(
            listenable: _interactionListenable,
            child: cardContent,
            builder: (context, child) {
              final isHovered = _hovered.value;
              final isPressed = _pressed.value;
              final scale = isPressed ? 0.985 : (isHovered ? 1.012 : 1.0);
              return AnimatedScale(
                scale: scale,
                duration: OmniMotion.fast,
                curve: OmniMotion.continuity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(
                      OmniThemeTokens.cardRadius,
                    ),
                    border: Border.all(
                      color: isHovered ? hoverBorderColor : normalBorderColor,
                      width: 1.0,
                    ),
                    boxShadow: isHovered ? hoverShadow : normalShadow,
                  ),
                  child: child,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CoverImage extends StatelessWidget {
  final String url;

  const _CoverImage({required this.url});

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: OmniThemeTokens.softFillColor(context),
      child: Center(
        child: BiliSvg(
          'ui/video_archive_line',
          size: 32,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );

    if (url.isEmpty) {
      return fallback;
    }

    return Image.network(
      url,
      fit: BoxFit.cover,
      cacheWidth: 640,
      isAntiAlias: true,
      filterQuality: FilterQuality.medium,
      headers: const <String, String>{
        'referer': BiliEndpoints.biliReferer,
        'user-agent': BiliEndpoints.pcUserAgent,
      },
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

class _CardSpriteFrame extends StatelessWidget {
  final OmniVideoShotData shot;
  final ({String imageUrl, int col, int row}) frame;

  const _CardSpriteFrame({
    super.key,
    required this.shot,
    required this.frame,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        if (w <= 0 || h <= 0) return const SizedBox.shrink();
        final sheetW = w * shot.imgXLen;
        final sheetH = h * shot.imgYLen;
        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: sheetW,
            maxWidth: sheetW,
            minHeight: sheetH,
            maxHeight: sheetH,
            child: Transform.translate(
              offset: Offset(-frame.col * w, -frame.row * h),
              child: Image.network(
                frame.imageUrl,
                width: sheetW,
                height: sheetH,
                fit: BoxFit.fill,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                headers: const <String, String>{
                  'referer': BiliEndpoints.biliReferer,
                  'user-agent': BiliEndpoints.pcUserAgent,
                },
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
    );
  }
}
