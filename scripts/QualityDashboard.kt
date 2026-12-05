package com.growhome.sitecam_flutter

import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone
import java.util.Calendar

/** Read-only snapshot of current issues, not a reconstruction of historical states. */
object QualityDashboard {
    private const val DAY = 86400000L
    private fun day(value: Any?): Long? {
        val s = value?.toString()?.substringBefore('T') ?: return null
        if (!s.matches(Regex("\\d{4}-\\d{2}-\\d{2}"))) return null
        val f = SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { isLenient=false; timeZone=TimeZone.getTimeZone("UTC") }
        return try { f.parse(s)?.time?.div(DAY) } catch (_: Exception) { null }
    }
    private fun iso(d: Long): String = SimpleDateFormat("yyyy-MM-dd",Locale.US).apply { timeZone=TimeZone.getTimeZone("UTC") }.format(java.util.Date(d*DAY))
    private fun text(v: Any?) = v?.toString()?.trim().orEmpty()
    @Suppress("UNCHECKED_CAST") private fun maps(v: Any?): List<Map<String,Any?>> = (v as? List<*>)?.filterIsInstance<Map<String,Any?>>() ?: emptyList()
    private fun severity(p: Map<String,Any?>): String = text(p["quickSeverityCode"]).takeIf { it in listOf("A","B","C","D") } ?: when(p["severity"]){"low"->"A";"high"->"C";"critical"->"D";else->"B"}
    private data class Issue(val drawing:String,val drawingId:String,val pinId:String,val code:String,val note:String,val team:String,val level:String,val repeats:Int,val found:Long?,val due:Long?,val completed:Long?,val resolved:Boolean) {
        fun overdue(today:Long)=!resolved && due!=null && due<today
        fun soon(today:Long)=!resolved && due!=null && due in today..today+3
        fun compliant(today:Long)=due!=null && if(resolved) completed!=null && completed<=due && completed<=today else due>=today
        fun uncertain(today:Long)=due==null || (resolved && (completed==null || completed>today))
        fun row(today:Long)=mapOf("drawing" to drawing,"drawingId" to drawingId,"pinId" to pinId,"code" to code,"note" to note,"team" to team,"level" to level,"repeats" to repeats,"found" to found?.let(::iso),"due" to due?.let(::iso),"resolved" to resolved,"overdue" to overdue(today),"soon" to soon(today),"uncertain" to uncertain(today))
    }
    private fun summary(list:List<Issue>,today:Long):Map<String,Any?> {
        val n=list.size;val fixed=list.count{it.resolved};val overdue=list.count{it.overdue(today)};val repeat=list.count{it.repeats>1};val compliant=list.count{it.compliant(today)};val uncertain=list.count{it.uncertain(today)}
        // 50% closure, 30% demonstrated deadline compliance, 20% no recurrence.
        // Unknown dates receive no deadline credit; no score for empty data.
        val score=if(n==0)null else (50.0*fixed+30.0*compliant+20.0*(n-repeat))/n
        return mapOf("total" to n,"resolved" to fixed,"open" to n-fixed,"overdue" to overdue,"soon" to list.count{it.soon(today)},"repeat" to repeat,"uncertain" to uncertain,"compliant" to compliant,"rate" to if(n==0)null else 100.0*fixed/n,"score" to score,"levels" to listOf("A","B","C","D").associateWith{level->list.count{it.level==level}})
    }
    fun calculate(project:Map<String,Any?>,jobs:List<Map<String,Any?>>,todayRaw:String,period:String,drawingFilter:String,teamFilter:String?):Map<String,Any?> {
        val today=day(todayRaw)?:error("Invalid dashboard date")
        val calendar=Calendar.getInstance(TimeZone.getTimeZone("UTC"),Locale.US).apply{timeInMillis=today*DAY}
        val start=when(period){"day"->today;"week"->today-(calendar.get(Calendar.DAY_OF_WEEK)+5)%7;"month"->today-calendar.get(Calendar.DAY_OF_MONTH)+1;"all"->null;else->error("Invalid period")}
        val projectId=text(project["id"])
        val evidence=jobs.asSequence().filter{text(it["projectId"])==projectId && it["state"] in listOf("saved","local") && text(it["path"]).isNotEmpty() && text(it["pinId"]).isNotEmpty()}.map{text(it["drawingId"]) to text(it["pinId"])}.toHashSet()
        val seen=HashSet<Pair<String,String>>();val all=ArrayList<Issue>();var excluded=0
        for(d in maps(project["drawings"])){
            val did=text(d["id"]);if(did.isEmpty() || (drawingFilter.isNotEmpty()&&did!=drawingFilter))continue
            for((i,p) in maps(d["pins"]).withIndex()){
                val id=text(p["id"]);if(id.isEmpty()||!seen.add(did to id))continue
                val note=text(p["note"]);val resolved=p["resolved"]==true
                if(note.isEmpty()&&!resolved&&(did to id) !in evidence){excluded++;continue}
                val team=text(p["team"]).ifEmpty{text(p["contractor"])}
                val raw=p["repeats"];val repeats=when(raw){is Number->raw.toInt();else->text(raw).toIntOrNull()?:1}.coerceAtLeast(1)
                all.add(Issue(text(d["name"]),did,id,text(p["code"]).ifEmpty{(i+1).toString()},note,team,severity(p),repeats,day(p["foundAt"]),day(p["deadline"]),day(p["resolvedAt"]),resolved))
            }
        }
        val teams=all.map{it.team}.distinct().sortedWith(compareBy<String>{it.isEmpty()}.thenBy{it.lowercase(Locale.ROOT)})
        val scope=all.filter{teamFilter==null||it.team==teamFilter}
        val filtered=scope.filter{start==null||(it.found!=null&&it.found in start..today)}
        val rows=filtered.groupBy{it.team}.map{(team,list)->summary(list,today)+mapOf("team" to team)}.sortedWith(compareBy<Map<String,Any?>>{text(it["team"]).isEmpty()}.thenByDescending{it["score"] as? Double ?: -1.0}.thenByDescending{it["total"] as Int}.thenBy{text(it["team"]).lowercase(Locale.ROOT)})
        // Activity counts are separate from cohort totals, no claims about historical open states.
        val trendStart=start?:today-6
        val trend=(trendStart..today).map{d->mapOf("date" to iso(d),"new" to scope.count{it.found==d},"resolved" to scope.count{it.resolved&&it.completed==d})}
        val issues=filtered.sortedWith(compareByDescending<Issue>{it.overdue(today)}.thenByDescending{it.soon(today)}.thenByDescending{it.level}.thenBy{it.due?:Long.MAX_VALUE}.thenBy{it.drawing}.thenBy{it.code}).map{it.row(today)}
        return summary(filtered,today)+mapOf("teams" to teams,"rows" to rows,"issues" to issues,"excluded" to excluded,"unknownFound" to scope.count{it.found==null},"today" to iso(today),"start" to start?.let(::iso),"period" to period,"trend" to trend)
    }
}
