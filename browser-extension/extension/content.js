(() => {
  const BTN_ID = "ytdl-pro-watch-btn";
  const MENU_ID = "ytdl-pro-quick-menu";
  const TOAST_ID = "ytdl-pro-toast";

  let menuOpen = false;
  let injectScheduled = false;

  const PRESETS = [
    { label: "أعلى جودة (4K / Best)", badge: "MP4", quality: "best", format: "mp4" },
    { label: "جودة عالية 1080p", badge: "FHD", quality: "1080", format: "mp4" },
    { label: "جودة متوسطة 720p", badge: "HD", quality: "720", format: "mp4" },
    { label: "جودة اقتصادية 480p", badge: "SD", quality: "480", format: "mp4" },
    { label: "صوت فقط (MP3 320k)", badge: "MP3", quality: "best", format: "mp3" },
  ];

  function isVideoPage() {
    const p = location.pathname;
    return p === "/watch" || p.startsWith("/shorts/") || p.startsWith("/live/");
  }

  function extractVideoId(rawUrl) {
    try {
      const u = new URL(rawUrl, location.origin);
      if (u.searchParams.get("v")) return u.searchParams.get("v");
      const shortsMatch = u.pathname.match(/^\/(?:shorts|live)\/([^/?#]+)/);
      if (shortsMatch) return shortsMatch[1];
      if (u.hostname === "youtu.be") return u.pathname.slice(1).split("/")[0];
    } catch (_) {}
    return null;
  }

  async function safeSendMessage(payload) {
    try {
      return await chrome.runtime.sendMessage(payload);
    } catch (err) {
      return {
        ok: false,
        error: "تم تحديث الإضافة — أعد تحميل صفحة يوتيوب ثم حاول مرة أخرى",
      };
    }
  }

  function getCurrentTitle() {
    const h1 =
      document.querySelector("h1.ytd-watch-metadata yt-formatted-string") ||
      document.querySelector("ytd-reel-video-renderer[is-active] h2") ||
      document.querySelector("h1.title");
    return h1?.textContent?.trim() || document.title.replace(" - YouTube", "").trim();
  }

  function closeMenu() {
    menuOpen = false;
    document.getElementById(MENU_ID)?.remove();
  }

  function createMenu(anchorEl) {
    closeMenu();
    menuOpen = true;

    const menu = document.createElement("div");
    menu.id = MENU_ID;
    menu.dir = "rtl";

    const header = document.createElement("div");
    header.className = "ytdl-menu-header";
    header.textContent = "اختر صيغة وجودة التحميل";
    menu.appendChild(header);

    for (const preset of PRESETS) {
      const item = document.createElement("button");
      item.type = "button";
      item.className = "ytdl-menu-item";

      const badge = document.createElement("span");
      badge.className = `ytdl-badge ${preset.format === "mp3" ? "ytdl-badge-audio" : ""}`;
      badge.textContent = preset.badge;

      const text = document.createElement("span");
      text.textContent = preset.label;

      item.append(text, badge);
      item.addEventListener("click", async (e) => {
        e.stopPropagation();
        closeMenu();
        await triggerQuickDownload(preset);
      });
      menu.appendChild(item);
    }

    const rect = anchorEl.getBoundingClientRect();
    menu.style.top = `${rect.bottom + window.scrollY + 8}px`;
    menu.style.left = `${Math.max(12, Math.min(window.innerWidth - 260, rect.left + window.scrollX))}px`;
    document.body.appendChild(menu);
  }

  async function triggerQuickDownload(preset) {
    const url = location.href;
    const title = getCurrentTitle();
    showToast({ title, status: "starting", percent: 0, message: "جاري بدء التحميل..." });

    const res = await safeSendMessage({
      type: "START_DOWNLOAD",
      url,
      title,
      quality: preset.quality,
      format: preset.format,
      subtitles: "none",
      isPlaylist: false,
    });

    if (!res?.ok) {
      showToast({
        title,
        status: "error",
        error: res?.error || "تأكد من تشغيل install_host.bat أولاً",
      });
    }
  }

  function showToast(job) {
    let toast = document.getElementById(TOAST_ID);
    if (!toast) {
      toast = document.createElement("div");
      toast.id = TOAST_ID;
      toast.dir = "rtl";
      document.body.appendChild(toast);
    }

    const pct = typeof job.percent === "number" ? Math.round(job.percent) : 0;
    const isDone = job.status === "completed";
    const isErr = job.status === "error" || job.status === "cancelled";

    toast.innerHTML = "";

    const topRow = document.createElement("div");
    topRow.className = "ytdl-toast-top";

    const titleEl = document.createElement("div");
    titleEl.className = "ytdl-toast-title";
    titleEl.textContent = job.title || "YouTube Download";

    const closeBtn = document.createElement("button");
    closeBtn.className = "ytdl-toast-close";
    closeBtn.textContent = "✕";
    closeBtn.onclick = () => toast.remove();

    topRow.append(titleEl, closeBtn);
    toast.appendChild(topRow);

    const statusEl = document.createElement("div");
    statusEl.className = "ytdl-toast-status";
    if (isDone) {
      statusEl.textContent = "اكتمل التحميل بنجاح ✓";
    } else if (isErr) {
      statusEl.textContent = job.error || "تعذر التحميل";
      statusEl.style.color = "#ff6b6b";
    } else if (job.status === "processing") {
      statusEl.textContent = "جاري دمج الصوت والصورة (FFmpeg)...";
    } else {
      const speedMb = job.speed ? ` • ${(job.speed / (1024 * 1024)).toFixed(1)} MB/s` : "";
      statusEl.textContent = `جاري التحميل... ${pct}%${speedMb}`;
    }
    toast.appendChild(statusEl);

    if (!isErr) {
      const barWrap = document.createElement("div");
      barWrap.className = "ytdl-toast-bar";
      const barFill = document.createElement("div");
      barFill.className = `ytdl-toast-bar-fill ${isDone ? "done" : ""}`;
      barFill.style.width = `${isDone ? 100 : pct}%`;
      barWrap.appendChild(barFill);
      toast.appendChild(barWrap);
    }

    if (isDone && (job.filepath || job.outputDir)) {
      const openBtn = document.createElement("button");
      openBtn.className = "ytdl-toast-action";
      openBtn.textContent = "فتح مكان الملف 📁";
      openBtn.onclick = () => {
        safeSendMessage({
          type: "OPEN_FOLDER",
          filepath: job.filepath || "",
          outputDir: job.outputDir || "",
        });
      };
      toast.appendChild(openBtn);
    }
  }

  function injectWatchButton() {
    if (!isVideoPage()) {
      document.getElementById(BTN_ID)?.remove();
      closeMenu();
      return;
    }

    if (document.getElementById(BTN_ID)) return;

    const actionsContainer =
      document.querySelector("ytd-watch-metadata #actions #top-level-buttons-computed") ||
      document.querySelector("ytd-watch-metadata #actions ytd-menu-renderer #top-level-buttons-computed") ||
      document.querySelector("#actions-inner #top-level-buttons-computed") ||
      document.querySelector("ytd-watch-metadata #actions") ||
      document.querySelector("ytd-reel-video-renderer[is-active] #actions");

    if (!actionsContainer) return;

    const btn = document.createElement("button");
    btn.id = BTN_ID;
    btn.type = "button";
    btn.title = "تحميل الفيديو (YouTube Downloader Pro)";
    btn.innerHTML = `
      <svg viewBox="0 0 24 24" width="18" height="18" fill="currentColor" aria-hidden="true">
        <path d="M12 3a1 1 0 0 1 1 1v9.59l2.3-2.3a1 1 0 1 1 1.4 1.42l-4 4a1 1 0 0 1-1.4 0l-4-4a1 1 0 1 1 1.4-1.42L11 13.59V4a1 1 0 0 1 1-1zm-7 14a1 1 0 0 1 1 1v1h12v-1a1 1 0 1 1 2 0v2a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1v-2a1 1 0 0 1 1-1z"/>
      </svg>
      <span>تحميل</span>
    `;

    btn.addEventListener("click", (e) => {
      e.stopPropagation();
      if (menuOpen) {
        closeMenu();
      } else {
        createMenu(btn);
      }
    });

    actionsContainer.prepend(btn);
  }

  function scheduleInject() {
    if (injectScheduled) return;
    injectScheduled = true;
    requestAnimationFrame(() => {
      injectScheduled = false;
      injectWatchButton();
    });
  }

  document.addEventListener("click", (e) => {
    const menu = document.getElementById(MENU_ID);
    const btn = document.getElementById(BTN_ID);
    if (menuOpen && menu && !menu.contains(e.target) && e.target !== btn && !btn?.contains(e.target)) {
      closeMenu();
    }
  });

  window.addEventListener("yt-navigate-finish", () => {
    document.getElementById(BTN_ID)?.remove();
    closeMenu();
    setTimeout(scheduleInject, 350);
  });

  chrome.runtime.onMessage.addListener((msg) => {
    if (msg?.type === "JOBS_UPDATED" && Array.isArray(msg.jobs) && msg.jobs.length > 0) {
      const currentId = extractVideoId(location.href);
      const matching = currentId
        ? msg.jobs.find((j) => extractVideoId(j.url) === currentId)
        : msg.jobs.find((j) => j.url === location.href);
      if (matching) {
        showToast(matching);
      }
    }
  });

  const observer = new MutationObserver(() => {
    if (isVideoPage() && !document.getElementById(BTN_ID)) {
      scheduleInject();
    }
  });
  observer.observe(document.documentElement, { childList: true, subtree: true });

  scheduleInject();
})();
