package com.sunny.clean_tide

import android.content.Context
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * 桌面卡片的数据：由 Flutter 推过来存进原生自己的 SharedPreferences，
 * 后台定时刷新时直接读，不依赖 App 有没有打开。
 */
data class WidgetData(
    val temp: Double,
    val code: Int,
    val isDay: Boolean,
    val feels: Double,
    val humidity: Int,
    val tMin: Double,
    val tMax: Double,
    val weatherText: String,
    val place: String,
    val lat: Double,
    val lon: Double,
    val sticker: String,
    val scale: Double,
    val dx: Double,
    val dy: Double,
    val themeColor: Int,
    val updated: Long,
    // 2026-11-12：桌面卡片底色「无底色透明」开关（老板在整体底色页里选）。
    val transparent: Boolean = true,
    // 2026-11-12：App 用选中皮肤渲好的天气图标 PNG 路径；非空时卡片直接贴图，
    // 这样卡片天气图标和 App 内那套皮肤 100% 一致（空则回退内置画法）。
    val iconPath: String = "",
    // 2026-11-13：插图动图帧路径列表（内置 assets 路径或自定义目录里的 png）。
    // 非空且 >1 张时卡片按帧轮播；静态插图只放 1 张或留空（用 sticker 单图）。
    val stickerFrames: List<String> = emptyList(),
    // 2026-11-13：插图左右反转（水平镜像）。
    val flip: Boolean = false,
) {
    companion object {
        fun defaults() = WidgetData(
            temp = 17.0, code = 0, isDay = true, feels = 13.0,
            humidity = 25, tMin = 2.0, tMax = 17.0,
            weatherText = "晴", place = "烟台开发区",
            lat = 37.56, lon = 121.25,
            sticker = "", scale = 1.0, dx = 0.0, dy = 0.0,
            themeColor = 0xFF2F6F8F.toInt(), updated = 0L,
            transparent = true, iconPath = "", stickerFrames = emptyList(), flip = false,
        )
    }
}

object WidgetStore {
    private const val PREF = "clean_tide_widget"

    private fun sp(c: Context) = c.getSharedPreferences(PREF, Context.MODE_PRIVATE)

    fun load(c: Context): WidgetData {
        val p = sp(c)
        val d = WidgetData.defaults()
        return d.copy(
            temp = p.getFloat("temp", d.temp.toFloat()).toDouble(),
            code = p.getInt("code", d.code),
            isDay = p.getBoolean("isDay", d.isDay),
            feels = p.getFloat("feels", d.feels.toFloat()).toDouble(),
            humidity = p.getInt("humidity", d.humidity),
            tMin = p.getFloat("tMin", d.tMin.toFloat()).toDouble(),
            tMax = p.getFloat("tMax", d.tMax.toFloat()).toDouble(),
            weatherText = p.getString("weatherText", d.weatherText) ?: d.weatherText,
            place = p.getString("place", d.place) ?: d.place,
            lat = p.getFloat("lat", d.lat.toFloat()).toDouble(),
            lon = p.getFloat("lon", d.lon.toFloat()).toDouble(),
            sticker = p.getString("sticker", d.sticker) ?: d.sticker,
            scale = p.getFloat("scale", d.scale.toFloat()).toDouble(),
            dx = p.getFloat("dx", d.dx.toFloat()).toDouble(),
            dy = p.getFloat("dy", d.dy.toFloat()).toDouble(),
            themeColor = p.getInt("themeColor", d.themeColor),
            updated = p.getLong("updated", d.updated),
            transparent = p.getBoolean("transparent", d.transparent),
            iconPath = p.getString("iconPath", d.iconPath) ?: d.iconPath,
            stickerFrames = readFrames(p.getString("stickerFrames", "") ?: ""),
            flip = p.getBoolean("flip", d.flip),
        )
    }

    private fun readFrames(s: String): List<String> {
        if (s.isEmpty()) return emptyList()
        val out = ArrayList<String>()
        try {
            val a = org.json.JSONArray(s)
            for (i in 0 until a.length()) out.add(a.getString(i))
        } catch (_: Throwable) {
        }
        return out
    }

