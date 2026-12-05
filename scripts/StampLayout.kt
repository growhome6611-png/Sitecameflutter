package com.growhome.sitecam_flutter

/** Normalized anchors within available image space, independent of orientation. */
object StampLayout {
    fun number(value: Double, fallback: Float, lo: Float, hi: Float): Float = if(value.isFinite()) value.coerceIn(lo.toDouble(),hi.toDouble()).toFloat() else fallback
    fun anchor(start:Float, end:Float, ratio:Float):Float = start + (end-start).coerceAtLeast(0f)*ratio.coerceIn(0f,1f)
    private val colors = intArrayOf(0x204b89,0x222222,0x176b49,0xa12d28,0xa36516)
    fun color(index:Int,opacity:Float):Int = ( (opacity.coerceIn(0f,1f)*255f).toInt() shl 24) or colors.getOrElse(index){colors[0]}
    fun validLogo(id:String):Boolean = id.matches(Regex("[a-f0-9]{64}"))
}
