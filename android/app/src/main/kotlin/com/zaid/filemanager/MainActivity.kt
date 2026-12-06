package com.zaid.filemanager

import android.Manifest
import android.app.Activity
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
import android.provider.DocumentsContract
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
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.Inet4Address
import java.net.NetworkInterface
import java.util.concurrent.Executors
import java.util.zip.Deflater
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.zaid.filemanager/native"
    private val PROGRESS_CHANNEL = "com.zaid.filemanager/op_progress"
    private val STORAGE_PERM_CODE = 1001
    private val SAF_REQUEST_CODE = 1002
    private val NOTIF_PERM_CODE = 1003
    private val thumbExecutor = Executors.newFixedThreadPool(4)
    private var mediaPlayer: MediaPlayer? = null
    private var currentAudioPath: String? = null
    private var audioCompleted: Boolean = false
    private var pendingSafResult: MethodChannel.Result? = null

    private val knownFolderPackages = mapOf(
        "mt2" to "bin.mt.plus",
        "pixellab" to "com.imaginstudio.imagetools.pixellab",
        "whatsapp" to "com.whatsapp",
        "whatsapp business" to "com.whatsapp.w4b",
        "telegram" to "org.telegram.messenger",
        "adm" to "com.dv.adm",
        "snaptube" to "com.snaptube.premium",
        "sketchware" to "com.besome.sketch",
        "zapya" to "com.dewmobile.kuaiya.play",
        "shareit" to "com.lenovo.anyshare.gps",
        "epson iprint" to "epson.print",
        "antigravity" to "com.agy"
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.zaid.filemanager/video_view",
            NativeVideoViewFactory(flutterEngine.dartExecutor.binaryMessenger)
        )

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, PROGRESS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    FileOperationService.progressListener = { payload ->
                        events?.success(payload)
                    }
                }

                override fun onCancel(arguments: Any?) {
                    FileOperationService.progressListener = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasStoragePermission" -> result.success(hasStoragePermission())
                "requestStoragePermission" -> {
                    requestStoragePermission()
                    result.success(true)
                }
                "startFileOperation" -> {
                    val op = call.argument<String>("op") ?: "copy"
                    val sources = call.argument<List<String>>("sources") ?: emptyList()
                    val dest = call.argument<String>("dest") ?: ""
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                            != PackageManager.PERMISSION_GRANTED
                        ) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                NOTIF_PERM_CODE
                            )
                        }
                    }
                    val svcIntent = Intent(this, FileOperationService::class.java).apply {
                        putExtra(FileOperationService.EXTRA_OP, op)
                        putStringArrayListExtra(FileOperationService.EXTRA_SOURCES, ArrayList(sources))
                        putExtra(FileOperationService.EXTRA_DEST, dest)
                    }
                    ContextCompat.startForegroundService(this, svcIntent)
                    result.success(true)
                }
                "cancelFileOperation" -> {
                    FileOperationService.isCancelled.set(true)
                    result.success(true)
                }
                "getAppsForFile" -> {
                    val path = call.argument<String>("path") ?: ""
                    thumbExecutor.execute {
                        val list = getAppsForFile(path)
                        runOnUiThread { result.success(list) }
                    }
                }
                "openFileWithApp" -> {
                    val path = call.argument<String>("path") ?: ""
                    val pkg = call.argument<String>("packageName") ?: ""
                    val cls = call.argument<String>("activityName") ?: ""
                    result.success(openFileWithApp(path, pkg, cls))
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
                "getStorageVolumes" -> {
                    result.success(getStorageVolumes())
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
                "getAppIcon" -> {
                    val pkg = call.argument<String>("packageName")
                    if (pkg.isNullOrEmpty()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    thumbExecutor.execute {
                        val iconPath = getOrCreatePackageIcon(pkg)
                        runOnUiThread { result.success(iconPath) }
                    }
                }
                "backupApp" -> {
                    val pkg = call.argument<String>("packageName") ?: ""
                    val destDir = call.argument<String>("destDir") ?: ""
                    if (pkg.isEmpty() || destDir.isEmpty()) {
                        result.error("INVALID_ARG", "Missing packageName or destDir", null)
                        return@setMethodCallHandler
                    }
                    thumbExecutor.execute {
                        try {
                            val savedPath = backupInstalledApp(pkg, destDir)
                            runOnUiThread { result.success(savedPath) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("BACKUP_ERROR", e.message, null) }
                        }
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
                "getApkDetails" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    thumbExecutor.execute {
                        val details = getApkDetails(path)
                        runOnUiThread { result.success(details) }
                    }
                }
                "getFolderAppIcon" -> {
                    val folderName = call.argument<String>("folderName")
                    if (folderName == null) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    thumbExecutor.execute {
                        val iconPath = getOrCreateFolderAppIcon(folderName)
                        runOnUiThread { result.success(iconPath) }
                    }
                }
                // --- SAF Support for Android/data & Android/obb ---
                "hasSafAccess" -> {
                    val targetPath = call.argument<String>("path") ?: ""
                    result.success(findPersistedSafUri(targetPath) != null)
                }
                "requestSafAccess" -> {
                    val targetPath = call.argument<String>("path") ?: "/storage/emulated/0/Android/data"
                    pendingSafResult = result
                    requestSafDirectory(targetPath)
                }
                "listSafDirectory" -> {
                    val targetPath = call.argument<String>("path") ?: ""
                    thumbExecutor.execute {
                        val list = listSafDirectory(targetPath)
                        runOnUiThread { result.success(list) }
                    }
                }
                "listAndroidDataFolders" -> {
                    val targetPath = call.argument<String>("path") ?: ""
                    thumbExecutor.execute {
                        val list = listAndroidDataFolders(targetPath)
                        runOnUiThread { result.success(list) }
                    }
                }
                // --- Built-in Audio Player ---
                "audioPlay" -> {
                    val path = call.argument<String>("path")
                    result.success(if (path != null) playAudio(path) else false)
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

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == SAF_REQUEST_CODE) {
            val uri = data?.data
            if (resultCode == Activity.RESULT_OK && uri != null) {
                try {
                    val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                    contentResolver.takePersistableUriPermission(uri, flags)
                    pendingSafResult?.success(true)
                } catch (_: Exception) {
                    pendingSafResult?.success(false)
                }
            } else {
                pendingSafResult?.success(false)
            }
            pendingSafResult = null
        }
    }

    private fun relativeExternalPath(path: String): String {
        val root = Environment.getExternalStorageDirectory().absolutePath
        return path.removePrefix(root).trimStart('/')
    }

    private fun findPersistedSafUri(targetPath: String): Uri? {
        val rel = relativeExternalPath(targetPath)
        for (perm in contentResolver.persistedUriPermissions) {
            if (!perm.isReadPermission) continue
            val treeId = try {
                DocumentsContract.getTreeDocumentId(perm.uri)
            } catch (_: Exception) {
                continue
            }
            val treeRel = treeId.substringAfter("primary:", "")
            if (rel == treeRel || rel.startsWith("$treeRel/")) {
                return perm.uri
            }
        }
        return null
    }

    private fun requestSafDirectory(targetPath: String) {
        val rel = relativeExternalPath(targetPath)
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val docUri = DocumentsContract.buildDocumentUri(
                    "com.android.externalstorage.documents",
                    "primary:$rel"
                )
                putExtra(DocumentsContract.EXTRA_INITIAL_URI, docUri)
            }
        }
        try {
            startActivityForResult(intent, SAF_REQUEST_CODE)
        } catch (_: Exception) {
            pendingSafResult?.success(false)
            pendingSafResult = null
        }
    }

    private fun listSafDirectory(targetPath: String): List<Map<String, Any>> {
        val treeUri = findPersistedSafUri(targetPath) ?: return emptyList()
        val rel = relativeExternalPath(targetPath)
        val docId = "primary:$rel"
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, docId)
        val results = ArrayList<Map<String, Any>>()
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE,
            DocumentsContract.Document.COLUMN_LAST_MODIFIED
        )
        try {
            contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
                val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
                val sizeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)
                val modIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)

                while (cursor.moveToNext()) {
                    val name = if (nameIdx >= 0) cursor.getString(nameIdx) ?: continue else continue
                    val mime = if (mimeIdx >= 0) cursor.getString(mimeIdx) ?: "" else ""
                    val isDir = mime == DocumentsContract.Document.MIME_TYPE_DIR
                    val size = if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) cursor.getLong(sizeIdx) else 0L
                    val modified = if (modIdx >= 0 && !cursor.isNull(modIdx)) cursor.getLong(modIdx) else System.currentTimeMillis()
                    results.add(
                        mapOf(
                            "name" to name,
                            "path" to "$targetPath/$name",
                            "isDirectory" to isDir,
                            "size" to size,
                            "modifiedMs" to modified
                        )
                    )
                }
            }
        } catch (_: Exception) {}
        return results
    }

    private fun listAndroidDataFolders(targetPath: String): List<Map<String, Any>> {
        val results = ArrayList<Map<String, Any>>()
        try {
            val packages = packageManager.getInstalledPackages(0)
            for (pkgInfo in packages) {
                val pkg = pkgInfo.packageName ?: continue
                val dir = File(targetPath, pkg)
                if (dir.exists()) {
                    results.add(
                        mapOf(
                            "name" to pkg,
                            "path" to dir.absolutePath,
                            "isDirectory" to true,
                            "size" to 0L,
                            "modifiedMs" to dir.lastModified()
                        )
                    )
                }
            }
            results.sortBy { (it["name"] as String).lowercase() }
        } catch (_: Exception) {}
        return results
    }

    private fun getOrCreatePackageIcon(pkgName: String): String? {
        return try {
            val key = "pkg_${pkgName.hashCode()}.png"
            val outFile = File(thumbsDir(), key)
            if (outFile.exists() && outFile.length() > 0) return outFile.absolutePath

            val drawable = packageManager.getApplicationIcon(pkgName)
            val bmp = drawableToBitmap(drawable, 96)
            FileOutputStream(outFile).use { fos ->
                bmp.compress(Bitmap.CompressFormat.PNG, 92, fos)
            }
            bmp.recycle()
            outFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    private fun getOrCreateFolderAppIcon(folderName: String): String? {
        val pkgName = when {
            folderName.contains(".") && !folderName.startsWith(".") -> folderName
            else -> knownFolderPackages[folderName.lowercase()]
        } ?: return null
        return getOrCreatePackageIcon(pkgName)
    }

    private fun getApkDetails(rawPath: String): Map<String, Any?>? {
        return try {
            val apkPath = PathResolver.toFsPath(rawPath)
            val file = File(apkPath)
            if (!file.exists()) return null
            val pm = packageManager
            val pkgInfo = pm.getPackageArchiveInfo(apkPath, 0) ?: return null
            val appInfo = pkgInfo.applicationInfo ?: return null
            appInfo.sourceDir = apkPath
            appInfo.publicSourceDir = apkPath
            val appName = pm.getApplicationLabel(appInfo)?.toString() ?: file.nameWithoutExtension
            val pkgName = pkgInfo.packageName ?: ""
            val verName = pkgInfo.versionName ?: "1.0"
            val verCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                pkgInfo.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                pkgInfo.versionCode.toLong()
            }
            var installedVer = ""
            try {
                val installed = pm.getPackageInfo(pkgName, 0)
                val ivCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    installed.longVersionCode
                } else {
                    @Suppress("DEPRECATION")
                    installed.versionCode.toLong()
                }
                installedVer = "${installed.versionName ?: ""} ($ivCode)"
            } catch (_: Exception) {}
            val iconPath = getOrCreateApkIcon(apkPath)
            mapOf(
                "appName" to appName,
                "packageName" to pkgName,
                "versionName" to verName,
                "versionCode" to verCode,
                "installedVersion" to installedVer,
                "sizeBytes" to file.length(),
                "iconPath" to iconPath
            )
        } catch (_: Exception) {
            null
        }
    }

    override fun onDestroy() {
        stopAudio()
        super.onDestroy()
    }

    private fun playAudio(rawPath: String): Boolean {
        return try {
            val path = PathResolver.toFsPath(rawPath)
            stopAudio()
            audioCompleted = false
            val mp = MediaPlayer()
            mp.setDataSource(path)
            mp.setOnCompletionListener { audioCompleted = true }
            mp.prepare()
            mp.start()
            mediaPlayer = mp
            currentAudioPath = rawPath
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun stopAudio() {
        try { mediaPlayer?.stop() } catch (_: Exception) {}
        try { mediaPlayer?.release() } catch (_: Exception) {}
        mediaPlayer = null
        currentAudioPath = null
        audioCompleted = false
    }

    private fun thumbsDir(): File {
        val dir = File(cacheDir, "thumbs")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    private fun getOrCreateVideoThumbnail(rawPath: String): String? {
        return try {
            val videoPath = PathResolver.toFsPath(rawPath)
            val file = File(videoPath)
            if (!file.exists()) return null
            val key = "vid_${rawPath.hashCode()}_${file.lastModified()}.jpg"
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

    private fun getOrCreateApkIcon(rawPath: String): String? {
        return try {
            val apkPath = PathResolver.toFsPath(rawPath)
            val file = File(apkPath)
            if (!file.exists()) return null
            val key = "apk_${rawPath.hashCode()}_${file.lastModified()}.png"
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

    private fun getStorageVolumes(): List<Map<String, Any>> {
        val list = ArrayList<Map<String, Any>>()
        val seen = HashSet<String>()
        try {
            val primary = Environment.getExternalStorageDirectory().absolutePath
            val extDirs = getExternalFilesDirs(null)
            for (dir in extDirs) {
                if (dir == null) continue
                val abs = dir.absolutePath
                val rootPath = abs.substringBefore("/Android/data", abs)
                if (!seen.add(rootPath)) continue
                val rootFile = File(rootPath)
                if (!rootFile.exists()) continue
                val stat = StatFs(rootPath)
                val total = stat.totalBytes
                val free = stat.availableBytes
                val isPrimary = rootPath == primary
                list.add(
                    mapOf(
                        "rootPath" to rootPath,
                        "label" to (if (isPrimary) "التخزين الداخلي" else "التخزين الخارجي (${rootFile.name})"),
                        "isRemovable" to !isPrimary,
                        "totalBytes" to total,
                        "freeBytes" to free,
                        "usedBytes" to (total - free)
                    )
                )
            }
        } catch (_: Exception) {}
        return list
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
        val cleanName = PathResolver.toCleanPath(file.name)
        val ext = cleanName.substringAfterLast('.', "").lowercase()
        if (ext == "apk") return "application/vnd.android.package-archive"
        if (ext == "pdf") return "application/pdf"
        val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
        return mime ?: "*/*"
    }

    private fun shareableFile(rawPath: String): File? {
        val fsFile = PathResolver.toFsFile(rawPath)
        if (!fsFile.exists()) return null
        val clean = PathResolver.toCleanPath(rawPath)
        // If inside Android/data or Android/obb, stage to cache/shared if <= 80MB so external apps without \u200b access can read URI seamlessly
        if (fsFile.absolutePath != clean && fsFile.length() <= 80L * 1024L * 1024L) {
            return try {
                val sharedDir = File(cacheDir, "shared")
                if (!sharedDir.exists()) sharedDir.mkdirs()
                val staged = File(sharedDir, PathResolver.toCleanPath(fsFile.name))
                if (!staged.exists() || staged.length() != fsFile.length()) {
                    fsFile.copyTo(staged, overwrite = true)
                }
                staged
            } catch (_: Exception) {
                fsFile
            }
        }
        return fsFile
    }

    private fun openFile(path: String): Boolean {
        return try {
            val file = shareableFile(path) ?: return false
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

    private fun getAppsForFile(path: String): List<Map<String, Any>> {
        val list = ArrayList<Map<String, Any>>()
        try {
            val file = PathResolver.toFsFile(path)
            if (!file.exists()) return list
            val dummyFile = File(cacheDir, PathResolver.toCleanPath(file.name))
            if (!dummyFile.exists()) dummyFile.createNewFile()
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", dummyFile)
            val mime = getMimeType(file)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val pm = packageManager
            val resolved = pm.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)
            val seen = HashSet<String>()
            for (ri in resolved) {
                val ai = ri.activityInfo ?: continue
                val key = "${ai.packageName}/${ai.name}"
                if (ai.packageName == packageName || !seen.add(key)) continue
                val label = ri.loadLabel(pm)?.toString() ?: ai.packageName
                var iconPath = ""
                try {
                    val iconFile = File(thumbsDir(), "act_${ai.packageName.hashCode()}.png")
                    if (!iconFile.exists() || iconFile.length() == 0L) {
                        val d = ri.loadIcon(pm)
                        val bmp = drawableToBitmap(d, 96)
                        FileOutputStream(iconFile).use { fos ->
                            bmp.compress(Bitmap.CompressFormat.PNG, 90, fos)
                        }
                        bmp.recycle()
                    }
                    iconPath = iconFile.absolutePath
                } catch (_: Exception) {}
                list.add(
                    mapOf(
                        "label" to label,
                        "packageName" to ai.packageName,
                        "activityName" to ai.name,
                        "iconPath" to iconPath
                    )
                )
            }
            list.sortBy { (it["label"] as String).lowercase() }
        } catch (_: Exception) {}
        return list
    }

    private fun openFileWithApp(path: String, pkg: String, cls: String): Boolean {
        return try {
            val file = shareableFile(path) ?: return false
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val mime = getMimeType(file)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mime)
                setClassName(pkg, cls)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            openFile(path)
        }
    }

    private fun shareFiles(paths: List<String>): Boolean {
        if (paths.isEmpty()) return false
        return try {
            val uris = ArrayList<Uri>()
            for (p in paths) {
                val f = shareableFile(p)
                if (f != null && f.exists() && f.isFile) {
                    uris.add(FileProvider.getUriForFile(this, "$packageName.fileprovider", f))
                }
            }
            if (uris.isEmpty()) return false
            val firstFile = shareableFile(paths[0]) ?: File(paths[0])
            val intent = if (uris.size == 1) {
                val mime = getMimeType(firstFile)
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
            val apkPath = appInfo.sourceDir ?: continue
            val apkFile = File(apkPath)
            val isSystem = (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
            val splits = appInfo.splitSourceDirs
                ?.filter { File(it).exists() }
                ?: emptyList()
            var totalSize = if (apkFile.exists()) apkFile.length() else 0L
            for (sp in splits) {
                totalSize += File(sp).length()
            }
            list.add(
                mapOf(
                    "name" to (pm.getApplicationLabel(appInfo)?.toString() ?: pkgInfo.packageName),
                    "packageName" to pkgInfo.packageName,
                    "versionName" to (pkgInfo.versionName ?: ""),
                    "apkPath" to apkPath,
                    "splitApkPaths" to splits,
                    "sizeBytes" to totalSize,
                    "isSystemApp" to isSystem
                )
            )
        }
        list.sortBy { (it["name"] as String).lowercase() }
        return list
    }

    private fun backupInstalledApp(pkgName: String, rawDestDir: String): String {
        val pm = packageManager
        val pkgInfo = pm.getPackageInfo(pkgName, 0)
        val appInfo = pkgInfo.applicationInfo
            ?: throw IllegalStateException("ApplicationInfo missing")
        val baseApk = File(
            appInfo.sourceDir ?: throw IllegalStateException("Base APK missing")
        )
        if (!baseApk.exists()) {
            throw IllegalStateException("Base APK file not found")
        }

        val splits = appInfo.splitSourceDirs
            ?.map { File(it) }
            ?.filter { it.exists() && it.isFile }
            ?: emptyList()

        val outDir = File(PathResolver.toFsPath(rawDestDir))
        if (!outDir.exists()) outDir.mkdirs()

        val rawLabel = pm.getApplicationLabel(appInfo)?.toString() ?: pkgName
        val safeLabel = rawLabel
            .replace(Regex("[^\\w\\u0600-\\u06FF\\-.]"), "_")
            .ifEmpty { pkgName }
        val ver = (pkgInfo.versionName ?: "1.0")
            .replace(Regex("[^\\w\\-.]"), "_")

        if (splits.isEmpty()) {
            val outFile = File(outDir, "${safeLabel}_${ver}.apk")
            baseApk.copyTo(outFile, overwrite = true)
            return PathResolver.toCleanPath(outFile.absolutePath)
        } else {
            val outFile = File(outDir, "${safeLabel}_${ver}.apks")
            val buffer = ByteArray(64 * 1024)
            val seenNames = HashSet<String>()
            seenNames.add("base.apk")

            ZipOutputStream(BufferedOutputStream(FileOutputStream(outFile))).use { zos ->
                zos.setLevel(Deflater.BEST_SPEED)
                val entries = ArrayList<Pair<String, File>>(1 + splits.size)
                entries.add("base.apk" to baseApk)
                for ((idx, sp) in splits.withIndex()) {
                    var entryName = sp.name
                    if (!entryName.endsWith(".apk", ignoreCase = true)) {
                        entryName = "split_$idx.apk"
                    }
                    if (!seenNames.add(entryName)) {
                        entryName = "split_${idx}_$entryName"
                        seenNames.add(entryName)
                    }
                    entries.add(entryName to sp)
                }

                for ((entryName, apkFile) in entries) {
                    val zipEntry = ZipEntry(entryName)
                    zipEntry.time = apkFile.lastModified()
                    zos.putNextEntry(zipEntry)
                    BufferedInputStream(FileInputStream(apkFile)).use { ins ->
                        var read: Int
                        while (ins.read(buffer).also { read = it } != -1) {
                            zos.write(buffer, 0, read)
                        }
                    }
                    zos.closeEntry()
                }
            }
            return PathResolver.toCleanPath(outFile.absolutePath)
        }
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
        videoView.setOnCompletionListener { completed = true }
        videoView.setOnErrorListener { _, _, _ -> true }

        if (initialPath.isNotEmpty()) {
            videoView.setVideoPath(PathResolver.toFsPath(initialPath))
        }

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setPath" -> {
                    val p = call.argument<String>("path") ?: ""
                    prepared = false
                    completed = false
                    videoView.stopPlayback()
                    videoView.setVideoPath(PathResolver.toFsPath(p))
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
        try { videoView.stopPlayback() } catch (_: Exception) {}
    }
}
