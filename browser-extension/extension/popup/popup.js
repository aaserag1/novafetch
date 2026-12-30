const els = {
  hostStatus: document.getElementById("hostStatus"),
  hostStatusText: document.getElementById("hostStatusText"),
  setupCard: document.getElementById("setupCard"),
  copyExtIdBtn: document.getElementById("copyExtIdBtn"),
  retryPingBtn: document.getElementById("retryPingBtn"),
  extIdLabel: document.getElementById("extIdLabel"),
  engineBar: document.getElementById("engineBar"),
  ytdlpVerPill: document.getElementById("ytdlpVerPill"),
  ffmpegPill: document.getElementById("ffmpegPill"),
  updateEngineBtn: document.getElementById("updateEngineBtn"),
  urlInput: document.getElementById("urlInput"),
  fetchBtn: document.getElementById("fetchBtn"),
  videoCard: document.getElementById("videoCard"),
  videoThumb: document.getElementById("videoThumb"),
  videoTitle: document.getElementById("videoTitle"),
  videoChannel: document.getElementById("videoChannel"),
  videoDuration: document.getElementById("videoDuration"),
  infoError: document.getElementById("infoError"),
  formatTabs: document.getElementById("formatTabs"),
  videoOptionsGroup: document.getElementById("videoOptionsGroup"),
  qualitySelect: document.getElementById("qualitySelect"),
  subtitleSelect: document.getElementById("subtitleSelect"),
  playlistRow: document.getElementById("playlistRow"),
  playlistCheckbox: document.getElementById("playlistCheckbox"),
  folderPath: document.getElementById("folderPath"),
  pickFolderBtn: document.getElementById("pickFolderBtn"),
  openFolderBtn: document.getElementById("openFolderBtn"),
  downloadBtn: document.getElementById("downloadBtn"),
  clearDoneBtn: document.getElementById("clearDoneBtn"),
  jobsList: document.getElementById("jobsList"),
};

let selectedFormat = "mp4";
let currentVideoMeta = null;
let currentSettings = {};
let hostConnected = false;

function formatDuration(sec) {
  if (!sec || sec <= 0) return "";
  const h = Math.floor(sec / 3600);
  const m = Math.floor((sec % 3600) / 60);
  const s = Math.floor(sec % 60);
  if (h > 0) return `${h}:${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}`;
  return `${m}:${String(s).padStart(2, "0")}`;
}

function isYouTubeUrl(url) {
  return /^https?:\/\/(www\.|m\.)?(youtube\.com|youtu\.be)\//i.test(url || "");
}

function checkPlaylistFlag(url) {
  try {
    const u = new URL(url);
    const hasList = Boolean(u.searchParams.get("list"));
    els.playlistRow.classList.toggle("hidden", !hasList);
    if (u.pathname === "/playlist") {
      els.playlistCheckbox.checked = true;
    }
  } catch {
    els.playlistRow.classList.add("hidden");
  }
}

async function pingHost() {
  els.hostStatus.className = "host-status";
  els.hostStatusText.textContent = "جاري الفحص...";

  const res = await chrome.runtime.sendMessage({ type: "PING_HOST" }).catch(() => null);
  if (res?.ok) {
    hostConnected = true;
    els.hostStatus.className = "host-status connected";
    els.hostStatusText.textContent = "متصل ✓";
    els.setupCard.classList.add("hidden");
    els.engineBar.classList.remove("hidden");

    els.ytdlpVerPill.textContent = `yt-dlp ${res.ytdlpVersion}`;
    els.ytdlpVerPill.className = "pill ok";

    els.ffmpegPill.textContent = res.ffmpegAvailable ? "FFmpeg ✓" : "FFmpeg مفقود";
    els.ffmpegPill.className = `pill ${res.ffmpegAvailable ? "ok" : "warn"}`;

    if (!currentSettings.outputDir && res.defaultDownloadDir) {
      els.folderPath.textContent = res.defaultDownloadDir;
    }
    return true;
  } else {
    hostConnected = false;
    els.hostStatus.className = "host-status error";
    els.hostStatusText.textContent = "غير متصل";
    els.setupCard.classList.remove("hidden");
    els.engineBar.classList.add("hidden");
    els.extIdLabel.textContent = `ID: ${chrome.runtime.id}`;
    return false;
  }
}

function populateQualities(availableQualities) {
  const labels = {
    2160: "2160p (4K UHD)",
    1440: "1440p (2K QHD)",
    1080: "1080p (Full HD)",
    720: "720p (HD)",
    480: "480p (SD)",
    360: "360p",
    240: "240p",
  };
  const prev = els.qualitySelect.value || "1080";
  els.qualitySelect.innerHTML = "";

  const bestOpt = document.createElement("option");
  bestOpt.value = "best";
  bestOpt.textContent = "أعلى جودة متاحة";
  els.qualitySelect.appendChild(bestOpt);

  const tiers = availableQualities?.length ? availableQualities : [2160, 1440, 1080, 720, 480, 360];
  for (const h of tiers) {
    const opt = document.createElement("option");
    opt.value = String(h);
    opt.textContent = labels[h] || `${h}p`;
    els.qualitySelect.appendChild(opt);
  }

  if ([...els.qualitySelect.options].some((o) => o.value === prev)) {
    els.qualitySelect.value = prev;
  } else if (tiers.includes(1080)) {
    els.qualitySelect.value = "1080";
  } else {
    els.qualitySelect.value = "best";
  }
}

