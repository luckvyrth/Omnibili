import 'dart:async';

import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../core/desktop/system_font_scanner.dart';
import '../../core/desktop/update_checker.dart';
import '../../core/models/player_shortcuts.dart';
import '../../core/models/video_detail.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/network/network_config.dart';
import '../../core/network/proxy_router.dart';
import '../../core/plugin_api/omni_module.dart';
import '../../core/state/app_controller.dart';
import '../../module_registry.dart';
import '../theme/omni_theme.dart';
import '../widgets/account/omni_account_switcher_dialog.dart';
import '../widgets/bili_icons.dart';
import '../widgets/glass/omni_glass.dart';
import '../widgets/omni_segmented_bar.dart';
import '../widgets/omni_update_dialog.dart';
import '../widgets/player/omni_pbp_progress_bar.dart';
import '../widgets/settings/omni_card_display_settings_card.dart';
import '../widgets/settings/omni_danmaku_settings_card.dart';
import '../widgets/settings/omni_settings_components.dart';
import '../widgets/settings/omni_shortcuts_settings_card.dart';
import '../widgets/settings/omni_webdav_logs_section.dart';

/// Application settings page featuring Apple grouped inset cards, hover
/// info tooltips, theme/font customizer, sidebar ordering, and dynamic modules.
class SettingsPage extends StatefulWidget {
  final AppController appController;
  final ModuleRegistry registry;
  final VoidCallback onLoginRequested;
  final VoidCallback? onOpenPluginCenter;

  const SettingsPage({
    super.key,
    required this.appController,
    required this.registry,
    required this.onLoginRequested,
    this.onOpenPluginCenter,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const Map<String, String> _sectionLabels = <String, String>{
    'recommend': '推荐',
    'dynamics': '关注',
    'listen': '听视频',
    'swipe': '刷视频',
    'plugins': '插件',
    'mine': '我的',
  };

  final ScrollController _scrollController = ScrollController();
  late final TextEditingController _proxyController;
  late final TextEditingController _mirrorHostController;
  String? _proxyError;
  final ValueNotifier<int> _activeAnchorIndex = ValueNotifier<int>(0);
  bool _isAnchorScrolling = false;
  bool _checkingUpdate = false;

  final List<({String label, GlobalKey key})> _anchors =
      <({String label, GlobalKey key})>[
    (label: '账号与常规', key: GlobalKey()),
    (label: '外观与界面', key: GlobalKey()),
    (label: '播放与交互', key: GlobalKey()),
    (label: '性能与解码', key: GlobalKey()),
    (label: '网络与 CDN', key: GlobalKey()),
    (label: '扩展模块', key: GlobalKey()),
    (label: '备份与同步', key: GlobalKey()),
    (label: '关于与更新', key: GlobalKey()),
  ];

  Future<void> _scrollToAnchor(int index) async {
    _activeAnchorIndex.value = index;
    final ctx = _anchors[index].key.currentContext;
    if (ctx != null) {
      _isAnchorScrolling = true;
      try {
        await Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: 0.04,
        );
      } finally {
        _isAnchorScrolling = false;
      }
    }
  }

  void _onSettingsScroll() {
    if (_isAnchorScrolling || !mounted || !_scrollController.hasClients) return;
    final listBox =
        _scrollController.position.context.storageContext.findRenderObject()
            as RenderBox?;
    if (listBox == null || !listBox.attached) return;
    final topOriginY = listBox.localToGlobal(Offset.zero).dy;
    var bestIdx = 0;
    for (var i = 0; i < _anchors.length; i++) {
      final ctx = _anchors[i].key.currentContext;
      final ro = ctx?.findRenderObject();
      if (ro is RenderBox && ro.attached) {
        final dy = ro.localToGlobal(Offset.zero).dy - topOriginY;
        if (dy <= 140) {
          bestIdx = i;
        }
      }
    }
    if (bestIdx != _activeAnchorIndex.value) {
      _activeAnchorIndex.value = bestIdx;
    }
  }

  @override
  void initState() {
    super.initState();
    final net = widget.appController.networkConfig;
    _proxyController = TextEditingController(text: net.customProxyUrl);
    _mirrorHostController =
        TextEditingController(text: net.customCdnMirrorHost);
    _scrollController.addListener(_onSettingsScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onSettingsScroll)
      ..dispose();
    _proxyController.dispose();
    _mirrorHostController.dispose();
    _activeAnchorIndex.dispose();
    super.dispose();
  }

  Future<void> _saveCustomProxy() async {
    final raw = _proxyController.text.trim();
    if (!isValidProxyUrl(raw)) {
      setState(() {
        _proxyError = '代理地址格式无效，示例: http://127.0.0.1:7890 或 socks5://127.0.0.1:1080';
      });
      return;
    }
    setState(() {
      _proxyError = null;
    });
    final current = widget.appController.networkConfig;
    await widget.appController.updateNetworkConfig(
      current.copyWith(customProxyUrl: raw),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('自定义代理地址已保存')),
    );
  }

