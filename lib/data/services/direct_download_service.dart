import 'dart:io';
import 'package:dio/dio.dart';
import 'url_classifier.dart';

typedef DirectProgressCallback = void Function({
  required double percent,
  required int downloadedBytes,
  required int totalBytes,
  required double? speedBytesPerSec,
  required int? etaSeconds,
});

class DirectDownloadService {
  DirectDownloadService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(minutes: 15),
                followRedirects: true,
                maxRedirects: 8,
                headers: const {
                  'User-Agent':
                      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36',
                },
              ),
            );

  final Dio _dio;
  final Map<String, CancelToken> _cancelTokens = {};

  Future<String> downloadFile({
    required String jobId,
    required String url,
    required String outputDir,
    String? suggestedFileName,
    required DirectProgressCallback onProgress,
  }) async {
    final dir = Directory(outputDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final uri = Uri.parse(url);
    final baseName = UrlClassifier.sanitizeFileName(
      (suggestedFileName != null && suggestedFileName.trim().isNotEmpty)
          ? suggestedFileName.trim()
          : UrlClassifier.extractFileName(uri, ''),
    );

    final targetPath = await _uniqueTargetPath(dir.path, baseName);
    final partPath = '$targetPath.part';
    final cancelToken = CancelToken();
    _cancelTokens[jobId] = cancelToken;

    int lastBytes = 0;
    int lastTickMs = DateTime.now().millisecondsSinceEpoch;
    int lastEmitMs = 0;

    try {
      await _dio.download(
        url,
        partPath,
        cancelToken: cancelToken,
        deleteOnError: false,
        onReceiveProgress: (received, total) {
          final now = DateTime.now().millisecondsSinceEpoch;
          if (now - lastEmitMs < 200 && received != total) return;
          lastEmitMs = now;

          final elapsedMs = now - lastTickMs;
          double? speed;
          int? eta;
          if (elapsedMs > 250) {
            final delta = received - lastBytes;
            speed = delta / (elapsedMs / 1000.0);
            lastBytes = received;
            lastTickMs = now;
            if (total > 0 && speed > 0) {
              eta = ((total - received) / speed).round();
            }
          }

          final pct = total > 0 ? (received / total) * 100.0 : 0.0;
          onProgress(
            percent: pct.clamp(0.0, 100.0),
            downloadedBytes: received,
            totalBytes: total,
            speedBytesPerSec: speed,
            etaSeconds: eta,
          );
        },
      );

      final partFile = File(partPath);
      if (await partFile.exists()) {
        await partFile.rename(targetPath);
      }
      return targetPath;
    } catch (e) {
      final partFile = File(partPath);
      if (cancelToken.isCancelled && await partFile.exists()) {
        await partFile.delete().catchError((_) => partFile);
      }
      rethrow;
    } finally {
      _cancelTokens.remove(jobId);
    }
  }

  void cancel(String jobId) {
    final token = _cancelTokens[jobId];
    if (token != null && !token.isCancelled) {
      token.cancel('Cancelled by user');
    }
  }

  Future<String> _uniqueTargetPath(String dirPath, String fileName) async {
    var candidate = '$dirPath${Platform.pathSeparator}$fileName';
    if (!await File(candidate).exists()) return candidate;

    final dot = fileName.lastIndexOf('.');
    final stem = dot > 0 ? fileName.substring(0, dot) : fileName;
    final ext = dot > 0 ? fileName.substring(dot) : '';

    for (var i = 1; i <= 999; i++) {
      candidate = '$dirPath${Platform.pathSeparator}$stem ($i)$ext';
      if (!await File(candidate).exists()) return candidate;
    }
    return '$dirPath${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}_$fileName';
  }
}
