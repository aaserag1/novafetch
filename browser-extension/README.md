# YouTube Downloader Pro (Chrome / Edge / Brave Extension)

إكستنشن لتحميل أي فيديو من يوتيوب بأعلى جودة (**4K / 2K / 1080p / 720p / MP3 / M4A**) مع دعم الترجمة وقوائم التشغيل، مبنية على **Manifest V3** + **yt-dlp** + **FFmpeg** عبر Chrome Native Messaging.

## خطوات التثبيت والتشغيل (مرة واحدة فقط)

### 1) إضافة الإكستنشن في المتصفح
1. افتح المتصفح واذهب إلى صفحة الإضافات:
   - **Chrome**: `chrome://extensions`
   - **Edge**: `edge://extensions`
   - **Brave**: `brave://extensions`
2. فعّل **وضع المطور (Developer mode)**.
3. اضغط **Load unpacked** (تحميل إضافة غير مضغوطة) واختر المجلد:
   `D:\yt-downloader-extension\extension`
4. لأن الإضافة تحتوي على مفتاح ثابت (`key`)، فسيكون معرّف الإضافة دائماً:
   `dpenbdfhcghhncafehiklfonmgncmlpm`

### 2) تفعيل المشغل المحلي (Native Messaging Host)
1. شغّل الملف التالي بالضغط عليه مرتين:
   `D:\yt-downloader-extension\native-host\install_host.bat`
2. سيقوم تلقائياً بتسجيل المشغل في المتصفح (Chrome / Edge / Brave / Chromium / Vivaldi / Opera / Arc) وربطه ببيئة `yt-dlp[default]` و `FFmpeg`.

## المميزات
- **زر تحميل مدمج داخل صفحة يوتيوب** (بجانب زر الإعجاب/المشاركة، وفي Shorts أيضاً).
- **نافذة الإضافة (Popup)**:
  - تكتشف الفيديو المفتوح تلقائياً وتجلب الجودات المتاحة له.
  - اختيار الصيغة: `MP4` / `MP3` / `M4A`.
  - اختيار الجودة حتى `4K (2160p)` أو أعلى جودة متاحة.
  - تضمين الترجمة العربية أو الإنجليزية داخل الفيديو.
  - دعم قوائم التشغيل (Playlists).
  - متابعة التقدم لحظياً مع سرعة التحميل والوقت المتبقي وزر فتح المجلد بعد الانتهاء.
  - زر تحديث `yt-dlp` مباشرة من داخل الإضافة عند الحاجة.
