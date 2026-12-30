import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/download_job.dart';
import '../../domain/models/engine_status.dart';
import '../../domain/models/url_inspection.dart';
import '../services/android_media_service.dart';
import '../services/direct_download_service.dart';
import '../services/storage_service.dart';
import '../services/url_classifier.dart';
import '../services/windows_media_service.dart';

class DownloadRepository {
  DownloadRepository({
    StorageService? storage,
    UrlClassifier? classifier,
    DirectDownloadService? directService,
    WindowsMediaService? windowsMedia,
    AndroidMediaService? androidMedia,
  })  : _storage = storage ?? StorageService(),
        _classifier = classifier ?? UrlClassifier(),
        _directService = directService ?? DirectDownloadService(),
        _windowsMedia = windowsMedia ?? WindowsMediaService(),
        _androidMedia = androidMedia ?? AndroidMediaService();

  final StorageService _storage;
  final UrlClassifier _classifier;
  final DirectDownloadService _directService;
  final WindowsMediaService _windowsMedia;
  final AndroidMediaService _androidMedia;

  Future<AppSettings> loadSettings() => _storage.loadSettings();
  Future<void> saveSettings(AppSettings s) => _storage.saveSettings(s);

  Future<List<DownloadJob>> loadJobs() async {
    final jobs = await _storage.loadJobs();
    var changed = false;
    final sanitized = jobs.map((j) {
      if (j.isActive) {
        changed = true;
        return j.copyWith(
          status: DownloadStatus.error,
          error: 'Interrupted when app closed',
        );
      }
      return j;
    }).toList();
    if (changed) await _storage.saveJobs(sanitized);
    return sanitized;
  }

  Future<void> saveJobs(List<DownloadJob> jobs) => _storage.saveJobs(jobs);

  Stream<Map<String, dynamic>> get androidEvents =>
      Platform.isAndroid ? _androidMedia.events : const Stream.empty();

  Future<String?> consumeInitialSharedUrl() async {
    if (Platform.isAndroid) {
      return _androidMedia.consumeInitialSharedUrl();
    }
    return null;
  }

  Future<EngineStatus> checkEngineStatus() {
    if (Platform.isWindows) return _windowsMedia.checkStatus();
    if (Platform.isAndroid) return _androidMedia.checkStatus();
    return Future.value(EngineStatus.unknown());
  }

  Future<EngineStatus> installOrUpdateEngine() {
    if (Platform.isWindows) return _windowsMedia.installOrUpdateEngine();
    if (Platform.isAndroid) return _androidMedia.updateEngine();
    return Future.value(EngineStatus.unknown());
  }

  Future<String> resolveOutputDir(AppSettings settings) async {
    if (settings.defaultDownloadDir.trim().isNotEmpty) {
      return settings.defaultDownloadDir.trim();
    }
    if (Platform.isWindows) return _windowsMedia.getDefaultDownloadDir();
    if (Platform.isAndroid) return _androidMedia.getDefaultDownloadDir();
    return '';
  }

  Future<UrlInspection> inspectUrl(
    String url, {
    DetectionMode mode = DetectionMode.auto,
  }) async {
    final base = await _classifier.classifyAndProbeDirect(url, mode: mode);
    if (base.kind == DownloadKind.directFile) {
      return base;
    }
    if (Platform.isWindows) {
      return _windowsMedia.inspectUrl(url);
    }
    if (Platform.isAndroid) {
      return _androidMedia.inspectUrl(url);
    }
    return base;
  }

  Future<void> runDirectDownload({
    required DownloadJob job,
    String? suggestedFileName,
    required void Function(DownloadJob updated) onUpdate,
  }) async {
    try {
      if (Platform.isAndroid) {
        await _androidMedia.ensureStoragePermission();
      }
      final filepath = await _directService.downloadFile(
        jobId: job.jobId,
        url: job.url,
        outputDir: job.outputDir,
        suggestedFileName: suggestedFileName,
        onProgress: ({
          required percent,
          required downloadedBytes,
          required totalBytes,
          required speedBytesPerSec,
          required etaSeconds,
        }) {
          onUpdate(
            job.copyWith(
              status: DownloadStatus.downloading,
              percent: percent,
              downloadedBytes: downloadedBytes,
              totalBytes: totalBytes,
              speedBytesPerSec: speedBytesPerSec,
              etaSeconds: etaSeconds,
            ),
          );
        },
      );
      if (Platform.isAndroid) {
        await _androidMedia.scanFile(filepath);
      }
      onUpdate(
        job.copyWith(
          status: DownloadStatus.completed,
          percent: 100,
          filepath: filepath,
        ),
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        onUpdate(job.copyWith(status: DownloadStatus.cancelled, error: 'Cancelled'));
      } else {
        onUpdate(
          job.copyWith(
            status: DownloadStatus.error,
            error: e.message ?? 'Download failed',
          ),
        );
      }
    } catch (e) {
      onUpdate(job.copyWith(status: DownloadStatus.error, error: e.toString()));
    }
  }

  Future<void> runMediaDownload({
    required DownloadJob job,
    required void Function(DownloadJob updated) onUpdate,
  }) async {
    if (Platform.isAndroid) {
      await _androidMedia.startDownload(job);
      return;
    }
    if (Platform.isWindows) {
      try {
        var current = job;
        final result = await _windowsMedia.download(
          job: job,
          onProgress: ({
            required status,
            percent,
            speedBytesPerSec,
            etaSeconds,
            title,
          }) {
            current = current.copyWith(
              status: status,
              percent: percent ?? current.percent,
              speedBytesPerSec: speedBytesPerSec ?? current.speedBytesPerSec,
              etaSeconds: etaSeconds ?? current.etaSeconds,
              title: title ?? current.title,
            );
            onUpdate(current);
          },
        );
        onUpdate(
          current.copyWith(
            status: DownloadStatus.completed,
            percent: 100,
            filepath: result.filepath,
            outputDir: result.outputDir,
            title: result.title,
          ),
        );
      } on CancelledDownloadException {
        onUpdate(
          job.copyWith(status: DownloadStatus.cancelled, error: 'Cancelled'),
        );
      } catch (e) {
        onUpdate(
          job.copyWith(status: DownloadStatus.error, error: e.toString()),
        );
      }
    }
  }

  Future<void> cancelDownload(DownloadJob job) async {
    if (job.kind == DownloadKind.directFile) {
      _directService.cancel(job.jobId);
      return;
    }
    if (Platform.isWindows) {
      await _windowsMedia.cancel(job.jobId);
    } else if (Platform.isAndroid) {
      await _androidMedia.cancel(job.jobId);
    }
  }

  Future<void> openFileOrFolder(DownloadJob job) async {
    if (Platform.isWindows) {
      await _windowsMedia.openFileOrFolder(
        filepath: job.filepath,
        outputDir: job.outputDir,
      );
    } else if (Platform.isAndroid && job.filepath.isNotEmpty) {
      await _androidMedia.openFile(job.filepath);
    }
  }

  Future<void> openFolder(String dirPath) async {
    if (Platform.isWindows) {
      await _windowsMedia.openFileOrFolder(outputDir: dirPath);
    }
  }
}
