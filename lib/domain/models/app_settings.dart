import 'package:flutter/material.dart';

enum AppLanguage { ar, en }

class AppSettings {
  const AppSettings({
    this.language = AppLanguage.ar,
    this.themeMode = ThemeMode.dark,
    this.defaultDownloadDir = '',
  });

  final AppLanguage language;
  final ThemeMode themeMode;
  final String defaultDownloadDir;

  AppSettings copyWith({
    AppLanguage? language,
    ThemeMode? themeMode,
    String? defaultDownloadDir,
  }) {
    return AppSettings(
      language: language ?? this.language,
      themeMode: themeMode ?? this.themeMode,
      defaultDownloadDir: defaultDownloadDir ?? this.defaultDownloadDir,
    );
  }

  Map<String, dynamic> toJson() => {
        'language': language.name,
        'themeMode': themeMode.name,
        'defaultDownloadDir': defaultDownloadDir,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final langName = json['language'] as String?;
    final themeName = json['themeMode'] as String?;
    return AppSettings(
      language: langName == 'en' ? AppLanguage.en : AppLanguage.ar,
      themeMode: switch (themeName) {
        'light' => ThemeMode.light,
        'system' => ThemeMode.system,
        _ => ThemeMode.dark,
      },
      defaultDownloadDir: (json['defaultDownloadDir'] as String?) ?? '',
    );
  }
}
