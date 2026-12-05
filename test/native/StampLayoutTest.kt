package com.growhome.sitecam_flutter
import kotlin.math.abs
fun main(){
    check(StampLayout.number(Double.NaN,.5f,0f,1f)==.5f)
    check(StampLayout.number(Double.POSITIVE_INFINITY,.5f,0f,1f)==.5f)
    check(StampLayout.number(-1.0,.5f,0f,1f)==0f)
    check(StampLayout.number(2.0,.5f,0f,1f)==1f)
    check(StampLayout.color(0,1f)==0xff204b89.toInt())
    check(StampLayout.color(0,0f)==0x204b89)
    check(StampLayout.color(1,.5f)==0x7f222222)
    check(StampLayout.color(8,1f)==StampLayout.color(0,1f))
    check(StampLayout.validLogo("a".repeat(64)))
    check(!StampLayout.validLogo("../a.png"))
    check(!StampLayout.validLogo("A".repeat(64)))
    var n=0
    for(w in listOf(320f,720f,1280f,1920f,3840f))for(h in listOf(w*.5625f,w*.75f,w*1.333f,w*1.777f))for(scale in listOf(.7f,1f,1.2f))for(logo in listOf(.6f,1f,1.5f))for(text in listOf(.75f,1f,1.3f))for(lines in 0..3)for(i in 0..10){
        val p=w*.018f;val block=w*.09f*scale*logo+w/28f*scale*text*1.34f*lines+p*2
        val y=StampLayout.anchor(p,h-block,i/10f)
        check(y>=p-.001f && y+block<=h+.002f)
        val x=w*.42f*i/10f
        check(x>=0f&&x+w*.58f<=w+.001f)
        n++
    }
    check(abs(StampLayout.anchor(10f,100f,.5f)-55f)<.001f)
    println("StampLayout: $n portrait/landscape anchor cases plus bounds, color and logo ID checks passed")
}
