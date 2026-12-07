import 'package:flutter/material.dart';

import '../../../core/models/content_ecosystem.dart';
import '../../../core/network/bili_endpoints.dart';
import '../bili_icons.dart';

const Map<String, String> _liveImageHeaders = <String, String>{
  'Referer': BiliEndpoints.liveReferer,
  'User-Agent': BiliEndpoints.pcUserAgent,
};

Color? _tryParseHexColor(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  var hex = s.startsWith('#') ? s.substring(1) : s;
  if (hex.length == 6) {
    hex = 'FF$hex';
  }
  if (hex.length != 8) return null;
  final val = int.tryParse(hex, radix: 16);
  return val == null ? null : Color(val);
}

String formatLiveCountdown(int totalSeconds) {
  final secs = totalSeconds < 0 ? 0 : totalSeconds;
  if (secs < 60) return '${secs}s';
  final m = secs ~/ 60;
  final s = secs % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

/// Compact level-tiered fan medal badge modeled after PiliPlus `MedalWidget`.
class OmniLiveMedalBadge extends StatelessWidget {
  final String medalName;
  final int level;

  const OmniLiveMedalBadge({
    super.key,
    required this.medalName,
    required this.level,
  });

  static Color _colorForLevel(int level) {
    if (level >= 26) return const Color(0xFFD9822B);
    if (level >= 21) return const Color(0xFFD94F6B);
    if (level >= 16) return const Color(0xFFA3589D);
    if (level >= 11) return const Color(0xFF5B6BC0);
    if (level >= 6) return const Color(0xFF3E8E75);
    return const Color(0xFF4E7FA8);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: _colorForLevel(level),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text.rich(
        strutStyle: const StrutStyle(height: 1, leading: 0, fontSize: 10),
        TextSpan(
          children: [
            TextSpan(
              text: medalName,
              style: const TextStyle(
                height: 1,
                fontSize: 10,
                color: Colors.white,
              ),
            ),
            TextSpan(
              text: ' $level',
              style: const TextStyle(
                height: 1,
                fontSize: 10,
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two-tone price-tiered SuperChat card with official colors, live countdown
/// timer bar, and official `BiliSvg` close icon.
class OmniLiveSuperChatCard extends StatelessWidget {
  final OmniLiveChatMessage item;
  final DateTime? now;
  final VoidCallback? onRemove;

  const OmniLiveSuperChatCard({
    super.key,
    required this.item,
    this.now,
    this.onRemove,
  });

  static ({Color headerBg, Color bodyBg, Color nameColor}) paletteForPrice(
    int price, {
    String customBg = '',
    String customBottom = '',
  }) {
    final parsedBg = _tryParseHexColor(customBg);
    final parsedBottom = _tryParseHexColor(customBottom);
    if (parsedBg != null && parsedBottom != null) {
      return (
        headerBg: parsedBg,
        bodyBg: parsedBottom,
        nameColor: Color.lerp(parsedBottom, Colors.black, 0.28) ?? parsedBottom,
      );
    }
    if (price >= 2000) {
      return (
        headerBg: const Color(0xFFFFD6DE),
        bodyBg: const Color(0xFFAB1A32),
        nameColor: const Color(0xFF8B1125),
      );
    }
    if (price >= 1000) {
      return (
        headerBg: const Color(0xFFFFD8D8),
        bodyBg: const Color(0xFFE54D4D),
        nameColor: const Color(0xFF9E2525),
      );
    }
    if (price >= 500) {
      return (
        headerBg: const Color(0xFFFFEBDB),
        bodyBg: const Color(0xFFE09443),
        nameColor: const Color(0xFF8F5215),
      );
    }
    if (price >= 100) {
      return (
        headerBg: const Color(0xFFFFF1C5),
        bodyBg: const Color(0xFFD69E1C),
        nameColor: const Color(0xFF7B5706),
      );
    }
    if (price >= 50) {
      return (
        headerBg: const Color(0xFFDBFFFD),
        bodyBg: const Color(0xFF3E7D9E),
        nameColor: const Color(0xFF1F4F69),
      );
    }
    return (
      headerBg: const Color(0xFFEDF5FF),
      bodyBg: const Color(0xFF2A60B2),
      nameColor: const Color(0xFF1C427D),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = paletteForPrice(
      item.scPrice,
      customBg: item.scBgColor,
      customBottom: item.scBottomColor,
    );
    final initial =
        item.uname.isNotEmpty ? item.uname.characters.first.toUpperCase() : '?';
    final effectiveNow = now ?? DateTime.now();
    final remainingSec = item.remainingSecondsAt(effectiveNow);
    final progress = (item.scEndTime > 0 && item.scDuration > 0)
        ? (remainingSec / item.scDuration).clamp(0.0, 1.0)
        : null;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.bodyBg, width: 1.1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            color: palette.headerBg,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                ClipOval(
                  child: Container(
                    width: 26,
                    height: 26,
                    color: palette.bodyBg.withValues(alpha: 0.18),
                    alignment: Alignment.center,
                    child: item.avatarUrl.isNotEmpty
                        ? Image.network(
                            item.avatarUrl,
                            width: 26,
                            height: 26,
                            cacheWidth: 64,
                            fit: BoxFit.cover,
                            headers: _liveImageHeaders,
                            errorBuilder: (_, _, _) => Text(
                              initial,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: palette.nameColor,
                              ),
                            ),
                          )
                        : Text(
                            initial,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: palette.nameColor,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    children: [
                      if (item.medalName.isNotEmpty) ...[
                        OmniLiveMedalBadge(
                          medalName: item.medalName,
                          level: item.medalLevel,
                        ),
                        const SizedBox(width: 5),
                      ],
                      Flexible(
                        child: Text(
                          item.uname,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: palette.nameColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  remainingSec > 0
                      ? '¥${item.scPrice} · ${formatLiveCountdown(remainingSec)}'
                      : '¥${item.scPrice}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: palette.bodyBg,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                if (onRemove != null) ...[
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: onRemove,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: BiliSvg(
                        'ui/xmark_close_line',
                        size: 13.5,
                        color: palette.nameColor.withValues(alpha: 0.78),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Container(
            color: palette.bodyBg,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Text(
              item.text,
              style: const TextStyle(
                fontSize: 13,
                height: 1.35,
                color: Colors.white,
              ),
            ),
          ),
          if (progress != null)
            SizedBox(
              height: 3,
              child: ColoredBox(
                color: Colors.white.withValues(alpha: 0.22),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: progress,
                    heightFactor: 1.0,
                    child: const ColoredBox(color: Colors.white70),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Top pinned active SuperChat countdown strip above the chat feed.
class OmniLivePinnedScStrip extends StatelessWidget {
  final List<OmniLiveChatMessage> superChats;
  final DateTime now;
  final VoidCallback onOpenAll;

  const OmniLivePinnedScStrip({
    super.key,
    required this.superChats,
    required this.now,
    required this.onOpenAll,
  });

  @override
  Widget build(BuildContext context) {
    if (superChats.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const Key('live_pinned_sc_strip'),
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: Color(0x0DFFFFFF),
        border: Border(bottom: BorderSide(color: Color(0x18FFFFFF))),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(vertical: 6),
              itemCount: superChats.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, idx) {
                final sc = superChats[idx];
                final palette = OmniLiveSuperChatCard.paletteForPrice(
                  sc.scPrice,
                  customBg: sc.scBgColor,
                  customBottom: sc.scBottomColor,
                );
                final rem = sc.remainingSecondsAt(now);
                return GestureDetector(
                  onTap: onOpenAll,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: palette.bodyBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.24),
                        width: 0.7,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '¥${sc.scPrice} ${sc.uname}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (rem > 0) ...[
                          const SizedBox(width: 5),
                          Text(
                            formatLiveCountdown(rem),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 10,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 6),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              key: const Key('live_superchat_banner'),
              behavior: HitTestBehavior.opaque,
              onTap: onOpenAll,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0x26FFFFFF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'SC(${superChats.length})',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const BiliSvg(
                      'ui/arrow_right_narrow_line',
                      size: 12,
                      color: Colors.white70,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Active floating gift combo or guard banner entry shown on the video stage.
class OmniLiveGiftBannerItem {
  final String mergeKey;
  final OmniLiveMessageKind kind;
  final String uname;
  final String giftName;
  final int count;
  final int guardLevel;
  final String guardLabel;
  final String summaryText;
  final DateTime expiresAt;

  const OmniLiveGiftBannerItem({
    required this.mergeKey,
    required this.kind,
    required this.uname,
    required this.giftName,
    required this.count,
    this.guardLevel = 0,
    this.guardLabel = '',
    this.summaryText = '',
    required this.expiresAt,
  });

  OmniLiveGiftBannerItem copyWith({
    int? count,
    String? summaryText,
    DateTime? expiresAt,
  }) {
    return OmniLiveGiftBannerItem(
      mergeKey: mergeKey,
      kind: kind,
      uname: uname,
      giftName: giftName,
      count: count ?? this.count,
      guardLevel: guardLevel,
      guardLabel: guardLabel,
      summaryText: summaryText ?? this.summaryText,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }
}

/// Lightweight bottom-left floating gift combo & guard celebration stack.
class OmniLiveGiftBannerStack extends StatelessWidget {
  final List<OmniLiveGiftBannerItem> banners;

  const OmniLiveGiftBannerStack({
    super.key,
    required this.banners,
  });

  @override
  Widget build(BuildContext context) {
    if (banners.isEmpty) return const SizedBox.shrink();
    final accent = Theme.of(context).colorScheme.primary;
    return IgnorePointer(
      child: RepaintBoundary(
        child: Column(
          key: const Key('live_gift_banner_stack'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < banners.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              _buildBannerTile(banners[i], accent),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBannerTile(OmniLiveGiftBannerItem item, Color accent) {
    if (item.kind == OmniLiveMessageKind.guard) {
      return Container(
        key: Key('live_guard_banner_${item.mergeKey}'),
        padding: const EdgeInsets.fromLTRB(8, 5, 13, 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: const LinearGradient(
            colors: <Color>[
              Color(0xE09333EA),
              Color(0xB8D946EF),
              Color(0xD6141822),
            ],
          ),
          border: Border.all(
            color: const Color(0x80F0ABFC),
            width: 0.9,
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              blurRadius: 14,
              offset: Offset(0, 4),
              color: Color(0x66000000),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFFDE047),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                item.guardLabel.isNotEmpty ? item.guardLabel : '舰长',
                style: const TextStyle(
                  color: Color(0xFF581C87),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                '${item.uname} ${item.summaryText}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final initial =
        item.uname.isNotEmpty ? item.uname.characters.first.toUpperCase() : '礼';
    return Container(
      key: Key('live_gift_banner_${item.mergeKey}'),
      padding: const EdgeInsets.fromLTRB(7, 5, 13, 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          colors: <Color>[
            accent.withValues(alpha: 0.88),
            accent.withValues(alpha: 0.45),
            const Color(0xD6141822),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 0.85,
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            blurRadius: 12,
            offset: Offset(0, 4),
            color: Color(0x55000000),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.22),
            ),
            alignment: Alignment.center,
            child: Text(
              initial,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              '${item.uname} 投喂 ${item.giftName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '×${item.count}',
            style: const TextStyle(
              color: Color(0xFFFDE047),
              fontSize: 14.5,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Top-left floating interactive activity widget stack for Anchor Lot (天选时刻)
/// and Popularity Red Pocket (人气红包), strictly user-triggered.
class OmniLiveActivityStack extends StatelessWidget {
  final OmniLiveAnchorLot? anchorLot;
  final bool anchorLotCollapsed;
  final bool joiningAnchorLot;
  final OmniLiveRedPocket? redPocket;
  final bool drawingRedPocket;
  final DateTime now;
  final VoidCallback onToggleAnchorLotCollapsed;
  final VoidCallback onDismissAnchorLot;
  final ValueChanged<OmniLiveAnchorLot> onJoinAnchorLot;
  final ValueChanged<OmniLiveRedPocket> onDrawRedPocket;
  final VoidCallback onDismissRedPocket;
  final VoidCallback onOpenWebRoom;

  const OmniLiveActivityStack({
    super.key,
    this.anchorLot,
    this.anchorLotCollapsed = false,
    this.joiningAnchorLot = false,
    this.redPocket,
    this.drawingRedPocket = false,
    required this.now,
    required this.onToggleAnchorLotCollapsed,
    required this.onDismissAnchorLot,
    required this.onJoinAnchorLot,
    required this.onDrawRedPocket,
    required this.onDismissRedPocket,
    required this.onOpenWebRoom,
  });

  @override
  Widget build(BuildContext context) {
    final lot = anchorLot;
    final rp = redPocket;
    if (lot == null && rp == null) return const SizedBox.shrink();
    final accent = Theme.of(context).colorScheme.primary;

    return RepaintBoundary(
      child: SelectionContainer.disabled(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 272),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (lot != null) _buildAnchorLotWidget(lot, accent),
              if (lot != null && rp != null) const SizedBox(height: 8),
              if (rp != null) _buildRedPocketWidget(rp),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAnchorLotWidget(OmniLiveAnchorLot lot, Color accent) {
    final rem = lot.remainingSecondsAt(now);
    if (anchorLotCollapsed && !lot.isEnded) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: const Key('live_anchor_lot_pill'),
          onTap: onToggleAnchorLotCollapsed,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xEA161822),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: accent.withValues(alpha: 0.55)),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  blurRadius: 14,
                  offset: Offset(0, 4),
                  color: Color(0x66000000),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                BiliSvg('ui/gift_lottery_line', size: 14, color: accent),
                const SizedBox(width: 6),
                Text(
                  rem > 0
                      ? '天选时刻 · ${formatLiveCountdown(rem)}'
                      : '天选时刻',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final conditionText = lot.danmu.isNotEmpty
        ? '发送口令「${lot.danmu}」${lot.requireText.isNotEmpty ? ' · ${lot.requireText}' : ''}'
        : (lot.requireText.isNotEmpty
            ? lot.requireText
            : (lot.giftName.isNotEmpty
                ? '条件：赠送 ${lot.giftName} ×${lot.giftNum}'
                : '满足直播间条件即可参与抽奖'));

    return Container(
      key: const Key('live_anchor_lot_card'),
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      decoration: BoxDecoration(
        color: const Color(0xEE161822),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.48), width: 1.0),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            blurRadius: 20,
            offset: Offset(0, 8),
            color: Color(0x78000000),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(7),
                ),
                alignment: Alignment.center,
                child: const BiliSvg(
                  'ui/gift_lottery_line',
                  size: 14,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '天选时刻 · ${lot.awardName}${lot.awardNum > 1 ? ' ×${lot.awardNum}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  lot.status == 2
                      ? '已开奖'
                      : (lot.status == 1
                          ? '已结束'
                          : (rem > 0 ? formatLiveCountdown(rem) : '进行中')),
                  style: const TextStyle(
                    color: Color(0xFFFDA4AF),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (lot.status == 2 && lot.winners.isNotEmpty)
            Text(
              '恭喜中奖：${lot.winners.take(4).join('、')}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFFDE047),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            )
          else
            Text(
              conditionText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (!lot.isEnded)
                Expanded(
                  child: SizedBox(
                    height: 26,
                    child: FilledButton(
                      key: lot.isFreeJoinable
                          ? const Key('live_anchor_lot_join_btn')
                          : const Key('live_anchor_lot_web_btn'),
                      onPressed: joiningAnchorLot
                          ? null
                          : () {
                              if (lot.isFreeJoinable) {
                                onJoinAnchorLot(lot);
                              } else {
                                onOpenWebRoom();
                              }
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: Text(
                        joiningAnchorLot
                            ? '参与中...'
                            : (lot.isFreeJoinable
                                ? (lot.danmu.isNotEmpty ? '一键发口令参与' : '一键参与')
                                : '网页参与'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              if (!lot.isEnded) const SizedBox(width: 6),
              SizedBox(
                height: 26,
                child: TextButton(
                  onPressed:
                      lot.isEnded ? onDismissAnchorLot : onToggleAnchorLotCollapsed,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white70,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    minimumSize: const Size(0, 26),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    textStyle: const TextStyle(fontSize: 11),
                  ),
                  child: Text(lot.isEnded ? '关闭' : '收起'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRedPocketWidget(OmniLiveRedPocket rp) {
    final rem = rp.remainingSecondsAt(now);
    return Container(
      key: const Key('live_red_pocket_pill'),
      padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(
          colors: <Color>[Color(0xEBDC2626), Color(0xE6EA580C)],
        ),
        border: Border.all(
          color: const Color(0x80FED7AA),
          width: 0.9,
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            blurRadius: 16,
            offset: Offset(0, 4),
            color: Color(0x55DC2626),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BiliSvg(
            'ui/red_envelope_fill',
            size: 15,
            color: Color(0xFFFEF08A),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              rp.ended
                  ? (rp.winners.isNotEmpty
                      ? '红包已开：${rp.winners.take(2).join('、')}'
                      : '人气红包已开奖')
                  : '人气红包${rp.totalPrice > 0 ? ' · ${rp.totalPrice}电池' : ''}${rem > 0 ? ' · ${formatLiveCountdown(rem)}' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 7),
          if (!rp.ended)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                key: const Key('live_red_pocket_draw_btn'),
                onTap: drawingRedPocket ? null : () => onDrawRedPocket(rp),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF08A),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    drawingRedPocket ? '...' : '抢红包',
                    style: const TextStyle(
                      color: Color(0xFF991B1B),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            )
          else
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: onDismissRedPocket,
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: BiliSvg(
                    'ui/xmark_close_line',
                    size: 12,
                    color: Colors.white70,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// PiliPlus-aligned dark translucent chat & SuperChat panel for [LiveRoomPage].
class OmniLiveChatPanel extends StatelessWidget {
  final List<OmniLiveChatMessage> messages;
  final List<OmniLiveChatMessage> superChats;
  final int anchorUid;
  final ScrollController scrollController;
  final bool disableAutoScroll;
  final VoidCallback onJumpToBottom;
  final bool showingSuperChatTab;
  final ValueChanged<bool> onToggleSuperChatTab;
  final DateTime? now;
  final ValueChanged<OmniLiveChatMessage>? onReplyToMessage;

  const OmniLiveChatPanel({
    super.key,
    required this.messages,
    required this.superChats,
    required this.anchorUid,
    required this.scrollController,
    required this.disableAutoScroll,
    required this.onJumpToBottom,
    required this.showingSuperChatTab,
    required this.onToggleSuperChatTab,
    this.now,
    this.onReplyToMessage,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final effectiveNow = now ?? DateTime.now();

    if (showingSuperChatTab) {
      return Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Color(0x18FFFFFF)),
              ),
            ),
            child: Row(
              children: [
                Text(
                  '醒目留言 (${superChats.length})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => onToggleSuperChatTab(false),
                  icon: const BiliSvg(
                    'ui/arrow_left_line',
                    size: 14,
                    color: Colors.white70,
                  ),
                  label: const Text(
                    '返回聊天',
                    style: TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: superChats.isEmpty
                ? const Center(
                    child: Text(
                      '暂无醒目留言',
                      style: TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: superChats.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) => OmniLiveSuperChatCard(
                      item: superChats[idx],
                      now: effectiveNow,
                    ),
                  ),
          ),
        ],
      );
    }

    return Column(
      children: [
        if (superChats.isNotEmpty)
          OmniLivePinnedScStrip(
            superChats: superChats,
            now: effectiveNow,
            onOpenAll: () => onToggleSuperChatTab(true),
          ),
        Expanded(
          child: Stack(
            children: [
              ListView.separated(
                key: const Key('live_chat_list'),
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                itemCount: messages.length,
                separatorBuilder: (_, _) => const SizedBox(height: 7),
                itemBuilder: (context, index) => _buildMessageRow(
                  messages[index],
                  accent,
                  effectiveNow,
                ),
              ),
              if (disableAutoScroll)
                Positioned(
                  right: 12,
                  bottom: 8,
                  child: GestureDetector(
                    key: const Key('live_jump_bottom_btn'),
                    onTap: onJumpToBottom,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x40000000),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          BiliSvg(
                            'ui/arrow_down_line',
                            size: 13,
                            color: Colors.white,
                          ),
                          SizedBox(width: 4),
                          Text(
                            '回到底部',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMessageRow(
    OmniLiveChatMessage m,
    Color accent,
    DateTime effectiveNow,
  ) {
    if (m.isSuperChat || m.kind == OmniLiveMessageKind.superChat) {
      return OmniLiveSuperChatCard(item: m, now: effectiveNow);
    }
    if (m.kind == OmniLiveMessageKind.guard) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0x2EA855F7),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0x5CD8B4FE), width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BiliSvg(
                'ui/star_favorite_fill',
                size: 12.5,
                color: Color(0xFFFDE047),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  '${m.uname} ${m.text}',
                  style: const TextStyle(
                    color: Color(0xFFF3E8FF),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (m.kind == OmniLiveMessageKind.gift) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: accent.withValues(alpha: 0.30),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              BiliSvg('ui/gift_lottery_line', size: 12.5, color: accent),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  '${m.uname} ${m.text}',
                  style: const TextStyle(
                    color: Color(0xFFFBCFE8),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (m.kind == OmniLiveMessageKind.system) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
          decoration: BoxDecoration(
            color: const Color(0x1E38BDF8),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0x4538BDF8), width: 0.75),
          ),
          child: Text(
            m.text,
            style: const TextStyle(
              color: Color(0xFFBAE6FD),
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    final isAnchor = anchorUid > 0 && m.uid == anchorUid;
    final bubble = Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0x18FFFFFF),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  if (isAnchor)
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Container(
                        margin: const EdgeInsets.only(right: 5),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: accent, width: 0.9),
                        ),
                        child: Text(
                          '主播',
                          style: TextStyle(
                            fontSize: 9.5,
                            height: 1.1,
                            color: accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  if (m.medalName.isNotEmpty)
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 5),
                        child: OmniLiveMedalBadge(
                          medalName: m.medalName,
                          level: m.medalLevel,
                        ),
                      ),
                    ),
                  TextSpan(
                    text: '${m.uname}: ',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (m.replyUname.isNotEmpty)
                    TextSpan(
                      text: '@${m.replyUname} ',
                      style: const TextStyle(
                        color: Color(0xFF7DD3FC),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (m.emoteUrl.isEmpty) ..._buildInlineTextSpans(m),
                ],
              ),
            ),
            if (m.emoteUrl.isNotEmpty) ...[
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.network(
                  m.emoteUrl,
                  height: 44,
                  cacheWidth: 128,
                  fit: BoxFit.contain,
                  headers: _liveImageHeaders,
                  errorBuilder: (_, _, _) => Text(
                    m.text,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    if (onReplyToMessage == null || m.uid <= 0) return bubble;
    return GestureDetector(
      onTap: () => onReplyToMessage!(m),
      child: bubble,
    );
  }

  List<InlineSpan> _buildInlineTextSpans(OmniLiveChatMessage m) {
    if (m.inlineEmotes.isEmpty) {
      return <InlineSpan>[
        TextSpan(
          text: m.text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            height: 1.35,
          ),
        ),
      ];
    }
    final pattern = RegExp(
      m.inlineEmotes.keys.map(RegExp.escape).join('|'),
    );
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in pattern.allMatches(m.text)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: m.text.substring(cursor, match.start),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              height: 1.35,
            ),
          ),
        );
      }
      final token = match.group(0)!;
      final url = m.inlineEmotes[token];
      if (url != null && url.isNotEmpty) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: Image.network(
                url,
                width: 20,
                height: 20,
                cacheWidth: 64,
                fit: BoxFit.contain,
                headers: _liveImageHeaders,
                errorBuilder: (_, _, _) => Text(
                  token,
                  style: const TextStyle(color: Colors.white, fontSize: 12.5),
                ),
              ),
            ),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: token,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < m.text.length) {
      spans.add(
        TextSpan(
          text: m.text.substring(cursor),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            height: 1.35,
          ),
        ),
      );
    }
    return spans;
  }
}

/// PiliPlus-aligned rounded glass bottom danmaku composer with Live Like,
/// Live Emoticon Picker, and @reply target indicator.
class OmniLiveBottomInput extends StatefulWidget {
  final TextEditingController controller;
  final bool showDanmaku;
  final bool isSending;
  final VoidCallback onToggleDanmaku;
  final VoidCallback onSend;
  final String? replyTargetName;
  final VoidCallback? onClearReply;
  final VoidCallback? onLikeTap;
  final int sessionLikeCount;
  final List<OmniLiveEmotePackage> emotePackages;
  final bool showEmotePicker;
  final VoidCallback? onToggleEmotePicker;
  final ValueChanged<OmniLiveEmoteItem>? onSelectEmote;

  const OmniLiveBottomInput({
    super.key,
    required this.controller,
    required this.showDanmaku,
    required this.isSending,
    required this.onToggleDanmaku,
    required this.onSend,
    this.replyTargetName,
    this.onClearReply,
    this.onLikeTap,
    this.sessionLikeCount = 0,
    this.emotePackages = const <OmniLiveEmotePackage>[],
    this.showEmotePicker = false,
    this.onToggleEmotePicker,
    this.onSelectEmote,
  });

  @override
  State<OmniLiveBottomInput> createState() => _OmniLiveBottomInputState();
}

class _OmniLiveBottomInputState extends State<OmniLiveBottomInput> {
  int _selectedPkgIndex = 0;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final pkgs = widget.emotePackages;
    final safeIdx = pkgs.isEmpty ? 0 : _selectedPkgIndex.clamp(0, pkgs.length - 1);

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 11),
      decoration: const BoxDecoration(
        color: Color(0x16FFFFFF),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        border: Border(top: BorderSide(color: Color(0x1EFFFFFF))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.showEmotePicker)
            Container(
              key: const Key('live_emote_picker_panel'),
              height: 176,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: const Color(0xEB151822),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: pkgs.isEmpty
                  ? const Center(
                      child: Text(
                        '当前房间暂无可用表情包',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    )
                  : Column(
                      children: [
                        SizedBox(
                          height: 32,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            itemCount: pkgs.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 6),
                            itemBuilder: (_, i) {
                              final selected = i == safeIdx;
                              return GestureDetector(
                                onTap: () =>
                                    setState(() => _selectedPkgIndex = i),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? accent
                                        : Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    pkgs[i].pkgName,
                                    style: TextStyle(
                                      color: selected
                                          ? Colors.white
                                          : Colors.white70,
                                      fontSize: 11,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const Divider(height: 1, color: Color(0x18FFFFFF)),
                        Expanded(
                          child: GridView.builder(
                            padding: const EdgeInsets.all(8),
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 56,
                              mainAxisSpacing: 6,
                              crossAxisSpacing: 6,
                            ),
                            itemCount: pkgs[safeIdx].emotes.length,
                            itemBuilder: (_, idx) {
                              final emote = pkgs[safeIdx].emotes[idx];
                              return Tooltip(
                                message: emote.emoji,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () => widget.onSelectEmote?.call(emote),
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Image.network(
                                      emote.url,
                                      cacheWidth: 96,
                                      fit: BoxFit.contain,
                                      headers: _liveImageHeaders,
                                      errorBuilder: (_, _, _) => Center(
                                        child: Text(
                                          emote.emoji,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
            ),
          if (widget.replyTargetName != null &&
              widget.replyTargetName!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x2638BDF8),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '回复 @${widget.replyTargetName}',
                          style: const TextStyle(
                            color: Color(0xFF7DD3FC),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: widget.onClearReply,
                          child: const BiliSvg(
                            'ui/xmark_close_line',
                            size: 11,
                            color: Color(0xFF7DD3FC),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              if (widget.onLikeTap != null)
                Tooltip(
                  message: widget.sessionLikeCount > 0
                      ? '直播间点赞 (已点 ${widget.sessionLikeCount})'
                      : '直播间点赞',
                  child: IconButton(
                    key: const Key('live_like_btn'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 34,
                      height: 34,
                    ),
                    onPressed: widget.onLikeTap,
                    icon: BiliSvg(
                      widget.sessionLikeCount > 0
                          ? 'ui/hand_thumbsup_fill'
                          : 'ui/hand_thumbsup_line',
                      size: 18.5,
                      color:
                          widget.sessionLikeCount > 0 ? accent : Colors.white70,
                    ),
                  ),
                ),
              if (widget.onToggleEmotePicker != null)
                IconButton(
                  key: const Key('live_emote_toggle_btn'),
                  tooltip: '房间表情包',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 34,
                    height: 34,
                  ),
                  onPressed: widget.onToggleEmotePicker,
                  icon: BiliSvg(
                    'ui/emoji_circle_line',
                    size: 19,
                    color: widget.showEmotePicker ? accent : Colors.white70,
                  ),
                )
              else
                IconButton(
                  tooltip: widget.showDanmaku ? '关闭弹幕' : '开启弹幕',
                  onPressed: widget.onToggleDanmaku,
                  icon: BiliSvg(
                    widget.showDanmaku
                        ? 'ui/brandtv_danmu_on_line'
                        : 'ui/brandtv_danmu_off_line',
                    size: 20,
                    color: widget.showDanmaku ? Colors.white : Colors.white54,
                  ),
                ),
              const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: const Color(0x1FFFFFFF),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  alignment: Alignment.center,
                  child: TextField(
                    key: const Key('live_chat_input'),
                    controller: widget.controller,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => widget.onSend(),
                    decoration: InputDecoration(
                      hintText: (widget.replyTargetName ?? '').isNotEmpty
                          ? '回复 @${widget.replyTargetName}...'
                          : '发一条直播弹幕...',
                      hintStyle: const TextStyle(
                        color: Colors.white54,
                        fontSize: 13,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 36,
                height: 36,
                child: IconButton.filled(
                  key: const Key('live_chat_send_btn'),
                  style: IconButton.styleFrom(
                    backgroundColor: accent,
                    padding: EdgeInsets.zero,
                  ),
                  tooltip: '发送',
                  icon: const BiliSvg(
                    'ui/paper_plane_send_fill',
                    size: 15,
                    color: Colors.white,
                  ),
                  onPressed: widget.isSending ? null : widget.onSend,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
