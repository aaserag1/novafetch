import 'download_job.dart';

enum DetectionMode { auto, media, directFile }

class UrlInspection {
  const UrlInspection({
    required this.url,
    required this.kind,
    required this.title,
    this.subtitle = '',
    this.thumbnailUrl = '',
    this.durationSeconds = 0,
    this.contentLengthBytes,
    this.mimeType = '',
    this.availableQualities = const [2160, 1440, 1080, 720, 480, 360],
    this.suggestedFileName = '',
  });

  final String url;
  final DownloadKind kind;
  final String title;
  final String subtitle;
  final String thumbnailUrl;
  final int durationSeconds;
  final int? contentLengthBytes;
  final String mimeType;
  final List<int> availableQualities;
  final String suggestedFileName;
}