  Future<void> _saveMirrorHost() async {
    final raw = _mirrorHostController.text.trim();
    final current = widget.appController.networkConfig;
    await widget.appController.updateNetworkConfig(
      current.copyWith(customCdnMirrorHost: raw),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('CDN 镜像域名已保存')),
    );
  }

  String _shortcutsSummary(OmniPlayerShortcuts shortcuts) {
    final presetLabel =
        OmniShortcutPreset.fromId(shortcuts.presetId)?.label ?? '自定义';
    final customCount = shortcuts.overrides.length;
    if (customCount == 0) {
      return '$presetLabel · 默认键位';
    }
    return '$presetLabel · 已自定义 $customCount 项';
  }

  @override
  Widget build(BuildContext context) {
    final imageCache = PaintingBinding.instance.imageCache;
    final maxMb = (imageCache.maximumSizeBytes / (1024 * 1024)).round();

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.appController,
        widget.registry,
      ]),
      builder: (context, _) {
        final app = widget.appController;
        final net = app.networkConfig;
        final user = app.currentUser;
        final modules = widget.registry.allModules;
        final sidebarOrder = app.sidebarOrder;
        final hiddenIds = app.hiddenSidebarIds;

        return LayoutBuilder(
          builder: (context, constraints) {
            final showAnchorNav = constraints.maxWidth >= 920;
            final mainList = ListView(
              controller: _scrollController,
              scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                Text(
                  '偏好设置',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 18),
                OmniSettingsSectionCard(
                  key: _anchors[0].key,
                  title: '账号与登录',
                  iconSvg: 'ui/person_me_line',
                  children: [
                    if (user.isLogin)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: 0.35),
                                  width: 1.5,
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 24,
                                backgroundImage: user.faceUrl.isNotEmpty
                                    ? NetworkImage(user.faceUrl)
                                    : null,
                                child: user.faceUrl.isEmpty
                                    ? BiliSvg(
                                        'ui/person_me_line',
                                        size: 24,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      )
                                    : null,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        user.uname,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      BiliLevelBadge(
                                        level: user.level,
                                        height: 16,
                                      ),
                                      if (user.vipLabel.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFB7299)
                                                .withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const BiliSvg(
                                                'brand/badge-big-vip',
                                                size: 15,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                user.vipLabel,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFFFB7299),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 14,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          BiliSvg(
                                            'ui/person_user_info_line',
                                            size: 14,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'UID ${user.mid}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                        ],
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          BiliCoinIcon(
                                            size: 14,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                            filled: true,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${user.coins.toStringAsFixed(1)} 硬币',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            TextButton.icon(
                              key: const Key('settings_switch_account_btn'),
                              onPressed: () => OmniAccountSwitcherDialog.show(
                                context,
                                apiService: app.apiService,
                                activeMid: user.mid,
                                onAccountChanged: app.refreshUser,
                                onAddQrLogin: widget.onLoginRequested,
                              ),
                              icon: const BiliSvg('ui/person_user_line', size: 15),
                              label: const Text('切换账号'),
                            ),
                            const SizedBox(width: 6),
                            OutlinedButton.icon(
                              onPressed: app.logout,
                              icon: BiliSvg(
                                'ui/arrow_exit_line',
                                size: 15,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              label: const Text('退出登录'),
                            ),
                          ],
                        ),
                      )
                    else
                      ListTile(
                        leading: BiliSvg(
                          'ui/qrcode_line',
                          size: 22,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        title: const _HoverInfoTitle(
                          title: '未登录哔哩哔哩账号',
                          tooltip: '扫码登录后可同步关注动态、稍后再看、历史记录、收藏夹与三连互动',
                        ),
                        trailing: FilledButton.tonalIcon(
                          onPressed: widget.onLoginRequested,
                          icon: BiliSvg(
                            'ui/scan_line',
                            size: 16,
                            color: Theme.of(context)
                                .colorScheme
                                .onSecondaryContainer,
                          ),
                          label: const Text('扫码登录'),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                OmniSettingsSectionCard(
                  title: '常规与多窗',
                  iconSvg: 'ui/compass_browser_line',
                  children: [
                    SwitchListTile(
                      title: Text(
                        '首页纯净模式',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '隐藏推荐入口，启动直达关注动态',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      value: app.pureMode,
                      onChanged: app.setPureMode,
                    ),
                    SwitchListTile(
                      title: Text(
                        '关闭窗口时直接彻底退出进程',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '开启后点击关闭立即释放内存；关闭则最小化至系统托盘',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      value: app.exitOnWindowClose,
                      onChanged: app.setExitOnWindowClose,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '独立播放窗口数量',
                                  style: OmniSettingsTypography.titleStyle(context),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '0 为单窗口模式；1~5 开启独立播放窗',
                                  style: OmniSettingsTypography.subtitleStyle(context),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          OmniSegmentedBar<int>(
                            key: const Key('setting_player_window_limit'),
                            compact: true,
                            items: const <OmniSegmentedItem<int>>[
                              OmniSegmentedItem<int>(value: 0, label: '关闭'),
                              OmniSegmentedItem<int>(value: 1, label: '1'),
                              OmniSegmentedItem<int>(value: 2, label: '2'),
                              OmniSegmentedItem<int>(value: 3, label: '3'),
                              OmniSegmentedItem<int>(value: 4, label: '4'),
                              OmniSegmentedItem<int>(value: 5, label: '5'),
                            ],
                            selectedValue: app.playerWindowLimit,
                            onChanged: app.setPlayerWindowLimit,
                          ),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      key: const Key('setting_pause_other_windows'),
                      title: Text(
                        '打开新视频窗口时暂停其他窗口',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '开启后新开或复用独立播放窗时自动暂停其余窗口',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      value: app.pauseOtherWindowsOnOpen,
                      onChanged: app.setPauseOtherWindowsOnOpen,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                OmniSettingsSectionCard(
                  key: _anchors[1].key,
                  title: '外观与液态玻璃',
                  iconSvg: 'ui/palette_theme_line',
                  trailing: TextButton(
                    key: const Key('setting_liquid_glass_reset'),
                    onPressed: app.resetGlassAppearance,
                    child: const Text('恢复默认'),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const OmniSettingsIconBadge(
                                svgName: 'ui/palette_theme_line',
                                size: 30,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '主题模式',
                                  style: OmniSettingsTypography.titleStyle(context),
                                ),
                              ),
                              OmniGlassCapsuleBar<ThemeMode>(
                                compact: true,
                                enableBlur: false,
                                items: const <OmniGlassCapsuleItem<ThemeMode>>[
                                  OmniGlassCapsuleItem<ThemeMode>(
                                    value: ThemeMode.system,
                                    label: '跟随系统',
                                  ),
                                  OmniGlassCapsuleItem<ThemeMode>(
                                    value: ThemeMode.light,
                                    label: '浅色',
                                  ),
                                  OmniGlassCapsuleItem<ThemeMode>(
                                    value: ThemeMode.dark,
                                    label: '深色',
                                  ),
                                ],
                                selectedValue: app.themeMode,
                                onChanged: app.setThemeMode,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SwitchListTile(
                            key: const Key('setting_liquid_glass_enabled'),
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              '液态玻璃效果',
                              style: OmniSettingsTypography.titleStyle(context),
                            ),
                            subtitle: Text(
                              '在侧边栏、顶栏胶囊、播放器浮层与弹窗启用毛玻璃；关闭后切为零模糊高帧模式',
                              style: OmniSettingsTypography.subtitleStyle(context),
                            ),
                            value: app.liquidGlassEnabled,
                            onChanged: app.setLiquidGlassEnabled,
                          ),
                          if (app.liquidGlassEnabled) ...[
                            const SizedBox(height: 8),
                            OmniLiquidGlassPreviewCard(appController: app),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '玻璃模糊强度',
                                    style: OmniSettingsTypography.titleStyle(context),
                                  ),
                                ),
                                OmniGlassCapsuleBar<OmniGlassStrength>(
                                  key: const Key('setting_liquid_glass_strength'),
                                  compact: true,
                                  items: const <OmniGlassCapsuleItem<
                                      OmniGlassStrength>>[
                                    OmniGlassCapsuleItem<OmniGlassStrength>(
                                      value: OmniGlassStrength.subtle,
                                      label: '柔和',
                                    ),
                                    OmniGlassCapsuleItem<OmniGlassStrength>(
                                      value: OmniGlassStrength.standard,
                                      label: '标准',
                                    ),
                                    OmniGlassCapsuleItem<OmniGlassStrength>(
                                      value: OmniGlassStrength.strong,
                                      label: '浓郁',
                                    ),
                                  ],
                                  selectedValue: app.glassStrength,
                                  onChanged: app.setGlassStrength,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '玻璃透明度',
                                    style: OmniSettingsTypography.titleStyle(context),
                                  ),
                                ),
                                Text(
                                  '${(app.glassOpacity * 100).round()}%',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                ),
                              ],
                            ),
                            Slider(
                              key: const Key('setting_liquid_glass_opacity'),
                              value: app.glassOpacity,
                              min: 0.20,
                              max: 0.95,
                              divisions: 15,
                              label: '${(app.glassOpacity * 100).round()}%',
                              onChanged: app.setGlassOpacity,
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '玻璃折射率',
                                    style: OmniSettingsTypography.titleStyle(context),
                                  ),
                                ),
                                Text(
                                  'IOR ${(1.0 + app.glassRefraction * 0.8).toStringAsFixed(2)}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                ),
                              ],
                            ),
                            Slider(
                              key: const Key('setting_liquid_glass_refraction'),
                              value: app.glassRefraction,
                              min: 0.0,
                              max: 1.0,
                              divisions: 20,
                              label:
                                  'IOR ${(1.0 + app.glassRefraction * 0.8).toStringAsFixed(2)}',
                              onChanged: app.setGlassRefraction,
                            ),
                          ],
                          const SizedBox(height: 10),
                          Text(
                            '主题强调色',
                            style: OmniSettingsTypography.titleStyle(context),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              for (final preset in OmniThemeTokens.accentPresets)
                                Tooltip(
                                  message: preset.label,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: () => app.setAccentColorValue(
                                      preset.color.toARGB32(),
                                    ),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 160,
                                      ),
                                      width: 26,
                                      height: 26,
                                      decoration: BoxDecoration(
                                        color: preset.color,
                                        shape: BoxShape.circle,
                                        boxShadow: app.accentColorValue ==
                                                preset.color.toARGB32()
                                            ? [
                                                BoxShadow(
                                                  color: preset.color
                                                      .withValues(alpha: 0.45),
                                                  blurRadius: 6,
                                                ),
                                              ]
                                            : null,
                                        border: Border.all(
                                          color: app.accentColorValue ==
                                                  preset.color.toARGB32()
                                              ? Theme.of(context)
                                                  .colorScheme
                                                  .onSurface
                                              : Colors.black
                                                  .withValues(alpha: 0.08),
                                          width: app.accentColorValue ==
                                                  preset.color.toARGB32()
                                              ? 2
                                              : 1,
                                        ),
                                      ),
                                      child: app.accentColorValue ==
                                              preset.color.toARGB32()
                                          ? const Center(
                                              child: BiliSvg(
                                                'ui/checkmark_line',
                                                size: 15,
                                                color: Colors.white,
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                ),
                              Tooltip(
                                message: '自定义调色盘',
                                child: InkWell(
                                  key: const Key('custom_color_picker_btn'),
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () => _openColorPickerDialog(
                                    context,
                                    app,
                                  ),
                                  child: Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: const SweepGradient(
                                        colors: <Color>[
                                          Color(0xFFFB7299),
                                          Color(0xFFFF9500),
                                          Color(0xFF34C759),
                                          Color(0xFF007AFF),
                                          Color(0xFFAF52DE),
                                          Color(0xFFFB7299),
                                        ],
                                      ),
                                      border: Border.all(
                                        color: OmniThemeTokens.hairlineColor(
                                          context,
                                        ),
                                      ),
                                    ),
                                    child: Center(
                                      child: Container(
                                        width: 18,
                                        height: 18,
                                        decoration: BoxDecoration(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .surface,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Center(
                                          child: BiliSvg(
                                            'ui/palette_theme_line',
                                            size: 12,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            '界面字体',
                            style: OmniSettingsTypography.titleStyle(context),
                          ),
                          const SizedBox(height: 10),
                          _buildFontSelectorBox(context, app),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '界面字号缩放',
                                  style: OmniSettingsTypography.titleStyle(context),
                                ),
                              ),
                              Text(
                                '${(app.fontScale * 100).round()}%',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                    ),
                              ),
                              if ((app.fontScale - 1.0).abs() > 0.01) ...[
                                const SizedBox(width: 6),
                                TextButton(
                                  onPressed: () => app.setFontScale(1.0),
                                  child: const Text('重置'),
                                ),
                              ],
                            ],
                          ),
                          Slider(
                            key: const Key('font_scale_slider'),
                            value: app.fontScale,
                            min: 0.85,
                            max: 1.35,
                            divisions: 10,
                            label: '${(app.fontScale * 100).round()}%',
                            onChanged: app.setFontScale,
                          ),
                        ],
                      ),
                    ),
                    OmniCardDisplaySettingsCard(app: app),
                  ],
                ),
                const SizedBox(height: 20),
                OmniSettingsSectionCard(
                  key: _anchors[2].key,
                  title: '播放与底部栏',
                  iconSvg: 'ui/play_fill',
                  children: [
                    SwitchListTile(
                      key: const Key('setting_show_end_recs'),
                      title: Text(
                        '视频播完显示推荐视频',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      value: app.showEndRecommendations,
                      onChanged: app.setShowEndRecommendations,
                    ),
                    SwitchListTile(
                      key: const Key('setting_auto_play_next'),
                      title: Text(
                        '视频播完自动连播',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      value: app.autoPlayNext,
                      onChanged: app.setAutoPlayNext,
                    ),
                    SwitchListTile(
                      key: const Key('setting_enable_resume_playback'),
                      title: Text(
                        '断点续播',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '自动记忆视频上次播放位置',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      value: app.enableResumePlayback,
                      onChanged: app.setEnableResumePlayback,
                    ),
                    SwitchListTile(
                      key: const Key('setting_auto_skip_pgc_oped'),
                      title: Text(
                        '番剧播放自动跳过片头 / 片尾',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      value: app.autoSkipPgcOpEd,
                      onChanged: app.setAutoSkipPgcOpEd,
                    ),
                    SwitchListTile(
                      key: const Key('setting_show_high_energy_bar'),
                      title: Text(
                        '进度条高能曲线',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      value: app.showHighEnergyBar,
                      onChanged: app.setShowHighEnergyBar,
                    ),
                    SwitchListTile(
                      key: const Key('setting_progress_sponsor_segments'),
                      title: Text(
                        '进度条显示广告 / 片头跳过段',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '在全套进度条样式中叠加空降助手识别出的片头与广告片段',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      value: app.progressBarShowSponsorSegments,
                      onChanged: app.setProgressBarShowSponsorSegments,
                    ),
                    SwitchListTile(
                      key: const Key('setting_progress_auto_hide_thumb'),
                      title: Text(
                        '进度条滑块平时自动隐藏',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '仅在鼠标悬停或拖动进度条时显示滑块，平时观影更清爽',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      value: app.progressBarAutoHideThumb,
                      onChanged: app.setProgressBarAutoHideThumb,
                    ),
                    SwitchListTile(
                      key: const Key('setting_progress_bottom_hairline'),
                      title: Text(
                        '播控栏隐藏时保留底边细线',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '全屏或鼠标移出后，窗口最底部仍保留 3px 极细进度与广告标记',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      value: app.progressBarBottomHairline,
                      onChanged: app.setProgressBarBottomHairline,
                    ),
                    _ProgressBarSettingsCard(app: app),
                    OmniDanmakuSettingsCard(app: app),
                    ListTile(
                      key: const Key('settings_open_shortcuts_subpage_btn'),
                      leading: const OmniSettingsIconBadge(
                        svgName: 'ui/keyboard_line',
                        size: 32,
                      ),
                      title: Text(
                        '播放器快捷键',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        _shortcutsSummary(app.playerShortcuts),
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '编辑',
                            style: OmniSettingsTypography.subtitleStyle(context),
                          ),
                          const SizedBox(width: 4),
                          BiliSvg(
                            'ui/arrow_right_narrow_line',
                            size: 15,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ],
                      ),
                      onTap: () {
                        unawaited(
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  OmniShortcutsSettingsPage(app: app),
                            ),
                          ),
                        );
                      },
                    ),
                    SwitchListTile(
                      key: const Key('setting_remember_speed'),
                      title: Text(
                        '记忆播放倍速与音量',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      value: app.rememberPlaybackSpeed,
                      onChanged: app.setRememberPlaybackSpeed,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '视频过渡动画',
                                  style:
                                      OmniSettingsTypography.titleStyle(context),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '打开视频与刷视频切换时的动效风格',
                                  style: OmniSettingsTypography.subtitleStyle(
                                    context,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          OmniGlassCapsuleBar<OmniVideoTransitionStyle>(
                            key: const Key('setting_video_transition_style'),
                            compact: true,
                            enableBlur: false,
                            items: const <OmniGlassCapsuleItem<
                                OmniVideoTransitionStyle>>[
                              OmniGlassCapsuleItem<OmniVideoTransitionStyle>(
                                value: OmniVideoTransitionStyle.smooth,
                                label: '流畅缩放',
                              ),
                              OmniGlassCapsuleItem<OmniVideoTransitionStyle>(
                                value: OmniVideoTransitionStyle.slide,
                                label: '滑动切页',
                              ),
                              OmniGlassCapsuleItem<OmniVideoTransitionStyle>(
                                value: OmniVideoTransitionStyle.fade,
                                label: '轻柔淡入',
                              ),
                              OmniGlassCapsuleItem<OmniVideoTransitionStyle>(
                                value: OmniVideoTransitionStyle.none,
                                label: '关闭',
                              ),
                            ],
                            selectedValue: app.videoTransitionStyle,
                            onChanged: app.setVideoTransitionStyle,
                          ),
                        ],
                      ),
                    ),
                    if (app.videoTransitionStyle !=
                        OmniVideoTransitionStyle.none)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '过渡动画时长',
                                    style: OmniSettingsTypography.titleStyle(
                                      context,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${app.videoTransitionDurationMs} ms',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                ),
                              ],
                            ),
                            Slider(
                              key: const Key(
                                'setting_video_transition_duration',
                              ),
                              value: app.videoTransitionDurationMs.toDouble(),
                              min: 120,
                              max: 480,
                              divisions: 18,
                              label: '${app.videoTransitionDurationMs} ms',
                              onChanged: (v) =>
                                  app.setVideoTransitionDurationMs(v.round()),
                            ),
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '默认清晰度',
                              style: OmniSettingsTypography.titleStyle(context),
                            ),
                          ),
                          DropdownButton<int>(
                            key: const Key('setting_default_quality'),
                            value: app.defaultQualityQn,
                            underline: const SizedBox.shrink(),
                            borderRadius: BorderRadius.circular(14),
                            items: const <DropdownMenuItem<int>>[
                              DropdownMenuItem(value: 120, child: Text('4K 超清')),
                              DropdownMenuItem(value: 116, child: Text('1080P60')),
                              DropdownMenuItem(value: 112, child: Text('1080P+')),
                              DropdownMenuItem(value: 80, child: Text('1080P 高清')),
                              DropdownMenuItem(value: 64, child: Text('720P 高清')),
                              DropdownMenuItem(value: 32, child: Text('480P 清晰')),
                            ],
                            onChanged: (qn) {
                              if (qn != null) {
                                app.setDefaultQualityQn(qn);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '默认听视频音质',
                              style: OmniSettingsTypography.titleStyle(context),
                            ),
                          ),
                          DropdownButton<OmniAudioQuality>(
                            key: const Key('setting_default_audio_quality'),
                            value: app.preferredAudioQuality,
                            underline: const SizedBox.shrink(),
                            borderRadius: BorderRadius.circular(14),
                            items: [
                              for (final q in OmniAudioQuality.values)
                                DropdownMenuItem(
                                  value: q,
                                  child: Text(q.label),
                                ),
                            ],
                            onChanged: (q) {
                              if (q != null) {
                                app.setPreferredAudioQuality(q);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '优先视频编码',
                              style: OmniSettingsTypography.titleStyle(context),
                            ),
                          ),
                          OmniGlassCapsuleBar<String>(
                            key: const Key('setting_preferred_codec'),
                            compact: true,
                            enableBlur: false,
                            items: const <OmniGlassCapsuleItem<String>>[
                              OmniGlassCapsuleItem<String>(
                                value: 'hevc',
                                label: 'HEVC',
                              ),
                              OmniGlassCapsuleItem<String>(
                                value: 'av1',
                                label: 'AV1',
                              ),
                              OmniGlassCapsuleItem<String>(
                                value: 'avc',
                                label: 'AVC',
                              ),
                            ],
                            selectedValue: app.preferredCodec,
                            onChanged: app.setPreferredCodec,
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'CC 字幕字号',
                                  style: OmniSettingsTypography.titleStyle(context),
                                ),
                              ),
                              Text(
                                '${app.subtitleFontSize.round()} px',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                          Slider(
                            key: const Key('setting_subtitle_font_size'),
                            value: app.subtitleFontSize,
                            min: 14.0,
                            max: 28.0,
                            divisions: 14,
                            onChanged: app.setSubtitleFontSize,
                          ),
                        ],
                      ),
                    ),
                    OmniPlayerControlsCustomizer(appController: app),
                  ],
                ),
                const SizedBox(height: 20),
                OmniSettingsSectionCard(
                  title: '导航栏排序与生态入口',
                  iconSvg: 'ui/compass_browser_line',
                  children: [
                    SwitchListTile(
                      key: const Key('setting_show_discovery_tabs'),
                      title: Text(
                        '推荐页展示热门 / 番剧 / 直播生态标签',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      value: app.showDiscoveryTabs,
                      onChanged: app.setShowDiscoveryTabs,
                    ),
                    ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      itemCount: sidebarOrder.length,
                      onReorderItem: (oldIndex, newIndex) {
                        app.reorderSidebarSection(oldIndex, newIndex);
                      },
                      itemBuilder: (context, i) {
                        final id = sidebarOrder[i];
                        return _buildSidebarOrderRow(
                          key: ValueKey<String>('sidebar_order_$id'),
                          context: context,
                          app: app,
                          id: id,
                          index: i,
                          visible: !hiddenIds.contains(id),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                OmniSettingsSectionCard(
                  key: _anchors[3].key,
                  title: '性能与解码',
                  iconSvg: 'ui/speed_line_square',
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '硬件解码策略',
                              style: OmniSettingsTypography.titleStyle(context),
                            ),
                          ),
                          OmniGlassCapsuleBar<String>(
                            key: const Key('setting_hwdec_mode'),
                            compact: true,
                            enableBlur: false,
                            items: const <OmniGlassCapsuleItem<String>>[
                              OmniGlassCapsuleItem<String>(
                                value: 'auto-safe',
                                label: '自动硬解',
                              ),
                              OmniGlassCapsuleItem<String>(
                                value: 'd3d11va',
                                label: 'D3D11VA',
                              ),
                              OmniGlassCapsuleItem<String>(
                                value: 'no',
                                label: '软件解码',
                              ),
                            ],
                            selectedValue: app.hwdecMode,
                            onChanged: app.setHwdecMode,
                          ),
                        ],
                      ),
                    ),
                    ListTile(
                      leading: const OmniSettingsIconBadge(
                        svgName: 'ui/tv_data_line',
                        size: 32,
                      ),
                      title: Text(
                        '图片缓存上限',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '${imageCache.maximumSize} 张 / ${maxMb}MB · 限制封面解码内存占用',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      trailing: TextButton(
                        key: const Key('settings_clear_image_cache_btn'),
                        onPressed: () {
                          imageCache.clear();
                          imageCache.clearLiveImages();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('已释放图片解码缓存')),
                          );
                        },
                        child: const Text('清理缓存'),
                      ),
                    ),
                    ListTile(
                      leading: const OmniSettingsIconBadge(
                        svgName: 'ui/speed_line_square',
                        size: 32,
                      ),
                      title: Text(
                        'libmpv 缓冲限流与硬解',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '64MiB 缓冲上限 + D3D11VA 硬解，退出播放页立即释放显存',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                    ),
                    ListTile(
                      key: const Key('settings_open_logs_btn'),
                      leading: const OmniSettingsIconBadge(
                        svgName: 'ui/info_help_circle_line',
                        size: 32,
                      ),
                      title: Text(
                        '运行诊断日志',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '查看或导出网络、播放器与异常运行记录',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      trailing: const Text('查看日志'),
                      onTap: () => unawaited(showOmniDiagnosticLogsDialog(context)),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                OmniSettingsSectionCard(
                  key: _anchors[4].key,
                  title: '网络与 CDN 调度',
                  iconSvg: 'ui/tv_data_line',
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '代理模式',
                            style: OmniSettingsTypography.titleStyle(context),
                          ),
                          const SizedBox(height: 10),
                          OmniGlassCapsuleBar<ProxyMode>(
                            compact: true,
                            enableBlur: false,
                            items: const <OmniGlassCapsuleItem<ProxyMode>>[
                              OmniGlassCapsuleItem<ProxyMode>(
                                value: ProxyMode.direct,
                                label: '直连模式',
                              ),
                              OmniGlassCapsuleItem<ProxyMode>(
                                value: ProxyMode.system,
                                label: '跟随系统',
                              ),
                              OmniGlassCapsuleItem<ProxyMode>(
                                value: ProxyMode.custom,
                                label: '自定义代理',
                              ),
                            ],
                            selectedValue: net.proxyMode,
                            onChanged: (mode) => app.updateNetworkConfig(
                              net.copyWith(proxyMode: mode),
                            ),
                          ),
                          if (net.proxyMode == ProxyMode.custom) ...[
                            const SizedBox(height: 12),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _proxyController,
                                    decoration: InputDecoration(
                                      labelText: 'HTTP / SOCKS5 代理地址',
                                      hintText:
                                          'http://127.0.0.1:7890 或 socks5://127.0.0.1:1080',
                                      errorText: _proxyError,
                                      border: const OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                FilledButton.tonal(
                                  onPressed: _saveCustomProxy,
                                  child: const Text('保存'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    SwitchListTile(
                      title: Text(
                        'B站国内主站与视频流直连分流',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '主站与视频流走高速直连，海外插件接口走代理',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      value: net.splitTunnelBiliDirect,
                      onChanged: net.proxyMode == ProxyMode.direct
                          ? null
                          : (value) => app.updateNetworkConfig(
                                net.copyWith(splitTunnelBiliDirect: value),
                              ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '视频 CDN 节点优选策略',
                            style: OmniSettingsTypography.titleStyle(context),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '探测超时 ${net.cdnProbeTimeoutMs}ms',
                            style: OmniSettingsTypography.subtitleStyle(context),
                          ),
                          const SizedBox(height: 10),
                          OmniGlassCapsuleBar<CdnStrategy>(
                            compact: true,
                            enableBlur: false,
                            items: const <OmniGlassCapsuleItem<CdnStrategy>>[
                              OmniGlassCapsuleItem<CdnStrategy>(
                                value: CdnStrategy.autoRace,
                                label: '自动并发测速优选',
                              ),
                              OmniGlassCapsuleItem<CdnStrategy>(
                                value: CdnStrategy.customRegex,
                                label: '自定义镜像域名',
                              ),
                            ],
                            selectedValue: net.cdnStrategy,
                            onChanged: (strategy) => app.updateNetworkConfig(
                              net.copyWith(cdnStrategy: strategy),
                            ),
                          ),
                          if (net.cdnStrategy == CdnStrategy.customRegex) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _mirrorHostController,
                                    decoration: const InputDecoration(
                                      labelText: '镜像 CDN 域名',
                                      hintText: 'upos-sz-mirrorcos.bilivideo.com',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                FilledButton.tonal(
                                  onPressed: _saveMirrorHost,
                                  child: const Text('保存'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                OmniSettingsSectionCard(
                  key: _anchors[5].key,
                  title: '扩展模块',
                  iconSvg: 'ui/playsetting_line',
                  trailing: widget.onOpenPluginCenter != null
                      ? TextButton(
                          key: const Key('settings_open_plugin_center_btn'),
                          onPressed: widget.onOpenPluginCenter,
                          child: const Text('打开插件中心'),
                        )
                      : null,
                  children: [
                    if (modules.isEmpty)
                      ListTile(
                        leading: BiliSvg(
                          'ui/blocked_line',
                          size: 20,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        title: Text(
                          '暂无已挂载扩展模块',
                          style: OmniSettingsTypography.titleStyle(context),
                        ),
                      )
                    else
                      for (final OmniModule module in modules)
                        _buildModuleTile(context, module),
                  ],
                ),
                const SizedBox(height: 20),
                OmniSettingsSectionCard(
                  key: _anchors[6].key,
                  title: '备份与同步',
                  iconSvg: 'ui/arrow_download_down_line',
                  children: [
                    OmniWebDavLogsSection(
                      appController: app,
                      showLogsButton: false,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                OmniSettingsSectionCard(
                  key: _anchors[7].key,
                  title: '关于与更新',
                  iconSvg: 'ui/info_help_circle_line',
                  children: [
                    ListTile(
                      leading: const OmniSettingsIconBadge(
                        svgName: 'ui/info_help_circle_line',
                        size: 32,
                      ),
                      title: Text(
                        'Omnibili Desktop',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '原生 Flutter Windows 桌面客户端 · 当前版本 v${OmniUpdateChecker.currentVersion}',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                    ),
                    SwitchListTile(
                      key: const Key('settings_auto_check_update_switch'),
                      secondary: const OmniSettingsIconBadge(
                        svgName: 'ui/arrow_download_down_line',
                        size: 32,
                      ),
                      title: Text(
                        '启动时自动检查更新',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '在桌面端启动后静默检查 GitHub Releases 新版本',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      value: app.autoCheckUpdates,
                      onChanged: (v) => unawaited(app.setAutoCheckUpdates(v)),
                    ),
                    ListTile(
                      key: const Key('settings_check_update_btn'),
                      leading: const OmniSettingsIconBadge(
                        svgName: 'ui/arrow_download_down_line',
                        size: 32,
                      ),
                      title: Text(
                        '版本与更新',
                        style: OmniSettingsTypography.titleStyle(context),
                      ),
                      subtitle: Text(
                        '当前版本 v${OmniUpdateChecker.currentVersion}',
                        style: OmniSettingsTypography.subtitleStyle(context),
                      ),
                      trailing: const Text('检查更新'),
                      onTap: () async {
                        if (_checkingUpdate) return;
                        _checkingUpdate = true;
                        try {
                          final info = await app.apiService.checkLatestUpdate();
                          if (!context.mounted) return;
                          if (info != null && info.hasUpdate) {
                            await showOmniUpdateDialog(
                              context,
                              info: info,
                              appController: app,
                              allowDismissVersion: false,
                            );
                            return;
                          }
                          final msg = info == null
                              ? '当前已是本地最新版本 v${OmniUpdateChecker.currentVersion}'
                              : '已是最新版本 v${OmniUpdateChecker.currentVersion}';
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(msg)),
                          );
                        } catch (_) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('检查更新失败，请检查网络后重试')),
                          );
                        } finally {
                          _checkingUpdate = false;
                        }
                      },
                    ),
                  ],
                ),
                  ],
                ),
              ],
            );

            if (!showAnchorNav) {
              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: mainList,
                ),
              );
            }

            final theme = Theme.of(context);
            final accent = theme.colorScheme.primary;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: mainList,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 22, 16, 24),
                  child: OmniGlassSurface(
                    key: const Key('settings_anchor_nav'),
                    enableBlur: false,
                    width: 148,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: ValueListenableBuilder<int>(
                        valueListenable: _activeAnchorIndex,
                        builder: (context, activeAnchor, _) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < _anchors.length; i++)
                                InkWell(
                                  key: Key('settings_anchor_$i'),
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => _scrollToAnchor(i),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 160),
                                          width: 3,
                                          height: 14,
                                          decoration: BoxDecoration(
                                            color: activeAnchor == i
                                                ? accent
                                                : Colors.transparent,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            _anchors[i].label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: activeAnchor == i
                                                  ? accent
                                                  : theme.colorScheme
                                                      .onSurfaceVariant,
                                              fontWeight: activeAnchor == i
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  static const Map<String, String> _sectionSvgIcons = <String, String>{
    'recommend': 'ui/house_home_line',
    'dynamics': 'ui/windmill_moments_fill',
    'listen': 'ui/headset_audio_line',
    'swipe': 'ui/video_circle_line',
    'plugins': 'ui/funnel_filter_line',
    'mine': 'ui/brandtv_normal_line',
  };

  Widget _buildFontSelectorBox(BuildContext context, AppController app) {
    final theme = Theme.of(context);
    final hairline = OmniThemeTokens.hairlineColor(context);
    final presets = OmniThemeTokens.fontPresets;
    final currentIndex =
        presets.indexWhere((f) => f.id == app.fontFamilyId).clamp(0, presets.length - 1);
    final current = presets[currentIndex];

    final isCustom = app.fontFamilyId.startsWith('custom:');
    final currentLabel = OmniThemeTokens.resolveFontLabel(app.fontFamilyId);
    final currentFamily = OmniThemeTokens.resolveFontFamily(app.fontFamilyId);

    return Row(
      children: [
        Expanded(
          child: Listener(
            key: const Key('font_selector_box'),
            onPointerSignal: (event) {
              if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
                GestureBinding.instance.pointerSignalResolver.register(
                  event,
                  (resolved) {
                    if (resolved is PointerScrollEvent &&
                        resolved.scrollDelta.dy != 0) {
                      final step = resolved.scrollDelta.dy > 0 ? 1 : -1;
                      final nextIndex = (currentIndex + step) % presets.length;
                      final wrapped = nextIndex < 0 ? presets.length - 1 : nextIndex;
                      app.setFontFamilyId(presets[wrapped].id);
                    }
                  },
                );
              }
            },
            child: PopupMenuButton<String>(
              tooltip: '点击展开字体列表（支持滚轮切换，共 ${presets.length} 款预设）',
              initialValue: isCustom ? null : current.id,
              onSelected: app.setFontFamilyId,
              position: PopupMenuPosition.under,
              constraints: const BoxConstraints(minWidth: 280, maxHeight: 380),
              itemBuilder: (context) => [
                for (final font in presets)
                  PopupMenuItem<String>(
                    value: font.id,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 20,
                          child: font.id == app.fontFamilyId
                              ? BiliSvg(
                                  'ui/checkmark_line',
                                  size: 16,
                                  color: theme.colorScheme.primary,
                                )
                              : null,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            font.label,
                            style: TextStyle(
                              fontFamily: font.fontFamily,
                              fontFamilyFallback: OmniThemeTokens.fontFallback,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: OmniThemeTokens.softFillColor(context),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: hairline),
                ),
                child: Row(
                  children: [
                    BiliSvg(
                      'ui/fontsize_text_line',
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        currentLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: currentFamily,
                          fontFamilyFallback: OmniThemeTokens.fontFallback,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    BiliSvg(
                      'ui/arrow_sort_vertical_line',
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          height: 40,
          child: OutlinedButton.icon(
            key: const Key('custom_font_picker_btn'),
            onPressed: () => _openCustomFontDialog(context, app),
            icon: BiliSvg(
              'ui/magnifier_search_line',
              size: 15,
              color: theme.colorScheme.primary,
            ),
            label: const Text('本机 / 自定义'),
          ),
        ),
      ],
    );
  }

  Future<void> _openCustomFontDialog(
    BuildContext context,
    AppController app,
  ) async {
    final initialCustom = app.fontFamilyId.startsWith('custom:')
        ? app.fontFamilyId.substring('custom:'.length).trim()
        : '';
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => _CustomFontPickerDialog(initialName: initialCustom),
    );
    if (picked != null && picked.trim().isNotEmpty) {
      await app.setFontFamilyId('custom:${picked.trim()}');
    }
  }

  Future<void> _openColorPickerDialog(
    BuildContext context,
    AppController app,
  ) async {
    final picked = await showDialog<Color>(
      context: context,
      builder: (_) => _CustomColorPickerDialog(
        initialColor: Color(app.accentColorValue),
      ),
    );
    if (picked != null) {
      await app.setAccentColorValue(picked.toARGB32());
    }
  }

  Widget _buildSidebarOrderRow({
    required Key key,
    required BuildContext context,
    required AppController app,
    required String id,
    required int index,
    required bool visible,
  }) {
    final label = _sectionLabels[id] ?? id;
    final svgName = _sectionSvgIcons[id] ?? 'ui/compass_browser_line';
    final theme = Theme.of(context);

    return ReorderableDelayedDragStartListener(
      key: key,
      index: index,
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          dense: true,
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ReorderableDragStartListener(
                index: index,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: BiliSvg(
                      'ui/grabber_two_line',
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant
                          .withValues(alpha: 0.72),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              BiliSvg(
                svgName,
                size: 20,
                color: visible
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
          title: Text(
            label,
            style: OmniSettingsTypography.titleStyle(context),
          ),
          trailing: Switch(
            value: visible,
            onChanged: (v) => app.setSidebarSectionVisible(id, v),
          ),
        ),
      ),
    );
  }

  Widget _buildModuleTile(BuildContext context, OmniModule module) {
    final enabled = widget.registry.isEnabled(module.id);
    final transitioning = widget.registry.isTransitioning(module.id);
    final lastError = widget.registry.lastErrorFor(module.id);
    final baseTooltip =
        module.description.isEmpty ? module.id : module.description;
    final tooltipText =
        lastError == null ? baseTooltip : '$baseTooltip\n最近异常: $lastError';

    return SwitchListTile(
      title: _HoverInfoTitle(
        title: '${module.name} (${module.version})',
        tooltip: tooltipText,
      ),
      subtitle: lastError != null
          ? Text(
              '最近异常: $lastError',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            )
          : null,
      value: enabled,
      onChanged: transitioning
          ? null
          : (value) => widget.registry.setEnabled(module.id, value),
      secondary: enabled && module.hasSettingsPage
          ? IconButton(
              key: Key('module_settings_${module.id}'),
              tooltip: '模块配置',
              icon: BiliSvg(
                'ui/playsetting_line',
                size: 20,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              onPressed: () {
                final page = module.buildSettingsPage(context);
                if (page != null) {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => page),
                  );
                }
              },
            )
          : null,
    );
  }
}

class _HoverInfoTitle extends StatelessWidget {
  final String title;
  final String tooltip;

  const _HoverInfoTitle({
    required this.title,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 220),
      preferBelow: false,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xEB1D1D1F),
        borderRadius: BorderRadius.circular(10),
      ),
      textStyle: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        height: 1.4,
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.help,
        child: Text(
          title,
          overflow: TextOverflow.ellipsis,
          style: OmniSettingsTypography.titleStyle(context),
        ),
      ),
    );
  }
}

class _CustomColorPickerDialog extends StatefulWidget {
  final Color initialColor;

  const _CustomColorPickerDialog({required this.initialColor});

  @override
  State<_CustomColorPickerDialog> createState() =>
      _CustomColorPickerDialogState();
}

class _CustomColorPickerDialogState extends State<_CustomColorPickerDialog> {
  late Color _color;
  late TextEditingController _hexController;
  late TextEditingController _rController;
  late TextEditingController _gController;
  late TextEditingController _bController;

  @override
  void initState() {
    super.initState();
    _color = widget.initialColor;
    _hexController = TextEditingController(text: _toHex(_color));
    _rController = TextEditingController(text: '${_red(_color)}');
    _gController = TextEditingController(text: '${_green(_color)}');
    _bController = TextEditingController(text: '${_blue(_color)}');
  }

  @override
  void dispose() {
    _hexController.dispose();
    _rController.dispose();
    _gController.dispose();
    _bController.dispose();
    super.dispose();
  }

  static int _red(Color c) => (c.toARGB32() >> 16) & 0xFF;
  static int _green(Color c) => (c.toARGB32() >> 8) & 0xFF;
  static int _blue(Color c) => c.toARGB32() & 0xFF;

  static String _toHex(Color c) {
    final argb = c.toARGB32() & 0x00FFFFFF;
    return '#${argb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  void _syncColor(Color next, {bool skipHex = false, bool skipRgb = false}) {
    setState(() {
      _color = next;
      if (!skipHex) {
        _hexController.text = _toHex(next);
      }
      if (!skipRgb) {
        _rController.text = '${_red(next)}';
        _gController.text = '${_green(next)}';
        _bController.text = '${_blue(next)}';
      }
    });
  }

  void _applyHexInput(String raw) {
    final cleaned = raw.trim().replaceFirst('#', '');
    if (cleaned.length == 6) {
      final value = int.tryParse(cleaned, radix: 16);
      if (value != null) {
        _syncColor(Color(0xFF000000 | value), skipHex: true);
      }
    }
  }

  void _applyRgbInput() {
    final r = (int.tryParse(_rController.text.trim()) ?? _red(_color))
        .clamp(0, 255);
    final g = (int.tryParse(_gController.text.trim()) ?? _green(_color))
        .clamp(0, 255);
    final b = (int.tryParse(_bController.text.trim()) ?? _blue(_color))
        .clamp(0, 255);
    _syncColor(Color.fromARGB(255, r, g, b), skipRgb: true);
  }

  @override
  Widget build(BuildContext context) {
    final r = _red(_color);
    final g = _green(_color);
    final b = _blue(_color);

    return AlertDialog(
      title: const Text('自定义主题调色盘'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColorPicker(
                color: _color,
                onColorChanged: _syncColor,
                pickersEnabled: const <ColorPickerType, bool>{
                  ColorPickerType.both: false,
                  ColorPickerType.primary: true,
                  ColorPickerType.accent: false,
                  ColorPickerType.wheel: true,
                },
                enableShadesSelection: true,
                wheelDiameter: 180,
                wheelWidth: 16,
                width: 28,
                height: 28,
                borderRadius: 14,
                spacing: 6,
                runSpacing: 6,
                showColorCode: false,
                padding: EdgeInsets.zero,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _RgbInputField(
                      fieldKey: const Key('color_r_input'),
                      label: 'R',
                      controller: _rController,
                      onChanged: (_) => _applyRgbInput(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _RgbInputField(
                      fieldKey: const Key('color_g_input'),
                      label: 'G',
                      controller: _gController,
                      onChanged: (_) => _applyRgbInput(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _RgbInputField(
                      fieldKey: const Key('color_b_input'),
                      label: 'B',
                      controller: _bController,
                      onChanged: (_) => _applyRgbInput(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _color,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: OmniThemeTokens.hairlineColor(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('custom_color_hex_input'),
                      controller: _hexController,
                      onChanged: _applyHexInput,
                      decoration: InputDecoration(
                        labelText: 'Hex 颜色码 (RGB: $r, $g, $b)',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_color),
          child: const Text('应用颜色'),
        ),
      ],
    );
  }
}

class _RgbInputField extends StatelessWidget {
  final Key fieldKey;
  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _RgbInputField({
    required this.fieldKey,
    required this.label,
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: fieldKey,
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(3),
      ],
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
      ),
    );
  }
}

class _CustomFontPickerDialog extends StatefulWidget {
  final String initialName;

  const _CustomFontPickerDialog({required this.initialName});

  @override
  State<_CustomFontPickerDialog> createState() =>
      _CustomFontPickerDialogState();
}

class _CustomFontPickerDialogState extends State<_CustomFontPickerDialog> {
  late final TextEditingController _controller;
  late final Future<List<String>> _fontsFuture;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
    _query = widget.initialName;
    _fontsFuture = SystemFontScanner.listInstalledFonts();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('选择本机或自定义字体'),
      content: SizedBox(
        width: 400,
        height: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('custom_font_name_field'),
              controller: _controller,
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: const InputDecoration(
                hintText: '输入任意字体族名称（如 苹方 / HarmonyOS Sans SC）',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: FutureBuilder<List<String>>(
                future: _fontsFuture,
                builder: (ctx, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    );
                  }
                  final all = snap.data ?? const <String>[];
                  final qLower = _query.toLowerCase();
                  final filtered = qLower.isEmpty
                      ? all
                      : all
                          .where((f) => f.toLowerCase().contains(qLower))
                          .toList(growable: false);
                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        all.isEmpty
                            ? '可直接输入字体族名并点击确定应用'
                            : '未匹配到本机字体，可直接输入名称应用',
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    );
                  }
                  return ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (ctx, index) {
                      final name = filtered[index];
                      return ListTile(
                        dense: true,
                        title: Text(
                          name,
                          style: TextStyle(
                            fontFamily: name,
                            fontFamilyFallback: OmniThemeTokens.fontFallback,
                          ),
                        ),
                        onTap: () => Navigator.of(ctx).pop(name),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('custom_font_apply_btn'),
          onPressed: () {
            final val = _controller.text.trim();
            if (val.isNotEmpty) {
              Navigator.of(context).pop(val);
            }
          },
          child: const Text('应用'),
        ),
      ],
    );
  }
}

class _ProgressBarSettingsCard extends StatefulWidget {
  final AppController app;

  const _ProgressBarSettingsCard({required this.app});

  @override
  State<_ProgressBarSettingsCard> createState() =>
      _ProgressBarSettingsCardState();
}

class _ProgressBarSettingsCardState extends State<_ProgressBarSettingsCard> {
  static const Duration _previewDuration = Duration(seconds: 760);
  static const OmniHighEnergyData _sampleHighEnergy = OmniHighEnergyData(
    stepSeconds: 25.0,
    events: <double>[
      18, 24, 30, 42, 54, 40, 28, 34, 62, 86, 72, 46, 38, 52, 76, 95, 84, 54,
      36, 48, 70, 58, 42, 34, 50, 74, 56, 34, 24,
    ],
  );
  static const List<OmniVideoChapter> _sampleChapters = <OmniVideoChapter>[
    OmniVideoChapter(fromSeconds: 0, toSeconds: 152, title: '开场引入'),
    OmniVideoChapter(fromSeconds: 152, toSeconds: 380, title: '核心架构演示'),
    OmniVideoChapter(fromSeconds: 380, toSeconds: 593, title: '性能实测对比'),
    OmniVideoChapter(fromSeconds: 593, toSeconds: 760, title: '总结与彩蛋'),
  ];
  static const List<OmniProgressHighlightSegment> _sampleSegments =
      <OmniProgressHighlightSegment>[
    OmniProgressHighlightSegment(
      startSeconds: 16,
      endSeconds: 62,
      color: Color(0xFF00E5FF),
      label: '片头跳过',
    ),
    OmniProgressHighlightSegment(
      startSeconds: 410,
      endSeconds: 486,
      color: Color(0xFF00D400),
      label: '商业恰饭',
    ),
  ];

  final ValueNotifier<Duration> _previewPos = ValueNotifier<Duration>(
    const Duration(seconds: 288),
  );
  bool _previewHairlineOnly = false;

  @override
  void dispose() {
    _previewPos.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final total = d.inSeconds.clamp(0, 86400);
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final current = widget.app.progressBarStyle;

    return RepaintBoundary(
      child: SelectionContainer.disabled(
        child: Padding(
          key: const Key('settings_progress_bar_section'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '进度条样式与实时预览',
                          style: OmniSettingsTypography.titleStyle(context),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${current.label} · ${current.description}',
                          style: OmniSettingsTypography.subtitleStyle(context),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('settings_progress_hairline_preview_toggle'),
                    onPressed: () {
                      setState(() => _previewHairlineOnly = !_previewHairlineOnly);
                    },
                    icon: BiliSvg(
                      _previewHairlineOnly
                          ? 'ui/eye_browse_line'
                          : 'ui/progress_backtracking_line',
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    label: Text(_previewHairlineOnly ? '返回完整预览' : '预览底边细线'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                key: const Key('settings_progress_bar_preview'),
                height: 124,
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: OmniThemeTokens.hairlineColor(context),
                  ),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color(0xFF171A26),
                      Color(0xFF0E1017),
                    ],
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ValueListenableBuilder<Duration>(
                  valueListenable: _previewPos,
                  builder: (context, pos, _) {
                    return Stack(
                      children: [
                        Positioned(
                          top: 10,
                          left: 14,
                          right: 14,
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  _previewHairlineOnly
                                      ? '底边细线模式'
                                      : '悬停或拖动预览手感',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${_fmt(pos)} / ${_fmt(_previewDuration)}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11.5,
                                  fontFeatures: <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_previewHairlineOnly)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: OmniBottomHairlineProgressBar(
                              position: pos,
                              duration: _previewDuration,
                              accentColor: accent,
                              showSponsorSegments:
                                  widget.app.progressBarShowSponsorSegments,
                              highlightSegments: _sampleSegments,
                            ),
                          )
                        else
                          Positioned(
                            left: 14,
                            right: 14,
                            bottom: 12,
                            child: OmniPbpProgressBar(
                              position: pos,
                              duration: _previewDuration,
                              highEnergyData: _sampleHighEnergy,
                              showHighEnergy: widget.app.showHighEnergyBar,
                              chapters: _sampleChapters,
                              style: current,
                              autoHideThumb:
                                  widget.app.progressBarAutoHideThumb,
                              showSponsorSegments:
                                  widget.app.progressBarShowSponsorSegments,
                              highlightSegments: _sampleSegments,
                              onInteract: () {},
                              onScrubbing: (target) {
                                _previewPos.value = target;
                              },
                              onSeek: (target) {
                                _previewPos.value = target;
                              },
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in OmniProgressBarStyle.values)
                    ChoiceChip(
                      key: Key('progress_style_${s.storageValue}'),
                      label: Text(s.label),
                      selected: current == s,
                      showCheckmark: false,
                      onSelected: (_) => unawaited(
                        widget.app.setProgressBarStyle(s),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
