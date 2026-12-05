package com.growhome.sitecam_flutter

import android.graphics.*
import java.io.File
import kotlin.math.*

/** Bounded, read-only ASCII DXF preview. No DWG/binary DXF. */
object DxfDrawing {
    private data class Entity(val type:String,val values:List<Pair<Int,String>>) {
        fun s(k:Int,default:String="")=values.firstOrNull{it.first==k}?.second?:default
        fun n(k:Int,default:Double=0.0)=s(k).toDoubleOrNull()?.takeIf{it.isFinite()}?:default
        fun pts():List<Pair<Double,Double>> {val xs=values.filter{it.first==10};val ys=values.filter{it.first==20};return xs.zip(ys).mapNotNull{(x,y)->val a=x.second.toDoubleOrNull();val b=y.second.toDoubleOrNull();if(a!=null&&b!=null&&a.isFinite()&&b.isFinite()) a to b else null}}
    }
    fun render(file:File,maxEdge:Int=2400):Bitmap {
        require(file.length() in 1..(24L*1024*1024)){"DXF ASCII tối đa 24 MB"}
        val entities=mutableListOf<Entity>();var type="";var values=mutableListOf<Pair<Int,String>>();var inEntities=false;var section=false
        var poly:MutableList<Pair<Int,String>>?=null;var closed="0"
        fun finish(){
            if(type=="POLYLINE"){poly=mutableListOf();closed=values.firstOrNull{it.first==70}?.second?:"0"}
            else if(type=="VERTEX"){poly?.addAll(values.filter{it.first==10||it.first==20})}
            else if(type=="SEQEND"){poly?.let{entities.add(Entity("LWPOLYLINE",it+listOf(70 to closed)))};poly=null}
            else if(type in setOf("LINE","LWPOLYLINE","CIRCLE","ARC","POINT","TEXT","MTEXT"))entities.add(Entity(type,values.toList()))
            values=mutableListOf()
        }
        var unsupported=0;var pairs=0
        file.bufferedReader(Charsets.UTF_8).use{r->while(true){val line=r.readLine()?:break;val value=r.readLine()?:break;require(++pairs<=700000){"DXF quá phức tạp"};val code=line.trim().toIntOrNull()?:continue;val v=value.trim()
            if(code==0){if(inEntities){finish();if(type !in setOf("","LINE","LWPOLYLINE","CIRCLE","ARC","POINT","TEXT","MTEXT","POLYLINE","VERTEX","SEQEND"))unsupported++};type=v.uppercase();if(type=="SECTION"){section=true;inEntities=false};if(type=="ENDSEC"){inEntities=false;section=false};continue}
            if(section&&code==2){inEntities=v.equals("ENTITIES",true);section=false;type="";continue};if(inEntities)values.add(code to v)
        };if(inEntities)finish()}
        require(entities.isNotEmpty()){ "Không có hình học DXF ASCII hỗ trợ" }
        var minX=Double.POSITIVE_INFINITY;var minY=minX;var maxX=Double.NEGATIVE_INFINITY;var maxY=maxX
        fun bound(x:Double,y:Double){if(!x.isFinite()||!y.isFinite())return;minX=min(minX,x);minY=min(minY,y);maxX=max(maxX,x);maxY=max(maxY,y)}
        for(e in entities){val x=e.n(10);val y=e.n(20);when(e.type){"LINE"->{bound(x,y);bound(e.n(11),e.n(21))};"CIRCLE","ARC"->{val r=abs(e.n(40));bound(x-r,y-r);bound(x+r,y+r)};"LWPOLYLINE"->e.pts().forEach{bound(it.first,it.second)};else->bound(x,y)}}
        require(minX.isFinite()&&maxX.isFinite());val ww=max(1e-6,maxX-minX);val hh=max(1e-6,maxY-minY);val margin=maxEdge/60.0;val scale=(maxEdge-2*margin)/max(ww,hh)
        val width=max(1,(ww*scale+2*margin).toInt());val height=max(1,(hh*scale+2*margin).toInt());val b=Bitmap.createBitmap(width,height,Bitmap.Config.ARGB_8888);val c=Canvas(b);c.drawColor(Color.WHITE)
        val p=Paint(Paint.ANTI_ALIAS_FLAG).apply{color=Color.BLACK;strokeWidth=1.5f;style=Paint.Style.STROKE}
        fun x(v: Double): Float = ((v - minX) * scale + margin).toFloat()
        fun y(v: Double): Float = ((maxY - v) * scale + margin).toFloat()
        for(e in entities){val xx=e.n(10);val yy=e.n(20);when(e.type){
            "LINE"->c.drawLine(x(xx),y(yy),x(e.n(11)),y(e.n(21)),p)
            "LWPOLYLINE"->{val pts=e.pts();if(pts.isNotEmpty()){val path=Path();path.moveTo(x(pts[0].first),y(pts[0].second));pts.drop(1).forEach{path.lineTo(x(it.first),y(it.second))};if((e.n(70).toInt() and 1)!=0)path.close();c.drawPath(path,p)}}
            "CIRCLE","ARC"->{val r=abs(e.n(40));val rect=RectF(x(xx-r),y(yy+r),x(xx+r),y(yy-r));if(e.type=="CIRCLE")c.drawOval(rect,p)else{val a=e.n(50);var delta=(e.n(51)-a)%360;if(delta<0)delta+=360;c.drawArc(rect,-a.toFloat(),-delta.toFloat(),false,p)}}
            "POINT"->c.drawCircle(x(xx),y(yy),2f,p)
            "TEXT","MTEXT"->{p.style=Paint.Style.FILL;p.textSize=(abs(e.n(40,2.5))*scale).toFloat().coerceIn(8f,80f);c.save();c.rotate(-e.n(50).toFloat(),x(xx),y(yy));c.drawText(e.s(1).replace("\\P"," ").take(300),x(xx),y(yy),p);c.restore();p.style=Paint.Style.STROKE}
        }}
        if(unsupported>0){p.style=Paint.Style.FILL;p.color=Color.rgb(160,40,20);p.textSize=12f;c.drawText("DXF preview: unsupported entities omitted",5f,height-5f,p)}
        return b
    }
}
