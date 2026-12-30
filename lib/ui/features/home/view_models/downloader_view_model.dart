import 'dart:async';
import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../../data/repositories/download_repository.dart';
import '../../../../data/services/url_classifier.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../../domain/models/download_job.dart';
import '../../../../domain/models/engine_status.dart';
import '../../../../domain/models/url_inspection.dart';

class DownloaderViewModel extends ChangeNotifier {
  DownloaderViewModel({DownloadRepository? repository})
      : _repo = repository ?? DownloadRepository();

  final DownloadRepository _repo;
  StreamSubscription<Map<String, dynamic>>? _androidSub;

  AppSettings _settings = const AppSettings();
  AppSettings get settings => _settings;

  EngineStatus _engineStatus = EngineStatus.unknown();
  EngineStatus get engineStatus => _engineStatus;

  List<DownloadJob> _jobs = const [];
  List<DownloadJob> get jobs => _jobs;

  int get activeJobsCount => _jobs.where((j) => j.isActive).length;

  int _navIndex = 0;
  int get navIndex => _navIndex;

  DetectionMode _detectionMode = DetectionMode.auto;
  DetectionMode get detectionMode => _detectionMode;

  String _selectedFormat = 'mp4';
  String get selectedFormat => _selectedFormat;

  String _selectedQuality = '1080';
  String get selectedQuality => _selectedQuality;

  String _selectedSubtitles = 'none';
  String get selectedSubtitles => _selectedSubtitles;

  bool _isPlaylist = false;
  bool get isPlaylist => _isPlaylist;

  bool _inspecting = false;
  bool get inspecting => _inspecting;

  bool _updatingEngine = false;
  bool get updatingEngine => _updatingEngine;

  String _inspectionError = '';
  String get inspectionError => _inspectionError;

  UrlInspection? _inspection;
  UrlInspection? get inspection => _inspection;

  String _resolvedOutputDir = '';
  String get resolvedOutputDir => _resolvedOutputDir;

  Future<void> init({void Function(String url)? onSharedUrl}) async {
    _settings = await _repo.loadSettings();
    _jobs = await _repo.loadJobs();
    notifyListeners();

    _androidSub = _repo.androidEvents.listen((event) {
      final type = event['type'] as String?;
      if (type == 'shared_url') {
        final url = event['url'] as String?;
        if (url != null && url.isNotEmpty) {
          onSharedUrl?.call(url);
        }
        return;
      }
      final jobId = event['jobId'] as String?;
      if (jobId == null || jobId.isEmpty) return;

      if (type == 'download_progress') {
        final statusStr = event['status'] as String?;
        final status = statusStr == 'processing'
            ? DownloadStatus.processing
            : DownloadStatus.downloading;
        _updateJobInList(
          jobId,
          (j) => j.copyWith(
            status: status,
            percent: (event['percent'] as num?)?.toDouble() ?? j.percent,
            etaSeconds: (event['eta'] as num?)?.toInt() ?? j.etaSeconds,
          ),
        );
      } else if (type == 'download_complete') {
        final ok = (event['ok'] as bool?) ?? false;
        final cancelled = (event['cancelled'] as bool?) ?? false;
        _updateJobInList(
          jobId,
          (j) => j.copyWith(
            status: ok
                ? DownloadStatus.completed
                : cancelled
                    ? DownloadStatus.cancelled
                    : DownloadStatus.error,
            percent: ok ? 100 : j.percent,
            filepath: (event['filepath'] as String?) ?? j.filepath,
            outputDir: (event['outputDir'] as String?) ?? j.outputDir,
            error: (event['error'] as String?) ?? '',
          ),
        );
      }
    });

    await refreshEngineStatus();

    final initialShared = await _repo.consumeInitialSharedUrl();
    if (initialShared != null && initialShared.isNotEmpty) {
      onSharedUrl?.call(initialShared);
    }
  }

  @override
  void dispose() {
    _androidSub?.cancel();
    super.dispose();
  }

  void setNavIndex(int idx) {
    _navIndex = idx;
    notifyListeners();
  }

  void setDetectionMode(DetectionMode mode) {
    _detectionMode = mode;
    notifyListeners();
  }

  void setFormat(String fmt) {
    _selectedFormat = fmt;
    notifyListeners();
  }

  void setQuality(String q) {
    _selectedQuality = q;
    notifyListeners();
  }

  void setSubtitles(String sub) {
    _selectedSubtitles = sub;
    notifyListeners();
  }

  void setPlaylist(bool val) {
    _isPlaylist = val;
    notifyListeners();
  }