async function fetchVideoInfo() {
  const url = els.urlInput.value.trim();
  els.infoError.classList.add("hidden");
  if (!isYouTubeUrl(url)) {
    els.infoError.textContent = "من فضلك أدخل رابط يوتيوب صحيح";
    els.infoError.classList.remove("hidden");
    return;
  }
  checkPlaylistFlag(url);
  if (!hostConnected) return;

  els.fetchBtn.disabled = true;
  els.fetchBtn.textContent = "...";

  const res = await chrome.runtime.sendMessage({ type: "GET_VIDEO_INFO", url }).catch(() => null);
  els.fetchBtn.disabled = false;
  els.fetchBtn.textContent = "جلب";

  if (!res?.ok || !res.video) {
    els.videoCard.classList.add("hidden");
    els.infoError.textContent = res?.error || "تعذر جلب تفاصيل الفيديو";
    els.infoError.classList.remove("hidden");
    return;
  }

  currentVideoMeta = res.video;
  els.videoThumb.src = res.video.thumbnail || "";
  els.videoTitle.textContent = res.video.title;
  els.videoChannel.textContent = res.video.uploader || "";
  els.videoDuration.textContent = formatDuration(res.video.duration);
  els.videoCard.classList.remove("hidden");
  populateQualities(res.video.availableQualities);
}

function renderJobs(jobs) {
  if (!jobs || jobs.length === 0) {
    els.jobsList.innerHTML = '<div class="empty-state">لا توجد تحميلات حالياً</div>';
    return;
  }

  els.jobsList.innerHTML = "";
  for (const job of jobs) {
    const item = document.createElement("div");
    item.className = "job-item";

    const top = document.createElement("div");
    top.className = "job-top";

    const title = document.createElement("div");
    title.className = "job-title";
    title.textContent = job.title || job.url;

    const badge = document.createElement("span");
    badge.className = "job-badge";
    badge.textContent = job.format === "mp3" || job.format === "m4a"
      ? job.format.toUpperCase()
      : job.quality === "best" ? "BEST" : `${job.quality}p`;

    top.append(title, badge);
    item.appendChild(top);

    const isActive = job.status === "starting" || job.status === "downloading" || job.status === "processing";
    const isDone = job.status === "completed";
    const pct = isDone ? 100 : typeof job.percent === "number" ? Math.round(job.percent) : 0;

    if (isActive || isDone) {
      const bar = document.createElement("div");
      bar.className = "job-progress-bar";
      const fill = document.createElement("div");
      fill.className = `job-progress-fill ${isDone ? "done" : ""}`;
      fill.style.width = `${pct}%`;
      bar.appendChild(fill);
      item.appendChild(bar);
    }

    const bottom = document.createElement("div");
    bottom.className = "job-bottom";

    const statusText = document.createElement("span");
    if (isDone) {
      statusText.textContent = "اكتمل التحميل ✓";
      statusText.style.color = "#86efac";
    } else if (job.status === "error") {
      statusText.textContent = job.error || "فشل التحميل";
      statusText.style.color = "#fca5a5";
    } else if (job.status === "cancelled") {
      statusText.textContent = "ملغي";
    } else if (job.status === "processing") {
      statusText.textContent = "جاري الدمج (FFmpeg)...";
    } else {
      const speedMb = job.speed ? ` • ${(job.speed / (1024 * 1024)).toFixed(1)} MB/s` : "";
      const eta = typeof job.eta === "number" ? ` • متبقي ${job.eta}ث` : "";
      statusText.textContent = `${pct}%${speedMb}${eta}`;
    }

    const actions = document.createElement("div");
    actions.className = "job-actions";

    if (isActive) {
      const cancelBtn = document.createElement("button");
      cancelBtn.className = "btn-mini";
      cancelBtn.textContent = "إلغاء";
      cancelBtn.onclick = () => chrome.runtime.sendMessage({ type: "CANCEL_DOWNLOAD", jobId: job.jobId });
      actions.appendChild(cancelBtn);
    } else if (isDone) {
      const openBtn = document.createElement("button");
      openBtn.className = "btn-mini";
      openBtn.textContent = "فتح المجلد";
      openBtn.onclick = () =>
        chrome.runtime.sendMessage({
          type: "OPEN_FOLDER",
          filepath: job.filepath || "",
          outputDir: job.outputDir || "",
        });
      actions.appendChild(openBtn);
    }

    bottom.append(statusText, actions);
    item.appendChild(bottom);
    els.jobsList.appendChild(item);
  }
}

