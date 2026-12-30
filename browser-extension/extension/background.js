const HOST_NAME = "com.dola.yt_downloader";
const MAX_HISTORY = 25;

let nativePort = null;
const pendingRequests = new Map();
let jobWriteQueue = Promise.resolve();

function makeId(prefix = "req") {
  return `${prefix}_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
}

function enqueueJobWrite(fn) {
  const next = jobWriteQueue.then(fn, fn);
  jobWriteQueue = next.catch(() => {});
  return next;
}

async function getJobs() {
  const { yt_jobs = [] } = await chrome.storage.local.get("yt_jobs");
  return yt_jobs;
}

async function saveJobs(jobs) {
  const trimmed = jobs.slice(0, MAX_HISTORY);
  await chrome.storage.local.set({ yt_jobs: trimmed });
  await updateBadge(trimmed);
  broadcastState(trimmed);
  return trimmed;
}

function updateJob(jobId, patch) {
  return enqueueJobWrite(async () => {
    const jobs = await getJobs();
    const idx = jobs.findIndex((j) => j.jobId === jobId);
    if (idx === -1) return jobs;
    jobs[idx] = { ...jobs[idx], ...patch, updatedAt: Date.now() };
    return saveJobs(jobs);
  });
}

function reconcileOrphanedJobs(errorMsg = "توقف التحميل لانقطاع الاتصال بالمشغل المحلي") {
  if (nativePort) return getJobs();
  return enqueueJobWrite(async () => {
    const jobs = await getJobs();
    let changed = false;
    const updated = jobs.map((j) => {
      if (j.status === "starting" || j.status === "downloading" || j.status === "processing") {
        changed = true;
        return { ...j, status: "error", error: errorMsg, updatedAt: Date.now() };
      }
      return j;
    });
    return changed ? saveJobs(updated) : jobs;
  });
}

async function updateBadge(jobs) {
  const active = jobs.filter((j) => j.status === "starting" || j.status === "downloading" || j.status === "processing");
  if (active.length === 0) {
    await chrome.action.setBadgeText({ text: "" });
    return;
  }
  const top = active[0];
  const label = typeof top.percent === "number" ? `${Math.round(top.percent)}%` : `${active.length}`;
  await chrome.action.setBadgeBackgroundColor({ color: "#ff0033" });
  await chrome.action.setBadgeText({ text: label });
}

function broadcastState(jobs) {
  chrome.runtime.sendMessage({ type: "JOBS_UPDATED", jobs }).catch(() => {});
  chrome.tabs.query({ url: ["https://www.youtube.com/*", "https://m.youtube.com/*"] }).then((tabs) => {
    for (const tab of tabs) {
      if (tab.id) {
        chrome.tabs.sendMessage(tab.id, { type: "JOBS_UPDATED", jobs }).catch(() => {});
      }
    }
  }).catch(() => {});
}

function ensurePort() {
  if (nativePort) return nativePort;

  nativePort = chrome.runtime.connectNative(HOST_NAME);

  nativePort.onMessage.addListener(async (msg) => {
    if (!msg) return;

    // Resolve one-shot request promises
    if (msg.requestId && pendingRequests.has(msg.requestId)) {
      const { resolve, timer } = pendingRequests.get(msg.requestId);
      clearTimeout(timer);
      pendingRequests.delete(msg.requestId);
      resolve(msg);
      return;
    }

    // Handle streaming download events
    if (msg.type === "download_progress" && msg.jobId) {
      const patch = {
        status: msg.status || "downloading",
        message: msg.message || "",
      };
      if (typeof msg.percent === "number") patch.percent = msg.percent;
      if (typeof msg.speed === "number") patch.speed = msg.speed;
      if (typeof msg.eta === "number") patch.eta = msg.eta;
      if (msg.title) patch.title = msg.title;
      await updateJob(msg.jobId, patch);
    } else if (msg.type === "download_complete" && msg.jobId) {
      const patch = {
        status: msg.ok ? "completed" : msg.cancelled ? "cancelled" : "error",
        filepath: msg.filepath || "",
        outputDir: msg.outputDir || "",
        error: msg.error || "",
      };
      if (msg.ok) patch.percent = 100;
      if (msg.title) patch.title = msg.title;

      const jobs = await updateJob(msg.jobId, patch);

      const finishedJob = jobs.find((j) => j.jobId === msg.jobId);
      if (msg.ok) {
        chrome.notifications.create(`done_${msg.jobId}`, {
          type: "basic",
          iconUrl: "icons/icon-128.png",
          title: "اكتمل التحميل ✓",
          message: finishedJob?.title || "تم حفظ الفيديو بنجاح",
        });
      } else if (!msg.cancelled) {
        chrome.notifications.create(`err_${msg.jobId}`, {
          type: "basic",
          iconUrl: "icons/icon-128.png",
          title: "تعذر التحميل",
          message: msg.error || "حدث خطأ أثناء تحميل الفيديو",
        });
      }
    }
  });

  nativePort.onDisconnect.addListener(async () => {
    const err = chrome.runtime.lastError?.message || "انقطع الاتصال بالمشغل المحلي";
    nativePort = null;
    for (const [reqId, pending] of pendingRequests.entries()) {
      clearTimeout(pending.timer);
      pending.resolve({ ok: false, error: err, disconnected: true });
      pendingRequests.delete(reqId);
    }
    await reconcileOrphanedJobs(err);
  });

  return nativePort;
}

function sendNativeRequest(payload, timeoutMs = 45000) {
  return new Promise((resolve) => {
    try {
      const port = ensurePort();
      const requestId = payload.requestId || makeId("req");
      const timer = setTimeout(() => {
        pendingRequests.delete(requestId);
        resolve({ ok: false, error: "انتهت مهلة الاتصال بالمشغل المحلي" });
      }, timeoutMs);

      pendingRequests.set(requestId, { resolve, timer });
      port.postMessage({ ...payload, requestId });
    } catch (err) {
      resolve({ ok: false, error: err.message || "تعذر تشغيل المشغل المحلي", disconnected: true });
    }
  });
}

chrome.runtime.onMessage.addListener((message, _sender, sendResponse) => {
  (async () => {
    try {
      switch (message?.type) {
        case "PING_HOST": {
          const res = await sendNativeRequest({ action: "ping" }, 8000);
          sendResponse(res);
          break;
        }
        case "GET_VIDEO_INFO": {
          const res = await sendNativeRequest({ action: "get_info", url: message.url }, 45000);
          sendResponse(res);
          break;
        }
        case "START_DOWNLOAD": {
          const { yt_settings = {} } = await chrome.storage.local.get("yt_settings");
          const jobId = makeId("job");
          const newJob = {
            jobId,
            url: message.url,
            title: message.title || message.url,
            quality: message.quality || "1080",
            format: message.format || "mp4",
            subtitles: message.subtitles || "none",
            isPlaylist: Boolean(message.isPlaylist),
            outputDir: message.outputDir || yt_settings.outputDir || "",
            status: "starting",
            percent: 0,
            speed: null,
            eta: null,
            filepath: "",
            error: "",
            createdAt: Date.now(),
            updatedAt: Date.now(),
          };

          await enqueueJobWrite(async () => {
            const jobs = await getJobs();
            await saveJobs([newJob, ...jobs]);
          });

          try {
            const port = ensurePort();
            port.postMessage({
              action: "download",
              jobId,
              url: newJob.url,
              quality: newJob.quality,
              format: newJob.format,
              subtitles: newJob.subtitles,
              isPlaylist: newJob.isPlaylist,
              outputDir: newJob.outputDir,
            });
            sendResponse({ ok: true, job: newJob });
          } catch (err) {
            await updateJob(jobId, { status: "error", error: err.message });
            sendResponse({ ok: false, error: err.message });
          }
          break;
        }
        case "CANCEL_DOWNLOAD": {
          try {
            const port = ensurePort();
            port.postMessage({ action: "cancel", jobId: message.jobId });
          } catch (_) {}
          await updateJob(message.jobId, { status: "cancelled", error: "تم إلغاء التحميل" });
          sendResponse({ ok: true });
          break;
        }
        case "OPEN_FOLDER": {
          const res = await sendNativeRequest(
            {
              action: "open_folder",
              filepath: message.filepath || "",
              outputDir: message.outputDir || "",
            },
            8000
          );
          sendResponse(res);
          break;
        }
        case "PICK_FOLDER": {
          const res = await sendNativeRequest({ action: "pick_folder" }, 120000);
          if (res.ok && res.path) {
            const { yt_settings = {} } = await chrome.storage.local.get("yt_settings");
            await chrome.storage.local.set({
              yt_settings: { ...yt_settings, outputDir: res.path },
            });
          }
          sendResponse(res);
          break;
        }
        case "UPDATE_YTDLP": {
          const res = await sendNativeRequest({ action: "update_ytdlp" }, 120000);
          sendResponse(res);
          break;
        }
        case "GET_STATE": {
          const jobs = await reconcileOrphanedJobs();
          const { yt_settings = {} } = await chrome.storage.local.get("yt_settings");
          sendResponse({ ok: true, jobs, settings: yt_settings });
          break;
        }
        case "CLEAR_COMPLETED": {
          const remaining = await enqueueJobWrite(async () => {
            const jobs = await getJobs();
            const active = jobs.filter(
              (j) => j.status === "starting" || j.status === "downloading" || j.status === "processing"
            );
            return saveJobs(active);
          });
          sendResponse({ ok: true, jobs: remaining });
          break;
        }
        default:
          sendResponse({ ok: false, error: "Unknown message type" });
      }
    } catch (err) {
      sendResponse({ ok: false, error: err?.message || "Internal error" });
    }
  })();
  return true;
});
