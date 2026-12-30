import 'package:flutter/material.dart';
import '../../../core/app_strings.dart';
import '../../../core/donate_dialog.dart';
import '../view_models/downloader_view_model.dart';
import 'download_tab.dart';
import 'queue_tab.dart';
import 'settings_tab.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.viewModel});

  final DownloaderViewModel viewModel;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final TextEditingController _urlController = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.viewModel.init(
      onSharedUrl: (sharedUrl) {
        _urlController.text = sharedUrl;
        widget.viewModel.setNavIndex(0);
        widget.viewModel.inspectUrl(sharedUrl);
      },
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final strings = AppStrings(vm.settings.language);
        final isWide = MediaQuery.sizeOf(context).width >= 760;

        final pages = [
          DownloadTab(
            viewModel: vm,
            urlController: _urlController,
            strings: strings,
          ),
          QueueTab(viewModel: vm, strings: strings),
          SettingsTab(viewModel: vm, strings: strings),
        ];

        return Directionality(
          textDirection:
              strings.isAr ? TextDirection.rtl : TextDirection.ltr,
          child: Scaffold(
            appBar: AppBar(
              title: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFF1E42), Color(0xFF7C3AED)],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.bolt_rounded,
                        color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.appName,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          strings.appTagline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: FilledButton.tonalIcon(
                    onPressed: () => showDonateDialog(context, strings),
                    icon: const Icon(Icons.favorite_rounded,
                        color: Color(0xFFFF1E42), size: 18),
                    label: Text(strings.donateTitle),
                  ),
                ),
              ],
            ),
            body: isWide
                ? Row(
                    children: [
                      NavigationRail(
                        selectedIndex: vm.navIndex,
                        onDestinationSelected: vm.setNavIndex,
                        labelType: NavigationRailLabelType.all,
                        destinations: [
                          NavigationRailDestination(
                            icon: const Icon(Icons.download_rounded),
                            label: Text(strings.navDownload),
                          ),
                          NavigationRailDestination(
                            icon: Badge(
                              isLabelVisible: vm.activeJobsCount > 0,
                              label: Text('${vm.activeJobsCount}'),
                              child: const Icon(Icons.list_alt_rounded),
                            ),
                            label: Text(strings.navQueue),
                          ),
                          NavigationRailDestination(
                            icon: const Icon(Icons.settings_rounded),
                            label: Text(strings.navSettings),
                          ),
                        ],
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(child: pages[vm.navIndex]),
                    ],
                  )
                : pages[vm.navIndex],
            bottomNavigationBar: isWide
                ? null
                : NavigationBar(
                    selectedIndex: vm.navIndex,
                    onDestinationSelected: vm.setNavIndex,
                    destinations: [
                      NavigationDestination(
                        icon: const Icon(Icons.download_rounded),
                        label: strings.navDownload,
                      ),
                      NavigationDestination(
                        icon: Badge(
                          isLabelVisible: vm.activeJobsCount > 0,
                          label: Text('${vm.activeJobsCount}'),
                          child: const Icon(Icons.list_alt_rounded),
                        ),
                        label: strings.navQueue,
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.settings_rounded),
                        label: strings.navSettings,
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
