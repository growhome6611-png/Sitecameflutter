package com.growhome.sitecam_flutter

import java.io.File
import java.nio.file.Files
import java.util.UUID
import java.util.zip.ZipFile
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

fun main(){
    val tmp=Files.createTempDirectory("sitecam-backup-test").toFile()
    try{
        val id="00000000-0000-0000-0000-000000000001"
        val sources=linkedMapOf<String,File>()
        fun source(path:String,bytes:ByteArray){val f=tmp.resolve("source_${sources.size}");f.writeBytes(bytes);sources[path]=f}
        source("workspace.json","{\"format\":\"sitecam_backup_1\",\"workspace\":[],\"settings\":{}}".toByteArray())
        source("sitecam_jobs/$id/job.json","{\"state\":\"saved\"}".toByteArray())
        source("sitecam_jobs/$id/photo.jpg",ByteArray(1024*1024){(it%251).toByte()})
        source("sitecam_jobs/$id/raw.jpg",ByteArray(2048){(it%193).toByte()})
        source("sitecam_drawings/$id",ByteArray(8192){(it%31).toByte()})
        source("sitecam_stamp_logos718/${"a".repeat(64)}.png",byteArrayOf(1,2,3))
        val zip=tmp.resolve("backup.zip");val result=BackupArchive.create(zip,sources)
        check(result.files==sources.size&&result.bytes==sources.values.sumOf{it.length()})
        check(BackupArchive.inspect(zip)==result)
        val dest=tmp.resolve("extract").apply{mkdir()};check(BackupArchive.inspect(zip,dest)==result)
        for((name,file) in sources)check(file.readBytes().contentEquals(dest.resolve(name).readBytes()))
        check(runCatching{BackupArchive.inspect(zip,dest)}.isFailure)
        check(runCatching{BackupArchive.create(zip,sources)}.isFailure)
        fun variant(name:String,change:(String,ByteArray)->ByteArray?,extra:Pair<String,ByteArray>?=null):File{
            val f=tmp.resolve(name);ZipOutputStream(f.outputStream()).use{out->ZipFile(zip).use{input->val e=input.entries();while(e.hasMoreElements()){val entry=e.nextElement();val data=change(entry.name,input.getInputStream(entry).use{it.readBytes()})?:continue;out.putNextEntry(ZipEntry(entry.name));out.write(data);out.closeEntry()}};if(extra!=null){out.putNextEntry(ZipEntry(extra.first));out.write(extra.second);out.closeEntry()}};return f
        }
        val damaged=variant("wronghash.zip",{n,b->if(n.endsWith("photo.jpg"))b.apply{this[0]=99}else b});check(runCatching{BackupArchive.inspect(damaged)}.isFailure)
        val missing=variant("missing.zip",{n,b->if(n.endsWith("photo.jpg"))null else b});check(runCatching{BackupArchive.inspect(missing)}.isFailure)
        val traversal=variant("traversal.zip",{_,b->b},"../outside" to byteArrayOf(1));val bad=tmp.resolve("bad_extract").apply{mkdir()};check(runCatching{BackupArchive.inspect(traversal,bad)}.isFailure);check(!tmp.resolve("outside").exists())
        val badManifest=variant("manifest.zip",{n,b->if(n==BackupArchive.MANIFEST)(String(b)+"${"a".repeat(64)}\t1\t../outside\n").toByteArray()else b});check(runCatching{BackupArchive.inspect(badManifest)}.isFailure)
        val duplicate=variant("dupmanifest.zip",{n,b->if(n==BackupArchive.MANIFEST)(String(b)+String(b).lines()[1]+"\n").toByteArray()else b});check(runCatching{BackupArchive.inspect(duplicate)}.isFailure)
        val truncated=tmp.resolve("truncated.zip").apply{writeBytes(zip.readBytes().dropLast(20).toByteArray())};check(runCatching{BackupArchive.inspect(truncated)}.isFailure)
        check(runCatching{BackupArchive.limit("sitecam_jobs/$id/../../workspace.json")}.isFailure)
        val target=tmp.resolve("target").apply{mkdir()};val token=UUID.randomUUID().toString()
        for(name in BackupArchive.roots){val d=dest.resolve(name);d.mkdirs();d.resolve(BackupInstall.MARKER).writeText(token);target.resolve(name).mkdir()}
        check(BackupInstall.empty(target));target.resolve("sitecam_drawings/existing").writeText("keep")
        check(runCatching{BackupInstall.install(target,dest,token)}.isFailure);check(dest.resolve("sitecam_jobs").exists());check(target.resolve("sitecam_drawings/existing").readText()=="keep")
        target.resolve("sitecam_drawings/existing").delete()
        check(runCatching{BackupInstall.install(target,dest,token){error("simulated crash after first move")}}.isFailure)
        check(target.resolve("sitecam_jobs/$id/photo.jpg").exists());check(dest.resolve("sitecam_drawings/$id").exists())
        BackupInstall.install(target,dest,token);BackupInstall.install(target,dest,token)
        for((name,file) in sources)if(name!="workspace.json")check(target.resolve(name).readBytes().contentEquals(file.readBytes()))
        check(!BackupInstall.empty(target));check(runCatching{BackupInstall.install(target,dest,UUID.randomUUID().toString())}.isFailure)
        println("PASS: streaming backup/extraction, SHA mismatch, missing entry, malformed and duplicate manifests, traversal, truncated ZIP, existing destination, interrupted install, idempotent restart, wrong token")
    }finally{tmp.deleteRecursively()}
}
