class EngineStatus {
  const EngineStatus({
    required this.ready,
    required this.ytdlpVersion,
    required this.ffmpegAvailable,
    required this.jsRuntimeAvailable,
    required this.defaultDownloadDir,
    this.error = '',
  });

  final bool ready;
  final String ytdlpVersion;
  final bool ffmpegAvailable;
  final bool jsRuntimeAvailable;
  final String defaultDownloadDir;
  final String error;

  factory EngineStatus.unknown() => const EngineStatus(
        ready: false,
        ytdlpVersion: '',
        ffmpegAvailable: false,
        jsRuntimeAvailable: false,
        defaultDownloadDir: '',
      );
}
