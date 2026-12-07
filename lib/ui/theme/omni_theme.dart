import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/state/app_controller.dart';
import 'omni_glass_theme.dart';

/// Desktop-tuned scroll behavior with crisp clamping physics and mouse/trackpad
/// drag support without mobile overscroll stretch/glow.
class OmniDesktopScrollBehavior extends MaterialScrollBehavior {
  const OmniDesktopScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const <PointerDeviceKind>{
        PointerDeviceKind.touch,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      child;
}

/// Centralized Proposal-A (Google MD3 + Apple macOS 26 Liquid Glass) design
/// tokens for Omnibili desktop UI.
abstract final class OmniThemeTokens {
  static const Color brandSeed = Color(0xFFFA7298);
  static const Color brandAccent = Color(0xFFFA7298);
  static const Color brandAccentDeep = Color(0xFFA83159);
  static const Color brandAccentFixed = Color(0xFFFFD9E0);
  static const Color brandAccentSoft = Color(0x1AFA7298);
  static const Color tertiaryCyan = Color(0xFF23ABE0);
  static const Color tertiaryCyanSoft = Color(0xFFC2E8FF);

  // Light Mode: Airy Daylight Porcelain (Proposal A)
  static const Color canvasLight = Color(0xFFF8FAFF);
  static const Color surfacePureWhite = Color(0xFFFFFFFF);
  static const Color softFillLight = Color(0xFFF1F3FF);
  static const Color containerLight = Color(0xFFEAEDFC);
  static const Color containerHighLight = Color(0xFFE5E8F6);
  static const Color containerHighestLight = Color(0xFFDFE2F0);
  static const Color hairlineLight = Color(0xFFE4E8F5);
  static const Color dividerLight = Color(0x14505E7F);
  static const Color textPrimaryLight = Color(0xFF171B25);
  static const Color textSecondaryLight = Color(0xFF5A6274);
  static const Color textTertiaryLight = Color(0xFF8C94A8);

  // Dark Mode: Obsidian Slate Glass (harmonized with Proposal A)
  static const Color canvasDark = Color(0xFF0F1219);
  static const Color surfaceDark = Color(0xFF171B26);
  static const Color softFillDark = Color(0xFF1D2230);
  static const Color elevatedSurfaceDark = Color(0xFF242A3B);
  static const Color containerHighDark = Color(0xFF2B3245);
  static const Color containerHighestDark = Color(0xFF323A50);
  static const Color hairlineDark = Color(0x17FFFFFF);
  static const Color textPrimaryDark = Color(0xFFEDF0FF);
  static const Color textSecondaryDark = Color(0xFF9CA4B8);
  static const Color textTertiaryDark = Color(0xFF6E768A);

  static const Color iosGreen = Color(0xFF34C759);

  static const double cardRadius = 18.0;
  static const double mediaRadius = 12.0;
  static const double panelRadius = 18.0;
  static const double sidebarRadius = 20.0;
  static const double controlRadius = 12.0;
  static const double dialogRadius = 20.0;
  static const double sheetRadius = 22.0;
  static const double floatingRadius = 24.0;
  static const double pillRadius = 999.0;
  static const double gridSpacing = 18.0;
  static const double pagePadding = 24.0;
  static const double railExtendedBreakpoint = 1000.0;

  static const String fontFamily = 'Microsoft YaHei UI';
  static const List<String> fontFallback = <String>[
    'Segoe UI',
    'Microsoft YaHei UI',
    'MiSans',
    'OmniSans',
    'sans-serif',
  ];

