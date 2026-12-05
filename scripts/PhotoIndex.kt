package com.growhome.sitecam_flutter

/** In-memory projection of the durable journal. No filesystem IO here. */
internal class PhotoIndex {
    private val rows = LinkedHashMap<String, Map<String, Any?>>()
    private val byProject = HashMap<String, MutableSet<String>>()
    private val byDrawing = HashMap<String, MutableSet<String>>()
    private val byPin = HashMap<String, MutableSet<String>>()
    private fun membership(index: MutableMap<String, MutableSet<String>>, field: String, id: String, old: Map<String, Any?>?, next: Map<String, Any?>) {
        val a=old?.get(field) as? String;val b=next[field] as? String
        if(a==b)return
        if(a!=null)index[a]?.let{it.remove(id);if(it.isEmpty())index.remove(a)}
        if(b!=null)index.getOrPut(b){LinkedHashSet()}.add(id)
    }
    private var pending = 0
    private var errors = 0
    private var completed = 0
    private var maxCount = 0
    private var latest: Map<String, Any?>? = null
    private var revision = 0L
    private fun timestamp(row: Map<String, Any?>?) = (row?.get("createdMs") as? Number)?.toLong() ?: 0L
    private fun adjust(row: Map<String, Any?>?, delta: Int) {
        when (row?.get("state")) {
            "pending", "staging" -> pending += delta
            "error" -> errors += delta
            "saved", "local" -> completed += delta
        }
    }
    @Synchronized fun put(row: Map<String, Any?>) {
        val id = row["id"] as String
        val copy = row.toMap()
        val old=rows.put(id,copy)
        membership(byProject,"projectId",id,old,copy)
        membership(byDrawing,"drawingId",id,old,copy)
        membership(byPin,"pinId",id,old,copy)
        adjust(old, -1)
        adjust(copy, 1)
        maxCount = maxOf(maxCount, ((copy["captureSequence"] ?: copy["count"]) as? Number)?.toInt() ?: 0)
        if (latest?.get("id") == id || latest == null || timestamp(copy) >= timestamp(latest)) latest = copy
        revision++
    }
    @Synchronized fun pendingCount() = pending
    @Synchronized fun summary(): Map<String, Any?> = mapOf(
        "revision" to revision, "pending" to pending, "errors" to errors,
        "completed" to completed, "maxCount" to maxCount, "latest" to latest)
    @Synchronized fun list(projectId: String?, drawingId: String?, pinId: String?): List<Map<String, Any?>> {
        val filters=mutableListOf<Set<String>>()
        if(projectId!=null)filters.add(byProject[projectId]?:emptySet())
        if(drawingId!=null)filters.add(byDrawing[drawingId]?:emptySet())
        if(pinId!=null)filters.add(byPin[pinId]?:emptySet())
        val candidates=filters.minByOrNull{it.size}?:rows.keys
        return candidates.asSequence().filter{id->filters.all{id in it}}.mapNotNull{rows[it]}
            .sortedByDescending{timestamp(it)}.toList()
    }
    @Synchronized fun metrics(quality:String?,capturePolicy:String?=null): Map<String,Any?> {
        val recent=rows.values.asSequence().filter{it["state"] in listOf("saved","local") && it["captureMs"] is Number && (quality==null||it["quality"]==quality) && (capturePolicy==null||it["capturePolicy"]==capturePolicy)}.sortedByDescending{timestamp(it)}.take(20).toList()
        fun quantile(key:String,q:Double):Long? {
            val values=recent.mapNotNull{(it[key] as? Number)?.toLong()}.sorted()
            if(values.isEmpty())return null
            return values[(kotlin.math.ceil(q*values.size).toInt()-1).coerceIn(0,values.lastIndex)]
        }
        return mapOf("samples" to recent.size,"captureP50" to quantile("captureMs",.5),"captureP90" to quantile("captureMs",.9),"stageP50" to quantile("stageMs",.5),"processP50" to quantile("processMs",.5))
    }
}
