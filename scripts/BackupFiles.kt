package com.growhome.sitecam_flutter

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

/** Android SAF backup/restore. No credentials, Drive tokens, or device-specific gallery URIs restored. */
internal class BackupFiles private constructor(private val context:Context) {
    companion object {
        @Volatile private var instance:BackupFiles?=null
        fun get(context:Context):BackupFiles=synchronized(this){instance?:BackupFiles(context.applicationContext).also{instance=it}}
    }
    private val root=context.filesDir
    private val pending=root.resolve("sitecam_restore_pending81")
    private val prefs=context.getSharedPreferences("FlutterSharedPreferences",Context.MODE_PRIVATE)
    private val pool=Executors.newSingleThreadExecutor()
    private val main=Handler(Looper.getMainLooper())
    private var started=false
    private val settings=listOf("project","location","manualArea832","supervisor76","stamp","stampMask715","stampScale715","stampLang715","stampLayout718","stampPresets718","photoQuality77","adaptiveShutter711","shutterSound831","count","uiLanguage717","report78Primary","report78Secondary","report78Sort","report78Quality","report78Company","report78Author","report78Stats")
    private val stringKeys=settings.toSet()-setOf("manualArea832","stamp","stampMask715","stampScale715","adaptiveShutter711","shutterSound831","count","report78Stats")
    private fun rawWorkspace()=prefs.getString("flutter.workspace74",null)?:"[]"
    private fun workspaceSha()=java.security.MessageDigest.getInstance("SHA-256").digest(rawWorkspace().toByteArray(Charsets.UTF_8)).joinToString(""){"%02x".format(it.toInt() and 255)}
    private fun metadata():JSONObject {
        val p=JSONObject();for(k in settings){val v=prefs.all["flutter.$k"];if(v is String||v is Boolean||v is Int||v is Long)p.put(k,v)}
        return JSONObject().put("format","sitecam_backup_1").put("workspace",JSONArray(rawWorkspace())).put("settings",p)
    }
    private fun validate(meta:JSONObject, fileExists:(String)->Boolean) {
        require(meta.getString("format")=="sitecam_backup_1")
        val projects=meta.getJSONArray("workspace");require(projects.length()<=10000)
        val pids=HashSet<String>();val dids=HashSet<String>()
        for(i in 0 until projects.length()){
            val p=projects.getJSONObject(i);val id=p.getString("id");require(id.isNotBlank()&&pids.add(id)&&p.getString("name").isNotBlank()){"Invalid project metadata"}
            val drawings=p.getJSONArray("drawings");for(j in 0 until drawings.length()){
                val d=drawings.getJSONObject(j);val did=d.getString("id");val path="sitecam_drawings/$did";BackupArchive.limit(path);require(dids.add(did)&&fileExists(path)){"Missing or duplicate drawing: $did"}
                val pins=d.getJSONArray("pins");val ids=HashSet<String>();val pages=d.getInt("pages");require(pages in 1..10000);d.getString("name");d.getBoolean("pdf")
                for(k in 0 until pins.length()){val pin=pins.getJSONObject(k);require(pin.getString("id").isNotBlank()&&ids.add(pin.getString("id")));require(pin.getInt("page") in 0 until pages);for(axis in listOf("x","y")){val v=pin.getDouble(axis);require(v.isFinite()&&v in 0.0..1.0)}}
            }
        }
        val s=meta.getJSONObject("settings");for(k in settings){if(!s.has(k))continue;val v=s.get(k);if(k in stringKeys)require(v is String&&v.length<=1024*1024) else if(k in listOf("stampMask715","stampScale715","count"))require(v is Number&&v.toLong() in 0..Int.MAX_VALUE.toLong()) else require(v is Boolean)}
    }
    private fun checkEmpty(){check(JSONArray(rawWorkspace()).length()==0&&BackupInstall.empty(root)&&!pending.exists()){"Restore requires an empty workspace, photo, drawing and logo store. Existing data was not changed."}}
    private fun jobJson(file:File):JSONObject {
        require(file.isFile&&file.length() in 1..1024L*1024){"Missing or invalid photo journal: ${file.parentFile?.name}"}
        return JSONObject(file.readText()).also{j->require(j.optString("state") in listOf("saved","local")&&!j.has("stageSource")){"Photo queue must be completed before backup: ${file.parentFile?.name}"}}
    }
    private fun files(metaFile:File):Map<String,File>{
        val all=linkedMapOf(BackupArchive.METADATA to metaFile)
        fun add(path:String,f:File){BackupArchive.limit(path);require(f.isFile&&f.length()>0){"Missing file: $path"};all[path]=f}
        val jobs=root.resolve("sitecam_jobs")
        for(d in jobs.listFiles()?:emptyArray()){
            if(d.name==BackupInstall.MARKER)continue
            require(d.isDirectory){"Unexpected photo storage entry: ${d.name}"}
            val base="sitecam_jobs/${d.name}";val journal=d.resolve("job.json");jobJson(journal)
            require(!d.resolve("job.json.bak").exists()&&!d.resolve("job.json.new").exists()){"Unfinished photo journal: ${d.name}"}
            add("$base/job.json",journal);add("$base/photo.jpg",d.resolve("photo.jpg"));if(d.resolve("raw.jpg").exists())add("$base/raw.jpg",d.resolve("raw.jpg"))
            require(d.listFiles()?.all{it.name in listOf("job.json","photo.jpg","raw.jpg")}==true){"Unexpected or partial capture files: ${d.name}"}
        }
        for(name in BackupArchive.roots.drop(1))for(f in root.resolve(name).listFiles()?:emptyArray()){if(f.name!=BackupInstall.MARKER)add("$name/${f.name}",f)}
        return all
    }
    private fun size(f:File):Long=if(f.isFile)f.length() else if(f.isDirectory)f.listFiles()?.sumOf{size(it)}?:0L else 0L
    private fun stats():Map<String,Any> = mapOf("photos" to size(root.resolve("sitecam_jobs")),"drawings" to size(root.resolve("sitecam_drawings")),"logos" to size(root.resolve("sitecam_stamp_logos718")),"thumbs" to size(context.cacheDir.resolve("sitecam_thumbs79")),"free" to root.usableSpace,"pending" to pending.exists())
    private fun summary(s:BackupArchive.Summary)=mapOf("files" to s.files,"bytes" to s.bytes)
    private fun export(uri:Uri):Map<String,Any> {
        check(!pending.exists());val tmp=File.createTempFile("sitecam_backup_meta_",".json",context.cacheDir);val zip=File(context.cacheDir,"sitecam_backup_${UUID.randomUUID()}.zip")
        try{
            val meta=metadata();tmp.writeText(meta.toString());val entries=files(tmp);validate(meta){entries.containsKey(it)}
            val bytes=entries.values.sumOf{it.length()};require(bytes<=BackupArchive.MAX_TOTAL&&context.cacheDir.usableSpace>bytes+64L*1024*1024){"Insufficient temporary storage or backup exceeds 8 GiB"}
            val s=BackupArchive.create(zip,entries)
            val expected=BackupArchive.digest(zip)
            context.contentResolver.openOutputStream(uri,"wt")?.use{out->zip.inputStream().use{it.copyTo(out,128*1024)}}?:error("Cannot write destination")
            // Verify the actual saved document, not merely the temporary ZIP.
            val actual=context.contentResolver.openInputStream(uri)?.use{input->val md=java.security.MessageDigest.getInstance("SHA-256");val b=ByteArray(128*1024);var nbytes=0L;while(true){val n=input.read(b);if(n<0)break;nbytes+=n;check(nbytes<=expected.first);md.update(b,0,n)};nbytes to md.digest().joinToString(""){"%02x".format(it.toInt() and 255)}}?:error("Saved document could not be read back; verify it before use")
            check(actual==expected){"Destination checksum mismatch"};return summary(s)+mapOf("archiveBytes" to expected.first)
        }finally{tmp.delete();zip.delete()}
    }
    private fun receive(uri:Uri,restore:Boolean):Map<String,Any>{
        if(restore)checkEmpty()
        val zip=File.createTempFile("sitecam_backup_import_",".zip",context.cacheDir)
        val stage=root.resolve("sitecam_restore_prepare_${UUID.randomUUID()}")
        try{
            context.contentResolver.openInputStream(uri)?.use{input->zip.outputStream().use{out->val b=ByteArray(128*1024);var bytes=0L;while(true){val n=input.read(b);if(n<0)break;bytes+=n;require(bytes<=BackupArchive.MAX_TOTAL+32L*1024*1024){"Backup too large"};out.write(b,0,n)}}}?:error("Cannot read backup")
            val s=BackupArchive.inspect(zip)
            if(!restore)return summary(s) // cryptographic verification only
            check(root.usableSpace>s.bytes+64L*1024*1024){"Insufficient restore storage"}
            check(stage.mkdir());BackupArchive.inspect(zip,stage)
            val meta=JSONObject(stage.resolve(BackupArchive.METADATA).readText());validate(meta){stage.resolve(it).isFile}
            for(d in stage.resolve("sitecam_jobs").listFiles()?:emptyArray()){
                require(d.isDirectory&&d.resolve("photo.jpg").isFile)
                val f=d.resolve("job.json");val j=jobJson(f)
                // Restored photos exist internally, not in this device's MediaStore.
                j.put("state","local");for(k in listOf("galleryUri","stageSource","stageOwned","error","path","rawPath"))j.remove(k);f.writeText(j.toString())
            }
            checkEmpty();val token=UUID.randomUUID().toString();stage.resolve("restore.id").writeText(token)
            for(name in BackupArchive.roots){val dir=stage.resolve(name);check(dir.mkdirs()||dir.isDirectory);dir.resolve(BackupInstall.MARKER).writeText(token)}
            check(stage.renameTo(pending)){"Cannot stage restore"};return summary(s)
        }finally{zip.delete();if(stage.exists())stage.deleteRecursively()}
    }
    private fun startup(){
        // An Activity/Dart restart in the same process is not enough: FastPhotos holds an index.
        if(started){check(!pending.exists()){"Close Sitecam completely (Force stop), then reopen to finish restore."};return}
        if(pending.exists()){
            val meta=JSONObject(pending.resolve(BackupArchive.METADATA).readText());val token=pending.resolve("restore.id").readText()
            validate(meta){pending.resolve(it).isFile||root.resolve(it).isFile}
            // If preferences were committed before a crash, allow only identical metadata.
            val current=JSONArray(rawWorkspace());check(current.length()==0||current.toString()==meta.getJSONArray("workspace").toString()){"Existing workspace conflicts with pending restore"}
            BackupInstall.install(root,pending,token)
            val editor=prefs.edit().putString("flutter.workspace74",meta.getJSONArray("workspace").toString())
            val s=meta.getJSONObject("settings")
            for(k in settings){if(!s.has(k))continue;val v=s.get(k);when{ k in stringKeys->editor.putString("flutter.$k",v as String);v is Boolean->editor.putBoolean("flutter.$k",v);v is Number->editor.putLong("flutter.$k",v.toLong())}}
            // SharedPreferences plugin stores Dart ints as longs. Never restore auth or sync ancestry.
            editor.putBoolean("flutter.drive75auto",false).putBoolean("flutter.drive75connected",false)
            for(k in listOf("projectId","drawingId","pinId","photoKind"))editor.remove("flutter.$k")
            for(k in prefs.all.keys)if(k.startsWith("flutter.scf75base_"))editor.remove(k)
            check(editor.commit()){"Cannot commit restored workspace"}
            val done=root.resolve("sitecam_restore_done_${UUID.randomUUID()}");check(pending.renameTo(done)){"Cannot finalize restore journal"}
            for(name in BackupArchive.roots)root.resolve(name).resolve(BackupInstall.MARKER).delete()
            done.deleteRecursively()
        }
        started=true
    }
    fun run(action:String,uri:Uri?,result:MethodChannel.Result,expectedWorkspaceSha:String?=null,ready:()->Boolean={true},onStartup:()->Unit={}){
        pool.execute{try{
            if(action=="export"||action=="restore"){
                check(ready()){"Wait for photo recovery and processing to finish; retry failed photos first."}
                check(expectedWorkspaceSha!=null&&expectedWorkspaceSha==workspaceSha()){"Flutter workspace and native preference storage do not match. Backup cancelled."}
            }
            val value:Any?=when(action){
                "startup"->{startup();onStartup();mapOf("workspaceSha" to workspaceSha())}
                "stats"->stats()
                "clearThumbs"->{check(!pending.exists());val dir=context.cacheDir.resolve("sitecam_thumbs79");var removed=0L;for(f in dir.listFiles()?:emptyArray())if(f.isFile&&f.name.endsWith(".jpg")){val n=f.length();if(f.delete())removed+=n};mapOf("removed" to removed)}
                "export"->export(uri?:error("Missing destination"))
                "verify"->receive(uri?:error("Missing backup"),false)
                "restore"->receive(uri?:error("Missing backup"),true)
                else->error("Unknown backup action")
            };main.post{result.success(value)}
        }catch(e:Exception){main.post{result.error("BACKUP",e.message?:e.javaClass.simpleName,null)}}}
    }
}
