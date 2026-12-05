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
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodCall
import android.os.Handler
import android.os.Looper

class WorkspaceFiles(private val context: Context) {
    private val pool=Executors.newSingleThreadExecutor()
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
    private fun render(call:MethodCall):ByteArray{val b=bitmap(call.argument<String>("id")!!,call.argument<Boolean>("pdf")?:false,call.argument<Int>("page")?:0,call.argument<Boolean>("dxf")?:false);try{return ByteArrayOutputStream().use{b.compress(Bitmap.CompressFormat.JPEG,92,it);it.toByteArray()}}finally{b.recycle()}}
    private fun importBytes(call:MethodCall):Map<String,Any>{val bytes=call.argument<ByteArray>("bytes")!!;require(bytes.size in 1..(100*1024*1024));val id=call.argument<String>("id")?:UUID.randomUUID().toString();val f=get(id);val name=call.argument<String>("name")!!;val type=call.argument<String>("mime")?:"";if(f.exists()){require(f.length()==bytes.size.toLong()&&f.readBytes().contentEquals(bytes)){"Drawing ID conflict"};return inspect(f,name,type)};try{val temp=File(root,"$id.tmp");temp.writeBytes(bytes);require(temp.renameTo(f));return inspect(f,name,type)}catch(e:Exception){f.delete();throw e}}
    fun handle(call:MethodCall,result:MethodChannel.Result){pool.execute{try{val value=when(call.method){"render"->render(call);"readDrawing"->{val f=get(call.argument<String>("id")!!);require(f.length()<=100L*1024*1024);f.readBytes()};"importBytes"->importBytes(call);"report","reportImages"->SitecamReports(context,this).export(call.argument<String>("project")?:"",call.argument<List<Map<String,Any?>>>("items")?:emptyList(),call.method=="reportImages",call.argument<Map<String,Any?>>("options")?:emptyMap());else->throw IllegalArgumentException("Unknown workspace action")};main.post{result.success(value)}}catch(e:Exception){main.post{result.error("WORKSPACE",e.message,null)}}}}
}
