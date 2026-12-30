package com.novafetch.novafetch

import android.content.Intent
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.io.File
import kotlin.math.min

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.novafetch/engine"
    private val eventChannelName = "com.novafetch/events"
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val initMutex = Mutex()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var initialized = false
    private var eventSink: EventChannel.EventSink? = null
    private var sharedUrl: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractSharedUrl(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val url = extractSharedUrl(intent)
        if (!url.isNullOrBlank()) {
            emitEvent(mapOf("type" to "shared_url", "url" to url))
        }
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    private fun extractSharedUrl(intent: Intent?): String? {
        if (intent?.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
            if (!text.isNullOrBlank()) {
                val regex = Regex("""https?://\S+""")
                val found = regex.find(text)?.value ?: text
                sharedUrl = found
                return found
            }
        }
        return null
    }

    private suspend fun ensureInitialized() {
        if (initialized) return
        initMutex.withLock {
            if (!initialized) {
                YoutubeDL.getInstance().init(applicationContext)
                FFmpeg.getInstance().init(applicationContext)
                initialized = true
            }
        }
    }

    private fun defaultDownloadDirectory(): File {
        val publicDownloads = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        val candidate = File(publicDownloads, "NovaFetch")
        if (candidate.exists() || candidate.mkdirs()) {
            return candidate
        }
        val appDir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: filesDir
        val fallback = File(appDir, "NovaFetch")
        fallback.mkdirs()
        return fallback
    }

    private fun emitEvent(payload: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(payload)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "ping" -> {
                    scope.launch {
                        try {
                            ensureInitialized()
                            val version = YoutubeDL.getInstance().version(applicationContext) ?: "bundled"
                            val dir = defaultDownloadDirectory()
                            mainHandler.post {
                                result.success(
                                    mapOf(
                                        "ok" to true,
                                        "ytdlpVersion" to version,
                                        "ffmpegAvailable" to true,
                                        "defaultDownloadDir" to dir.absolutePath
                                    )
                                )
                            }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.success(mapOf("ok" to false, "error" to (e.message ?: "Init failed")))
                            }
                        }
                    }
                }

                "getInitialSharedUrl" -> {
                    val url = sharedUrl
                    sharedUrl = null
                    result.success(url)
                }

                "getInfo" -> {
                    val url = call.argument<String>("url") ?: ""
                    scope.launch {
                        try {
                            ensureInitialized()
                            val request = YoutubeDLRequest(url)
                            request.addOption("--no-playlist")
                            val info = YoutubeDL.getInstance().getInfo(request)
                            val heights = mutableSetOf<Int>()
                            info.formats?.forEach { fmt ->
                                val h = fmt.height
                                val w = fmt.width
                                val vcodec = fmt.vcodec
                                if (vcodec != null && vcodec != "none" && h >= 144) {
                                    val effective = if (w >= 144) min(w, h) else h
                                    heights.add(effective)
                                }
                            }
                            val tiers = listOf(2160, 1440, 1080, 720, 480, 360, 240)
                            val available = tiers.filter { tier -> heights.any { it in (tier - 40)..(tier + 40) } }
                                .ifEmpty { heights.sortedDescending() }

                            mainHandler.post {
                                result.success(
                                    mapOf(
                                        "ok" to true,
                                        "video" to mapOf(
                                            "id" to (info.id ?: ""),
                                            "title" to (info.title ?: url),
                                            "uploader" to (info.uploader ?: ""),
                                            "duration" to info.duration,
                                            "thumbnail" to (info.thumbnail ?: ""),
                                            "availableQualities" to available
                                        )
                                    )
                                )
                            }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.success(mapOf("ok" to false, "error" to (e.message ?: "Failed to inspect URL")))
                            }
                        }
                    }
                }

                "startDownload" -> {
                    val jobId = call.argument<String>("jobId") ?: ""
                    val url = call.argument<String>("url") ?: ""
                    val quality = call.argument<String>("quality") ?: "1080"
                    val format = (call.argument<String>("format") ?: "mp4").lowercase()
                    val subtitles = (call.argument<String>("subtitles") ?: "none").lowercase()
                    val isPlaylist = call.argument<Boolean>("isPlaylist") ?: false
                    val customDir = call.argument<String>("outputDir")

                    scope.launch {
                        try {
                            ensureInitialized()
                            val outDir = if (!customDir.isNullOrBlank()) File(customDir) else defaultDownloadDirectory()
                            outDir.mkdirs()

                            val request = YoutubeDLRequest(url)
                            val template = if (isPlaylist) {
                                "${outDir.absolutePath}/%(playlist_title,title)s/%(playlist_index&{} - |)s%(title).90B [%(id)s].%(ext)s"
                            } else {
                                "${outDir.absolutePath}/%(title).100B [%(id)s].%(ext)s"
                            }
                            request.addOption("-o", template)
                            request.addOption("--restrict-filenames")
                            if (!isPlaylist) {
                                request.addOption("--no-playlist")
                            }

                            when (format) {
                                "mp3" -> {
                                    request.addOption("-x")
                                    request.addOption("--audio-format", "mp3")
                                    request.addOption("--audio-quality", "0")
                                    request.addOption("--embed-thumbnail")
                                    request.addOption("--add-metadata")
                                }
                                "m4a" -> {
                                    request.addOption("-x")
                                    request.addOption("--audio-format", "m4a")
                                    request.addOption("--audio-quality", "0")
                                    request.addOption("--embed-thumbnail")
                                    request.addOption("--add-metadata")
                                }
                                else -> {
                                    val fmtSpec = if (quality == "best") {
                                        "bestvideo[ext=mp4]+bestaudio[ext=m4a]/bestvideo+bestaudio/best"
                                    } else {
                                        val h = quality.toIntOrNull() ?: 1080
                                        "bestvideo[height<=$h][ext=mp4]+bestaudio[ext=m4a]/bestvideo[height<=$h]+bestaudio/best[height<=$h]/best"
                                    }
                                    request.addOption("-f", fmtSpec)
                                    request.addOption("--merge-output-format", "mp4")
                                    if (subtitles != "none" && subtitles.isNotBlank()) {
                                        request.addOption("--write-subs")
                                        request.addOption("--write-auto-subs")
                                        request.addOption("--sub-langs", subtitles)
                                        request.addOption("--embed-subs")
                                    }
                                }
                            }

                            mainHandler.post { result.success(mapOf("ok" to true)) }

                            var lastReportedPct = -1f
                            val response = YoutubeDL.getInstance().execute(request, jobId) { progress, etaInSeconds, line ->
                                if (progress >= 0f && (progress - lastReportedPct >= 0.8f || progress >= 99.9f)) {
                                    lastReportedPct = progress
                                    emitEvent(
                                        mapOf(
                                            "type" to "download_progress",
                                            "jobId" to jobId,
                                            "status" to if (line.contains("[Merger]", true) || line.contains("[ExtractAudio]", true)) "processing" else "downloading",
                                            "percent" to progress.toDouble(),
                                            "eta" to etaInSeconds
                                        )
                                    )
                                }
                            }

                            // Locate the most recently modified file inside output directory
                            val latestFile = outDir.walkTopDown()
                                .filter { it.isFile && !it.name.endsWith(".part") && !it.name.endsWith(".ytdl") }
                                .maxByOrNull { it.lastModified() }

                            if (latestFile != null) {
                                MediaScannerConnection.scanFile(
                                    applicationContext,
                                    arrayOf(latestFile.absolutePath),
                                    null,
                                    null
                                )
                            }

                            emitEvent(
                                mapOf(
                                    "type" to "download_complete",
                                    "jobId" to jobId,
                                    "ok" to (response.exitCode == 0),
                                    "filepath" to (latestFile?.absolutePath ?: ""),
                                    "outputDir" to (latestFile?.parentFile?.absolutePath ?: outDir.absolutePath),
                                    "error" to if (response.exitCode == 0) "" else (response.err ?: "Download failed")
                                )
                            )
                        } catch (e: YoutubeDL.CanceledException) {
                            emitEvent(
                                mapOf(
                                    "type" to "download_complete",
                                    "jobId" to jobId,
                                    "ok" to false,
                                    "cancelled" to true,
                                    "error" to "Cancelled"
                                )
                            )
                        } catch (e: Exception) {
                            emitEvent(
                                mapOf(
                                    "type" to "download_complete",
                                    "jobId" to jobId,
                                    "ok" to false,
                                    "error" to (e.message ?: "Download failed")
                                )
                            )
                        }
                    }
                }

                "cancelDownload" -> {
                    val jobId = call.argument<String>("jobId") ?: ""
                    val destroyed = YoutubeDL.getInstance().destroyProcessById(jobId)
                    result.success(mapOf("ok" to destroyed))
                }

                "updateEngine" -> {
                    scope.launch {
                        try {
                            ensureInitialized()
                            val status = YoutubeDL.getInstance().updateYoutubeDL(
                                applicationContext,
                                YoutubeDL.UpdateChannel.STABLE
                            )
                            val version = YoutubeDL.getInstance().version(applicationContext) ?: "updated"
                            mainHandler.post {
                                result.success(
                                    mapOf(
                                        "ok" to true,
                                        "status" to (status?.name ?: "DONE"),
                                        "ytdlpVersion" to version
                                    )
                                )
                            }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.success(mapOf("ok" to false, "error" to (e.message ?: "Update failed")))
                            }
                        }
                    }
                }

                "openFile" -> {
                    val filePath = call.argument<String>("filepath") ?: ""
                    try {
                        val file = File(filePath)
                        if (!file.exists()) {
                            result.success(mapOf("ok" to false, "error" to "File not found"))
                            return@setMethodCallHandler
                        }
                        val uri = FileProvider.getUriForFile(
                            applicationContext,
                            "${applicationContext.packageName}.fileprovider",
                            file
                        )
                        val ext = file.extension.lowercase()
                        val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "*/*"
                        val openIntent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, mime)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(openIntent)
                        result.success(mapOf("ok" to true))
                    } catch (e: Exception) {
                        result.success(mapOf("ok" to false, "error" to (e.message ?: "Cannot open file")))
                    }
                }

                "scanFile" -> {
                    val filePath = call.argument<String>("filepath") ?: ""
                    if (filePath.isNotBlank()) {
                        MediaScannerConnection.scanFile(applicationContext, arrayOf(filePath), null, null)
                    }
                    result.success(mapOf("ok" to true))
                }

                else -> result.notImplemented()
            }
        }
    }
}
