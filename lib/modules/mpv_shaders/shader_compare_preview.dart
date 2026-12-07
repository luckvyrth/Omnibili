import 'package:flutter/material.dart';

import 'shader_manager.dart';

/// Interactive split-screen Before / After preview for mpv shader presets.
///
/// Uses a dedicated [ValueNotifier] + [RepaintBoundary] + [CustomPainter]
/// repaint listener so dragging the split handle never triggers widget
/// tree rebuilds (`setState`) and stays silky smooth on desktop.
class OmniShaderComparePreview extends StatefulWidget {
  final OmniShaderPreset preset;
  final int activeStageCount;
  final double height;

  const OmniShaderComparePreview({
    super.key,
    required this.preset,
    required this.activeStageCount,
    this.height = 196,
  });

  @override
  State<OmniShaderComparePreview> createState() =>
      _OmniShaderComparePreviewState();
}

class _OmniShaderComparePreviewState extends State<OmniShaderComparePreview> {
  final ValueNotifier<double> _splitPos = ValueNotifier<double>(0.5);

  @override
  void dispose() {
    _splitPos.dispose();
    super.dispose();
  }

  void _updateSplit(double localX, double width) {
    if (width <= 1) return;
    _splitPos.value = (localX / width).clamp(0.08, 0.92);
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return SelectionContainer.disabled(
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            key: const Key('shader_compare_preview'),
            height: widget.height,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => _updateSplit(d.localPosition.dx, width),
                    onHorizontalDragUpdate: (d) =>
                        _updateSplit(d.localPosition.dx, width),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(
                          painter: _AnimeSceneComparePainter(
                            splitPos: _splitPos,
                            preset: widget.preset,
                            accent: accent,
                          ),
                        ),
                        Positioned(
                          left: 10,
                          top: 10,
                          child: _PreviewBadge(
                            label: '原画 (未开启)',
                            backgroundColor: const Color(0xB8161922),
                            textColor: Colors.white,
                          ),
                        ),
                        Positioned(
                          right: 10,
                          top: 10,
                          child: _PreviewBadge(
                            label: widget.preset == OmniShaderPreset.off
                                ? '当前关闭 (原画)'
                                : '${widget.preset.label} · ${widget.activeStageCount} 阶段',
                            backgroundColor:
                                widget.preset == OmniShaderPreset.off
                                    ? const Color(0xB8161922)
                                    : accent.withValues(alpha: 0.92),
                            textColor: Colors.white,
                          ),
                        ),
                        ValueListenableBuilder<double>(
                          valueListenable: _splitPos,
                          builder: (context, pos, _) {
                            final dx = (pos * width).clamp(24.0, width - 24.0);
                            return Positioned(
                              left: dx - 16,
                              top: widget.height / 2 - 16,
                              child: IgnorePointer(
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: accent,
                                      width: 2,
                                    ),
                                    boxShadow: const <BoxShadow>[
                                      BoxShadow(
                                        color: Color(0x40000000),
                                        blurRadius: 8,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Center(
                                    child: Text(
                                      '‹›',
                                      style: TextStyle(
                                        fontSize: 13,
                                        height: 1.0,
                                        fontWeight: FontWeight.w800,
                                        color: accent,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewBadge extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color textColor;

  const _PreviewBadge({
    required this.label,
    required this.backgroundColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
    );
  }
}

class _AnimeSceneComparePainter extends CustomPainter {
  final ValueNotifier<double> splitPos;
  final OmniShaderPreset preset;
  final Color accent;

  Size? _cachedSize;
  Shader? _leftSkyShader;
  Shader? _rightSkyShader;
  Shader? _sunGlowShader;

  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _strokePaint = Paint()..style = PaintingStyle.stroke;
  final Paint _dividerPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2;

  _AnimeSceneComparePainter({
    required this.splitPos,
    required this.preset,
    required this.accent,
  }) : super(repaint: splitPos);

  void _ensureShaders(Size size) {
    if (_cachedSize == size && _leftSkyShader != null) return;
    _cachedSize = size;
    final rect = Offset.zero & size;
    _leftSkyShader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[
        Color(0xFF3E4C7A),
        Color(0xFF9F7A9C),
        Color(0xFFE6A48A),
      ],
    ).createShader(rect);

    _rightSkyShader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[
        Color(0xFF28396D),
        Color(0xFF975C8D),
        Color(0xFFF69974),
      ],
    ).createShader(rect);

    _sunGlowShader = RadialGradient(
      center: const Alignment(-0.18, 0.35),
      radius: 0.55,
      colors: <Color>[
        const Color(0xFFFFF2C2),
        const Color(0x99FFB478),
        const Color(0x00FFB478),
      ],
    ).createShader(rect);
  }

  @override
  void paint(Canvas canvas, Size size) {
    _ensureShaders(size);
    final splitX = (splitPos.value * size.width).clamp(1.0, size.width - 1.0);

    // Left side: original unenhanced 720p stream
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, splitX, size.height));
    _drawCityscape(canvas, size, enhanced: false);
    canvas.restore();

    // Right side: selected preset enhancement
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(splitX, 0, size.width - splitX, size.height),
    );
    _drawCityscape(
      canvas,
      size,
      enhanced: preset != OmniShaderPreset.off,
    );
    canvas.restore();

    // Vertical split divider
    _dividerPaint.color = Colors.white.withValues(alpha: 0.92);
    canvas.drawLine(
      Offset(splitX, 0),
      Offset(splitX, size.height),
      _dividerPaint,
    );
  }

  void _drawCityscape(
    Canvas canvas,
    Size size, {
    required bool enhanced,
  }) {
    final w = size.width;
    final h = size.height;

    _fillPaint.shader = enhanced ? _rightSkyShader : _leftSkyShader;
    canvas.drawRect(Offset.zero & size, _fillPaint);

    // Sun halo (Clamp_Highlights reduces overblown halo when enhanced)
    _fillPaint.shader = _sunGlowShader;
    canvas.drawRect(Offset.zero & size, _fillPaint);
    _fillPaint.shader = null;

    if (!enhanced) {
      // Subtle haze & compression softening on unenhanced side
      _fillPaint.color = const Color(0x28FFFFFF);
      canvas.drawRect(Offset.zero & size, _fillPaint);
    }

    // Distant skyline silhouettes
    _fillPaint.color =
        enhanced ? const Color(0xFF424B74) : const Color(0xFF5D6484);
    final farBuildings = <Rect>[
      Rect.fromLTWH(w * 0.04, h * 0.56, w * 0.11, h * 0.44),
      Rect.fromLTWH(w * 0.17, h * 0.49, w * 0.13, h * 0.51),
      Rect.fromLTWH(w * 0.34, h * 0.58, w * 0.10, h * 0.42),
      Rect.fromLTWH(w * 0.48, h * 0.45, w * 0.12, h * 0.55),
      Rect.fromLTWH(w * 0.64, h * 0.52, w * 0.14, h * 0.48),
      Rect.fromLTWH(w * 0.81, h * 0.47, w * 0.15, h * 0.53),
    ];
    for (final b in farBuildings) {
      canvas.drawRect(b, _fillPaint);
    }

    // Foreground sharp anime apartment blocks
    final qualityBoost = preset == OmniShaderPreset.anime4kQuality ||
        preset == OmniShaderPreset.custom;
    final buildingColor =
        enhanced ? const Color(0xFF232B49) : const Color(0xFF3A415E);
    final outlineColor = enhanced
        ? (qualityBoost
            ? const Color(0xFF0E1325)
            : const Color(0xFF151B32))
        : const Color(0x6649506C);

    final fgBuildings = <Rect>[
      Rect.fromLTWH(w * 0.02, h * 0.64, w * 0.16, h * 0.36),
      Rect.fromLTWH(w * 0.21, h * 0.57, w * 0.15, h * 0.43),
      Rect.fromLTWH(w * 0.58, h * 0.42, w * 0.18, h * 0.58),
      Rect.fromLTWH(w * 0.78, h * 0.35, w * 0.20, h * 0.65),
    ];

    _strokePaint
      ..color = outlineColor
      ..strokeWidth = enhanced ? (qualityBoost ? 2.0 : 1.5) : 3.2;

    for (final b in fgBuildings) {
      _fillPaint.color = buildingColor;
      canvas.drawRect(b, _fillPaint);
      canvas.drawRect(b, _strokePaint);
    }

    // Crisp anime window grid on right building
    final winColor =
        enhanced ? const Color(0xFFFFD885) : const Color(0x99E5C792);
    _fillPaint.color = winColor;
    final winW = w * 0.026;
    final winH = h * 0.045;
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 3; col++) {
        final wx = w * 0.805 + col * (winW + w * 0.018);
        final wy = h * 0.41 + row * (winH + h * 0.032);
        final winRect = Rect.fromLTWH(wx, wy, winW, winH);
        canvas.drawRect(winRect, _fillPaint);
        if (enhanced) {
          canvas.drawRect(winRect, _strokePaint);
        }
      }
    }

    // Power lines across sky (showcases crisp Anime4K line reconstruction)
    _strokePaint
      ..color = enhanced ? const Color(0xCC151B32) : const Color(0x55484F6B)
      ..strokeWidth = enhanced ? (qualityBoost ? 1.5 : 1.2) : 2.5;
    final wire1 = Path()
      ..moveTo(0, h * 0.30)
      ..quadraticBezierTo(w * 0.45, h * 0.41, w, h * 0.26);
    final wire2 = Path()
      ..moveTo(0, h * 0.36)
      ..quadraticBezierTo(w * 0.48, h * 0.47, w, h * 0.32);
    canvas.drawPath(wire1, _strokePaint);
    canvas.drawPath(wire2, _strokePaint);
  }

  @override
  bool shouldRepaint(covariant _AnimeSceneComparePainter oldDelegate) {
    return oldDelegate.preset != preset ||
        oldDelegate.accent != accent ||
        oldDelegate.splitPos != splitPos;
  }
}
