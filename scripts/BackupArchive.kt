package com.growhome.sitecam_flutter

import java.io.File
import java.io.InputStream
import java.io.OutputStream
import java.security.MessageDigest
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

/** Portable, bounded, streaming archive. No Android or ZIP path extraction library needed. */
internal object BackupArchive {
    const val MAX_TOTAL = 8L * 1024 * 1024 * 1024
    const val MAX_ENTRIES = 60000
    const val MANIFEST = "manifest.scb"
    const val METADATA = "workspace.json"
    val roots = listOf("sitecam_jobs", "sitecam_drawings", "sitecam_stamp_logos718")
    private val uuid = "[a-f0-9-]{36}"
    private val job = Regex("sitecam_jobs/$uuid/(job\\.json|raw\\.jpg|photo\\.jpg)")
    private val drawing = Regex("sitecam_drawings/$uuid")
    private val logo = Regex("sitecam_stamp_logos718/[a-f0-9]{64}\\.png")
    private val hex = Regex("[a-f0-9]{64}")
    data class Record(val path: String, val size: Long, val sha: String)
    data class Summary(val files: Int, val bytes: Long)
    fun limit(path: String): Long = when {
        path == METADATA -> 32L * 1024 * 1024
        path.matches(job) && path.endsWith("/job.json") -> 1024L * 1024
        path.matches(job) -> 100L * 1024 * 1024
        path.matches(drawing) -> 100L * 1024 * 1024
        path.matches(logo) -> 4L * 1024 * 1024
        else -> throw IllegalArgumentException("Unexpected backup path: $path")
    }
    private fun transfer(input: InputStream, output: OutputStream?, max: Long): Pair<Long,String> {
        val md=MessageDigest.getInstance("SHA-256"); val buf=ByteArray(128*1024); var nbytes=0L
        while(true){val n=input.read(buf);if(n<0)break;if(n==0)continue;nbytes+=n;require(nbytes<=max){"Backup entry exceeds limit"};md.update(buf,0,n);output?.write(buf,0,n)}
        return nbytes to md.digest().joinToString(""){ "%02x".format(it.toInt() and 255) }
    }
    fun digest(file: File): Pair<Long,String> = file.inputStream().use{transfer(it,null,MAX_TOTAL+32L*1024*1024)}
    fun create(target: File, sources: Map<String,File>): Summary {
        require(METADATA in sources && sources.size in 1..MAX_ENTRIES)
        require(!target.exists()){"Backup destination exists"}
        val records=ArrayList<Record>();var total=0L
        try {
            ZipOutputStream(target.outputStream().buffered()).use { zip ->
                zip.setLevel(1)
                for((path,file) in sources.toSortedMap()){
                    val cap=limit(path);val size=file.length();val modified=file.lastModified()
                    require(file.isFile&&size in 1..cap){"Missing or oversized source: $path"}
                    total+=size;require(total<=MAX_TOTAL){"Backup exceeds 8 GiB"}
                    zip.putNextEntry(ZipEntry(path));val (actual,sha)=file.inputStream().use{transfer(it,zip,size)};zip.closeEntry()
                    check(actual==size&&file.length()==size&&file.lastModified()==modified){"Source changed during backup: $path"}
                    records.add(Record(path,size,sha))
                }
                zip.putNextEntry(ZipEntry(MANIFEST));zip.write(buildString{append("SITECAM_BACKUP_1\n");for(r in records)append("${r.sha}\t${r.size}\t${r.path}\n")}.toByteArray(Charsets.UTF_8));zip.closeEntry()
            }
            val result=inspect(target);check(result.files==sources.size&&result.bytes==total);return result
        }catch(e:Exception){target.delete();throw e}
    }
    private fun readManifest(zip:ZipFile):Map<String,Record>{
        val entry=zip.getEntry(MANIFEST)?:error("Missing backup manifest")
        require(entry.size in 1..16L*1024*1024){"Invalid manifest size"}
        val records=linkedMapOf<String,Record>();var total=0L
        val data=java.io.ByteArrayOutputStream();val actual=zip.getInputStream(entry).use{transfer(it,data,entry.size)}
        check(actual.first==entry.size){"Manifest size mismatch"}
        data.toByteArray().inputStream().bufferedReader(Charsets.UTF_8).use{r->
            require(r.readLine()=="SITECAM_BACKUP_1"){"Unsupported backup format"}
            while(true){val line=r.readLine()?:break;val parts=line.split('\t');require(parts.size==3&&hex.matches(parts[0])){"Invalid manifest row"};val path=parts[2];val size=parts[1].toLongOrNull()?:error("Invalid size");require(size in 1..limit(path));total+=size;require(total<=MAX_TOTAL&&records.size<MAX_ENTRIES);require(records.put(path,Record(path,size,parts[0]))==null){"Duplicate manifest path"}}
        }
        require(METADATA in records);return records
    }
    /** Verify every byte; optional extraction is into a new empty internal directory only. */
    fun inspect(file:File, extract:File?=null):Summary {
        if(extract!=null)require(extract.isDirectory&&extract.list()?.isEmpty()==true){"Extraction directory must be empty"}
        ZipFile(file).use{zip->
            val records=readManifest(zip);val seen=HashSet<String>();var bytes=0L
            val entries=zip.entries();while(entries.hasMoreElements()){
                val e=entries.nextElement();require(!e.isDirectory&&seen.add(e.name)&&seen.size<=MAX_ENTRIES+1){"Duplicate or invalid ZIP entry"}
                if(e.name==MANIFEST)continue
                val rec=records[e.name]?:error("Unlisted ZIP entry: ${e.name}");require(e.size==rec.size){"ZIP size mismatch: ${e.name}"}
                val out=extract?.resolve(e.name)
                if(out!=null){check(out.canonicalPath.startsWith(extract.canonicalPath+File.separator));check(out.parentFile!!.mkdirs()||out.parentFile!!.isDirectory);check(!out.exists())}
                val pair=zip.getInputStream(e).use{input->if(out==null)transfer(input,null,rec.size) else out.outputStream().buffered().use{transfer(input,it,rec.size)}}
                check(pair.first==rec.size&&pair.second==rec.sha){"SHA-256 mismatch: ${e.name}"};bytes+=rec.size
            }
            check(seen.size==records.size+1&&seen.containsAll(records.keys)&&MANIFEST in seen){"Missing ZIP entries"};return Summary(records.size,bytes)
        }
    }
}

