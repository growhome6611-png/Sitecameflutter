package com.growhome.sitecam_flutter

import android.content.Context
import android.content.ContentValues
import android.graphics.*
import android.graphics.pdf.PdfRenderer
import android.graphics.pdf.PdfDocument
import android.os.ParcelFileDescriptor
import android.os.Build
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.net.Uri
import java.io.File
import java.io.ByteArrayOutputStream
import java.util.UUID
import java.util.concurrent.Executors
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodCall
import android.os.Handler
import android.os.Looper
import android.text.StaticLayout
import android.text.TextPaint
import android.text.Layout

class WorkspaceFiles(private val context: Context) {
    private val pool=Executors.newSingleThreadExecutor()
    private val main=Handler(Looper.getMainLooper())
    private val root=File(context.filesDir,"sitecam_drawings").apply{mkdirs()}
    private fun get(id:String):File { require(id.matches(Regex("[a-f0-9-]{36}")));return File(root,id) }
    private fun importDrawing(uri:Uri):Map<String,Any>{
        val resolver=context.contentResolver
        val name=resolver.query(uri,arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)?.use{if(it.moveToFirst())it.getString(0) else null}?:"Drawing"
        val type=resolver.getType(uri)?:""
        val pdf=type=="application/pdf"||name.endsWith(".pdf",true)
        require(pdf||type.startsWith("image/")||name.endsWith(".jpg",true)||name.endsWith(".png",true)||name.endsWith(".jpeg",true)){"Only PDF or images"}
        val id=UUID.randomUUID().toString(); val file=get(id)
        try{
            resolver.openInputStream(uri)?.use{input->file.outputStream().use{out->val buf=ByteArray(65536);var total=0L;while(true){val n=input.read(buf);if(n<0)break;total+=n;require(total<=100L*1024*1024){"File >100 MB"};out.write(buf,0,n)}}}?:error("Cannot open file")
            val pages=if(pdf)ParcelFileDescriptor.open(file,ParcelFileDescriptor.MODE_READ_ONLY).let{fd->try{PdfRenderer(fd).use{it.pageCount}}catch(e:Exception){try{fd.close()}catch(_:Exception){};throw e}}else{val o=BitmapFactory.Options().apply{inJustDecodeBounds=true};BitmapFactory.decodeFile(file.absolutePath,o);require(o.outWidth>0&&o.outHeight>0);1}
            require(pages>0);return mapOf("id" to id,"name" to name,"pdf" to pdf,"pages" to pages)
        }catch(e:Exception){file.delete();throw e}
    }
    fun importUri(uri:Uri,result:MethodChannel.Result){pool.execute{try{val data=importDrawing(uri);main.post{result.success(data)}}catch(e:Exception){main.post{result.error("IMPORT",e.message,null)}}}}
    private fun bitmap(id:String,pdf:Boolean,page:Int):Bitmap{
        val file=get(id)
        if(pdf){val fd=ParcelFileDescriptor.open(file,ParcelFileDescriptor.MODE_READ_ONLY);try{PdfRenderer(fd).use{r->r.openPage(page).use{p->val scale=minOf(2400f/p.width,2400f/p.height);val b=Bitmap.createBitmap((p.width*scale).toInt().coerceAtLeast(1),(p.height*scale).toInt().coerceAtLeast(1),Bitmap.Config.ARGB_8888);b.eraseColor(Color.WHITE);p.render(b,null,null,PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY);return b}}}catch(e:Exception){try{fd.close()}catch(_:Exception){};throw e}}
        val o=BitmapFactory.Options().apply{inJustDecodeBounds=true};BitmapFactory.decodeFile(file.absolutePath,o);var sample=1;while(maxOf(o.outWidth,o.outHeight)/sample>3000)sample*=2
        return BitmapFactory.decodeFile(file.absolutePath,BitmapFactory.Options().apply{inSampleSize=sample})?:error("Cannot decode drawing")
    }
    private fun render(call:MethodCall):ByteArray{val b=bitmap(call.argument<String>("id")!!,call.argument<Boolean>("pdf")?:false,call.argument<Int>("page")?:0);try{return ByteArrayOutputStream().use{b.compress(Bitmap.CompressFormat.JPEG,92,it);it.toByteArray()}}finally{b.recycle()}}
    private fun report(call:MethodCall):String {
        require(Build.VERSION.SDK_INT>=29){"PDF export requires Android 10+"}
        val items=call.argument<List<Map<String,Any?>>>("items")?:emptyList();require(items.isNotEmpty()){"No photos/notes"};require(items.size<=100){"Maximum 100 entries per report"}
        val doc=PdfDocument();val tmp=File(context.cacheDir,"report_${UUID.randomUUID()}.pdf")
        try{for((i,item) in items.withIndex()){
            val p=doc.startPage(PdfDocument.PageInfo.Builder(595,842,i+1).create());val c=p.canvas;c.drawColor(Color.WHITE)
            val text=listOf("SITECAM - Báo cáo hiện trường",call.argument<String>("project")?:"",item["drawing"]?.toString()?:"",item["note"]?.toString()?:"",item["team"]?.toString()?:"",item["time"]?.toString()?:"",item["kind"]?.toString()?:"").joinToString("\n")
            val paint=TextPaint(Paint.ANTI_ALIAS_FLAG).apply{color=Color.BLACK;textSize=15f};val layout=StaticLayout.Builder.obtain(text,0,text.length,paint,535).setAlignment(Layout.Alignment.ALIGN_NORMAL).setMaxLines(12).setEllipsize(android.text.TextUtils.TruncateAt.END).build();c.save();c.translate(30f,30f);layout.draw(c);c.restore()
            val id=item["job"]?.toString();if(id!=null&&id.matches(Regex("[a-f0-9-]{36}"))){val f=File(context.filesDir,"sitecam_jobs/$id/photo.jpg");val b=BitmapFactory.decodeFile(f.absolutePath,BitmapFactory.Options().apply{inSampleSize=2});if(b!=null){try{val top=50f+layout.height;val scale=minOf(535f/b.width,(790f-top)/b.height);c.drawBitmap(b,null,RectF(30f,top,30f+b.width*scale,top+b.height*scale),Paint(Paint.FILTER_BITMAP_FLAG))}finally{b.recycle()}}}
            c.drawText("${i+1} / ${items.size}",30f,817f,paint);doc.finishPage(p)
        };tmp.outputStream().use{doc.writeTo(it)}
        val name="Sitecam_${System.currentTimeMillis()}.pdf";val r=context.contentResolver;val uri=r.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI,ContentValues().apply{put(MediaStore.Downloads.DISPLAY_NAME,name);put(MediaStore.Downloads.MIME_TYPE,"application/pdf");put(MediaStore.Downloads.RELATIVE_PATH,"Download/Sitecam");put(MediaStore.Downloads.IS_PENDING,1)})?:error("Cannot create report")
        try{r.openOutputStream(uri)?.use{out->tmp.inputStream().use{it.copyTo(out)}}?:error("Cannot write report");r.update(uri,ContentValues().apply{put(MediaStore.Downloads.IS_PENDING,0)},null,null)}catch(e:Exception){r.delete(uri,null,null);throw e};return "Download/Sitecam/$name"
        }finally{doc.close();tmp.delete()}
    }
    fun handle(call:MethodCall,result:MethodChannel.Result){pool.execute{try{val value=when(call.method){"render"->render(call);"report"->report(call);else->throw IllegalArgumentException("Unknown workspace action")};main.post{result.success(value)}}catch(e:Exception){main.post{result.error("WORKSPACE",e.message,null)}}}}
}
