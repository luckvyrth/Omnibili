import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/models/user_profile.dart';
import '../../core/models/video_interaction.dart';
import '../../core/models/video_item.dart';
import 'bili_icons.dart';

/// Native Bilibili interactive action bar matching the official desktop client:
/// large borderless HD vector icons with counts underneath, click spring
/// bounce, and long-press / button Triple Combo charging ring + burst.
class OmniVideoActionBar extends StatefulWidget {
  final OmniVideoRelation relation;
  final int likeCount;
  final int coinCount;
  final int favoriteCount;
  final bool busy;
  final VoidCallback onLikeTap;
  final VoidCallback onCoinTap;
  final VoidCallback onFavTap;
  final VoidCallback onTripleTap;

  const OmniVideoActionBar({
    super.key,
    required this.relation,
    required this.likeCount,
    required this.coinCount,
    required this.favoriteCount,
    this.busy = false,
    required this.onLikeTap,
    required this.onCoinTap,
    required this.onFavTap,
    required this.onTripleTap,
  });

  @override
  State<OmniVideoActionBar> createState() => _OmniVideoActionBarState();
}

class _OmniVideoActionBarState extends State<OmniVideoActionBar>
    with TickerProviderStateMixin {
  late final AnimationController _chargeController;
  late final AnimationController _burstController;
  bool _isCharging = false;

  @override
  void initState() {
    super.initState();
    _chargeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
      reverseDuration: const Duration(milliseconds: 260),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _completeTriple();
        }
      });

    _burstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void dispose() {
    _chargeController.dispose();
    _burstController.dispose();
    super.dispose();
  }

  void _completeTriple() {
    if (!mounted) return;
    setState(() => _isCharging = false);
    _chargeController.reset();
    _burstController.forward(from: 0);
    widget.onTripleTap();
  }

  void _startLongPressCharge() {
    if (widget.busy) return;
    setState(() => _isCharging = true);
    _chargeController.forward(from: 0);
  }

  void _cancelLongPressCharge() {
    if (!_isCharging) return;
    setState(() => _isCharging = false);
    if (_chargeController.status != AnimationStatus.completed) {
      _chargeController.reverse();
    }
  }

  void _triggerTripleWithBurst() {
    if (widget.busy) return;
    _burstController.forward(from: 0);
    widget.onTripleTap();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;

    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[
        _chargeController,
        _burstController,
      ]),
      builder: (context, _) {
        final chargeProgress = _chargeController.value;
        final burstProgress = _burstController.value;
        final popScale = burstProgress > 0 && burstProgress < 1
            ? 1.0 + math.sin(burstProgress * math.pi) * 0.16
            : 1.0;

        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            GestureDetector(
              onLongPressStart: (_) => _startLongPressCharge(),
              onLongPressEnd: (_) => _cancelLongPressCharge(),
              onLongPressCancel: _cancelLongPressCharge,
              child: Transform.scale(
                scale: popScale,
                child: _BiliActionColumn(
                  key: const Key('video_action_like'),
                  selected: widget.relation.liked,
                  enabled: !widget.busy,
                  accentColor: accent,
                  chargeProgress: chargeProgress,
                  burstProgress: burstProgress,
                  tooltip: '点赞（长按 1 秒一键三连）',
                  label: widget.likeCount > 0
                      ? OmniVideoItem.formatCount(widget.likeCount)
                      : '点赞',
                  iconBuilder: (color) => BiliLikeIcon(
                    size: 26,
                    color: color,
                    filled: widget.relation.liked,
                  ),
                  onTap: widget.onLikeTap,
                ),
              ),
            ),
            Transform.scale(
              scale: popScale,
              child: _BiliActionColumn(
                key: const Key('video_action_coin'),
                selected: widget.relation.coined,
                enabled: !widget.busy,
                accentColor: accent,
                chargeProgress: chargeProgress,
                burstProgress: burstProgress,
                tooltip: '投币',
                label: widget.coinCount > 0
                    ? OmniVideoItem.formatCount(widget.coinCount)
                    : '投币',
                iconBuilder: (color) => BiliCoinIcon(
                  size: 26,
                  color: color,
                  filled: widget.relation.coined,
                ),
                onTap: widget.onCoinTap,
              ),
            ),
            Transform.scale(
              scale: popScale,
              child: _BiliActionColumn(
                key: const Key('video_action_fav'),
                selected: widget.relation.favorited,
                enabled: !widget.busy,
                accentColor: accent,
                chargeProgress: chargeProgress,
                burstProgress: burstProgress,
                tooltip: '收藏',
                label: widget.favoriteCount > 0
                    ? OmniVideoItem.formatCount(widget.favoriteCount)
                    : '收藏',
                iconBuilder: (color) => BiliFavIcon(
                  size: 26,
                  color: color,
                  filled: widget.relation.favorited,
                ),
                onTap: widget.onFavTap,
              ),
            ),
            Transform.scale(
              scale: popScale,
              child: _BiliActionColumn(
                key: const Key('video_action_triple'),
                selected: widget.relation.isTripled,
                enabled: !widget.busy,
                accentColor: accent,
                chargeProgress: 0,
                burstProgress: burstProgress,
                tooltip: '一键三连',
                label: '三连',
                iconBuilder: (color) => BiliTripleIcon(
                  size: 26,
                  color: color,
                  filled: widget.relation.isTripled,
                ),
                onTap: _triggerTripleWithBurst,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BiliActionColumn extends StatefulWidget {
  final bool selected;
  final bool enabled;
  final Color accentColor;
  final double chargeProgress;
  final double burstProgress;
  final String tooltip;
  final String label;
  final Widget Function(Color color) iconBuilder;
  final VoidCallback onTap;

  const _BiliActionColumn({
    super.key,
    required this.selected,
    required this.enabled,
    required this.accentColor,
    required this.chargeProgress,
    required this.burstProgress,
    required this.tooltip,
    required this.label,
    required this.iconBuilder,
    required this.onTap,
  });

  @override
  State<_BiliActionColumn> createState() => _BiliActionColumnState();
}

class _BiliActionColumnState extends State<_BiliActionColumn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounceController;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
  }

  @override
  void dispose() {
    _bounceController.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (!widget.enabled) return;
    _bounceController.forward(from: 0);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final iconColor = widget.selected
        ? widget.accentColor
        : (_hovered ? scheme.onSurface : scheme.onSurfaceVariant);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: AnimatedBuilder(
              animation: _bounceController,
              builder: (context, _) {
                final t = _bounceController.value;
                final clickScale = t > 0 && t < 1
                    ? 1.0 + math.sin(t * math.pi) * 0.22
                    : 1.0;

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CustomPaint(
                      painter: (widget.chargeProgress > 0 ||
                              widget.burstProgress > 0)
                          ? _TripleRingPainter(
                              chargeProgress: widget.chargeProgress,
                              burstProgress: widget.burstProgress,
                              color: widget.accentColor,
                            )
                          : null,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _hovered
                              ? widget.accentColor.withValues(alpha: 0.08)
                              : Colors.transparent,
                        ),
                        child: Transform.scale(
                          scale: clickScale,
                          child: widget.iconBuilder(iconColor),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            widget.selected ? FontWeight.w600 : FontWeight.w500,
                        color: widget.selected
                            ? widget.accentColor
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _TripleRingPainter extends CustomPainter {
  final double chargeProgress;
  final double burstProgress;
  final Color color;

  const _TripleRingPainter({
    required this.chargeProgress,
    required this.burstProgress,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) + 2;

    if (chargeProgress > 0) {
      final ringPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        math.pi * 2 * chargeProgress,
        false,
        ringPaint,
      );
    }

    if (burstProgress > 0 && burstProgress < 1) {
      final alpha = (1.0 - burstProgress).clamp(0.0, 1.0);
      final dotPaint = Paint()..color = color.withValues(alpha: alpha);
      const count = 8;
      for (var i = 0; i < count; i++) {
        final angle = (math.pi * 2 * i) / count;
        final dist = radius + 12 * burstProgress;
        final dx = center.dx + math.cos(angle) * dist;
        final dy = center.dy + math.sin(angle) * dist;
        canvas.drawCircle(
          Offset(dx, dy),
          2.6 * (1.0 - burstProgress * 0.5),
          dotPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TripleRingPainter oldDelegate) =>
      oldDelegate.chargeProgress != chargeProgress ||
      oldDelegate.burstProgress != burstProgress ||
      oldDelegate.color != color;
}

/// Interactive coin count picker dialog (1 or 2 coins + optional also-like).
class CoinPickerDialog extends StatefulWidget {
  final String videoTitle;

  const CoinPickerDialog({super.key, this.videoTitle = ''});

  @override
  State<CoinPickerDialog> createState() => _CoinPickerDialogState();
}

class _CoinPickerDialogState extends State<CoinPickerDialog> {
  int _multiply = 2;
  bool _alsoLike = true;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('为视频投币'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.videoTitle.isNotEmpty) ...[
            Text(
              widget.videoTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
          ],
          SegmentedButton<int>(
            segments: const [
              ButtonSegment<int>(value: 1, label: Text('投 1 枚币')),
              ButtonSegment<int>(value: 2, label: Text('投 2 枚币')),
            ],
            selected: <int>{_multiply},
            onSelectionChanged: (sel) {
              if (sel.isNotEmpty) {
                setState(() => _multiply = sel.first);
              }
            },
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('同时点赞视频'),
            value: _alsoLike,
            onChanged: (v) => setState(() => _alsoLike = v ?? false),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context).pop((multiply: _multiply, alsoLike: _alsoLike)),
          child: const Text('确认投币'),
        ),
      ],
    );
  }
}

/// Interactive favorite folder checklist dialog.
class FavFolderPickerDialog extends StatefulWidget {
  final List<OmniFavFolder> folders;

  const FavFolderPickerDialog({super.key, required this.folders});

  @override
  State<FavFolderPickerDialog> createState() => _FavFolderPickerDialogState();
}

class _FavFolderPickerDialogState extends State<FavFolderPickerDialog> {
  late final Set<int> _selectedIds;
  late final Set<int> _initialIds;

  @override
  void initState() {
    super.initState();
    _initialIds = {
      for (final f in widget.folders)
        if (f.favState) f.id,
    };
    _selectedIds = Set<int>.from(_initialIds);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('添加到收藏夹'),
      content: SizedBox(
        width: 340,
        child: widget.folders.isEmpty
            ? const Text('暂无可用收藏夹')
            : ListView.builder(
                shrinkWrap: true,
                itemCount: widget.folders.length,
                itemBuilder: (context, index) {
                  final folder = widget.folders[index];
                  final checked = _selectedIds.contains(folder.id);
                  return CheckboxListTile(
                    dense: true,
                    title: Text(folder.title),
                    subtitle: Text('${folder.mediaCount} 个内容'),
                    value: checked,
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selectedIds.add(folder.id);
                        } else {
                          _selectedIds.remove(folder.id);
                        }
                      });
                    },
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final add = _selectedIds.difference(_initialIds).toList();
            final del = _initialIds.difference(_selectedIds).toList();
            Navigator.of(context).pop((addIds: add, delIds: del));
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// Shows the 1-or-2 coin picker dialog and returns the selected coin count & alsoLike.
Future<({int multiply, bool alsoLike})?> showOmniCoinDialog(
  BuildContext context, {
  String videoTitle = '',
}) {
  return showDialog<({int multiply, bool alsoLike})>(
    context: context,
    builder: (_) => CoinPickerDialog(videoTitle: videoTitle),
  );
}

/// Shows the favorite folder checklist dialog and returns added/removed folder IDs.
Future<({List<int> addIds, List<int> delIds})?> showOmniFavFolderDialog(
  BuildContext context,
  List<OmniFavFolder> folders,
) {
  return showDialog<({List<int> addIds, List<int> delIds})>(
    context: context,
    builder: (_) => FavFolderPickerDialog(folders: folders),
  );
}