  static const List<({String id, String label, Color color})> accentPresets =
      <({String id, String label, Color color})>[
    (id: 'bili_pink', label: '樱花粉', color: Color(0xFFFA7298)),
    (id: 'classic_blue', label: '经典蓝', color: Color(0xFF007AFF)),
    (id: 'sky_blue', label: '天空蓝', color: Color(0xFF00A1D6)),
    (id: 'mint_green', label: '薄荷绿', color: Color(0xFF34C759)),
    (id: 'dream_purple', label: '梦幻紫', color: Color(0xFFAF52DE)),
    (id: 'vital_orange', label: '活力橙', color: Color(0xFFFF5722)),
    (id: 'calm_blue_grey', label: '静谧蓝灰', color: Color(0xFF607D8B)),
    (id: 'coral_red', label: '珊瑚红', color: Color(0xFFFF6B6B)),
    (id: 'indigo', label: '靛蓝', color: Color(0xFF5856D6)),
    (id: 'jade_teal', label: '翡翠青', color: Color(0xFF00BFA5)),
    (id: 'flame_red', label: '炽焰红', color: Color(0xFFF44336)),
    (id: 'crimson_pink', label: '绯樱粉', color: Color(0xFFE91E63)),
    (id: 'nebula_purple', label: '星云紫', color: Color(0xFF9C27B0)),
    (id: 'dusk_purple', label: '暮影紫', color: Color(0xFF673AB7)),
    (id: 'indigo_sky', label: '靛空蓝', color: Color(0xFF3F51B5)),
    (id: 'clear_blue', label: '晴空蓝', color: Color(0xFF2196F3)),
    (id: 'aurora_cyan', label: '极光青', color: Color(0xFF00BCD4)),
    (id: 'seafoam_teal', label: '海沫绿', color: Color(0xFF009688)),
    (id: 'leaf_green', label: '新叶绿', color: Color(0xFF4CAF50)),
    (id: 'sun_yellow', label: '日光黄', color: Color(0xFFFFEB3B)),
    (id: 'amber_gold', label: '琥珀金', color: Color(0xFFFFC107)),
    (id: 'warm_orange', label: '暖阳橙', color: Color(0xFFFF9800)),
    (id: 'cocoa_brown', label: '可可棕', color: Color(0xFF795548)),
    (id: 'mist_blue_grey', label: '雾霭蓝灰', color: Color(0xFF607D8F)),
    (id: 'dawn_pink', label: '晨曦粉', color: Color(0xFFFF9CA8)),
  ];

  static const List<({String id, String label, String fontFamily})>
      fontPresets = <({String id, String label, String fontFamily})>[
    (id: 'msyh_ui', label: '微软雅黑 UI（Windows 原生超清）', fontFamily: 'Microsoft YaHei UI'),
    (id: 'omni_sans', label: '思源黑体', fontFamily: 'OmniSans'),
    (id: 'misans', label: '小米 MiSans', fontFamily: 'MiSans'),
    (id: 'harmony_sans', label: '鸿蒙黑体 HarmonyOS', fontFamily: 'HarmonyOSSans'),
    (id: 'lxgw_xihei', label: '霞鹜新晰黑', fontFamily: 'LxgwNeoXiHei'),
    (id: 'alibaba_puhuiti', label: '阿里巴巴普惠体', fontFamily: 'AlibabaPuHuiTi'),
    (id: 'lxgw_wenkai', label: '霞鹜文楷', fontFamily: 'LxgwWenKai'),
    (id: 'noto_serif', label: '思源宋体', fontFamily: 'NotoSerifSC'),
    (id: 'msyh', label: '微软雅黑', fontFamily: 'Microsoft YaHei'),
    (id: 'dengxian', label: '系统等线', fontFamily: 'DengXian'),
    (id: 'kaiti', label: '华文楷体', fontFamily: 'KaiTi'),
    (id: 'youyuan', label: '幼圆（圆润可爱）', fontFamily: 'YouYuan'),
    (id: 'pingfang', label: '苹方 PingFang SC', fontFamily: 'PingFang SC'),
    (id: 'stxihei', label: '华文细黑', fontFamily: 'STXihei'),
    (id: 'stzhongsong', label: '华文中宋', fontFamily: 'STZhongsong'),
    (id: 'stfangsong', label: '华文仿宋', fontFamily: 'STFangsong'),
    (id: 'stxingkai', label: '华文行楷', fontFamily: 'STXingkai'),
    (id: 'fzshuti', label: '方正舒体', fontFamily: 'FZShuTi'),
    (id: 'simhei', label: '黑体 SimHei', fontFamily: 'SimHei'),
    (id: 'simsun', label: '宋体 SimSun', fontFamily: 'SimSun'),
    (id: 'segoe_var', label: 'Segoe UI Variable', fontFamily: 'Segoe UI Variable'),
    (id: 'cascadia', label: 'Cascadia Code（等宽极客）', fontFamily: 'Cascadia Code'),
  ];

