import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/models/danmaku_settings.dart';
import '../../core/plugin_api/danmaku_filter.dart';

export '../../core/models/danmaku_settings.dart';

double _subtitleReserveHeight(double canvasHeight, bool protectSubtitles) {
  if (protectSubtitles) {
    return math.min(canvasHeight * 0.28, math.max(28.0, canvasHeight * 0.18));
  }
  return math.min(56.0, canvasHeight * 0.12);
}

class _ActiveBullet {
  final DanmakuItem item;
  TextPainter painter;
  TextPainter? strokePainter;
  final int lane;
  double width;
  double speedScale;
  double elapsedSeconds = 0.0;

  _ActiveBullet({
    required this.item,
    required this.painter,
    this.strokePainter,
    required this.lane,
    required this.width,
    this.speedScale = 1.0,
  });

  bool get isScroll => item.mode != 4 && item.mode != 5;
  double get lifetimeSeconds => (isScroll ? 7.5 : 4.0) / speedScale;

  void disposePainters() {
    painter.dispose();
    strokePainter?.dispose();
  }

  Rect rectFor(
    Size canvasSize,
    double laneHeight, {
    required double bottomMargin,
  }) {
    final yTop = 12.0 + lane * laneHeight;
    final h = painter.height > 0 ? painter.height : laneHeight;
    if (item.mode == 5) {
      final x = (canvasSize.width - width) / 2;
      return Rect.fromLTWH(x, yTop, width, h);
    } else if (item.mode == 4) {
      final x = (canvasSize.width - width) / 2;
      final y = math.max(
        12.0,
        canvasSize.height - bottomMargin - (lane + 1) * laneHeight,
      );
      return Rect.fromLTWH(x, y, width, h);
    }
    final progress = elapsedSeconds / lifetimeSeconds;
    final totalDistance = canvasSize.width + width;
    final x = canvasSize.width - totalDistance * progress;
    return Rect.fromLTWH(x, yTop, width, h);
  }
}

/// Controller driving [OmniDanmakuOverlay] without rebuilding widget trees on
/// every frame.
class OmniDanmakuController extends ChangeNotifier {
  final List<DanmakuItem> _pendingQueue = <DanmakuItem>[];
  bool _clearRequested = false;
  DanmakuItem? Function(Offset localPosition)? _hitTestDelegate;
  void Function(Offset? localPosition)? _hoverDelegate;

  void _attachInteraction({
    required DanmakuItem? Function(Offset localPosition) hitTest,
    required void Function(Offset? localPosition) onHover,
  }) {
    _hitTestDelegate = hitTest;
    _hoverDelegate = onHover;
  }

  void _detachInteraction() {
    _hitTestDelegate = null;
    _hoverDelegate = null;
  }

  DanmakuItem? hitTest(Offset localPosition) =>
      _hitTestDelegate?.call(localPosition);

  void updateHover(Offset? localPosition) => _hoverDelegate?.call(localPosition);

  void addItems(List<DanmakuItem> items) {
    if (items.isEmpty) return;
    _pendingQueue.addAll(items);
    notifyListeners();
  }

  void clear() {
    _pendingQueue.clear();
    _clearRequested = true;
    notifyListeners();
  }

  bool consumeClearRequested() {
    final requested = _clearRequested;
    _clearRequested = false;
    return requested;
  }

  List<DanmakuItem> drainPending() {
    if (_pendingQueue.isEmpty) return const <DanmakuItem>[];
    final copy = List<DanmakuItem>.from(_pendingQueue);
    _pendingQueue.clear();
    return copy;
  }
}

/// High-FPS `Ticker` + `CustomPainter` danmaku renderer.
class OmniDanmakuOverlay extends StatefulWidget {
  final OmniDanmakuController controller;
  final bool enabled;
  final bool isPlaying;
  final OmniDanmakuSettings settings;

  const OmniDanmakuOverlay({
    super.key,
    required this.controller,
    this.enabled = true,
    this.isPlaying = true,
    this.settings = const OmniDanmakuSettings(),
  });

  @override
  State<OmniDanmakuOverlay> createState() => _OmniDanmakuOverlayState();
}

