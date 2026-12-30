import 'dart:async';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../domain/models/download_job.dart';
import '../../domain/models/engine_status.dart';
import '../../domain/models/url_inspection.dart';

class AndroidMediaService {
  static const _methodChannel = MethodChannel('com.novafetch/engine');
  static const _eventChannel = EventChannel('com.novafetch/events');

  Stream<Map<String, dynamic>>? _eventsStream;

  Stream<Map<String, dynamic>> get events {
    _eventsStream ??= _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) => Map<String, dynamic>.from(event as Map));
    return _eventsStream!;
  }

  Future<void> ensureStoragePermission() async {
    if (await Permission.manageExternalStorage.isGranted) return;
    if (await Permission.storage.isGranted) return;
    await Permission.storage.request();
    if (!await Permission.manageExternalStorage.isGranted) {
      await Permission.manageExternalStorage.request();
    }
    await Permission.notification.request();
  }

  Future<String> getDefaultDownloadDir() async {
    final res = await _methodChannel.invokeMethod<Map>('ping');
    final dir = res?['defaultDownloadDir'] as String?;
    if (dir != null && dir.isNotEmpty) return dir;
    final ext = await getExternalStorageDirectory();
    return '${ext?.path ?? '/storage/emulated/0/Download'}/NovaFetch';
  }

  Future<EngineStatus> checkStatus() async {
    try {
      final res = await _methodChannel.invokeMethod<Map>('ping');
      final ok = (res?['ok'] as bool?) ?? false;
      return EngineStatus(
        ready: ok,
        ytdlpVersion: (res?['ytdlpVersion'] as String?) ?? '',
        ffmpegAvailable: (res?['ffmpegAvailable'] as bool?) ?? false,
        jsRuntimeAvailable: true,
        defaultDownloadDir: (res?['defaultDownloadDir'] as String?) ?? '',
        error: (res?['error'] as String?) ?? '',
      );
    } catch (e) {
      return EngineStatus(
        ready: false,
        ytdlpVersion: '',
        ffmpegAvailable: false,
        jsRuntimeAvailable: false,
        defaultDownloadDir: '',
        error: e.toString(),
      );
    }
  }

  Future<EngineStatus> updateEngine() async {
    final res = await _methodChannel.invokeMethod<Map>('updateEngine');
    if ((res?['ok'] as bool?) != true) {
      throw StateError((res?['error'] as String?) ?? 'Update failed');
    }
    return checkStatus();
  }

  Future<String?> consumeInitialSharedUrl() async {
    return _methodChannel.invokeMethod<String>('getInitialSharedUrl');
  }

  Future<UrlInspection> inspectUrl(String url) async {
    final res = await _methodChannel.invokeMethod<Map>('getInfo', {'url': url});
    if ((res?['ok'] as bool?) != true) {
      throw StateError((res?['error'] as String?) ?? 'Failed to inspect URL');
    }
    final video = Map<String, dynamic>.from(res?['video'] as Map);
    final rawQualities = (video['availableQualities'] as List<dynamic>? ?? const [])
        .map((e) => (e as num).toInt())
        .toList();
    return UrlInspection(
      url: url,
      kind: DownloadKind.media,
      title: (video['title'] as String?) ?? url,
      subtitle: (video['uploader'] as String?) ?? Uri.parse(url).host,
      thumbnailUrl: (video['thumbnail'] as String?) ?? '',
      durationSeconds: (video['duration'] as num?)?.toInt() ?? 0,
      availableQualities:
          rawQualities.isNotEmpty ? rawQualities : const [2160, 1440, 1080, 720, 480, 360],
    );
  }

  Future<void> startDownload(DownloadJob job) async {
    await ensureStoragePermission();
    final res = await _methodChannel.invokeMethod<Map>('startDownload', {
      'jobId': job.jobId,
      'url': job.url,
      'quality': job.quality,
      'format': job.format,
      'subtitles': job.subtitles,
      'isPlaylist': job.isPlaylist,
      'outputDir': job.outputDir,
    });
    if ((res?['ok'] as bool?) != true) {
      throw StateError((res?['error'] as String?) ?? 'Failed to start download');
    }
  }

  Future<void> cancel(String jobId) async {
    await _methodChannel.invokeMethod('cancelDownload', {'jobId': jobId});
  }

  Future<void> openFile(String filepath) async {
    await _methodChannel.invokeMethod('openFile', {'filepath': filepath});
  }

  Future<void> scanFile(String filepath) async {
    await _methodChannel.invokeMethod('scanFile', {'filepath': filepath});
  }
}