  static String resolveFontFamily(String id) {
    if (id.startsWith('custom:')) {
      final custom = id.substring('custom:'.length).trim();
      if (custom.isNotEmpty) return custom;
    }
    for (final preset in fontPresets) {
      if (preset.id == id) return preset.fontFamily;
    }
    return fontFamily;
  }

  static String resolveFontLabel(String id) {
    if (id.startsWith('custom:')) {
      final custom = id.substring('custom:'.length).trim();
      if (custom.isNotEmpty) return '本机字体: $custom';
    }
    for (final preset in fontPresets) {
      if (preset.id == id) return preset.label;
    }
    return fontPresets.first.label;
  }

  /// BiliPai Liquid Glass enabled by default (toggleable in Settings).
  static const bool useTranslucentSurface = true;

  /// Apple-style continuous superellipse (`squircle`) rounded border.
  static ShapeBorder squircle(
    double radius, {
    BorderSide side = BorderSide.none,
  }) {
    return ContinuousRectangleBorder(
      borderRadius: BorderRadius.circular(radius * 1.15),
      side: side,
    );
  }

  static List<BoxShadow> cardShadow(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const <BoxShadow>[
        BoxShadow(
          blurRadius: 14,
          offset: Offset(0, 4),
          color: Color(0x24000000),
        ),
      ];
    }
    return const <BoxShadow>[
      BoxShadow(
        blurRadius: 16,
        offset: Offset(0, 4),
        color: Color(0x0C505E7F),
      ),
    ];
  }

  static List<BoxShadow> cardHoverShadow(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const <BoxShadow>[
        BoxShadow(
          blurRadius: 24,
          offset: Offset(0, 10),
          color: Color(0x42000000),
        ),
      ];
    }
    return const <BoxShadow>[
      BoxShadow(
        blurRadius: 30,
        offset: Offset(0, 12),
        color: Color(0x1E505E7F),
      ),
    ];
  }

  static List<BoxShadow> sidebarShadow(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const <BoxShadow>[
        BoxShadow(
          blurRadius: 26,
          offset: Offset(0, 8),
          color: Color(0x3D000000),
        ),
      ];
    }
    return const <BoxShadow>[
      BoxShadow(
        blurRadius: 28,
        offset: Offset(0, 8),
        color: Color(0x12505E7F),
      ),
    ];
  }

  /// Soft colored glow shadow for Proposal-A active sakura/accent pill chips.
  static List<BoxShadow> accentGlowShadow(Color accent) {
    return <BoxShadow>[
      BoxShadow(
        blurRadius: 14,
        offset: const Offset(0, 4),
        color: accent.withValues(alpha: 0.30),
      ),
    ];
  }

  /// Luminous MD3 gradient for active primary pills & CTAs.
  static LinearGradient accentGradient(Color accent) {
    final hsl = HSLColor.fromColor(accent);
    final lighter = hsl
        .withLightness((hsl.lightness + 0.05).clamp(0.0, 0.92))
        .toColor();
    final deeper = hsl
        .withLightness((hsl.lightness - 0.06).clamp(0.12, 1.0))
        .toColor();
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[lighter, accent, deeper],
    );
  }

  static Color hairlineColor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? hairlineDark
        : hairlineLight;
  }

  static Color softFillColor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? softFillDark
        : softFillLight;
  }

  /// Responsive grid column count for desktop window widths.
  static int gridColumnsForWidth(double width) {
    if (width < 640) return 2;
    if (width < 980) return 3;
    if (width < 1360) return 4;
    return 5;
  }
}

