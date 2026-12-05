package com.growhome.sitecam_flutter

fun main(){
    fun pin(id:String,team:String="Alpha",found:String?="2026-12-05",due:String?="2026-12-06",fixed:Boolean=false,completed:String?=null,repeats:Int=1,note:String="Defect",level:String="B")=mapOf("id" to id,"team" to team,"note" to note,"foundAt" to found,"deadline" to due,"resolved" to fixed,"resolvedAt" to completed,"repeats" to repeats,"quickSeverityCode" to level)
    val pins=listOf(pin("1",due="2026-12-04",repeats=2,level="D"),pin("2",fixed=true,completed="2026-12-05",due="2026-12-05"),pin("3",due="2026-12-05"),pin("4",team="Beta",found="2026-11-30",due="2026-12-08"),pin("5",team="Beta",found="2026-11-29",due="2026-12-09",fixed=true,completed="2026-12-05"),pin("6",team="",found=null,due="2026-02-30"),pin("7",note=""),pin("8",note=""),pin("9",fixed=true,completed=null),pin("10",fixed=true,completed="2026-12-05",due="2026-12-04"),pin("1"))
    val drawing=mapOf("id" to "d1","name" to "Plan", "pins" to pins)
    val second=mapOf("id" to "d2","name" to "Plan 2","pins" to listOf(pin("1",team="Gamma")))
    val project=mapOf("id" to "P","drawings" to listOf(drawing,second))
    fun job(id:String,d:String="d1",p:String="P",state:String="saved")=mapOf("projectId" to p,"drawingId" to d,"pinId" to id,"state" to state,"path" to "file")
    val jobs=listOf(job("8"),job("8"),job("7",p="other"),job("7",state="error"),job("7",d="d2"))
    fun calc(period:String="all",drawingId:String="",team:String?=null)=QualityDashboard.calculate(project,jobs,"2026-12-05",period,drawingId,team)
    val a=calc();check(a["total"]==10);check(a["resolved"]==4);check(a["open"]==6);check(a["overdue"]==1);check(a["soon"]==4);check(a["repeat"]==1);check(a["uncertain"]==2);check(a["excluded"]==1);check(a["unknownFound"]==1);check(a["compliant"]==6)
    check(a["rate"]==40.0);check(a["score"]==56.0)
    check(calc("day")["total"]==7);check(calc("week")["total"]==8);check(calc("month")["total"]==7)
    check(calc(drawingId="d2")["total"]==1);check(calc(team="")["total"]==1);check(calc(team="missing")["score"]==null)
    val week=calc("week");check(week["start"]=="2026-11-30")
    @Suppress("UNCHECKED_CAST") val trend=week["trend"] as List<Map<String,Any?>>;check(trend.last()["resolved"]==3);check(trend.last()["new"]==7)
    @Suppress("UNCHECKED_CAST") val issues=a["issues"] as List<Map<String,Any?>>;check(issues.first()["pinId"]=="1");check(issues.first()["overdue"]==true)
    @Suppress("UNCHECKED_CAST") val rows=a["rows"] as List<Map<String,Any?>>;check(rows.last()["team"]=="");check(rows.sumOf{it["total"] as Int}==10)
    check(QualityDashboard.calculate(mapOf("id" to "P"),emptyList(),"2026-12-05","all","",null)["total"]==0)
    val many=mapOf("id" to "P","drawings" to listOf(mapOf("id" to "big","pins" to (1..10000).map{pin("$it",team="Team${it%50}")})))
    val big=QualityDashboard.calculate(many,emptyList(),"2026-12-05","month","",null);check(big["total"]==10000);check((big["rows"] as List<*>).size==50);check(big["soon"]==10000)
    println("PASS: issue dedup, empty pins, photo evidence, date/period filters, compliance, score, trend, unassigned and 10000 issues")
}
