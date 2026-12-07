import 'package:flutter/material.dart';

import '../../../core/offline/offline_cache_manager.dart';
import '../../theme/omni_theme.dart';
import '../bili_icons.dart';
import '../omni_state_view.dart';

/// Offline cache queue & local playback library view inside `我的`.
class OmniOfflineLibraryView extends StatelessWidget {
  final OfflineCacheManager manager;
  final ValueChanged<OfflineCacheTask> onPlayOffline;

  const OmniOfflineLibraryView({
    super.key,
    required this.manager,
    required this.onPlayOffline,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) {
        final tasks = manager.tasks;
        if (tasks.isEmpty) {
          return const OmniStateView(
            biliSvgName: 'ui/folder_download_line',
            title: '暂无离线缓存',
            subtitle: '在视频播放页点击「离线缓存」即可下载本地视频与弹幕，支持断网播放',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          itemCount: tasks.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final t = tasks[index];
            return Container(
              key: Key('offline_task_${t.bvid}'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: OmniThemeTokens.softFillColor(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  BiliSvg(
                    t.isCompleted
                        ? 'ui/folder_download_success_line'
                        : 'ui/folder_download_line',
                    size: 24,
                    color: t.isCompleted
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${t.authorName.isNotEmpty ? '${t.authorName} · ' : ''}${t.statusText}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: t.status == OfflineTaskStatus.failed
                                ? theme.colorScheme.error
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (t.status == OfflineTaskStatus.downloading ||
                            t.status == OfflineTaskStatus.muxing) ...[
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: t.progress.clamp(0.0, 1.0),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (t.isCompleted)
                    FilledButton.icon(
                      key: Key('offline_play_${t.bvid}'),
                      icon: const BiliSvg(
                        'ui/play_fill',
                        size: 14,
                        color: Colors.white,
                      ),
                      label: const Text('离线播放'),
                      onPressed: () => onPlayOffline(t),
                    )
                  else if (t.status == OfflineTaskStatus.failed)
                    OutlinedButton(
                      key: Key('offline_retry_${t.bvid}'),
                      onPressed: () => manager.retryTask(t.id),
                      child: const Text('重试'),
                    ),
                  const SizedBox(width: 6),
                  IconButton(
                    key: Key('offline_delete_${t.bvid}'),
                    tooltip: '移除缓存',
                    icon: BiliSvg(
                      'ui/trash_delete_line',
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () =>
                        manager.removeTask(t.id, deleteFiles: true),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
