package com.sunny.clean_tide

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * 把天气卡「画」成一张带透明通道的 PNG，交给 RemoteViews 的 ImageView 显示。
 * 安卓桌面卡片不支持 Flutter 直接绘制，所以这里用原生 Canvas 1:1 还原：
 * 蓝色渐变圆角卡 + 大温度 + 天气图标 + 4 个胶囊 + 右下角插图 + 更新时间。
 * 圆角以外完全透明，桌面壁纸能透出来；所有尺寸按宽高比例算，换档位自动重排。
 */
object WidgetArt {

    /**
     * @param pressed 点按反馈：整卡提亮 + 底部「刷新中…」，让用户明确看到「点到了」
     * @param note    底部状态行覆盖文案（如「刷新失败 · 点我重试」）；为空走默认更新时间
     */
    fun render(
        ctx: Context,
        d: WidgetData,
        wPx: Int,
        hPx: Int,
        staleMin: Long,
        frameIndex: Int = 0,
        pressed: Boolean = false,
        note: String? = null,
    ): Bitmap {
        // 2026-11-12 改：直接按卡片在桌面占的真实像素 (wPx×hPx) 画满整张，
        // 不再用 560×320 固定稿 + min 等比居中——那样在宽/窄格子下会被 letterbox
        // 出一大圈空白（老板 11-12 实测：上面和左右空太多）。
        // 现在元素全部按 wPx/hPx 的比例排布：既填满格子，又不拉伸变形（每个元素各按自身比例）。
        // 2026-11-13：按宽高比自适应——宽格横排、窄/高格竖排，任意尺寸都好看、不出现「细长条」。
        val bmp = Bitmap.createBitmap(wPx, hPx, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val w = wPx.toFloat()
        val h = hPx.toFloat()
        val radius = min(w, h) * 0.17f
        val box = RectF(0f, 0f, w, h)
        val aspect = w / h

        c.save()
        c.clipPath(Path().apply { addRoundRect(box, radius, radius, Path.Direction.CW) })

        // 底色（2026-11-12 老板定）：「透明」= 一格底色都不铺，直接透出壁纸；
        // 「跟随整体底色」= 原来跟 App 主题主色走的彩色渐变。
        // 两种模式都只留一圈极淡的玻璃亮边来界定卡片范围，不铺任何实色块。
        if (!d.transparent) {
            val base = d.themeColor
            val grad = LinearGradient(
                0f, 0f, w, h,
                intArrayOf(
                    lerpColor(base, Color.WHITE, 0.14f),
                    base,
                    lerpColor(base, Color.BLACK, 0.10f),
                ),
                floatArrayOf(0f, 0.45f, 1f),
                Shader.TileMode.CLAMP,
            )
            c.drawRoundRect(box, radius, radius, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = grad
                style = Paint.Style.FILL
            })
            val glow = RadialGradient(
                w * 0.84f, h * 0.04f, w * 0.45f,
                intArrayOf(Color.argb(66, 255, 255, 255), Color.argb(0, 255, 255, 255)),
                null, Shader.TileMode.CLAMP,
            )
            c.drawRect(box, Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = glow })
        }
        c.drawRoundRect(
            RectF(1.5f, 1.5f, w - 1.5f, h - 1.5f), radius, radius,
            Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = max(1.5f, min(w, h) * 0.007f)
                color = Color.argb(if (d.transparent) 48 else 88, 255, 255, 255)
            },
        )
        // 透明底时浅色壁纸会把白字吃掉：所有文字统一加深色描边（见 outlinedText）。
        val outlineA = if (d.transparent) 175 else 70

        // 2026-11-12（老板真机反馈）：内容整体往左、往上靠，让左右边距接近、视觉重心偏上。
        // v1.1.22 把温度基线提到 0.265h，结果含「°」整行被左上圆角裁切区切掉一半。
        // v1.1.23：基线降到 0.295h —— 仍比 v1.1.21(0.305) 更靠上（满足「顶部靠上」），
        // 又完整躲开圆角，整行温度（含°）不再被切。
        // v1.1.26：整体底色（彩色卡）模式下温度贴顶太挤；把内容整体下移，使「顶部边距 == 底部边距」
        // （温度顶到卡片顶 ≈ 更新于底到卡片底），上下对称、呼吸感均匀。
        // 2026-11-13：按宽高比自适应——宽格（aspect≥1.0）横排；窄/高格竖排，
        // 内容顶对齐、插图落右下、更新时间贴底，任意尺寸都不出现「细长空条」。
        val wide = aspect >= 1.0
        val pad = w * 0.028f
        val leftW = if (wide) w * 0.56f else w * 0.92f

        // 大温度 17°
        val tempSize = min(h * 0.36f, w * 0.21f)
        val tempPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = tempSize
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.NORMAL)
            setShadowLayer(h * 0.02f, 0f, h * 0.012f, Color.argb(90, 0, 0, 0))
        }
        val tempTxt = "${d.temp.roundToInt()}°"
        val tempBaseline = if (wide) h * 0.34f else h * 0.16f
        outlinedText(c, tempTxt, pad, tempBaseline, tempPaint, outlineA)
        val tempW = tempPaint.measureText(tempTxt)

        // 天气图标：透明底时垫一圈深色柔光，白云/白雾/月牙在浅壁纸上也看得见
        val iconR = min(w, h) * 0.105f
        val iconCx = pad + tempW + iconR * 1.5f
        val iconCy = if (wide) h * 0.23f else h * 0.105f
        if (d.transparent) {
            val halo = RadialGradient(
                iconCx, iconCy, iconR * 1.55f,
                intArrayOf(Color.argb(78, 12, 26, 42), Color.argb(0, 12, 26, 42)),
                null, Shader.TileMode.CLAMP,
            )
            c.drawCircle(iconCx, iconCy, iconR * 1.55f,
                Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = halo })
        }
        // 优先用 App 选中皮肤渲好的 PNG 贴图（与 App 内 100% 一致）；
        // 文件读不到（旧版/后台首次）再回退到内置几何画法。
        val iconBmp = if (d.iconPath.isNotEmpty()) loadIcon(ctx, d.iconPath) else null
        if (iconBmp != null) {
            val dst = RectF(iconCx - iconR, iconCy - iconR, iconCx + iconR, iconCy + iconR)
            c.drawBitmap(
                iconBmp, null, dst,
                Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG),
            )
        } else {
            drawWeather(c, iconCx, iconCy, iconR, d.code, d.isDay)
        }

        // 4 个胶囊，2 列 2 行
        val chips = listOf(
            d.weatherText,
            "体感 ${d.feels.roundToInt()}°",
            "${d.tMin.roundToInt()}° ~ ${d.tMax.roundToInt()}°",
            "湿度 ${d.humidity}%",
        )
        // 2026-11-27 老板反馈：胶囊又有点大、两行贴太紧 → 缩小 + 拉开间距。
        // 文字(chipH*0.42)、描边、投影全部按 chipH 等比联动，改高度即可整体缩放。
        // 宽格 0.18→0.15、窄格 0.135→0.115；行距 0.032/0.026→0.055/0.042；列距 0.018→0.028。
        // 两行底边约 0.795h，离更新时间 0.92h 仍有余量，不挤。
        val chipH = if (wide) h * 0.15f else h * 0.115f
        val gapX = w * 0.028f
        val gapY = if (wide) h * 0.055f else h * 0.042f
        val chipW = (leftW - pad - gapX) / 2f
        val chipTop = if (wide) h * 0.44f else h * 0.32f
        for (i in chips.indices) {
            val x = pad + (i % 2) * (chipW + gapX)
            val y = chipTop + (i / 2) * (chipH + gapY)
            val rect = RectF(x, y, x + chipW, y + chipH)
            // 2026-11-12：改成 App 内同款「透明立体玻璃胶囊」——不铺实底，
            // 靠上亮下透的渐变 + 左上白右下暗的描边 + 投影/厚度做出鼓起的体积。
            drawGlassChip(c, rect, chipH / 2f, chips[i], outlineA)
        }

        // 右下角插图（内置素材走 assets，相册抠图走文件；动图按当前帧取）
        val stickerSrc = if (d.stickerFrames.isNotEmpty()) {
            d.stickerFrames[frameIndex.coerceAtLeast(0) % d.stickerFrames.size]
        } else {
            d.sticker
        }
        val sc = d.scale.toFloat().coerceIn(0.5f, 1.8f)
        val maxW = (if (wide) w * 0.40f else w * 0.46f) * sc
        val maxH = (if (wide) h * 0.72f else h * 0.46f) * sc
        // 按「最终输出像素」取缩略图，放大档位时插图也不会发虚（2x 超采样）。
        var sticker = loadSticker(
            ctx, stickerSrc,
            max(360, (max(maxW, maxH) * 2f).toInt()),
        )
        // 左右反转（水平镜像）：直接翻素材位图，连投影一起翻，方向感自然。
        if (sticker != null && d.flip) {
            val flipped = try {
                val m = Matrix().apply { postScale(-1f, 1f) }
                Bitmap.createBitmap(sticker, 0, 0, sticker.width, sticker.height, m, true)
            } catch (_: Throwable) {
                null
            }
            if (flipped != null) {
                if (flipped !== sticker) sticker.recycle()
                sticker = flipped
            }
        }
        if (sticker != null) {
            val k = min(maxW / sticker.width, maxH / sticker.height)
            val dw = sticker.width * k
            val dh = sticker.height * k
            // 2026-11-13：上下左右跨度拉大（范围 -1.5~1.5，系数同步放大），插图能挪得更远。
            val x = w - dw - w * 0.012f + (d.dx * w * 0.18f).toFloat()
            val y = h - dh - h * 0.02f - (d.dy * h * 0.24f).toFloat()
            val dst = RectF(x, y, x + dw, y + dh)
            // 沿轮廓的软投影：把 RGB 压成黑的剪影，透明区不会被染黑
            val shadowPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
                colorFilter = ColorMatrixColorFilter(ColorMatrix(floatArrayOf(
                    0f, 0f, 0f, 0f, 0f,
                    0f, 0f, 0f, 0f, 0f,
                    0f, 0f, 0f, 0f, 0f,
                    0f, 0f, 0f, 1f, 0f,
                )))
                alpha = 90
            }
            val sh = RectF(dst)
            sh.offset(w * 0.008f, h * 0.018f)
            c.drawBitmap(sticker, null, sh, shadowPaint)
            c.drawBitmap(
                sticker, null, dst,
                Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG),
            )
        }

        // 更新时间：卡住超过 1 小时会变橙，绝不让旧数据悄悄冒充实时
        val timeTxt = when {
            note != null -> note
            pressed -> "刷新中…"
            d.updated <= 0L -> "等待首次更新 · 点我刷新"
            else -> {
                val hhmm = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(d.updated))
                if (staleMin >= 60) "数据较旧 · 更新于 $hhmm · 点我刷新"
                else "更新于 $hhmm · 点我刷新"
            }
        }
        val timePaint = textPaint(
            max(9f, h * 0.056f),
            when {
                note != null -> Color.rgb(255, 150, 96)
                staleMin >= 60 -> Color.rgb(255, 208, 96)
                else -> Color.argb(235, 255, 255, 255)
            },
        )
        // 点按反馈：整卡提亮（白蒙层），所有文字/插图明显变亮 —— 老板要的「明确看到点到了」
        if (pressed) {
            c.drawRoundRect(
                box, radius, radius,
                Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(46, 255, 255, 255) },
            )
        }
        // v1.1.26：更新于/刷新提示整行往右挪，别贴着左边框（之前 pad≈2.8% 太贴左）。
        outlinedText(c, timeTxt, w * 0.05f, h * 0.92f, timePaint, outlineA)

        c.restore() // 圆角裁剪
        return bmp
    }

    private fun textPaint(size: Float, color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textSize = size
        this.color = color
    }

    /** 先描一圈深色边再填白字：透明底压在浅色壁纸上也读得清。 */
    private fun outlinedText(
        c: Canvas, txt: String, x: Float, y: Float, fill: Paint, outlineA: Int,
        strokeScale: Float = 1f,
    ) {
        if (outlineA <= 0) {
            c.drawText(txt, x, y, fill)
            return
        }
        val edge = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = fill.textSize
            typeface = fill.typeface
            style = Paint.Style.STROKE
            strokeWidth = max(1.2f, fill.textSize * 0.042f * strokeScale)
            strokeJoin = Paint.Join.ROUND
            color = Color.argb(outlineA, 10, 22, 36)
        }
        c.drawText(txt, x, y, edge)
        c.drawText(txt, x, y, fill)
    }

    /**
     * 透明立体玻璃胶囊（照搬 App 内 DepthChip + DepthStrokePainter 的层次）：
     * ① 下方模糊投影 ② 下沿厚度暗边 ③ 上亮下透的玻璃渐变
     * ④ 顶部半月高光 + 斜向反光 ⑤ 左上白→右下暗的立体渐变描边
     * ⑥ 白字加深色描边。全程不铺实色底，凸起感来自光和影而不是一块灰底。
     */
    private fun drawGlassChip(
        c: Canvas, rect: RectF, r: Float, text: String, outlineA: Int,
    ) {
        val chipH = rect.height()
        val chipW = rect.width()

        // ① 凸起投影：柔一点，别把胶囊压成黑块（自检第一版偏金属，已调淡）
        val shadow = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(82, 0, 0, 0)
            maskFilter = BlurMaskFilter(chipH * 0.24f, BlurMaskFilter.Blur.NORMAL)
        }
        c.drawRoundRect(
            RectF(rect).apply { offset(0f, chipH * 0.11f) }, r, r, shadow,
        )

        // ② 下沿「厚度」：只留一条淡暗边，够立体又不发黑
        c.drawRoundRect(
            RectF(rect).apply { offset(0f, chipH * 0.055f) }, r, r,
            Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(56, 8, 20, 34) },
        )

        // ③ 玻璃主体：上亮下透，绝不铺实底
        val glass = LinearGradient(
            rect.left, rect.top, rect.left, rect.bottom,
            intArrayOf(
                Color.argb(116, 255, 255, 255),
                Color.argb(58, 255, 255, 255),
                Color.argb(26, 255, 255, 255),
            ),
            floatArrayOf(0f, 0.52f, 1f), Shader.TileMode.CLAMP,
        )
        c.drawRoundRect(rect, r, r, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = glass
            style = Paint.Style.FILL
        })

        // ④ 顶部半月高光 + 一道斜向反光（裁进圆角里，不溢出）
        c.save()
        c.clipPath(Path().apply { addRoundRect(rect, r, r, Path.Direction.CW) })
        val topHi = LinearGradient(
            0f, rect.top, 0f, rect.top + chipH * 0.58f,
            intArrayOf(Color.argb(152, 255, 255, 255), Color.argb(0, 255, 255, 255)),
            null, Shader.TileMode.CLAMP,
        )
        c.drawRect(
            RectF(rect.left, rect.top, rect.right, rect.top + chipH * 0.58f),
            Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = topHi },
        )
        val sweep = LinearGradient(
            rect.left, rect.top, rect.right, rect.bottom,
            intArrayOf(
                Color.argb(0, 255, 255, 255),
                Color.argb(52, 255, 255, 255),
                Color.argb(0, 255, 255, 255),
                Color.argb(0, 255, 255, 255),
            ),
            floatArrayOf(0f, 0.24f, 0.48f, 1f), Shader.TileMode.CLAMP,
        )
        c.drawRect(rect, Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = sweep })
        c.restore()

        // ⑤ 立体渐变描边：左上高亮、右下压暗（App 内同款）
        val edgeW = max(2f, chipH * 0.065f)
        val edge = LinearGradient(
            rect.left, rect.top, rect.right, rect.bottom,
            intArrayOf(
                Color.argb(252, 255, 255, 255),
                Color.argb(180, 255, 255, 255),
                Color.argb(26, 0, 0, 0),
                Color.argb(56, 0, 0, 0),
            ),
            floatArrayOf(0f, 0.34f, 0.68f, 1f), Shader.TileMode.CLAMP,
        )
        c.drawRoundRect(
            RectF(rect).apply { inset(edgeW / 2f, edgeW / 2f) }, r, r,
            Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = edge
                style = Paint.Style.STROKE
                strokeWidth = edgeW
                strokeJoin = Paint.Join.ROUND
            },
        )

        // ⑥ 文字：白字 + 深色描边，任何底色都清楚；过长自动缩字号
        val tp = textPaint(chipH * 0.42f, Color.WHITE)
        var tw = tp.measureText(text)
        while (tw > chipW - chipH * 0.42f && tp.textSize > chipH * 0.26f) {
            tp.textSize *= 0.9f
            tw = tp.measureText(text)
        }
        val baseline = rect.top + chipH / 2f - (tp.ascent() + tp.descent()) / 2f
        outlinedText(
            c, text, rect.left + (chipW - tw) / 2f, baseline, tp,
            (outlineA * 0.68f).toInt(), 0.7f,
        )
    }

    private fun lerpColor(a: Int, b: Int, t: Float): Int = Color.argb(
        (Color.alpha(a) + (Color.alpha(b) - Color.alpha(a)) * t).toInt().coerceIn(0, 255),
        (Color.red(a) + (Color.red(b) - Color.red(a)) * t).toInt().coerceIn(0, 255),
        (Color.green(a) + (Color.green(b) - Color.green(a)) * t).toInt().coerceIn(0, 255),
        (Color.blue(a) + (Color.blue(b) - Color.blue(a)) * t).toInt().coerceIn(0, 255),
    )

    /** 天气图标：晴 / 月 / 云 / 雾 / 雨 / 雪 / 雷雨，用纯几何画，色彩跟像素图标一致。 */
    private fun drawWeather(c: Canvas, cx: Float, cy: Float, r: Float, code: Int, day: Boolean) {
        val fill = Paint(Paint.ANTI_ALIAS_FLAG)
        val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
        }
        when {
            // 晴 / 大部晴朗
            code <= 1 && day -> {
                stroke.color = Color.rgb(255, 196, 62)
                stroke.strokeWidth = r * 0.20f
                for (i in 0 until 8) {
                    val a = i * Math.PI.toFloat() / 4f
                    val x1 = cx + kotlin.math.cos(a) * r * 0.78f
                    val y1 = cy + kotlin.math.sin(a) * r * 0.78f
                    val x2 = cx + kotlin.math.cos(a) * r * 1.12f
                    val y2 = cy + kotlin.math.sin(a) * r * 1.12f
                    c.drawLine(x1, y1, x2, y2, stroke)
                }
                fill.color = Color.rgb(255, 205, 55)
                c.drawCircle(cx, cy, r * 0.58f, fill)
                fill.color = Color.argb(90, 255, 255, 255)
                c.drawCircle(cx - r * 0.18f, cy - r * 0.20f, r * 0.20f, fill)
            }
            // 夜晴：月牙
            code <= 1 -> drawMoon(c, cx, cy, r)
            // 雾：三条厚横带
            code == 45 || code == 48 -> {
                fill.color = Color.argb(210, 235, 244, 255)
                for (i in 0 until 3) {
                    val y = cy - r * 0.45f + i * r * 0.48f
                    c.drawRoundRect(
                        RectF(cx - r * (0.95f - i * 0.12f), y, cx + r * (0.85f + i * 0.10f), y + r * 0.22f),
                        r * 0.11f, r * 0.11f, fill,
                    )
                }
            }
            // 其它：都是云 + 附属物
            else -> {
                val cloudY = cy - r * 0.10f
                if (code == 2 || code == 3) {
                    // 多云：先露半个太阳
                    if (code == 2 && day) {
                        fill.color = Color.rgb(255, 205, 55)
                        c.drawCircle(cx + r * 0.42f, cy - r * 0.48f, r * 0.46f, fill)
                    }
                }
                drawCloud(c, cx, cloudY, r, fill)
                when {
                    code in 51..67 || code in 80..82 -> {
                        stroke.color = Color.rgb(96, 190, 255)
                        stroke.strokeWidth = r * 0.16f
                        for (i in -1..1) {
                            val x = cx + i * r * 0.50f
                            c.drawLine(x, cy + r * 0.62f, x - r * 0.12f, cy + r * 1.05f, stroke)
                        }
                    }
                    code in 71..77 || code == 85 || code == 86 -> {
                        fill.color = Color.WHITE
                        for (i in -1..1) {
                            c.drawCircle(cx + i * r * 0.50f, cy + r * 0.86f, r * 0.13f, fill)
                        }
                    }
                    code >= 95 -> {
                        fill.color = Color.rgb(255, 214, 64)
                        val bolt = Path().apply {
                            moveTo(cx + r * 0.10f, cy + r * 0.48f)
                            lineTo(cx - r * 0.28f, cy + r * 0.92f)
                            lineTo(cx - r * 0.02f, cy + r * 0.92f)
                            lineTo(cx - r * 0.20f, cy + r * 1.30f)
                            lineTo(cx + r * 0.36f, cy + r * 0.76f)
                            lineTo(cx + r * 0.06f, cy + r * 0.76f)
                            close()
                        }
                        c.drawPath(bolt, fill)
                    }
                }
            }
        }
    }

    private fun drawCloud(c: Canvas, cx: Float, cy: Float, r: Float, p: Paint) {
        p.color = Color.argb(235, 240, 247, 255)
        c.drawCircle(cx - r * 0.42f, cy + r * 0.08f, r * 0.40f, p)
        c.drawCircle(cx + r * 0.06f, cy - r * 0.22f, r * 0.52f, p)
        c.drawCircle(cx + r * 0.52f, cy + r * 0.12f, r * 0.38f, p)
        c.drawRoundRect(
            RectF(cx - r * 0.80f, cy + r * 0.02f, cx + r * 0.88f, cy + r * 0.54f),
            r * 0.26f, r * 0.26f, p,
        )
        p.color = Color.argb(70, 120, 160, 200)
        c.drawRoundRect(
            RectF(cx - r * 0.72f, cy + r * 0.40f, cx + r * 0.80f, cy + r * 0.54f),
            r * 0.07f, r * 0.07f, p,
        )
    }

    private fun drawMoon(c: Canvas, cx: Float, cy: Float, r: Float) {
        val side = (r * 2.4f).toInt().coerceAtLeast(2)
        val b = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        val mc = Canvas(b)
        val m = side / 2f
        mc.drawCircle(m, m, r * 0.82f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE })
        mc.drawCircle(
            m + r * 0.48f, m - r * 0.34f, r * 0.78f,
            Paint(Paint.ANTI_ALIAS_FLAG).apply {
                xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR)
            },
        )
        c.drawBitmap(b, cx - m, cy - m, Paint(Paint.ANTI_ALIAS_FLAG))
        b.recycle()
    }

    /** 天气图标 PNG：App 用选中皮肤渲好、推过来的文件，解码并按需缩小。 */
    private fun loadIcon(ctx: Context, path: String): Bitmap? {
        return try {
            val f = File(path)
            if (!f.exists()) return null
            val raw = BitmapFactory.decodeFile(f.absolutePath) ?: return null
            val maxDim = 256
            val k = maxOf(raw.width, raw.height).toFloat() / maxDim.toFloat()
            if (k > 1f) {
                val small = Bitmap.createScaledBitmap(
                    raw,
                    (raw.width / k).toInt().coerceAtLeast(1),
                    (raw.height / k).toInt().coerceAtLeast(1),
                    true,
                )
                if (small !== raw) raw.recycle()
                small
            } else {
                raw
            }
        } catch (_: Throwable) {
            null
        }
    }

    /** 插图来源：内置 assets/… 或 App 私有目录里的 PNG（动图目录取第一帧）。 */
    private fun loadSticker(ctx: Context, src: String, maxDim: Int): Bitmap? {
        if (src.isBlank() || src == "none") return null
        return try {
            val raw: Bitmap? = if (src.startsWith("assets/")) {
                ctx.assets.open("flutter_assets/$src").use { BitmapFactory.decodeStream(it) }
            } else {
                val f = File(src)
                val img = if (f.isDirectory) {
                    f.listFiles()?.firstOrNull { it.name.endsWith(".png", true) }
                } else {
                    f.takeIf { it.exists() }
                }
                img?.let { BitmapFactory.decodeFile(it.absolutePath) }
            }
            val b = raw ?: return null
            val k = maxOf(b.width, b.height).toFloat() / maxDim.toFloat()
            if (k > 1f) {
                val small = Bitmap.createScaledBitmap(
                    b,
                    (b.width / k).toInt().coerceAtLeast(1),
                    (b.height / k).toInt().coerceAtLeast(1),
                    true,
                )
                if (small !== b) b.recycle()
                small
            } else {
                b
            }
        } catch (_: Throwable) {
            null
        }
    }
}