/// Apple Music Pure-White (Scheme B) light and dark theme builders.
abstract final class OmniTheme {
  static TextTheme _buildTextTheme(
    Color primary,
    Color secondary,
    String fontFamily,
  ) {
    return TextTheme(
      headlineMedium: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: OmniThemeTokens.fontFallback,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        height: 1.25,
        color: primary,
      ),
      headlineSmall: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: OmniThemeTokens.fontFallback,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.15,
        height: 1.28,
        color: primary,
      ),
      titleLarge: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: OmniThemeTokens.fontFallback,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 1.33,
        color: primary,
      ),
      titleMedium: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: OmniThemeTokens.fontFallback,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: primary,
      ),
      titleSmall: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: OmniThemeTokens.fontFallback,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.38,
        color: primary,
      ),
      bodyLarge: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: OmniThemeTokens.fontFallback,
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.50,
        color: primary,
      ),
      bodyMedium: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: OmniThemeTokens.fontFallback,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.48,
        color: primary,
      ),
      bodySmall: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: OmniThemeTokens.fontFallback,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.40,
        color: secondary,
      ),
      labelLarge: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: OmniThemeTokens.fontFallback,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      labelMedium: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: OmniThemeTokens.fontFallback,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: secondary,
      ),
      labelSmall: TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: OmniThemeTokens.fontFallback,
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: secondary,
      ),
    );
  }

  static ThemeData light({
    Color accentColor = OmniThemeTokens.brandAccent,
    String fontFamily = OmniThemeTokens.fontFamily,
    bool liquidGlassEnabled = true,
    OmniGlassStrength glassStrength = OmniGlassStrength.standard,
    double glassOpacity = 0.76,
    double glassRefraction = 0.55,
  }) {
    final scheme = ColorScheme.light(
      primary: accentColor,
      onPrimary: Colors.white,
      primaryContainer: accentColor.withValues(alpha: 0.14),
      onPrimaryContainer: accentColor,
      secondary: const Color(0xFF505E7F),
      onSecondary: Colors.white,
      secondaryContainer: OmniThemeTokens.containerLight,
      onSecondaryContainer: OmniThemeTokens.textPrimaryLight,
      tertiary: OmniThemeTokens.tertiaryCyan,
      onTertiary: Colors.white,
      tertiaryContainer: OmniThemeTokens.tertiaryCyanSoft,
      onTertiaryContainer: const Color(0xFF003B51),
      surface: OmniThemeTokens.surfacePureWhite,
      onSurface: OmniThemeTokens.textPrimaryLight,
      onSurfaceVariant: OmniThemeTokens.textSecondaryLight,
      surfaceContainerLowest: OmniThemeTokens.surfacePureWhite,
      surfaceContainerLow: OmniThemeTokens.softFillLight,
      surfaceContainer: OmniThemeTokens.containerLight,
      surfaceContainerHigh: OmniThemeTokens.containerHighLight,
      surfaceContainerHighest: OmniThemeTokens.containerHighestLight,
      outline: const Color(0x30505E7F),
      outlineVariant: OmniThemeTokens.hairlineLight,
      error: const Color(0xFFBA1A1A),
      onError: Colors.white,
    );

    return _buildTheme(
      scheme: scheme,
      accentColor: accentColor,
      fontFamily: fontFamily,
      scaffoldBg: OmniThemeTokens.canvasLight,
      primaryText: OmniThemeTokens.textPrimaryLight,
      secondaryText: OmniThemeTokens.textSecondaryLight,
      softFill: OmniThemeTokens.softFillLight,
      hairline: OmniThemeTokens.hairlineLight,
      liquidGlassEnabled: liquidGlassEnabled,
      glassStrength: glassStrength,
      glassOpacity: glassOpacity,
      glassRefraction: glassRefraction,
    );
  }

  static ThemeData dark({
    Color accentColor = OmniThemeTokens.brandAccent,
    String fontFamily = OmniThemeTokens.fontFamily,
    bool liquidGlassEnabled = true,
    OmniGlassStrength glassStrength = OmniGlassStrength.standard,
    double glassOpacity = 0.76,
    double glassRefraction = 0.55,
  }) {
    final scheme = ColorScheme.dark(
      primary: accentColor,
      onPrimary: Colors.white,
      primaryContainer: accentColor.withValues(alpha: 0.22),
      onPrimaryContainer: Colors.white,
      secondary: const Color(0xFFB8C6EC),
      onSecondary: const Color(0xFF171B25),
      secondaryContainer: OmniThemeTokens.elevatedSurfaceDark,
      onSecondaryContainer: OmniThemeTokens.textPrimaryDark,
      tertiary: const Color(0xFF4CC3F7),
      onTertiary: const Color(0xFF001E2C),
      tertiaryContainer: const Color(0xFF004D68),
      onTertiaryContainer: const Color(0xFFC2E8FF),
      surface: OmniThemeTokens.surfaceDark,
      onSurface: OmniThemeTokens.textPrimaryDark,
      onSurfaceVariant: OmniThemeTokens.textSecondaryDark,
      surfaceContainerLowest: OmniThemeTokens.canvasDark,
      surfaceContainerLow: OmniThemeTokens.softFillDark,
      surfaceContainer: OmniThemeTokens.elevatedSurfaceDark,
      surfaceContainerHigh: OmniThemeTokens.containerHighDark,
      surfaceContainerHighest: OmniThemeTokens.containerHighestDark,
      outline: const Color(0x2EFFFFFF),
      outlineVariant: OmniThemeTokens.hairlineDark,
      error: const Color(0xFFFF6B6B),
      onError: Colors.white,
    );

    return _buildTheme(
      scheme: scheme,
      accentColor: accentColor,
      fontFamily: fontFamily,
      scaffoldBg: OmniThemeTokens.canvasDark,
      primaryText: OmniThemeTokens.textPrimaryDark,
      secondaryText: OmniThemeTokens.textSecondaryDark,
      softFill: OmniThemeTokens.softFillDark,
      hairline: OmniThemeTokens.hairlineDark,
      liquidGlassEnabled: liquidGlassEnabled,
      glassStrength: glassStrength,
      glassOpacity: glassOpacity,
      glassRefraction: glassRefraction,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme scheme,
    required Color accentColor,
    required String fontFamily,
    required Color scaffoldBg,
    required Color primaryText,
    required Color secondaryText,
    required Color softFill,
    required Color hairline,
    required bool liquidGlassEnabled,
    required OmniGlassStrength glassStrength,
    required double glassOpacity,
    required double glassRefraction,
  }) {
    final textTheme = _buildTextTheme(primaryText, secondaryText, fontFamily);
    final accentSoft = accentColor.withValues(alpha: 0.12);

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      fontFamily: fontFamily,
      fontFamilyFallback: OmniThemeTokens.fontFallback,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[
        OmniGlassThemeExtension(
          enabled: liquidGlassEnabled,
          strength: glassStrength,
          opacity: glassOpacity,
          refraction: glassRefraction,
        ),
      ],
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: primaryText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleMedium,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        margin: EdgeInsets.zero,
        shape: OmniThemeTokens.squircle(
          OmniThemeTokens.cardRadius,
          side: BorderSide(color: hairline, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: hairline, width: 1),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: hairline, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: hairline,
        thickness: 1.0,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: softFill,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 11,
        ),
        hintStyle: TextStyle(color: secondaryText, fontSize: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OmniThemeTokens.controlRadius),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OmniThemeTokens.controlRadius),
          borderSide: BorderSide(color: hairline, width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OmniThemeTokens.controlRadius),
          borderSide: BorderSide(
            color: accentColor,
            width: 1.5,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          side: BorderSide(color: hairline),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const StadiumBorder(),
          foregroundColor: accentColor,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return accentColor;
          }
          return scheme.brightness == Brightness.dark
              ? const Color(0xFF39393D)
              : const Color(0xFFE5E5EA);
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accentColor,
        thumbColor: accentColor,
        inactiveTrackColor: accentSoft,
        overlayColor: accentColor.withValues(alpha: 0.14),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          side: WidgetStateProperty.all(BorderSide(color: hairline)),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return accentSoft;
            }
            return scheme.surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return accentColor;
            }
            return primaryText;
          }),
          textStyle: WidgetStateProperty.all(textTheme.labelMedium),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: hairline),
        backgroundColor: scheme.surface,
        selectedColor: accentSoft,
        checkmarkColor: accentColor,
        labelStyle: textTheme.labelMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        width: 340,
        elevation: 6,
        backgroundColor: scheme.brightness == Brightness.dark
            ? OmniThemeTokens.elevatedSurfaceDark
            : OmniThemeTokens.textPrimaryLight,
        contentTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          fontFamily: fontFamily,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.12),
            width: 0.85,
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 350),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xEB171B25),
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontFamily: fontFamily,
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: const Radius.circular(999),
        thickness: WidgetStateProperty.all(6),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          final alpha = states.contains(WidgetState.hovered) ? 0.36 : 0.18;
          return (scheme.brightness == Brightness.dark
                  ? Colors.white
                  : const Color(0xFF505E7F))
              .withValues(alpha: alpha);
        }),
      ),
    );
  }
}
