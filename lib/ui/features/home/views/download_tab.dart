import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../domain/models/download_job.dart';
import '../../../../domain/models/url_inspection.dart';
import '../../../core/app_strings.dart';
import '../view_models/downloader_view_model.dart';

class DownloadTab extends StatelessWidget {
  const DownloadTab({
    super.key,
    required this.viewModel,
    required this.urlController,
    required this.strings,
  });

  final DownloaderViewModel viewModel;
  final TextEditingController urlController;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inspection = viewModel.inspection;
    final isDirect = viewModel.detectionMode == DetectionMode.directFile ||
        (viewModel.detectionMode == DetectionMode.auto &&
            inspection?.kind == DownloadKind.directFile);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Engine warning banner on Windows if yt-dlp is missing
        if (Platform.isWindows && !viewModel.engineStatus.ready)
          Card(
            color: theme.colorScheme.errorContainer.withValues(alpha: 0.35),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          color: theme.colorScheme.error),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          strings.engineMissing,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  FilledButton(
                    onPressed: viewModel.updatingEngine
                        ? null
                        : viewModel.installOrUpdateEngine,
                    child: Text(
                      viewModel.updatingEngine
                          ? strings.updatingEngine
                          : strings.installOrUpdateEngine,
                    ),
                  ),
                ],
              ),
            ),
          ),

        const SizedBox(height: 8),

        // URL Input Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: urlController,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.url,
                  onSubmitted: (v) => viewModel.inspectUrl(v),
                  decoration: InputDecoration(
                    hintText: strings.urlHint,
                    prefixIcon: const Icon(Icons.link_rounded),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: strings.pasteBtn,
                          icon: const Icon(Icons.content_paste_rounded),
                          onPressed: () async {
                            final data =
                                await Clipboard.getData('text/plain');
                            final text = data?.text?.trim() ?? '';
                            if (text.isNotEmpty) {
                              urlController.text = text;
                              await viewModel.inspectUrl(text);
                            }
                          },
                        ),
                        if (urlController.text.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () => urlController.clear(),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SegmentedButton<DetectionMode>(
                      segments: [
                        ButtonSegment(
                          value: DetectionMode.auto,
                          label: Text(strings.modeAuto),
                        ),
                        ButtonSegment(
                          value: DetectionMode.media,
                          label: Text(strings.modeMedia),
                        ),
                        ButtonSegment(
                          value: DetectionMode.directFile,
                          label: Text(strings.modeDirect),
                        ),
                      ],
                      selected: {viewModel.detectionMode},
                      onSelectionChanged: (s) =>
                          viewModel.setDetectionMode(s.first),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: viewModel.inspecting
                          ? null
                          : () => viewModel.inspectUrl(urlController.text),
                      icon: viewModel.inspecting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.search_rounded),
                      label: Text(
                        viewModel.inspecting
                            ? strings.inspecting
                            : strings.inspectBtn,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        if (viewModel.inspectionError.isNotEmpty) ...[
          const SizedBox(height: 10),
          Card(
            color: theme.colorScheme.errorContainer.withValues(alpha: 0.3),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                viewModel.inspectionError,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          ),
        ],

        // Preview Card
        if (inspection != null) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  if (inspection.thumbnailUrl.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        inspection.thumbnailUrl,
                        width: 112,
                        height: 64,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _placeholderIcon(
                          inspection.kind,
                          theme,
                        ),
                      ),
                    )
                  else
                    _placeholderIcon(inspection.kind, theme),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          inspection.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _metaLine(inspection),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],

        const SizedBox(height: 12),

        // Format & Options Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isDirect) ...[
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                          value: 'mp4', label: Text(strings.formatMp4)),
                      ButtonSegment(
                          value: 'mp3', label: Text(strings.formatMp3)),
                      ButtonSegment(
                          value: 'm4a', label: Text(strings.formatM4a)),
                    ],
                    selected: {viewModel.selectedFormat},
                    onSelectionChanged: (s) => viewModel.setFormat(s.first),
                  ),
                  if (viewModel.selectedFormat == 'mp4') ...[
                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final qualityField = DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _validQualityValue(
                            viewModel.selectedQuality,
                            inspection?.availableQualities,
                          ),
                          decoration: InputDecoration(
                            labelText: strings.qualityLabel,
                          ),
                          items: _buildQualityItems(
                            inspection?.availableQualities,
                          ),
                          onChanged: (v) {
                            if (v != null) viewModel.setQuality(v);
                          },
                        );

                        final subtitlesField = DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: viewModel.selectedSubtitles,
                          decoration: InputDecoration(
                            labelText: strings.subtitlesLabel,
                          ),
                          items: [
                            DropdownMenuItem(
                              value: 'none',
                              child: Text(strings.subNone,
                                  overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(
                              value: 'ar',
                              child: Text(strings.subAr,
                                  overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(
                              value: 'en',
                              child: Text(strings.subEn,
                                  overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(
                              value: 'ar,en',
                              child: Text(strings.subBoth,
                                  overflow: TextOverflow.ellipsis),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) viewModel.setSubtitles(v);
                          },
                        );

                        if (constraints.maxWidth < 460) {
                          return Column(
                            children: [
                              qualityField,
                              const SizedBox(height: 10),
                              subtitlesField,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: qualityField),
                            const SizedBox(width: 12),
                            Expanded(child: subtitlesField),
                          ],
                        );
                      },
                    ),
                  ],
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.playlistLabel),
                    value: viewModel.isPlaylist,
                    onChanged: viewModel.setPlaylist,
                  ),
                ] else
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.insert_drive_file_rounded),
                    title: Text(strings.directFileReady),
                    subtitle: inspection?.suggestedFileName.isNotEmpty == true
                        ? Text(inspection!.suggestedFileName)
                        : null,
                  ),
                const Divider(),
                Row(
                  children: [
                    const Icon(Icons.folder_outlined, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings.downloadFolder,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            viewModel.resolvedOutputDir.isNotEmpty
                                ? viewModel.resolvedOutputDir
                                : 'Downloads/NovaFetch',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.ltr,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: viewModel.pickOutputFolder,
                      child: Text(strings.changeFolder),
                    ),
                    if (Platform.isWindows)
                      IconButton(
                        tooltip: strings.openFolder,
                        onPressed: viewModel.openDefaultFolder,
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () =>
                      viewModel.startDownload(urlController.text),
                  icon: const Icon(Icons.download_rounded),
                  label: Text(
                    strings.startDownload,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _placeholderIcon(DownloadKind kind, ThemeData theme) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        kind == DownloadKind.directFile
            ? Icons.file_present_rounded
            : Icons.play_circle_fill_rounded,
        color: theme.colorScheme.primary,
        size: 32,
      ),
    );
  }

  String _metaLine(UrlInspection info) {
    final parts = <String>[];
    if (info.subtitle.isNotEmpty) parts.add(info.subtitle);
    if (info.durationSeconds > 0) {
      final d = Duration(seconds: info.durationSeconds);
      final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
      final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
      parts.add(d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s');
    }
    if (info.contentLengthBytes != null && info.contentLengthBytes! > 0) {
      final mb = info.contentLengthBytes! / (1024 * 1024);
      parts.add('${mb.toStringAsFixed(1)} MB');
    }
    return parts.join(' • ');
  }

  String _validQualityValue(String selected, List<int>? available) {
    if (selected == 'best') return 'best';
    final tiers = available?.isNotEmpty == true
        ? available!
        : const [2160, 1440, 1080, 720, 480, 360];
    final parsed = int.tryParse(selected);
    if (parsed != null && tiers.contains(parsed)) return selected;
    return tiers.contains(1080) ? '1080' : 'best';
  }

  List<DropdownMenuItem<String>> _buildQualityItems(List<int>? available) {
    final tiers = available?.isNotEmpty == true
        ? available!
        : const [2160, 1440, 1080, 720, 480, 360];
    const labels = {
      2160: '2160p (4K UHD)',
      1440: '1440p (2K QHD)',
      1080: '1080p (Full HD)',
      720: '720p (HD)',
      480: '480p (SD)',
      360: '360p',
      240: '240p',
    };
    return [
      DropdownMenuItem(
        value: 'best',
        child: Text(strings.qualityBest, overflow: TextOverflow.ellipsis),
      ),
      for (final t in tiers)
        DropdownMenuItem(
          value: '$t',
          child: Text(labels[t] ?? '${t}p', overflow: TextOverflow.ellipsis),
        ),
    ];
  }
}
