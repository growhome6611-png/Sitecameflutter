package com.growhome.sitecam_flutter

import android.content.Context
import android.content.ContentValues
import android.graphics.*
import android.media.ExifInterface
import android.os.Build
import android.provider.MediaStore
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.util.AtomicFile
import org.json.JSONObject
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.UUID
import io.flutter.plugin.common.MethodChannel
import android.os.Handler
import android.os.Looper
import java.security.MessageDigest

/** Persistent capture journal. Stage and process use separate serial executors. */
@Suppress("DEPRECATION")
class FastPhotos private constructor(private val context: Context) {
    companion object { @Volatile private var instance: FastPhotos?=null
        fun get(context:Context):FastPhotos= synchronized(this){instance ?: FastPhotos(context.applicationContext).also{instance=it}}
    }
    private val root = File(context.filesDir, "sitecam_jobs").apply { mkdirs() }
    private val stage = Executors.newSingleThreadExecutor()
    private val worker = Executors.newSingleThreadExecutor()
    // File browsing and Drive IO must never sit in front of a capture journal write.
    private val readers = Executors.newFixedThreadPool(2)
    private val metadata = Executors.newSingleThreadExecutor()
    private val imports = Executors.newSingleThreadExecutor()
    private val fingerprintPool = Executors.newSingleThreadExecutor()
    private val fingerprints = AssetFingerprint()
    private val index by lazy(LazyThreadSafetyMode.NONE) {
        PhotoIndex().also { idx -> entries().forEach { d -> try { idx.put(row(d, read(d))) } catch (_: Exception) {} } }
    }
    private val logo by lazy { context.assets.open("flutter_assets/assets/dong_hui_logo.png").use { BitmapFactory.decodeStream(it) } }
    private val logos = File(context.filesDir,"sitecam_stamp_logos718").apply{mkdirs()}
    private var cachedLogoId=""
    private var cachedLogo:Bitmap?=null
    private fun logoFile(id:String):File { require(StampLayout.validLogo(id));return File(logos,"$id.png") }
    fun importLogo(uri:android.net.Uri,result:MethodChannel.Result){
        imports.execute {
            try {
                // Bounded input and decode. Do not use photo picker recovery for logos.
                val input=File.createTempFile("stamp_logo_",".img",context.cacheDir)
                try {
                    context.contentResolver.openInputStream(uri)?.use { src -> input.outputStream().use { dst ->
                        val buf=ByteArray(65536);var total=0L
                        while(true){val n=src.read(buf);if(n<0)break;total+=n;require(total<=20L*1024*1024){"Logo too large (20 MiB)"};dst.write(buf,0,n)}
                    }}?:error("Cannot read logo")
                    val bounds=BitmapFactory.Options().apply{inJustDecodeBounds=true};BitmapFactory.decodeFile(input.path,bounds)
                    require(bounds.outWidth in 1..20000&&bounds.outHeight in 1..20000){"Invalid logo dimensions"}
                    var sample=1;while(maxOf(bounds.outWidth,bounds.outHeight)/sample>1024)sample*=2
                    val decoded=BitmapFactory.decodeFile(input.path,BitmapFactory.Options().apply{inSampleSize=sample})?:error("Invalid logo")
                    try{
                        val ratio=minOf(1f,512f/maxOf(decoded.width,decoded.height))
                        val scaled=if(ratio<1f)Bitmap.createScaledBitmap(decoded,(decoded.width*ratio).toInt().coerceAtLeast(1),(decoded.height*ratio).toInt().coerceAtLeast(1),true)else decoded
                        try{
                            val bytes=java.io.ByteArrayOutputStream().use{out->check(scaled.compress(Bitmap.CompressFormat.PNG,100,out));out.toByteArray()}
                            val id=MessageDigest.getInstance("SHA-256").digest(bytes).joinToString(""){"%02x".format(it.toInt() and 255)}
                            val file=logoFile(id)
                            if(!file.exists()){
                                require((logos.listFiles()?.count{it.extension=="png"}?:0)<60){"Logo storage limit (60)"}
                                val af=AtomicFile(file);val out=af.startWrite();try{out.write(bytes);af.finishWrite(out)}catch(e:Exception){af.failWrite(out);throw e}
                            }
                            main.post{result.success(mapOf("id" to id,"bytes" to bytes))}
                        }finally{if(scaled!==decoded)scaled.recycle()}
                    }finally{decoded.recycle()}
                }finally{input.delete()}
            }catch(e:Exception){main.post{result.error("LOGO",e.message,null)}}
        }
    }
    // Only called by the serial rendering worker. Old logo files remain available for pending jobs.
    private fun renderLogo(id:String):Bitmap? {
        if(id.isBlank())return logo
        if(cachedLogoId!=id||cachedLogo==null){val next=BitmapFactory.decodeFile(logoFile(id).path)?:error("Saved stamp logo missing");cachedLogo?.recycle();cachedLogo=next;cachedLogoId=id}
        return cachedLogo
    }
    private val thumbs = File(context.cacheDir,"sitecam_thumbs79").apply { mkdirs() }
    private var thumbWrites = 0
    private val thumbLock=Any()
    private val main = Handler(Looper.getMainLooper())
    private val drawingFiles by lazy { WorkspaceFiles(context) }
    private var lastMapKey=""
    private var lastMap:Bitmap?=null
    private fun job(id: String): File { require(id.matches(Regex("[a-f0-9-]{36}"))); return File(root,id) }
    @Synchronized private fun read(dir: File) = JSONObject(String(AtomicFile(File(dir,"job.json")).readFully(), Charsets.UTF_8))
    @Synchronized private fun write(dir: File, data: JSONObject) {
        val atomic = AtomicFile(File(dir,"job.json")); val out=atomic.startWrite()
        try { out.write(data.toString().toByteArray(Charsets.UTF_8)); atomic.finishWrite(out) }
        catch(e: Exception) { atomic.failWrite(out); throw e }
        index.put(row(dir,data))
    }
    @Synchronized private fun indexed() = index
    private fun hasJournal(d:File)=File(d,"job.json").isFile || File(d,"job.json.bak").isFile
    private fun entries() = root.listFiles()?.filter { it.isDirectory && hasJournal(it) }?.sortedBy { it.name } ?: emptyList()
    private val recoveryStarted=AtomicBoolean(false)
    @Volatile private var recoveryDone=false
    @Volatile private var recoveredCount=0
    @Volatile private var orphanCount=0
    @Volatile private var corruptCount=0
    private fun summary()=indexed().summary()+mapOf("recoveryDone" to recoveryDone,"recoveredCount" to recoveredCount,"orphanCount" to orphanCount,"corruptCount" to corruptCount)
    private fun row(dir: File,j:JSONObject): Map<String,Any?> { return j.keys().asSequence().associateWith { if(j.isNull(it)) null else j.get(it) }.toMutableMap().apply { remove("stageSource"); remove("stageOwned"); put("id",dir.name); put("path",File(dir,"photo.jpg").takeIf{it.exists()}?.absolutePath); put("rawPath",File(dir,"raw.jpg").absolutePath) } }
    // Stage executor owns the transition staging -> pending, including startup recovery.
    private fun finishStage(dir:File,j:JSONObject):String {
        val source=File(j.optString("stageSource"));val owned=j.optBoolean("stageOwned",false)
        val started=android.os.SystemClock.elapsedRealtime()
        val mode=RawStaging.recover(source,File(dir,"raw.jpg"),j.optLong("stageLength"),owned&&Build.VERSION.SDK_INT>=26)
        j.put("stageMode",mode);j.put("stageMs",android.os.SystemClock.elapsedRealtime()-started)
        j.put("state","pending");j.remove("error");j.remove("stageSource");j.remove("stageOwned")
        write(dir,j)
        // Delete only after the durable journal references a complete raw file.
        if(owned){try{if(source.canonicalFile.path.startsWith(context.cacheDir.canonicalFile.path+File.separator))source.delete()}catch(_:Exception){}}
        worker.execute { process(dir) }
        return dir.name
    }
    private fun stagePhoto(args: Map<*,*>): String {
        val id=(args["requestId"] as? String) ?: UUID.randomUUID().toString()
        val dir=job(id)
        if(dir.isDirectory && hasJournal(dir)){
            val existing=read(dir)
            require(existing.optString("requestId")==id){"Capture ID conflict"}
            if(existing.has("stageSource")){if(existing.optString("state")=="error")check(indexed().pendingCount()<20){"Pending queue full (20)"};return try{finishStage(dir,existing)}catch(e:Exception){recordStageError(dir,e);throw e}}
            require(File(dir,"raw.jpg").isFile){"Original capture missing"}
            return id
        }
        val source=File(args["path"] as String); require(source.isFile&&source.length()>0){"Empty capture"}
        check(indexed().pendingCount()<20){"Pending queue full (20)"}
        check(dir.mkdir()){ "Capture directory exists; original retained" }
        val owned=try{args["ownedCapture"]==true && source.canonicalFile.path.startsWith(context.cacheDir.canonicalFile.path+File.separator)}catch(_:Exception){false}
        val j=JSONObject()
        for(k in listOf("project","location","supervisor","time","count","stampNumber","captureSequence","projectId","drawingId","pinId","kind","stamp","mapPage","mapPdf","mapDxf","mapX","mapY","quality","stampMask","stampScale","stampLang","stampLayout718")) j.put(k,args[k] ?: JSONObject.NULL)
        j.put("requestId",id);j.put("createdMs",System.currentTimeMillis());j.put("state","staging")
        j.put("captureMs",args["captureMs"] ?: JSONObject.NULL);j.put("capturePolicy",args["capturePolicy"] ?: JSONObject.NULL)
        j.put("stageSource",source.absolutePath);j.put("stageOwned",owned);j.put("stageLength",source.length())
        // Intent before raw transfer; a crash leaves enough metadata to resume.
        try{write(dir,j)}catch(e:Exception){if(!hasJournal(dir))dir.deleteRecursively();throw e}
        return try{finishStage(dir,j)}catch(e:Exception){recordStageError(dir,e);throw e}
    }
    private fun recordStageError(dir:File,e:Exception){
        try{val j=read(dir);if(j.has("stageSource")){j.put("state","error");j.put("error",e.message?:"Capture staging failed");write(dir,j)}}catch(_:Exception){}
    }
    private fun recoverAtStartup(){
        // Do not delete unknown directories: older releases may have left recoverable images.
        for(dir in root.listFiles()?.filter{it.isDirectory}?:emptyList()){
            if(!hasJournal(dir)){orphanCount++;continue}
            val j=try{read(dir)}catch(_:Exception){corruptCount++;continue}
            if(j.optString("state")=="staging" && j.has("stageSource")){
                try{finishStage(dir,j);recoveredCount++}catch(e:Exception){recordStageError(dir,e)}
            }else if(j.optString("state")=="pending")worker.execute{process(dir)}
        }
        recoveryDone=true
    }
    private fun oriented(path: String, target: Int): Bitmap {
        val opts=BitmapFactory.Options().apply { inJustDecodeBounds=true }; BitmapFactory.decodeFile(path,opts)
        var sample=1; while(maxOf(opts.outWidth,opts.outHeight)/(sample*2) >= target) sample*=2
        val b=BitmapFactory.decodeFile(path,BitmapFactory.Options().apply { inSampleSize=sample;inMutable=true;inPreferredConfig=Bitmap.Config.ARGB_8888 }) ?: error("Invalid image")
        val o=try { ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION,1) } catch(_:Exception){1}
        val m=Matrix(); when(o){2->m.setScale(-1f,1f);3->m.setRotate(180f);4->m.setScale(1f,-1f);5->{m.setRotate(90f);m.postScale(-1f,1f)};6->m.setRotate(90f);7->{m.setRotate(-90f);m.postScale(-1f,1f)};8->m.setRotate(-90f)}
        val rotated=if(m.isIdentity) b else Bitmap.createBitmap(b,0,0,b.width,b.height,m,true).also{if(it!==b)b.recycle()}
        // Preserve the full JPEG field of view. Resize proportionally; never crop.
        val w=rotated.width; val h=rotated.height
        val scale=minOf(1f,target.toFloat()/maxOf(w,h))
        val resized=if(scale<1) Bitmap.createScaledBitmap(rotated,(w*scale).toInt().coerceAtLeast(1),(h*scale).toInt().coerceAtLeast(1),true).also{if(it!==rotated)rotated.recycle()} else rotated
        if(resized.isMutable && resized.config==Bitmap.Config.ARGB_8888)return resized
        return (resized.copy(Bitmap.Config.ARGB_8888,true)?:error("Cannot allocate bitmap")).also{if(it!==resized)resized.recycle()}
    }
    private fun render(dir: File,j: JSONObject): File {
        val output=File(dir,"photo.jpg"); if(output.isFile && output.length()>0) return output
        val quality=j.optString("quality","legacy")
        val target=when(quality){"fast"->1280;"detail"->3840;"legacy"->2560;else->1920}
        val b=oriented(File(dir,"raw.jpg").absolutePath,target)
        j.put("outWidth",b.width);j.put("outHeight",b.height)
        try {
            if(j.optBoolean("stamp",true)) {
                val canvas=Canvas(b); val w=b.width.toFloat(); val h=b.height.toFloat(); val p=w*.018f
                fun value(k:String)=if(j.isNull(k)) "" else j.optString(k,"")
                val mask=StampStyle.mask(if(j.isNull("stampMask")) StampStyle.ALL else j.optInt("stampMask"))
                val scale=StampStyle.scale(if(j.isNull("stampScale")) 100 else j.optInt("stampScale"))
                val labels=StampStyle.labels(j.optString("stampLang","vi"))
                fun has(bit:Int)=StampStyle.has(mask,bit)
                val layout=try{JSONObject(value("stampLayout718"))}catch(_:Exception){JSONObject()}
                fun setting(k:String,d:Float,lo:Float=0f,hi:Float=1f)=StampLayout.number(layout.optDouble(k,d.toDouble()),d,lo,hi)
                val mainX=setting("x",0f);val mainY=setting("y",1f)
                val widthScale=setting("widthScale",1f,.75f,1.35f)
                val dx=w*(1f-.58f*widthScale)*mainX
                val logoScale=setting("logoScale",1f,.6f,1.5f);val textScale=setting("textScale",1f,.75f,1.3f)
                val bg=StampLayout.color(layout.optInt("color",0),setting("opacity",1f));val bodyOpacity=setting("bodyOpacity",0f)
                val logoOn=has(StampStyle.LOGO);val projectOn=has(StampStyle.PROJECT)
                val headerW=if(projectOn) w*.58f*widthScale else w*.09f*scale*logoScale
                val headerH=if(logoOn||projectOn) w*.09f*scale*logoScale else 0f;val logoW=if(logoOn)headerH else 0f
                val font=w/28f*scale*textScale;val lineH=font*1.34f
                val extra=when(j.optString("stampLang","vi")){"zh"->listOf("施工内容","施工责任人","备注");"en"->listOf("Work description","Person in charge","Remarks");"ja"->listOf("施工内容","施工責任者","備考");"ko"->listOf("시공 내용","시공 책임자","비고");else->listOf("Nội dung thi công","Người phụ trách thi công","Ghi chú")}
                fun extraLine(key:String,flag:String,i:Int):String?=if(layout.optBoolean(flag,false)) "${extra[i]}: ${layout.optString(key,"").replace(Regex("[\\r\\n]+")," ").take(160)}" else null
                val lines=mutableListOf<String>()
                if(has(StampStyle.LOCATION))lines.add("${labels[1]}: ${value("location")}")
                extraLine("content","showContent",0)?.let{lines.add(it)};extraLine("responsible","showResponsible",1)?.let{lines.add(it)}
                if(has(StampStyle.SUPERVISOR))lines.add("${labels[2]}: ${value("supervisor")}")
                extraLine("remark","showRemark",2)?.let{lines.add(it)}
                if(has(StampStyle.TIME))lines.add("${labels[3]}: ${value("time")}")
                val top=StampLayout.anchor(p,(h-headerH-lineH*lines.size-p*2).coerceAtLeast(p),mainY)
                val bold=Paint(Paint.ANTI_ALIAS_FLAG).apply{color=Color.WHITE;typeface=Typeface.create("sans-serif",Typeface.BOLD);textSize=font}
                fun textLine(text:String,x:Float,y:Float,maxW:Float,paint:Paint){val safe=android.text.TextUtils.ellipsize(text,TextPaint(paint),maxW.coerceAtLeast(1f),android.text.TextUtils.TruncateAt.END).toString();canvas.drawText(safe,x,y,paint)}
                canvas.save();canvas.translate(dx,0f)
                if(headerH>0f){
                    val header=Paint(Paint.ANTI_ALIAS_FLAG).apply{shader=LinearGradient(0f,top,headerW,top,bg,if(bodyOpacity>0f)bg else bg and 0x00ffffff,Shader.TileMode.CLAMP)}
                    canvas.drawRect(0f,top,headerW,top+headerH,header)
                    if(logoOn){canvas.drawRect(0f,top,logoW,top+headerH,Paint().apply{color=Color.WHITE});val logo=renderLogo(layout.optString("logoId",""))
                    if(logo!=null){val fit=minOf(logoW/logo.width,headerH/logo.height);val lw=logo.width*fit;val lh=logo.height*fit;canvas.drawBitmap(logo,null,RectF((logoW-lw)/2,top+(headerH-lh)/2,(logoW+lw)/2,top+(headerH+lh)/2),Paint(Paint.FILTER_BITMAP_FLAG))}}
                    if(projectOn){bold.textSize=font*1.15f;val baseline=top+headerH/2-(bold.ascent()+bold.descent())/2;textLine(value("project").ifBlank{labels[0]},logoW+p,baseline,headerW-logoW-2*p,bold)}
                }
                bold.textSize=font
                val panelW=w*.58f*widthScale
                if(bodyOpacity>0f&&lines.isNotEmpty())canvas.drawRect(0f,top+headerH,panelW,top+headerH+p+lineH*lines.size,Paint().apply{color=Color.argb((bodyOpacity*255).toInt(),255,255,255)})
                bold.color=if(bodyOpacity>=.5f)Color.BLACK else Color.WHITE
                val outline=Paint(bold).apply{color=Color.BLACK;style=Paint.Style.STROKE;strokeWidth=font*.12f;strokeJoin=Paint.Join.ROUND}
                for((i,line) in lines.withIndex()){val y=top+headerH+p+font+i*lineH;val maxW=(if(bodyOpacity>0f)panelW else w-dx)-2*p;if(bodyOpacity<.5f)textLine(line,p,y,maxW,outline);textLine(line,p,y,maxW,bold)}
                canvas.restore();bold.color=Color.WHITE
                if(has(StampStyle.COUNT)){val badge=j.optString("stampNumber", "").takeIf{it.isNotBlank()&&it!="null"}?:"${j.optInt("count")}";bold.textSize=w*.085f*scale;val bw=maxOf(w*.13f*scale,bold.measureText(badge)+p*2);val bh=w*.115f*scale;val bx=StampLayout.anchor(p,w-bw-p,setting("badgeX",1f));val by=StampLayout.anchor(p,h-bh-p,setting("badgeY",0f))
                canvas.drawRoundRect(RectF(bx,by,bx+bw,by+bh),w*.018f,w*.018f,Paint(Paint.ANTI_ALIAS_FLAG).apply{color=0xffe0000a.toInt()});val ink=android.graphics.Rect();bold.getTextBounds(badge,0,badge.length,ink);canvas.drawText(badge,bx+bw/2-(ink.left+ink.right)/2f,by+bh/2-(ink.top+ink.bottom)/2f,bold)}
                if(has(StampStyle.MAP) && j.optString("drawingId", "").isNotBlank() && j.optString("pinId", "").isNotBlank() && j.has("mapPage") && !j.isNull("mapPage")) {
                    val key=listOf(j.getString("drawingId"),j.getInt("mapPage"),j.getDouble("mapX"),j.getDouble("mapY")).joinToString("|");if(key!=lastMapKey||lastMap==null){val next=drawingFiles.pinBitmap(j.getString("drawingId"),j.optBoolean("mapPdf"),j.optBoolean("mapDxf"),j.getInt("mapPage"),j.getDouble("mapX"),j.getDouble("mapY"));lastMap?.recycle();lastMap=next;lastMapKey=key};val map=lastMap!!
                    run{val mapScale=setting("mapScale",1f,.5f,1.4f);val maxW=b.width*.35f*mapScale;val maxH=b.height*.28f*mapScale;val scale=minOf(maxW/map.width,maxH/map.height);val mw=map.width*scale;val mh=map.height*scale;val manual=layout.optBoolean("mapManual",false);val mx=if(manual)StampLayout.anchor(p,w-mw-p,setting("mapX",0f))else p;val mt=if(manual)StampLayout.anchor(p,h-mh-p,setting("mapY",0f))else (top-mh-p).coerceAtLeast(p);canvas.drawRect(RectF(mx-2,mt-2,mx+mw+2,mt+mh+2),Paint().apply{color=Color.WHITE});canvas.drawBitmap(map,null,RectF(mx,mt,mx+mw,mt+mh),Paint(Paint.FILTER_BITMAP_FLAG))}
                }

            }
            val tmp=File(dir,"photo.tmp"); tmp.outputStream().use{check(b.compress(Bitmap.CompressFormat.JPEG,when(quality){"fast"->84;"detail"->95;else->90},it));it.fd.sync()};check(tmp.renameTo(output));return output
        }finally{b.recycle()}
    }
    private fun process(dir: File) {
        val j=try{read(dir)}catch(_:Exception){return}; if(j.optString("state")!="pending")return
        val started=android.os.SystemClock.elapsedRealtime()
        try {
            j.put("queueWaitMs",(System.currentTimeMillis()-j.optLong("createdMs",System.currentTimeMillis())).coerceAtLeast(0L))
            val bounds=BitmapFactory.Options().apply{inJustDecodeBounds=true};BitmapFactory.decodeFile(File(dir,"raw.jpg").absolutePath,bounds)
            j.put("rawWidth",bounds.outWidth);j.put("rawHeight",bounds.outHeight)
            val output=render(dir,j)
            j.put("renderMs",android.os.SystemClock.elapsedRealtime()-started)
            if(Build.VERSION.SDK_INT>=29){
                val resolver=context.contentResolver
                val old=j.optString("galleryUri",""); var uri=if(old.isNotBlank())android.net.Uri.parse(old) else null
                if(uri!=null){ // Reuse a persisted MediaStore row after interrupted write.
                    val exists=resolver.query(uri,arrayOf(MediaStore.Images.Media._ID),null,null,null)?.use{it.moveToFirst()}?:error("Cannot verify existing gallery row");if(!exists)uri=null
                }
                if(uri==null){uri=resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI,ContentValues().apply{put(MediaStore.Images.Media.DISPLAY_NAME,"Sitecam_${dir.name}.jpg");put(MediaStore.Images.Media.MIME_TYPE,"image/jpeg");put(MediaStore.Images.Media.RELATIVE_PATH,"Pictures/Sitecam");put(MediaStore.Images.Media.IS_PENDING,1)})?:error("MediaStore insert failed");j.put("galleryUri",uri.toString());write(dir,j)}
                val target=uri?:error("Missing gallery URI")
                resolver.openOutputStream(target,"wt")?.use{out->output.inputStream().use{it.copyTo(out)}}?:error("MediaStore stream failed")
                check(resolver.update(target,ContentValues().apply{put(MediaStore.Images.Media.IS_PENDING,0)},null,null)>0){"MediaStore publish failed"}
                j.put("state","saved")
            }else j.put("state","local") // file remains available, can share manually
            j.put("processMs",android.os.SystemClock.elapsedRealtime()-started);j.remove("error");write(dir,j)
        }catch(e:Exception){j.put("state","error");j.put("error",e.message?:e.javaClass.simpleName);try{write(dir,j)}catch(_:Exception){}}
    }
    fun backupReady():Boolean { if(!recoveryDone||orphanCount>0||corruptCount>0)return false;val s=indexed().summary();return s["pending"]==0&&s["errors"]==0 }
    fun resume(){if(recoveryStarted.compareAndSet(false,true))stage.execute{try{recoverAtStartup()}finally{recoveryDone=true}}}
    private fun thumbnail(id:String):ByteArray? {
        val f=File(job(id),"photo.jpg");if(!f.isFile)return null
        val cached=File(thumbs,"$id-${f.length()}-${f.lastModified()}.jpg")
        if(cached.isFile){try{return cached.readBytes()}catch(_:Exception){}}
        val b=oriented(f.absolutePath,240)
        val bytes=try{java.io.ByteArrayOutputStream().use{out->check(b.compress(Bitmap.CompressFormat.JPEG,80,out));out.toByteArray()}}finally{b.recycle()}
        try{
            val tmp=File.createTempFile("thumb-",".tmp",thumbs)
            try{tmp.writeBytes(bytes);tmp.renameTo(cached)}finally{tmp.delete()}
            trimThumbs()
        }catch(_:Exception){} // cache failure must not hide the photo
        return bytes
    }
    private fun trimThumbs(){ synchronized(thumbLock){
        if(++thumbWrites%32!=0)return@synchronized
        val files=thumbs.listFiles()?.filter{it.extension=="jpg"}?.sortedByDescending{it.lastModified()}?:return@synchronized
        var used=0L
        for(f in files){used+=f.length();if(used>16L*1024*1024)f.delete()}
    }}
    fun handle(call: io.flutter.plugin.common.MethodCall,result:MethodChannel.Result){
        val action=call.method; val executor=when(action){"retry"->stage;"enqueue"->stage;"importPhoto"->imports;"fingerprints"->fingerprintPool;"summary","jobs","metrics","metricsCompare"->metadata;else->readers}
        executor.execute {
            try{
                val value:Any?=when(action){
                    "enqueue"->stagePhoto(call.arguments as Map<*,*>)
                    "summary"->summary()
                    "metrics"->indexed().metrics(call.argument<String>("quality"))
                    "metricsCompare"->mapOf("normal" to indexed().metrics("fast","normal"),"adaptive" to indexed().metrics("fast","adaptive"))
                    "jobs"->indexed().list(call.argument<String>("projectId"),call.argument<String>("drawingId"),call.argument<String>("pinId"))
                    "retry"->{val d=job(call.argument<String>("id")!!);val j=read(d);if(j.optString("state")=="error"){check(indexed().pendingCount()<20){"Pending queue full (20)"};if(j.has("stageSource")){try{finishStage(d,j)}catch(e:Exception){recordStageError(d,e);throw e}}else{j.put("state","pending");write(d,j);worker.execute{process(d)}}};null}
                    "importPhoto"->{val args=call.arguments as Map<*,*>;val id=args["id"] as String;val bytes=args["bytes"] as ByteArray;require(bytes.size in 1..(30*1024*1024));val d=job(id);val f=File(d,"photo.jpg");if(d.exists()){require(f.exists()&&f.readBytes().contentEquals(bytes)){"Photo ID conflict"};val old=read(d);require(old.optString("projectId")==args["projectId"]&&old.optString("drawingId")==args["drawingId"]){"Photo belongs to another project"}}else{require(d.mkdir());try{val opt=BitmapFactory.Options().apply{inJustDecodeBounds=true};BitmapFactory.decodeByteArray(bytes,0,bytes.size,opt);require(opt.outWidth>0&&opt.outHeight>0);f.writeBytes(bytes);val j=JSONObject();for(k in listOf("project","location","time","count","projectId","drawingId","pinId","kind","stamp","createdMs"))j.put(k,args[k]?:JSONObject.NULL);j.put("state","local");if(j.optString("pinId", "").isNotBlank()&&!j.isNull("pinId"))j.put("captureSequence",0);write(d,j)}catch(e:Exception){d.deleteRecursively();throw e}};null}
                    "fingerprints"->{
                        val ids=call.argument<List<String>>("ids")?:emptyList();require(ids.size<=1500)
                        val out=linkedMapOf<String,Any?>()
                        for(id in ids){val d=job(id);out[id]=fingerprints.get(File(d,"photo.jpg"),30L*1024*1024)}
                        out
                    }
                    "read"->{val d=job(call.argument<String>("id")!!);val f=File(d,"photo.jpg").takeIf{it.isFile}?:File(d,"raw.jpg");f.readBytes()}
                    "readStampLogo"->logoFile(call.argument<String>("id")!!).readBytes()
                    "thumbnail"->thumbnail(call.argument<String>("id")!!)
                    "identity"->{val pi=if(Build.VERSION.SDK_INT>=28)context.packageManager.getPackageInfo(context.packageName,android.content.pm.PackageManager.GET_SIGNING_CERTIFICATES)else context.packageManager.getPackageInfo(context.packageName,android.content.pm.PackageManager.GET_SIGNATURES);val signatures=if(Build.VERSION.SDK_INT>=28)pi.signingInfo?.apkContentsSigners else pi.signatures;mapOf("package" to context.packageName,"sha1" to (signatures?.map{MessageDigest.getInstance("SHA-1").digest(it.toByteArray()).joinToString(":"){b->"%02X".format(b.toInt() and 255)}}?:emptyList<String>()),"sha256" to (signatures?.map{MessageDigest.getInstance("SHA-256").digest(it.toByteArray()).joinToString(":"){b->"%02X".format(b.toInt() and 255)}}?:emptyList<String>()))}
                    else->throw IllegalArgumentException("Unknown method")
                };main.post{result.success(value)}
            }catch(e:Exception){main.post{result.error("FAST_PHOTOS",e.message,null)}}
        }
    }
}
