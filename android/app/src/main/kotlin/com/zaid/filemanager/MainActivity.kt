package com.zaid.filemanager

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.webkit.MimeTypeMap
import android.widget.FrameLayout
import android.widget.VideoView
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.File
import java.io.FileOutputStream
import java.net.Inet4Address
import java.net.NetworkInterface
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.zaid.filemanager/native"
    private val STORAGE_PERM_CODE = 1001
    private val thumbExecutor = Executors.newFixedThreadPool(3)
    private var mediaPlayer: MediaPlayer? = null
    private var currentAudioPath: String? = null
    private var audioCompleted: Boolean = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Register native hardware-accelerated VideoView PlatformView
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.zaid.filemanager/video_view",
            NativeVideoViewFactory(flutterEngine.dartExecutor.binaryMessenger)
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasStoragePermission" -> result.success(hasStoragePermission())
                "requestStoragePermission" -> {
                    requestStoragePermission()
                    result.success(true)
                }
                "getStorageInfo" -> {
                    try {
                        val root = Environment.getExternalStorageDirectory()
                        val stat = StatFs(root.path)
                        val total = stat.totalBytes
                        val free = stat.availableBytes
                        val used = total - free
                        result.success(
                            mapOf(
                                "rootPath" to root.absolutePath,
                                "totalBytes" to total,
                                "freeBytes" to free,
                                "usedBytes" to used
                            )
                        )
                    } catch (e: Exception) {
                        result.error("STORAGE_ERROR", e.message, null)
                    }
                }
                "openFile" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("INVALID_ARG", "Missing file path", null)
                        return@setMethodCallHandler
                    }
                    result.success(openFile(path))
                }
                "shareFiles" -> {
                    val paths = call.argument<List<String>>("paths") ?: emptyList()
                    result.success(shareFiles(paths))
                }
                "getInstalledApps" -> {
                    thumbExecutor.execute {
                        val apps = getInstalledApps()
                        runOnUiThread { result.success(apps) }
                    }
                }
                "openApp" -> {
                    val pkg = call.argument<String>("packageName")
                    if (pkg != null) {
                        val intent = packageManager.getLaunchIntentForPackage(pkg)
                        if (intent != null) {
                            startActivity(intent)
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    } else {
                        result.success(false)
                    }
                }
                "uninstallApp" -> {
                    val pkg = call.argument<String>("packageName")
                    if (pkg != null) {
                        val intent = Intent(Intent.ACTION_DELETE, Uri.parse("package:$pkg"))
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                "getLocalIpAddress" -> result.success(getLocalIpAddress())
                "getVideoThumbnail" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    thumbExecutor.execute {
                        val thumbPath = getOrCreateVideoThumbnail(path)
                        runOnUiThread { result.success(thumbPath) }
                    }
                }
                "getApkIcon" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    thumbExecutor.execute {
                        val iconPath = getOrCreateApkIcon(path)
                        runOnUiThread { result.success(iconPath) }
                    }
                }
                // --- Built-in Audio Player (Android MediaPlayer) ---
                "audioPlay" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    result.success(playAudio(path))
                }
                "audioPause" -> {
                    try {
                        mediaPlayer?.pause()
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "audioResume" -> {
                    try {
                        audioCompleted = false
                        mediaPlayer?.start()
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "audioSeek" -> {
                    val ms = call.argument<Int>("positionMs") ?: 0
                    try {
                        mediaPlayer?.seekTo(ms)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "audioStop" -> {
                    stopAudio()
                    result.success(true)
                }
                "audioState" -> {
                    val mp = mediaPlayer
                    if (mp == null) {
                        result.success(
                            mapOf(
                                "isPlaying" to false,
                                "positionMs" to 0,
                                "durationMs" to 0,
                                "completed" to audioCompleted,
                                "path" to (currentAudioPath ?: "")
                            )
                        )
                    } else {
                        try {
                            result.success(
                                mapOf(
                                    "isPlaying" to mp.isPlaying,
                                    "positionMs" to mp.currentPosition,
                                    "durationMs" to mp.duration,
                                    "completed" to audioCompleted,
                                    "path" to (currentAudioPath ?: "")
                                )
                            )
                        } catch (_: Exception) {
                            result.success(
                                mapOf(
                                    "isPlaying" to false,
                                    "positionMs" to 0,
                                    "durationMs" to 0,
                                    "completed" to audioCompleted,
                                    "path" to ""
                                )
                            )
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        stopAudio()
        super.onDestroy()
    }

    private fun playAudio(path: String): Boolean {
        return try {
            stopAudio()
            audioCompleted = false
            val mp = MediaPlayer()
            mp.setDataSource(path)
            mp.setOnCompletionListener {
                audioCompleted = true
            }
            mp.prepare()
            mp.start()
            mediaPlayer = mp
            currentAudioPath = path
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun stopAudio() {
        try {
            mediaPlayer?.stop()
        } catch (_: Exception) {}
        try {
            mediaPlayer?.release()
        } catch (_: Exception) {}
        mediaPlayer = null
        currentAudioPath = null
        audioCompleted = false
    }

    private fun thumbsDir(): File {
        val dir = File(cacheDir, "thumbs")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    private fun getOrCreateVideoThumbnail(videoPath: String): String? {
        return try {
            val file = File(videoPath)
            if (!file.exists()) return null
            val key = "vid_${videoPath.hashCode()}_${file.lastModified()}.jpg"
            val outFile = File(thumbsDir(), key)
            if (outFile.exists() && outFile.length() > 0) return outFile.absolutePath

            val retriever = MediaMetadataRetriever()
            try {
                retriever.setDataSource(videoPath)
                val frame = retriever.getFrameAtTime(1_000_000, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: retriever.frameAtTime
                if (frame != null) {
                    val scaled = Bitmap.createScaledBitmap(frame, 200, 200, true)
                    FileOutputStream(outFile).use { fos ->
                        scaled.compress(Bitmap.CompressFormat.JPEG, 82, fos)
                    }
                    if (scaled != frame) scaled.recycle()
                    frame.recycle()
                    return outFile.absolutePath
                }
            } finally {
                retriever.release()
            }
            null
        } catch (_: Exception) {
            null
        }
    }

    private fun getOrCreateApkIcon(apkPath: String): String? {
        return try {
            val file = File(apkPath)
            if (!file.exists()) return null
            val key = "apk_${apkPath.hashCode()}_${file.lastModified()}.png"
            val outFile = File(thumbsDir(), key)
            if (outFile.exists() && outFile.length() > 0) return outFile.absolutePath

            val pm = packageManager
            val pkgInfo = pm.getPackageArchiveInfo(apkPath, 0) ?: return null
            val appInfo = pkgInfo.applicationInfo ?: return null
            appInfo.sourceDir = apkPath
            appInfo.publicSourceDir = apkPath
            val drawable = appInfo.loadIcon(pm) ?: return null
            val bmp = drawableToBitmap(drawable, 144)
            FileOutputStream(outFile).use { fos ->
                bmp.compress(Bitmap.CompressFormat.PNG, 92, fos)
            }
            bmp.recycle()
            outFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    private fun drawableToBitmap(drawable: Drawable, size: Int): Bitmap {
        if (drawable is BitmapDrawable && drawable.bitmap != null) {
            return Bitmap.createScaledBitmap(drawable.bitmap, size, size, true)
        }
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, canvas.width, canvas.height)
        drawable.draw(canvas)
        return bitmap
    }

    private fun hasStoragePermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            val read = ContextCompat.checkSelfPermission(this, Manifest.permission.READ_EXTERNAL_STORAGE)
            val write = ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE)
            read == PackageManager.PERMISSION_GRANTED && write == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun requestStoragePermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val intent = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION)
                intent.data = Uri.parse("package:$packageName")
                startActivity(intent)
            } catch (e: Exception) {
                val intent = Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)
                startActivity(intent)
            }
        } else {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(
                    Manifest.permission.READ_EXTERNAL_STORAGE,
                    Manifest.permission.WRITE_EXTERNAL_STORAGE
                ),
                STORAGE_PERM_CODE
            )
        }
    }

    private fun getMimeType(file: File): String {
        val ext = file.extension.lowercase()
        if (ext == "apk") return "application/vnd.android.package-archive"
        if (ext == "pdf") return "application/pdf"
        val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
        return mime ?: "*/*"
    }

    private fun openFile(path: String): Boolean {
        return try {
            val file = File(path)
            if (!file.exists()) return false
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val mime = getMimeType(file)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(Intent.createChooser(intent, "فتح بواسطة"))
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun shareFiles(paths: List<String>): Boolean {
        if (paths.isEmpty()) return false
        return try {
            val uris = ArrayList<Uri>()
            for (p in paths) {
                val f = File(p)
                if (f.exists() && f.isFile) {
                    uris.add(FileProvider.getUriForFile(this, "$packageName.fileprovider", f))
                }
            }
            if (uris.isEmpty()) return false
            val intent = if (uris.size == 1) {
                val mime = getMimeType(File(paths[0]))
                Intent(Intent.ACTION_SEND).apply {
                    type = mime
                    putExtra(Intent.EXTRA_STREAM, uris[0])
                }
            } else {
                Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                    type = "*/*"
                    putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                }
            }
            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            startActivity(Intent.createChooser(intent, "مشاركة عبر"))
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun getInstalledApps(): List<Map<String, Any>> {
        val list = ArrayList<Map<String, Any>>()
        val pm = packageManager
        val packages = pm.getInstalledPackages(0)
        for (pkgInfo in packages) {
            val appInfo = pkgInfo.applicationInfo ?: continue
            val isSystem = (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
            if (isSystem) continue
            val apkPath = appInfo.sourceDir ?: continue
            val apkFile = File(apkPath)
            list.add(
                mapOf(
                    "name" to (pm.getApplicationLabel(appInfo)?.toString() ?: pkgInfo.packageName),
                    "packageName" to pkgInfo.packageName,
                    "versionName" to (pkgInfo.versionName ?: ""),
                    "apkPath" to apkPath,
                    "sizeBytes" to (if (apkFile.exists()) apkFile.length() else 0L)
                )
            )
        }
        list.sortBy { (it["name"] as String).lowercase() }
        return list
    }

    private fun getLocalIpAddress(): String {
        return try {
            val interfaces = NetworkInterface.getNetworkInterfaces()
            while (interfaces.hasMoreElements()) {
                val iface = interfaces.nextElement()
                if (!iface.isUp || iface.isLoopback) continue
                val addrs = iface.inetAddresses
                while (addrs.hasMoreElements()) {
                    val addr = addrs.nextElement()
                    if (!addr.isLoopbackAddress && addr is Inet4Address) {
                        return addr.hostAddress ?: "127.0.0.1"
                    }
                }
            }
            "127.0.0.1"
        } catch (e: Exception) {
            "127.0.0.1"
        }
    }
}

class NativeVideoViewFactory(
    private val messenger: BinaryMessenger
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as? Map<*, *>
        val path = params?.get("path") as? String ?: ""
        return NativeVideoPlatformView(context, messenger, viewId, path)
    }
}

class NativeVideoPlatformView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    initialPath: String
) : PlatformView {
    private val container = FrameLayout(context).apply {
        setBackgroundColor(Color.BLACK)
    }
    private val videoView = VideoView(context)
    private val channel = MethodChannel(messenger, "com.zaid.filemanager/video_view_$viewId")
    private var prepared = false
    private var completed = false

    init {
        val lp = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT,
            Gravity.CENTER
        )
        container.addView(videoView, lp)

        videoView.setOnPreparedListener {
            prepared = true
            completed = false
            videoView.start()
        }
        videoView.setOnCompletionListener {
            completed = true
        }
        videoView.setOnErrorListener { _, _, _ ->
            true
        }

        if (initialPath.isNotEmpty()) {
            videoView.setVideoPath(initialPath)
        }

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setPath" -> {
                    val p = call.argument<String>("path") ?: ""
                    prepared = false
                    completed = false
                    videoView.stopPlayback()
                    videoView.setVideoPath(p)
                    result.success(true)
                }
                "play" -> {
                    completed = false
                    videoView.start()
                    result.success(true)
                }
                "pause" -> {
                    videoView.pause()
                    result.success(true)
                }
                "seekTo" -> {
                    val ms = call.argument<Int>("positionMs") ?: 0
                    videoView.seekTo(ms)
                    result.success(true)
                }
                "getState" -> {
                    result.success(
                        mapOf(
                            "isPlaying" to videoView.isPlaying,
                            "positionMs" to (if (prepared) videoView.currentPosition else 0),
                            "durationMs" to (if (prepared) videoView.duration else 0),
                            "completed" to completed
                        )
                    )
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun getView(): View = container

    override fun dispose() {
        channel.setMethodCallHandler(null)
        try {
            videoView.stopPlayback()
        } catch (_: Exception) {}
    }
}
