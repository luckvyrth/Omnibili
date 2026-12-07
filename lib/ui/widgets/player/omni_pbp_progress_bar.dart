import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/models/video_detail.dart';
import '../../../core/models/video_item.dart';
import '../../../core/state/app_controller.dart';
import '../bili_icons.dart';

/// Colored highlight segment overlaid onto the scrub track (e.g. SponsorBlock
/// intro / sponsor / self-promo segments).
class OmniProgressHighlightSegment {
  final double startSeconds;
  final double endSeconds;
  final Color color;
  final String label;

  const OmniProgressHighlightSegment({
    required this.startSeconds,
    required this.endSeconds,
    required this.color,
    required this.label,
  });
}

/// Persistent 3px bottom-edge hairline progress bar displayed when player
/// controls are auto-hidden.
class OmniBottomHairlineProgressBar extends StatelessWidget {
  final Duration position;
  final Duration duration;
  final Color accentColor;
  final bool showSponsorSegments;
  final List<OmniProgressHighlightSegment> highlightSegments;

  const OmniBottomHairlineProgressBar({
    super.key,
    required this.position,
    required this.duration,
    required this.accentColor,
    this.showSponsorSegments = true,
    this.highlightSegments = const <OmniProgressHighlightSegment>[],
  });

  @override
  Widget build(BuildContext context) {
    final totalMs = duration.inMilliseconds.clamp(1, 86400000);
    final posMs = position.inMilliseconds.clamp(0, totalMs);
    final progress = (posMs / totalMs).clamp(0.0, 1.0);
    final totalSec = (totalMs / 1000.0).clamp(0.001, 86400.0);

    return IgnorePointer(
      child: SizedBox(
        key: const Key('player_bottom_hairline_bar'),
        height: 3.0,
        width: double.infinity,
        child: CustomPaint(
          painter: _BottomHairlinePainter(
            progress: progress,
            totalSeconds: totalSec,
            accentColor: accentColor,
            segments: showSponsorSegments
                ? highlightSegments
                : const <OmniProgressHighlightSegment>[],
          ),
        ),
      ),
    );
  }
}

/// Video scrub bar supporting 12 selectable styles, high-energy (`pbp`)
/// waveform, SponsorBlock skip-segment overlays, chapter markers, and
/// hover/drag sprite thumbnail + timestamp preview.
class OmniPbpProgressBar extends StatefulWidget {
  final Duration position;
  final Duration duration;
  final OmniHighEnergyData? highEnergyData;
  final bool showHighEnergy;
  final OmniVideoShotData? videoShotData;
  final List<OmniVideoChapter> chapters;
  final List<Widget> extraOverlays;
  final OmniProgressBarStyle style;
  final bool autoHideThumb;
  final bool showSponsorSegments;
  final List<OmniProgressHighlightSegment> highlightSegments;
  final ValueChanged<Duration>? onScrubbing;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onInteract;

  const OmniPbpProgressBar({
    super.key,
    required this.position,
    required this.duration,
    this.highEnergyData,
    this.showHighEnergy = true,
    this.videoShotData,
    this.chapters = const <OmniVideoChapter>[],
    this.extraOverlays = const <Widget>[],
    this.style = OmniProgressBarStyle.classic,
    this.autoHideThumb = false,
    this.showSponsorSegments = true,
    this.highlightSegments = const <OmniProgressHighlightSegment>[],
    this.onScrubbing,
    required this.onSeek,
    required this.onInteract,
  });

  @override
  State<OmniPbpProgressBar> createState() => _OmniPbpProgressBarState();
}

class _OmniPbpProgressBarState extends State<OmniPbpProgressBar> {
  final ValueNotifier<double?> _hoverRatio = ValueNotifier<double?>(null);
  final ValueNotifier<double?> _dragMs = ValueNotifier<double?>(null);
  final ValueNotifier<bool> _isDragging = ValueNotifier<bool>(false);
  late final Listenable _paintRepaint = Listenable.merge(
    <Listenable>[_hoverRatio, _dragMs, _isDragging],
  );
  List<double> _cachedSamples = const <double>[];

  @override
  void initState() {
    super.initState();
    _syncSamplesCache();
  }

