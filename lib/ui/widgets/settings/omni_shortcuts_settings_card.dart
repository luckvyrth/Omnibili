import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/player_shortcuts.dart';
import '../../../core/state/app_controller.dart';
import '../../theme/omni_theme.dart';
import '../bili_icons.dart';
import '../glass/omni_glass.dart';
import '../omni_window_chrome.dart';

/// Opens the interactive key-capture dialog to rebind, disable, or reset [action].
Future<void> showOmniShortcutCaptureDialog(
  BuildContext context, {
  required OmniPlayerShortcutAction action,
  required OmniPlayerShortcuts shortcuts,
  required ValueChanged<OmniPlayerShortcuts> onChanged,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ShortcutCaptureDialog(
      action: action,
      shortcuts: shortcuts,
      onChanged: onChanged,
    ),
  );
}

class _ShortcutCaptureDialog extends StatefulWidget {
  final OmniPlayerShortcutAction action;
  final OmniPlayerShortcuts shortcuts;
  final ValueChanged<OmniPlayerShortcuts> onChanged;

  const _ShortcutCaptureDialog({
    required this.action,
    required this.shortcuts,
    required this.onChanged,
  });

  @override
  State<_ShortcutCaptureDialog> createState() => _ShortcutCaptureDialogState();
}

class _ShortcutCaptureDialogState extends State<_ShortcutCaptureDialog> {
  final FocusNode _captureFocusNode = FocusNode();
  OmniKeyBinding? _captured;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    OmniPlayerShortcuts.isCapturingShortcut = true;
  }

  @override
  void dispose() {
    OmniPlayerShortcuts.isCapturingShortcut = false;
    _captureFocusNode.dispose();
    super.dispose();
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    final hw = HardwareKeyboard.instance;
    final candidate = OmniKeyBinding.fromLogical(
      event.logicalKey,
      ctrl: hw.isControlPressed,
      shift: hw.isShiftPressed,
      alt: hw.isAltPressed,
    );
    final err = validateShortcutBinding(candidate);
    setState(() {
      if (err != null) {
        _validationError = err;
        _captured = null;
      } else {
        _validationError = null;
        _captured = candidate;
      }
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = math.min(420.0, math.max(260.0, viewport.width - 80.0));
    final current = widget.shortcuts.bindingFor(widget.action);
    final currentLabel = current?.formatLabel() ?? '已禁用';
    final conflict = _captured == null
        ? null
        : widget.shortcuts.findConflict(widget.action, _captured!);

    return AlertDialog(
      key: const Key('omni_shortcut_capture_dialog'),
      scrollable: true,
      title: Row(
        children: [
          BiliSvg('ui/keyboard_line', size: 20, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(child: Text('自定义「${widget.action.label}」')),
        ],
      ),
      content: SizedBox(
        width: dialogWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '请按下新的单键或组合键（Esc 取消）',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Focus(
              focusNode: _captureFocusNode,
              autofocus: true,
              onKeyEvent: _onKeyEvent,
              child: GestureDetector(
                onTap: () => _captureFocusNode.requestFocus(),
                child: Container(
                  key: const Key('shortcut_capture_box'),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      width: 1.5,
                      color: _validationError != null
                          ? cs.error
                          : cs.primary,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _captured != null
                        ? _captured!.formatLabel()
                        : '当前：$currentLabel（等待按键…）',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ),
            ),
            if (_validationError != null) ...[
              const SizedBox(height: 10),
              Text(
                _validationError!,
                style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
              ),
            ] else if (conflict != null) ...[
              const SizedBox(height: 10),
              Text(
                '该按键已分配给「${conflict.label}」，保存后将自动互换键位',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.primary),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('shortcut_capture_disable_btn'),
          onPressed: () {
            widget.onChanged(widget.shortcuts.withDisabled(widget.action));
            Navigator.of(context).pop();
          },
          child: const Text('禁用'),
        ),
        if (widget.shortcuts.isCustomized(widget.action))
          TextButton(
            key: const Key('shortcut_capture_reset_btn'),
            onPressed: () {
              widget.onChanged(widget.shortcuts.resetAction(widget.action));
              Navigator.of(context).pop();
            },
            child: const Text('恢复默认'),
          ),
        TextButton(
          key: const Key('shortcut_capture_cancel_btn'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('shortcut_capture_save_btn'),
          onPressed: _captured != null && _validationError == null
              ? () {
                  widget.onChanged(
                    widget.shortcuts.withBinding(widget.action, _captured!),
                  );
                  Navigator.of(context).pop();
                }
              : null,
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// Interactive player shortcuts customizer card in SettingsPage.
class OmniShortcutsSettingsCard extends StatefulWidget {
  final AppController app;

  const OmniShortcutsSettingsCard({
    super.key,
    required this.app,
  });

  @override
  State<OmniShortcutsSettingsCard> createState() =>
      _OmniShortcutsSettingsCardState();
}

class _OmniShortcutsSettingsCardState extends State<OmniShortcutsSettingsCard> {
  final ValueNotifier<OmniShortcutCategory?> _selectedCategory =
      ValueNotifier<OmniShortcutCategory?>(null);

  @override
  void dispose() {
    _selectedCategory.dispose();
    super.dispose();
  }

  Future<void> _exportShortcuts(OmniPlayerShortcuts shortcuts) async {
    await Clipboard.setData(ClipboardData(text: shortcuts.exportText()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已复制快捷键配置到剪贴板')),
    );
  }

  Future<void> _openImportDialog() async {
    final controller = TextEditingController();
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          key: const Key('omni_shortcuts_import_dialog'),
          scrollable: true,
          title: const Text('导入快捷键配置'),
          content: SizedBox(
            width: math.min(
              440.0,
              math.max(260.0, MediaQuery.sizeOf(ctx).width - 80.0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '请粘贴由「导出键位」生成的配置文本（${OmniPlayerShortcuts.exportPrefix}...）',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('shortcuts_import_input'),
                  controller: controller,
                  maxLines: 4,
                  style: const TextStyle(fontSize: 12),
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: '${OmniPlayerShortcuts.exportPrefix}{...}',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final data = await Clipboard.getData(Clipboard.kTextPlain);
                if (data?.text != null) {
                  controller.text = data!.text!;
                }
              },
              child: const Text('粘贴剪贴板'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('shortcuts_import_confirm_btn'),
              onPressed: () {
                final imported =
                    OmniPlayerShortcuts.importText(controller.text);
                if (imported == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('快捷键配置格式无效')),
                  );
                  return;
                }
                unawaited(widget.app.setPlayerShortcuts(imported));
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已导入快捷键配置')),
                );
              },
              child: const Text('导入'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = cs.primary;
    final shortcuts = widget.app.playerShortcuts;
    final activePreset = OmniShortcutPreset.fromId(shortcuts.presetId);
    final badgeLabel = activePreset?.label ?? '自定义';

    return RepaintBoundary(
      child: SelectionContainer.disabled(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BiliSvg('ui/keyboard_line', size: 18, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '播放器快捷键自定义',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    key: const Key('settings_shortcuts_reset_btn'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: shortcuts.isDefault
                        ? null
                        : () => unawaited(widget.app.resetPlayerShortcuts()),
                    child: const Text('恢复默认', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in OmniShortcutPreset.values)
                    ChoiceChip(
                      key: Key('shortcut_preset_${p.id}'),
                      label: Text(p.label),
                      selected: shortcuts.presetId == p.id,
                      showCheckmark: false,
                      onSelected: (_) =>
                          unawaited(widget.app.applyShortcutPreset(p)),
                    ),
                ],
              ),
              if (activePreset != null) ...[
                const SizedBox(height: 6),
                Text(
                  activePreset.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              ValueListenableBuilder<OmniShortcutCategory?>(
                valueListenable: _selectedCategory,
                builder: (context, category, _) {
                  final visibleActions = category == null
                      ? OmniPlayerShortcutAction.values
                      : OmniPlayerShortcutAction.values
                          .where((a) => a.category == category)
                          .toList();

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            key: const Key('shortcut_cat_all'),
                            label: const Text('全部'),
                            selected: category == null,
                            showCheckmark: false,
                            onSelected: (_) => _selectedCategory.value = null,
                          ),
                          for (final cat in OmniShortcutCategory.values)
                            ChoiceChip(
                              key: Key('shortcut_cat_${cat.name}'),
                              label: Text(cat.label),
                              selected: category == cat,
                              showCheckmark: false,
                              onSelected: (_) => _selectedCategory.value = cat,
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: OmniThemeTokens.hairlineColor(context),
                          ),
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < visibleActions.length; i++) ...[
                              _buildShortcutRow(
                                context,
                                action: visibleActions[i],
                                shortcuts: shortcuts,
                              ),
                              if (i < visibleActions.length - 1)
                                Divider(
                                  height: 1,
                                  indent: 14,
                                  endIndent: 14,
                                  color: OmniThemeTokens.hairlineColor(context),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton(
                    key: const Key('settings_shortcuts_export_btn'),
                    onPressed: () => unawaited(_exportShortcuts(shortcuts)),
                    child: const Text('导出键位'),
                  ),
                  OutlinedButton(
                    key: const Key('settings_shortcuts_import_btn'),
                    onPressed: () => unawaited(_openImportDialog()),
                    child: const Text('导入键位'),
                  ),
                  Text(
                    '系统保留键：Esc（退出全屏或返回）· 鼠标滚轮（调节音量）',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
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

  Widget _buildShortcutRow(
    BuildContext context, {
    required OmniPlayerShortcutAction action,
    required OmniPlayerShortcuts shortcuts,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final binding = shortcuts.bindingFor(action);
    final customized = shortcuts.isCustomized(action);

    return InkWell(
      key: Key('shortcut_row_${action.storageId}'),
      borderRadius: BorderRadius.circular(10),
      onTap: () => unawaited(
        showOmniShortcutCaptureDialog(
          context,
          action: action,
          shortcuts: shortcuts,
          onChanged: (updated) =>
              unawaited(widget.app.setPlayerShortcuts(updated)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                action.label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (customized) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '自定义',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: cs.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: binding != null
                    ? cs.surfaceContainerHighest
                    : cs.surfaceContainer,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: customized
                      ? cs.primary.withValues(alpha: 0.55)
                      : cs.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Text(
                binding?.formatLabel() ?? '已禁用',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: binding != null ? cs.onSurface : cs.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dedicated secondary settings page for editing player keyboard shortcuts.
class OmniShortcutsSettingsPage extends StatelessWidget {
  final AppController app;

  const OmniShortcutsSettingsPage({
    super.key,
    required this.app,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      key: const Key('omni_shortcuts_subpage'),
      backgroundColor: Colors.transparent,
      body: OmniAmbientBackdrop(
        subtle: true,
        child: Column(
          children: [
            OmniWindowTitleBar(
              useGlass: true,
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              borderRadius: BorderRadius.circular(14),
              boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
              leading: OmniBackButton(
                key: const Key('shortcuts_subpage_back_btn'),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              center: Text(
                '播放器快捷键',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 780),
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      ListenableBuilder(
                        listenable: app,
                        builder: (_, _) => OmniShortcutsSettingsCard(app: app),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
