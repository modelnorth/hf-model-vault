import 'package:flutter/material.dart';
import '../main.dart';
import '../models/hf_models.dart';
import '../services/download_manager.dart';

class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key, required this.downloadManager});

  final DownloadManager downloadManager;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: downloadManager,
      builder: (context, _) {
        final tasks = downloadManager.tasks;
        final hasCompleted = tasks.any((t) => t.status == DownloadStatus.completed);
        final downloadingTasks = tasks.where((t) => t.status == DownloadStatus.downloading).toList();
        final totalSpeed = downloadManager.totalBytesPerSecond;

        // Group tasks by repoId preserving order of most recent appearance.
        final grouped = <String, List<DownloadTask>>{};
        for (final t in tasks) {
          grouped.putIfAbsent(t.repoId, () => []).add(t);
        }
        final repoIds = grouped.keys.toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text('Download Queue'),
            actions: [
              if (hasCompleted)
                TextButton(
                  onPressed: downloadManager.clearCompleted,
                  child: const Text('Clear Done', style: TextStyle(color: HfVaultApp.accent)),
                ),
            ],
          ),
          body: tasks.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.folder_zip_outlined, size: 42, color: HfVaultApp.textMuted),
                        const SizedBox(height: 12),
                        Text(
                          'No downloads queued yet.\nFiles save to ${downloadManager.rootDir}/',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: HfVaultApp.textMuted, fontSize: 13.5),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    if (downloadingTasks.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: HfVaultApp.accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: HfVaultApp.accent.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.speed_rounded, color: HfVaultApp.accent, size: 20),
                            const SizedBox(width: 10),
                            Text(
                              formatSpeed(totalSpeed),
                              style: const TextStyle(
                                color: HfVaultApp.accent,
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${downloadingTasks.length} active · ${repoIds.length} model(s)',
                              style: const TextStyle(color: HfVaultApp.textPrimary, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        itemCount: repoIds.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final repoId = repoIds[i];
                          return _RepoProcessCard(
                            repoId: repoId,
                            tasks: grouped[repoId]!,
                            manager: downloadManager,
                            onTap: () => _openRepoFilesSheet(context, repoId),
                          );
                        },
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  void _openRepoFilesSheet(BuildContext context, String repoId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HfVaultApp.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (context, scrollController) => ListenableBuilder(
          listenable: downloadManager,
          builder: (context, _) {
            final repoTasks = downloadManager.tasks.where((t) => t.repoId == repoId).toList();
            final done = repoTasks.where((t) => t.status == DownloadStatus.completed).length;
            return Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: HfVaultApp.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              repoId,
                              style: const TextStyle(
                                color: HfVaultApp.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$done / ${repoTasks.length} files completed',
                              style: const TextStyle(color: HfVaultApp.textMuted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      if (done == repoTasks.length && repoTasks.isNotEmpty)
                        TextButton.icon(
                          onPressed: downloadManager.isArchivingRepo(repoId)
                              ? null
                              : () async {
                                  final messenger = ScaffoldMessenger.of(context);
                                  try {
                                    final zipPath = await downloadManager.archiveRepoToZip(repoId);
                                    messenger.showSnackBar(
                                      SnackBar(content: Text('Packed ZIP64: $zipPath')),
                                    );
                                  } catch (e) {
                                    messenger.showSnackBar(
                                      SnackBar(content: Text('Archive failed: $e')),
                                    );
                                  }
                                },
                          icon: Icon(
                            downloadManager.isArchivingRepo(repoId)
                                ? Icons.hourglass_top_rounded
                                : Icons.archive_outlined,
                            size: 16,
                            color: HfVaultApp.accent,
                          ),
                          label: Text(
                            downloadManager.isArchivingRepo(repoId) ? 'Packing...' : 'Pack .zip',
                            style: const TextStyle(color: HfVaultApp.accent, fontSize: 12),
                          ),
                        ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: HfVaultApp.border),
                Expanded(
                  child: ListView.separated(
                    controller: scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: repoTasks.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) => _FileTaskCard(
                      task: repoTasks[idx],
                      manager: downloadManager,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RepoProcessCard extends StatelessWidget {
  const _RepoProcessCard({
    required this.repoId,
    required this.tasks,
    required this.manager,
    required this.onTap,
  });

  final String repoId;
  final List<DownloadTask> tasks;
  final DownloadManager manager;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final totalBytes = tasks.fold<int>(0, (s, t) => s + t.totalBytes);
    final downloadedBytes = tasks.fold<int>(0, (s, t) => s + t.downloadedBytes);
    final completedCount = tasks.where((t) => t.status == DownloadStatus.completed).length;
    final activeSpeed = tasks
        .where((t) => t.status == DownloadStatus.downloading)
        .fold<double>(0, (s, t) => s + t.bytesPerSecond);

    final isDownloading = tasks.any((t) => t.status == DownloadStatus.downloading);
    final isQueued = tasks.any((t) => t.status == DownloadStatus.queued);
    final isFailed = tasks.any((t) => t.status == DownloadStatus.failed);
    final isPaused = tasks.any((t) => t.status == DownloadStatus.paused);
    final allDone = completedCount == tasks.length;

    final DownloadStatus aggStatus;
    if (isDownloading) {
      aggStatus = DownloadStatus.downloading;
    } else if (isQueued) {
      aggStatus = DownloadStatus.queued;
    } else if (isFailed) {
      aggStatus = DownloadStatus.failed;
    } else if (isPaused) {
      aggStatus = DownloadStatus.paused;
    } else if (allDone) {
      aggStatus = DownloadStatus.completed;
    } else {
      aggStatus = DownloadStatus.paused;
    }

    final statusColor = switch (aggStatus) {
      DownloadStatus.completed => const Color(0xFF4ADE80),
      DownloadStatus.downloading => HfVaultApp.accent,
      DownloadStatus.failed => const Color(0xFFF87171),
      DownloadStatus.paused => HfVaultApp.textMuted,
      DownloadStatus.queued => const Color(0xFF60A5FA),
      DownloadStatus.cancelled => HfVaultApp.textMuted,
    };

    final progress = totalBytes > 0
        ? (downloadedBytes / totalBytes).clamp(0.0, 1.0)
        : (allDone ? 1.0 : 0.0);
    final remaining = (totalBytes - downloadedBytes).clamp(0, totalBytes);
    final eta = isDownloading ? ' · ETA ${formatEta(remaining, activeSpeed)}' : '';

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: HfVaultApp.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDownloading ? HfVaultApp.accent.withValues(alpha: 0.45) : HfVaultApp.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    repoId,
                    style: const TextStyle(
                      color: HfVaultApp.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    aggStatus.name.toUpperCase(),
                    style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '$completedCount / ${tasks.length} files · Tap to inspect files',
              style: const TextStyle(color: HfVaultApp.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: HfVaultApp.surfaceHigh,
                valueColor: AlwaysStoppedAnimation<Color>(statusColor),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isDownloading
                        ? '${formatBytes(downloadedBytes)} / ${formatBytes(totalBytes)} · ${formatSpeed(activeSpeed)}$eta'
                        : '${formatBytes(downloadedBytes)} / ${formatBytes(totalBytes)}',
                    style: const TextStyle(
                      color: HfVaultApp.textMuted,
                      fontSize: 11.5,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                if (isDownloading || isQueued)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.pause_rounded, size: 20),
                    onPressed: () => manager.pauseRepo(repoId),
                  )
                else if (isPaused || isFailed)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.play_arrow_rounded, size: 20, color: HfVaultApp.accent),
                    onPressed: () => manager.resumeRepo(repoId),
                  ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 19, color: HfVaultApp.textMuted),
                  onPressed: () => manager.removeRepo(repoId),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FileTaskCard extends StatelessWidget {
  const _FileTaskCard({required this.task, required this.manager});

  final DownloadTask task;
  final DownloadManager manager;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (task.status) {
      DownloadStatus.completed => const Color(0xFF4ADE80),
      DownloadStatus.downloading => HfVaultApp.accent,
      DownloadStatus.failed => const Color(0xFFF87171),
      DownloadStatus.paused => HfVaultApp.textMuted,
      DownloadStatus.queued => const Color(0xFF60A5FA),
      DownloadStatus.cancelled => HfVaultApp.textMuted,
    };

    final remaining = (task.totalBytes - task.downloadedBytes).clamp(0, task.totalBytes);
    final eta = task.status == DownloadStatus.downloading
        ? ' · ETA ${formatEta(remaining, task.bytesPerSecond)}'
        : '';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: HfVaultApp.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: HfVaultApp.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.filePath,
                  style: const TextStyle(
                    color: HfVaultApp.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  task.status.name.toUpperCase(),
                  style: TextStyle(color: statusColor, fontSize: 9.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: task.progress,
              minHeight: 4,
              backgroundColor: HfVaultApp.surfaceHigh,
              valueColor: AlwaysStoppedAnimation<Color>(statusColor),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  task.status == DownloadStatus.downloading
                      ? '${formatBytes(task.downloadedBytes)} / ${formatBytes(task.totalBytes)} · ${formatSpeed(task.bytesPerSecond)}$eta'
                      : '${formatBytes(task.downloadedBytes)} / ${formatBytes(task.totalBytes)}',
                  style: const TextStyle(
                    color: HfVaultApp.textMuted,
                    fontSize: 11,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
              if (task.status == DownloadStatus.downloading || task.status == DownloadStatus.queued)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.pause_rounded, size: 18),
                  onPressed: () => manager.pauseTask(task.id),
                )
              else if (task.status == DownloadStatus.paused || task.status == DownloadStatus.failed)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.play_arrow_rounded, size: 18, color: HfVaultApp.accent),
                  onPressed: () => manager.resumeTask(task.id),
                ),
            ],
          ),
          if (task.errorMessage != null)
            Text(
              task.errorMessage!,
              style: const TextStyle(color: Color(0xFFF87171), fontSize: 11),
            ),
        ],
      ),
    );
  }
}
