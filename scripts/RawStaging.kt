package com.growhome.sitecam_flutter

import java.io.File
import java.nio.file.Files
import java.io.FileOutputStream

/** The caller retains the source until its journal is committed. */
internal object RawStaging {
    fun transfer(source: File, target: File, allowLink: Boolean): String {
        require(source.isFile && source.length() > 0) { "Empty capture" }
        require(!target.exists()) { "Capture target already exists" }
        if (allowLink) {
            try {
                Files.createLink(target.toPath(), source.toPath())
                return "link"
            } catch (_: Exception) {
                // Android filesystem / SELinux / cross-volume restrictions may deny links.
                // Never remove a pre-existing destination on a failed link.
                check(!target.exists()) { "Capture target already exists" }
            }
        }
        // Never expose a partially copied JPEG as a committed raw.jpg.
        val partial = File(target.parentFile, target.name + ".part")
        if (partial.exists()) check(partial.delete()) { "Cannot reset partial copy" }
        val expected = source.length()
        source.inputStream().use { input -> FileOutputStream(partial).use { out ->
            input.copyTo(out); out.fd.sync()
        } }
        check(partial.length() == expected && source.length() == expected) { "Incomplete capture copy" }
        check(!target.exists() && partial.renameTo(target)) { "Cannot commit capture copy" }
        return "copy"
    }
    /** Recover only an atomically committed raw file or an intact original source. */
    fun recover(source: File, target: File, expected: Long, allowLink: Boolean): String {
        require(expected > 0) { "Missing capture length" }
        if (target.exists()) {
            check(target.isFile && target.length() == expected) { "Raw image size mismatch; retained for recovery" }
            return "recovered"
        }
        check(source.isFile && source.length() == expected) { "Original capture missing or changed; retained partial data" }
        return transfer(source, target, allowLink)
    }
}
