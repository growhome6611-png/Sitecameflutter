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
    private fun label(o:Map<String,Any?>,vi:String,zh:String,en:String,ja:String,ko:String):String{val m=mapOf("vi" to vi,"zh" to zh,"en" to en,"ja" to ja,"ko" to ko);val a=m[o["primary"]?.toString().orEmpty()]?:zh;val b=m[o["secondary"]?.toString().orEmpty()]?:vi;return if(a==b)a else "$a / $b"}
    private fun fit(c:Canvas,b:Bitmap,r:RectF){if(r.width()<=0||r.height()<=0)return;val s=minOf(r.width()/b.width,r.height()/b.height);val w=b.width*s;val h=b.height*s;c.drawBitmap(b,null,RectF(r.centerX()-w/2,r.centerY()-h/2,r.centerX()+w/2,r.centerY()+h/2),Paint(Paint.FILTER_BITMAP_FLAG))}
    private fun fill(c:Canvas,r:RectF,color:Int){c.drawRect(r,Paint().apply{this.color=color})}
    private fun photo(c:Canvas,id:Any?,r:RectF,detail:Boolean,o:Map<String,Any?>){fill(c,r,Color.rgb(246,248,250));if(id==null){text(c,label(o,"Chưa có ảnh","暂无照片","No photo","写真なし","사진 없음"),r.left+4,r.centerY()-12,(r.width()-8).toInt(),10f,2,false,true);return};val key=id.toString();require(key.matches(Regex("[a-f0-9-]{36}")));val file=File(context.filesDir,"sitecam_jobs/$key/photo.jpg");val b=BitmapFactory.decodeFile(file.absolutePath,BitmapFactory.Options().apply{inSampleSize=if(detail)1 else 2})?:error("Thiếu ảnh $key");try{fit(c,b,r)}finally{b.recycle()}}
    private fun header(c:Canvas,project:String,o:Map<String,Any?>,title:String){c.drawColor(Color.WHITE);text(c,o["company"]?.toString()?:"DONG HUI",18f,15f,140,11f,2,true);text(c,project,160f,15f,276,12f,2,true,true);text(c,java.text.SimpleDateFormat("MM/yyyy",java.util.Locale.US).format(java.util.Date()),455f,15f,121,11f,1,false,true);text(c,title,18f,52f,559,17f,2,true,true)}
    private fun footer(c:Canvas,o:Map<String,Any?>,index:Int,total:Int){text(c,"${label(o,"Người lập","报告人","Prepared by","作成者","작성자")}: ${o["author"]?:"—"}",18f,804f,425,10f,2);text(c,"${index+1}/$total",465f,804f,112,10f,1,false,true)}
    private fun shortDate(v:Any?):String=v?.toString()?.takeIf{it.isNotBlank()}?.substringBefore('T')?:"—"
    private fun page(c:Canvas,project:String,item:Map<String,Any?>,index:Int,total:Int,o:Map<String,Any?>){
        val detail=o["quality"]=="print"
        if(item["dashboardRows"]!=null){qualitySummary(c,project,item,index,total,o);return}
        if(item["summary"]!=null){summary(c,project,item,index,total,o);return}
        if(item["markedPlan"]!=null){markedPlan(c,project,item,index,total,o);return}
        header(c,project,o,label(o,"DANH MỤC LỖI HIỆN TRƯỜNG","现场问题清单","SITE ISSUE REPORT","現場不具合一覧","현장 하자 목록"))
        val xs=floatArrayOf(18f,51f,297f,438f,577f);val top=95f;val head=135f;val bottom=792f
        fill(c,RectF(xs.first(),top,xs.last(),head),blue)
        val labels=listOf(label(o,"STT","序号","No.","番号","번호"),label(o,"Hiện trạng / Cải thiện","整改前 / 整改后","Before / After","是正前 / 是正後","개선 전 / 후"),label(o,"Miêu tả lỗi","问题描述","Description","不具合内容","하자 설명"),label(o,"Chi tiết","详细信息","Details","詳細","상세"))
        for(i in labels.indices){text(c,labels[i],xs[i]+3,top+6,(xs[i+1]-xs[i]-6).toInt(),10f,3,true,true)}
        for(x in xs)c.drawLine(x,top,x,bottom,grid);for(y in floatArrayOf(top,head,bottom))c.drawLine(xs.first(),y,xs.last(),y,grid)
        text(c,item["code"]?.toString()?:"—",21f,head+9,27,12f,2,true,true)
        val before=item["before"];val after=item["after"];val single=item["job"]
        if(single!=null){text(c,label(o,"Ảnh hiện trường","现场照片","Site photo","現場写真","현장 사진"),57f,head+10,234,11f,2,true);photo(c,single,RectF(57f,head+43,291f,bottom-9),detail,o)}else{
            val mid=(head+bottom)/2;c.drawLine(xs[1],mid,xs[2],mid,grid)
            text(c,"${label(o,"Ảnh hiện trạng","整改前","Before","是正前写真","개선 전 사진")}\n${item["beforeTime"]?:""}",57f,head+8,234,10f,3,true);photo(c,before,RectF(57f,head+51,291f,mid-7),detail,o)
            text(c,"${label(o,"Ảnh cải thiện","整改后","After","是正写真","개선 사진")}\n${item["afterTime"]?:""}",57f,mid+8,234,10f,3,true);photo(c,after,RectF(57f,mid+51,291f,bottom-7),detail,o)
        }
        var y=head+9; y+=text(c,item["drawing"]?.toString()?:label(o,"Ảnh hiện trường","现场照片","Site photo","現場写真","현장 사진"),303f,y,129,10f,5,true)+8
        val id=item["drawingId"] as? String
        val noteBottom=if(id==null)bottom-40 else bottom-162
        val available=(noteBottom-y).coerceAtLeast(40f);val note=item["note"]?.toString().orEmpty().ifBlank{"—"}
        var noteSize=12f
        while(noteSize>7f){val paint=TextPaint(Paint.ANTI_ALIAS_FLAG).apply{textSize=noteSize};val layout=StaticLayout.Builder.obtain(note,0,note.length,paint,129).build();if(layout.height<=available)break;noteSize-=.5f}
        val notePaint=TextPaint(Paint.ANTI_ALIAS_FLAG).apply{textSize=noteSize;color=ink};val noteLayout=StaticLayout.Builder.obtain(note,0,note.length,notePaint,129).build();c.save();c.clipRect(303f,y,432f,noteBottom);c.translate(303f,y);noteLayout.draw(c);c.restore()
        if(id!=null){val m=workspace.pinBitmap(id,item["pdf"]==true,item["dxf"]==true,(item["page"] as? Number)?.toInt()?:0,(item["x"] as? Number)?.toDouble()?:.5,(item["y"] as? Number)?.toDouble()?:.5);try{fit(c,m,RectF(303f,bottom-150,432f,bottom-42))}finally{m.recycle()}}
        val status=if(item["resolved"]==true)label(o,"Đã cải thiện","已整改","Resolved","是正済み","개선 완료")else if(single!=null)"" else if(item["overdue"]==true)label(o,"Quá hạn cải thiện","整改逾期","Overdue","是正期限超過","개선 기한 초과") else label(o,"Chưa xử lý","待整改","Open","未対応","미처리")
        text(c,status,303f,bottom-35,129,10f,2,true)
        val severity=when(item["severity"]){"A"->label(o,"A · Nhẹ","A · 轻微","A · Minor","A · 軽微","A · 경미");"C"->label(o,"C · Nặng","C · 严重","C · Major","C · 重大","C · 중대");"D"->label(o,"D · Nghiêm trọng","D · 特别严重","D · Critical","D · 深刻","D · 심각");else->label(o,"B · Trung bình","B · 一般","B · Moderate","B · 中程度","B · 보통")}
        val rows=listOf(label(o,"Nhà thầu","分包单位","Contractor","協力会社","업체") to (item["team"]?:"—").toString(),label(o,"Mức độ lỗi","问题等级","Severity","重大度","하자 등급") to (if(single!=null)"—" else severity+" · "+when(item["issueType"]){"safety"->label(o,"An toàn","安全","Safety","安全","안전");"quality"->label(o,"Chất lượng","质量","Quality","品質","품질");else->label(o,"Chưa phân loại","未分类","Unclassified","未分類","미분류")}),label(o,"Số lần lặp","重复次数","Repeat count","再発回数","반복 횟수") to (item["repeats"]?:"—").toString(),label(o,"Ngày phát hiện","发现日期","Found on","発見日","발견일") to shortDate(item["foundAt"]?:item["time"]),label(o,"Thời gian cải thiện","整改期限","Repair time","是正期間","개선 기간") to (if(item["repairDays"]==null)"—" else "${item["repairDays"]} ${label(o,"ngày","天","days","日","일")}"),label(o,"Hạn cải thiện","整改截止日期","Due date","是正期限","개선 기한") to shortDate(item["deadline"]),label(o,"Ngày hoàn thành","完成日期","Completed on","完了日","완료일") to shortDate(item["resolvedAt"]))
        val cell=(bottom-head)/rows.size;for((i,row) in rows.withIndex()){val yy=head+i*cell;if(i%2==1)fill(c,RectF(439f,yy,576f,yy+cell),Color.rgb(245,249,252));text(c,row.first,444f,yy+8,127,10f,3,true);text(c,row.second,444f,yy+43,127,13f,3,true);if(i>0)c.drawLine(438f,yy,577f,yy,grid)}
        footer(c,o,index,total)
    }
    private fun summary(c:Canvas,project:String,item:Map<String,Any?>,index:Int,total:Int,o:Map<String,Any?>){
        header(c,project,o,label(o,"THỐNG KÊ THEO NHÀ THẦU","分包单位问题统计","CONTRACTOR SUMMARY","協力会社別集計","업체별 통계"))
        @Suppress("UNCHECKED_CAST") val rows=item["summary"] as List<Map<String,Any?>>
        val xs=floatArrayOf(18f,225f,305f,395f,485f,577f);val top=96f;val hh=48f;val rh=30f
        fill(c,RectF(18f,top,577f,top+hh),blue)
        val labels=listOf(label(o,"Nhà thầu","分包单位","Contractor","協力会社","업체"),label(o,"Tổng lỗi","问题总数","Total","不具合総数","총 하자"),label(o,"Đã cải thiện","已整改","Resolved","是正済み","개선 완료"),label(o,"Chưa xử lý","待整改","Open","未対応","미처리"),label(o,"Quá hạn","逾期","Overdue","期限超過","기한 초과"))
        for(i in labels.indices)text(c,labels[i],xs[i]+4,top+7,(xs[i+1]-xs[i]-8).toInt(),10f,3,true,true)
        for((i,row) in rows.withIndex()){val y=top+hh+i*rh;val vals=listOf(row["team"],row["total"],row["resolved"],row["open"],row["overdue"]);for(j in vals.indices)text(c,vals[j].toString(),xs[j]+4,y+5,(xs[j+1]-xs[j]-8).toInt(),10f,2,false,j>0);c.drawLine(18f,y,577f,y,grid)}
        val bottom=top+hh+rows.size*rh;for(x in xs)c.drawLine(x,top,x,bottom,grid);c.drawLine(18f,top,577f,top,grid);c.drawLine(18f,bottom,577f,bottom,grid);footer(c,o,index,total)
    }
    private fun markedPlan(c:Canvas,project:String,item:Map<String,Any?>,index:Int,total:Int,o:Map<String,Any?>){
        header(c,project,o,label(o,"MẶT BẰNG VỊ TRÍ LỖI","问题定位图","ISSUE LOCATION PLAN","不具合位置図","하자 위치 도면"))
        @Suppress("UNCHECKED_CAST") val pins=item["markedPlan"] as List<Map<String,Any?>>
        val first=pins.first();text(c,first["drawing"]?.toString().orEmpty(),18f,95f,559,12f,3,true)
        text(c,label(o,"Đỏ: an toàn · Xanh đậm: chất lượng · Xám: chưa phân loại · Viền xanh lá: đã sửa","红：安全 · 深蓝：质量 · 灰：未分类 · 绿边：已整改","Red: safety · Blue: quality · Grey: unclassified · Green rim: resolved","赤：安全 · 青：品質 · 灰：未分類 · 緑枠：是正済み","빨강: 안전 · 파랑: 품질 · 회색: 미분류 · 초록 테두리: 개선 완료"),18f,130f,559,8f,2,false)
        val bitmap=workspace.bitmap(first["drawingId"].toString(),first["pdf"]==true,(first["page"] as? Number)?.toInt()?:0,first["dxf"]==true,if(o["quality"]=="print")2400 else 1600)
        try{val r=RectF(18f,155f,577f,760f);val scale=minOf(r.width()/bitmap.width,r.height()/bitmap.height);val w=bitmap.width*scale;val h=bitmap.height*scale;val dest=RectF(r.centerX()-w/2,r.centerY()-h/2,r.centerX()+w/2,r.centerY()+h/2);fit(c,bitmap,dest)
            for(pin in pins){val x=dest.left+((pin["x"] as? Number)?.toFloat()?:.5f).coerceIn(0f,1f)*w;val y=dest.top+((pin["y"] as? Number)?.toFloat()?:.5f).coerceIn(0f,1f)*h;val code=pin["code"]?.toString()?:"?";val size=if(code.length>3)7f else 9f;val paint=Paint(Paint.ANTI_ALIAS_FLAG).apply{color=if(pin["resolved"]==true)Color.rgb(73,209,126) else Color.WHITE};c.drawCircle(x,y,10f,paint);paint.color=when(pin["issueType"]){"safety"->Color.rgb(217,38,43);"quality"->Color.rgb(23,74,135);else->Color.rgb(100,116,139)};c.drawCircle(x,y,9f,paint);paint.color=Color.WHITE;paint.textSize=size;paint.typeface=Typeface.DEFAULT_BOLD;paint.textAlign=Paint.Align.CENTER;c.drawText(code,x,y-(paint.ascent()+paint.descent())/2,paint)}
        }finally{bitmap.recycle()};footer(c,o,index,total)
    }
    private fun qualitySummary(c:Canvas,project:String,item:Map<String,Any?>,index:Int,total:Int,o:Map<String,Any?>){
        header(c,project,o,label(o,"ĐÁNH GIÁ XỬ LÝ LỖI","质量问题整改评价","ISSUE MANAGEMENT REVIEW","不具合是正評価","하자 개선 평가"))
        fun l(vi:String,zh:String,en:String,ja:String,ko:String)=label(o,vi,zh,en,ja,ko)
        fun pct(v:Any?)=if(v is Number)String.format(java.util.Locale.US,"%.1f%%",v.toDouble()) else "—"
        fun score(v:Any?)=if(v is Number)String.format(java.util.Locale.US,"%.1f",v.toDouble()) else "—"
        val all=l("Tất cả","全部","All","すべて","전체");val unassigned=l("Chưa phân nhà thầu","未分配承包商","Unassigned","未割当","미배정")
        val drawing=item["drawingLabel"]?.toString()?.takeIf{it.isNotBlank()}?:all
        val team=item["teamLabel"]?.toString()?.let{it.ifBlank{unassigned}}?:all
        text(c,"${l("Ngày phát hiện","发现日期","Found dates","発見日","발견일")}: ${item["start"]?:all} — ${item["today"]}",18f,95f,559,10f,2)
        text(c,"${l("Bản vẽ","图纸","Drawing","図面","도면")}: $drawing · ${l("Nhà thầu","分包单位","Contractor","協力会社","업체")}: $team",18f,121f,559,10f,2)
        text(c,"${l("Tổng lỗi","问题总数","Total","総数","총 하자")}: ${item["total"]} · ${l("Đã cải thiện","已整改","Resolved","是正済み","개선 완료")}: ${item["resolved"]} (${pct(item["rate"])}) · ${l("Quá hạn","逾期","Overdue","期限超過","기한 초과")}: ${item["overdue"]}",18f,149f,559,10f,3,true)
        text(c,"A/B/C/D: ${(item["levels"] as? Map<*,*>)?.let{m->listOf("A","B","C","D").joinToString(" / "){m[it].toString()}}?:"—"} · ${l("Sắp đến hạn","即将到期","Due soon","期限間近","기한 임박")}: ${item["soon"]} · ${l("Tái phạm","重复问题","Repeated","再発","재발")}: ${item["repeat"]}",18f,186f,559,10f,3)
        val xs=floatArrayOf(18f,160f,215f,275f,337f,397f,460f,520f,577f);val top=222f;val hh=53f;val rh=28f
        val labels=listOf(l("Nhà thầu","分包单位","Contractor","協力会社","업체"),l("Tổng","总数","Total","総数","합계"),l("Đã sửa","已整改","Fixed","是正済","개선"),l("Quá hạn","逾期","Late","超過","초과"),l("Tái phạm","重复","Repeat","再発","재발"),l("Thiếu ngày","缺日期","No dates","日付不足","날짜 누락"),l("Tỷ lệ","比例","Rate","割合","비율"),l("Điểm","评分","Score","点数","점수"))
        fill(c,RectF(18f,top,577f,top+hh),blue)
        for(i in labels.indices)text(c,labels[i],xs[i]+3,top+5,(xs[i+1]-xs[i]-6).toInt(),9f,4,true,true)
        @Suppress("UNCHECKED_CAST") val rows=item["dashboardRows"] as List<Map<String,Any?>>
        for((i,row) in rows.withIndex()){val y=top+hh+i*rh;val name=row["team"]?.toString().orEmpty();val vals=listOf(name.ifBlank{unassigned},row["total"],row["resolved"],row["overdue"],row["repeat"],row["uncertain"],pct(row["rate"]),if(name.isBlank())"—" else score(row["score"]));for(j in vals.indices)text(c,vals[j].toString(),xs[j]+3,y+4,(xs[j+1]-xs[j]-6).toInt(),9f,2,false,j>0);c.drawLine(18f,y,577f,y,grid)}
        val bottom=top+hh+rows.size*rh;for(x in xs)c.drawLine(x,top,x,bottom,grid);c.drawLine(18f,top,577f,top,grid);c.drawLine(18f,bottom,577f,bottom,grid)
        text(c,l("Điểm tham khảo: 50% cải thiện + 30% đúng hạn + 20% không tái phạm.","参考评分：50%整改率 + 30%按期率 + 20%无重复率。","Indicative score: 50% closure + 30% deadline compliance + 20% non-recurrence.","参考点：是正50%＋期限遵守30%＋非再発20%。","참고 점수: 개선 50% + 기한 준수 30% + 비재발 20%."),18f,697f,559,9f,4)
        text(c,l("Thiếu ngày không được điểm đúng hạn; không phải điểm nghiệm thu.","日期缺失不得按期分；非验收评分。","Unknown dates earn no deadline credit; not an acceptance score.","日付不明は期限点なし。検収点ではない。","날짜 누락은 기한 점수 없음. 검수 점수 아님."),18f,744f,559,9f,4)
        footer(c,o,index,total)
    }
    private fun prepare(items:List<Map<String,Any?>>,o:Map<String,Any?>):List<Map<String,Any?>>{
        if(o["qualityDashboard"]==true){
            require(items.size==1){"Expected one dashboard snapshot"}
            val snapshot=items.single()
            @Suppress("UNCHECKED_CAST") val rows=snapshot["rows"] as? List<Map<String,Any?>> ?: emptyList()
            return (if(rows.isEmpty())listOf(emptyList()) else rows.chunked(15)).map{snapshot+mapOf("dashboardRows" to it)}
        }
        require(items.isNotEmpty()&&items.size<=200){"Báo cáo cần từ 1 đến 200 mục"}
        val unique=items.filter{it["pinId"]!=null}.distinctBy{"${it["drawingId"]}/${it["pinId"]}"}
        val plans=unique.filter{it["drawingId"]!=null}.groupBy{"${it["drawingId"]}/${it["page"]}"}.values.map{mapOf<String,Any?>("markedPlan" to it)}
        if(o["stats"]!=true)return plans+items
        val rows=unique.groupBy{it["team"]?.toString()?.trim()?.takeIf{t->t.isNotEmpty()}?:"—"}.entries.sortedBy{it.key.lowercase()}.map{(team,pins)->val fixed=pins.count{it["resolved"]==true};mapOf("team" to team,"total" to pins.size,"resolved" to fixed,"open" to pins.size-fixed,"overdue" to pins.count{it["overdue"]==true&&it["resolved"]!=true})}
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
