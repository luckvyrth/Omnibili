import 'package:flutter/material.dart';

import '../../theme/omni_glass_theme.dart';
import '../../theme/omni_theme.dart';
import 'omni_glass_surface.dart';

/// Descriptor for a single tab inside [OmniGlassCapsuleBar].
class OmniGlassCapsuleItem<T> {
  final T value;
  final String label;
  final Widget? icon;
  final String? badge;
  final Key? key;

  const OmniGlassCapsuleItem({
    required this.value,
    required this.label,
    this.icon,
    this.badge,
    this.key,
  });
}

/// BiliPai-style Liquid Glass pill tab bar with an animated sliding lens
/// indicator behind the active item.
class OmniGlassCapsuleBar<T> extends StatefulWidget {
  final List<OmniGlassCapsuleItem<T>> items;
  final T selectedValue;
  final ValueChanged<T> onChanged;
  final bool compact;
  final bool darkOverlay;
  final bool? enableBlur;

  /// When true, renders the active sliding lens with Proposal-A's signature
  /// luminous accent gradient + soft colored glow and white label text.
  final bool accentPill;

  /// When true, stretches tabs evenly across the full available width.
  final bool expand;

  const OmniGlassCapsuleBar({
    super.key,
    required this.items,
    required this.selectedValue,
    required this.onChanged,
    this.compact = false,
    this.darkOverlay = false,
    this.enableBlur = false,
    this.accentPill = false,
    this.expand = false,
  });

  @override
  State<OmniGlassCapsuleBar<T>> createState() => _OmniGlassCapsuleBarState<T>();
}

class _OmniGlassCapsuleBarState<T> extends State<OmniGlassCapsuleBar<T>> {
  final GlobalKey _trackKey = GlobalKey();
  List<GlobalKey> _itemKeys = <GlobalKey>[];
  double _lensLeft = 0;
  double _lensWidth = 0;
  double? _lastTrackWidth;
  int? _hoveredIndex;

  @override
  void initState() {
    super.initState();
    _syncItemKeys();
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(covariant OmniGlassCapsuleBar<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _syncItemKeys();
      _lensWidth = 0;
    }
    _scheduleMeasure();
  }

  void _syncItemKeys() {
    _itemKeys = List<GlobalKey>.generate(
      widget.items.length,
      (_) => GlobalKey(),
    );
  }

