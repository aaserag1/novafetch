<div align="center">

# ⚡ NovaFetch

**أداة تحميل شاملة مفتوحة المصدر للويندوز والأندرويد — حمّل أي فيديو، صوت، أو ملف مباشر من الإنترنت بدون تعقيد!**

*Free & Open-Source Universal Downloader for Windows (`.exe`) & Android (`.apk`)*

[![Build & Release](https://github.com/aaserag1/novafetch/actions/workflows/release.yml/badge.svg)](https://github.com/aaserag1/novafetch/actions/workflows/release.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

[تحميل أحدث نسخة (Windows & Android)](https://github.com/aaserag1/novafetch/releases) • [ادعم المطور (InstaPay)](#-ادعم-المطور--support-the-developer) • [المساهمة في التطوير](CONTRIBUTING.md)

</div>

---

## ✨ المميزات / Features

- **تشغيل فوري بدون تعقيد:**
  - **نسخة ويندوز (`NovaFetch-Setup.exe` أو Portable `.zip`):** تأتي مدمجة بمحركات `yt-dlp` و `FFmpeg` جاهزة للعمل مباشرة بضغطة واحدة (لا تحتاج تثبيت Python أو إعدادات يدوية).
  - **نسخة أندرويد (`NovaFetch-Android.apk`):** مبنية بـ Flutter + `youtubedl-android` مع دعم زر **مشاركة (Share)** من يوتيوب أو تيك توك أو المتصفح مباشرة إلى NovaFetch!
- **تحميل أي شيء من الإنترنت:**
  - **1000+ موقع فيديو وصوت:** YouTube (حتى **4K 2160p** و**1080p** و**Shorts** و**Playlists**)، TikTok، Instagram، Facebook، X (Twitter)، Reddit، SoundCloud، Vimeo، وغيرها.
  - **تحميل الملفات المباشرة (Direct Files):** أي رابط مباشر لملفات `ZIP`, `RAR`, `EXE`, `APK`, `PDF`, `ISO`, صور، أو مستندات مع كشف تلقائي ذكي لنوع الرابط واسم الملف.
  - **تحويل صوتي عالي الجودة:** استخراج `MP3` و `M4A` مع تضمين الغلاف والبيانات الوصفية.
  - **تضمين الترجمة:** دعم تحميل وتضمين الترجمة العربية والإنجليزية.
- **واجهة حديثة ثنائية اللغة:** دعم كامل للغة **العربية (RTL)** و**الإنجليزية (LTR)** مع الوضع الداكن والفاتح.
- **إضافة متصفح اختيارية (`browser-extension/`):** مرفقة لمن يفضل زر التحميل المدمج داخل صفحات يوتيوب في Chrome / Edge / Brave.

---

## 📥 التحميل والتشغيل للمستخدمين (بدون برمجة)

1. افتح صفحة **[Releases](https://github.com/aaserag1/novafetch/releases)**.
2. اختر ما يناسب جهازك:
   - **للويندوز (تثبيت عادي):** حمّل `NovaFetch-Setup.exe` وشغّله.
   - **للويندوز (نسخة محمولة بدون تثبيت):** حمّل `NovaFetch-Windows-Portable.zip` وفك الضغط وشغّل `novafetch.exe`.
   - **للأندرويد:** حمّل `NovaFetch-Android.apk` وثبّته على هاتفك.
3. الصق أي رابط واضغط **فحص** أو **ابدأ التحميل الآن**!

---

## ❤️ ادعم المطور / Support the Developer

إذا ساعدك **NovaFetch** وتحب تدعم استمرار تطويره وإضافة مميزات جديدة مجاناً للجميع:

- **الدعم المباشر عبر InstaPay:**
  🔗 **[اضغط هنا للدعم عبر InstaPay](https://ipn.eg/S/aadelserag00/instapay/68qwrB)**
- **عنوان InstaPay:** `aadelserag00@instapay`

> يوجد أيضاً زر **"ادعم المطور"** و QR Code مدمج داخل التطبيق على الويندوز والأندرويد.

---

## 🛠️ البناء من المصدر للمطورين (Build from Source)

### المتطلبات
- Flutter SDK (`3.27+`)
- للويندوز: Visual Studio مع حزمة `Desktop development with C++`
- للأندرويد: Android SDK + Java 17

### أوامر التشغيل
```bash
git clone https://github.com/aaserag1/novafetch.git
cd novafetch
flutter pub get
flutter analyze
flutter test

# بناء نسخة الأندرويد
flutter build apk --release

# بناء نسخة الويندوز
flutter build windows --release
```

> **ملاحظة للبناء التلقائي عبر GitHub Actions:** يوجد ملف جاهز في [`packaging/github-workflows/release.yml`](packaging/github-workflows/release.yml) — انسخه إلى `.github/workflows/release.yml` من واجهة GitHub (أو بصلاحية `workflow`) ليقوم ببناء `NovaFetch-Setup.exe` و `NovaFetch-Windows-Portable.zip` و `NovaFetch-Android.apk` تلقائياً عند كل إصدار.

---

## 🤝 المساهمة (Contributing)

المشروع مفتوح المصدر للجميع تحت رخصة **MIT**.
نرحب بأي Pull Requests أو اقتراحات في [Issues](https://github.com/aaserag1/novafetch/issues) — راجع [CONTRIBUTING.md](CONTRIBUTING.md).