  @override
  void didUpdateWidget(covariant OmniPbpProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.highEnergyData, widget.highEnergyData)) {
      _syncSamplesCache();
    }
  }

  void _syncSamplesCache() {
    final data = widget.highEnergyData;
    if (data != null && data.events.length >= 2) {
      _cachedSamples = data.normalizedSamples();
    } else {
      _cachedSamples = const <double>[];
    }
  }

  @override
  void dispose() {
    _hoverRatio.dispose();
    _dragMs.dispose();
    _isDragging.dispose();
    super.dispose();
  }

  void _updateHover(Offset localPos, double width) {
    if (width <= 0) return;
    final ratio = (localPos.dx / width).clamp(0.0, 1.0);
    if (_hoverRatio.value != ratio) {
      _hoverRatio.value = ratio;
    }
  }

  OmniProgressHighlightSegment? _segmentAtSecond(double sec) {
    if (!widget.showSponsorSegments) return null;
    for (final seg in widget.highlightSegments) {
      if (sec >= seg.startSeconds && sec <= seg.endSeconds) {
        return seg;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = widget.duration.inMilliseconds.clamp(1, 86400000);
    final posMs = widget.position.inMilliseconds.clamp(0, totalMs);
    final totalSeconds = (totalMs / 1000.0).clamp(0.001, 86400.0);
    final hasHighEnergy =
        widget.showHighEnergy && _cachedSamples.length >= 2;
    final showTopWaveform = hasHighEnergy &&
        widget.style != OmniProgressBarStyle.pbpGlow &&
        widget.style != OmniProgressBarStyle.barEq;
    final accent = Theme.of(context).colorScheme.primary;
    final visibleSegments = widget.showSponsorSegments
        ? widget.highlightSegments
        : const <OmniProgressHighlightSegment>[];

    return RepaintBoundary(
      child: SelectionContainer.disabled(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final barWidth = constraints.maxWidth.clamp(1.0, 4096.0);

            return Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.bottomCenter,
              children: [
                ValueListenableBuilder<double?>(
                  valueListenable: _hoverRatio,
                  builder: (context, hoverRatio, _) {
                    if (hoverRatio == null) return const SizedBox.shrink();
                    final hoverSec = ((hoverRatio * totalMs) / 1000.0).round();
                    return _buildHoverPreview(
                      barWidth: barWidth,
                      ratio: hoverRatio,
                      seconds: hoverSec,
                      exactSeconds: (hoverRatio * totalMs) / 1000.0,
                    );
                  },
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showTopWaveform)
                      IgnorePointer(
                        child: SizedBox(
                          height: 18,
                          width: double.infinity,
                          child: CustomPaint(
                            key: const Key('player_pbp_waveform'),
                            painter: _HighEnergyPainter(
                              samples: _cachedSamples,
                              baseProgress: (posMs / totalMs).clamp(0.0, 1.0),
                              totalMs: totalMs,
                              dragMs: _dragMs,
                              accentColor: accent,
                              repaint: _dragMs,
                            ),
                          ),
                        ),
                      ),
                    MouseRegion(
                      onHover: (event) =>
                          _updateHover(event.localPosition, barWidth),
                      onExit: (_) {
                        if (_hoverRatio.value != null) {
                          _hoverRatio.value = null;
                        }
                      },
                      child: SizedBox(
                        height: 24,
                        child: Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            IgnorePointer(
                              child: SizedBox.expand(
                                child: CustomPaint(
                                  key: Key(
                                    'player_progress_style_${widget.style.storageValue}',
                                  ),
                                  painter: _StyledProgressBarPainter(
                                    style: widget.style,
                                    basePosMs: posMs.toDouble(),
                                    totalMs: totalMs.toDouble(),
                                    hoverRatioListenable: _hoverRatio,
                                    dragMsListenable: _dragMs,
                                    isDraggingListenable: _isDragging,
                                    autoHideThumb: widget.autoHideThumb,
                                    accentColor: accent,
                                    totalSeconds: totalSeconds,
                                    chapters: widget.chapters,
                                    segments: visibleSegments,
                                    pbpSamples: hasHighEnergy
                                        ? _cachedSamples
                                        : const <double>[],
                                    repaint: _paintRepaint,
                                  ),
                                ),
                              ),
                            ),
                            if (widget.style == OmniProgressBarStyle.biliTv)
                              ListenableBuilder(
                                listenable: _paintRepaint,
                                builder: (context, _) {
                                  final isHot = _hoverRatio.value != null ||
                                      _isDragging.value;
                                  final showThumb =
                                      !widget.autoHideThumb || isHot;
                                  if (!showThumb) {
                                    return const SizedBox.shrink();
                                  }
                                  final activeMs =
                                      (_dragMs.value ?? posMs.toDouble())
                                          .clamp(0.0, totalMs.toDouble());
                                  final progress = activeMs / totalMs;
                                  return Positioned(
                                    left: (progress * barWidth - 11).clamp(
                                      0.0,
                                      (barWidth - 22).clamp(0.0, 4096.0),
                                    ),
                                    child: IgnorePointer(
                                      child: AnimatedScale(
                                        scale: isHot ? 1.15 : 1.0,
                                        duration:
                                            const Duration(milliseconds: 140),
                                        child: Container(
                                          key: const Key(
                                            'progress_bili_tv_thumb',
                                          ),
                                          width: 22,
                                          height: 18,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(5),
                                            border: Border.all(
                                              color: accent,
                                              width: 1.5,
                                            ),
                                            boxShadow: const <BoxShadow>[
                                              BoxShadow(
                                                color: Color(0x44000000),
                                                blurRadius: 4,
                                                offset: Offset(0, 1),
                                              ),
                                            ],
                                          ),
                                          child: Center(
                                            child: BiliSvg(
                                              'ui/brandtv_normal_line',
                                              size: 13,
                                              color: accent,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            if (widget.chapters.isNotEmpty)
                              IgnorePointer(
                                child: CustomPaint(
                                  key: const Key('player_chapter_ticks'),
                                  size: const Size(double.infinity, 24),
                                  painter: _ChapterTicksPainter(
                                    chapters: widget.chapters,
                                    totalSeconds: totalSeconds,
                                  ),
                                ),
                              ),
                            ...widget.extraOverlays,
                            ValueListenableBuilder<double?>(
                              valueListenable: _dragMs,
                              builder: (context, dragMs, _) {
                                final sliderVal =
                                    (dragMs ?? posMs.toDouble())
                                        .clamp(0.0, totalMs.toDouble());
                                return SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 4.0,
                                    trackShape:
                                        const _FullWidthSliderTrackShape(),
                                    activeTrackColor: Colors.transparent,
                                    inactiveTrackColor: Colors.transparent,
                                    thumbColor: Colors.transparent,
                                    overlayColor: Colors.transparent,
                                    thumbShape: const RoundSliderThumbShape(
                                      enabledThumbRadius: 7,
                                      elevation: 0,
                                      pressedElevation: 0,
                                    ),
                                    overlayShape:
                                        const RoundSliderOverlayShape(
                                      overlayRadius: 10,
                                    ),
                                  ),
                                  child: Slider(
                                    value: sliderVal,
                                    max: totalMs.toDouble(),
                                    onChangeStart: (v) {
                                      _isDragging.value = true;
                                      _dragMs.value = v;
                                      _hoverRatio.value =
                                          (v / totalMs).clamp(0.0, 1.0);
                                      widget.onInteract();
                                    },
                                    onChanged: (v) {
                                      widget.onInteract();
                                      _dragMs.value = v;
                                      _hoverRatio.value =
                                          (v / totalMs).clamp(0.0, 1.0);
                                      widget.onScrubbing?.call(
                                        Duration(milliseconds: v.round()),
                                      );
                                    },
                                    onChangeEnd: (v) {
                                      _isDragging.value = false;
                                      _dragMs.value = null;
                                      widget.onSeek(
                                        Duration(milliseconds: v.round()),
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  OmniVideoChapter? _chapterForSecond(int seconds) {
    for (final ch in widget.chapters) {
      if (seconds >= ch.fromSeconds && seconds <= ch.toSeconds) {
        return ch;
      }
    }
    return null;
  }

  Widget _buildHoverPreview({
    required double barWidth,
    required double ratio,
    required int seconds,
    required double exactSeconds,
  }) {
    final frame = widget.videoShotData?.frameForSecond(seconds);
    final hasSprite = frame != null && widget.videoShotData != null;
    final chapter = _chapterForSecond(seconds);
    final hasChapter = chapter != null && chapter.title.isNotEmpty;
    final sponsorSeg = _segmentAtSecond(exactSeconds);
    final cardWidth = hasSprite
        ? 160.0
        : ((hasChapter || sponsorSeg != null) ? 188.0 : 58.0);
    final centerX =
        (ratio * barWidth).clamp(cardWidth / 2, barWidth - cardWidth / 2);
    final left = (centerX - cardWidth / 2)
        .clamp(0.0, (barWidth - cardWidth).clamp(0.0, 4096.0));
    final timeLabel = OmniVideoItem.formatDuration(seconds);

    return Positioned(
      left: left,
      bottom: 28,
      child: IgnorePointer(
        child: Container(
          key: const Key('player_scrub_preview'),
          width: cardWidth,
          decoration: BoxDecoration(
            color: const Color(0xE6141518),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white24, width: 1.0),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: hasSprite
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SpritePreviewTile(
                      shot: widget.videoShotData!,
                      frame: frame,
                      timeLabel: timeLabel,
                    ),
                    if (hasChapter)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                        child: Text(
                          chapter.title,
                          key: const Key('player_scrub_chapter_title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    if (sponsorSeg != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 5),
                        child: Text(
                          '空降助手 · ${sponsorSeg.label}',
                          key: const Key('player_scrub_sponsor_label'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: sponsorSeg.color,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasChapter) ...[
                        Text(
                          chapter.title,
                          key: const Key('player_scrub_chapter_title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                      ],
                      if (sponsorSeg != null) ...[
                        Text(
                          '空降助手 · ${sponsorSeg.label}',
                          key: const Key('player_scrub_sponsor_label'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: sponsorSeg.color,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                      ],
                      Center(
                        child: Text(
                          timeLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFeatures: <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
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

class _FullWidthSliderTrackShape extends SliderTrackShape
    with BaseSliderTrackShape {
  const _FullWidthSliderTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 4.0;
    final trackLeft = offset.dx;
    final trackTop =
        offset.dy + (parentBox.size.height - trackHeight) / 2;
    final trackWidth = parentBox.size.width;
    return Rect.fromLTWH(trackLeft, trackTop, trackWidth, trackHeight);
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
  }) {}
}

class _StyledProgressBarPainter extends CustomPainter {
  final OmniProgressBarStyle style;
  final double basePosMs;
  final double totalMs;
  final ValueNotifier<double?> hoverRatioListenable;
  final ValueNotifier<double?> dragMsListenable;
  final ValueNotifier<bool> isDraggingListenable;
  final bool autoHideThumb;
  final Color accentColor;
  final double totalSeconds;
  final List<OmniVideoChapter> chapters;
  final List<OmniProgressHighlightSegment> segments;
  final List<double> pbpSamples;

  final Paint _paint = Paint();
  final Paint _strokePaint = Paint()..style = PaintingStyle.stroke;

  static const List<double> _fallbackEqContour = <double>[
    0.25, 0.35, 0.42, 0.58, 0.72, 0.54, 0.36, 0.40, 0.65, 0.88, 0.94, 0.72,
    0.48, 0.42, 0.60, 0.82, 0.96, 0.78, 0.50, 0.38, 0.52, 0.76, 0.68, 0.45,
    0.38, 0.56, 0.80, 0.62, 0.40, 0.30,
  ];

  _StyledProgressBarPainter({
    required this.style,
    required this.basePosMs,
    required this.totalMs,
    required this.hoverRatioListenable,
    required this.dragMsListenable,
    required this.isDraggingListenable,
    required this.autoHideThumb,
    required this.accentColor,
    required this.totalSeconds,
    required this.chapters,
    required this.segments,
    required this.pbpSamples,
    required Listenable repaint,
  }) : super(repaint: repaint);

  double get _activeProgress {
    final ms = (dragMsListenable.value ?? basePosMs).clamp(0.0, totalMs);
    return (ms / totalMs).clamp(0.0, 1.0);
  }

  double? get _hoverRatio => hoverRatioListenable.value;
  bool get _isHot => _hoverRatio != null || isDraggingListenable.value;
  bool get _showThumb => !autoHideThumb || _isHot;

  List<(double start, double end, Color color)> _segmentRatios() {
    if (segments.isEmpty || totalSeconds <= 0) return const [];
    final out = <(double, double, Color)>[];
    for (final s in segments) {
      final r0 = (s.startSeconds / totalSeconds).clamp(0.0, 1.0);
      final r1 = (s.endSeconds / totalSeconds).clamp(0.0, 1.0);
      if (r1 > r0) {
        out.add((r0, r1, s.color));
      }
    }
    return out;
  }

  void _paintSegmentsOnTrack(
    Canvas canvas,
    double width,
    double centerY,
    double trackHeight, {
    double verticalInset = 0,
  }) {
    final segs = _segmentRatios();
    if (segs.isEmpty) return;
    final h = (trackHeight - verticalInset * 2).clamp(2.0, trackHeight);
    final r = Radius.circular(h / 2);
    _paint
      ..style = PaintingStyle.fill
      ..shader = null;
    for (final seg in segs) {
      final x0 = seg.$1 * width;
      final w = math.max(3.0, (seg.$2 - seg.$1) * width);
      _paint.color = seg.$3.withValues(alpha: 0.92);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x0, centerY - h / 2, w, h),
          r,
        ),
        _paint,
      );
    }
  }

  void _paintGhostHover(
    Canvas canvas,
    double width,
    double centerY,
    double trackHeight,
  ) {
    final progress = _activeProgress;
    final hr = _hoverRatio;
    if (hr == null || hr <= progress) return;
    final r = Radius.circular(trackHeight / 2);
    final x0 = progress * width;
    final w = (hr - progress) * width;
    _paint
      ..style = PaintingStyle.fill
      ..shader = null
      ..color = Colors.white.withValues(alpha: 0.24);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x0, centerY - trackHeight / 2, w, trackHeight),
        r,
      ),
      _paint,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    final cy = h / 2;
    final progress = _activeProgress;
    final isHot = _isHot;
    final showThumb = _showThumb;
    final playX = (progress * w).clamp(0.0, w);

    _paint
      ..style = PaintingStyle.fill
      ..shader = null;

    switch (style) {
      case OmniProgressBarStyle.classic:
        final th = isHot ? 5.0 : 3.2;
        final rad = Radius.circular(th / 2);
        _paint.color = Colors.white.withValues(alpha: 0.22);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, cy - th / 2, w, th),
            rad,
          ),
          _paint,
        );
        _paintGhostHover(canvas, w, cy, th);
        if (playX > 0) {
          _paint.color = accentColor;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(0, cy - th / 2, playX, th),
              rad,
            ),
            _paint,
          );
        }
        _paintSegmentsOnTrack(canvas, w, cy, th);
        if (showThumb) {
          if (isHot) {
            _paint.color = accentColor.withValues(alpha: 0.28);
            canvas.drawCircle(Offset(playX, cy), 9.5, _paint);
          }
          _paint.color = Colors.white;
          canvas.drawCircle(
            Offset(playX, cy),
            isHot ? 6.5 : 5.0,
            _paint,
          );
          _strokePaint
            ..color = accentColor
            ..strokeWidth = 1.8
            ..strokeCap = StrokeCap.butt;
          canvas.drawCircle(
            Offset(playX, cy),
            isHot ? 6.5 : 5.0,
            _strokePaint,
          );
        }

      case OmniProgressBarStyle.biliTv:
        final th = isHot ? 5.0 : 3.5;
        final rad = Radius.circular(th / 2);
        _paint.color = Colors.white.withValues(alpha: 0.22);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, cy - th / 2, w, th),
            rad,
          ),
          _paint,
        );
        _paintGhostHover(canvas, w, cy, th);
        if (playX > 0) {
          final rect = Rect.fromLTWH(0, cy - th / 2, playX, th);
          _paint.shader = LinearGradient(
            colors: <Color>[
              accentColor,
              Color.lerp(accentColor, Colors.white, 0.28)!,
            ],
          ).createShader(rect);
          canvas.drawRRect(RRect.fromRectAndRadius(rect, rad), _paint);
          _paint.shader = null;
        }
        _paintSegmentsOnTrack(canvas, w, cy, th);

      case OmniProgressBarStyle.liquidGlass:
        final th = isHot ? 7.0 : 5.0;
        final rad = Radius.circular(th / 2);
        final fullRect = Rect.fromLTWH(0, cy - th / 2, w, th);
        _paint.color = Colors.white.withValues(alpha: 0.20);
        canvas.drawRRect(RRect.fromRectAndRadius(fullRect, rad), _paint);
        _strokePaint
          ..color = Colors.white.withValues(alpha: 0.26)
          ..strokeWidth = 0.9
          ..strokeCap = StrokeCap.butt;
        canvas.drawRRect(RRect.fromRectAndRadius(fullRect, rad), _strokePaint);
        _paintGhostHover(canvas, w, cy, th);
        if (playX > 0) {
          final rect = Rect.fromLTWH(0, cy - th / 2, playX, th);
          _paint.shader = LinearGradient(
            colors: <Color>[accentColor, const Color(0xFF23ADE5)],
          ).createShader(rect);
          canvas.drawRRect(RRect.fromRectAndRadius(rect, rad), _paint);
          _paint.shader = null;
        }
        _paintSegmentsOnTrack(canvas, w, cy, th);
        if (showThumb) {
          final pillW = isHot ? 7.5 : 5.5;
          final pillH = isHot ? 16.0 : 13.0;
          _paint.color = accentColor.withValues(alpha: 0.32);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset(playX, cy),
                width: pillW + 4,
                height: pillH + 4,
              ),
              const Radius.circular(999),
            ),
            _paint,
          );
          _paint.color = Colors.white.withValues(alpha: 0.96);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset(playX, cy),
                width: pillW,
                height: pillH,
              ),
              const Radius.circular(999),
            ),
            _paint,
          );
        }

      case OmniProgressBarStyle.minimal:
        final th = isHot ? 7.0 : 3.0;
        final rad = Radius.circular(th / 2);
        _paint.color = Colors.white.withValues(alpha: 0.24);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, cy - th / 2, w, th),
            rad,
          ),
          _paint,
        );
        _paintGhostHover(canvas, w, cy, th);
        if (playX > 0) {
          _paint.color = Colors.white;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(0, cy - th / 2, playX, th),
              rad,
            ),
            _paint,
          );
        }
        _paintSegmentsOnTrack(canvas, w, cy, th);

      case OmniProgressBarStyle.segmented:
        _paintSegmented(canvas, w, cy, playX);

      case OmniProgressBarStyle.pbpGlow:
        _paintPbpGlow(canvas, w, h, cy, playX);

      case OmniProgressBarStyle.md3Wavy:
        _paintMd3Wavy(canvas, w, cy, playX);

      case OmniProgressBarStyle.md3Gap:
        _paintMd3Gap(canvas, w, cy, playX);

      case OmniProgressBarStyle.md3Thick:
        _paintMd3Thick(canvas, w, cy, playX);

      case OmniProgressBarStyle.barEq:
        _paintBarEq(canvas, w, h, cy);

      case OmniProgressBarStyle.auroraGlow:
        final th = isHot ? 5.5 : 3.5;
        final rad = Radius.circular(th / 2);
        _paint.color = Colors.white.withValues(alpha: 0.18);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, cy - th / 2, w, th),
            rad,
          ),
          _paint,
        );
        _paintGhostHover(canvas, w, cy, th);
        if (playX > 0) {
          final rect = Rect.fromLTWH(0, cy - th / 2, playX, th);
          _paint.shader = const LinearGradient(
            colors: <Color>[
              Color(0xFFFB7299),
              Color(0xFFA855F7),
              Color(0xFF23ADE5),
            ],
          ).createShader(rect);
          canvas.drawRRect(RRect.fromRectAndRadius(rect, rad), _paint);
          _paint.shader = null;
        }
        _paintSegmentsOnTrack(canvas, w, cy, th);
        if (showThumb) {
          _paint.color = const Color(0xFF23ADE5).withValues(alpha: 0.35);
          canvas.drawCircle(
            Offset(playX, cy),
            isHot ? 11.0 : 8.5,
            _paint,
          );
          _paint.color = Colors.white;
          canvas.drawCircle(
            Offset(playX, cy),
            isHot ? 6.0 : 4.5,
            _paint,
          );
        }

      case OmniProgressBarStyle.dotMatrix:
        _paintDotMatrix(canvas, w, cy, playX);
    }
  }

  void _paintSegmented(Canvas canvas, double w, double cy, double playX) {
    final hoverRatio = _hoverRatio;
    final showThumb = _showThumb;
    final isHot = _isHot;
    final segBounds = <(double, double)>[];
    if (chapters.length >= 2 && totalSeconds > 0) {
      for (final ch in chapters) {
        final r0 = (ch.fromSeconds / totalSeconds).clamp(0.0, 1.0);
        final r1 = (ch.toSeconds / totalSeconds).clamp(0.0, 1.0);
        if (r1 > r0) segBounds.add((r0, r1));
      }
    }
    if (segBounds.isEmpty) {
      segBounds.addAll(const <(double, double)>[
        (0.0, 0.24),
        (0.24, 0.52),
        (0.52, 0.78),
        (0.78, 1.0),
      ]);
    }
    const gap = 4.0;
    final sponsors = _segmentRatios();

    _paint
      ..style = PaintingStyle.fill
      ..shader = null;
    for (var i = 0; i < segBounds.length; i++) {
      final b = segBounds[i];
      final x0 = b.$1 * w + (i == 0 ? 0.0 : gap / 2);
      final x1 = b.$2 * w - (i == segBounds.length - 1 ? 0.0 : gap / 2);
      if (x1 <= x0) continue;
      final segHovered =
          hoverRatio != null && hoverRatio >= b.$1 && hoverRatio <= b.$2;
      final sh = segHovered ? 7.0 : 4.0;
      final r = Radius.circular(sh / 2);
      final segRect = Rect.fromLTWH(x0, cy - sh / 2, x1 - x0, sh);
      _paint.color = Colors.white.withValues(alpha: 0.22);
      canvas.drawRRect(RRect.fromRectAndRadius(segRect, r), _paint);
      final fillEnd = playX.clamp(x0, x1);
      if (fillEnd > x0) {
        _paint.color = accentColor;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x0, cy - sh / 2, fillEnd - x0, sh),
            r,
          ),
          _paint,
        );
      }
      for (final sp in sponsors) {
        final sx0 = math.max(x0, sp.$1 * w);
        final sx1 = math.min(x1, sp.$2 * w);
        if (sx1 > sx0) {
          _paint.color = sp.$3.withValues(alpha: 0.92);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(sx0, cy - sh / 2, sx1 - sx0, sh),
              r,
            ),
            _paint,
          );
        }
      }
    }
    if (showThumb) {
      _paint.color = Colors.white;
      canvas.drawCircle(
        Offset(playX, cy),
        isHot ? 6.0 : 4.8,
        _paint,
      );
    }
  }

  void _paintPbpGlow(
    Canvas canvas,
    double w,
    double h,
    double cy,
    double playX,
  ) {
    final showThumb = _showThumb;
    final samples = pbpSamples.length >= 2 ? pbpSamples : _fallbackEqContour;
    final baseY = h - 4.0;
    final path = Path()..moveTo(0, baseY);
    final stepX = w / (samples.length - 1);
    for (var i = 0; i < samples.length; i++) {
      final x = i * stepX;
      final y = baseY - (samples[i].clamp(0.0, 1.0) * (h - 6.0));
      if (i == 0) {
        path.lineTo(x, y);
      } else {
        final prevX = (i - 1) * stepX;
        final prevY = baseY - (samples[i - 1].clamp(0.0, 1.0) * (h - 6.0));
        final midX = (prevX + x) / 2;
        path.cubicTo(midX, prevY, midX, y, x, y);
      }
    }
    path.lineTo(w, baseY);
    path.close();

    _paint
      ..style = PaintingStyle.fill
      ..shader = null
      ..color = Colors.white.withValues(alpha: 0.16);
    canvas.drawPath(path, _paint);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, playX, h));
    _paint.color = accentColor.withValues(alpha: 0.68);
    canvas.drawPath(path, _paint);
    canvas.restore();

    _paint.color = Colors.white.withValues(alpha: 0.22);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, baseY - 1.5, w, 3.0),
        const Radius.circular(1.5),
      ),
      _paint,
    );
    if (playX > 0) {
      _paint.color = accentColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, baseY - 1.5, playX, 3.0),
          const Radius.circular(1.5),
        ),
        _paint,
      );
    }
    _paintSegmentsOnTrack(canvas, w, baseY, 3.4);
    if (showThumb) {
      _paint.color = Colors.white;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(playX - 1.2, 2, 2.4, h - 4),
          const Radius.circular(1.2),
        ),
        _paint,
      );
    }
  }

  Path _buildWavePath(double x0, double x1, double cy, double amp, double freq) {
    final path = Path();
    path.moveTo(x0, cy + math.sin(x0 * freq) * amp);
    const step = 2.0;
    for (var x = x0 + step; x < x1; x += step) {
      path.lineTo(x, cy + math.sin(x * freq) * amp);
    }
    path.lineTo(x1, cy + math.sin(x1 * freq) * amp);
    return path;
  }

  void _paintMd3Wavy(Canvas canvas, double w, double cy, double playX) {
    final showThumb = _showThumb;
    final isHot = _isHot;
    const amp = 3.0;
    const freq = (2 * math.pi) / 22.0; // Tight 22px MD3 wavelength
    final activeEnd = showThumb ? math.max(0.0, playX - 6.0) : playX;
    final inactiveStart = showThumb ? math.min(w, playX + 6.0) : playX;

    _strokePaint
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    if (inactiveStart < w) {
      _strokePaint.color = Colors.white.withValues(alpha: 0.25);
      canvas.drawLine(
        Offset(inactiveStart, cy),
        Offset(w, cy),
        _strokePaint,
      );
    }
    if (activeEnd > 0) {
      _strokePaint.color = accentColor;
      canvas.drawPath(
        _buildWavePath(0.0, activeEnd, cy, amp, freq),
        _strokePaint,
      );
    }
    // Bend SponsorBlock segments directly along the wave in played region,
    // and along the straight track in unplayed region.
    _strokePaint.strokeWidth = 3.8;
    for (final seg in _segmentRatios()) {
      final sx0 = seg.$1 * w;
      final sx1 = seg.$2 * w;
      _strokePaint.color = seg.$3.withValues(alpha: 0.94);
      final ax0 = math.max(0.0, sx0);
      final ax1 = math.min(activeEnd, sx1);
      if (ax1 > ax0) {
        canvas.drawPath(
          _buildWavePath(ax0, ax1, cy, amp, freq),
          _strokePaint,
        );
      }
      final ix0 = math.max(inactiveStart, sx0);
      final ix1 = math.min(w, sx1);
      if (ix1 > ix0) {
        canvas.drawLine(
          Offset(ix0, cy),
          Offset(ix1, cy),
          _strokePaint,
        );
      }
    }
    if (showThumb) {
      _paint
        ..style = PaintingStyle.fill
        ..shader = null
        ..color = Colors.white;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(playX, cy),
            width: isHot ? 4.2 : 3.5,
            height: isHot ? 18.0 : 15.0,
          ),
          const Radius.circular(2.5),
        ),
        _paint,
      );
    }
  }

  void _paintMd3Gap(Canvas canvas, double w, double cy, double playX) {
    final isHot = _isHot;
    final showThumb = _showThumb;
    final th = isHot ? 7.5 : 5.5;
    final rad = Radius.circular(th / 2);
    final gap = showThumb ? 5.5 : 0.0;
    final leftEnd = math.max(0.0, playX - gap);
    final rightStart = math.min(w, playX + gap);

    _paint
      ..style = PaintingStyle.fill
      ..shader = null;
    if (leftEnd > 0) {
      _paint.color = accentColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, cy - th / 2, leftEnd, th),
          rad,
        ),
        _paint,
      );
    }
    if (rightStart < w) {
      _paint.color = Colors.white.withValues(alpha: 0.24);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rightStart, cy - th / 2, w - rightStart, th),
          rad,
        ),
        _paint,
      );
      _paint.color = accentColor.withValues(alpha: 0.9);
      canvas.drawCircle(Offset(w - 4.0, cy), 2.0, _paint);
    }
    _paintSegmentsOnTrack(canvas, w, cy, th);
    if (showThumb) {
      _paint.color = Color.lerp(accentColor, Colors.white, 0.72)!;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(playX, cy),
            width: isHot ? 4.4 : 3.6,
            height: isHot ? 18.0 : 15.0,
          ),
          const Radius.circular(2.5),
        ),
        _paint,
      );
    }
  }

  void _paintMd3Thick(Canvas canvas, double w, double cy, double playX) {
    final isHot = _isHot;
    final showThumb = _showThumb;
    final th = isHot ? 13.5 : 10.5;
    final rad = Radius.circular(th / 2);
    final fullRect = Rect.fromLTWH(0, cy - th / 2, w, th);
    _paint
      ..style = PaintingStyle.fill
      ..shader = null
      ..color = Colors.white.withValues(alpha: 0.18);
    canvas.drawRRect(RRect.fromRectAndRadius(fullRect, rad), _paint);
    _paintGhostHover(canvas, w, cy, th);
    if (playX > 0) {
      _paint.color = accentColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, cy - th / 2, playX, th),
          rad,
        ),
        _paint,
      );
    }
    _paintSegmentsOnTrack(canvas, w, cy, th, verticalInset: 2.0);
    if (showThumb && playX > 6) {
      _paint.color = Colors.white.withValues(alpha: 0.95);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(playX - 4.5, cy),
            width: 3.0,
            height: th - 4.0,
          ),
          const Radius.circular(1.5),
        ),
        _paint,
      );
    }
  }

  void _paintBarEq(Canvas canvas, double w, double h, double cy) {
    final progress = _activeProgress;
    final hoverRatio = _hoverRatio;
    final showThumb = _showThumb;
    final samples = pbpSamples.length >= 2 ? pbpSamples : _fallbackEqContour;
    final sponsors = _segmentRatios();
    final count = math.max(30, (w / 7.0).floor());
    final step = w / (count - 1);

    _paint
      ..style = PaintingStyle.fill
      ..shader = null;
    for (var i = 0; i < count; i++) {
      final r = i / (count - 1);
      final sIdx = math.min(
        samples.length - 1,
        (r * (samples.length - 1)).floor(),
      );
      final barH = math.max(4.0, samples[sIdx].clamp(0.0, 1.0) * (h - 4.0));
      var color = r <= progress
          ? accentColor
          : Colors.white.withValues(alpha: 0.24);
      if (hoverRatio != null && r > progress && r <= hoverRatio) {
        color = Colors.white.withValues(alpha: 0.45);
      }
      for (final sp in sponsors) {
        if (r >= sp.$1 && r <= sp.$2) {
          color = sp.$3.withValues(alpha: 0.94);
          break;
        }
      }
      final x = (i * step).clamp(1.5, w - 1.5);
      _paint.color = color;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, cy), width: 3.0, height: barH),
          const Radius.circular(1.5),
        ),
        _paint,
      );
    }
    if (showThumb) {
      final playX = (progress * w).clamp(0.0, w);
      _paint.color = Colors.white;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(playX, cy), width: 2.6, height: h - 2),
          const Radius.circular(1.3),
        ),
        _paint,
      );
    }
  }

  void _paintDotMatrix(Canvas canvas, double w, double cy, double playX) {
    final progress = _activeProgress;
    final isHot = _isHot;
    final showThumb = _showThumb;
    final sponsors = _segmentRatios();
    final count = math.max(24, (w / 10.0).floor());
    final step = w / (count - 1);

    _paint
      ..style = PaintingStyle.fill
      ..shader = null;
    for (var i = 0; i < count; i++) {
      final r = i / (count - 1);
      var color = r <= progress
          ? accentColor
          : Colors.white.withValues(alpha: 0.24);
      var radius = r <= progress ? 2.3 : 1.7;
      for (final sp in sponsors) {
        if (r >= sp.$1 && r <= sp.$2) {
          color = sp.$3.withValues(alpha: 0.94);
          radius = 2.4;
          break;
        }
      }
      final x = (i * step).clamp(2.5, w - 2.5);
      _paint.color = color;
      canvas.drawCircle(Offset(x, cy), radius, _paint);
    }
    if (showThumb) {
      _paint.color = accentColor;
      canvas.drawCircle(
        Offset(playX, cy),
        isHot ? 7.2 : 6.0,
        _paint,
      );
      _paint.color = Colors.white;
      canvas.drawCircle(
        Offset(playX, cy),
        isHot ? 5.2 : 4.2,
        _paint,
      );
      _paint.color = const Color(0xFF141518);
      canvas.drawCircle(
        Offset(playX, cy),
        isHot ? 2.6 : 2.1,
        _paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StyledProgressBarPainter oldDelegate) {
    return oldDelegate.style != style ||
        oldDelegate.basePosMs != basePosMs ||
        oldDelegate.totalMs != totalMs ||
        oldDelegate.autoHideThumb != autoHideThumb ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.totalSeconds != totalSeconds ||
        oldDelegate.chapters != chapters ||
        oldDelegate.segments != segments ||
        oldDelegate.pbpSamples != pbpSamples;
  }
}

class _BottomHairlinePainter extends CustomPainter {
  static final Paint _paint = Paint();
  final double progress;
  final double totalSeconds;
  final Color accentColor;
  final List<OmniProgressHighlightSegment> segments;

  const _BottomHairlinePainter({
    required this.progress,
    required this.totalSeconds,
    required this.accentColor,
    required this.segments,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    _paint
      ..shader = null
      ..color = Colors.white.withValues(alpha: 0.16);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), _paint);
    final playW = (size.width * progress).clamp(0.0, size.width);
    if (playW > 0) {
      final rect = Rect.fromLTWH(0, 0, playW, size.height);
      _paint.shader = LinearGradient(
        colors: <Color>[accentColor, const Color(0xFF23ADE5)],
      ).createShader(rect);
      canvas.drawRect(rect, _paint);
      _paint.shader = null;
    }
    if (totalSeconds > 0 && segments.isNotEmpty) {
      for (final seg in segments) {
        final r0 = (seg.startSeconds / totalSeconds).clamp(0.0, 1.0);
        final r1 = (seg.endSeconds / totalSeconds).clamp(0.0, 1.0);
        if (r1 <= r0) continue;
        final x0 = r0 * size.width;
        final sw = math.max(2.0, (r1 - r0) * size.width);
        _paint.color = seg.color.withValues(alpha: 0.92);
        canvas.drawRect(Rect.fromLTWH(x0, 0, sw, size.height), _paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BottomHairlinePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.totalSeconds != totalSeconds ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.segments != segments;
  }
}

class _SpritePreviewTile extends StatelessWidget {
  final OmniVideoShotData shot;
  final ({String imageUrl, int col, int row}) frame;
  final String timeLabel;

  const _SpritePreviewTile({
    required this.shot,
    required this.frame,
    required this.timeLabel,
  });

  @override
  Widget build(BuildContext context) {
    const previewW = 160.0;
    const previewH = 90.0;
    final sheetW = previewW * shot.imgXLen;
    final sheetH = previewH * shot.imgYLen;

    return SizedBox(
      width: previewW,
      height: previewH,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: sheetW,
              maxWidth: sheetW,
              minHeight: sheetH,
              maxHeight: sheetH,
              child: Transform.translate(
                offset: Offset(
                  -frame.col * previewW,
                  -frame.row * previewH,
                ),
                child: Image.network(
                  frame.imageUrl,
                  width: sheetW,
                  height: sheetH,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          Positioned(
            right: 6,
            bottom: 5,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xCC000000),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                timeLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HighEnergyPainter extends CustomPainter {
  final List<double> samples;
  final double baseProgress;
  final int totalMs;
  final ValueNotifier<double?> dragMs;
  final Color accentColor;

  _HighEnergyPainter({
    required this.samples,
    required this.baseProgress,
    required this.totalMs,
    required this.dragMs,
    required this.accentColor,
    required Listenable repaint,
  }) : super(repaint: repaint);

  static final Paint _highEnergyPaint = Paint()..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.length < 2 || size.width <= 0 || size.height <= 0) return;

    final activeDrag = dragMs.value;
    final progress = activeDrag != null
        ? (activeDrag / totalMs).clamp(0.0, 1.0)
        : baseProgress;

    final path = Path();
    final stepX = size.width / (samples.length - 1);
    path.moveTo(0, size.height);
    path.lineTo(0, size.height * (1 - samples.first * 0.9));

    for (var i = 1; i < samples.length; i++) {
      final prevX = (i - 1) * stepX;
      final prevY = size.height * (1 - samples[i - 1] * 0.9);
      final curX = i * stepX;
      final curY = size.height * (1 - samples[i] * 0.9);
      final midX = (prevX + curX) / 2;
      path.cubicTo(midX, prevY, midX, curY, curX, curY);
    }
    path.lineTo(size.width, size.height);
    path.close();

    // Unplayed portion
    _highEnergyPaint.color = Colors.white.withValues(alpha: 0.22);
    canvas.drawPath(path, _highEnergyPaint);

    // Played portion clipped to progress
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(
        0,
        0,
        (size.width * progress).clamp(0.0, size.width),
        size.height,
      ),
    );
    _highEnergyPaint.color = accentColor.withValues(alpha: 0.52);
    canvas.drawPath(path, _highEnergyPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HighEnergyPainter oldDelegate) {
    return oldDelegate.samples != samples ||
        oldDelegate.baseProgress != baseProgress ||
        oldDelegate.totalMs != totalMs ||
        oldDelegate.accentColor != accentColor;
  }
}

class _ChapterTicksPainter extends CustomPainter {
  static final Paint _tickPaint = Paint()..strokeWidth = 2.0;
  final List<OmniVideoChapter> chapters;
  final double totalSeconds;

  const _ChapterTicksPainter({
    required this.chapters,
    required this.totalSeconds,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (chapters.isEmpty || totalSeconds <= 0 || size.width <= 0) return;
    _tickPaint.color = Colors.white.withValues(alpha: 0.85);
    final centerY = size.height / 2;
    for (final ch in chapters) {
      if (ch.fromSeconds <= 0) continue;
      final ratio = (ch.fromSeconds / totalSeconds).clamp(0.0, 1.0);
      final x = ratio * size.width;
      canvas.drawLine(
        Offset(x, centerY - 4),
        Offset(x, centerY + 4),
        _tickPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChapterTicksPainter oldDelegate) {
    return oldDelegate.chapters != chapters ||
        oldDelegate.totalSeconds != totalSeconds;
  }
}
