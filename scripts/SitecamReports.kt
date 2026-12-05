package com.growhome.sitecam_flutter

import android.app.Activity
import android.content.Context
import android.content.ContentValues
import android.graphics.*
import android.graphics.pdf.PdfDocument
import android.os.*
import android.print.*
import android.provider.MediaStore
import android.text.*
import java.io.File
import java.io.OutputStream
import java.util.UUID

class SitecamReports(private val context:Context,private val workspace:WorkspaceFiles){
    private val width=595;private val height=842
    private fun text(c:Canvas,t:String,x:Float,y:Float,w:Int,size:Float=12f,max:Int=4,bold:Boolean=false):Float{
        val p=TextPaint(Paint.ANTI_ALIAS_FLAG).apply{color=Color.BLACK;textSize=size;if(bold)typeface=Typeface.DEFAULT_BOLD}
        val l=StaticLayout.Builder.obtain(t,0,t.length,p,w).setMaxLines(max).setEllipsize(TextUtils.TruncateAt.END).build();c.save();c.translate(x,y);l.draw(c);c.restore();return l.height.toFloat()
    }
    private fun fit(c:Canvas,b:Bitmap,r:RectF){val s=minOf(r.width()/b.width,r.height()/b.height);val w=b.width*s;val h=b.height*s;c.drawBitmap(b,null,RectF(r.centerX()-w/2,r.centerY()-h/2,r.centerX()+w/2,r.centerY()+h/2),Paint(Paint.FILTER_BITMAP_FLAG))}
    private fun photo(c:Canvas,id:Any?,r:RectF){if(id==null)return;val key=id.toString();require(key.matches(Regex("[a-f0-9-]{36}")));val file=File(context.filesDir,"sitecam_jobs/$key/photo.jpg");val b=BitmapFactory.decodeFile(file.absolutePath,BitmapFactory.Options().apply{inSampleSize=2})?:error("Thiếu ảnh $key");try{fit(c,b,r)}finally{b.recycle()}}
    private fun page(c:Canvas,project:String,item:Map<String,Any?>,index:Int,total:Int){
        c.drawColor(Color.WHITE);val logo=context.assets.open("flutter_assets/assets/dong_hui_logo.png").use{BitmapFactory.decodeStream(it)};if(logo!=null){try{fit(c,logo,RectF(28f,24f,88f,75f))}finally{logo.recycle()}}
        text(c,"SITECAM | BÁO CÁO HIỆN TRƯỜNG",101f,28f,460,16f,2,true);text(c,project,101f,52f,460,14f,2,true)
        val line=Paint().apply{color=Color.BLACK;strokeWidth=.7f};c.drawLine(28f,84f,567f,84f,line)
        var y=92f;y+=text(c,"${item["drawing"]?:"Ảnh hiện trường"}  |  ${item["team"]?:""}",28f,y,539,13f,3,true)+6
        val meta=if(item["repeats"]!=null||item["repairDays"]!=null||item["severity"]!=null) "\nLặp: ${item["repeats"]?:1} | Cải thiện: ${item["repairDays"]?:1} ngày | Mức: ${item["severity"]?:"B"} | Hạn: ${item["deadline"]?:""}" else ""
        y+=text(c,"${item["note"]?:""}\n${item["status"]?:""}",28f,y,539,12f,6)+4
        if(meta.isNotBlank())y+=text(c,meta.trim(),28f,y,539,11f,2)+4
        val id=item["drawingId"] as? String
        if(id!=null){val m=workspace.pinBitmap(id,item["pdf"]==true,item["dxf"]==true,(item["page"] as? Number)?.toInt()?:0,(item["x"] as? Number)?.toDouble()?:.5,(item["y"] as? Number)?.toDouble()?:.5);try{fit(c,m,RectF(28f,y,567f,y+155))}finally{m.recycle()};y+=162}
        val before=item["before"];val after=item["after"];val single=item["job"]
        if(single!=null){text(c,"${item["kind"]?:"Ảnh"} · ${item["time"]?:""}",28f,y,539,12f,2,true);photo(c,single,RectF(28f,y+33,567f,785f))}
        else{val ww=264f;text(c,"ẢNH HIỆN TRẠNG\n${item["beforeTime"]?:""}",28f,y,ww.toInt(),11f,3,true);text(c,"ẢNH CẢI THIỆN\n${item["afterTime"]?:""}",303f,y,ww.toInt(),11f,3,true);val top=y+55;photo(c,before,RectF(28f,top,292f,785f));photo(c,after,RectF(303f,top,567f,785f));if(before==null)text(c,"Chưa có ảnh",42f,top+20,230);if(after==null)text(c,"Chưa có ảnh",317f,top+20,230)}
        c.drawLine(28f,800f,567f,800f,line);text(c,"SITECAM     |     ${index+1}/$total",28f,810f,539,10f,1)
    }
    private fun check(items:List<Map<String,Any?>>){require(items.isNotEmpty()&&items.size<=200){"Báo cáo cần từ 1 đến 200 mục"}}
    fun pdf(out:OutputStream,project:String,items:List<Map<String,Any?>>,indices:List<Int> = items.indices.toList()){check(items);val doc=PdfDocument();try{for(i in indices){val p=doc.startPage(PdfDocument.PageInfo.Builder(width,height,i+1).create());try{page(p.canvas,project,items[i],i,items.size)}finally{doc.finishPage(p)}};doc.writeTo(out)}finally{doc.close()}}
    private fun save(name:String,mime:String,writer:(OutputStream)->Unit){require(Build.VERSION.SDK_INT>=29){"Xuất báo cáo yêu cầu Android 10+"};val r=context.contentResolver;val uri=r.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI,ContentValues().apply{put(MediaStore.Downloads.DISPLAY_NAME,name);put(MediaStore.Downloads.MIME_TYPE,mime);put(MediaStore.Downloads.RELATIVE_PATH,"Download/Sitecam");put(MediaStore.Downloads.IS_PENDING,1)})?:error("Cannot create report");try{r.openOutputStream(uri)?.use(writer)?:error("Cannot write report");r.update(uri,ContentValues().apply{put(MediaStore.Downloads.IS_PENDING,0)},null,null)}catch(e:Exception){r.delete(uri,null,null);throw e}}
    fun export(project:String,items:List<Map<String,Any?>>,images:Boolean):String{check(items);val base="Sitecam_${System.currentTimeMillis()}";if(!images){val tmp=File(context.cacheDir,"${UUID.randomUUID()}.pdf");try{tmp.outputStream().use{pdf(it,project,items)};save("$base.pdf","application/pdf"){out->tmp.inputStream().use{it.copyTo(out)}}}finally{tmp.delete()};return "Download/Sitecam/$base.pdf"};for(i in items.indices){val b=Bitmap.createBitmap(width*2,height*2,Bitmap.Config.ARGB_8888);try{val canvas=Canvas(b);canvas.scale(2f,2f);page(canvas,project,items[i],i,items.size);save("${base}_${(i+1).toString().padStart(3,'0')}.jpg","image/jpeg"){check(b.compress(Bitmap.CompressFormat.JPEG,95,it))}}finally{b.recycle()}};return "Download/Sitecam: ${items.size} ảnh $base"}
    fun print(activity:Activity,project:String,items:List<Map<String,Any?>>){check(items);val pm=activity.getSystemService(Context.PRINT_SERVICE) as PrintManager;pm.print("Sitecam - $project",object:PrintDocumentAdapter(){
        override fun onLayout(old:PrintAttributes?,new:PrintAttributes?,cancel:CancellationSignal,callback:LayoutResultCallback,extras:Bundle?){if(cancel.isCanceled){callback.onLayoutCancelled();return};callback.onLayoutFinished(PrintDocumentInfo.Builder("Sitecam.pdf").setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT).setPageCount(items.size).build(),old!=new)}
        override fun onWrite(pages:Array<out PageRange>,destination:ParcelFileDescriptor,cancel:CancellationSignal,callback:WriteResultCallback){Thread{try{val indices=items.indices.filter{i->pages.any{i>=it.start&&i<=it.end}};if(cancel.isCanceled){destination.close();activity.runOnUiThread{callback.onWriteCancelled()};return@Thread};ParcelFileDescriptor.AutoCloseOutputStream(destination).use{pdf(it,project,items,indices)};activity.runOnUiThread{if(cancel.isCanceled)callback.onWriteCancelled()else callback.onWriteFinished(indices.map{PageRange(it,it)}.toTypedArray())}}catch(e:Exception){try{destination.close()}catch(_:Exception){};activity.runOnUiThread{callback.onWriteFailed(e.message)}}}.start()}
    },PrintAttributes.Builder().setMediaSize(PrintAttributes.MediaSize.ISO_A4).setColorMode(PrintAttributes.COLOR_MODE_COLOR).build())}
}
