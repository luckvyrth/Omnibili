import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/bili_icons.dart';

/// Unified Cinema Pro tactile micro-tile button (`30x30`, rounded `8.5px`)
/// engineered for crisp, high-precision official Bilibili SVG player controls.
class OmniCinemaIconButton extends StatefulWidget {
  final String tooltip;
  final Widget icon;
  final VoidCallback? onPressed;
  final bool active;
  final bool disabled;
  final Color? activeColor;
  final double size;
  final bool showRestingTile;

  const OmniCinemaIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.active = false,
    this.disabled = false,
    this.activeColor,
    this.size = 30,
    this.showRestingTile = true,
  });

  @override
  State<OmniCinemaIconButton> createState() => _OmniCinemaIconButtonState();
}

class _OmniCinemaIconButtonState extends State<OmniCinemaIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final accent = widget.activeColor ?? Theme.of(context).colorScheme.primary;
    final interactive = !widget.disabled;
    final bgColor = widget.active
        ? accent.withValues(alpha: _hovered && interactive ? 0.28 : 0.18)
        : (_hovered && interactive
            ? Colors.white.withValues(alpha: 0.16)
            : (widget.showRestingTile
                ? Colors.white.withValues(alpha: 0.065)
                : Colors.transparent));
    final borderColor = widget.active
        ? accent.withValues(alpha: _hovered && interactive ? 0.65 : 0.42)
        : (_hovered && interactive
            ? Colors.white.withValues(alpha: 0.24)
            : (widget.showRestingTile
                ? Colors.white.withValues(alpha: 0.09)
                : Colors.transparent));

    Widget tile = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8.5),
        border: Border.all(color: borderColor, width: 0.85),
      ),
      child: Opacity(
        opacity: interactive ? 1.0 : 0.42,
        child: widget.icon,
      ),
    );

    if (widget.onPressed != null && interactive) {
      tile = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: tile,
      );
    }

    final child = MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: tile,
    );

    if (widget.tooltip.isEmpty) return child;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 450),
      child: child,
    );
  }
}

/// Unified Cinema Pro hairline micro-badge for compact text controls
/// (`1080P`, `1.0x`, `适应`, Sponsor skip pill).
class OmniCinemaBadgeButton extends StatefulWidget {
  final String label;
  final bool active;
  final Color? activeColor;
  final VoidCallback? onTap;
  final String? tooltip;
  final EdgeInsetsGeometry padding;

  const OmniCinemaBadgeButton({
    super.key,
    required this.label,
    this.active = false,
    this.activeColor,
    this.onTap,
    this.tooltip,
    this.padding = const EdgeInsets.symmetric(horizontal: 8.5),
  });

  @override
  State<OmniCinemaBadgeButton> createState() => _OmniCinemaBadgeButtonState();
}

class _OmniCinemaBadgeButtonState extends State<OmniCinemaBadgeButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final accent = widget.activeColor ?? Theme.of(context).colorScheme.primary;
    final bgColor = widget.active
        ? accent.withValues(alpha: _hovered ? 0.28 : 0.18)
        : Colors.white.withValues(alpha: _hovered ? 0.18 : 0.085);
    final borderColor = widget.active
        ? accent.withValues(alpha: 0.48)
        : Colors.white.withValues(alpha: _hovered ? 0.28 : 0.13);

    Widget content = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        height: 28,
        padding: widget.padding,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8.0),
          border: Border.all(color: borderColor, width: 0.85),
        ),
        child: Text(
          widget.label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            color: widget.active ? Colors.white : Colors.white.withValues(alpha: 0.94),
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ),
    );

    if (widget.onTap != null) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: content,
      );
    }

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return Tooltip(
        message: widget.tooltip!,
        waitDuration: const Duration(milliseconds: 450),
        child: content,
      );
    }
    return content;
  }
}

