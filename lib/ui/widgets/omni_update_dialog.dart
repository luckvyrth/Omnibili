import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/desktop/update_checker.dart';
import '../../core/state/app_controller.dart';
import 'bili_icons.dart';

/// Displays the Omnibili update details dialog with release notes and actions.
Future<void> showOmniUpdateDialog(
  BuildContext context, {
  required OmniUpdateInfo info,
  AppController? appController,
  bool allowDismissVersion = false,
  Future<bool> Function(String url)? onOpenUrl,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => _OmniUpdateDialog(
      info: info,
      appController: appController,
      allowDismissVersion: allowDismissVersion,
      onOpenUrl: onOpenUrl,
    ),
  );
}

class _OmniUpdateDialog extends StatelessWidget {
  final OmniUpdateInfo info;
  final AppController? appController;
  final bool allowDismissVersion;
  final Future<bool> Function(String url)? onOpenUrl;

  const _OmniUpdateDialog({
    required this.info,
    this.appController,
    required this.allowDismissVersion,
    this.onOpenUrl,
  });

  Future<void> _copyUrl(BuildContext context) async {
    if (info.releaseUrl.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: info.releaseUrl));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已复制发布页链接')),
    );
  }

  Future<void> _openReleaseUrl(BuildContext context) async {
    final url = info.releaseUrl.trim();
    if (url.isEmpty) return;
    var opened = false;
    if (onOpenUrl != null) {
      opened = await onOpenUrl!(url);
    } else {
      final uri = Uri.tryParse(url);
      if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
        try {
          if (Platform.isWindows) {
            await Process.start(
              'rundll32',
              <String>['url.dll,FileProtocolHandler', url],
              runInShell: false,
            );
            opened = true;
          } else if (Platform.isMacOS) {
            await Process.start('open', <String>[url]);
            opened = true;
          } else if (Platform.isLinux) {
            await Process.start('xdg-open', <String>[url]);
            opened = true;
          }
        } catch (_) {
          opened = false;
        }
      }
    }
    if (!context.mounted) return;
    if (!opened) {
      await _copyUrl(context);
    }
    if (context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = math.min(460.0, math.max(260.0, viewport.width - 96.0));
    final notesMaxHeight = math.min(
      240.0,
      math.max(88.0, viewport.height * 0.30),
    );
    final notesText = info.notes.trim().isNotEmpty
        ? info.notes.trim()
        : '暂无详细更新日志，可前往发布页查看完整变更。';

    return AlertDialog(
      key: const Key('omni_update_dialog'),
      scrollable: true,
      title: Row(
        children: [
          BiliSvg(
            'ui/arrow_download_down_line',
            size: 22,
            color: cs.primary,
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('发现新版本'),
          ),
        ],
      ),
      content: SizedBox(
        width: dialogWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'v${OmniUpdateChecker.currentVersion} → ${info.latestVersion}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: cs.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '更新日志',
              style: theme.textTheme.labelLarge?.copyWith(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: notesMaxHeight),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    notesText,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (allowDismissVersion && appController != null)
          TextButton(
            key: const Key('omni_update_dismiss_version_btn'),
            onPressed: () {
              unawaited(
                appController!.setDismissedUpdateVersion(info.latestVersion),
              );
              Navigator.of(context).pop();
            },
            child: const Text('忽略此版本'),
          ),
        if (info.releaseUrl.isNotEmpty)
          OutlinedButton(
            key: const Key('omni_update_copy_url_btn'),
            onPressed: () => unawaited(_copyUrl(context)),
            child: const Text('复制链接'),
          ),
        if (info.releaseUrl.isNotEmpty)
          FilledButton(
            key: const Key('omni_update_open_url_btn'),
            onPressed: () => unawaited(_openReleaseUrl(context)),
            child: const Text('前往下载'),
          ),
        TextButton(
          key: const Key('omni_update_close_btn'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('稍后再说'),
        ),
      ],
    );
  }
}
