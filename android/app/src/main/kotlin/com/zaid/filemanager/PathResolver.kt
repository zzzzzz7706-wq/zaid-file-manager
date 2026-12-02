package com.zaid.filemanager

import java.io.File

object PathResolver {
    private val zwChars = charArrayOf('\u200b', '\u200c', '\u200d', '\ufeff')
    private val cleanRegex = Regex("[\u200b\u200c\u200d\ufeff]")

    fun toCleanPath(path: String): String = path.replace(cleanRegex, "")

    private fun isAndroidRestricted(clean: String): Boolean {
        val norm = clean.replace('\\', '/')
        return Regex("/Android/(data|obb)(/|$)", RegexOption.IGNORE_CASE).containsMatchIn(norm)
    }

    private fun injectZw(clean: String, zw: Char): String {
        return clean
            .replaceFirst(Regex("/Android/data(/|$)", RegexOption.IGNORE_CASE)) { m ->
                val tail = m.groupValues[1]
                "/Android/${zw}data$tail"
            }
            .replaceFirst(Regex("/Android/obb(/|$)", RegexOption.IGNORE_CASE)) { m ->
                val tail = m.groupValues[1]
                "/Android/${zw}obb$tail"
            }
    }

    fun toFsPath(rawPath: String): String {
        val clean = toCleanPath(rawPath)
        if (!isAndroidRestricted(clean)) return clean

        // If plain path is directly readable/listable (e.g. Android 10 or rooted), use it
        val plain = File(clean)
        if (plain.isDirectory && plain.list() != null) return clean
        if (plain.isFile && plain.canRead()) return clean

        // Try Linux ext4/f2fs casefold zero-width bypass characters
        for (zw in zwChars) {
            val candidate = injectZw(clean, zw)
            val f = File(candidate)
            if (f.isDirectory && f.list() != null) return candidate
            if (f.isFile && f.exists()) return candidate
            // For new files/folders being created, check parent directory
            val parent = f.parentFile
            if (parent != null && parent.isDirectory && parent.list() != null) {
                return candidate
            }
        }

        // Default to primary \u200b bypass path
        return injectZw(clean, '\u200b')
    }

    fun toFsFile(rawPath: String): File = File(toFsPath(rawPath))
}