  Future<void> setLanguage(AppLanguage lang) async {
    _settings = _settings.copyWith(language: lang);
    await _repo.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _settings = _settings.copyWith(themeMode: mode);
    await _repo.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> refreshEngineStatus() async {
    _engineStatus = await _repo.checkEngineStatus();
    _resolvedOutputDir = await _repo.resolveOutputDir(_settings);
    notifyListeners();
  }

  Future<void> installOrUpdateEngine() async {
    _updatingEngine = true;
    notifyListeners();
    try {
      _engineStatus = await _repo.installOrUpdateEngine();
      _resolvedOutputDir = await _repo.resolveOutputDir(_settings);
    } finally {
      _updatingEngine = false;
      notifyListeners();
    }
  }

  Future<void> pickOutputFolder() async {
    final selectedUri = await FilePicker.pickDirectory();
    if (selectedUri == null) return;
    final selected = selectedUri.scheme == 'file'
        ? selectedUri.toFilePath()
        : selectedUri.path;
    if (selected.trim().isNotEmpty) {
      _settings = _settings.copyWith(defaultDownloadDir: selected.trim());
      _resolvedOutputDir = selected.trim();
      await _repo.saveSettings(_settings);
      notifyListeners();
    }
  }

  Future<void> inspectUrl(String rawUrl) async {
    final url = rawUrl.trim();
    _inspectionError = '';
    if (!UrlClassifier.isValidHttpUrl(url)) {
      _inspectionError =
          _settings.language == AppLanguage.ar ? 'رابط غير صالح' : 'Invalid URL';
      notifyListeners();
      return;
    }

    _inspecting = true;
    notifyListeners();

    try {
      final result = await _repo.inspectUrl(url, mode: _detectionMode);
      _inspection = result;
      if (result.kind == DownloadKind.media &&
          result.availableQualities.isNotEmpty) {
        if (!result.availableQualities.contains(int.tryParse(_selectedQuality)) &&
            _selectedQuality != 'best') {
          _selectedQuality = result.availableQualities.contains(1080)
              ? '1080'
              : result.availableQualities.first.toString();
        }
      }
      final uri = Uri.tryParse(url);
      if (uri != null && uri.queryParameters.containsKey('list')) {
        if (uri.path == '/playlist') _isPlaylist = true;
      }
    } catch (e) {
      _inspectionError = e.toString();
    } finally {
      _inspecting = false;
      notifyListeners();
    }
  }

  Future<void> startDownload(String rawUrl) async {
    final url = rawUrl.trim();
    _inspectionError = '';
    if (!UrlClassifier.isValidHttpUrl(url)) {
      _inspectionError =
          _settings.language == AppLanguage.ar ? 'رابط غير صالح' : 'Invalid URL';
      notifyListeners();
      return;
    }

    var currentInspection = _inspection;
    if (currentInspection == null || currentInspection.url != url) {
      currentInspection = await UrlClassifier()
          .classifyAndProbeDirect(url, mode: _detectionMode);
    }

    final outDir = _resolvedOutputDir.isNotEmpty
        ? _resolvedOutputDir
        : await _repo.resolveOutputDir(_settings);

    final jobId =
        'job_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}';
    final now = DateTime.now().millisecondsSinceEpoch;

    final job = DownloadJob(
      jobId: jobId,
      url: url,
      title: currentInspection.title.isNotEmpty ? currentInspection.title : url,
      kind: currentInspection.kind,
      format: currentInspection.kind == DownloadKind.directFile
          ? 'file'
          : _selectedFormat,
      quality: currentInspection.kind == DownloadKind.directFile
          ? 'file'
          : _selectedQuality,
      subtitles: _selectedSubtitles,
      isPlaylist: _isPlaylist,
      outputDir: outDir,
      status: DownloadStatus.starting,
      percent: 0,
      createdAt: now,
      updatedAt: now,
    );

    _jobs = [job, ..._jobs];
    _navIndex = 1;
    notifyListeners();
    unawaited(_repo.saveJobs(_jobs));

    if (job.kind == DownloadKind.directFile) {
      unawaited(
        _repo.runDirectDownload(
          job: job,
          suggestedFileName: currentInspection.suggestedFileName,
          onUpdate: (updated) {
            _updateJobInList(jobId, (_) => updated);
          },
        ),
      );
    } else {
      unawaited(
        _repo.runMediaDownload(
          job: job,
          onUpdate: (updated) {
            _updateJobInList(jobId, (_) => updated);
          },
        ).catchError((e) {
          _updateJobInList(
            jobId,
            (j) => j.copyWith(status: DownloadStatus.error, error: e.toString()),
          );
        }),
      );
    }
  }

  Future<void> cancelJob(DownloadJob job) async {
    await _repo.cancelDownload(job);
    _updateJobInList(
      job.jobId,
      (j) => j.copyWith(status: DownloadStatus.cancelled, error: 'Cancelled'),
    );
  }

  Future<void> retryJob(DownloadJob job) async {
    _selectedFormat = job.format == 'file' ? _selectedFormat : job.format;
    _selectedQuality = job.quality == 'file' ? _selectedQuality : job.quality;
    _isPlaylist = job.isPlaylist;
    await startDownload(job.url);
  }

  Future<void> clearFinishedJobs() async {
    _jobs = _jobs.where((j) => j.isActive).toList();
    notifyListeners();
    await _repo.saveJobs(_jobs);
  }

  Future<void> openJobFileOrFolder(DownloadJob job) =>
      _repo.openFileOrFolder(job);

  Future<void> openDefaultFolder() => _repo.openFolder(_resolvedOutputDir);

  void _updateJobInList(
    String jobId,
    DownloadJob Function(DownloadJob current) transform,
  ) {
    final idx = _jobs.indexWhere((j) => j.jobId == jobId);
    if (idx == -1) return;
    final next = List<DownloadJob>.from(_jobs);
    final updated = transform(next[idx]);
    next[idx] = updated;
    _jobs = next;
    notifyListeners();

    if (!updated.isActive) {
      unawaited(_repo.saveJobs(_jobs));
    }
  }
}