    private fun writeFrames(list: List<String>): String {
        return try {
            val a = org.json.JSONArray()
            for (p in list) a.put(p)
            a.toString()
        } catch (_: Throwable) {
            ""
        }
    }

    fun save(c: Context, d: WidgetData) {
        sp(c).edit().apply {
            putFloat("temp", d.temp.toFloat())
            putInt("code", d.code)
            putBoolean("isDay", d.isDay)
            putFloat("feels", d.feels.toFloat())
            putInt("humidity", d.humidity)
            putFloat("tMin", d.tMin.toFloat())
            putFloat("tMax", d.tMax.toFloat())
            putString("weatherText", d.weatherText)
            putString("place", d.place)
            putFloat("lat", d.lat.toFloat())
            putFloat("lon", d.lon.toFloat())
            putString("sticker", d.sticker)
            putFloat("scale", d.scale.toFloat())
            putFloat("dx", d.dx.toFloat())
            putFloat("dy", d.dy.toFloat())
            putInt("themeColor", d.themeColor)
            putLong("updated", d.updated)
            putBoolean("transparent", d.transparent)
            putString("iconPath", d.iconPath)
            putString("stickerFrames", writeFrames(d.stickerFrames))
            putBoolean("flip", d.flip)
        }.apply()
    }

    /** Flutter MethodChannel 推来的 Map → 数据类；缺失字段沿用上次的值。 */
    fun fromMap(c: Context, m: Map<*, *>): WidgetData {
        val o = load(c)
        fun n(k: String, def: Double) = (m[k] as? Number)?.toDouble() ?: def
        fun i(k: String, def: Int) = (m[k] as? Number)?.toInt() ?: def
        fun s(k: String, def: String) = m[k] as? String ?: def
        val dayRaw = m["isDay"]
        val day = when (dayRaw) {
            is Boolean -> dayRaw
            is Number -> dayRaw.toInt() == 1
            else -> o.isDay
        }
        val tpRaw = m["transparent"]
        val tp = when (tpRaw) {
            is Boolean -> tpRaw
            is Number -> tpRaw.toInt() != 0
            else -> o.transparent
        }
        val flipRaw = m["flip"]
        val flip = when (flipRaw) {
            is Boolean -> flipRaw
            is Number -> flipRaw.toInt() != 0
            else -> o.flip
        }
        return o.copy(
            temp = n("temp", o.temp),
            code = i("code", o.code),
            isDay = day,
            feels = n("feels", o.feels),
            humidity = i("humidity", o.humidity),
            tMin = n("tMin", o.tMin),
            tMax = n("tMax", o.tMax),
            weatherText = s("weatherText", o.weatherText),
            place = s("place", o.place),
            lat = n("lat", o.lat),
            lon = n("lon", o.lon),
            sticker = s("sticker", o.sticker),
            scale = n("scale", o.scale),
            dx = n("dx", o.dx),
            dy = n("dy", o.dy),
            themeColor = i("themeColor", o.themeColor),
            updated = (m["updated"] as? Number)?.toLong() ?: System.currentTimeMillis(),
            transparent = tp,
            iconPath = s("iconPath", o.iconPath),
            stickerFrames = (m["stickerFrames"] as? List<*>)?.mapNotNull { it as? String }
                ?: o.stickerFrames,
            flip = flip,
        )
    }
}

object WidgetNetwork {
    /** 天气码 → 中文（跟 App 内 weather_code.dart 一致）。 */
    fun textOf(code: Int): String = when {
        code == 0 -> "晴"
        code == 1 -> "大部晴朗"
        code == 2 -> "局部多云"
        code == 3 -> "阴"
        code == 45 || code == 48 -> "有雾"
        code in 51..57 -> "毛毛雨"
        code in 61..65 -> "降雨"
        code == 66 || code == 67 -> "冻雨"
        code in 71..77 -> "降雪"
        code in 80..82 -> "阵雨"
        code == 85 || code == 86 -> "阵雪"
        code == 95 -> "雷雨"
        // 2026-11-27：跟 App 内保持一致，5 字压到 4 字防止胶囊文字溢出
        code == 96 || code == 99 -> "雷雨冰雹"
        else -> "天气不明"
    }

