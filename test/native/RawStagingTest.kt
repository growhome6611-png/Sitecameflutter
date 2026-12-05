package com.growhome.sitecam_flutter

import java.nio.file.Files

fun main(){
    val root=Files.createTempDirectory("sitecam-stage-test").toFile()
    try {
        val src=root.resolve("camera.jpg");src.writeBytes(ByteArray(524288){(it%251).toByte()})
        val expected=src.readBytes();val raw=root.resolve("raw.jpg")
        check(RawStaging.transfer(src,raw,true)=="link")
        check(Files.isSameFile(src.toPath(),raw.toPath()))
        check(src.delete());check(raw.readBytes().contentEquals(expected))
        val copied=root.resolve("copy.jpg");check(RawStaging.transfer(raw,copied,false)=="copy")
        check(!Files.isSameFile(raw.toPath(),copied.toPath()));check(copied.readBytes().contentEquals(expected))
        check(runCatching{RawStaging.transfer(raw,copied,true)}.isFailure)
        check(copied.readBytes().contentEquals(expected));check(raw.exists())
        val empty=root.resolve("empty.jpg");empty.createNewFile();check(runCatching{RawStaging.transfer(empty,root.resolve("bad.jpg"),false)}.isFailure)
        val before=root.resolve("before.jpg");before.writeBytes(expected)
        val recovered=root.resolve("recovered.jpg")
        check(RawStaging.recover(before,recovered,expected.size.toLong(),false)=="copy")
        check(recovered.readBytes().contentEquals(expected)&&before.exists())
        check(before.delete())
        check(RawStaging.recover(before,recovered,expected.size.toLong(),false)=="recovered")
        check(recovered.readBytes().contentEquals(expected))
        val partial=root.resolve("later.jpg.part");partial.writeBytes(byteArrayOf(1,2,3))
        val later=root.resolve("later.jpg")
        check(runCatching{RawStaging.recover(before,later,expected.size.toLong(),false)}.isFailure)
        check(partial.readBytes().contentEquals(byteArrayOf(1,2,3))&&!later.exists())
        before.writeBytes(expected)
        check(RawStaging.recover(before,later,expected.size.toLong(),false)=="copy")
        check(!partial.exists()&&later.readBytes().contentEquals(expected))
        val mismatch=root.resolve("mismatch.jpg");mismatch.writeBytes(byteArrayOf(4))
        check(runCatching{RawStaging.recover(before,mismatch,expected.size.toLong(),false)}.isFailure)
        check(mismatch.readBytes().contentEquals(byteArrayOf(4))&&before.exists())
        before.writeBytes(byteArrayOf(9))
        check(runCatching{RawStaging.recover(before,root.resolve("changed.jpg"),expected.size.toLong(),false)}.isFailure)
        println("PASS: recovery before transfer, after commit, partial copy, missing source, mismatched raw and changed source")
        println("PASS: hard link, source deletion after journal, copy, existing destination protection, empty source rejection")
    }finally{root.deleteRecursively()}
}
