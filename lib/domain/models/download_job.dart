enum DownloadKind { media, directFile }

enum DownloadStatus {
  starting,
  downloading,
  processing,
  completed,
  cancelled,
  error,
}

class DownloadJob {
  const DownloadJob({
    required this.jobId,
    required this.url,
    required this.title,
    required this.kind,
    required this.format,
    required this.quality,
    required this.subtitles,
    required this.isPlaylist,
    required this.outputDir,
    required this.status,
    required this.percent,
    required this.createdAt,
    required this.updatedAt,
    this.speedBytesPerSec,
    this.etaSeconds,
    this.downloadedBytes,
    this.totalBytes,
    this.filepath = '',
    this.error = '',
  });

  final String jobId;
  final String url;
  final String title;
  final DownloadKind kind;
  final String format;
  final String quality;
  final String subtitles;
  final bool isPlaylist;
  final String outputDir;
  final DownloadStatus status;
  final double percent;
  final double? speedBytesPerSec;
  final int? etaSeconds;
  final int? downloadedBytes;
  final int? totalBytes;
  final String filepath;
  final String error;
  final int createdAt;
  final int updatedAt;

  bool get isActive =>
      status == DownloadStatus.starting ||
      status == DownloadStatus.downloading ||
      status == DownloadStatus.processing;

  DownloadJob copyWith({
    String? title,
    String? outputDir,
    DownloadStatus? status,
    double? percent,
    double? speedBytesPerSec,
    int? etaSeconds,
    int? downloadedBytes,
    int? totalBytes,
    String? filepath,
    String? error,
    int? updatedAt,
  }) {
    return DownloadJob(
      jobId: jobId,
      url: url,
      title: title ?? this.title,
      kind: kind,
      format: format,
      quality: quality,
      subtitles: subtitles,
      isPlaylist: isPlaylist,
      outputDir: outputDir ?? this.outputDir,
      status: status ?? this.status,
      percent: percent ?? this.percent,
      speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
      etaSeconds: etaSeconds ?? this.etaSeconds,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      filepath: filepath ?? this.filepath,
      error: error ?? this.error,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  Map<String, dynamic> toJson() => {
        'jobId': jobId,
        'url': url,
        'title': title,
        'kind': kind.name,
        'format': format,
        'quality': quality,
        'subtitles': subtitles,
        'isPlaylist': isPlaylist,
        'outputDir': outputDir,
        'status': status.name,
        'percent': percent,
        'speedBytesPerSec': speedBytesPerSec,
        'etaSeconds': etaSeconds,
        'downloadedBytes': downloadedBytes,
        'totalBytes': totalBytes,
        'filepath': filepath,
        'error': error,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory DownloadJob.fromJson(Map<String, dynamic> json) {
    final kindStr = json['kind'] as String?;
    final statusStr = json['status'] as String?;
    return DownloadJob(
      jobId: (json['jobId'] as String?) ?? '',
      url: (json['url'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      kind: kindStr == 'directFile'
          ? DownloadKind.directFile
          : DownloadKind.media,
      format: (json['format'] as String?) ?? 'mp4',
      quality: (json['quality'] as String?) ?? '1080',
      subtitles: (json['subtitles'] as String?) ?? 'none',
      isPlaylist: (json['isPlaylist'] as bool?) ?? false,
      outputDir: (json['outputDir'] as String?) ?? '',
      status: DownloadStatus.values.firstWhere(
        (s) => s.name == statusStr,
        orElse: () => DownloadStatus.error,
      ),
      percent: ((json['percent'] as num?) ?? 0).toDouble(),
      speedBytesPerSec: (json['speedBytesPerSec'] as num?)?.toDouble(),
      etaSeconds: (json['etaSeconds'] as num?)?.toInt(),
      downloadedBytes: (json['downloadedBytes'] as num?)?.toInt(),
      totalBytes: (json['totalBytes'] as num?)?.toInt(),
      filepath: (json['filepath'] as String?) ?? '',
      error: (json['error'] as String?) ?? '',
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}
