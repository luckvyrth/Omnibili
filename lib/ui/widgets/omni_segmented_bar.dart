import 'package:flutter/material.dart';

import '../theme/omni_glass_theme.dart';

/// Descriptor for a single segment inside [OmniSegmentedBar].
class OmniSegmentedItem<T> {
  final T value;
  final String label;
  final Key? key;

  const OmniSegmentedItem({
    required this.value,
    required this.label,
    this.key,
  });
}

/// Apple-style sliding segmented control featuring a soft light-gray groove,
/// a solid white elevated thumb that slides smoothly between options, and
/// zero borders or checkmarks.
class OmniSegmentedBar<T> extends StatefulWidget {
  final List<OmniSegmentedItem<T>> items;
  final T selectedValue;
  final ValueChanged<T> onChanged;
  final bool compact;

  const OmniSegmentedBar({
    super.key,
    required this.items,
    required this.selectedValue,
    required this.onChanged,
    this.compact = false,
  });

  @override
  State<OmniSegmentedBar<T>> createState() => _OmniSegmentedBarState<T>();
}

class _OmniSegmentedBarState<T> extends State<OmniSegmentedBar<T>> {
  final GlobalKey _trackKey = GlobalKey();
  List<GlobalKey> _itemKeys = <GlobalKey>[];
  double _thumbLeft = 0;
  double _thumbWidth = 0;
  int? _hoveredIndex;

  @override
  void initState() {
    super.initState();
    _syncItemKeys();
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(covariant OmniSegmentedBar<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _syncItemKeys();
      _thumbWidth = 0;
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
      _measureSelectedThumb();
    });
  }

  void _measureSelectedThumb() {
    final idx = _selectedIndex;
    if (idx < 0 || idx >= _itemKeys.length) {
      if (_thumbWidth != 0) {
        setState(() => _thumbWidth = 0);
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
    if ((nextLeft - _thumbLeft).abs() > 0.2 ||
        (nextWidth - _thumbWidth).abs() > 0.2) {
      setState(() {
        _thumbLeft = nextLeft;
        _thumbWidth = nextWidth;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final glass = OmniGlassThemeExtension.of(context);
    final pad = widget.compact ? 2.5 : 3.5;
    final outerRadius = 999.0;
    final thumbRadius = 999.0;
    final itemHeight = widget.compact ? 26.0 : 31.0;
    final horizontalPad = widget.compact ? 11.0 : 15.0;
    final fontSize = widget.compact ? 11.5 : 13.0;

    final grooveColor = glass.capsuleTrackTint(brightness);
    final thumbColor = glass.capsuleLensTint(brightness);
    final thumbShadows = isDark
        ? const <BoxShadow>[
            BoxShadow(
              color: Color(0x28000000),
              blurRadius: 6,
              offset: Offset(0, 1.5),
            ),
          ]
        : const <BoxShadow>[
            BoxShadow(
              color: Color(0x16000000),
              blurRadius: 6,
              offset: Offset(0, 1.5),
            ),
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 1,
              offset: Offset(0, 0.5),
            ),
          ];

    final thumbDecoration = BoxDecoration(
      color: thumbColor,
      borderRadius: BorderRadius.circular(thumbRadius),
      border: Border.all(
        color: glass.specularBorder(brightness),
        width: 1.0,
      ),
      boxShadow: thumbShadows,
    );

    final selectedIdx = _selectedIndex;
    final hasMeasuredThumb = _thumbWidth > 0 && selectedIdx >= 0;

    return SelectionContainer.disabled(
      child: Container(
        padding: EdgeInsets.all(pad),
        decoration: BoxDecoration(
          color: grooveColor,
          borderRadius: BorderRadius.circular(outerRadius),
          border: Border.all(
            color: glass.specularBorder(brightness),
            width: 1.0,
          ),
        ),
        child: Stack(
          key: _trackKey,
          clipBehavior: Clip.none,
          children: [
            if (hasMeasuredThumb)
              AnimatedPositioned(
                duration: OmniMotion.capsuleSlide,
                curve: OmniMotion.continuity,
                left: _thumbLeft,
                width: _thumbWidth,
                top: 0,
                bottom: 0,
                child: DecoratedBox(decoration: thumbDecoration),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < widget.items.length; i++)
                  _buildSegment(
                    index: i,
                    item: widget.items[i],
                    selected: i == selectedIdx,
                    paintInlineThumb: !hasMeasuredThumb && i == selectedIdx,
                    thumbDecoration: thumbDecoration,
                    isDark: isDark,
                    itemHeight: itemHeight,
                    horizontalPad: horizontalPad,
                    fontSize: fontSize,
                    thumbRadius: thumbRadius,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegment({
    required int index,
    required OmniSegmentedItem<T> item,
    required bool selected,
    required bool paintInlineThumb,
    required BoxDecoration thumbDecoration,
    required bool isDark,
    required double itemHeight,
    required double horizontalPad,
    required double fontSize,
    required double thumbRadius,
  }) {
    final hovered = _hoveredIndex == index;
    final activeColor = Theme.of(context).colorScheme.primary;
    final textColor = selected
        ? activeColor
        : (hovered
            ? (isDark ? const Color(0xFFD1D1D6) : const Color(0xFF303237))
            : (isDark ? const Color(0xFF98989D) : const Color(0xFF61666D)));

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
          decoration: paintInlineThumb
              ? thumbDecoration
              : BoxDecoration(
                  borderRadius: BorderRadius.circular(thumbRadius),
                ),
          child: Text(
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
        ),
      ),
    );
  }
}
