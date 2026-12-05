package com.growhome.sitecam_flutter

import android.content.Context
import android.content.ContentValues
import android.graphics.*
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.os.Build
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.net.Uri
import java.io.File
import java.io.ByteArrayOutputStream
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodCall
import android.os.Handler
import android.os.Looper

class WorkspaceFiles(private val context: Context) {
    private val pool=Executors.newSingleThreadExecutor()
    private val renderPool=Executors.newSingleThreadExecutor()
    private val readPool=Executors.newSingleThreadExecutor()
    private val fingerprints=AssetFingerprint(512)
    private val detailPending=AtomicBoolean(false)
    // Compressed pages only; never retain full-resolution bitmaps.
    private val frames=LinkedHashMap<String,Map<String,Any>>(8,0.75f,true)
    private var frameBytes=0L
    private val main=Handler(Looper.getMainLooper())
    private val root=File(context.filesDir,"sitecam_drawings").apply{mkdirs()}
    private fun get(id:String):File { require(id.matches(Regex("[a-f0-9-]{36}")));return File(root,id) }
    private fun inspect(file:File,name:String,type:String):Map<String,Any>{
        val pdf=type=="application/pdf"||name.endsWith(".pdf",true)
        val dxf=name.endsWith(".dxf",true)||type=="image/vnd.dxf"||type=="application/dxf"
        require(pdf||dxf||type.startsWith("image/")||name.endsWith(".jpg",true)||name.endsWith(".png",true)||name.endsWith(".jpeg",true)){"Chỉ PDF, ảnh hoặc DXF ASCII"}
        val pages=if(pdf)ParcelFileDescriptor.open(file,ParcelFileDescriptor.MODE_READ_ONLY).let{fd->try{PdfRenderer(fd).use{it.pageCount}}catch(e:Exception){try{fd.close()}catch(_:Exception){};throw e}}else if(dxf){DxfDrawing.render(file,800).recycle();1}else{val o=BitmapFactory.Options().apply{inJustDecodeBounds=true};BitmapFactory.decodeFile(file.absolutePath,o);require(o.outWidth>0&&o.outHeight>0);1}
        require(pages>0);return mapOf("id" to file.name,"name" to name,"pdf" to pdf,"dxf" to dxf,"pages" to pages)
    }
    private fun importDrawing(uri:Uri):Map<String,Any>{
        val resolver=context.contentResolver
        val name=resolver.query(uri,arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)?.use{if(it.moveToFirst())it.getString(0) else null}?:"Drawing"
        val type=resolver.getType(uri)?:"";val file=get(UUID.randomUUID().toString())
        try{resolver.openInputStream(uri)?.use{input->file.outputStream().use{out->val buf=ByteArray(65536);var total=0L;while(true){val n=input.read(buf);if(n<0)break;total+=n;require(total<=100L*1024*1024){"File >100 MB"};out.write(buf,0,n)}}}?:error("Cannot open file");return inspect(file,name,type)}catch(e:Exception){file.delete();throw e}
    }
    fun importUri(uri:Uri,result:MethodChannel.Result){pool.execute{try{val data=importDrawing(uri);main.post{result.success(data)}}catch(e:Exception){main.post{result.error("IMPORT",e.message,null)}}}}
    fun bitmap(id:String,pdf:Boolean,page:Int,dxf:Boolean=false,maxEdge:Int=2400):Bitmap{
        val file=get(id);if(dxf)return DxfDrawing.render(file,maxEdge)
        if(pdf){val fd=ParcelFileDescriptor.open(file,ParcelFileDescriptor.MODE_READ_ONLY);try{PdfRenderer(fd).use{r->r.openPage(page).use{p->val scale=minOf(maxEdge.toFloat()/p.width,maxEdge.toFloat()/p.height);val b=Bitmap.createBitmap((p.width*scale).toInt().coerceAtLeast(1),(p.height*scale).toInt().coerceAtLeast(1),Bitmap.Config.ARGB_8888);b.eraseColor(Color.WHITE);p.render(b,null,null,PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY);return b}}}catch(e:Exception){try{fd.close()}catch(_:Exception){};throw e}}
        val o=BitmapFactory.Options().apply{inJustDecodeBounds=true};BitmapFactory.decodeFile(file.absolutePath,o);var sample=1;while(maxOf(o.outWidth,o.outHeight)/sample>maxEdge*2)sample*=2
        val b=BitmapFactory.decodeFile(file.absolutePath,BitmapFactory.Options().apply{inSampleSize=sample})?:error("Cannot decode drawing");val scale=minOf(1f,maxEdge.toFloat()/maxOf(b.width,b.height));return if(scale<1)Bitmap.createScaledBitmap(b,(b.width*scale).toInt().coerceAtLeast(1),(b.height*scale).toInt().coerceAtLeast(1),true).also{if(it!==b)b.recycle()}else b
    }
    fun pinBitmap(id:String,pdf:Boolean,dxf:Boolean,page:Int,x:Double,y:Double,maxEdge:Int=700):Bitmap{
        val b=bitmap(id,pdf,page,dxf,maxEdge);val target=b.copy(Bitmap.Config.ARGB_8888,true)?:error("Cannot allocate drawing");if(target!==b)b.recycle();val c=Canvas(target);val r=(maxOf(target.width,target.height)*.025f).coerceAtLeast(5f);val xx=(x.coerceIn(0.0,1.0)*target.width).toFloat();val yy=(y.coerceIn(0.0,1.0)*target.height).toFloat();c.drawCircle(xx,yy,r+2,Paint(Paint.ANTI_ALIAS_FLAG).apply{color=Color.WHITE});c.drawCircle(xx,yy,r,Paint(Paint.ANTI_ALIAS_FLAG).apply{color=Color.RED});return target
    }
    private fun renderFrame(call:MethodCall):Map<String,Any>{
        val id=call.argument<String>("id")!!;val file=get(id)
        val pdf=call.argument<Boolean>("pdf")?:false;val dxf=call.argument<Boolean>("dxf")?:false;val page=call.argument<Int>("page")?:0
        val key="$id|$pdf|$dxf|$page|${file.length()}|${file.lastModified()}"
        frames[key]?.let{return it}
        val b=bitmap(id,pdf,page,dxf)
        val frame=try{val bytes=ByteArrayOutputStream().use{check(b.compress(Bitmap.CompressFormat.JPEG,92,it));it.toByteArray()};mapOf("bytes" to bytes,"width" to b.width,"height" to b.height)}finally{b.recycle()}
        val size=(frame["bytes"] as ByteArray).size.toLong()
        if(size<=12L*1024*1024){frames[key]=frame;frameBytes+=size
            while(frames.size>6||frameBytes>12L*1024*1024){val first=frames.entries.iterator();val entry=first.next();frameBytes-=(entry.value["bytes"] as ByteArray).size;first.remove()}}
        return frame
    }
    // Render a bounded viewport directly from PDF points, not from the overview JPEG.
    private fun renderDetail(call:MethodCall):Map<String,Any>{
        val file=get(call.argument<String>("id")!!)
        val page=call.argument<Int>("page")?:0
        fun coordinate(name:String)=call.argument<Number>(name)?.toDouble()?:error("Missing $name")
        val fd=ParcelFileDescriptor.open(file,ParcelFileDescriptor.MODE_READ_ONLY)
        val renderer=try{PdfRenderer(fd)}catch(e:Exception){fd.close();throw e}
        renderer.use{r->r.openPage(page).use{p->
            val g=PdfDetailGeometry.calculate(p.width,p.height,coordinate("left"),coordinate("top"),coordinate("right"),coordinate("bottom"),call.argument<Int>("edge")?:1800)
            val bitmap=Bitmap.createBitmap(g.width,g.height,Bitmap.Config.ARGB_8888)
            try{
                bitmap.eraseColor(Color.WHITE)
                val matrix=Matrix().apply{setValues(floatArrayOf(g.sx,0f,g.tx,0f,g.sy,g.ty,0f,0f,1f))}
                p.render(bitmap,null,matrix,PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                val bytes=ByteArrayOutputStream().use{check(bitmap.compress(Bitmap.CompressFormat.JPEG,96,it));it.toByteArray()}
                return mapOf("bytes" to bytes,"width" to g.width,"height" to g.height)
            }finally{bitmap.recycle()}
        }}
    }
    private fun importBytes(call:MethodCall):Map<String,Any>{val bytes=call.argument<ByteArray>("bytes")!!;require(bytes.size in 1..(100*1024*1024));val id=call.argument<String>("id")?:UUID.randomUUID().toString();val f=get(id);val name=call.argument<String>("name")!!;val type=call.argument<String>("mime")?:"";if(f.exists()){require(f.length()==bytes.size.toLong()&&f.readBytes().contentEquals(bytes)){"Drawing ID conflict"};return inspect(f,name,type)};try{val temp=File(root,"$id.tmp");temp.writeBytes(bytes);require(temp.renameTo(f));return inspect(f,name,type)}catch(e:Exception){f.delete();throw e}}
    fun handle(call:MethodCall,result:MethodChannel.Result){
        val detail=call.method=="renderDetail"
        if(detail&&!detailPending.compareAndSet(false,true)){result.error("DETAIL_BUSY","PDF detail busy",null);return}
        val executor=when(call.method){"render","renderFrame","prefetchFrame","renderDetail"->renderPool;"readDrawing","drawingFingerprint","inspectDrawing"->readPool;else->pool};executor.execute{try{val value=when(call.method){"render"->renderFrame(call)["bytes"];"renderFrame"->renderFrame(call);"renderDetail"->renderDetail(call);"prefetchFrame"->{renderFrame(call);null};"readDrawing"->{val f=get(call.argument<String>("id")!!);require(f.length()<=100L*1024*1024);f.readBytes()};"drawingFingerprint"->fingerprints.get(get(call.argument<String>("id")!!),100L*1024*1024);"inspectDrawing"->inspect(get(call.argument<String>("id")!!),call.argument<String>("name")!!,call.argument<String>("mime")?:"");"importBytes"->importBytes(call);"qualityDashboard"->QualityDashboard.calculate(call.argument<Map<String,Any?>>("project")?:emptyMap(),call.argument<List<Map<String,Any?>>>("jobs")?:emptyList(),call.argument<String>("today")?:"",call.argument<String>("period")?:"all",call.argument<String>("drawingId")?:"",call.argument<String>("team"));"report","reportImages"->SitecamReports(context,this).export(call.argument<String>("project")?:"",call.argument<List<Map<String,Any?>>>("items")?:emptyList(),call.method=="reportImages",call.argument<Map<String,Any?>>("options")?:emptyMap());else->throw IllegalArgumentException("Unknown workspace action")};main.post{result.success(value)}}catch(e:Exception){main.post{result.error("WORKSPACE",e.message,null)}}catch(e:OutOfMemoryError){if(!detail)throw e;main.post{result.error("DETAIL_MEMORY","Not enough memory for PDF detail",null)}}finally{if(detail)detailPending.set(false)}}}
}
