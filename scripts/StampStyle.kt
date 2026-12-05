package com.growhome.sitecam_flutter

/** Immutable capture-time preferences. Missing fields preserve the V7.14 appearance. */
object StampStyle {
    const val ALL = 127
    const val LOGO = 1
    const val PROJECT = 2
    const val LOCATION = 4
    const val SUPERVISOR = 8
    const val TIME = 16
    const val COUNT = 32
    const val MAP = 64
    fun mask(value: Int): Int = if (value in 0..ALL) value else ALL
    fun scale(value: Int): Float = value.coerceIn(70, 120) / 100f
    fun has(mask: Int, bit: Int): Boolean = mask and bit != 0
    fun language(value: String): String = if (value in listOf("vi", "zh", "en", "ja", "ko")) value else "vi"
    fun labels(lang: String): List<String> = when(language(lang)) {
        "zh" -> listOf("工程项目", "施工区域", "监督人员", "拍摄时间")
        "en" -> listOf("PROJECT", "Work area", "Supervisor", "Capture time")
        "ja" -> listOf("工事名", "施工区域", "監督者", "撮影日時")
        "ko" -> listOf("현장명", "시공 구역", "감독자", "촬영 시간")
        else -> listOf("CÔNG TRÌNH", "Khu vực thi công", "Người giám sát", "Thời gian chụp")
    }
}
