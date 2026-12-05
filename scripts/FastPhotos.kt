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
    }
    private fun entries() = root.listFiles()?.filter { it.isDirectory && File(it,"job.json").exists() }?.sortedBy { it.name } ?: emptyList()
    private fun map(dir: File): Map<String,Any?> { val j=read(dir); return j.keys().asSequence().associateWith { if(j.isNull(it)) null else j.get(it) }.toMutableMap().apply { put("id",dir.name); put("path",File(dir,"photo.jpg").takeIf{it.exists()}?.absolutePath); put("rawPath",File(dir,"raw.jpg").absolutePath) } }
    private fun stagePhoto(args: Map<*,*>): String {
        val source=File(args["path"] as String); require(source.isFile)
        check(entries().count{try{read(it).optString("state")=="pending"}catch(_:Exception){false}}<20){"Pending queue full (20)"}
        val dir=job(UUID.randomUUID().toString()); check(dir.mkdir())
        try {
            source.copyTo(File(dir,"raw.jpg")); val j=JSONObject()
            for(k in listOf("project","location","supervisor","time","count","projectId","drawingId","pinId","kind","stamp","mapPage","mapPdf","mapDxf","mapX","mapY","quality")) j.put(k,args[k] ?: JSONObject.NULL)
            val bounds=BitmapFactory.Options().apply{inJustDecodeBounds=true}; BitmapFactory.decodeFile(File(dir,"raw.jpg").absolutePath,bounds); j.put("rawWidth",bounds.outWidth); j.put("rawHeight",bounds.outHeight);
            j.put("createdMs",System.currentTimeMillis()); j.put("state","pending"); write(dir,j)
            worker.execute { process(dir) }; return dir.name
        } catch(e:Exception) { dir.deleteRecursively(); throw e }
    }
    private fun oriented(path: String, target: Int): Bitmap {
        val opts=BitmapFactory.Options().apply { inJustDecodeBounds=true }; BitmapFactory.decodeFile(path,opts)
        var sample=1; while(maxOf(opts.outWidth,opts.outHeight)/(sample*2) >= target) sample*=2
        val b=BitmapFactory.decodeFile(path,BitmapFactory.Options().apply { inSampleSize=sample }) ?: error("Invalid image")
        val o=try { ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION,1) } catch(_:Exception){1}
        val m=Matrix(); when(o){2->m.setScale(-1f,1f);3->m.setRotate(180f);4->m.setScale(1f,-1f);5->{m.setRotate(90f);m.postScale(-1f,1f)};6->m.setRotate(90f);7->{m.setRotate(-90f);m.postScale(-1f,1f)};8->m.setRotate(-90f)}
        val rotated=if(m.isIdentity) b else Bitmap.createBitmap(b,0,0,b.width,b.height,m,true).also{if(it!==b)b.recycle()}
        // Preserve the full JPEG field of view. Resize proportionally; never crop.
        val w=rotated.width; val h=rotated.height
        val scale=minOf(1f,target.toFloat()/maxOf(w,h))
        val resized=if(scale<1) Bitmap.createScaledBitmap(rotated,(w*scale).toInt().coerceAtLeast(1),(h*scale).toInt().coerceAtLeast(1),true).also{if(it!==rotated)rotated.recycle()} else rotated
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
                val headerW=w*.58f;val headerH=w*.09f;val logoW=headerH
                val font=w/28f;val lineH=font*1.34f;val top=(h-headerH-lineH*3-p*2).coerceAtLeast(p)
                val bold=Paint(Paint.ANTI_ALIAS_FLAG).apply{color=Color.WHITE;typeface=Typeface.create("sans-serif",Typeface.BOLD);textSize=font}
                fun textLine(text:String,x:Float,y:Float,maxW:Float,paint:Paint){val safe=android.text.TextUtils.ellipsize(text,TextPaint(paint),maxW.coerceAtLeast(1f),android.text.TextUtils.TruncateAt.END).toString();canvas.drawText(safe,x,y,paint)}
                val header=Paint(Paint.ANTI_ALIAS_FLAG).apply{shader=LinearGradient(0f,top,headerW,top,0xff204b89.toInt(),0x00204b89,Shader.TileMode.CLAMP)}
                canvas.drawRect(0f,top,headerW,top+headerH,header)
                canvas.drawRect(0f,top,logoW,top+headerH,Paint().apply{color=Color.WHITE})
                val logo=context.assets.open("flutter_assets/assets/dong_hui_logo.png").use{BitmapFactory.decodeStream(it)}
                if(logo!=null){try{val scale=minOf(logoW/logo.width,headerH/logo.height);val lw=logo.width*scale;val lh=logo.height*scale;canvas.drawBitmap(logo,null,RectF((logoW-lw)/2,top+(headerH-lh)/2,(logoW+lw)/2,top+(headerH+lh)/2),Paint(Paint.FILTER_BITMAP_FLAG))}finally{logo.recycle()}}
                bold.textSize=font*1.15f;val baseline=top+headerH/2-(bold.ascent()+bold.descent())/2
                textLine(value("project").ifBlank{"CÔNG TRÌNH"},logoW+p,baseline,headerW-logoW-2*p,bold)
                bold.textSize=font;val outline=Paint(bold).apply{color=Color.BLACK;style=Paint.Style.STROKE;strokeWidth=font*.12f;strokeJoin=Paint.Join.ROUND}
                val lines=listOf("Khu vực thi công: ${value("location")}","Người giám sát: ${value("supervisor")}","Thời gian chụp: ${value("time")}")
                for((i,line) in lines.withIndex()){val y=top+headerH+p+font+i*lineH;textLine(line,p,y,w-2*p,outline);textLine(line,p,y,w-2*p,bold)}
                val badge="${j.optInt("count")}";bold.textSize=w*.085f;val bw=maxOf(w*.13f,bold.measureText(badge)+p*2);val bh=w*.115f;val bx=w-bw-p;val by=p
                canvas.drawRoundRect(RectF(bx,by,bx+bw,by+bh),w*.018f,w*.018f,Paint(Paint.ANTI_ALIAS_FLAG).apply{color=0xffe0000a.toInt()})
                canvas.drawText(badge,bx+(bw-bold.measureText(badge))/2,by+bh/2-(bold.ascent()+bold.descent())/2,bold)
                if(j.optString("drawingId", "").isNotBlank() && j.optString("pinId", "").isNotBlank() && j.has("mapPage") && !j.isNull("mapPage")) {
                    val key=listOf(j.getString("drawingId"),j.getInt("mapPage"),j.getDouble("mapX"),j.getDouble("mapY")).joinToString("|");if(key!=lastMapKey||lastMap==null){val next=drawingFiles.pinBitmap(j.getString("drawingId"),j.optBoolean("mapPdf"),j.optBoolean("mapDxf"),j.getInt("mapPage"),j.getDouble("mapX"),j.getDouble("mapY"));lastMap?.recycle();lastMap=next;lastMapKey=key};val map=lastMap!!
                    run{val maxW=b.width*.35f;val maxH=b.height*.28f;val scale=minOf(maxW/map.width,maxH/map.height);val mw=map.width*scale;val mh=map.height*scale;val mt=(top-mh-p).coerceAtLeast(p);canvas.drawRect(RectF(p-2,mt-2,p+mw+2,mt+mh+2),Paint().apply{color=Color.WHITE});canvas.drawBitmap(map,null,RectF(p,mt,p+mw,mt+mh),Paint(Paint.FILTER_BITMAP_FLAG))}
                }

            }
            val tmp=File(dir,"photo.tmp"); tmp.outputStream().use{check(b.compress(Bitmap.CompressFormat.JPEG,when(quality){"fast"->84;"detail"->95;else->90},it))};check(tmp.renameTo(output));return output
        }finally{b.recycle()}
    }
    private fun process(dir: File) {
        val j=try{read(dir)}catch(_:Exception){return}; if(j.optString("state")!="pending")return
        try {
            val output=render(dir,j)
            if(Build.VERSION.SDK_INT>=29){
                val resolver=context.contentResolver
                val old=j.optString("galleryUri",""); var uri=if(old.isNotBlank())android.net.Uri.parse(old) else null
                if(uri!=null){ // Reuse a persisted MediaStore row after interrupted write.
                    val exists=try{resolver.query(uri,arrayOf(MediaStore.Images.Media._ID),null,null,null)?.use{it.moveToFirst()}==true}catch(_:Exception){false};if(!exists)uri=null
                }
                if(uri==null){uri=resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI,ContentValues().apply{put(MediaStore.Images.Media.DISPLAY_NAME,"Sitecam_${dir.name}.jpg");put(MediaStore.Images.Media.MIME_TYPE,"image/jpeg");put(MediaStore.Images.Media.RELATIVE_PATH,"Pictures/Sitecam");put(MediaStore.Images.Media.IS_PENDING,1)})?:error("MediaStore insert failed");j.put("galleryUri",uri.toString());write(dir,j)}
                val target=uri?:error("Missing gallery URI")
                resolver.openOutputStream(target,"wt")?.use{out->output.inputStream().use{it.copyTo(out)}}?:error("MediaStore stream failed")
                resolver.update(target,ContentValues().apply{put(MediaStore.Images.Media.IS_PENDING,0)},null,null)
                j.put("state","saved")
            }else j.put("state","local") // file remains available, can share manually
            j.remove("error");write(dir,j)
        }catch(e:Exception){j.put("state","error");j.put("error",e.message?:e.javaClass.simpleName);try{write(dir,j)}catch(_:Exception){}}
    }
    fun resume(){worker.execute{entries().forEach{process(it)}}}
    fun handle(call: io.flutter.plugin.common.MethodCall,result:MethodChannel.Result){
        val action=call.method; val executor=if(action=="retry")worker else stage
        executor.execute {
            try{
                val value:Any?=when(action){
                    "enqueue"->stagePhoto(call.arguments as Map<*,*>)
                    "jobs"->entries().mapNotNull{try{map(it)}catch(_:Exception){null}}.sortedByDescending{(it["createdMs"] as? Number)?.toLong() ?: 0L}
                    "retry"->{val d=job(call.argument<String>("id")!!);val j=read(d);if(j.optString("state")=="error"){j.put("state","pending");write(d,j);process(d)};null}
                    "importPhoto"->{val args=call.arguments as Map<*,*>;val id=args["id"] as String;val bytes=args["bytes"] as ByteArray;require(bytes.size in 1..(30*1024*1024));val d=job(id);val f=File(d,"photo.jpg");if(d.exists()){require(f.exists()&&f.readBytes().contentEquals(bytes)){"Photo ID conflict"};val old=read(d);require(old.optString("projectId")==args["projectId"]&&old.optString("drawingId")==args["drawingId"]){"Photo belongs to another project"}}else{require(d.mkdir());try{val opt=BitmapFactory.Options().apply{inJustDecodeBounds=true};BitmapFactory.decodeByteArray(bytes,0,bytes.size,opt);require(opt.outWidth>0&&opt.outHeight>0);f.writeBytes(bytes);val j=JSONObject();for(k in listOf("project","location","time","count","projectId","drawingId","pinId","kind","stamp","createdMs"))j.put(k,args[k]?:JSONObject.NULL);j.put("state","local");write(d,j)}catch(e:Exception){d.deleteRecursively();throw e}};null}
                    "read"->{val d=job(call.argument<String>("id")!!);val f=File(d,"photo.jpg").takeIf{it.isFile}?:File(d,"raw.jpg");f.readBytes()}
                    "thumbnail"->{val d=job(call.argument<String>("id")!!);val f=File(d,"photo.jpg");if(!f.isFile)null else {val b=oriented(f.absolutePath,240);try{java.io.ByteArrayOutputStream().use{out->check(b.compress(Bitmap.CompressFormat.JPEG,80,out));out.toByteArray()}}finally{b.recycle()}}}
                    "identity"->{val pi=if(Build.VERSION.SDK_INT>=28)context.packageManager.getPackageInfo(context.packageName,android.content.pm.PackageManager.GET_SIGNING_CERTIFICATES)else context.packageManager.getPackageInfo(context.packageName,android.content.pm.PackageManager.GET_SIGNATURES);val signatures=if(Build.VERSION.SDK_INT>=28)pi.signingInfo?.apkContentsSigners else pi.signatures;mapOf("package" to context.packageName,"sha1" to (signatures?.map{MessageDigest.getInstance("SHA-1").digest(it.toByteArray()).joinToString(":"){b->"%02X".format(b.toInt() and 255)}}?:emptyList<String>()),"sha256" to (signatures?.map{MessageDigest.getInstance("SHA-256").digest(it.toByteArray()).joinToString(":"){b->"%02X".format(b.toInt() and 255)}}?:emptyList<String>()))}
                    else->throw IllegalArgumentException("Unknown method")
                };main.post{result.success(value)}
            }catch(e:Exception){main.post{result.error("FAST_PHOTOS",e.message,null)}}
        }
    }
}
