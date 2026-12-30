import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import '../../domain/models/download_job.dart';
import '../../domain/models/engine_status.dart';
import '../../domain/models/url_inspection.dart';

typedef MediaProgressCallback = void Function({
  required DownloadStatus status,
  double? percent,
  double? speedBytesPerSec,
  int? etaSeconds,
  String? title,
});

class WindowsMediaService {
  final Map<String, Process> _activeProcesses = {};
  final Set<String> _cancelledJobs = {};

  Future<Directory> getEngineDataDir() async {
    final supportDir = await getApplicationSupportDirectory();
    final engineDir = Directory('${supportDir.path}${Platform.pathSeparator}engines');
    if (!await engineDir.exists()) {
      await engineDir.create(recursive: true);
    }
    return engineDir;
  }

  Future<String> getDefaultDownloadDir() async {
    final userProfile = Platform.environment['USERPROFILE'];
    if (userProfile != null && userProfile.isNotEmpty) {
      return '$userProfile\\Downloads\\NovaFetch';
    }
    final downloads = await getDownloadsDirectory();
    if (downloads != null) {
      return '${downloads.path}\\NovaFetch';
    }
    final docs = await getApplicationDocumentsDirectory();
    return '${docs.path}\\NovaFetch';
  }

  Future<String?> findYtdlpExecutable() async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final dataDir = await getEngineDataDir();
    final candidates = [
      '$exeDir\\engines\\yt-dlp.exe',
      '$exeDir\\yt-dlp.exe',
      '${dataDir.path}\\yt-dlp.exe',
    ];
    for (final c in candidates) {
      if (await File(c).exists()) return c;
    }
    return _which('yt-dlp');
  }

  Future<String?> findFfmpegExecutable() async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final dataDir = await getEngineDataDir();
    final localAppData = Platform.environment['LOCALAPPDATA'] ?? '';
    final candidates = [
      '$exeDir\\engines\\ffmpeg.exe',
      '$exeDir\\ffmpeg.exe',
      '${dataDir.path}\\ffmpeg.exe',
      if (localAppData.isNotEmpty)
        '$localAppData\\Microsoft\\WinGet\\Links\\ffmpeg.exe',
      r'C:\ffmpeg\bin\ffmpeg.exe',
      r'C:\Program Files\ffmpeg\bin\ffmpeg.exe',
    ];
    for (final c in candidates) {
      if (await File(c).exists()) return c;
    }
    return _which('ffmpeg');
  }

  Future<({String name, String path})?> findJsRuntime() async {
    final deno = await _which('deno');
    if (deno != null) return (name: 'deno', path: deno);

    final localAppData = Platform.environment['LOCALAPPDATA'] ?? '';
    final nodeCandidates = [
      r'C:\Program Files\nodejs\node.exe',
      r'C:\Program Files (x86)\nodejs\node.exe',
      if (localAppData.isNotEmpty) '$localAppData\\Programs\\node\\node.exe',
    ];
    for (final c in nodeCandidates) {
      if (await File(c).exists()) return (name: 'node', path: c);
    }
    final nodePath = await _which('node');
    if (nodePath != null) return (name: 'node', path: nodePath);
    return null;
  }

  Future<String?> _which(String exe) async {
    try {
      final res = await Process.run('where', [exe], runInShell: false);
      if (res.exitCode == 0) {
        final lines = (res.stdout as String)
            .split(RegExp(r'\r?\n'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (lines.isNotEmpty) return lines.first;
      }
    } catch (_) {}
    return null;
  }

  Future<EngineStatus> checkStatus() async {
    final ytdlp = await findYtdlpExecutable();
    final ffmpeg = await findFfmpegExecutable();
    final js = await findJsRuntime();
    final defaultDir = await getDefaultDownloadDir();

    if (ytdlp == null) {
      return EngineStatus(
        ready: false,
        ytdlpVersion: '',
        ffmpegAvailable: ffmpeg != null,
        jsRuntimeAvailable: js != null,
        defaultDownloadDir: defaultDir,
      );
    }

    try {
      final res = await Process.run(
        ytdlp,
        ['--version'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 8));
      final ver = res.exitCode == 0 ? (res.stdout as String).trim() : '';
      return EngineStatus(
        ready: ver.isNotEmpty,
        ytdlpVersion: ver,
        ffmpegAvailable: ffmpeg != null,
        jsRuntimeAvailable: js != null,
        defaultDownloadDir: defaultDir,
      );
    } catch (e) {
      return EngineStatus(
        ready: false,
        ytdlpVersion: '',
        ffmpegAvailable: ffmpeg != null,
        jsRuntimeAvailable: js != null,
        defaultDownloadDir: defaultDir,
        error: e.toString(),
      );
    }
  }

  Future<EngineStatus> installOrUpdateEngine() async {
    final existing = await findYtdlpExecutable();
    final engineDir = await getEngineDataDir();
    final targetExe = '${engineDir.path}\\yt-dlp.exe';

    if (existing != null &&
        existing.toLowerCase() == targetExe.toLowerCase()) {
      await Process.run(existing, ['-U'], stdoutEncoding: utf8, stderrEncoding: utf8);
      return checkStatus();
    }

    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(minutes: 5),
      ),
    );
    final partPath = '$targetExe.part';
    await dio.download(
      'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe',
      partPath,
    );
    final partFile = File(partPath);
    if (await File(targetExe).exists()) {
      await File(targetExe).delete();
    }
    await partFile.rename(targetExe);
    return checkStatus();
  }

  Future<UrlInspection> inspectUrl(String url) async {
    final ytdlp = await findYtdlpExecutable();
    if (ytdlp == null) {
      throw StateError('yt-dlp.exe not installed');
    }

    final args = <String>[
      '--dump-single-json',
      '--no-playlist',
      '--no-warnings',
      '--skip-download',
      '--encoding',
      'utf-8',
    ];
    final ffmpeg = await findFfmpegExecutable();
    if (ffmpeg != null) {
      args.addAll(['--ffmpeg-location', File(ffmpeg).parent.path]);
    }
    final js = await findJsRuntime();
    if (js != null) {
      args.addAll(['--js-runtimes', '${js.name}:${js.path}']);
    }
    args.add(url);

    final res = await Process.run(
      ytdlp,
      args,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
      environment: const {'PYTHONIOENCODING': 'utf-8', 'PYTHONUTF8': '1'},
    ).timeout(const Duration(seconds: 45));

    if (res.exitCode != 0) {
      final err = (res.stderr as String).trim();
      final lines = err.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
      throw StateError(lines.isNotEmpty ? lines.last : 'Failed to inspect URL');
    }

    final info = jsonDecode(res.stdout as String) as Map<String, dynamic>;
    final heights = <int>{};
    final formats = info['formats'] as List<dynamic>? ?? const [];
    for (final rawFmt in formats) {
      if (rawFmt is! Map<String, dynamic>) continue;
      final vcodec = rawFmt['vcodec'] as String?;
      final h = rawFmt['height'] as int?;
      final w = rawFmt['width'] as int?;
      if (vcodec != null && vcodec != 'none' && h != null && h >= 144) {
        final effective = (w != null && w >= 144 && w < h) ? w : h;
        heights.add(effective);
      }
    }

    const tiers = [2160, 1440, 1080, 720, 480, 360, 240];
    var available = tiers
        .where((t) => heights.any((h) => h >= t - 40 && h <= t + 40))
        .toList();
    if (available.isEmpty && heights.isNotEmpty) {
      available = heights.toList()..sort((a, b) => b.compareTo(a));
    }

    return UrlInspection(
      url: url,
      kind: DownloadKind.media,
      title: (info['title'] as String?) ?? url,
      subtitle: (info['uploader'] as String?) ??
          (info['channel'] as String?) ??
          Uri.parse(url).host,
      thumbnailUrl: (info['thumbnail'] as String?) ?? '',
      durationSeconds: (info['duration'] as num?)?.toInt() ?? 0,
      availableQualities: available,
    );
  }

  Future<({String filepath, String outputDir, String title})> download({
    required DownloadJob job,
    required MediaProgressCallback onProgress,
  }) async {
    final ytdlp = await findYtdlpExecutable();
    if (ytdlp == null) {
      throw StateError('yt-dlp.exe not installed');
    }

    final outDir = Directory(job.outputDir);
    if (!await outDir.exists()) {
      await outDir.create(recursive: true);
    }

    final template = job.isPlaylist
        ? '${outDir.path}\\%(playlist_title,title)s\\%(playlist_index&{} - |)s%(title).110B [%(id)s].%(ext)s'
        : '${outDir.path}\\%(title).120B [%(id)s].%(ext)s';

    final args = <String>[
      '--newline',
      '--no-colors',
      '--windows-filenames',
      '--encoding',
      'utf-8',
      '--progress-template',
      'download:PROGRESS|%(progress.status)s|%(progress._percent_str)s|%(progress.downloaded_bytes)s|%(progress.total_bytes)s|%(progress.total_bytes_estimate)s|%(progress.speed)s|%(progress.eta)s|%(info.title)s',
      '--progress-template',
      'postprocess:POSTPROCESS|%(progress.status)s|%(info.title)s',
      '--print',
      'after_move:FINAL_PATH|%(filepath)s',
      '-o',
      template,
    ];

    if (!job.isPlaylist) args.add('--no-playlist');

    final ffmpeg = await findFfmpegExecutable();
    if (ffmpeg != null) {
      args.addAll(['--ffmpeg-location', File(ffmpeg).parent.path]);
    }
    final js = await findJsRuntime();
    if (js != null) {
      args.addAll(['--js-runtimes', '${js.name}:${js.path}']);
    }

    if (job.format == 'mp3' || job.format == 'm4a') {
      args.addAll([
        '-x',
        '--audio-format',
        job.format,
        '--audio-quality',
        '0',
        '--embed-thumbnail',
        '--add-metadata',
      ]);
    } else {
      final fmtSpec = job.quality == 'best'
          ? 'bestvideo[ext=mp4]+bestaudio[ext=m4a]/bestvideo+bestaudio/best'
          : () {
              final h = int.tryParse(job.quality) ?? 1080;
              return 'bestvideo[height<=$h][ext=mp4]+bestaudio[ext=m4a]/'
                  'bestvideo[height<=$h]+bestaudio/best[height<=$h]/best';
            }();
      args.addAll(['-f', fmtSpec, '--merge-output-format', 'mp4']);
      if (job.subtitles != 'none' && job.subtitles.isNotEmpty) {
        args.addAll([
          '--write-subs',
          '--write-auto-subs',
          '--sub-langs',
          job.subtitles,
          '--embed-subs',
        ]);
      }
    }

    args.add(job.url);

    final proc = await Process.start(
      ytdlp,
      args,
      environment: const {'PYTHONIOENCODING': 'utf-8', 'PYTHONUTF8': '1'},
    );
    _activeProcesses[job.jobId] = proc;

    String finalPath = '';
    String resolvedTitle = job.title;
    String lastErrorLine = '';
    final outputTail = <String>[];

    final stdoutSub = proc.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((rawLine) {
      final line = rawLine.trim();
      if (line.isEmpty) return;

      if (line.startsWith('PROGRESS|')) {
        final parts = line.split('|');
        if (parts.length >= 9) {
          final titleStr = parts.sublist(8).join('|');
          if (titleStr.isNotEmpty && titleStr != 'NA') {
            resolvedTitle = titleStr;
          }
          var pct = _parseNum(parts[2].replaceAll('%', ''));
          if (pct == null) {
            final dl = _parseNum(parts[3]);
            final tot = _parseNum(parts[4]) ?? _parseNum(parts[5]);
            if (dl != null && tot != null && tot > 0) {
              pct = (dl / tot) * 100.0;
            }
          }
          final speed = _parseNum(parts[6]);
          final eta = _parseNum(parts[7])?.round();
          onProgress(
            status: DownloadStatus.downloading,
            percent: pct?.clamp(0.0, 100.0),
            speedBytesPerSec: speed,
            etaSeconds: eta,
            title: resolvedTitle,
          );
        }
      } else if (line.startsWith('POSTPROCESS|')) {
        onProgress(
          status: DownloadStatus.processing,
          percent: 100,
          title: resolvedTitle,
        );
      } else if (line.startsWith('FINAL_PATH|')) {
        finalPath = line.substring('FINAL_PATH|'.length).trim();
      } else {
        outputTail.add(line);
        if (outputTail.length > 15) outputTail.removeAt(0);
      }
    });

    final stderrSub = proc.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((rawLine) {
      final line = rawLine.trim();
      if (line.isEmpty) return;
      outputTail.add(line);
      if (outputTail.length > 15) outputTail.removeAt(0);
      if (line.startsWith('ERROR:')) lastErrorLine = line;
    });

    final exitCode = await proc.exitCode;
    await stdoutSub.cancel();
    await stderrSub.cancel();
    _activeProcesses.remove(job.jobId);

    if (_cancelledJobs.remove(job.jobId)) {
      throw const CancelledDownloadException();
    }

    if (exitCode != 0) {
      final detail = lastErrorLine.isNotEmpty
          ? lastErrorLine
          : (outputTail.isNotEmpty ? outputTail.last : 'Exit code $exitCode');
      throw StateError(detail);
    }

    final resolvedDir = finalPath.isNotEmpty
        ? File(finalPath).parent.path
        : outDir.path;

    return (filepath: finalPath, outputDir: resolvedDir, title: resolvedTitle);
  }

  Future<void> cancel(String jobId) async {
    _cancelledJobs.add(jobId);
    final proc = _activeProcesses[jobId];
    if (proc != null) {
      try {
        await Process.run('taskkill', ['/F', '/T', '/PID', '${proc.pid}']);
      } catch (_) {
        proc.kill();
      }
    }
  }

  Future<void> openFileOrFolder({String filepath = '', String outputDir = ''}) async {
    if (filepath.isNotEmpty && await File(filepath).exists()) {
      await Process.start('explorer', ['/select,$filepath']);
      return;
    }
    final dirPath = outputDir.isNotEmpty ? outputDir : await getDefaultDownloadDir();
    final dir = Directory(dirPath);
    if (!await dir.exists()) await dir.create(recursive: true);
    await Process.start('explorer', [dir.path]);
  }

  double? _parseNum(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty ||
        cleaned.toUpperCase() == 'NA' ||
        cleaned.toUpperCase() == 'N/A' ||
        cleaned.toUpperCase() == 'NONE') {
      return null;
    }
    return double.tryParse(cleaned);
  }
}

class CancelledDownloadException implements Exception {
  const CancelledDownloadException();
}
