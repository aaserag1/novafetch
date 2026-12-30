import 'package:dio/dio.dart';
import '../../domain/models/download_job.dart';
import '../../domain/models/url_inspection.dart';

class UrlClassifier {
  UrlClassifier({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 6),
                receiveTimeout: const Duration(seconds: 6),
                followRedirects: true,
                maxRedirects: 5,
                headers: const {
                  'User-Agent':
                      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36',
                },
              ),
            );

  final Dio _dio;

  static const Set<String> _mediaHosts = {
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'music.youtube.com',
    'youtu.be',
    'tiktok.com',
    'www.tiktok.com',
    'vm.tiktok.com',
    'instagram.com',
    'www.instagram.com',
    'facebook.com',
    'www.facebook.com',
    'm.facebook.com',
    'fb.watch',
    'twitter.com',
    'www.twitter.com',
    'x.com',
    'www.x.com',
    'reddit.com',
    'www.reddit.com',
    'v.redd.it',
    'twitch.tv',
    'www.twitch.tv',
    'clips.twitch.tv',
    'vimeo.com',
    'www.vimeo.com',
    'soundcloud.com',
    'www.soundcloud.com',
    'dailymotion.com',
    'www.dailymotion.com',
    'bilibili.com',
    'www.bilibili.com',
    'rumble.com',
    'kick.com',
    'threads.net',
    'www.threads.net',
    'pinterest.com',
    'www.pinterest.com',
    'pin.it',
  };

  static const Set<String> _directExtensions = {
    'zip', 'rar', '7z', 'tar', 'gz', 'bz2', 'xz',
    'exe', 'msi', 'apk', 'aab', 'iso', 'dmg', 'pkg', 'deb', 'rpm', 'appimage',
    'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'csv', 'txt', 'epub',
    'json', 'xml', 'mp4', 'mkv', 'webm', 'avi', 'mov', 'mp3', 'm4a', 'wav',
    'flac', 'ogg', 'aac', 'png', 'jpg', 'jpeg', 'webp', 'gif', 'svg', 'bin',
  };

  static bool isValidHttpUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  static bool isKnownMediaHost(Uri uri) {
    final host = uri.host.toLowerCase();
    if (_mediaHosts.contains(host)) return true;
    for (final h in _mediaHosts) {
      if (host.endsWith('.$h')) return true;
    }
    return false;
  }

  static String? extensionFromUri(Uri uri) {
    if (uri.pathSegments.isEmpty) return null;
    final last = uri.pathSegments.last;
    final dot = last.lastIndexOf('.');
    if (dot <= 0 || dot == last.length - 1) return null;
    return last.substring(dot + 1).toLowerCase();
  }

  Future<UrlInspection> classifyAndProbeDirect(
    String rawUrl, {
    DetectionMode mode = DetectionMode.auto,
  }) async {
    final url = rawUrl.trim();
    final uri = Uri.parse(url);

    if (mode == DetectionMode.media) {
      return UrlInspection(
        url: url,
        kind: DownloadKind.media,
        title: uri.host,
      );
    }

    if (mode == DetectionMode.auto && isKnownMediaHost(uri)) {
      return UrlInspection(
        url: url,
        kind: DownloadKind.media,
        title: uri.host,
      );
    }

    final ext = extensionFromUri(uri);
    final looksDirectByExt = ext != null && _directExtensions.contains(ext);

    if (mode == DetectionMode.directFile || looksDirectByExt || mode == DetectionMode.auto) {
      try {
        final head = await _dio.head<void>(
          url,
          options: Options(validateStatus: (s) => s != null && s < 400),
        );
        final contentType =
            (head.headers.value('content-type') ?? '').toLowerCase();
        final disposition = head.headers.value('content-disposition') ?? '';
        final lengthHeader = head.headers.value('content-length');
        final contentLength = int.tryParse(lengthHeader ?? '');

        final isHtml = contentType.contains('text/html') ||
            contentType.contains('application/xhtml+xml');
        final isAttachment = disposition.toLowerCase().contains('attachment');

        if (mode == DetectionMode.directFile ||
            isAttachment ||
            (!isHtml && contentType.isNotEmpty) ||
            looksDirectByExt) {
          final fileName = extractFileName(uri, disposition);
          return UrlInspection(
            url: url,
            kind: DownloadKind.directFile,
            title: fileName,
            subtitle: uri.host,
            contentLengthBytes: contentLength,
            mimeType: contentType.split(';').first.trim(),
            suggestedFileName: fileName,
          );
        }
      } catch (_) {
        if (mode == DetectionMode.directFile || looksDirectByExt) {
          final fileName = extractFileName(uri, '');
          return UrlInspection(
            url: url,
            kind: DownloadKind.directFile,
            title: fileName,
            subtitle: uri.host,
            suggestedFileName: fileName,
          );
        }
      }
    }

    return UrlInspection(
      url: url,
      kind: DownloadKind.media,
      title: uri.host,
    );
  }

  static String extractFileName(Uri uri, String contentDisposition) {
    final utf8Match = RegExp(
      r'''filename\*\s*=\s*(?:UTF-8|utf-8)''([^;\r\n]+)''',
    ).firstMatch(contentDisposition);
    if (utf8Match != null) {
      final decoded = Uri.decodeFull(utf8Match.group(1)!.trim());
      if (decoded.isNotEmpty) return sanitizeFileName(decoded);
    }

    final plainMatch = RegExp(
      r'''filename\s*=\s*"?([^";\r\n]+)"?''',
      caseSensitive: false,
    ).firstMatch(contentDisposition);
    if (plainMatch != null) {
      final name = plainMatch.group(1)!.trim();
      if (name.isNotEmpty) return sanitizeFileName(name);
    }

    if (uri.pathSegments.isNotEmpty) {
      final last = Uri.decodeComponent(uri.pathSegments.last).trim();
      if (last.isNotEmpty) return sanitizeFileName(last);
    }

    return 'download_${DateTime.now().millisecondsSinceEpoch}';
  }

  static String sanitizeFileName(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_').trim();
    return cleaned.isEmpty ? 'download_${DateTime.now().millisecondsSinceEpoch}' : cleaned;
  }
}
