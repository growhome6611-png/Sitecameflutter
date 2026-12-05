package com.growhome.sitecam_flutter

fun main(){
    check(StampStyle.mask(-1)==127 && StampStyle.mask(128)==127)
    check(StampStyle.mask(0)==0 && StampStyle.mask(127)==127)
    val bits=listOf(1,2,4,8,16,32,64)
    for(mask in 0..127) for(bit in bits) check(StampStyle.has(mask,bit)==(mask/bit%2==1))
    check(StampStyle.scale(0)==.7f && StampStyle.scale(100)==1f && StampStyle.scale(999)==1.2f)
    check(StampStyle.language("xx")=="vi")
    for(lang in listOf("vi","en","zh","ja","ko")) check(StampStyle.labels(lang).size==4)
    println("StampStyle: all 896 mask-bit cases and scale/language checks passed")
}
