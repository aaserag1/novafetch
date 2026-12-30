import 'package:flutter/material.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/home/view_models/downloader_view_model.dart';
import 'ui/features/home/views/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NovaFetchApp());
}

class NovaFetchApp extends StatefulWidget {
  const NovaFetchApp({super.key});

  @override
  State<NovaFetchApp> createState() => _NovaFetchAppState();
}

class _NovaFetchAppState extends State<NovaFetchApp> {
  final DownloaderViewModel _viewModel = DownloaderViewModel();

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        return MaterialApp(
          title: 'NovaFetch',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: _viewModel.settings.themeMode,
          home: HomeShell(viewModel: _viewModel),
        );
      },
    );
  }
}
