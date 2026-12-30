import 'dart:io';
import 'package:flutter/material.dart';
import '../../../../domain/models/download_job.dart';
import '../../../core/app_strings.dart';
import '../view_models/downloader_view_model.dart';

class QueueTab extends StatelessWidget {
  const QueueTab({
    super.key,
    required this.viewModel,
    required this.strings,
  });

  final DownloaderViewModel viewModel;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final jobs = viewModel.jobs;

    if (jobs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_download_outlined,
                size: 56,
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 12),
              Text(
                strings.emptyQueue,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${strings.navQueue} (${jobs.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              TextButton.icon(
                onPressed: viewModel.clearFinishedJobs,
                icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                label: Text(strings.clearCompleted),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: jobs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final job = jobs[index];
              return _JobCard(
                job: job,
                strings: strings,
                onCancel: () => viewModel.cancelJob(job),
                onRetry: () => viewModel.retryJob(job),
                onOpen: () => viewModel.openJobFileOrFolder(job),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({
    required this.job,
    required this.strings,
    required this.onCancel,
    required this.onRetry,
    required this.onOpen,
  });

  final DownloadJob job;
  final AppStrings strings;
  final VoidCallback onCancel;
  final VoidCallback onRetry;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDone = job.status == DownloadStatus.completed;
    final isErr = job.status == DownloadStatus.error;
    final pct = isDone ? 100.0 : job.percent.clamp(0.0, 100.0);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  job.kind == DownloadKind.directFile
                      ? Icons.insert_drive_file_rounded
                      : Icons.movie_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    job.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    job.kind == DownloadKind.directFile
                        ? 'FILE'
                        : (job.format == 'mp3' || job.format == 'm4a')
                            ? job.format.toUpperCase()
                            : (job.quality == 'best'
                                ? 'BEST'
                                : '${job.quality}p'),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
            if (job.isActive || isDone) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: (job.status == DownloadStatus.starting && pct == 0)
                      ? null
                      : pct / 100.0,
                  minHeight: 6,
                  color: isDone ? Colors.green : theme.colorScheme.primary,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _statusText(job),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDone
                          ? Colors.green
                          : isErr
                              ? theme.colorScheme.error
                              : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (job.isActive)
                  TextButton(
                    onPressed: onCancel,
                    child: Text(strings.cancel),
                  )
                else if (isDone)
                  TextButton.icon(
                    onPressed: onOpen,
                    icon: const Icon(Icons.folder_open_rounded, size: 18),
                    label: Text(
                      Platform.isWindows
                          ? strings.openFolder
                          : strings.openFile,
                    ),
                  )
                else
                  TextButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(strings.retry),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _statusText(DownloadJob job) {
    switch (job.status) {
      case DownloadStatus.completed:
        return strings.completed;
      case DownloadStatus.cancelled:
        return strings.cancelled;
      case DownloadStatus.error:
        return job.error.isNotEmpty ? job.error : 'Error';
      case DownloadStatus.processing:
        return strings.processing;
      case DownloadStatus.starting:
      case DownloadStatus.downloading:
        final parts = <String>['${job.percent.toStringAsFixed(0)}%'];
        if (job.speedBytesPerSec != null && job.speedBytesPerSec! > 0) {
          final mb = job.speedBytesPerSec! / (1024 * 1024);
          parts.add('${mb.toStringAsFixed(1)} MB/s');
        }
        if (job.etaSeconds != null && job.etaSeconds! > 0) {
          parts.add('${job.etaSeconds}s');
        }
        return parts.join(' • ');
    }
  }
}
