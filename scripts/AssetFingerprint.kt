package com.growhome.sitecam_flutter

import java.io.File
import java.security.MessageDigest

/** Only for immutable, app-private completed photos and imported drawings. */
class AssetFingerprint(private val limit:Int=4096) {
    private data class Entry(val size:Long,val modified:Long,val sha:String)
    private val cache=LinkedHashMap<String,Entry>(16,0.75f,true)
    fun get(file:File,max:Long):Map<String,Any>? {
        val key=file.absolutePath
        if(!file.isFile){synchronized(cache){cache.remove(key)};return null}
        val size=file.length();val modified=file.lastModified()
        require(size in 1..max){"Invalid asset size"}
        val previous=synchronized(cache){cache[key]}
        if(previous!=null&&modified>0&&previous.size==size&&previous.modified==modified)
            return mapOf("sha" to previous.sha,"size" to size)
        val md=MessageDigest.getInstance("SHA-256")
        var read=0L
        file.inputStream().buffered(65536).use{input->val buf=ByteArray(65536);while(true){val n=input.read(buf);if(n<0)break;read+=n;require(read<=max);md.update(buf,0,n)}}
        check(file.isFile&&read==size&&file.length()==size&&file.lastModified()==modified){"Asset changed during verification"}
        val sha=md.digest().joinToString(""){"%02x".format(it.toInt() and 255)}
        if(modified>0)synchronized(cache){cache[key]=Entry(size,modified,sha);while(cache.size>limit){val i=cache.entries.iterator();i.next();i.remove()}}
        return mapOf("sha" to sha,"size" to size)
    }
}
