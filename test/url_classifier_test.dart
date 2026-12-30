import 'package:flutter_test/flutter_test.dart';
import 'package:novafetch/data/services/url_classifier.dart';
import 'package:novafetch/domain/models/download_job.dart';

void main() {
  group('UrlClassifier', () {
    test('validates http and https URLs', () {
      expect(UrlClassifier.isValidHttpUrl('https://youtube.com/watch?v=123'), isTrue);
      expect(UrlClassifier.isValidHttpUrl('http://example.com/file.zip'), isTrue);
      expect(UrlClassifier.isValidHttpUrl('ftp://example.com/file.zip'), isFalse);
      expect(UrlClassifier.isValidHttpUrl('not a url'), isFalse);
    });

    test('recognizes known media platforms', () {
      expect(UrlClassifier.isKnownMediaHost(Uri.parse('https://www.youtube.com/watch?v=abc')), isTrue);
      expect(UrlClassifier.isKnownMediaHost(Uri.parse('https://youtu.be/abc')), isTrue);
      expect(UrlClassifier.isKnownMediaHost(Uri.parse('https://vt.tiktok.com/xyz')), isTrue);
      expect(UrlClassifier.isKnownMediaHost(Uri.parse('https://x.com/user/status/1')), isTrue);
      expect(UrlClassifier.isKnownMediaHost(Uri.parse('https://github.com/file.zip')), isFalse);
    });

    test('extracts and sanitizes filenames cleanly', () {
      final name = UrlClassifier.extractFileName(
        Uri.parse('https://example.com/files/archive.zip'),
        'attachment; filename="my:bad*file?.zip"',
      );
      expect(name, 'my_bad_file_.zip');

      final utf8Name = UrlClassifier.extractFileName(
        Uri.parse('https://example.com/dl'),
        "attachment; filename*=UTF-8''%D9%85%D9%84%D9%81.pdf",
      );
      expect(utf8Name, 'ملف.pdf');
    });

    test('round-trips DownloadJob JSON', () {
      final job = DownloadJob(
        jobId: 'j1',
        url: 'https://example.com/test.zip',
        title: 'test.zip',
        kind: DownloadKind.directFile,
        format: 'file',
        quality: 'file',
        subtitles: 'none',
        isPlaylist: false,
        outputDir: 'C:\\Downloads',
        status: DownloadStatus.completed,
        percent: 100,
        createdAt: 1000,
        updatedAt: 2000,
        filepath: 'C:\\Downloads\\test.zip',
      );
      final parsed = DownloadJob.fromJson(job.toJson());
      expect(parsed.jobId, job.jobId);
      expect(parsed.kind, DownloadKind.directFile);
      expect(parsed.status, DownloadStatus.completed);
      expect(parsed.percent, 100);
    });
  });
}
