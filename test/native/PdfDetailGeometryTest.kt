package com.growhome.sitecam_flutter

import kotlin.math.abs

fun main(){
    var checks=0
    fun checkRegion(pw:Int,ph:Int,l:Double,t:Double,r:Double,b:Double,edge:Int){
        val g=PdfDetailGeometry.calculate(pw,ph,l,t,r,b,edge)
        check(g.width in 1..2560&&g.height in 1..2560)
        check(g.width.toLong()*g.height<=3_000_000)
        fun near(v:Double,target:Double){check(abs(v-target)<.1){"$v != $target"}}
        near(l*pw*g.sx+g.tx,0.0);near(t*ph*g.sy+g.ty,0.0)
        near(r*pw*g.sx+g.tx,g.width.toDouble());near(b*ph*g.sy+g.ty,g.height.toDouble())
        checks++
    }
    checkRegion(3370,2384,0.0,0.0,1.0,1.0,2560)
    checkRegion(2384,3370,.125,.25,.375,.55,2200)
    checkRegion(3370,2384,.8,.7,1.0,1.0,2560)
    checkRegion(100000,100000,.499,.499,.501,.501,Int.MAX_VALUE)
    checkRegion(100,100,0.0,0.0,.00002,1.0,2560)
    checkRegion(100,100,0.0,0.0,1.0,1.0,0)
    val bad=listOf(doubleArrayOf(-.1,0.0,1.0,1.0),doubleArrayOf(0.0,0.0,1.01,1.0),doubleArrayOf(.5,0.0,.5,1.0),doubleArrayOf(0.0,Double.NaN,1.0,1.0),doubleArrayOf(.9,.9,.1,.1))
    for(v in bad){check(runCatching{PdfDetailGeometry.calculate(100,100,v[0],v[1],v[2],v[3],2000)}.isFailure);checks++}
    check(runCatching{PdfDetailGeometry.calculate(0,100,0.0,0.0,1.0,1.0,2000)}.isFailure);checks++
    val random=java.util.Random(42)
    repeat(1000){val l=random.nextDouble()*.85;val t=random.nextDouble()*.85;val r=l+.001+random.nextDouble()*(.999-l);val b=t+.001+random.nextDouble()*(.999-t);checkRegion(100+random.nextInt(5000),100+random.nextInt(5000),l,t,r,b,128+random.nextInt(5000))}
    println("$checks PDF detail geometry cases passed")
}