  int get _selectedIndex {
    for (var i = 0; i < widget.items.length; i++) {
      if (widget.items[i].value == widget.selectedValue) return i;
    }
    return -1;
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measureSelectedLens();
    });
  }

  void _measureSelectedLens() {
    final idx = _selectedIndex;
    if (idx < 0 || idx >= _itemKeys.length) {
      if (_lensWidth != 0) {
        setState(() => _lensWidth = 0);
      }
      return;
    }
    final trackBox = _trackKey.currentContext?.findRenderObject() as RenderBox?;
    final itemBox =
        _itemKeys[idx].currentContext?.findRenderObject() as RenderBox?;
    if (trackBox == null ||
        itemBox == null ||
        !trackBox.hasSize ||
        !itemBox.hasSize) {
      return;
    }
    final offset = itemBox.localToGlobal(Offset.zero, ancestor: trackBox);
    final nextLeft = offset.dx;
    final nextWidth = itemBox.size.width;
    if ((nextLeft - _lensLeft).abs() > 0.2 ||
        (nextWidth - _lensWidth).abs() > 0.2) {
      setState(() {
        _lensLeft = nextLeft;
        _lensWidth = nextWidth;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final glass = OmniGlassThemeExtension.of(context);
    final useDark = widget.darkOverlay || brightness == Brightness.dark;

    final pad = widget.compact ? 3.0 : 4.0;
    final itemHeight = widget.compact ? 28.0 : 34.0;
    final horizontalPad = widget.expand
        ? (widget.compact ? 6.0 : 10.0)
        : (widget.compact ? 11.0 : 15.0);
    final fontSize = widget.compact ? 12.0 : 13.5;

    final accent = theme.colorScheme.primary;
    final lensDecoration = widget.accentPill
        ? BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: OmniThemeTokens.accentGradient(accent),
            boxShadow: OmniThemeTokens.accentGlowShadow(accent),
          )
        : BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: glass.capsuleLensTint(
              brightness,
              darkOverlay: widget.darkOverlay,
            ),
            border: Border.all(
              color: glass.specularBorder(
                brightness,
                darkOverlay: widget.darkOverlay,
              ),
              width: 1.0,
            ),
            boxShadow: useDark
                ? const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ]
                : const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x14505E7F),
                      blurRadius: 10,
                      offset: Offset(0, 2),
                    ),
                  ],
          );

    final selectedIdx = _selectedIndex;
    final hasMeasuredLens = _lensWidth > 0 && selectedIdx >= 0;

    Widget buildTrack() {
      return Stack(
        key: _trackKey,
        clipBehavior: Clip.none,
        children: [
          if (hasMeasuredLens)
            AnimatedPositioned(
              duration: OmniMotion.capsuleSlide,
              curve: OmniMotion.continuity,
              left: _lensLeft,
              width: _lensWidth,
              top: 0,
              bottom: 0,
              child: DecoratedBox(decoration: lensDecoration),
            ),
          Row(
            mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
            children: [
              for (var i = 0; i < widget.items.length; i++)
                if (widget.expand)
                  Expanded(
                    child: _buildItem(
                      context: context,
                      index: i,
                      item: widget.items[i],
                      selected: i == selectedIdx,
                      paintInlineLens: !hasMeasuredLens && i == selectedIdx,
                      lensDecoration: lensDecoration,
                      useDark: useDark,
                      itemHeight: itemHeight,
                      horizontalPad: horizontalPad,
                      fontSize: fontSize,
                    ),
                  )
                else
                  _buildItem(
                    context: context,
                    index: i,
                    item: widget.items[i],
                    selected: i == selectedIdx,
                    paintInlineLens: !hasMeasuredLens && i == selectedIdx,
                    lensDecoration: lensDecoration,
                    useDark: useDark,
                    itemHeight: itemHeight,
                    horizontalPad: horizontalPad,
                    fontSize: fontSize,
                  ),
            ],
          ),
        ],
      );
    }

    return SelectionContainer.disabled(
      child: OmniGlassSurface(
        borderRadius: BorderRadius.circular(999),
        padding: EdgeInsets.all(pad),
        darkOverlay: widget.darkOverlay,
        enableBlur: widget.enableBlur,
        tintColor: glass.capsuleTrackTint(
          brightness,
          darkOverlay: widget.darkOverlay,
        ),
        child: widget.expand
            ? LayoutBuilder(
                builder: (context, constraints) {
                  if (_lastTrackWidth != constraints.maxWidth) {
                    _lastTrackWidth = constraints.maxWidth;
                    _scheduleMeasure();
                  }
                  return buildTrack();
                },
              )
            : buildTrack(),
      ),
    );
  }

  Widget _buildItem({
    required BuildContext context,
    required int index,
    required OmniGlassCapsuleItem<T> item,
    required bool selected,
    required bool paintInlineLens,
    required BoxDecoration lensDecoration,
    required bool useDark,
    required double itemHeight,
    required double horizontalPad,
    required double fontSize,
  }) {
    final theme = Theme.of(context);
    final hovered = _hoveredIndex == index;
    final activeColor = widget.accentPill
        ? Colors.white
        : theme.colorScheme.primary;
    final textColor = selected
        ? activeColor
        : (hovered
            ? (useDark ? const Color(0xFFEDF0FF) : const Color(0xFF171B25))
            : (useDark ? const Color(0xFF9CA4B8) : const Color(0xFF5A6274)));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoveredIndex = index),
      onExit: (_) {
        if (_hoveredIndex == index) {
          setState(() => _hoveredIndex = null);
        }
      },
      child: GestureDetector(
        key: item.key,
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onChanged(item.value),
        child: Container(
          key: _itemKeys[index],
          height: itemHeight,
          padding: EdgeInsets.symmetric(horizontal: horizontalPad),
          alignment: Alignment.center,
          decoration: paintInlineLens ? lensDecoration : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item.icon != null) ...[
                IconTheme.merge(
                  data: IconThemeData(color: textColor, size: fontSize + 2),
                  child: item.icon!,
                ),
                const SizedBox(width: 5),
              ],
              if (widget.expand)
                Flexible(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: fontSize,
                      height: 1.1,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: textColor,
                    ),
                  ),
                )
              else
                Text(
                  item.label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: fontSize,
                    height: 1.1,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: textColor,
                  ),
                ),
              if (item.badge != null && item.badge!.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  item.badge!,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: fontSize - 2,
                    height: 1.1,
                    fontWeight: FontWeight.w500,
                    color: textColor.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
