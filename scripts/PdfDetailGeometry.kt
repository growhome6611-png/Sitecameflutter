package com.growhome.sitecam_flutter

import kotlin.math.*

/** Bound allocation independently of PDF page size and client input. */
internal data class PdfDetailGeometry(val width:Int,val height:Int,val sx:Float,val sy:Float,val tx:Float,val ty:Float) {
    companion object {
        fun calculate(pageWidth:Int,pageHeight:Int,left:Double,top:Double,right:Double,bottom:Double,requestedEdge:Int):PdfDetailGeometry {
            require(pageWidth>0&&pageHeight>0)
            require(listOf(left,top,right,bottom).all{it.isFinite()})
            require(left>=0&&top>=0&&right<=1&&bottom<=1&&right-left>=0.00001&&bottom-top>=0.00001)
            val regionWidth=(right-left)*pageWidth
            val regionHeight=(bottom-top)*pageHeight
            val edge=requestedEdge.coerceIn(128,2560).toDouble()
            val scale=min(edge/max(regionWidth,regionHeight),sqrt(3_000_000.0/(regionWidth*regionHeight)))
            val w=floor(regionWidth*scale).toInt().coerceAtLeast(1)
            val h=floor(regionHeight*scale).toInt().coerceAtLeast(1)
            val sx=w/regionWidth;val sy=h/regionHeight
            return PdfDetailGeometry(w,h,sx.toFloat(),sy.toFloat(),(-left*pageWidth*sx).toFloat(),(-top*pageHeight*sy).toFloat())
        }
    }
}
