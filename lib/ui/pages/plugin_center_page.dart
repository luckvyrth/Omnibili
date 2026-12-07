import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/filter/content_filter_engine.dart';
import '../../core/plugin_api/omni_module.dart';
import '../../module_registry.dart';
import '../../modules/sponsor_block/sponsor_block_module.dart';
import '../theme/omni_theme.dart';
import '../widgets/bili_icons.dart';
import '../widgets/glass/omni_glass.dart';
import '../widgets/omni_state_view.dart';
import '../widgets/settings/omni_settings_components.dart';

/// Phase 6「插件与内容净化中心」— 严格对齐 Stitch 方案 A 效果图。
class PluginCenterPage extends StatefulWidget {
  final ModuleRegistry registry;
  final ContentFilterEngine contentFilter;

  const PluginCenterPage({
    super.key,
    required this.registry,
    required this.contentFilter,
  });

  @override
  State<PluginCenterPage> createState() => _PluginCenterPageState();
}

class _PluginCenterPageState extends State<PluginCenterPage> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _keywordInputController = TextEditingController();
  final TextEditingController _uidInputController = TextEditingController();
  int _tabIndex = 0; // 0 = 插件中心, 1 = 内容过滤规则, 2 = 屏蔽与撤销记录
  String _searchQuery = '';
  int? _draftMinDuration;
  int? _draftMinViews;

  @override
  void dispose() {
    _searchController.dispose();
    _keywordInputController.dispose();
    _uidInputController.dispose();
    super.dispose();
  }

  String _moduleSvg(String id) => switch (id) {
        'com.omnibili.sponsor_block' || 'sponsor_block' => 'ui/blocked_line',
        'com.omnibili.downloader' ||
        'downloader' =>
          'ui/arrow_download_down_line',
        'com.omnibili.mpv_shaders' ||
        'mpv_shaders' =>
          'ui/color_filter_line',
        _ => 'ui/playsetting_line',
      };

  Future<void> _openModuleConfig(OmniModule module) async {
    final settingsWidget = module.buildSettingsPage(context);
    if (settingsWidget == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('「${module.name}」当前无需额外配置')),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => settingsWidget),
    );
  }

  Future<void> _openImportExportDialog() async {
    final controller = TextEditingController(
      text: widget.contentFilter.exportJson(),
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('导入 / 导出过滤规则'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '可直接复制上方 JSON 备份，或粘贴新规则 JSON 后点击导入',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                maxLines: 10,
                style: const TextStyle(fontSize: 12),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () async {
              final ok = await widget.contentFilter.importJson(controller.text);
              if (!ctx.mounted) return;
              Navigator.of(ctx).pop();
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(ok ? '过滤规则导入成功' : 'JSON 格式无效，导入失败'),
                ),
              );
            },
            child: const Text('导入规则'),
          ),
        ],
      ),
    );
    controller.dispose();
  }

  Future<void> _addKeywordRule() async {
    final text = _keywordInputController.text.trim();
    if (text.isEmpty) return;
    _keywordInputController.clear();
    await widget.contentFilter.addKeyword(text);
  }

  Future<void> _addBlockedUid() async {
    final uid = int.tryParse(_uidInputController.text.trim());
    if (uid == null || uid <= 0) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入有效的数字 UP 主 UID')),
      );
      return;
    }
    _uidInputController.clear();
    await widget.contentFilter.blockUp(uid);
  }

  String _formatSubTime(int ms) {
    if (ms <= 0) return '尚未拉取';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.month}-${dt.day} ${two(dt.hour)}:${two(dt.minute)}';
  }

  Future<void> _refreshSingleSubscription(String id) async {
    final outcome = await widget.contentFilter.refreshSubscription(id);
    if (!mounted) return;
    final msg = outcome.success
        ? (outcome.notModified
            ? '订阅规则已是最新（304 无变化）'
            : '已更新订阅，当前生效 ${outcome.ruleCount} 条规则')
        : '订阅更新失败：${outcome.error}';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _refreshAllSubscriptions() async {
    final outcomes = await widget.contentFilter.refreshAllSubscriptions();
    if (!mounted || outcomes.isEmpty) return;
    final updated =
        outcomes.where((o) => o.success && !o.notModified).length;
    final unchanged =
        outcomes.where((o) => o.success && o.notModified).length;
    final failed = outcomes.where((o) => !o.success).length;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已更新 $updated 个订阅（$unchanged 个无变化，$failed 个失败）'),
      ),
    );
  }

  Future<void> _openAddSubscriptionDialog() async {
    final created = await showDialog<OmniFilterSubscription>(
      context: context,
      builder: (_) => _AddSubscriptionDialog(contentFilter: widget.contentFilter),
    );
    if (created == null || !mounted) return;
    final outcome = await widget.contentFilter.refreshSubscription(created.id);
    if (!mounted) return;
    final msg = outcome.success
        ? '已添加订阅「${created.name}」，生效 ${outcome.ruleCount} 条规则'
        : '已添加订阅「${created.name}」，拉取失败：${outcome.error}';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.registry,
        widget.contentFilter,
      ]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final rules = widget.contentFilter.rules;
        final modules = widget.registry.allModules;
        final activeModulesCount =
            widget.registry.activeModules.length + (rules.enabled ? 1 : 0);
        final totalModulesCount = modules.length + 1;

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopCommandBar(context),
              const SizedBox(height: 12),
              _buildMetricsRow(
                context,
                rules: rules,
                activeModulesCount: activeModulesCount,
                totalModulesCount: totalModulesCount,
              ),
              const SizedBox(height: 12),
              OmniGlassCapsuleBar<int>(
                key: const Key('plugin_center_tabs'),
                expand: true,
                enableBlur: false,
                accentPill: true,
                selectedValue: _tabIndex,
                onChanged: (idx) => setState(() => _tabIndex = idx),
                items: const <OmniGlassCapsuleItem<int>>[
                  OmniGlassCapsuleItem<int>(value: 0, label: '插件中心'),
                  OmniGlassCapsuleItem<int>(value: 1, label: '内容过滤规则'),
                  OmniGlassCapsuleItem<int>(value: 2, label: '屏蔽与撤销记录'),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: switch (_tabIndex) {
                  0 => LayoutBuilder(
                      builder: (context, constraints) {
                        if (constraints.maxWidth >= 920) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 6,
                                child: SingleChildScrollView(
                                  child: _buildPluginCardsGrid(
                                    context,
                                    constraints.maxWidth * 0.54,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 5,
                                child: SingleChildScrollView(
                                  child: _buildRulesPanel(context),
                                ),
                              ),
                            ],
                          );
                        }
                        return SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildPluginCardsGrid(
                                context,
                                constraints.maxWidth,
                              ),
                              const SizedBox(height: 16),
                              _buildRulesPanel(context),
                            ],
                          ),
                        );
                      },
                    ),
                  1 => SingleChildScrollView(
                      child: _buildRulesPanel(context, fullWidth: true),
                    ),
                  _ => SingleChildScrollView(
                      child: _buildRecordsPanel(context, theme),
                    ),
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopCommandBar(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;

    return OmniGlassSurface(
      key: const Key('plugin_center_topbar'),
      enableBlur: false,
      borderRadius: BorderRadius.circular(999),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
      child: Material(
        type: MaterialType.transparency,
        child: Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                BiliSvg('ui/funnel_filter_line', size: 18, color: accent),
                const SizedBox(width: 8),
                Text(
                  '插件与内容净化中心',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 220,
                  height: 34,
                  child: TextField(
                    key: const Key('plugin_search_field'),
                    controller: _searchController,
                    onChanged: (v) =>
                        setState(() => _searchQuery = v.trim().toLowerCase()),
                    style: const TextStyle(fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: '搜索插件或过滤规则...',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      prefixIcon: Padding(
                        padding: const EdgeInsets.only(left: 10, right: 6),
                        child: BiliSvg(
                          'ui/magnifier_search_line',
                          size: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),
                OutlinedButton(
                  key: const Key('plugin_reset_btn'),
                  onPressed: () =>
                      unawaited(widget.contentFilter.resetDefaults()),
                  child: const Text('恢复默认'),
                ),
                FilledButton(
                  key: const Key('plugin_import_export_btn'),
                  onPressed: _openImportExportDialog,
                  child: const Text('导入 / 导出'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricsRow(
    BuildContext context, {
    required ContentFilterRuleSet rules,
    required int activeModulesCount,
    required int totalModulesCount,
  }) {
    final sponsorEnabled =
        widget.registry.isEnabled('com.omnibili.sponsor_block') ||
            widget.registry.isEnabled('sponsor_block');
    final sponsorModule = widget.registry.allModules
        .whereType<SponsorBlockModule>()
        .firstOrNull;
    final skippedSegments = sponsorModule?.totalSkippedCount ?? 0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cards = <Widget>[
          _buildMetricCard(
            context,
            svgName: 'ui/blocked_line',
            title: '已跳过广告片段',
            value: '$skippedSegments 段',
            badge: sponsorEnabled ? '自动跳广告' : '未启用',
          ),
          _buildMetricCard(
            context,
            svgName: 'ui/funnel_filter_line',
            title: '已过滤推广与低质卡片',
            value: '${widget.contentFilter.totalFilteredCount} 条',
            badge: rules.enabled ? '实时净化' : '已暂停',
          ),
          _buildMetricCard(
            context,
            svgName: 'ui/playsetting_line',
            title: '已启用模块',
            value: '$activeModulesCount / $totalModulesCount',
            badge: '运行稳定',
          ),
        ];

        if (constraints.maxWidth < 700) {
          return Column(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                cards[i],
                if (i + 1 < cards.length) const SizedBox(height: 8),
              ],
            ],
          );
        }

        return Row(
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              Expanded(child: cards[i]),
              if (i + 1 < cards.length) const SizedBox(width: 12),
            ],
          ],
        );
      },
    );
  }

  Widget _buildMetricCard(
    BuildContext context, {
    required String svgName,
    required String title,
    required String value,
    required String badge,
  }) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OmniThemeTokens.hairlineColor(context)),
        boxShadow: OmniThemeTokens.cardShadow(theme.brightness),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: BiliSvg(svgName, size: 18, color: accent),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OmniSettingsTypography.subtitleStyle(context),
                ),
                Text(
                  value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              badge,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPluginCardsGrid(BuildContext context, double availableWidth) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final rules = widget.contentFilter.rules;
    final modules = widget.registry.allModules.where((m) {
      if (_searchQuery.isEmpty) return true;
      return m.name.toLowerCase().contains(_searchQuery) ||
          m.description.toLowerCase().contains(_searchQuery);
    }).toList();

    final cards = <Widget>[
      if (_searchQuery.isEmpty ||
          '内容净化与去广告'.contains(_searchQuery) ||
          '广告'.contains(_searchQuery))
        _buildSinglePluginCard(
          context,
          cardKey: const Key('plugin_card_content_filter'),
          svgName: 'ui/funnel_filter_line',
          title: '内容净化与去广告',
          description: '移除首页商业推广、低质短片与评论区带货词',
          enabled: rules.enabled,
          accent: accent,
          onToggle: (v) => unawaited(widget.contentFilter.setEnabled(v)),
          onConfigure: () => setState(() => _tabIndex = 1),
        ),
      for (final m in modules)
        _buildSinglePluginCard(
          context,
          cardKey: Key('plugin_card_${m.id}'),
          svgName: _moduleSvg(m.id),
          title: m.name,
          description: m.description,
          enabled: widget.registry.isEnabled(m.id),
          accent: accent,
          onToggle: (v) => unawaited(widget.registry.setEnabled(m.id, v)),
          onConfigure: () => unawaited(_openModuleConfig(m)),
        ),
    ];

    final twoCols = availableWidth >= 520;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '已安装增强模块',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        if (!twoCols)
          Column(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                cards[i],
                if (i + 1 < cards.length) const SizedBox(height: 10),
              ],
            ],
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final card in cards)
                SizedBox(
                  width: (availableWidth - 16) / 2,
                  child: card,
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildSinglePluginCard(
    BuildContext context, {
    required Key cardKey,
    required String svgName,
    required String title,
    required String description,
    required bool enabled,
    required Color accent,
    required ValueChanged<bool> onToggle,
    required VoidCallback onConfigure,
  }) {
    final theme = Theme.of(context);
    return Container(
      key: cardKey,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OmniThemeTokens.hairlineColor(context)),
        boxShadow: OmniThemeTokens.cardShadow(theme.brightness),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: BiliSvg(svgName, size: 18, color: accent),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OmniSettingsTypography.titleStyle(context),
                    ),
                    Text(
                      enabled ? '已启用' : '已停用',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: enabled
                            ? accent
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(value: enabled, onChanged: onToggle),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: OmniSettingsTypography.subtitleStyle(context),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              onPressed: onConfigure,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
              ),
              child: const Text('配置'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRulesPanel(BuildContext context, {bool fullWidth = false}) {
    final theme = Theme.of(context);
    final rules = widget.contentFilter.rules;
    final filteredKeywords = rules.blockedKeywords.where((k) {
      if (_searchQuery.isEmpty) return true;
      return k.toLowerCase().contains(_searchQuery);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OmniSettingsSectionCard(
          title: '内容过滤规则',
          iconSvg: 'ui/funnel_filter_line',
          children: [
            SwitchListTile(
              key: const Key('filter_hide_ads_switch'),
              title: Text(
                '隐藏首页商业推广卡片',
                style: OmniSettingsTypography.titleStyle(context),
              ),
              value: rules.hideCommercialAds,
              onChanged: (v) =>
                  unawaited(widget.contentFilter.setHideCommercialAds(v)),
            ),
            SwitchListTile(
              key: const Key('filter_low_quality_switch'),
              title: Text(
                '过滤低播放量与极短视频',
                style: OmniSettingsTypography.titleStyle(context),
              ),
              subtitle: Text(
                '低于 ${rules.minDurationSeconds} 秒或播放量低于 ${rules.minViewCount}',
                style: OmniSettingsTypography.subtitleStyle(context),
              ),
              value: rules.filterLowQuality,
              onChanged: (v) =>
                  unawaited(widget.contentFilter.setFilterLowQuality(v)),
            ),
            if (rules.filterLowQuality)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '最短时长',
                          style: OmniSettingsTypography.subtitleStyle(context),
                        ),
                        Text(
                          '${_draftMinDuration ?? rules.minDurationSeconds} 秒',
                          style: OmniSettingsTypography.subtitleStyle(context),
                        ),
                      ],
                    ),
                    SelectionContainer.disabled(
                      child: Slider(
                        key: const Key('filter_min_duration_slider'),
                        value: (_draftMinDuration ?? rules.minDurationSeconds)
                            .clamp(5, 120)
                            .toDouble(),
                        min: 5,
                        max: 120,
                        divisions: 23,
                        onChanged: (v) =>
                            setState(() => _draftMinDuration = v.round()),
                        onChangeEnd: (v) {
                          setState(() => _draftMinDuration = null);
                          unawaited(
                            widget.contentFilter
                                .setMinDurationSeconds(v.round()),
                          );
                        },
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '最低播放量',
                          style: OmniSettingsTypography.subtitleStyle(context),
                        ),
                        Text(
                          '${_draftMinViews ?? rules.minViewCount}',
                          style: OmniSettingsTypography.subtitleStyle(context),
                        ),
                      ],
                    ),
                    SelectionContainer.disabled(
                      child: Slider(
                        key: const Key('filter_min_views_slider'),
                        value: (_draftMinViews ?? rules.minViewCount)
                            .clamp(100, 10000)
                            .toDouble(),
                        min: 100,
                        max: 10000,
                        divisions: 99,
                        onChanged: (v) =>
                            setState(() => _draftMinViews = v.round()),
                        onChangeEnd: (v) {
                          setState(() => _draftMinViews = null);
                          unawaited(
                            widget.contentFilter.setMinViewCount(v.round()),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            SwitchListTile(
              key: const Key('filter_comment_ads_switch'),
              title: Text(
                '净化评论区带货与抽奖词',
                style: OmniSettingsTypography.titleStyle(context),
              ),
              value: rules.filterCommentAds,
              onChanged: (v) =>
                  unawaited(widget.contentFilter.setFilterCommentAds(v)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OmniSettingsSectionCard(
          title: '屏蔽 UP 主与关键词',
          iconSvg: 'ui/blocked_line',
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (rules.blockedUpMids.isNotEmpty) ...[
                    Text(
                      '已屏蔽 UP 主',
                      style: OmniSettingsTypography.subtitleStyle(context),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final mid in rules.blockedUpMids)
                          InputChip(
                            label: Text(
                              rules.blockedUpNames[mid]?.isNotEmpty == true
                                  ? '${rules.blockedUpNames[mid]} ($mid)'
                                  : 'UID: $mid',
                            ),
                            onDeleted: () => unawaited(
                              widget.contentFilter.unblockUp(mid),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('filter_uid_input'),
                          controller: _uidInputController,
                          keyboardType: TextInputType.number,
                          onSubmitted: (_) => unawaited(_addBlockedUid()),
                          style: const TextStyle(fontSize: 13),
                          decoration: const InputDecoration(
                            hintText: '输入 UP 主 UID...',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        key: const Key('filter_uid_add_btn'),
                        onPressed: () => unawaited(_addBlockedUid()),
                        child: const Text('屏蔽 UID'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '关键词与正则表达式过滤',
                    style: OmniSettingsTypography.subtitleStyle(context),
                  ),
                  const SizedBox(height: 8),
                  if (filteredKeywords.isEmpty)
                    Text(
                      '暂无自定义关键词，在下方输入框添加（支持 /正则/i）',
                      style: OmniSettingsTypography.subtitleStyle(context),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final kw in filteredKeywords)
                          InputChip(
                            label: Text(kw),
                            onDeleted: () => unawaited(
                              widget.contentFilter.removeKeyword(kw),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('filter_keyword_input'),
                          controller: _keywordInputController,
                          onSubmitted: (_) => unawaited(_addKeywordRule()),
                          style: const TextStyle(fontSize: 13),
                          decoration: const InputDecoration(
                            hintText: '输入关键词或正则表达式...',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        key: const Key('filter_keyword_add_btn'),
                        onPressed: () => unawaited(_addKeywordRule()),
                        child: const Text('添加'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _buildSubscriptionsCard(context),
        if (!fullWidth) ...[
          const SizedBox(height: 12),
          _buildRecordsPanel(context, theme),
        ],
      ],
    );
  }

  Widget _buildSubscriptionsCard(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final allSubs = widget.contentFilter.rules.subscriptions;
    final enabledCount = allSubs.where((s) => s.enabled).length;
    final filteredSubs = allSubs.where((s) {
      if (_searchQuery.isEmpty) return true;
      return s.name.toLowerCase().contains(_searchQuery) ||
          s.url.toLowerCase().contains(_searchQuery);
    }).toList(growable: false);

    return OmniSettingsSectionCard(
      title: '远程过滤规则订阅',
      iconSvg: 'ui/chain_link_line',
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '已启用 $enabledCount / ${allSubs.length} 个订阅 · 共生效 ${widget.contentFilter.effectiveSubscribedRuleCount} 条规则',
                    style: OmniSettingsTypography.subtitleStyle(context),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('filter_sub_refresh_all_btn'),
                        onPressed: allSubs.isEmpty ||
                                widget.contentFilter.isAnySubscriptionRefreshing
                            ? null
                            : () => unawaited(_refreshAllSubscriptions()),
                        icon: BiliSvg(
                          'ui/arrow_refresh_line',
                          size: 14,
                          color: allSubs.isEmpty
                              ? theme.disabledColor
                              : accent,
                        ),
                        label: const Text('更新全部'),
                      ),
                      FilledButton.icon(
                        key: const Key('filter_sub_add_btn'),
                        onPressed: () =>
                            unawaited(_openAddSubscriptionDialog()),
                        icon: BiliSvg(
                          'ui/plus_add_line',
                          size: 14,
                          color: theme.colorScheme.onPrimary,
                        ),
                        label: const Text('添加订阅'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (filteredSubs.isEmpty)
                Text(
                  allSubs.isEmpty
                      ? '暂无远程订阅，可添加 JSON 或文本规则列表（支持 #/! 注释、uid:、bvid:、/正则/i），自动周期同步且不覆盖本地规则'
                      : '没有匹配的远程订阅',
                  style: OmniSettingsTypography.subtitleStyle(context),
                )
              else
                Column(
                  children: [
                    for (var i = 0; i < filteredSubs.length; i++) ...[
                      _buildSubscriptionItemRow(
                        context,
                        sub: filteredSubs[i],
                        accent: accent,
                      ),
                      if (i + 1 < filteredSubs.length) const SizedBox(height: 8),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSubscriptionItemRow(
    BuildContext context, {
    required OmniFilterSubscription sub,
    required Color accent,
  }) {
    final theme = Theme.of(context);
    final isRefreshing = widget.contentFilter.isSubscriptionRefreshing(sub.id);

    return Container(
      key: Key('filter_sub_item_${sub.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: OmniThemeTokens.hairlineColor(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      sub.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OmniSettingsTypography.titleStyle(context),
                    ),
                    _buildSmallPill(
                      context,
                      label: '${sub.ruleCount} 条规则',
                      color: accent,
                    ),
                    _buildSmallPill(
                      context,
                      label: sub.autoUpdateHours == 0
                          ? '仅手动'
                          : '每 ${sub.autoUpdateHours}h',
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  sub.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OmniSettingsTypography.subtitleStyle(context),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (isRefreshing) ...[
                      BiliSvg(
                        'ui/arrow_refresh_line',
                        size: 13,
                        color: accent,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '正在拉取更新...',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: accent),
                        ),
                      ),
                    ] else if (sub.lastError.isNotEmpty) ...[
                      BiliSvg(
                        'ui/warning_report_circle_line',
                        size: 13,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          sub.lastError,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                    ] else if (sub.lastUpdatedMs > 0) ...[
                      BiliSvg(
                        'ui/checkmark_circle_line',
                        size: 13,
                        color: accent,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '已同步 · ${_formatSubTime(sub.lastUpdatedMs)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OmniSettingsTypography.subtitleStyle(context),
                        ),
                      ),
                    ] else
                      Expanded(
                        child: Text(
                          '尚未拉取',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OmniSettingsTypography.subtitleStyle(context),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Switch(
                key: Key('filter_sub_toggle_${sub.id}'),
                value: sub.enabled,
                onChanged: (v) => unawaited(
                  widget.contentFilter.setSubscriptionEnabled(sub.id, v),
                ),
              ),
              IconButton(
                key: Key('filter_sub_refresh_${sub.id}'),
                tooltip: '立即更新',
                visualDensity: VisualDensity.compact,
                onPressed: isRefreshing
                    ? null
                    : () => unawaited(_refreshSingleSubscription(sub.id)),
                icon: BiliSvg(
                  'ui/arrow_refresh_line',
                  size: 16,
                  color: isRefreshing
                      ? theme.disabledColor
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              IconButton(
                key: Key('filter_sub_delete_${sub.id}'),
                tooltip: '删除订阅',
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    unawaited(widget.contentFilter.removeSubscription(sub.id)),
                icon: BiliSvg(
                  'ui/trash_delete_line',
                  size: 16,
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSmallPill(
    BuildContext context, {
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildRecordsPanel(BuildContext context, ThemeData theme) {
    final records = widget.contentFilter.rules.recentRecords;
    return OmniSettingsSectionCard(
      title: '最近快捷屏蔽记录',
      iconSvg: 'ui/arrow_undo_line',
      children: [
        if (records.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: OmniStateView(
              biliSvgName: 'ui/arrow_undo_line',
              title: '暂无屏蔽记录',
              subtitle: '在视频卡片右上角 ⋮ 菜单点击屏蔽后，可随时在此一键撤销',
            ),
          )
        else
          for (final rec in records.take(8))
            ListTile(
              title: Text(
                rec.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OmniSettingsTypography.titleStyle(context),
              ),
              subtitle: Text(
                rec.reason,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OmniSettingsTypography.subtitleStyle(context),
              ),
              trailing: TextButton(
                onPressed: () =>
                    unawaited(widget.contentFilter.undoRecord(rec.id)),
                child: const Text('撤销'),
              ),
            ),
      ],
    );
  }
}

class _AddSubscriptionDialog extends StatefulWidget {
  final ContentFilterEngine contentFilter;

  const _AddSubscriptionDialog({required this.contentFilter});

  @override
  State<_AddSubscriptionDialog> createState() => _AddSubscriptionDialogState();
}

class _AddSubscriptionDialogState extends State<_AddSubscriptionDialog> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  int _autoUpdateHours = 24;
  String? _urlError;

  @override
  void dispose() {
    _urlController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final rawUrl = _urlController.text.trim();
    if (OmniFilterRuleParser.validateSubscriptionUrl(rawUrl) == null) {
      setState(() => _urlError = '请输入有效的 http:// 或 https:// 订阅地址');
      return;
    }
    final sub = await widget.contentFilter.addSubscription(
      url: rawUrl,
      name: _nameController.text.trim(),
      autoUpdateHours: _autoUpdateHours,
    );
    if (sub == null) {
      if (mounted) {
        setState(() => _urlError = '该订阅地址已存在');
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop(sub);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const intervals = <(int, String)>[
      (0, '仅手动'),
      (12, '12 小时'),
      (24, '24 小时'),
      (168, '7 天'),
    ];
    return AlertDialog(
      title: const Text('添加远程过滤规则订阅'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const Key('filter_sub_url_input'),
                controller: _urlController,
                onChanged: (_) {
                  if (_urlError != null) {
                    setState(() => _urlError = null);
                  }
                },
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  labelText: '订阅地址 (HTTP / HTTPS)',
                  hintText: 'https://example.com/bilibili-rules.txt',
                  errorText: _urlError,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('filter_sub_name_input'),
                controller: _nameController,
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(
                  labelText: '订阅名称（可选）',
                  hintText: '留空将自动从规则 Title 或链接识别',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '自动更新周期',
                style: OmniSettingsTypography.subtitleStyle(context),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final item in intervals)
                    ChoiceChip(
                      label: Text(item.$2),
                      selected: _autoUpdateHours == item.$1,
                      onSelected: (_) =>
                          setState(() => _autoUpdateHours = item.$1),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '支持 Omnibili JSON 或文本列表（! / # 注释、uid:12345、bvid:BV...、/正则/i、普通关键词），自动合并且不覆盖本地规则。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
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
          key: const Key('filter_sub_submit_btn'),
          onPressed: () => unawaited(_submit()),
          child: const Text('添加并更新'),
        ),
      ],
    );
  }
}
