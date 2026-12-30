#!/usr/bin/env python3
"""
NovaFetch Windows Desktop Application.
Native Edge WebView2 UI + built-in yt-dlp[default] + Direct HTTP File Downloader.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.parse
import webbrowser
import zipfile
from pathlib import Path
from typing import Any

import requests
import webview
import yt_dlp
import yt_dlp.version

APP_NAME = "NovaFetch"
INSTAPAY_URL = "https://ipn.eg/S/aadelserag00/instapay/68qwrB"
INSTAPAY_HANDLE = "aadelserag00@instapay"
GITHUB_REPO = "https://github.com/aaserag1/novafetch"

DATA_DIR = Path(os.environ.get("LOCALAPPDATA", str(Path.home()))) / "NovaFetch"
ENGINES_DIR = DATA_DIR / "engines"
STATE_FILE = DATA_DIR / "state.json"
DEFAULT_DOWNLOAD_DIR = Path.home() / "Downloads" / "NovaFetch"
NO_WINDOW_FLAG = 0x08000000 if sys.platform == "win32" else 0

MEDIA_HOSTS = {
    "youtube.com",
    "www.youtube.com",
    "m.youtube.com",
    "music.youtube.com",
    "youtu.be",
    "tiktok.com",
    "www.tiktok.com",
    "vm.tiktok.com",
    "vt.tiktok.com",
    "instagram.com",
    "www.instagram.com",
    "facebook.com",
    "www.facebook.com",
    "m.facebook.com",
    "fb.watch",
    "twitter.com",
    "www.twitter.com",
    "x.com",
    "www.x.com",
    "reddit.com",
    "www.reddit.com",
    "v.redd.it",
    "twitch.tv",
    "www.twitch.tv",
    "clips.twitch.tv",
    "vimeo.com",
    "www.vimeo.com",
    "soundcloud.com",
    "www.soundcloud.com",
    "dailymotion.com",
    "www.dailymotion.com",
    "bilibili.com",
    "www.bilibili.com",
    "rumble.com",
    "kick.com",
    "threads.net",
    "www.threads.net",
    "pinterest.com",
    "www.pinterest.com",
    "pin.it",
}

DIRECT_EXTENSIONS = {
    "zip", "rar", "7z", "tar", "gz", "bz2", "xz",
    "exe", "msi", "apk", "aab", "iso", "dmg", "pkg", "deb", "rpm",
    "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "csv", "txt", "epub",
    "json", "xml", "mp4", "mkv", "webm", "avi", "mov", "mp3", "m4a", "wav",
    "flac", "ogg", "aac", "png", "jpg", "jpeg", "webp", "gif", "svg", "bin",
}

HTTP_HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36"
    )
}


def resource_path(rel_path: str) -> Path:
    base = Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parent))
    return base / rel_path


def sanitize_filename(raw: str) -> str:
    cleaned = re.sub(r'[<>:"/\\|?*\x00-\x1f]', "_", raw or "").strip()
    return cleaned or f"download_{int(time.time())}"


def extract_filename_from_http(url: str, disposition: str) -> str:
    utf8_m = re.search(r"filename\*\s*=\s*(?:UTF-8|utf-8)''([^;\r\n]+)", disposition or "")
    if utf8_m:
        decoded = urllib.parse.unquote(utf8_m.group(1).strip())
        if decoded:
            return sanitize_filename(decoded)
    plain_m = re.search(r'filename\s*=\s*"?([^";\r\n]+)"?', disposition or "", re.IGNORECASE)
    if plain_m:
        name = plain_m.group(1).strip()
        if name:
            return sanitize_filename(name)
    parsed = urllib.parse.urlparse(url)
    last = urllib.parse.unquote(Path(parsed.path).name).strip()
    if last:
        return sanitize_filename(last)
    return f"download_{int(time.time())}"


def find_ffmpeg() -> str | None:
    exe_dir = Path(sys.executable).resolve().parent if getattr(sys, "frozen", False) else Path(__file__).resolve().parent
    candidates = [
        exe_dir / "ffmpeg.exe",
        exe_dir / "engines" / "ffmpeg.exe",
        ENGINES_DIR / "ffmpeg.exe",
        Path(os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Links\ffmpeg.exe")),
        Path(r"C:\ffmpeg\bin\ffmpeg.exe"),
        Path(r"C:\Program Files\ffmpeg\bin\ffmpeg.exe"),
    ]
    for c in candidates:
        if c.is_file():
            return str(c)
    return shutil.which("ffmpeg")


def find_js_runtimes() -> dict[str, dict[str, str]]:
    deno = shutil.which("deno") or str(ENGINES_DIR / "deno.exe")
    if Path(deno).is_file():
        return {"deno": {"path": deno}}
    for cand in (
        shutil.which("node"),
        r"C:\Program Files\nodejs\node.exe",
        r"C:\Program Files (x86)\nodejs\node.exe",
        os.path.expandvars(r"%LOCALAPPDATA%\Programs\node\node.exe"),
    ):
        if cand and Path(cand).is_file():
            return {"node": {"path": str(cand)}}
    return {}


class DownloadCanceled(Exception):
    pass


class NovaFetchApi:
    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._cancel_flags: dict[str, bool] = {}
        self._state = self._load_state()
        self._window: webview.Window | None = None

    def attach_window(self, window: webview.Window) -> None:
        self._window = window

    def _load_state(self) -> dict[str, Any]:
        DATA_DIR.mkdir(parents=True, exist_ok=True)
        default_state = {
            "settings": {
                "language": "ar",
                "theme": "dark",
                "outputDir": str(DEFAULT_DOWNLOAD_DIR),
            },
            "jobs": [],
        }
        if not STATE_FILE.is_file():
            return default_state
        try:
            data = json.loads(STATE_FILE.read_text(encoding="utf-8"))
            jobs = data.get("jobs", [])
            for job in jobs:
                if job.get("status") in ("starting", "downloading", "processing"):
                    job["status"] = "error"
                    job["error"] = "Interrupted when app closed"
            return {
                "settings": {**default_state["settings"], **data.get("settings", {})},
                "jobs": jobs[:40],
            }
        except Exception:
            return default_state

    def _save_state(self) -> None:
        with self._lock:
            DATA_DIR.mkdir(parents=True, exist_ok=True)
            self._state["jobs"] = self._state["jobs"][:40]
            STATE_FILE.write_text(
                json.dumps(self._state, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )

    def _push_jobs(self) -> None:
        if not self._window:
            return
        with self._lock:
            payload = json.dumps(self._state["jobs"], ensure_ascii=False)
        try:
            self._window.evaluate_js(f"window.onJobsUpdated && window.onJobsUpdated({payload});")
        except Exception:
            pass

    def _update_job(self, job_id: str, **patch: Any) -> None:
        with self._lock:
            for job in self._state["jobs"]:
                if job.get("jobId") == job_id:
                    job.update(patch)
                    job["updatedAt"] = int(time.time() * 1000)
                    break
        self._push_jobs()

    def get_state(self) -> dict[str, Any]:
        with self._lock:
            return {
                "settings": dict(self._state["settings"]),
                "jobs": list(self._state["jobs"]),
                "engine": self._engine_info(),
            }

    def _engine_info(self) -> dict[str, Any]:
        return {
            "ytdlpVersion": yt_dlp.version.__version__,
            "ffmpegAvailable": bool(find_ffmpeg()),
            "ffmpegPath": find_ffmpeg() or "",
            "jsRuntimeAvailable": bool(find_js_runtimes()),
        }

    def install_ffmpeg(self) -> dict[str, Any]:
        try:
            ENGINES_DIR.mkdir(parents=True, exist_ok=True)
            zip_path = ENGINES_DIR / "ffmpeg-essentials.zip"
            resp = requests.get(
                "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip",
                stream=True,
                timeout=60,
                headers=HTTP_HEADERS,
            )
            resp.raise_for_status()
            with open(zip_path, "wb") as f:
                for chunk in resp.iter_content(chunk_size=1024 * 256):
                    if chunk:
                        f.write(chunk)

            target_exe = ENGINES_DIR / "ffmpeg.exe"
            with zipfile.ZipFile(zip_path, "r") as zf:
                for member in zf.namelist():
                    if member.lower().endswith("/ffmpeg.exe") or member.lower() == "ffmpeg.exe":
                        with zf.open(member) as src, open(target_exe, "wb") as dst:
                            shutil.copyfileobj(src, dst)
                        break
            zip_path.unlink(missing_ok=True)
            return {"ok": True, "engine": self._engine_info()}
        except Exception as exc:
            return {"ok": False, "error": str(exc)}

    def set_settings(self, language: str, theme: str) -> dict[str, Any]:
        with self._lock:
            self._state["settings"]["language"] = language
            self._state["settings"]["theme"] = theme
        self._save_state()
        return {"ok": True}

    def pick_folder(self) -> dict[str, Any]:
        if not self._window:
            return {"ok": False}
        current = self._state["settings"].get("outputDir") or str(DEFAULT_DOWNLOAD_DIR)
        Path(current).mkdir(parents=True, exist_ok=True)
        result = self._window.create_file_dialog(webview.FileDialog.FOLDER, directory=current)
        if result and len(result) > 0:
            selected = str(result[0])
            with self._lock:
                self._state["settings"]["outputDir"] = selected
            self._save_state()
            return {"ok": True, "path": selected}
        return {"ok": False}

    def open_folder(self, filepath: str = "", output_dir: str = "") -> dict[str, Any]:
        try:
            if filepath and Path(filepath).is_file():
                subprocess.Popen(["explorer", f"/select,{filepath}"], creationflags=NO_WINDOW_FLAG)
                return {"ok": True}
            target = Path(output_dir or self._state["settings"].get("outputDir") or DEFAULT_DOWNLOAD_DIR)
            target.mkdir(parents=True, exist_ok=True)
            os.startfile(str(target))
            return {"ok": True}
        except Exception as exc:
            return {"ok": False, "error": str(exc)}

    def open_url(self, url: str) -> dict[str, Any]:
        webbrowser.open(url)
        return {"ok": True}

    def _classify_url(self, url: str, mode: str) -> dict[str, Any]:
        parsed = urllib.parse.urlparse(url)
        host = parsed.netloc.lower().split(":")[0]
        is_known_media = host in MEDIA_HOSTS or any(host.endswith(f".{h}") for h in MEDIA_HOSTS)

        if mode == "media" or (mode == "auto" and is_known_media):
            return {"kind": "media", "url": url, "title": host}

        ext = Path(parsed.path).suffix.lstrip(".").lower()
        looks_direct = ext in DIRECT_EXTENSIONS

        if mode == "direct" or looks_direct or mode == "auto":
            try:
                head = requests.head(url, allow_redirects=True, timeout=7, headers=HTTP_HEADERS)
                ct = (head.headers.get("content-type") or "").lower()
                disp = head.headers.get("content-disposition") or ""
                clen = head.headers.get("content-length")
                is_html = "text/html" in ct or "application/xhtml+xml" in ct
                is_attachment = "attachment" in disp.lower()
                if mode == "direct" or is_attachment or (ct and not is_html) or looks_direct:
                    fname = extract_filename_from_http(head.url or url, disp)
                    return {
                        "kind": "directFile",
                        "url": url,
                        "title": fname,
                        "subtitle": host,
                        "contentLength": int(clen) if clen and clen.isdigit() else None,
                        "suggestedFileName": fname,
                    }
            except Exception:
                if mode == "direct" or looks_direct:
                    fname = extract_filename_from_http(url, "")
                    return {
                        "kind": "directFile",
                        "url": url,
                        "title": fname,
                        "subtitle": host,
                        "suggestedFileName": fname,
                    }

        return {"kind": "media", "url": url, "title": host}

    def inspect_url(self, raw_url: str, mode: str = "auto") -> dict[str, Any]:
        url = (raw_url or "").strip()
        if not re.match(r"^https?://", url, re.IGNORECASE):
            return {"ok": False, "error": "Invalid HTTP/HTTPS URL"}

        classified = self._classify_url(url, mode)
        if classified["kind"] == "directFile":
            return {"ok": True, "item": classified}

        try:
            opts: dict[str, Any] = {
                "quiet": True,
                "no_warnings": True,
                "noplaylist": True,
                "skip_download": True,
            }
            ffmpeg_path = find_ffmpeg()
            if ffmpeg_path:
                opts["ffmpeg_location"] = str(Path(ffmpeg_path).parent)
            js_rt = find_js_runtimes()
            if js_rt:
                opts["js_runtimes"] = js_rt

            with yt_dlp.YoutubeDL(opts) as ydl:
                info = ydl.extract_info(url, download=False)

            heights: set[int] = set()
            for fmt in info.get("formats") or []:
                vcodec = fmt.get("vcodec")
                h = fmt.get("height")
                w = fmt.get("width")
                if vcodec and vcodec != "none" and isinstance(h, int) and h >= 144:
                    effective = min(w, h) if isinstance(w, int) and w >= 144 else h
                    heights.add(effective)

            tiers = [2160, 1440, 1080, 720, 480, 360, 240]
            qualities = [t for t in tiers if any(t - 40 <= h <= t + 40 for h in heights)]
            if not qualities and heights:
                qualities = sorted(heights, reverse=True)

            return {
                "ok": True,
                "item": {
                    "kind": "media",
                    "url": url,
                    "title": info.get("title") or url,
                    "subtitle": info.get("uploader") or info.get("channel") or "",
                    "thumbnail": info.get("thumbnail") or "",
                    "duration": info.get("duration") or 0,
                    "availableQualities": qualities or [2160, 1440, 1080, 720, 480, 360],
                },
            }
        except Exception as exc:
            return {"ok": False, "error": str(exc)}

    def start_download(self, payload: dict[str, Any]) -> dict[str, Any]:
        url = (payload.get("url") or "").strip()
        if not re.match(r"^https?://", url, re.IGNORECASE):
            return {"ok": False, "error": "Invalid HTTP/HTTPS URL"}

        mode = payload.get("mode") or "auto"
        kind = payload.get("kind")
        suggested = payload.get("suggestedFileName") or ""
        if not kind:
            classified = self._classify_url(url, mode)
            kind = classified["kind"]
            suggested = classified.get("suggestedFileName") or suggested

        job_id = f"job_{int(time.time() * 1000)}"
        out_dir = (payload.get("outputDir") or self._state["settings"].get("outputDir") or str(DEFAULT_DOWNLOAD_DIR)).strip()
        job = {
            "jobId": job_id,
            "url": url,
            "title": payload.get("title") or suggested or url,
            "kind": kind,
            "format": "file" if kind == "directFile" else (payload.get("format") or "mp4"),
            "quality": "file" if kind == "directFile" else (payload.get("quality") or "1080"),
            "subtitles": payload.get("subtitles") or "none",
            "isPlaylist": bool(payload.get("isPlaylist", False)),
            "outputDir": out_dir,
            "suggestedFileName": suggested,
            "status": "starting",
            "percent": 0,
            "speed": None,
            "eta": None,
            "filepath": "",
            "error": "",
            "createdAt": int(time.time() * 1000),
            "updatedAt": int(time.time() * 1000),
        }

        with self._lock:
            self._cancel_flags[job_id] = False
            self._state["jobs"].insert(0, job)
        self._save_state()
        self._push_jobs()

        t = threading.Thread(target=self._run_job, args=(job,), daemon=True)
        t.start()
        return {"ok": True, "job": job}

    def cancel_download(self, job_id: str) -> dict[str, Any]:
        with self._lock:
            self._cancel_flags[job_id] = True
        self._update_job(job_id, status="cancelled", error="Cancelled")
        self._save_state()
        return {"ok": True}

    def clear_finished(self) -> dict[str, Any]:
        with self._lock:
            self._state["jobs"] = [
                j for j in self._state["jobs"]
                if j.get("status") in ("starting", "downloading", "processing")
            ]
        self._save_state()
        self._push_jobs()
        return {"ok": True}

    def _run_job(self, job: dict[str, Any]) -> None:
        job_id = job["jobId"]
        try:
            if job["kind"] == "directFile":
                self._download_direct(job)
            else:
                self._download_media(job)
        except DownloadCanceled:
            self._update_job(job_id, status="cancelled", error="Cancelled")
        except Exception as exc:
            self._update_job(job_id, status="error", error=str(exc))
        finally:
            self._save_state()

    def _unique_path(self, folder: Path, filename: str) -> Path:
        candidate = folder / filename
        if not candidate.exists():
            return candidate
        stem = candidate.stem
        suffix = candidate.suffix
        for i in range(1, 1000):
            alt = folder / f"{stem} ({i}){suffix}"
            if not alt.exists():
                return alt
        return folder / f"{int(time.time())}_{filename}"

    def _download_direct(self, job: dict[str, Any]) -> None:
        job_id = job["jobId"]
        out_dir = Path(job["outputDir"])
        out_dir.mkdir(parents=True, exist_ok=True)

        with requests.get(job["url"], stream=True, timeout=30, allow_redirects=True, headers=HTTP_HEADERS) as resp:
            resp.raise_for_status()
            disp = resp.headers.get("content-disposition") or ""
            fname = job.get("suggestedFileName") or extract_filename_from_http(resp.url or job["url"], disp)
            fname = sanitize_filename(fname)
            target = self._unique_path(out_dir, fname)
            part = Path(f"{target}.part")
            total = int(resp.headers.get("content-length") or 0)

            self._update_job(job_id, status="downloading", title=fname, percent=0)
            downloaded = 0
            last_t = time.time()
            last_b = 0
            last_emit = 0.0

            with open(part, "wb") as f:
                for chunk in resp.iter_content(chunk_size=1024 * 128):
                    if self._cancel_flags.get(job_id):
                        raise DownloadCanceled()
                    if not chunk:
                        continue
                    f.write(chunk)
                    downloaded += len(chunk)
                    now = time.time()
                    if now - last_emit >= 0.25 or (total and downloaded >= total):
                        dt = now - last_t
                        speed = (downloaded - last_b) / dt if dt > 0.2 else None
                        if dt > 0.2:
                            last_t = now
                            last_b = downloaded
                        pct = (downloaded / total * 100.0) if total > 0 else 0.0
                        eta = int((total - downloaded) / speed) if (total > 0 and speed and speed > 0) else None
                        self._update_job(
                            job_id,
                            status="downloading",
                            percent=round(min(100.0, pct), 1),
                            speed=speed,
                            eta=eta,
                        )
                        last_emit = now

            part.replace(target)
            self._update_job(
                job_id,
                status="completed",
                percent=100,
                filepath=str(target),
                outputDir=str(out_dir),
                title=target.name,
            )

    def _download_media(self, job: dict[str, Any]) -> None:
        job_id = job["jobId"]
        out_dir = Path(job["outputDir"])
        out_dir.mkdir(parents=True, exist_ok=True)
        is_playlist = bool(job.get("isPlaylist"))

        if is_playlist:
            out_tmpl = str(out_dir / "%(playlist_title,title)s" / "%(playlist_index&{} - |)s%(title).110B [%(id)s].%(ext)s")
        else:
            out_tmpl = str(out_dir / "%(title).120B [%(id)s].%(ext)s")

        final_files: list[str] = []

        def progress_hook(d: dict[str, Any]) -> None:
            if self._cancel_flags.get(job_id):
                raise DownloadCanceled()
            status = d.get("status")
            info = d.get("info_dict") or {}
            title = info.get("title") or job["title"]
            if status == "downloading":
                total = d.get("total_bytes") or d.get("total_bytes_estimate") or 0
                dl = d.get("downloaded_bytes") or 0
                pct = (dl / total * 100.0) if total > 0 else None
                self._update_job(
                    job_id,
                    status="downloading",
                    percent=round(min(100.0, pct), 1) if pct is not None else None,
                    speed=d.get("speed"),
                    eta=d.get("eta"),
                    title=title,
                )
            elif status == "finished":
                if d.get("filename"):
                    final_files.append(d["filename"])
                self._update_job(job_id, status="processing", percent=100, title=title)

        def postprocessor_hook(d: dict[str, Any]) -> None:
            if d.get("status") == "finished":
                fp = (d.get("info_dict") or {}).get("filepath")
                if fp:
                    final_files.append(fp)

        opts: dict[str, Any] = {
            "outtmpl": out_tmpl,
            "windowsfilenames": True,
            "noplaylist": not is_playlist,
            "quiet": True,
            "no_warnings": True,
            "progress_hooks": [progress_hook],
            "postprocessor_hooks": [postprocessor_hook],
        }

        ffmpeg_path = find_ffmpeg()
        if ffmpeg_path:
            opts["ffmpeg_location"] = str(Path(ffmpeg_path).parent)
        js_rt = find_js_runtimes()
        if js_rt:
            opts["js_runtimes"] = js_rt

        fmt = (job.get("format") or "mp4").lower()
        if fmt in ("mp3", "m4a"):
            opts["format"] = "bestaudio/best"
            opts["postprocessors"] = [
                {"key": "FFmpegExtractAudio", "preferredcodec": fmt, "preferredquality": "0"},
                {"key": "FFmpegMetadata"},
                {"key": "EmbedThumbnail"},
            ]
            opts["writethumbnail"] = True
        else:
            q = str(job.get("quality") or "1080")
            if q == "best":
                opts["format"] = "bestvideo[ext=mp4]+bestaudio[ext=m4a]/bestvideo+bestaudio/best"
            else:
                h = int(q) if q.isdigit() else 1080
                opts["format"] = (
                    f"bestvideo[height<={h}][ext=mp4]+bestaudio[ext=m4a]/"
                    f"bestvideo[height<={h}]+bestaudio/best[height<={h}]/best"
                )
            opts["merge_output_format"] = "mp4"
            subs = (job.get("subtitles") or "none").lower()
            if subs and subs != "none":
                opts["writesubtitles"] = True
                opts["writeautomaticsub"] = True
                opts["subtitleslangs"] = [s.strip() for s in subs.split(",") if s.strip()]
                opts.setdefault("postprocessors", []).append({"key": "FFmpegEmbedSubtitle"})

        with yt_dlp.YoutubeDL(opts) as ydl:
            info = ydl.extract_info(job["url"], download=True)

        resolved_path = ""
        for candidate in reversed(final_files):
            if candidate and Path(candidate).is_file():
                resolved_path = candidate
                break

        title = (info or {}).get("title") or job["title"]
        self._update_job(
            job_id,
            status="completed",
            percent=100,
            filepath=resolved_path,
            outputDir=str(Path(resolved_path).parent if resolved_path else out_dir),
            title=title,
        )


def main() -> None:
    api = NovaFetchApi()
    html_file = resource_path("ui/index.html")
    window = webview.create_window(
        "NovaFetch — Universal Downloader",
        url=html_file.as_uri(),
        js_api=api,
        width=980,
        height=700,
        min_size=(760, 560),
        background_color="#0e0e12",
    )
    api.attach_window(window)
    webview.start()


if __name__ == "__main__":
    main()