    /**
     * 后台自己拉一次天气（App 没打开也能更新卡片）。
     * 失败返回 null —— 这时保留上次数据，并把「更新时间」标旧，绝不显示假数据。
     */
    // 2026-11-13：同一个天气服务有多条官方线路，国内部分 ROM / 运营商会拦主域名。
    // 实测 historical-forecast-api 稳定 1 秒返回、数据结构与主域名完全一致。
    private val HOSTS = arrayOf(
        "historical-forecast-api.open-meteo.com",
        "api.open-meteo.com",
    )

    fun fetch(d: WidgetData): WidgetData? {
        // 挨个试线路，谁通就用谁；全失败返回 null，保留旧数据并把「更新于」标旧。
        for (host in HOSTS) {
            val r = tryOnce(host, d)
            if (r != null) return r
        }
        return null
    }

    private fun tryOnce(host: String, d: WidgetData): WidgetData? {
        var conn: HttpURLConnection? = null
        try {
            val url = URL(
                "https://$host/v1/forecast" +
                    "?latitude=${d.lat}&longitude=${d.lon}" +
                    "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day" +
                    "&hourly=weather_code,precipitation_probability" +
                    "&daily=temperature_2m_max,temperature_2m_min,weather_code" +
                    "&timezone=auto&forecast_days=2"
            )
            conn = (url.openConnection() as HttpURLConnection).apply {
                connectTimeout = 8_000
                readTimeout = 8_000
                setRequestProperty("User-Agent", "CleanTide/1.1.32")
            }
            if (conn.responseCode != 200) return null
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            val j = JSONObject(body)
            val cur = j.optJSONObject("current") ?: return null
            val daily = j.optJSONObject("daily")
            var code = cur.optInt("weather_code", d.code)
            val day = cur.optInt("is_day", if (d.isDay) 1 else 0) == 1

            // 2026-11-18：接口偶发「current 说晴、同一时刻 hourly 是毛毛雨且降水概率100%」，
            // 桌面卡片就显示成晴天图标，跟实际下雨矛盾。用当前小时逐小时 code + 降水概率校验：
            // 当前报晴/少云(<=3)但该时段 code>=51 或降水概率>=40% → 采用逐小时 code。
            if (code <= 3) {
                val hourly = j.optJSONObject("hourly")
                val times = hourly?.optJSONArray("time")
                val codes = hourly?.optJSONArray("weather_code")
                val pops = hourly?.optJSONArray("precipitation_probability")
                val curTime = cur.optString("time", "")
                if (times != null && codes != null && curTime.length >= 13) {
                    val hourPrefix = curTime.substring(0, 13) // yyyy-MM-dd'T'HH
                    for (i in 0 until minOf(times.length(), codes.length())) {
                        if (times.optString(i, "").startsWith(hourPrefix)) {
                            val hc = codes.optInt(i, code)
                            val pop = pops?.optInt(i, 0) ?: 0
                            if (hc >= 51 || pop >= 40) code = if (hc >= 51) hc else 61
                            break
                        }
                    }
                }
            }
            val maxArr = daily?.optJSONArray("temperature_2m_max")
            val minArr = daily?.optJSONArray("temperature_2m_min")
            return d.copy(
                temp = cur.optDouble("temperature_2m", d.temp),
                feels = cur.optDouble("apparent_temperature", d.feels),
                humidity = cur.optInt("relative_humidity_2m", d.humidity),
                code = code,
                isDay = day,
                weatherText = textOf(code),
                tMax = maxArr?.optDouble(0, d.tMax) ?: d.tMax,
                tMin = minArr?.optDouble(0, d.tMin) ?: d.tMin,
                updated = System.currentTimeMillis(),
            )
        } catch (_: Throwable) {
            return null
        } finally {
            try {
                conn?.disconnect()
            } catch (_: Throwable) {
            }
        }
    }
}
