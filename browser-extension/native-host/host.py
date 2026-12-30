#!/usr/bin/env python3
"""
Chrome/Edge/Brave Native Messaging Host for YouTube Video Downloader.
Communicates over stdin/stdout using 4-byte little-endian length-prefixed JSON.
"""

import json
import os
import re
import shutil
import struct
import subprocess
import sys
import threading
import traceback
from pathlib import Path

if sys.platform == "win32":
    import msvcrt

    msvcrt.setmode(sys.stdin.fileno(), os.O_BINARY)
    msvcrt.setmode(sys.stdout.fileno(), os.O_BINARY)

HOST_DIR = Path(__file__).resolve().parent
DEFAULT_DOWNLOAD_DIR = Path.home() / "Downloads" / "YouTube"
NO_WINDOW_FLAG = 0x08000000 if sys.platform == "win32" else 0

_write_lock = threading.Lock()
_jobs_lock = threading.Lock()
_active_jobs: dict[str, dict] = {}


def send_message(payload: dict) -> None:
    """Send a Native Messaging JSON packet to stdout thread-safely."""
    encoded = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    header = struct.pack("<I", len(encoded))
    with _write_lock:
        sys.stdout.buffer.write(header)
        sys.stdout.buffer.write(encoded)
        sys.stdout.buffer.flush()


def read_message() -> dict | None:
    """Read a single Native Messaging JSON packet from stdin. Returns None on EOF."""
    raw_len = sys.stdin.buffer.read(4)
    if not raw_len or len(raw_len) < 4:
        return None
    msg_len = struct.unpack("<I", raw_len)[0]
    if msg_len == 0 or msg_len > 10 * 1024 * 1024:
        return None
    raw_msg = b""
    while len(raw_msg) < msg_len:
        chunk = sys.stdin.buffer.read(msg_len - len(raw_msg))
        if not chunk:
            return None
        raw_msg += chunk
    return json.loads(raw_msg.decode("utf-8"))


