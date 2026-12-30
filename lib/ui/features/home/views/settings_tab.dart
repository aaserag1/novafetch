import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../core/app_strings.dart';
import '../../../core/donate_dialog.dart';
import '../view_models/downloader_view_model.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({
    super.key,
    required this.viewModel,
    required this.strings,
  });

  final DownloaderViewModel viewModel;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = viewModel.engineStatus;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // InstaPay Support Card ("ادعم المطور")
        InstaPaySupportCard(strings: strings),
        const SizedBox(height: 12),

        // Engine Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.engineSection,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(
                      avatar: Icon(
                        status.ready
                            ? Icons.check_circle_rounded
                            : Icons.error_outline_rounded,
                        color: status.ready ? Colors.green : Colors.orange,
                        size: 18,
                      ),
                      label: Text(
                        status.ready
                            ? 'yt-dlp ${status.ytdlpVersion}'
                            : strings.engineMissing,
                      ),
                    ),
                    Chip(
                      avatar: Icon(
                        status.ffmpegAvailable
                            ? Icons.check_circle_rounded
                            : Icons.warning_amber_rounded,
                        color:
                            status.ffmpegAvailable ? Colors.green : Colors.orange,
                        size: 18,
                      ),
                      label: Text(
                        status.ffmpegAvailable ? 'FFmpeg ✓' : 'FFmpeg ?',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: viewModel.updatingEngine
                      ? null
                      : viewModel.installOrUpdateEngine,
                  icon: viewModel.updatingEngine
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.system_update_alt_rounded),
                  label: Text(
                    viewModel.updatingEngine
                        ? strings.updatingEngine
                        : strings.installOrUpdateEngine,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Preferences Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.translate_rounded),
                  title: Text(strings.languageLabel),
                  trailing: SegmentedButton<AppLanguage>(
                    segments: const [
                      ButtonSegment(value: AppLanguage.ar, label: Text('العربية')),
                      ButtonSegment(value: AppLanguage.en, label: Text('EN')),
                    ],
                    selected: {viewModel.settings.language},
                    onSelectionChanged: (s) => viewModel.setLanguage(s.first),
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.palette_outlined),
                  title: Text(strings.themeLabel),
                  trailing: DropdownButton<ThemeMode>(
                    value: viewModel.settings.themeMode,
                    underline: const SizedBox.shrink(),
                    items: [
                      DropdownMenuItem(
                          value: ThemeMode.dark, child: Text(strings.themeDark)),
                      DropdownMenuItem(
                          value: ThemeMode.light,
                          child: Text(strings.themeLight)),
                      DropdownMenuItem(
                          value: ThemeMode.system,
                          child: Text(strings.themeSystem)),
                    ],
                    onChanged: (m) {
                      if (m != null) viewModel.setThemeMode(m);
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(strings.downloadFolder),
                  subtitle: Text(
                    viewModel.resolvedOutputDir.isNotEmpty
                        ? viewModel.resolvedOutputDir
                        : 'Downloads/NovaFetch',
                    textDirection: TextDirection.ltr,
                  ),
                  trailing: TextButton(
                    onPressed: viewModel.pickOutputFolder,
                    child: Text(strings.changeFolder),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Open Source Card
        Card(
          child: ListTile(
            leading: const Icon(Icons.code_rounded),
            title: Text(strings.openSourceTitle),
            subtitle: Text(strings.openSourceDesc),
            trailing: OutlinedButton(
              onPressed: () => launchUrl(
                Uri.parse(SupportConstants.githubRepoUrl),
                mode: LaunchMode.externalApplication,
              ),
              child: Text(strings.openGithub),
            ),
          ),
        ),
      ],
    );
  }
}
