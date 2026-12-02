package com.zaid.filemanager

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.DocumentsContract
import android.webkit.MimeTypeMap
import androidx.core.app.NotificationCompat
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class FileOperationService : Service() {
    companion object {
        const val CHANNEL_ID = "zaid_file_ops_channel"
        const val NOTIF_ID = 7701
        const val DONE_NOTIF_ID = 7702
        const val EXTRA_OP = "op"
        const val EXTRA_SOURCES = "sources"
        const val EXTRA_DEST = "dest"

        val isCancelled = AtomicBoolean(false)
        @Volatile
        var progressListener: ((Map<String, Any>) -> Unit)? = null
        private val mainHandler = Handler(Looper.getMainLooper())

        fun emitProgress(payload: Map<String, Any>) {
            mainHandler.post {
                progressListener?.invoke(payload)
            }
        }
    }

    private val executor = Executors.newSingleThreadExecutor()
    private lateinit var notifManager: NotificationManager

    override fun onCreate() {
        super.onCreate()
        notifManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        createChannel()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val op = intent?.getStringExtra(EXTRA_OP) ?: "copy"
        val sources = intent?.getStringArrayListExtra(EXTRA_SOURCES) ?: arrayListOf()
        val dest = intent?.getStringExtra(EXTRA_DEST) ?: ""
        isCancelled.set(false)

        val title = opTitle(op)
        val initialNotif = buildProgressNotification(title, "جاري التحضير...", 0, true)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIF_ID, initialNotif, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(NOTIF_ID, initialNotif)
        }

        executor.execute {
            runOperation(op, sources, dest)
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf(startId)
        }
        return START_NOT_STICKY
    }

    private fun opTitle(op: String): String = when (op) {
        "move" -> "جاري نقل الملفات"
        "delete" -> "جاري حذف الملفات"
        else -> "جاري نسخ الملفات"
    }

    private fun opDoneTitle(op: String): String = when (op) {
        "move" -> "تم النقل بنجاح"
        "delete" -> "تم الحذف بنجاح"
        else -> "تم النسخ بنجاح"
    }

    private fun runOperation(op: String, sources: List<String>, destDir: String) {
        val title = opTitle(op)
        var totalBytes = 0L
        var totalItems = 0

        for (src in sources) {
            val f = PathResolver.toFsFile(src)
            if (f.exists()) {
                val stats = countStats(f)
                totalItems += stats.first
                totalBytes += stats.second
            } else {
                totalItems += 1
            }
        }
        if (totalItems == 0) totalItems = sources.size.coerceAtLeast(1)

        var doneBytes = 0L
        var doneItems = 0
        var lastNotifTime = 0L

        fun report(currentName: String, force: Boolean = false) {
            val now = System.currentTimeMillis()
            if (!force && now - lastNotifTime < 180) return
            lastNotifTime = now
            val pct = if (totalBytes > 0) {
                ((doneBytes * 100) / totalBytes).toInt().coerceIn(0, 100)
            } else {
                ((doneItems * 100) / totalItems).coerceIn(0, 100)
            }
            notifManager.notify(
                NOTIF_ID,
                buildProgressNotification(title, "$currentName ($pct%)", pct, false)
            )
            emitProgress(
                mapOf(
                    "op" to op,
                    "currentFile" to currentName,
                    "doneBytes" to doneBytes,
                    "totalBytes" to totalBytes,
                    "doneItems" to doneItems,
                    "totalItems" to totalItems,
                    "percent" to pct,
                    "isDone" to false,
                    "cancelled" to false
                )
            )
        }

        try {
            val resolvedDestDir = if (destDir.isNotEmpty()) PathResolver.toFsPath(destDir) else ""
            for (srcPath in sources) {
                if (isCancelled.get()) break
                val srcFile = PathResolver.toFsFile(srcPath)
                val name = PathResolver.toCleanPath(srcFile.name)
                report(name, force = true)

                if (op == "delete") {
                    if (srcFile.exists()) {
                        deleteRecursive(srcFile) { fname, bytes ->
                            doneItems++
                            doneBytes += bytes
                            report(fname)
                        }
                    } else {
                        deleteSafPath(PathResolver.toCleanPath(srcPath))
                        doneItems++
                        report(name)
                    }
                    continue
                }

                // Copy or Move
                val isMove = op == "move"
                val destFolder = File(resolvedDestDir)
                if (!destFolder.exists()) destFolder.mkdirs()

                val destNeedsSaf = isRestrictedAndroidPath(destDir) && !destFolder.canWrite()
                val srcNeedsSaf = !srcFile.exists() || (isRestrictedAndroidPath(srcPath) && !srcFile.canRead())

                if (destNeedsSaf || srcNeedsSaf) {
                    copyViaSafBridge(
                        PathResolver.toCleanPath(srcPath),
                        PathResolver.toCleanPath(destDir),
                        isMove
                    ) { fname, delta ->
                        doneBytes += delta
                        report(fname)
                    }
                    doneItems++
                    report(name, force = true)
                } else {
                    val target = uniqueDest(destFolder, name)
                    if (isMove && srcFile.renameTo(target)) {
                        val stats = countStats(target)
                        doneItems += stats.first
                        doneBytes += stats.second
                        report(name, force = true)
                    } else {
                        copyRecursive(srcFile, target) { fname, delta, fileFinished ->
                            doneBytes += delta
                            if (fileFinished) doneItems++
                            report(fname)
                        }
                        if (isMove && !isCancelled.get()) {
                            srcFile.deleteRecursively()
                        }
                    }
                }
            }
        } catch (_: Exception) {}

        val cancelled = isCancelled.get()
        emitProgress(
            mapOf(
                "op" to op,
                "currentFile" to "",
                "doneBytes" to doneBytes,
                "totalBytes" to totalBytes,
                "doneItems" to doneItems,
                "totalItems" to totalItems,
                "percent" to if (cancelled) 0 else 100,
                "isDone" to true,
                "cancelled" to cancelled
            )
        )

        val doneMsg = if (cancelled) "تم إلغاء العملية" else "${opDoneTitle(op)} ($doneItems عنصر)"
        notifManager.notify(
            DONE_NOTIF_ID,
            NotificationCompat.Builder(this, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentTitle("مدير الملفات")
                .setContentText(doneMsg)
                .setAutoCancel(true)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .build()
        )
    }

    private fun countStats(file: File): Pair<Int, Long> {
        if (file.isFile) return Pair(1, file.length())
        var count = 0
        var bytes = 0L
        val stack = ArrayDeque<File>()
        stack.add(file)
        while (stack.isNotEmpty()) {
            val cur = stack.removeLast()
            val children = cur.listFiles() ?: continue
            for (c in children) {
                if (c.isFile) {
                    count++
                    bytes += c.length()
                } else if (c.isDirectory) {
                    stack.add(c)
                }
            }
        }
        return Pair(count.coerceAtLeast(1), bytes)
    }

    private fun uniqueDest(destDir: File, baseName: String): File {
        var candidate = File(destDir, baseName)
        if (!candidate.exists()) return candidate
        val dot = baseName.lastIndexOf('.')
        val stem = if (dot > 0) baseName.substring(0, dot) else baseName
        val ext = if (dot > 0) baseName.substring(dot) else ""
        var i = 1
        while (candidate.exists()) {
            candidate = File(destDir, "$stem ($i)$ext")
            i++
        }
        return candidate
    }

    private fun copyRecursive(
        src: File,
        dst: File,
        onChunk: (String, Long, Boolean) -> Unit
    ) {
        if (isCancelled.get()) return
        if (src.isDirectory) {
            if (!dst.exists()) dst.mkdirs()
            val children = src.listFiles() ?: return
            for (child in children) {
                if (isCancelled.get()) return
                copyRecursive(child, File(dst, child.name), onChunk)
            }
        } else {
            dst.parentFile?.mkdirs()
            val buf = ByteArray(64 * 1024)
            FileInputStream(src).use { ins ->
                FileOutputStream(dst).use { outs ->
                    var read: Int
                    while (ins.read(buf).also { read = it } != -1) {
                        if (isCancelled.get()) return
                        outs.write(buf, 0, read)
                        onChunk(src.name, read.toLong(), false)
                    }
                }
            }
            onChunk(src.name, 0L, true)
        }
    }

    private fun deleteRecursive(file: File, onDeleted: (String, Long) -> Unit) {
        if (isCancelled.get()) return
        if (file.isDirectory) {
            file.listFiles()?.forEach { child ->
                if (!isCancelled.get()) deleteRecursive(child, onDeleted)
            }
            file.delete()
        } else {
            val len = file.length()
            val name = file.name
            file.delete()
            onDeleted(name, len)
        }
    }

    private fun isRestrictedAndroidPath(path: String): Boolean {
        val norm = path.replace('\\', '/')
        return norm.contains("/Android/data") || norm.contains("/Android/obb")
    }

    private fun findSafTreeUri(targetPath: String): Uri? {
        val root = Environment.getExternalStorageDirectory().absolutePath
        val rel = targetPath.removePrefix(root).trimStart('/')
        for (perm in contentResolver.persistedUriPermissions) {
            if (!perm.isReadPermission) continue
            val treeId = try {
                DocumentsContract.getTreeDocumentId(perm.uri)
            } catch (_: Exception) {
                continue
            }
            val treeRel = treeId.substringAfter("primary:", "")
            if (rel == treeRel || rel.startsWith("$treeRel/")) return perm.uri
        }
        return null
    }

    private fun safDocUriForPath(treeUri: Uri, fullPath: String): Uri {
        val root = Environment.getExternalStorageDirectory().absolutePath
        val rel = fullPath.removePrefix(root).trimStart('/')
        return DocumentsContract.buildDocumentUriUsingTree(treeUri, "primary:$rel")
    }

    private fun deleteSafPath(fullPath: String) {
        val tree = findSafTreeUri(fullPath) ?: return
        try {
            DocumentsContract.deleteDocument(contentResolver, safDocUriForPath(tree, fullPath))
        } catch (_: Exception) {}
    }

    private fun copyViaSafBridge(
        srcPath: String,
        destDir: String,
        isMove: Boolean,
        onChunk: (String, Long) -> Unit
    ) {
        val name = File(srcPath).name
        val srcTree = findSafTreeUri(srcPath)
        val dstTree = findSafTreeUri(destDir)
        val buf = ByteArray(64 * 1024)

        try {
            val input = if (File(srcPath).canRead() && File(srcPath).isFile) {
                FileInputStream(File(srcPath))
            } else if (srcTree != null) {
                contentResolver.openInputStream(safDocUriForPath(srcTree, srcPath))
            } else null

            if (input == null) return

            val output = if (File(destDir).canWrite()) {
                FileOutputStream(uniqueDest(File(destDir), name))
            } else if (dstTree != null) {
                val parentUri = safDocUriForPath(dstTree, destDir)
                val ext = name.substringAfterLast('.', "").lowercase()
                val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "application/octet-stream"
                val created = DocumentsContract.createDocument(contentResolver, parentUri, mime, name)
                if (created != null) contentResolver.openOutputStream(created) else null
            } else null

            if (output == null) {
                input.close()
                return
            }

            input.use { ins ->
                output.use { outs ->
                    var read: Int
                    while (ins.read(buf).also { read = it } != -1) {
                        if (isCancelled.get()) return
                        outs.write(buf, 0, read)
                        onChunk(name, read.toLong())
                    }
                }
            }

            if (isMove && !isCancelled.get()) {
                if (File(srcPath).exists() && File(srcPath).canWrite()) {
                    File(srcPath).delete()
                } else {
                    deleteSafPath(srcPath)
                }
            }
        } catch (_: Exception) {}
    }

    private fun buildProgressNotification(
        title: String,
        text: String,
        percent: Int,
        indeterminate: Boolean
    ): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val pi = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(title)
            .setContentText(text)
            .setProgress(100, percent, indeterminate)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(pi)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                "عمليات الملفات (نسخ / نقل / حذف)",
                NotificationManager.IMPORTANCE_LOW
            )
            notifManager.createNotificationChannel(ch)
        }
    }
}
