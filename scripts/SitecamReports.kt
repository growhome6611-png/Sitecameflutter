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
    private val ink=Color.rgb(31,51,67);private val blue=Color.rgb(233,243,251)
    private val grid=Paint(Paint.ANTI_ALIAS_FLAG).apply{color=Color.rgb(85,112,132);strokeWidth=.7f;style=Paint.Style.STROKE}
    private fun text(c:Canvas,t:String,x:Float,y:Float,w:Int,size:Float=12f,max:Int=4,bold:Boolean=false,center:Boolean=false):Float{
        val p=TextPaint(Paint.ANTI_ALIAS_FLAG).apply{color=ink;textSize=size;if(bold)typeface=Typeface.DEFAULT_BOLD}
        val l=StaticLayout.Builder.obtain(t,0,t.length,p,w).setAlignment(if(center)Layout.Alignment.ALIGN_CENTER else Layout.Alignment.ALIGN_NORMAL).setMaxLines(max).setEllipsize(TextUtils.TruncateAt.END).build();c.save();c.translate(x,y);l.draw(c);c.restore();return l.height.toFloat()
    }
    private fun label(o:Map<String,Any?>,vi:String,zh:String,en:String):String{val m=mapOf("vi" to vi,"zh" to zh,"en" to en);val a=m[o["primary"]?.toString().orEmpty()]?:zh;val b=m[o["secondary"]?.toString().orEmpty()]?:vi;return if(a==b)a else "$a / $b"}
    private fun fit(c:Canvas,b:Bitmap,r:RectF){if(r.width()<=0||r.height()<=0)return;val s=minOf(r.width()/b.width,r.height()/b.height);val w=b.width*s;val h=b.height*s;c.drawBitmap(b,null,RectF(r.centerX()-w/2,r.centerY()-h/2,r.centerX()+w/2,r.centerY()+h/2),Paint(Paint.FILTER_BITMAP_FLAG))}
    private fun fill(c:Canvas,r:RectF,color:Int){c.drawRect(r,Paint().apply{this.color=color})}
    private fun photo(c:Canvas,id:Any?,r:RectF,detail:Boolean,o:Map<String,Any?>){fill(c,r,Color.rgb(246,248,250));if(id==null){text(c,label(o,"Chưa có ảnh","暂无照片","No photo"),r.left+4,r.centerY()-12,(r.width()-8).toInt(),10f,2,false,true);return};val key=id.toString();require(key.matches(Regex("[a-f0-9-]{36}")));val file=File(context.filesDir,"sitecam_jobs/$key/photo.jpg");val b=BitmapFactory.decodeFile(file.absolutePath,BitmapFactory.Options().apply{inSampleSize=if(detail)1 else 2})?:error("Thiếu ảnh $key");try{fit(c,b,r)}finally{b.recycle()}}
    private fun header(c:Canvas,project:String,o:Map<String,Any?>,title:String){c.drawColor(Color.WHITE);text(c,o["company"]?.toString()?:"DONG HUI",18f,15f,140,11f,2,true);text(c,project,160f,15f,276,12f,2,true,true);text(c,java.text.SimpleDateFormat("MM/yyyy",java.util.Locale.US).format(java.util.Date()),455f,15f,121,11f,1,false,true);text(c,title,18f,52f,559,17f,2,true,true)}
    private fun footer(c:Canvas,o:Map<String,Any?>,index:Int,total:Int){text(c,"${label(o,"Người lập","报告人","Prepared by")}: ${o["author"]?:"—"}",18f,804f,425,10f,2);text(c,"${index+1}/$total",465f,804f,112,10f,1,false,true)}
    private fun shortDate(v:Any?):String=v?.toString()?.takeIf{it.isNotBlank()}?.substringBefore('T')?:"—"
    private fun page(c:Canvas,project:String,item:Map<String,Any?>,index:Int,total:Int,o:Map<String,Any?>){
        val detail=o["quality"]=="print"
        if(item["summary"]!=null){summary(c,project,item,index,total,o);return}
        if(item["markedPlan"]!=null){markedPlan(c,project,item,index,total,o);return}
        header(c,project,o,label(o,"DANH MỤC LỖI HIỆN TRƯỜNG","现场问题清单","SITE ISSUE REPORT"))
        val xs=floatArrayOf(18f,51f,297f,438f,577f);val top=95f;val head=135f;val bottom=792f
        fill(c,RectF(xs.first(),top,xs.last(),head),blue)
        val labels=listOf(label(o,"STT","序号","No."),label(o,"Hiện trạng / Cải thiện","整改前 / 整改后","Before / After"),label(o,"Miêu tả lỗi","问题描述","Description"),label(o,"Chi tiết","详细信息","Details"))
        for(i in labels.indices){text(c,labels[i],xs[i]+3,top+6,(xs[i+1]-xs[i]-6).toInt(),10f,3,true,true)}
        for(x in xs)c.drawLine(x,top,x,bottom,grid);for(y in floatArrayOf(top,head,bottom))c.drawLine(xs.first(),y,xs.last(),y,grid)
        text(c,item["code"]?.toString()?:"—",21f,head+9,27,12f,2,true,true)
        val before=item["before"];val after=item["after"];val single=item["job"]
        if(single!=null){text(c,label(o,"Ảnh hiện trường","现场照片","Site photo"),57f,head+10,234,11f,2,true);photo(c,single,RectF(57f,head+43,291f,bottom-9),detail,o)}else{
            val mid=(head+bottom)/2;c.drawLine(xs[1],mid,xs[2],mid,grid)
            text(c,"${label(o,"Ảnh hiện trạng","整改前","Before")}\n${item["beforeTime"]?:""}",57f,head+8,234,10f,3,true);photo(c,before,RectF(57f,head+51,291f,mid-7),detail,o)
            text(c,"${label(o,"Ảnh cải thiện","整改后","After")}\n${item["afterTime"]?:""}",57f,mid+8,234,10f,3,true);photo(c,after,RectF(57f,mid+51,291f,bottom-7),detail,o)
        }
        var y=head+9; y+=text(c,item["drawing"]?.toString()?:label(o,"Ảnh hiện trường","现场照片","Site photo"),303f,y,129,10f,5,true)+8
        val id=item["drawingId"] as? String
        val noteBottom=if(id==null)bottom-40 else bottom-162
        val available=(noteBottom-y).coerceAtLeast(40f);val note=item["note"]?.toString().orEmpty().ifBlank{"—"}
        var noteSize=12f
        while(noteSize>7f){val paint=TextPaint(Paint.ANTI_ALIAS_FLAG).apply{textSize=noteSize};val layout=StaticLayout.Builder.obtain(note,0,note.length,paint,129).build();if(layout.height<=available)break;noteSize-=.5f}
        val notePaint=TextPaint(Paint.ANTI_ALIAS_FLAG).apply{textSize=noteSize;color=ink};val noteLayout=StaticLayout.Builder.obtain(note,0,note.length,notePaint,129).build();c.save();c.clipRect(303f,y,432f,noteBottom);c.translate(303f,y);noteLayout.draw(c);c.restore()
        if(id!=null){val m=workspace.pinBitmap(id,item["pdf"]==true,item["dxf"]==true,(item["page"] as? Number)?.toInt()?:0,(item["x"] as? Number)?.toDouble()?:.5,(item["y"] as? Number)?.toDouble()?:.5);try{fit(c,m,RectF(303f,bottom-150,432f,bottom-42))}finally{m.recycle()}}
        val status=if(item["resolved"]==true)label(o,"Đã cải thiện","已整改","Resolved")else if(single!=null)"" else label(o,"Chưa xử lý","待整改","Open")
        text(c,status,303f,bottom-35,129,10f,2,true)
        val severity=when(item["severity"]){"A"->label(o,"A · Nhẹ","A · 轻微","A · Minor");"C"->label(o,"C · Nặng","C · 严重","C · Major");"D"->label(o,"D · Nghiêm trọng","D · 特别严重","D · Critical");else->label(o,"B · Trung bình","B · 一般","B · Moderate")}
        val rows=listOf(label(o,"Nhà thầu","分包单位","Contractor") to (item["team"]?:"—").toString(),label(o,"Mức độ lỗi","问题等级","Severity") to (if(single!=null)"—" else severity),label(o,"Số lần lặp","重复次数","Repeat count") to (item["repeats"]?:"—").toString(),label(o,"Ngày phát hiện","发现日期","Found on") to shortDate(item["foundAt"]?:item["time"]),label(o,"Thời gian cải thiện","整改期限","Repair time") to (if(item["repairDays"]==null)"—" else "${item["repairDays"]} ${label(o,"ngày","天","days")}"),label(o,"Hạn cải thiện","整改截止日期","Due date") to shortDate(item["deadline"]),label(o,"Ngày hoàn thành","完成日期","Completed on") to shortDate(item["resolvedAt"]))
        val cell=(bottom-head)/rows.size;for((i,row) in rows.withIndex()){val yy=head+i*cell;if(i%2==1)fill(c,RectF(439f,yy,576f,yy+cell),Color.rgb(245,249,252));text(c,row.first,444f,yy+8,127,10f,3,true);text(c,row.second,444f,yy+43,127,13f,3,true);if(i>0)c.drawLine(438f,yy,577f,yy,grid)}
        footer(c,o,index,total)
    }
    private fun summary(c:Canvas,project:String,item:Map<String,Any?>,index:Int,total:Int,o:Map<String,Any?>){
        header(c,project,o,label(o,"THỐNG KÊ THEO NHÀ THẦU","分包单位问题统计","CONTRACTOR SUMMARY"))
        @Suppress("UNCHECKED_CAST") val rows=item["summary"] as List<Map<String,Any?>>
        val xs=floatArrayOf(18f,270f,365f,470f,577f);val top=96f;val hh=48f;val rh=30f
        fill(c,RectF(18f,top,577f,top+hh),blue)
        val labels=listOf(label(o,"Nhà thầu","分包单位","Contractor"),label(o,"Tổng lỗi","问题总数","Total"),label(o,"Đã cải thiện","已整改","Resolved"),label(o,"Chưa xử lý","待整改","Open"))
        for(i in labels.indices)text(c,labels[i],xs[i]+4,top+7,(xs[i+1]-xs[i]-8).toInt(),10f,3,true,true)
        for((i,row) in rows.withIndex()){val y=top+hh+i*rh;val vals=listOf(row["team"],row["total"],row["resolved"],row["open"]);for(j in vals.indices)text(c,vals[j].toString(),xs[j]+4,y+5,(xs[j+1]-xs[j]-8).toInt(),10f,2,false,j>0);c.drawLine(18f,y,577f,y,grid)}
        val bottom=top+hh+rows.size*rh;for(x in xs)c.drawLine(x,top,x,bottom,grid);c.drawLine(18f,top,577f,top,grid);c.drawLine(18f,bottom,577f,bottom,grid);footer(c,o,index,total)
    }
    private fun markedPlan(c:Canvas,project:String,item:Map<String,Any?>,index:Int,total:Int,o:Map<String,Any?>){
        header(c,project,o,label(o,"MẶT BẰNG VỊ TRÍ LỖI","问题定位图","ISSUE LOCATION PLAN"))
        @Suppress("UNCHECKED_CAST") val pins=item["markedPlan"] as List<Map<String,Any?>>
        val first=pins.first();text(c,first["drawing"]?.toString().orEmpty(),18f,95f,559,12f,3,true)
        val bitmap=workspace.bitmap(first["drawingId"].toString(),first["pdf"]==true,(first["page"] as? Number)?.toInt()?:0,first["dxf"]==true,if(o["quality"]=="print")2400 else 1600)
        try{val r=RectF(18f,155f,577f,760f);val scale=minOf(r.width()/bitmap.width,r.height()/bitmap.height);val w=bitmap.width*scale;val h=bitmap.height*scale;val dest=RectF(r.centerX()-w/2,r.centerY()-h/2,r.centerX()+w/2,r.centerY()+h/2);fit(c,bitmap,dest)
            for(pin in pins){val x=dest.left+((pin["x"] as? Number)?.toFloat()?:.5f).coerceIn(0f,1f)*w;val y=dest.top+((pin["y"] as? Number)?.toFloat()?:.5f).coerceIn(0f,1f)*h;val code=pin["code"]?.toString()?:"?";val size=if(code.length>3)7f else 9f;val paint=Paint(Paint.ANTI_ALIAS_FLAG).apply{color=Color.WHITE};c.drawCircle(x,y,10f,paint);paint.color=if(pin["resolved"]==true)Color.rgb(20,150,80) else Color.RED;c.drawCircle(x,y,9f,paint);paint.color=Color.WHITE;paint.textSize=size;paint.typeface=Typeface.DEFAULT_BOLD;paint.textAlign=Paint.Align.CENTER;c.drawText(code,x,y-(paint.ascent()+paint.descent())/2,paint)}
        }finally{bitmap.recycle()};footer(c,o,index,total)
    }
    private fun prepare(items:List<Map<String,Any?>>,o:Map<String,Any?>):List<Map<String,Any?>>{
        require(items.isNotEmpty()&&items.size<=200){"Báo cáo cần từ 1 đến 200 mục"}
        val unique=items.filter{it["pinId"]!=null}.distinctBy{"${it["drawingId"]}/${it["pinId"]}"}
        val plans=unique.filter{it["drawingId"]!=null}.groupBy{"${it["drawingId"]}/${it["page"]}"}.values.map{mapOf<String,Any?>("markedPlan" to it)}
        if(o["stats"]!=true)return plans+items
        val rows=unique.groupBy{it["team"]?.toString()?.trim()?.takeIf{t->t.isNotEmpty()}?:"—"}.entries.sortedBy{it.key.lowercase()}.map{(team,pins)->val fixed=pins.count{it["resolved"]==true};mapOf("team" to team,"total" to pins.size,"resolved" to fixed,"open" to pins.size-fixed)}
        return plans+rows.chunked(20).map{mapOf<String,Any?>("summary" to it)}+items
    }
    private fun pdf(out:OutputStream,project:String,pages:List<Map<String,Any?>>,o:Map<String,Any?>,indices:List<Int> = pages.indices.toList()){val doc=PdfDocument();try{for(i in indices){val p=doc.startPage(PdfDocument.PageInfo.Builder(width,height,i+1).create());try{page(p.canvas,project,pages[i],i,pages.size,o)}finally{doc.finishPage(p)}};doc.writeTo(out)}finally{doc.close()}}
    private fun save(name:String,mime:String,writer:(OutputStream)->Unit){require(Build.VERSION.SDK_INT>=29){"Xuất báo cáo yêu cầu Android 10+"};val r=context.contentResolver;val uri=r.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI,ContentValues().apply{put(MediaStore.Downloads.DISPLAY_NAME,name);put(MediaStore.Downloads.MIME_TYPE,mime);put(MediaStore.Downloads.RELATIVE_PATH,"Download/Sitecam");put(MediaStore.Downloads.IS_PENDING,1)})?:error("Cannot create report");try{r.openOutputStream(uri)?.use(writer)?:error("Cannot write report");r.update(uri,ContentValues().apply{put(MediaStore.Downloads.IS_PENDING,0)},null,null)}catch(e:Exception){r.delete(uri,null,null);throw e}}
    fun export(project:String,items:List<Map<String,Any?>>,images:Boolean,o:Map<String,Any?> = emptyMap()):String{val pages=prepare(items,o);val base="Sitecam_${System.currentTimeMillis()}";if(!images){val tmp=File(context.cacheDir,"${UUID.randomUUID()}.pdf");try{tmp.outputStream().use{pdf(it,project,pages,o)};save("$base.pdf","application/pdf"){out->tmp.inputStream().use{it.copyTo(out)}}}finally{tmp.delete()};return "Download/Sitecam/$base.pdf"};val detail=o["quality"]=="print";val scale=if(detail)2f else 1.35f;for(i in pages.indices){val b=Bitmap.createBitmap((width*scale).toInt(),(height*scale).toInt(),Bitmap.Config.ARGB_8888);try{val canvas=Canvas(b);canvas.scale(scale,scale);page(canvas,project,pages[i],i,pages.size,o);save("${base}_${(i+1).toString().padStart(3,'0')}.jpg","image/jpeg"){check(b.compress(Bitmap.CompressFormat.JPEG,if(detail)93 else 86,it))}}finally{b.recycle()}};return "Download/Sitecam: ${pages.size} ảnh $base"}
    fun print(activity:Activity,project:String,items:List<Map<String,Any?>>,o:Map<String,Any?> = emptyMap()){val pagesData=prepare(items,o);val pm=activity.getSystemService(Context.PRINT_SERVICE) as PrintManager;pm.print("Sitecam - $project",object:PrintDocumentAdapter(){
        override fun onLayout(old:PrintAttributes?,new:PrintAttributes?,cancel:CancellationSignal,callback:LayoutResultCallback,extras:Bundle?){if(cancel.isCanceled){callback.onLayoutCancelled();return};callback.onLayoutFinished(PrintDocumentInfo.Builder("Sitecam.pdf").setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT).setPageCount(pagesData.size).build(),old!=new)}
        override fun onWrite(pages:Array<out PageRange>,destination:ParcelFileDescriptor,cancel:CancellationSignal,callback:WriteResultCallback){Thread{try{val indices=pagesData.indices.filter{i->pages.any{i>=it.start&&i<=it.end}};if(cancel.isCanceled){destination.close();activity.runOnUiThread{callback.onWriteCancelled()};return@Thread};ParcelFileDescriptor.AutoCloseOutputStream(destination).use{pdf(it,project,pagesData,o,indices)};activity.runOnUiThread{if(cancel.isCanceled)callback.onWriteCancelled()else callback.onWriteFinished(indices.map{PageRange(it,it)}.toTypedArray())}}catch(e:Exception){try{destination.close()}catch(_:Exception){};activity.runOnUiThread{callback.onWriteFailed(e.message)}}}.start()}
    },PrintAttributes.Builder().setMediaSize(PrintAttributes.MediaSize.ISO_A4).setColorMode(PrintAttributes.COLOR_MODE_COLOR).build())}
}