class _OmniDanmakuOverlayState extends State<OmniDanmakuOverlay>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final List<_ActiveBullet> _active = <_ActiveBullet>[];
  final _DanmakuRepaintNotifier _repaint = _DanmakuRepaintNotifier();
  _ActiveBullet? _hoveredBullet;

  Duration _lastTick = Duration.zero;
  double _lastCanvasWidth = 1280.0;
  double _lastCanvasHeight = 720.0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerEvent);
    widget.controller._attachInteraction(
      hitTest: _hitTestBullet,
      onHover: _updateHoverPos,
    );
    _ticker = createTicker(_onTick);
    if (widget.enabled && widget.isPlaying) {
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(covariant OmniDanmakuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerEvent);
      oldWidget.controller._detachInteraction();
      widget.controller.addListener(_onControllerEvent);
      widget.controller._attachInteraction(
        hitTest: _hitTestBullet,
        onHover: _updateHoverPos,
      );
    }

    if (!widget.enabled) {
      _clearAll();
      if (_ticker.isActive) _ticker.stop();
    } else {
      if (oldWidget.settings != widget.settings && _active.isNotEmpty) {
        _refreshActiveBulletStyles();
      }
      if (widget.isPlaying && !_ticker.isActive) {
        _lastTick = Duration.zero;
        _ticker.start();
      } else if (!widget.isPlaying && _ticker.isActive) {
        _ticker.stop();
        _lastTick = Duration.zero;
      }
    }
  }

  ({TextPainter fill, TextPainter? stroke}) _buildBulletPainters(
    DanmakuItem item,
    OmniDanmakuSettings s,
  ) {
    final rgb = item.color & 0x00FFFFFF;
    final textColor = Color(0xFF000000 | rgb);
    final weight =
        (s.fontBold || item.repeatCount > 1) ? FontWeight.w700 : FontWeight.w500;
    final shadows = s.strokeStyle == OmniDanmakuStrokeStyle.shadow
        ? const <Shadow>[
            Shadow(
              offset: Offset(1, 1),
              blurRadius: 2.2,
              color: Colors.black87,
            ),
          ]
        : null;

    final fill = TextPainter(
      text: TextSpan(
        text: item.displayText,
        style: TextStyle(
          color: textColor.withValues(alpha: s.opacity),
          fontSize: s.fontSize,
          fontWeight: weight,
          shadows: shadows,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    TextPainter? stroke;
    if (s.strokeStyle == OmniDanmakuStrokeStyle.outline ||
        s.strokeStyle == OmniDanmakuStrokeStyle.boldOutline) {
      final strokeWidth =
          s.strokeStyle == OmniDanmakuStrokeStyle.boldOutline ? 3.2 : 2.0;
      stroke = TextPainter(
        text: TextSpan(
          text: item.displayText,
          style: TextStyle(
            fontSize: s.fontSize,
            fontWeight: weight,
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeWidth
              ..strokeJoin = StrokeJoin.round
              ..color = Colors.black.withValues(
                alpha: (s.opacity * 0.92).clamp(0.25, 0.95),
              ),
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
    }

    return (fill: fill, stroke: stroke);
  }

  void _refreshActiveBulletStyles() {
    final s = widget.settings;
    for (final b in _active) {
      final built = _buildBulletPainters(b.item, s);
      b.disposePainters();
      b.painter = built.fill;
      b.strokePainter = built.stroke;
      b.width = built.fill.width;
      b.speedScale = s.speedScale;
    }
    _repaint.markDirty();
  }

  void _onControllerEvent() {
    if (widget.controller.consumeClearRequested()) {
      _clearAll();
    }
    if (!widget.enabled) {
      widget.controller.drainPending();
      return;
    }
    final pending = widget.controller.drainPending();
    if (pending.isEmpty) return;

    for (final item in pending) {
      _spawnBullet(item);
    }
    _repaint.markDirty();
  }

  void _clearAll() {
    _hoveredBullet = null;
    for (final bullet in _active) {
      bullet.disposePainters();
    }
    _active.clear();
    _repaint.markDirty();
  }

  _ActiveBullet? _findBulletAt(Offset localPosition) {
    if (!widget.enabled || _active.isEmpty) return null;
    final canvasSize = Size(_lastCanvasWidth, _lastCanvasHeight);
    final laneHeight = widget.settings.fontSize * 1.45;
    final bottomMargin = _subtitleReserveHeight(
      _lastCanvasHeight,
      widget.settings.protectSubtitles,
    );
    for (var i = _active.length - 1; i >= 0; i--) {
      final b = _active[i];
      if (b
          .rectFor(canvasSize, laneHeight, bottomMargin: bottomMargin)
          .inflate(4)
          .contains(localPosition)) {
        return b;
      }
    }
    return null;
  }

  DanmakuItem? _hitTestBullet(Offset localPosition) =>
      _findBulletAt(localPosition)?.item;

  void _updateHoverPos(Offset? localPosition) {
    final next = localPosition == null ? null : _findBulletAt(localPosition);
    if (!identical(next, _hoveredBullet)) {
      _hoveredBullet = next;
      _repaint.markDirty();
    }
  }

  void _spawnBullet(DanmakuItem item) {
    if (_active.length >= 160) return;

    final s = widget.settings;
    if (s.blockTop && item.mode == 5) return;
    if (s.blockBottom && item.mode == 4) return;
    if (s.blockScroll && item.mode != 4 && item.mode != 5) return;
    final rgb = item.color & 0x00FFFFFF;
    if (s.blockColor && rgb != 0xFFFFFF) return;

    final built = _buildBulletPainters(item, s);
    final laneHeight = s.fontSize * 1.45;
    final usableHeight = s.protectSubtitles
        ? math.max(
            laneHeight * 2,
            _lastCanvasHeight -
                _subtitleReserveHeight(_lastCanvasHeight, true) -
                12.0,
          )
        : _lastCanvasHeight;
    final areaHeight = math.min(_lastCanvasHeight * s.displayArea, usableHeight);
    final maxLanes = (areaHeight / laneHeight).floor().clamp(2, 24);
    final lane = _pickLane(item, maxLanes, built.fill.width);

    _active.add(
      _ActiveBullet(
        item: item,
        painter: built.fill,
        strokePainter: built.stroke,
        lane: lane,
        width: built.fill.width,
        speedScale: s.speedScale,
      ),
    );
  }

  int _pickLane(DanmakuItem item, int maxLanes, double width) {
    final isTop = item.mode == 5;
    final isBottom = item.mode == 4;

    if (isTop || isBottom) {
      for (var lane = 0; lane < maxLanes; lane++) {
        final occupied = _active.any(
          (b) => !b.isScroll && b.item.mode == item.mode && b.lane == lane,
        );
        if (!occupied) return lane;
      }
      return 0;
    }

    for (var lane = 0; lane < maxLanes; lane++) {
      final inLane = _active.where((b) => b.isScroll && b.lane == lane);
      var canFit = true;
      for (final b in inLane) {
        final speed = (_lastCanvasWidth + b.width) / b.lifetimeSeconds;
        final rightEdge = _lastCanvasWidth - speed * b.elapsedSeconds + b.width;
        if (rightEdge > _lastCanvasWidth - 24) {
          canFit = false;
          break;
        }
      }
      if (canFit) return lane;
    }
    return _active.length % maxLanes;
  }

  void _onTick(Duration elapsed) {
    if (_lastTick == Duration.zero) {
      _lastTick = elapsed;
      return;
    }
    final dt = (elapsed - _lastTick).inMicroseconds / 1000000.0;
    _lastTick = elapsed;
    if (dt <= 0 || _active.isEmpty) return;

    for (var i = _active.length - 1; i >= 0; i--) {
      final bullet = _active[i];
      if (!identical(bullet, _hoveredBullet)) {
        bullet.elapsedSeconds += dt;
      }
      if (bullet.elapsedSeconds >= bullet.lifetimeSeconds) {
        if (identical(bullet, _hoveredBullet)) {
          _hoveredBullet = null;
        }
        bullet.disposePainters();
        _active.removeAt(i);
      }
    }
    _repaint.markDirty();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerEvent);
    widget.controller._detachInteraction();
    _ticker.dispose();
    _clearAll();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          _lastCanvasWidth = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 1280.0;
          _lastCanvasHeight = constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : 720.0;
          return RepaintBoundary(
            child: CustomPaint(
              size: Size.infinite,
              painter: _DanmakuPainter(
                bullets: _active,
                hoveredBullet: () => _hoveredBullet,
                laneHeight: widget.settings.fontSize * 1.45,
                protectSubtitles: widget.settings.protectSubtitles,
                repaint: _repaint,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DanmakuRepaintNotifier extends ChangeNotifier {
  void markDirty() => notifyListeners();
}

class _DanmakuPainter extends CustomPainter {
  static final Paint _hoverBgPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.55);

  final List<_ActiveBullet> bullets;
  final _ActiveBullet? Function() hoveredBullet;
  final double laneHeight;
  final bool protectSubtitles;

  _DanmakuPainter({
    required this.bullets,
    required this.hoveredBullet,
    required this.laneHeight,
    required this.protectSubtitles,
    required Listenable repaint,
  }) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    if (bullets.isEmpty) return;
    final hovered = hoveredBullet();
    final bottomMargin = _subtitleReserveHeight(size.height, protectSubtitles);

    for (final bullet in bullets) {
      final rect = bullet.rectFor(
        size,
        laneHeight,
        bottomMargin: bottomMargin,
      );
      if (identical(bullet, hovered)) {
        final rrect = RRect.fromRectAndRadius(
          rect.inflate(4),
          const Radius.circular(6),
        );
        canvas.drawRRect(rrect, _hoverBgPaint);
      }
      bullet.strokePainter?.paint(canvas, rect.topLeft);
      bullet.painter.paint(canvas, rect.topLeft);
    }
  }

  @override
  bool shouldRepaint(covariant _DanmakuPainter oldDelegate) =>
      oldDelegate.laneHeight != laneHeight ||
      oldDelegate.protectSubtitles != protectSubtitles;
}