/// Subtle vertical hairline divider separating logical player control groups.
class OmniCinemaBarDivider extends StatelessWidget {
  const OmniCinemaBarDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 14,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      color: Colors.white.withValues(alpha: 0.14),
    );
  }
}

/// Crisp fine-line volume icon with a silky floating vertical volume slider
/// popover on hover (saves 60+ px of horizontal bar width so all 14 controls
/// fit cleanly without clipping).
class OmniCinemaVolumeControl extends StatefulWidget {
  final double volume;
  final bool isMuted;
  final VoidCallback onToggleMute;
  final ValueChanged<double> onVolumeChanged;
  final ValueChanged<bool>? onPopoverVisibilityChanged;

  const OmniCinemaVolumeControl({
    super.key,
    required this.volume,
    required this.isMuted,
    required this.onToggleMute,
    required this.onVolumeChanged,
    this.onPopoverVisibilityChanged,
  });

  @override
  State<OmniCinemaVolumeControl> createState() =>
      _OmniCinemaVolumeControlState();
}

class _OmniCinemaVolumeControlState extends State<OmniCinemaVolumeControl> {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _popoverEntry;
  Timer? _closeTimer;
  bool _hoveringTrigger = false;
  bool _hoveringPopover = false;
  bool _dragging = false;

  @override
  void didUpdateWidget(covariant OmniCinemaVolumeControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_popoverEntry != null &&
        (oldWidget.volume != widget.volume ||
            oldWidget.isMuted != widget.isMuted)) {
      _popoverEntry!.markNeedsBuild();
    }
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    _removePopover(notify: false);
    super.dispose();
  }

  void _openPopover() {
    _closeTimer?.cancel();
    if (_popoverEntry != null) return;
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    _popoverEntry = OverlayEntry(builder: _buildPopoverOverlay);
    overlay.insert(_popoverEntry!);
    widget.onPopoverVisibilityChanged?.call(true);
  }

  void _scheduleClose() {
    _closeTimer?.cancel();
    _closeTimer = Timer(const Duration(milliseconds: 190), () {
      if (!mounted) return;
      if (!_hoveringTrigger && !_hoveringPopover && !_dragging) {
        _removePopover(notify: true);
      }
    });
  }

  void _removePopover({required bool notify}) {
    final entry = _popoverEntry;
    if (entry == null) return;
    _popoverEntry = null;
    entry.remove();
    if (notify) {
      widget.onPopoverVisibilityChanged?.call(false);
    }
  }

  void _updateVolumeFromLocalDy(double dy, double trackHeight) {
    final normalized = (1.0 - (dy / trackHeight)).clamp(0.0, 1.0);
    widget.onVolumeChanged(normalized);
  }

  Widget _buildPopoverOverlay(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final effective = widget.isMuted ? 0.0 : widget.volume.clamp(0.0, 1.0);
    final pct = (effective * 100).round();
    const double trackH = 74;

    return Positioned(
      width: 38,
      child: CompositedTransformFollower(
        link: _layerLink,
        showWhenUnlinked: false,
        targetAnchor: Alignment.topCenter,
        followerAnchor: Alignment.bottomCenter,
        offset: const Offset(0, -10),
        child: MouseRegion(
          onEnter: (_) {
            _hoveringPopover = true;
            _closeTimer?.cancel();
          },
          onExit: (_) {
            _hoveringPopover = false;
            _scheduleClose();
          },
          child: SelectionContainer.disabled(
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: 38,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xEB141822),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                    width: 0.9,
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      blurRadius: 20,
                      offset: Offset(0, 8),
                      color: Color(0x70000000),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$pct',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragStart: (d) {
                        _dragging = true;
                        _closeTimer?.cancel();
                        _updateVolumeFromLocalDy(d.localPosition.dy, trackH);
                      },
                      onVerticalDragUpdate: (d) {
                        _updateVolumeFromLocalDy(d.localPosition.dy, trackH);
                      },
                      onVerticalDragEnd: (_) {
                        _dragging = false;
                        _scheduleClose();
                      },
                      onTapDown: (d) {
                        _updateVolumeFromLocalDy(d.localPosition.dy, trackH);
                      },
                      child: SizedBox(
                        width: 26,
                        height: trackH,
                        child: Center(
                          child: SizedBox(
                            width: 12,
                            height: trackH,
                            child: Stack(
                              alignment: Alignment.bottomCenter,
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  width: 4,
                                  height: trackH,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.20),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                                Container(
                                  width: 4,
                                  height: trackH * effective,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [
                                        accent,
                                        Color.lerp(accent, Colors.white, 0.25)!,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                                Positioned(
                                  bottom: (trackH * effective - 5.5)
                                      .clamp(0.0, trackH - 11.0),
                                  child: Container(
                                    width: 11,
                                    height: 11,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          blurRadius: 6,
                                          color: accent.withValues(alpha: 0.55),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: MouseRegion(
        onEnter: (_) {
          _hoveringTrigger = true;
          _openPopover();
        },
        onExit: (_) {
          _hoveringTrigger = false;
          _scheduleClose();
        },
        child: OmniCinemaIconButton(
          tooltip: widget.isMuted ? '取消静音 (M)' : '静音 (M) · 悬停调音量',
          active: widget.isMuted,
          icon: BiliVolumeIcon(
            size: 18.5,
            color: widget.isMuted
                ? Theme.of(context).colorScheme.primary
                : Colors.white.withValues(alpha: 0.92),
            volume: widget.volume,
            muted: widget.isMuted,
          ),
          onPressed: widget.onToggleMute,
        ),
      ),
    );
  }
}

/// Edition B Cinema Pro unified player control bar shared by both `PlayerPage`
/// and `SwipeFeedPage`.
///
/// Key UX guarantees:
/// - Borderless atmospheric dark gradient scrim (no heavy floating frame).
/// - All enabled user controls stay 100% visible with zero clipping/overlap.
/// - Single mounted `TextField` (`Key('danmaku_input_field')`) inside a
///   `CustomMultiChildLayout` smoothly glides out on focus into a full-width
///   sakura-pink glowing Danmaku Composer Dock (preserving Chinese Pinyin IME
///   composition with zero flicker) with inline position pills (`滚动/顶部/底部`),
///   5 quick color swatches, live character counter, `Esc 收起`, and `发送`.
class OmniCinemaControlBar extends StatefulWidget {
  final Key? barKey;
  final Widget progressBar;
  final List<Widget> leftControls;
  final List<Widget> rightControls;
  final Widget fullscreenButton;

  // Danmaku composer state & callbacks
  final TextEditingController danmakuController;
  final FocusNode danmakuFocusNode;
  final int danmakuMode;
  final int danmakuColor;
  final bool sendingDanmaku;
  final ValueChanged<int> onDanmakuModeChanged;
  final ValueChanged<int> onDanmakuColorChanged;
  final VoidCallback onSendDanmaku;
  final ValueChanged<bool>? onDanmakuFocusChanged;

  // SponsorBlock 34px bottom-up micro-bar overlay
  final Widget? sponsorBarOverlay;
  final bool sponsorBarVisible;
  final VoidCallback? onCollapseSponsorBar;

  const OmniCinemaControlBar({
    super.key,
    this.barKey,
    required this.progressBar,
    required this.leftControls,
    required this.rightControls,
    required this.fullscreenButton,
    required this.danmakuController,
    required this.danmakuFocusNode,
    required this.danmakuMode,
    required this.danmakuColor,
    required this.sendingDanmaku,
    required this.onDanmakuModeChanged,
    required this.onDanmakuColorChanged,
    required this.onSendDanmaku,
    this.onDanmakuFocusChanged,
    this.sponsorBarOverlay,
    this.sponsorBarVisible = false,
    this.onCollapseSponsorBar,
  });

  @override
  State<OmniCinemaControlBar> createState() => _OmniCinemaControlBarState();
}

class _OmniCinemaControlBarState extends State<OmniCinemaControlBar>
    with TickerProviderStateMixin {
  static const List<({int mode, String label})> _modes =
      <({int mode, String label})>[
    (mode: 1, label: '滚动'),
    (mode: 5, label: '顶部'),
    (mode: 4, label: '底部'),
  ];

  static const List<({int hex, String name})> _swatchColors =
      <({int hex, String name})>[
    (hex: 0xFFFFFF, name: '纯白'),
    (hex: 0xFB7299, name: '樱粉'),
    (hex: 0x38BDF8, name: '天蓝'),
    (hex: 0xFACC15, name: '明黄'),
    (hex: 0x34D399, name: '翠绿'),
  ];

  late final AnimationController _expandAnim;
  late final Animation<double> _curvedExpand;
  late final AnimationController _sponsorAnim;
  late final Animation<double> _curvedSponsor;
  late final Animation<Offset> _sponsorSlide;
  final ValueNotifier<int> _charCount = ValueNotifier<int>(0);
  final Object _danmakuTapGroupId = Object();
  final FocusNode _sendButtonFocusNode = FocusNode(
    canRequestFocus: false,
    skipTraversal: true,
  );
  bool _isExpanded = false;
  bool _interactingInsideDock = false;
  Widget? _cachedSponsorOverlay;

  @override
  void initState() {
    super.initState();
    _expandAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _curvedExpand = CurvedAnimation(
      parent: _expandAnim,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _sponsorAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 200),
    );
    _curvedSponsor = CurvedAnimation(
      parent: _sponsorAnim,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _sponsorSlide = Tween<Offset>(
      begin: const Offset(0, 1.15),
      end: Offset.zero,
    ).animate(_curvedSponsor);
    if (widget.sponsorBarOverlay != null) {
      _cachedSponsorOverlay = widget.sponsorBarOverlay;
    }
    _sponsorAnim.addStatusListener((status) {
      if (status == AnimationStatus.dismissed &&
          !widget.sponsorBarVisible &&
          mounted) {
        setState(() => _cachedSponsorOverlay = null);
      }
    });
    if (widget.sponsorBarVisible) {
      _sponsorAnim.value = 1.0;
    }
    _isExpanded = widget.danmakuFocusNode.hasFocus;
    if (_isExpanded) {
      _expandAnim.value = 1.0;
    }
    _charCount.value = widget.danmakuController.text.length;
    widget.danmakuFocusNode.addListener(_handleFocusChange);
    widget.danmakuController.addListener(_handleTextChange);
  }

  @override
  void didUpdateWidget(covariant OmniCinemaControlBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.danmakuFocusNode != widget.danmakuFocusNode) {
      oldWidget.danmakuFocusNode.removeListener(_handleFocusChange);
      widget.danmakuFocusNode.addListener(_handleFocusChange);
      _handleFocusChange();
    }
    if (oldWidget.danmakuController != widget.danmakuController) {
      oldWidget.danmakuController.removeListener(_handleTextChange);
      widget.danmakuController.addListener(_handleTextChange);
      _handleTextChange();
    }
    if (widget.sponsorBarOverlay != null) {
      _cachedSponsorOverlay = widget.sponsorBarOverlay;
    }
    if (oldWidget.sponsorBarVisible != widget.sponsorBarVisible) {
      if (widget.sponsorBarVisible) {
        if (_isExpanded) {
          _collapseDanmaku();
        }
        unawaited(_sponsorAnim.forward());
      } else {
        unawaited(_sponsorAnim.reverse());
      }
    }
  }

  @override
  void dispose() {
    widget.danmakuFocusNode.removeListener(_handleFocusChange);
    widget.danmakuController.removeListener(_handleTextChange);
    _sendButtonFocusNode.dispose();
    _expandAnim.dispose();
    _sponsorAnim.dispose();
    _charCount.dispose();
    super.dispose();
  }

  void _markDockStyleInteraction() {
    _interactingInsideDock = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _interactingInsideDock = false;
    });
  }

  void _expandDanmaku() {
    if (_isExpanded) return;
    if (widget.sponsorBarVisible) {
      widget.onCollapseSponsorBar?.call();
    }
    setState(() => _isExpanded = true);
    widget.onDanmakuFocusChanged?.call(true);
    unawaited(_expandAnim.forward());
  }

  void _handleFocusChange() {
    final focused = widget.danmakuFocusNode.hasFocus;
    if (focused) {
      _expandDanmaku();
      return;
    }
    if (_isExpanded) {
      if (_interactingInsideDock) {
        widget.danmakuFocusNode.requestFocus();
        return;
      }
      _collapseDanmaku(unfocus: false);
    }
  }

  void _handleTextChange() {
    final len = widget.danmakuController.text.length;
    if (_charCount.value != len) {
      _charCount.value = len;
    }
  }

  void _collapseDanmaku({bool unfocus = true}) {
    _interactingInsideDock = false;
    if (unfocus && widget.danmakuFocusNode.hasFocus) {
      widget.danmakuFocusNode.unfocus();
    }
    if (!_isExpanded) return;
    setState(() => _isExpanded = false);
    widget.onDanmakuFocusChanged?.call(false);
    unawaited(_expandAnim.reverse());
  }

  void _handleSendPressed() {
    _interactingInsideDock = false;
    widget.onSendDanmaku();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;

    return RepaintBoundary(
      child: Container(
        key: widget.barKey,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: <double>[0.0, 0.28, 0.68, 1.0],
            colors: <Color>[
              Color(0x00090C12),
              Color(0x66090C12),
              Color(0xC2090C12),
              Color(0xE8090C12),
            ],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              widget.progressBar,
              const SizedBox(height: 5),
              SizedBox(
                height: 38,
                child: AnimatedBuilder(
                  animation: Listenable.merge(<Listenable>[
                    _curvedExpand,
                    _curvedSponsor,
                  ]),
                  builder: (context, _) {
                    final t = _curvedExpand.value;
                    final s = _curvedSponsor.value;
                    final cover = math.max(t, s);
                    return CustomMultiChildLayout(
                      delegate: _CinemaControlRowLayoutDelegate(
                        expandProgress: t,
                      ),
                      children: [
                        LayoutId(
                          id: _CinemaRowSlot.left,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const ClampingScrollPhysics(),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: widget.leftControls,
                            ),
                          ),
                        ),
                        LayoutId(
                          id: _CinemaRowSlot.right,
                          child: IgnorePointer(
                            ignoring: cover > 0.15,
                            child: Opacity(
                              opacity: (1.0 - cover * 0.94).clamp(0.0, 1.0),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                physics: const ClampingScrollPhysics(),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: widget.rightControls,
                                ),
                              ),
                            ),
                          ),
                        ),
                        LayoutId(
                          id: _CinemaRowSlot.fullscreen,
                          child: widget.fullscreenButton,
                        ),
                        LayoutId(
                          id: _CinemaRowSlot.danmaku,
                          child: IgnorePointer(
                            ignoring: s > 0.15,
                            child: Opacity(
                              opacity: (1.0 - s).clamp(0.0, 1.0),
                              child: _buildDanmakuDock(context, accent, t),
                            ),
                          ),
                        ),
                        LayoutId(
                          id: _CinemaRowSlot.sponsorOverlay,
                          child: TapRegion(
                            onTapOutside: (_) {
                              if (widget.sponsorBarVisible) {
                                widget.onCollapseSponsorBar?.call();
                              }
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: IgnorePointer(
                                ignoring: s < 0.05,
                                child: SlideTransition(
                                  position: _sponsorSlide,
                                  child: FadeTransition(
                                    opacity: _curvedSponsor,
                                    child: widget.sponsorBarOverlay ??
                                        _cachedSponsorOverlay ??
                                        const SizedBox.shrink(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDanmakuDock(BuildContext context, Color accent, double t) {
    final isExpanded = t > 0.35;
    final showStyleBar = t > 0.55;
    final dockBg = Color.lerp(
      Colors.white.withValues(alpha: 0.085),
      const Color(0xF5151924),
      t,
    )!;
    final dockBorder = Color.lerp(
      Colors.white.withValues(alpha: 0.14),
      accent.withValues(alpha: 0.80),
      t,
    )!;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): _collapseDanmaku,
      },
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          final showExpandedStyleControls = showStyleBar && w >= 420;
          final showSwatches = showStyleBar && w >= 520;
          final showEscHint = showStyleBar && w >= 360;
          final showCompactIcon = !showExpandedStyleControls && w >= 84;
          final showSendButton = (_isExpanded || t > 0.25) && w >= 120;

          return TapRegion(
            groupId: _danmakuTapGroupId,
            onTapOutside: (_) {
              if (_isExpanded) {
                _collapseDanmaku();
              }
            },
            child: Container(
              key: const Key('cinema_danmaku_dock'),
              height: 34,
              padding: EdgeInsets.only(
                left: showExpandedStyleControls ? 6 : (w >= 84 ? 9 : 8),
                right: 3,
              ),
              decoration: BoxDecoration(
                color: dockBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: dockBorder,
                  width: lerpDouble(0.9, 1.4, t)!,
                ),
                boxShadow: t > 0.05
                    ? <BoxShadow>[
                        BoxShadow(
                          blurRadius: 16 * t,
                          spreadRadius: 1.5 * t,
                          color: accent.withValues(alpha: 0.24 * t),
                        ),
                        BoxShadow(
                          blurRadius: 20 * t,
                          offset: const Offset(0, 6),
                          color: Colors.black.withValues(alpha: 0.45 * t),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                children: [
                  if (showExpandedStyleControls) ...[
                    // Edition B inline quick position segmented pills & swatches
                    // Share TapRegion group + pointer guard so switching mode
                    // or color never blurs/collapses the composer dock.
                    SelectionContainer.disabled(
                      child: Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerDown: (_) => _markDockStyleInteraction(),
                        child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            height: 26,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final m in _modes)
                                  MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: GestureDetector(
                                      key: Key('cinema_danmaku_mode_${m.mode}'),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        _markDockStyleInteraction();
                                        widget.onDanmakuModeChanged(m.mode);
                                        if (!widget.danmakuFocusNode.hasFocus) {
                                          widget.danmakuFocusNode
                                              .requestFocus();
                                        }
                                      },
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 140),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: widget.danmakuMode == m.mode
                                              ? accent
                                              : Colors.transparent,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          m.label,
                                          style: TextStyle(
                                            color: widget.danmakuMode == m.mode
                                                ? Colors.white
                                                : Colors.white
                                                    .withValues(alpha: 0.72),
                                            fontSize: 11,
                                            fontWeight:
                                                widget.danmakuMode == m.mode
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (showSwatches) ...[
                            const SizedBox(width: 8),
                            for (final c in _swatchColors)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 2.5),
                                child: Tooltip(
                                  message: c.name,
                                  child: MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: GestureDetector(
                                      key: Key(
                                        'cinema_danmaku_color_${c.hex.toRadixString(16)}',
                                      ),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        _markDockStyleInteraction();
                                        widget.onDanmakuColorChanged(c.hex);
                                        if (!widget.danmakuFocusNode.hasFocus) {
                                          widget.danmakuFocusNode
                                              .requestFocus();
                                        }
                                      },
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 130),
                                        width: widget.danmakuColor == c.hex
                                            ? 15
                                            : 13,
                                        height: widget.danmakuColor == c.hex
                                            ? 15
                                            : 13,
                                        decoration: BoxDecoration(
                                          color: Color(0xFF000000 | c.hex),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: widget.danmakuColor == c.hex
                                                ? Colors.white
                                                : Colors.white
                                                    .withValues(alpha: 0.28),
                                            width: widget.danmakuColor == c.hex
                                                ? 2.0
                                                : 1.0,
                                          ),
                                          boxShadow: widget.danmakuColor ==
                                                  c.hex
                                              ? <BoxShadow>[
                                                  BoxShadow(
                                                    blurRadius: 6,
                                                    color: Color(
                                                      0xFF000000 | c.hex,
                                                    ).withValues(alpha: 0.6),
                                                  ),
                                                ]
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ],
                      ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ] else if (showCompactIcon) ...[
                    Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: BiliSvg(
                        'ui/bubble_comment_line',
                        size: 14.5,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                  Expanded(
                    child: TextField(
                      key: const Key('danmaku_input_field'),
                      groupId: _danmakuTapGroupId,
                      onTapOutside: (_) {},
                      controller: widget.danmakuController,
                      focusNode: widget.danmakuFocusNode,
                      maxLength: 100,
                      onSubmitted: (_) => _handleSendPressed(),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isExpanded ? 13 : 12,
                      ),
                      cursorColor: accent,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: isExpanded
                            ? '发个友善的弹幕见证当下...'
                            : (w >= 138 ? '发弹幕...' : '发弹幕'),
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.56),
                          fontSize: isExpanded ? 12.5 : 11.5,
                        ),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 6),
                      ),
                    ),
                  ),
                  if (showEscHint) ...[
                    const SizedBox(width: 6),
                    ValueListenableBuilder<int>(
                      valueListenable: _charCount,
                      builder: (_, count, _) {
                        if (count == 0) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(
                            '$count/100',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.48),
                              fontSize: 11,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    SelectionContainer.disabled(
                      child: GestureDetector(
                        key: const Key('cinema_danmaku_collapse_btn'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _collapseDanmaku,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Esc 收起',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.64),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (showSendButton)
                    SizedBox(
                      height: 26,
                      child: FilledButton(
                        key: const Key('danmaku_send_button'),
                        focusNode: _sendButtonFocusNode,
                        onPressed:
                            widget.sendingDanmaku ? null : _handleSendPressed,
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(
                            horizontal: isExpanded ? 14 : 10,
                          ),
                          minimumSize: Size(isExpanded ? 52 : 42, 26),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text('发送'),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

enum _CinemaRowSlot { left, right, fullscreen, danmaku, sponsorOverlay }

/// Pixel-exact single-row layout delegate that guarantees:
/// 1. When collapsed (`expandProgress == 0`), ALL enabled right controls get
///    priority so zero buttons are ever clipped or overlapped by the danmaku pill.
/// 2. When focused (`expandProgress -> 1`), the single mounted danmaku composer
///    smoothly expands horizontally right across the bar up to the fullscreen
///    button without remounting the `TextField`.
class _CinemaControlRowLayoutDelegate extends MultiChildLayoutDelegate {
  final double expandProgress;

  _CinemaControlRowLayoutDelegate({required this.expandProgress});

  @override
  void performLayout(Size size) {
    final totalW = size.width;
    final totalH = size.height;

    final fsSize = layoutChild(
      _CinemaRowSlot.fullscreen,
      BoxConstraints(maxWidth: math.min(44.0, totalW), maxHeight: totalH),
    );
    final leftSize = layoutChild(
      _CinemaRowSlot.left,
      BoxConstraints(
        maxWidth: math.max(0.0, totalW - fsSize.width - 12.0),
        maxHeight: totalH,
      ),
    );

    const double gap = 6.0;
    final desiredMinDanmakuW = totalW < 860 ? 68.0 : 84.0;
    final minCollapsedDanmakuW = math.min(
      desiredMinDanmakuW,
      math.max(0.0, totalW - leftSize.width - fsSize.width - gap * 2),
    );
    const double maxCollapsedDanmakuW = 240.0;

    // Reserve enough space so the compact danmaku trigger pill always fits
    // without ever colliding with right controls.
    final maxRightAllowed = math.max(
      0.0,
      totalW - leftSize.width - fsSize.width - minCollapsedDanmakuW - gap * 3,
    );
    final rightSize = layoutChild(
      _CinemaRowSlot.right,
      BoxConstraints(maxWidth: maxRightAllowed, maxHeight: totalH),
    );

    final fsLeft = math.max(0.0, totalW - fsSize.width);
    final rightLeft = math.max(
      leftSize.width + minCollapsedDanmakuW + gap * 2,
      fsLeft - gap - rightSize.width,
    );

    positionChild(
      _CinemaRowSlot.left,
      Offset(0, (totalH - leftSize.height) / 2),
    );
    positionChild(
      _CinemaRowSlot.right,
      Offset(rightLeft, (totalH - rightSize.height) / 2),
    );
    positionChild(
      _CinemaRowSlot.fullscreen,
      Offset(fsLeft, (totalH - fsSize.height) / 2),
    );

    // Compute exact collapsed & expanded rectangles for the single danmaku dock.
    final collapsedLeft = math.min(leftSize.width + gap, totalW);
    final availableGap = math.max(
      minCollapsedDanmakuW,
      rightLeft - gap - collapsedLeft,
    );
    final collapsedWidth = math.min(
      availableGap,
      math.min(
        math.max(minCollapsedDanmakuW, maxCollapsedDanmakuW),
        math.max(0.0, totalW - collapsedLeft),
      ),
    );

    // Edition B: on spacious windows anchor just after leftControls; on tighter
    // windows glide slightly further left (right after Play) for maximum room.
    final expandedLeft = totalW >= 980
        ? math.min(leftSize.width + gap, totalW)
        : math.min(leftSize.width + gap, math.min(42.0, totalW));
    final maxExpandedW = math.max(0.0, fsLeft - gap - expandedLeft);
    final expandedWidth = math.max(collapsedWidth, maxExpandedW);

    final t = expandProgress.clamp(0.0, 1.0);
    final currentLeft = lerpDouble(collapsedLeft, expandedLeft, t)!;
    final currentWidth = lerpDouble(collapsedWidth, expandedWidth, t)!;

    final dmSize = layoutChild(
      _CinemaRowSlot.danmaku,
      BoxConstraints.tightFor(width: currentWidth, height: 34),
    );
    positionChild(
      _CinemaRowSlot.danmaku,
      Offset(currentLeft, (totalH - dmSize.height) / 2),
    );

    final spSize = layoutChild(
      _CinemaRowSlot.sponsorOverlay,
      BoxConstraints.tightFor(width: expandedWidth, height: 34),
    );
    positionChild(
      _CinemaRowSlot.sponsorOverlay,
      Offset(expandedLeft, (totalH - spSize.height) / 2),
    );
  }

  @override
  bool shouldRelayout(covariant _CinemaControlRowLayoutDelegate oldDelegate) {
    return oldDelegate.expandProgress != expandProgress;
  }
}

/// Edition B 2px whisper-thin translucent bottom progress hairline rendered
/// only when the full control bar auto-hides, giving subtle playback progress
/// feedback without blocking a single pixel of the video.
class OmniMinimalProgressHairline extends StatelessWidget {
  final Duration position;
  final Duration duration;

  const OmniMinimalProgressHairline({
    super.key,
    required this.position,
    required this.duration,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final totalMs = duration.inMilliseconds;
    final progress = totalMs > 0
        ? (position.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;

    return IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox(
          key: const Key('cinema_minimal_progress_hairline'),
          height: 2.2,
          width: double.infinity,
          child: ColoredBox(
            color: Colors.white.withValues(alpha: 0.14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: progress,
                heightFactor: 1.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: <Color>[
                        accent.withValues(alpha: 0.92),
                        Color.lerp(accent, Colors.white, 0.35)!
                            .withValues(alpha: 0.95),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