async function init() {
  // Load stored state & settings
  const stateRes = await chrome.runtime.sendMessage({ type: "GET_STATE" });
  if (stateRes?.ok) {
    currentSettings = stateRes.settings || {};
    if (currentSettings.outputDir) {
      els.folderPath.textContent = currentSettings.outputDir;
    }
    if (currentSettings.lastFormat) {
      selectFormatTab(currentSettings.lastFormat);
    }
    if (currentSettings.lastQuality) {
      els.qualitySelect.value = currentSettings.lastQuality;
    }
    renderJobs(stateRes.jobs || []);
  }

  // Get active tab URL
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  if (tab?.url && isYouTubeUrl(tab.url)) {
    els.urlInput.value = tab.url;
    checkPlaylistFlag(tab.url);
  }

  await pingHost();
  if (hostConnected && isYouTubeUrl(els.urlInput.value)) {
    fetchVideoInfo();
  }
}

function selectFormatTab(fmt) {
  selectedFormat = fmt;
  for (const btn of els.formatTabs.querySelectorAll(".tab-btn")) {
    btn.classList.toggle("active", btn.dataset.format === fmt);
  }
  const isAudio = fmt === "mp3" || fmt === "m4a";
  els.videoOptionsGroup.classList.toggle("hidden", isAudio);
}

els.formatTabs.addEventListener("click", (e) => {
  const btn = e.target.closest(".tab-btn");
  if (!btn) return;
  selectFormatTab(btn.dataset.format);
});

els.fetchBtn.addEventListener("click", fetchVideoInfo);
els.urlInput.addEventListener("keydown", (e) => {
  if (e.key === "Enter") fetchVideoInfo();
});

els.downloadBtn.addEventListener("click", async () => {
  const url = els.urlInput.value.trim();
  els.infoError.classList.add("hidden");
  if (!isYouTubeUrl(url)) {
    els.infoError.textContent = "من فضلك أدخل رابط يوتيوب صحيح";
    els.infoError.classList.remove("hidden");
    return;
  }
  if (!hostConnected) {
    els.setupCard.classList.remove("hidden");
    return;
  }

  const quality = els.qualitySelect.value;
  const subtitles = els.subtitleSelect.value;
  const isPlaylist = !els.playlistRow.classList.contains("hidden") && els.playlistCheckbox.checked;

  currentSettings = {
    ...currentSettings,
    lastFormat: selectedFormat,
    lastQuality: quality,
  };
  await chrome.storage.local.set({ yt_settings: currentSettings });

  els.downloadBtn.disabled = true;
  const res = await chrome.runtime.sendMessage({
    type: "START_DOWNLOAD",
    url,
    title: currentVideoMeta?.title || url,
    quality,
    format: selectedFormat,
    subtitles,
    isPlaylist,
    outputDir: currentSettings.outputDir || "",
  });
  els.downloadBtn.disabled = false;

  if (!res?.ok) {
    els.infoError.textContent = res?.error || "تعذر بدء التحميل";
    els.infoError.classList.remove("hidden");
  }
});

els.pickFolderBtn.addEventListener("click", async () => {
  const res = await chrome.runtime.sendMessage({ type: "PICK_FOLDER" });
  if (res?.ok && res.path) {
    currentSettings.outputDir = res.path;
    els.folderPath.textContent = res.path;
  }
});

els.openFolderBtn.addEventListener("click", () => {
  chrome.runtime.sendMessage({
    type: "OPEN_FOLDER",
    outputDir: currentSettings.outputDir || "",
  });
});

els.clearDoneBtn.addEventListener("click", async () => {
  const res = await chrome.runtime.sendMessage({ type: "CLEAR_COMPLETED" });
  if (res?.ok) renderJobs(res.jobs || []);
});

els.copyExtIdBtn.addEventListener("click", async () => {
  await navigator.clipboard.writeText(chrome.runtime.id);
  els.copyExtIdBtn.textContent = "تم النسخ ✓";
  setTimeout(() => {
    els.copyExtIdBtn.textContent = "نسخ ID الإضافة";
  }, 1500);
});

els.retryPingBtn.addEventListener("click", async () => {
  const ok = await pingHost();
  if (ok && isYouTubeUrl(els.urlInput.value)) {
    fetchVideoInfo();
  }
});

els.updateEngineBtn.addEventListener("click", async () => {
  els.updateEngineBtn.textContent = "جاري التحديث...";
  const res = await chrome.runtime.sendMessage({ type: "UPDATE_YTDLP" });
  els.updateEngineBtn.textContent = "تحديث المحرك ↻";
  if (res?.ok && res.ytdlpVersion) {
    els.ytdlpVerPill.textContent = `yt-dlp ${res.ytdlpVersion}`;
  }
});

chrome.runtime.onMessage.addListener((msg) => {
  if (msg?.type === "JOBS_UPDATED") {
    renderJobs(msg.jobs || []);
  }
});

init();