/** Move verified staged directories only into empty destinations. The token makes restarts idempotent. */
internal object BackupInstall {
    const val MARKER = ".sitecam_restore_token"
    fun empty(root: File): Boolean = BackupArchive.roots.all { name -> val f=root.resolve(name); !f.exists()||(f.isDirectory&&f.list()?.isEmpty()==true) }
    fun install(root:File, stage:File, token:String, afterMove:(String)->Unit={}) {
        require(token.matches(Regex("[a-f0-9-]{36}")))
        // Check every destination before moving any directory.
        for(name in BackupArchive.roots){
            val src=stage.resolve(name);val dst=root.resolve(name)
            if(src.isDirectory){
                check(src.resolve(MARKER).readText()==token){"Invalid restore token"}
                check(!dst.exists()||(dst.isDirectory&&dst.list()?.isEmpty()==true)){"Destination contains data: $name"}
            }else check(!src.exists()&&dst.isDirectory&&dst.resolve(MARKER).isFile&&dst.resolve(MARKER).readText()==token){"Incomplete or conflicting restore: $name"}
        }
        for(name in BackupArchive.roots){
            val src=stage.resolve(name);val dst=root.resolve(name)
            if(src.isDirectory){
                check(src.resolve(MARKER).readText()==token){"Invalid restore token"}
                if(dst.exists()){check(dst.isDirectory&&dst.list()?.isEmpty()==true){"Destination contains data: $name"};check(dst.delete())}
                check(src.renameTo(dst)){"Cannot install $name"};afterMove(name)
            } else {check(!src.exists()&&dst.isDirectory&&dst.resolve(MARKER).isFile&&dst.resolve(MARKER).readText()==token){"Incomplete or conflicting restore: $name"}}
        }
    }
}
