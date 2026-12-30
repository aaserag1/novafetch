import '../../domain/models/app_settings.dart';

class SupportConstants {
  static const String instaPayUrl =
      'https://ipn.eg/S/aadelserag00/instapay/68qwrB';
  static const String instaPayHandle = 'aadelserag00@instapay';
  static const String developerName = 'Adel Serag';
  static const String githubRepoUrl = 'https://github.com/aaserag1/novafetch';
}

class AppStrings {
  AppStrings(this.lang);

  final AppLanguage lang;
  bool get isAr => lang == AppLanguage.ar;

  String get appName => 'NovaFetch';
  String get appTagline => isAr
      ? 'حمّل أي فيديو أو صوت أو ملف من الإنترنت بضغطة واحدة'
      : 'Download any video, audio, or file from the web in one click';

  String get navDownload => isAr ? 'التحميل' : 'Download';
  String get navQueue => isAr ? 'التحميلات' : 'Downloads';
  String get navSettings => isAr ? 'الإعدادات' : 'Settings';

  String get donateTitle => isAr ? 'ادعم المطور' : 'Support Developer';
  String get donateSubtitle => isAr
      ? 'إذا أعجبك NovaFetch وساعدك، يمكنك دعم استمرار تطويره وتحديثه مجاناً للجميع عبر InstaPay.'
      : 'If NovaFetch helps you, support continued free open-source updates via InstaPay.';
  String get donateInstaPayBtn =>
      isAr ? 'ادعم عبر InstaPay' : 'Donate via InstaPay';
  String get copyInstaPay =>
      isAr ? 'نسخ حساب InstaPay' : 'Copy InstaPay Handle';
  String get copiedInstaPay =>
      isAr ? 'تم نسخ حساب InstaPay ✓' : 'InstaPay handle copied ✓';
  String get scanQrHint => isAr
      ? 'امسح الكود بكاميرا تطبيق InstaPay أو اضغط الزر بالأسفل'
      : 'Scan QR with InstaPay app or tap the button below';

  String get urlHint => isAr
      ? 'الصق رابط يوتيوب، تيك توك، فيسبوك، إنستجرام أو أي ملف مباشر...'
      : 'Paste YouTube, TikTok, Instagram, X, or any direct file URL...';
  String get pasteBtn => isAr ? 'لصق' : 'Paste';
  String get inspectBtn => isAr ? 'فحص' : 'Inspect';
  String get inspecting => isAr ? 'جاري فحص الرابط...' : 'Inspecting link...';
  String get invalidUrl =>
      isAr ? 'من فضلك أدخل رابط صحيح يبدأ بـ http' : 'Enter a valid http(s) URL';

  String get modeAuto => isAr ? 'تلقائي ذكي' : 'Smart Auto';
  String get modeMedia => isAr ? 'فيديو / صوت' : 'Media / Video';
  String get modeDirect => isAr ? 'ملف مباشر' : 'Direct File';

  String get formatMp4 => isAr ? 'فيديو MP4' : 'Video MP4';
  String get formatMp3 => isAr ? 'صوت MP3' : 'Audio MP3';
  String get formatM4a => isAr ? 'صوت M4A' : 'Audio M4A';
  String get qualityLabel => isAr ? 'الجودة' : 'Quality';
  String get qualityBest => isAr ? 'أعلى جودة متاحة' : 'Best available';
  String get subtitlesLabel => isAr ? 'الترجمة' : 'Subtitles';
  String get subNone => isAr ? 'بدون ترجمة' : 'No subtitles';
  String get subAr => isAr ? 'العربية (ar)' : 'Arabic (ar)';
  String get subEn => isAr ? 'الإنجليزية (en)' : 'English (en)';
  String get subBoth => isAr ? 'العربية + الإنجليزية' : 'Arabic + English';
  String get playlistLabel =>
      isAr ? 'تحميل قائمة التشغيل (Playlist) بالكامل' : 'Download entire playlist';

  String get downloadFolder => isAr ? 'مجلد الحفظ' : 'Save folder';
  String get changeFolder => isAr ? 'تغيير' : 'Change';
  String get openFolder => isAr ? 'فتح المجلد' : 'Open folder';
  String get openFile => isAr ? 'فتح الملف' : 'Open file';
  String get startDownload => isAr ? 'ابدأ التحميل الآن' : 'Start Download';
  String get directFileReady => isAr
      ? 'ملف مباشر جاهز للتحميل السريع'
      : 'Direct file ready for fast download';

  String get emptyQueue => isAr
      ? 'لا توجد تحميلات حتى الآن — الصق أي رابط للبدء'
      : 'No downloads yet — paste any URL to get started';
  String get clearCompleted => isAr ? 'مسح المكتمل' : 'Clear finished';
  String get cancel => isAr ? 'إلغاء' : 'Cancel';
  String get retry => isAr ? 'إعادة المحاولة' : 'Retry';
  String get completed => isAr ? 'اكتمل التحميل ✓' : 'Completed ✓';
  String get cancelled => isAr ? 'تم الإلغاء' : 'Cancelled';
  String get processing =>
      isAr ? 'جاري الدمج والمعالجة (FFmpeg)...' : 'Merging & processing...';

  String get engineSection =>
      isAr ? 'محرك التحميل (yt-dlp + FFmpeg)' : 'Download Engine';
  String get engineReady => isAr ? 'جاهز للعمل ✓' : 'Ready ✓';
  String get engineMissing =>
      isAr ? 'محرك yt-dlp غير مثبت بعد' : 'yt-dlp engine not installed yet';
  String get installOrUpdateEngine =>
      isAr ? 'تثبيت / تحديث المحرك' : 'Install / Update Engine';
  String get updatingEngine =>
      isAr ? 'جاري التنزيل والتحديث...' : 'Downloading & updating...';
  String get languageLabel => isAr ? 'اللغة' : 'Language';
  String get themeLabel => isAr ? 'المظهر' : 'Theme';
  String get themeDark => isAr ? 'داكن' : 'Dark';
  String get themeLight => isAr ? 'فاتح' : 'Light';
  String get themeSystem => isAr ? 'تلقائي' : 'System';
  String get openSourceTitle =>
      isAr ? 'مشروع مفتوح المصدر للمجتمع' : 'Open Source Community Project';
  String get openSourceDesc => isAr
      ? 'كود البرنامج متاح بالكامل على GitHub للمطورين والمساهمين.'
      : 'Full source code is open on GitHub for community contributions.';
  String get openGithub => isAr ? 'فتح مستودع GitHub' : 'Open GitHub Repo';
}