def find_ffmpeg() -> str | None:
    """Locate ffmpeg executable on PATH or common Windows install locations."""
    found = shutil.which("ffmpeg")
    if found:
        return found
    candidates = [
        Path(os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Links\ffmpeg.exe")),
        Path(r"C:\ffmpeg\bin\ffmpeg.exe"),
        Path(r"C:\Program Files\ffmpeg\bin\ffmpeg.exe"),
    ]
    for candidate in candidates:
        if candidate.is_file():
            return str(candidate)
    return None


def find_js_runtime() -> tuple[str, str] | None:
    """Locate a yt-dlp supported JS runtime (deno or node) for YouTube extraction."""
    deno = shutil.which("deno")
    if deno:
        return ("deno", deno)

    node = shutil.which("node")
    if not node and sys.platform == "win32":
        for candidate in (
            Path(r"C:\Program Files\nodejs\node.exe"),
            Path(r"C:\Program Files (x86)\nodejs\node.exe"),
            Path(os.path.expandvars(r"%LOCALAPPDATA%\Programs\node\node.exe")),
        ):
            if candidate.is_file():
                node = str(candidate)
                break
    if node:
        return ("node", node)
    return None


def append_common_ytdlp_args(cmd: list[str]) -> None:
    """Append FFmpeg location and JS runtime flags when available."""
    ffmpeg_path = find_ffmpeg()
    if ffmpeg_path:
        cmd.extend(["--ffmpeg-location", str(Path(ffmpeg_path).parent)])
    js_runtime = find_js_runtime()
    if js_runtime:
        runtime_name, runtime_path = js_runtime
        cmd.extend(["--js-runtimes", f"{runtime_name}:{runtime_path}"])


def get_ytdlp_version() -> str | None:
    """Return installed yt-dlp version string or None."""
    try:
        import yt_dlp.version

        return yt_dlp.version.__version__
    except Exception:
        return None


def build_subprocess_env() -> dict[str, str]:
    """Build UTF-8 safe environment for yt-dlp subprocesses."""
    env = os.environ.copy()
    env["PYTHONIOENCODING"] = "utf-8"
    env["PYTHONUTF8"] = "1"
    return env


def sanitize_url(url: str) -> str:
    """Validate that URL is an HTTP(S) YouTube URL."""
    url = (url or "").strip()
    if not re.match(r"^https?://", url, re.IGNORECASE):
        raise ValueError("رابط الفيديو غير صالح")
    return url


def handle_ping(req: dict) -> None:
    ffmpeg_path = find_ffmpeg()
    ytdlp_ver = get_ytdlp_version()
    send_message(
        {
            "type": "ping_result",
            "requestId": req.get("requestId"),
            "ok": bool(ytdlp_ver),
            "ytdlpVersion": ytdlp_ver,
            "ffmpegAvailable": bool(ffmpeg_path),
            "ffmpegPath": ffmpeg_path,
            "defaultDownloadDir": str(DEFAULT_DOWNLOAD_DIR),
            "pythonPath": sys.executable,
        }
    )


def handle_get_info(req: dict) -> None:
    request_id = req.get("requestId")
    try:
        url = sanitize_url(req.get("url", ""))
        cmd = [
            sys.executable,
            "-m",
            "yt_dlp",
            "--dump-single-json",
            "--no-playlist",
            "--no-warnings",
            "--skip-download",
            "--encoding",
            "utf-8",
            url,
        ]
        append_common_ytdlp_args(cmd)

        proc = subprocess.run(
            cmd,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            env=build_subprocess_env(),
            creationflags=NO_WINDOW_FLAG,
            timeout=45,
        )
        if proc.returncode != 0:
            err_msg = (proc.stderr or proc.stdout or "فشل جلب بيانات الفيديو").strip()
            send_message(
                {
                    "type": "info_result",
                    "requestId": request_id,
                    "ok": False,
                    "error": err_msg.splitlines()[-1] if err_msg else "فشل جلب بيانات الفيديو",
                }
            )
            return

        info = json.loads(proc.stdout)
        heights: set[int] = set()
        for fmt in info.get("formats", []) or []:
            vcodec = fmt.get("vcodec")
            h = fmt.get("height")
            w = fmt.get("width")
            if vcodec and vcodec != "none" and isinstance(h, int) and h >= 144:
                # For vertical videos (e.g. Shorts 1080x1920), classify by shorter side.
                effective_h = min(w, h) if isinstance(w, int) and w >= 144 else h
                heights.add(effective_h)

        # Map exact heights to clean standard labels
        standard_tiers = [2160, 1440, 1080, 720, 480, 360, 240]
        available_qualities = [
            tier for tier in standard_tiers if any(tier - 40 <= h <= tier + 40 for h in heights)
        ]
        if not available_qualities and heights:
            available_qualities = sorted(heights, reverse=True)

        send_message(
            {
                "type": "info_result",
                "requestId": request_id,
                "ok": True,
                "video": {
                    "id": info.get("id"),
                    "title": info.get("title") or "YouTube Video",
                    "uploader": info.get("uploader") or info.get("channel") or "",
                    "duration": info.get("duration") or 0,
                    "thumbnail": info.get("thumbnail") or "",
                    "webpageUrl": info.get("webpage_url") or url,
                    "isLive": bool(info.get("is_live")),
                    "availableQualities": available_qualities,
                },
            }
        )
    except subprocess.TimeoutExpired:
        send_message(
            {
                "type": "info_result",
                "requestId": request_id,
                "ok": False,
                "error": "انتهت مهلة جلب معلومات الفيديو",
            }
        )
    except Exception as exc:
        send_message(
            {
                "type": "info_result",
                "requestId": request_id,
                "ok": False,
                "error": str(exc),
            }
        )


def parse_float(val: str) -> float | None:
    try:
        cleaned = val.strip().rstrip("%").strip()
        if not cleaned or cleaned.upper() in ("NA", "N/A", "NONE"):
            return None
        return float(cleaned)
    except Exception:
        return None


def run_download_worker(req: dict) -> None:
    job_id = str(req.get("jobId") or req.get("requestId") or "")
    try:
        url = sanitize_url(req.get("url", ""))
        quality = str(req.get("quality") or "1080")
        fmt_type = str(req.get("format") or "mp4").lower()
        subtitle_lang = str(req.get("subtitles") or "none").lower()
        is_playlist = bool(req.get("isPlaylist", False))
        custom_dir = (req.get("outputDir") or "").strip()

        output_dir = Path(custom_dir) if custom_dir else DEFAULT_DOWNLOAD_DIR
        output_dir.mkdir(parents=True, exist_ok=True)

        if is_playlist:
            out_template = str(output_dir / "%(playlist_title,title)s" / "%(playlist_index&{} - |)s%(title).110B [%(id)s].%(ext)s")
        else:
            out_template = str(output_dir / "%(title).120B [%(id)s].%(ext)s")

        cmd = [
            sys.executable,
            "-m",
            "yt_dlp",
            "--newline",
            "--no-colors",
            "--windows-filenames",
            "--encoding",
            "utf-8",
            "--progress-template",
            "download:PROGRESS|%(progress.status)s|%(progress._percent_str)s|%(progress.downloaded_bytes)s|%(progress.total_bytes)s|%(progress.total_bytes_estimate)s|%(progress.speed)s|%(progress.eta)s|%(info.title)s",
            "--progress-template",
            "postprocess:POSTPROCESS|%(progress.status)s|%(info.title)s",
            "--print",
            "after_move:FINAL_PATH|%(filepath)s",
            "-o",
            out_template,
        ]

        if not is_playlist:
            cmd.append("--no-playlist")

        append_common_ytdlp_args(cmd)

        if fmt_type == "mp3":
            cmd.extend(["-x", "--audio-format", "mp3", "--audio-quality", "0", "--embed-thumbnail", "--add-metadata"])
        elif fmt_type == "m4a":
            cmd.extend(["-x", "--audio-format", "m4a", "--audio-quality", "0", "--embed-thumbnail", "--add-metadata"])
        else:
            if quality == "best":
                format_spec = "bestvideo[ext=mp4]+bestaudio[ext=m4a]/bestvideo+bestaudio/best"
            else:
                try:
                    h = int(quality)
                except ValueError:
                    h = 1080
                format_spec = (
                    f"bestvideo[height<={h}][ext=mp4]+bestaudio[ext=m4a]/"
                    f"bestvideo[height<={h}]+bestaudio/"
                    f"best[height<={h}]/best"
                )
            cmd.extend(["-f", format_spec, "--merge-output-format", "mp4"])

            if subtitle_lang and subtitle_lang != "none":
                cmd.extend(["--write-subs", "--write-auto-subs", "--sub-langs", subtitle_lang, "--embed-subs"])

        cmd.append(url)

        send_message(
            {
                "type": "download_progress",
                "jobId": job_id,
                "status": "starting",
                "percent": 0,
                "message": "جاري تحضير التحميل...",
            }
        )

        proc = subprocess.Popen(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            stdin=subprocess.DEVNULL,
            text=True,
            encoding="utf-8",
            errors="replace",
            bufsize=1,
            env=build_subprocess_env(),
            creationflags=NO_WINDOW_FLAG,
        )

        with _jobs_lock:
            _active_jobs[job_id] = {"proc": proc, "cancelled": False}

        final_path = ""
        last_error_line = ""
        output_tail: list[str] = []
        video_title = ""

        assert proc.stdout is not None
        for raw_line in proc.stdout:
            line = raw_line.strip()
            if not line:
                continue

            if line.startswith("PROGRESS|"):
                parts = line.split("|", 8)
                if len(parts) >= 9:
                    _, status, pct_str, dl_bytes, tot_bytes, est_bytes, speed_str, eta_str, title_str = parts
                    if title_str and title_str != "NA":
                        video_title = title_str
                    pct = parse_float(pct_str)
                    if pct is None:
                        dl_val = parse_float(dl_bytes)
                        tot_val = parse_float(tot_bytes) or parse_float(est_bytes)
                        if dl_val is not None and tot_val and tot_val > 0:
                            pct = min(100.0, (dl_val / tot_val) * 100.0)
                    speed = parse_float(speed_str)
                    eta = parse_float(eta_str)
                    send_message(
                        {
                            "type": "download_progress",
                            "jobId": job_id,
                            "status": "downloading" if status == "downloading" else status,
                            "percent": round(pct, 1) if pct is not None else None,
                            "speed": speed,
                            "eta": int(eta) if eta is not None else None,
                            "title": video_title,
                        }
                    )
            elif line.startswith("POSTPROCESS|"):
                parts = line.split("|", 2)
                pp_title = parts[2] if len(parts) >= 3 and parts[2] != "NA" else video_title
                send_message(
                    {
                        "type": "download_progress",
                        "jobId": job_id,
                        "status": "processing",
                        "percent": 100,
                        "title": pp_title,
                        "message": "جاري الدمج والمعالجة (FFmpeg)...",
                    }
                )
            elif line.startswith("FINAL_PATH|"):
                final_path = line.split("|", 1)[1].strip()
            else:
                output_tail.append(line)
                if len(output_tail) > 15:
                    output_tail.pop(0)
                if line.startswith("ERROR:"):
                    last_error_line = line

        returncode = proc.wait()
        with _jobs_lock:
            job_info = _active_jobs.pop(job_id, None)
            was_cancelled = bool(job_info and job_info.get("cancelled"))

        if was_cancelled:
            send_message(
                {
                    "type": "download_complete",
                    "jobId": job_id,
                    "ok": False,
                    "cancelled": True,
                    "error": "تم إلغاء التحميل",
                }
            )
            return

        if returncode != 0:
            err_detail = last_error_line or (output_tail[-1] if output_tail else "")
            send_message(
                {
                    "type": "download_complete",
                    "jobId": job_id,
                    "ok": False,
                    "error": err_detail or f"فشل التحميل (كود الخطأ: {returncode})",
                }
            )
            return

        send_message(
            {
                "type": "download_complete",
                "jobId": job_id,
                "ok": True,
                "filepath": final_path,
                "outputDir": str(Path(final_path).parent if final_path else output_dir),
                "title": video_title,
            }
        )
    except Exception as exc:
        with _jobs_lock:
            _active_jobs.pop(job_id, None)
        send_message(
            {
                "type": "download_complete",
                "jobId": job_id,
                "ok": False,
                "error": str(exc),
            }
        )


def terminate_process_tree(proc: subprocess.Popen) -> None:
    """Terminate a process and any child processes (such as ffmpeg) cleanly."""
    if proc.poll() is not None:
        return
    if sys.platform == "win32":
        try:
            subprocess.run(
                ["taskkill", "/F", "/T", "/PID", str(proc.pid)],
                stdin=subprocess.DEVNULL,
                capture_output=True,
                creationflags=NO_WINDOW_FLAG,
                timeout=5,
            )
            return
        except Exception:
            pass
    try:
        proc.terminate()
    except Exception:
        pass


def handle_cancel(req: dict) -> None:
    job_id = str(req.get("jobId") or "")
    with _jobs_lock:
        job = _active_jobs.get(job_id)
        if job:
            job["cancelled"] = True
            terminate_process_tree(job["proc"])
    send_message({"type": "cancel_result", "jobId": job_id, "ok": True})


def handle_open_folder(req: dict) -> None:
    filepath = (req.get("filepath") or "").strip()
    folder = (req.get("outputDir") or "").strip()
    try:
        if filepath and Path(filepath).exists():
            subprocess.Popen(["explorer", f"/select,{filepath}"])
        else:
            target = Path(folder) if folder else DEFAULT_DOWNLOAD_DIR
            target.mkdir(parents=True, exist_ok=True)
            os.startfile(str(target))
        send_message({"type": "open_folder_result", "requestId": req.get("requestId"), "ok": True})
    except Exception as exc:
        send_message(
            {
                "type": "open_folder_result",
                "requestId": req.get("requestId"),
                "ok": False,
                "error": str(exc),
            }
        )


def handle_pick_folder(req: dict) -> None:
    request_id = req.get("requestId")
    try:
        import tkinter as tk
        from tkinter import filedialog

        root = tk.Tk()
        root.withdraw()
        root.attributes("-topmost", True)
        selected = filedialog.askdirectory(
            title="اختر مجلد حفظ الفيديوهات",
            initialdir=str(DEFAULT_DOWNLOAD_DIR),
        )
        root.destroy()
        send_message(
            {
                "type": "pick_folder_result",
                "requestId": request_id,
                "ok": True,
                "path": selected or "",
            }
        )
    except Exception as exc:
        send_message(
            {
                "type": "pick_folder_result",
                "requestId": request_id,
                "ok": False,
                "error": str(exc),
            }
        )


def handle_update_ytdlp(req: dict) -> None:
    request_id = req.get("requestId")
    try:
        proc = subprocess.run(
            [sys.executable, "-m", "pip", "install", "--upgrade", "yt-dlp[default]"],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            creationflags=NO_WINDOW_FLAG,
            timeout=120,
        )
        send_message(
            {
                "type": "update_ytdlp_result",
                "requestId": request_id,
                "ok": proc.returncode == 0,
                "ytdlpVersion": get_ytdlp_version(),
                "error": "" if proc.returncode == 0 else proc.stderr,
            }
        )
    except Exception as exc:
        send_message(
            {
                "type": "update_ytdlp_result",
                "requestId": request_id,
                "ok": False,
                "error": str(exc),
            }
        )


def cleanup_jobs() -> None:
    with _jobs_lock:
        for job in _active_jobs.values():
            proc = job.get("proc")
            if proc:
                terminate_process_tree(proc)
        _active_jobs.clear()


def main() -> None:
    worker_threads: list[threading.Thread] = []
    try:
        while True:
            msg = read_message()
            if msg is None:
                break
            action = msg.get("action")
            if action == "ping":
                handle_ping(msg)
            elif action == "get_info":
                t = threading.Thread(target=handle_get_info, args=(msg,))
                t.start()
                worker_threads.append(t)
            elif action == "download":
                t = threading.Thread(target=run_download_worker, args=(msg,), daemon=True)
                t.start()
            elif action == "cancel":
                handle_cancel(msg)
            elif action == "open_folder":
                handle_open_folder(msg)
            elif action == "pick_folder":
                t = threading.Thread(target=handle_pick_folder, args=(msg,))
                t.start()
                worker_threads.append(t)
            elif action == "update_ytdlp":
                t = threading.Thread(target=handle_update_ytdlp, args=(msg,))
                t.start()
                worker_threads.append(t)
            else:
                send_message(
                    {
                        "type": "error",
                        "requestId": msg.get("requestId"),
                        "error": f"Unknown action: {action}",
                    }
                )
            worker_threads = [t for t in worker_threads if t.is_alive()]
    except Exception:
        sys.stderr.write(traceback.format_exc())
    finally:
        for t in worker_threads:
            t.join(timeout=5)
        cleanup_jobs()


if __name__ == "__main__":
    main()
