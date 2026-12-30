# Contributing to NovaFetch

Thank you for helping make **NovaFetch** better for the community!

## Project Structure
- `lib/domain/models/` — Immutable domain models
- `lib/data/services/` — Platform downloaders (`WindowsMediaService`, `AndroidMediaService`, `DirectDownloadService`, `UrlClassifier`)
- `lib/data/repositories/` — Unified `DownloadRepository`
- `lib/ui/` — MVVM views & ViewModels (Arabic RTL + English)
- `android/app/src/main/kotlin/` — Kotlin bridge to `youtubedl-android` (`yt-dlp` + `FFmpeg`)
- `browser-extension/` — Optional Chromium MV3 companion extension

## Local Checks Before Opening a PR
```bash
flutter pub get
flutter analyze
flutter test
```

## Ideas for Community Contributions
- Multi-segment / parallel chunk acceleration for large direct HTTP downloads
- Download scheduler / speed limiter
- Additional languages (French, Spanish, Turkish, etc.)
- Linux & macOS desktop targets
