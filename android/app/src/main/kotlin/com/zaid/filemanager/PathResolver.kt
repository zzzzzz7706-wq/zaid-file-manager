package com.zaid.filemanager

import java.io.File

object PathResolver {
    private val zwChars = charArrayOf('\u200b', '\u200c', '\u200d', '\ufeff')
    private val cleanRegex = Regex("[\u200b\u200c\u200d\ufeff]")

    fun toCleanPath(path: String): String = path.replace(cleanRegex, "")

    private val restrictedRegex = Regex("/Android/(data|obb)(/|$)", RegexOption.IGNORE_CASE)

    private fun isAndroidRestricted(clean: String): Boolean {
        val norm = clean.replace('\\', '/')
        return restrictedRegex.containsMatchIn(norm)
    }

    private fun injectZw(clean: String, zw: Char): String {
        val norm = clean.replace('\\', '/')
        for (folder in arrayOf("data", "obb")) {
            val needle = "/Android/$folder"
            val idx = norm.indexOf(needle, ignoreCase = true)
            if (idx >= 0) {
                val afterIdx = idx + needle.length
                if (afterIdx == norm.length || norm[afterIdx] == '/') {
                    val actualPrefix = norm.substring(idx, idx + 9)
                    val actualFolder = norm.substring(idx + 9, afterIdx)
                    return norm.substring(0, idx) + actualPrefix + zw + actualFolder + norm.substring(afterIdx)
                }
            }
        }
        return norm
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
