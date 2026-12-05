package com.growhome.sitecam_flutter

import java.io.File
import java.nio.file.Files
import java.security.MessageDigest

fun main(){
    val dir=Files.createTempDirectory("sitecam-fingerprint").toFile()
    try{
        val fp=AssetFingerprint(2);val f=File(dir,"photo.jpg")
        check(fp.get(f,1024)==null)
        f.writeText("abc");val first=fp.get(f,1024)!!
        check(first["sha"]=="ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        check(first["size"]==3L&&fp.get(f,1024)==first)
        check(runCatching{fp.get(f,2)}.isFailure)
        val before=f.lastModified();f.writeText("xyz");check(f.setLastModified(before+3000));val second=fp.get(f,1024)!!;check(second!=first&&second["size"]==3L)
        f.writeText("longer");check(fp.get(f,1024)!!["size"]==6L)
        f.delete();check(fp.get(f,1024)==null)
        f.writeText("");check(runCatching{fp.get(f,1024)}.isFailure)
        val large=File(dir,"large.pdf");val data=ByteArray(2*1024*1024+17){(it%251).toByte()};large.writeBytes(data)
        val expected=MessageDigest.getInstance("SHA-256").digest(data).joinToString(""){"%02x".format(it.toInt() and 255)}
        check(fp.get(large,3L*1024*1024)==mapOf("sha" to expected,"size" to data.size.toLong()))
        val another=File(dir,"other");another.writeText("other");check(fp.get(another,1024)!=null);val third=File(dir,"third");third.writeText("third");check(fp.get(third,1024)!=null);check(fp.get(large,3L*1024*1024)!!["sha"]==expected)
        println("AssetFingerprint: all checks passed (missing, SHA-256, reuse, bounds, mutation, deletion, empty, streaming, eviction)")
    }finally{dir.deleteRecursively()}
}
