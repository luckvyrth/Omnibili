import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Official Bilibili Little TV vector SVG logo.
/// Adaptive Omnibili app icon that automatically switches between the light
/// iridescent squircle and dark obsidian squircle based on current brightness.
class OmniAppIcon extends StatelessWidget {
  final double size;

  const OmniAppIcon({
    super.key,
    this.size = 28,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final asset = isDark
        ? 'assets/icons/app_icon_dark.png'
        : 'assets/icons/app_icon_light.png';
    return Image.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      isAntiAlias: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => BiliSvg(
        'ui/brandtv_normal_line',
        size: size,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class BiliTvLogo extends StatelessWidget {
  final double size;
  final Color color;

  const BiliTvLogo({
    super.key,
    this.size = 28,
    this.color = const Color(0xFFFB7299),
  });

  @override
  Widget build(BuildContext context) => OmniAppIcon(size: size);
}

/// Custom [SvgAssetLoader] for BDC iconfont exports under `assets/icons/bili/ui/`.
///
/// Bilibili's BDC iconfont SVG exports declare `viewBox="0 0 1024 1024"` while
/// their glyph coordinates sit on the iconfont baseline (`Y ∈ [139..1144]`,
/// optical center `Y = 640`). Shifting the viewBox to `0 128 1024 1024`
/// eliminates bottom clipping across overflowing `ui/` icons and vertically
/// centers them without modifying any asset file.
class _BiliUiSvgAssetLoader extends SvgAssetLoader {
  final Color? tintColor;

  const _BiliUiSvgAssetLoader(super.assetName, {this.tintColor});

  static const String _origViewBox = 'viewBox="0 0 1024 1024"';
  static const String _fixedViewBox = 'viewBox="0 128 1024 1024"';

  @override
  String provideSvg(ByteData? message) {
    var raw = super.provideSvg(message).replaceFirst(_origViewBox, _fixedViewBox);
    if (!raw.contains('shape-rendering=')) {
      raw = raw.replaceFirst('<svg', '<svg shape-rendering="geometricPrecision"');
    }
    final color = tintColor;
    if (color != null) {
      final rgb = (color.toARGB32() & 0x00FFFFFF).toRadixString(16).padLeft(6, '0');
      final hex = '#$rgb';
      raw = raw.replaceAll('currentColor', hex);
      if (color.a < 0.999) {
        final opacity = color.a.toStringAsFixed(3);
        raw = raw.replaceFirst('<svg', '<svg opacity="$opacity"');
      }
    }
    return raw;
  }

  @override
  SvgCacheKey cacheKey(BuildContext? context) {
    final base = super.cacheKey(context);
    return SvgCacheKey(
      theme: base.theme,
      colorMapper: base.colorMapper,
      keyData: ('bili_ui_vb128', tintColor?.toARGB32(), base.keyData),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _BiliUiSvgAssetLoader &&
      other.tintColor == tintColor &&
      super == other;

  @override
  int get hashCode => Object.hash(_BiliUiSvgAssetLoader, tintColor, super.hashCode);
}

/// Generic widget for the official Bilibili SVG library bundled under
/// `assets/icons/bili/` (see `docs/bili_icons.md`).
///
/// [name] is the path relative to that folder without extension, e.g.
/// `ui/hand_thumbsup_line`, `bilibili/coin`, `level/lv5-color`.
/// Pass [color] to tint monochrome (`currentColor`) icons; leave it null for
/// multi-colour icons such as the level badges.
class BiliSvg extends StatelessWidget {
  final String name;
  final double? size;
  final double? width;
  final double? height;
  final Color? color;

  const BiliSvg(
    this.name, {
    super.key,
    this.size,
    this.width,
    this.height,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final assetPath = 'assets/icons/bili/$name.svg';
    final filter =
        color == null ? null : ColorFilter.mode(color!, BlendMode.srcIn);
    if (name.startsWith('ui/')) {
      return SvgPicture(
        _BiliUiSvgAssetLoader(assetPath, tintColor: color),
        width: width ?? size,
        height: height ?? size,
        clipBehavior: Clip.none,
      );
    }
    return SvgPicture.asset(
      assetPath,
      width: width ?? size,
      height: height ?? size,
      colorFilter: filter,
    );
  }
}

/// Official Bilibili `video-like-icon` HD vector SVG.
class BiliLikeIcon extends StatelessWidget {
  final double size;
  final Color color;
  final bool filled;

  const BiliLikeIcon({
    super.key,
    this.size = 24,
    required this.color,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) => BiliSvg(
        filled ? 'bilibili/like' : 'ui/hand_thumbsup_line',
        size: size,
        color: color,
      );
}

/// Official Bilibili coin (`币`) HD vector SVG.
class BiliCoinIcon extends StatelessWidget {
  final double size;
  final Color color;
  final bool filled;

  const BiliCoinIcon({
    super.key,
    this.size = 24,
    required this.color,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) => BiliSvg(
        filled ? 'bilibili/coin' : 'ui/coin_text_line',
        size: size,
        color: color,
      );
}

/// Official Bilibili star / favorite HD vector SVG.
class BiliFavIcon extends StatelessWidget {
  final double size;
  final Color color;
  final bool filled;

  const BiliFavIcon({
    super.key,
    this.size = 24,
    required this.color,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) => BiliSvg(
        filled ? 'bilibili/favorite' : 'ui/star_favorite_line',
        size: size,
        color: color,
      );
}
/// Official Bilibili Triple Combo lightning-bolt vector SVG.
class BiliTripleIcon extends StatelessWidget {
  final double size;
  final Color color;
  final bool filled;

  const BiliTripleIcon({
    super.key,
    this.size = 24,
    required this.color,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) => BiliSvg(
        filled
            ? 'ui/battery_charge_simple_fill'
            : 'ui/battery_charge_simple_line',
        size: size,
        color: color,
      );
}

/// Official Bilibili danmaku toggle HD vector SVG.
class BiliDanmakuIcon extends StatelessWidget {
  final double size;
  final Color color;
  final bool enabled;

  const BiliDanmakuIcon({
    super.key,
    this.size = 22,
    required this.color,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) => BiliSvg(
        enabled ? 'ui/brandtv_danmu_on_line' : 'ui/brandtv_danmu_off_line',
        size: size,
        color: color,
      );
}
/// Crisp vector speaker / volume SVG icon (fine-line by default for uniform
/// optical weight across Cinema Pro player control bars).
class BiliVolumeIcon extends StatelessWidget {
  final double size;
  final Color color;
  final double volume;
  final bool muted;
  final bool filled;

  const BiliVolumeIcon({
    super.key,
    this.size = 20,
    required this.color,
    this.volume = 1.0,
    this.muted = false,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    final isMute = muted || volume <= 0.001;
    final asset = filled
        ? (isMute ? 'ui/speaker_sound_off_fill' : 'ui/speaker_sound_on_fill')
        : (isMute ? 'ui/speaker_sound_off_line' : 'ui/speaker_sound_on_line');
    return BiliSvg(
      asset,
      size: size,
      color: color,
    );
  }
}

/// Official Bilibili `UP` creator badge (used strictly in comments for the
/// video's own UP author).
class BiliUpBadge extends StatelessWidget {
  final bool filled;

  const BiliUpBadge({
    super.key,
    this.filled = true,
  });

  @override
  Widget build(BuildContext context) => const BiliSvg(
        'brand/up-badge',
        height: 16,
        color: Color(0xFFFB7299),
      );
}

/// Official Bilibili `LV0`–`LV6` user level badge rendered from monochrome
/// `level/lvN.svg` (tight viewBox, zero `<style/>`) with official LV0–LV6 colors.
class BiliLevelBadge extends StatelessWidget {
  final int level;
  final double height;

  const BiliLevelBadge({
    super.key,
    required this.level,
    this.height = 16,
  });

  static const List<Color> _levelColors = <Color>[
    Color(0xFFC0C0C0), // LV0
    Color(0xFFC0C0C0), // LV1
    Color(0xFF8BD29B), // LV2
    Color(0xFF7BCDEF), // LV3
    Color(0xFFFEBB8B), // LV4
    Color(0xFFEE672A), // LV5
    Color(0xFFF04C49), // LV6
  ];

  @override
  Widget build(BuildContext context) {
    final lv = level.clamp(0, 6);
    return BiliSvg(
      'level/lv$lv',
      height: height,
      color: _levelColors[lv],
    );
  }
}
/// Official Bilibili pink vector wordmark for frameless top bar.
class BiliWordmark extends StatelessWidget {
  final Color? color;
  final double height;

  const BiliWordmark({super.key, this.color, this.height = 28});

  @override
  Widget build(BuildContext context) {
    final brand = color ?? const Color(0xFFFB7299);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        OmniAppIcon(size: height),
        const SizedBox(width: 7),
        Flexible(
          child: BiliSvg(
            'brand/bilibili-logo',
            height: height * 0.72,
            color: brand,
          ),
        ),
      ],
    );
  }
}
