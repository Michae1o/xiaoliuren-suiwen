package com.xlr.k.widget

import android.content.Context
import org.json.JSONObject

/**
 * 宋代实测二十八宿星表加载器（复用 assets/huiguan-atlas/song-1052.json，CC BY-SA 4.0）。
 */
internal object WidgetSongAtlas {
    data class Star(val x: Double, val y: Double, val mag: Double)
    data class Mansion(
        val name: String,
        val anchorHip: Int,
        val boundaryRa: Double,
        val labelX: Double,
        val labelY: Double,
    )

    data class Chart(
        val thetaRaOffset: Double,
        val stars: Map<Int, Star>,
        val mansions: List<Mansion>,
        val mansionEdges: List<Pair<Int, Int>>,
        val mansionStars: List<Int>,
        val anchorHips: Set<Int>,
        val dipperLines: List<List<Int>>,
        val dipperStars: List<Int>,
    )

    @Volatile
    private var cached: Chart? = null

    fun load(ctx: Context): Chart {
        cached?.let { return it }
        synchronized(this) {
            cached?.let { return it }
            val parsed = parse(ctx)
            cached = parsed
            return parsed
        }
    }

    private fun parse(ctx: Context): Chart {
        val rawText = runCatching {
            ctx.assets.open("huiguan-atlas/song-1052.json").bufferedReader(Charsets.UTF_8).use { it.readText() }
        }.getOrNull() ?: return emptyChart()

        return runCatching {
            val root = JSONObject(rawText)
            val thetaOffset = root.optJSONObject("projection")?.optDouble("thetaRaOffset", 191.0) ?: 191.0

            val starsObj = root.optJSONObject("stars") ?: JSONObject()
            val starMap = HashMap<Int, Star>(starsObj.length())
            val keys = starsObj.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                val hip = k.toIntOrNull() ?: continue
                val s = starsObj.optJSONObject(k) ?: continue
                starMap[hip] = Star(
                    x = s.optDouble("x", 0.0),
                    y = s.optDouble("y", 0.0),
                    mag = s.optDouble("mag", 5.0),
                )
            }

            val mansionsArr = root.optJSONArray("mansions")
            val mansions = ArrayList<Mansion>()
            val mEdges = ArrayList<Pair<Int, Int>>()
            val mStarSet = HashSet<Int>()
            val anchors = HashSet<Int>()
            if (mansionsArr != null) {
                for (i in 0 until mansionsArr.length()) {
                    val m = mansionsArr.optJSONObject(i) ?: continue
                    val anchor = m.optInt("anchorHip", -1)
                    if (anchor >= 0) anchors.add(anchor)
                    val label = m.optJSONObject("sectorLabel")
                    mansions.add(
                        Mansion(
                            name = m.optString("name", ""),
                            anchorHip = anchor,
                            boundaryRa = m.optDouble("boundaryRa", 0.0),
                            labelX = label?.optDouble("x", 0.0) ?: 0.0,
                            labelY = label?.optDouble("y", 0.0) ?: 0.0,
                        )
                    )
                    val lines = m.optJSONArray("lines") ?: continue
                    for (j in 0 until lines.length()) {
                        val chain = lines.optJSONArray(j) ?: continue
                        var prev = -1
                        for (k in 0 until chain.length()) {
                            val hip = chain.optInt(k, -1)
                            if (starMap.containsKey(hip)) {
                                mStarSet.add(hip)
                                if (prev >= 0 && starMap.containsKey(prev)) {
                                    mEdges.add(prev to hip)
                                }
                            }
                            prev = hip
                        }
                    }
                }
            }

            val encArr = root.optJSONArray("enclosures")
            val dLines = ArrayList<List<Int>>()
            val dStarSet = HashSet<Int>()
            if (encArr != null) {
                for (i in 0 until encArr.length()) {
                    val enc = encArr.optJSONObject(i) ?: continue
                    if (enc.optString("name") != "北斗") continue
                    val lines = enc.optJSONArray("lines") ?: continue
                    for (j in 0 until lines.length()) {
                        val chain = lines.optJSONArray(j) ?: continue
                        val list = ArrayList<Int>(chain.length())
                        for (k in 0 until chain.length()) {
                            val hip = chain.optInt(k, -1)
                            if (hip >= 0) {
                                list.add(hip)
                                if (starMap.containsKey(hip)) dStarSet.add(hip)
                            }
                        }
                        if (list.isNotEmpty()) dLines.add(list)
                    }
                }
            }

            Chart(
                thetaRaOffset = thetaOffset,
                stars = starMap,
                mansions = mansions,
                mansionEdges = mEdges,
                mansionStars = mStarSet.sorted(),
                anchorHips = anchors,
                dipperLines = dLines,
                dipperStars = dStarSet.sorted(),
            )
        }.getOrElse { emptyChart() }
    }

    private fun emptyChart() = Chart(
        thetaRaOffset = 191.0,
        stars = emptyMap(),
        mansions = emptyList(),
        mansionEdges = emptyList(),
        mansionStars = emptyList(),
        anchorHips = emptySet(),
        dipperLines = emptyList(),
        dipperStars = emptyList(),
    )
}
