import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/download_job.dart';

class StorageService {
  static const _settingsKey = 'novafetch_settings_v1';
  static const _jobsKey = 'novafetch_jobs_v1';
  static const int maxJobsHistory = 40;

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) return const AppSettings();
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  Future<List<DownloadJob>> loadJobs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_jobsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(DownloadJob.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveJobs(List<DownloadJob> jobs) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = jobs.take(maxJobsHistory).map((j) => j.toJson()).toList();
    await prefs.setString(_jobsKey, jsonEncode(trimmed));
  }
}
