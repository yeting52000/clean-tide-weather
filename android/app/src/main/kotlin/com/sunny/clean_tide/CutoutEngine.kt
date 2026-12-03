package com.sunny.clean_tide

import android.app.ActivityManager
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Movie
import android.graphics.Paint
import android.graphics.Rect
import android.media.ExifInterface
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.io.FileOutputStream
import java.util.ArrayDeque
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * 端上抠图引擎（老板 2026-11-07 定的 B+A 方案，2026-11-10 智能化升级）。
 *
 * B：isnet-anime 动漫分割模型 + ONNX Runtime，纯本地推理，不联网、不依赖谷歌服务。
 *    修掉三个让「自动抠图 100% 失败」的坑：
 *      ① OrtSession.Result 不是 Map，必须用 get("mask") / get(0) 取输出；
 *      ② createTensor(env, ByteBuffer, shape) 默认按 INT8 建张量，
 *         模型输入是 FLOAT，必须改用 FloatBuffer（且仍保持 direct memory）；
 *      ③ 模型是量化版，输入要 BGR + (0~255 减 127.5)，旧的 /255-0.5
 *         会让输出整张趋近 0（全透明），等于什么都没抠。
 *    另加：自适应阈值、纯色背景智能补抠、session 失效自动重建重试。
 * A：自动抠完不满意，可以用橡皮刷擦、恢复刷补、魔棒点背景整片删，带撤销/重来。
 *
 * 动图：GIF 先按时间均匀抽帧（最多 16 帧、长边压到 720），
 * 用第一帧算出的 alpha 蒙版套到每一帧上，再逐帧导出成 PNG 序列，
 * Flutter 侧按帧轮播 —— 这样头发丝不会带 GIF 那种 1 位透明的白毛边。
 */
class CutoutEngine(private val context: Context) {

    companion object {
        // 2026-11-19：引擎从 ONNX Runtime 换成腾讯 MNN。
        // ORT 在这台荣耀 arm64 真机上 s.run() 卡死（桌面正常、换版本/线程/架构都无效），
        // MNN 纯 C++ 无第三方依赖、专为国产机优化，从 native 实现上绕开卡死。
        // 模型 u2netp.onnx 转成 u2netp.mnn（输入 NCHW [1,3,320,320]，7 输出取第 0 个 1959）。
        private const val MODEL_ASSET = "u2netp.mnn"
        private const val SIZE = 320
        private const val MAX_FRAMES = 16
        private const val MAX_SIDE = 720
        private const val MAX_UNDO = 12

        // MNN 的 Interpreter/Session 在 native 层用进程级单例缓存（MnnBridge.ModelHolder），
        // Kotlin 这边只记一个「已加载」标志，避免每次推理都跨 JNI 重复调 nativeLoad。
        @Volatile
        private var modelLoaded = false
    }

    private var frames = ArrayList<Bitmap>()
    private var mw = 0
    private var mh = 0
    private var mask = ByteArray(0)
    private val undoStack = ArrayDeque<ByteArray>()
    private var animated = false
    private var workDir: File? = null
    private var previewSeq = 0
    // 原图路径（begin 时记下），commit 时把原图存进插图目录，方便「继续修图」重新打开。
    private var srcPath: String? = null

    // 动图对齐用：各帧主体外接框的并集（一次算出缓存），让每帧裁成同样大小、
    // 主体底边对齐，动起来不再上下乱窜、底部露白。
    private var unionCache: Rect? = null
    private var unionDone = false

    val hasSession: Boolean get() = frames.isNotEmpty() && mask.isNotEmpty()
    val frameCount: Int get() = frames.size
    val isAnimated: Boolean get() = animated

    /** 背景色估计结果（智能补抠 / 边缘清理共用）。 */
    private data class Bg(val r: Int, val g: Int, val b: Int, val tol2: Int, val reliable: Boolean) {
        fun dist2(p: Int): Int {
            val dr = ((p shr 16) and 0xFF) - r
            val dg = ((p shr 8) and 0xFF) - g
            val db = (p and 0xFF) - b
            return dr * dr + dg * dg + db * db
        }
    }

    // ---------------------------------------------------------------- 模型

    /** 把 .mnn 模型从 assets 拷到私有目录（MNN 需要真实文件路径）。含旧模型清理。 */
    private fun modelFile(): File = File(MnnBridge.ensureModel(context, MODEL_ASSET))

    /** 确保 native 层模型已加载（进程级单例，重复调用无副作用）。 */
    private fun ensureSession():
            Unit {
        // 先确认 so 真的加载成功了：失败时抛的是 dlopen 的真实报错（v1.1.45 加固），
        // 不再是误导性的「No implementation found」。
        MnnBridge.requireLoaded()
        if (modelLoaded) return
        val path = modelFile().absolutePath
        val ok = MnnBridge.nativeLoad(path)
        if (!ok) throw IllegalStateException("MNN 模型加载失败")
        modelLoaded = true
    }

    /** 可用内存太低就别碰模型推理：宁可给智能抠图结果，也不冒闪退的风险。 */
    private fun aiAllowed(): Boolean = try {
        val am = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        val mi = ActivityManager.MemoryInfo()
        am?.getMemoryInfo(mi)
        mi.availMem > 400L * 1024 * 1024 && !mi.lowMemory
    } catch (_: Throwable) {
        false
    }

    // ---------------------------------------------------------------- 载入

    /** 打开一张图（静图或 GIF），返回首帧预览路径。 */
    fun begin(path: String): Map<String, Any> {
        clear()
        srcPath = path
        val src = File(path)
        require(src.exists()) { "文件不存在" }

        val movie = try {
            Movie.decodeFile(path)
        } catch (e: Throwable) {
            null
        }

        if (movie != null && movie.duration() > 0 && movie.width() > 0) {
            animated = true
            loadGifFrames(movie)
        } else {
            animated = false
            val bmp = decodeStill(src)
            frames.add(bmp)
            mw = bmp.width
            mh = bmp.height
        }

        val dir = File(context.cacheDir, "cutout_${System.nanoTime()}").apply { mkdirs() }
        workDir = dir

        // 兜底：先给一张全不透明的蒙版。万一模型没跑起来，魔棒和橡皮照样能用。
        mask = ByteArray(mw * mh) { 255.toByte() }

        return mapOf(
            "animated" to animated,
            "frameCount" to frames.size,
            "width" to mw,
            "height" to mh,
            "preview" to renderPreview(0)
        )
    }

    /**
     * 独立进程专用：按和主进程完全相同的规则把原图解码进来，但**不生成预览 PNG**
     * （大图编码一次要白花好几秒，子进程根本用不上预览）。
     * mw/mh 必须和主进程一致，否则回传的蒙版会因尺寸对不上被丢掉。
     */
    fun beginForAi(path: String) {
        clear()
        srcPath = path
        val src = File(path)
        require(src.exists()) { "文件不存在" }
        val movie = try {
            Movie.decodeFile(path)
        } catch (_: Throwable) {
            null
        }
        if (movie != null && movie.duration() > 0 && movie.width() > 0) {
            animated = true
            loadGifFrames(movie)
        } else {
            animated = false
            val bmp = decodeStill(src)
            frames.add(bmp)
            mw = bmp.width
            mh = bmp.height
        }
        workDir = File(context.cacheDir, "ai_cut_work").apply { mkdirs() }
        mask = ByteArray(mw * mh) { 255.toByte() }
    }

    private fun decodeStill(src: File): Bitmap {
        // 2026-11-19 修「加载图片就闪退」：直接一步把采样率算到 MAX_SIDE，
        // 不再先解 2 倍大图再 copy 再缩——那套峰值内存 40MB+，内存紧张的手机直接 OOM。
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(src.absolutePath, bounds)
        val bw = bounds.outWidth
        val bh = bounds.outHeight
        var sample = 1
        while (max(bw / sample, bh / sample) > MAX_SIDE) sample *= 2
        val opts = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        var bmp = BitmapFactory.decodeFile(src.absolutePath, opts)
            ?: throw IllegalStateException("图片打不开")
        System.gc()

        // 手机拍的图常带 EXIF 旋转，先转正，不然抠出来是躺着的。
        val deg = try {
            when (ExifInterface(src.absolutePath).getAttributeInt(
                ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL
            )) {
                ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                else -> 0f
            }
        } catch (e: Throwable) {
            0f
        }
        if (deg != 0f) {
            val m = android.graphics.Matrix().apply { postRotate(deg) }
            val rotated = Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, m, true)
            if (rotated !== bmp && !bmp.isRecycled) bmp.recycle()
            bmp = rotated
        }
        // 此时最长边已 <= MAX_SIDE（采样率保证），无需再 scaleDown。
        return bmp
    }

    private fun scaleDown(src: Bitmap): Bitmap {
        val longest = max(src.width, src.height)
        if (longest <= MAX_SIDE) return src
        val k = MAX_SIDE.toFloat() / longest
        return Bitmap.createScaledBitmap(
            src, (src.width * k).roundToInt(), (src.height * k).roundToInt(), true
        )
    }

    /** GIF 均匀抽帧，最多 16 帧。 */
    private fun loadGifFrames(movie: Movie) {
        val w = movie.width()
        val h = movie.height()
        if (w <= 0 || h <= 0) return
        val k = if (max(w, h) > MAX_SIDE) MAX_SIDE.toFloat() / max(w, h) else 1f
        mw = (w * k).roundToInt()
        mh = (h * k).roundToInt()

        val duration = movie.duration().coerceAtLeast(1)
        val count = min(MAX_FRAMES, max(6, (duration / 80).coerceAtMost(MAX_FRAMES)))
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)

        for (i in 0 until count) {
            val bmp = Bitmap.createBitmap(mw, mh, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            canvas.drawColor(Color.TRANSPARENT)
            canvas.scale(mw.toFloat() / w, mh.toFloat() / h)
            movie.setTime(i * duration / count)
            movie.draw(canvas, 0f, 0f, paint)
            frames.add(bmp)
        }
        if (frames.isEmpty()) {
            val bmp = Bitmap.createBitmap(mw, mh, Bitmap.Config.ARGB_8888)
            frames.add(bmp)
        }
        mw = frames[0].width
        mh = frames[0].height
    }

    // ---------------------------------------------------------------- B：自动抠图

    /**
     * 后台预热模型（2026-11-19）：App 一启动就在独立线程把 44MB 模型加载进内存，
     * 等用户进抠图页时 session 已就绪，AI 精修真正秒出、不再「转半天」。
     * 吞掉所有异常：预热失败不影响正常抠图（首次点 AI 时还会按需加载）。
     */
    fun warmup() {
        try { ensureSession() } catch (_: Throwable) { }
    }

    /**
     * 抠一次图。ai=false 只跑「纯色背景智能补抠」(纯 Java、秒出、绝不闪退)，
     * ai=true 才加载 44MB 模型跑 1024 推理。
     *
     * 2026-11-11 修闪退：原来一进页面就自动跑全尺寸 AI，手机上 native 内存爆掉
     * 会被系统直接杀进程。现在默认走轻量补抠，AI 精修由用户主动点才跑；
     * 并且只跑一次、绝不重试（重试会二次 createSession，内存翻倍必崩），
     * 可用内存太低时直接跳过模型。
     *
     * mode: 0=智能（默认） 1=精细（多留细节） 2=干净（背景去得更彻底）
     */
    fun autoCut(mode: Int = 0, ai: Boolean = true): Map<String, Any> {
        require(frames.isNotEmpty()) { "还没打开图片" }

        var prob: FloatArray? = null
        var aiError: String? = null
        var skipped = false

        if (ai) {
            if (aiAllowed()) {
                try {
                    System.gc()
                    ensureSession()
                    prob = infer(frames[0])
                } catch (e: Throwable) {
                    aiError = e.message ?: e.javaClass.simpleName
                }
            } else {
                skipped = true
                aiError = "设备可用内存不足，已跳过 AI 精修"
            }
        }

        var engine = "smart"
        var note = "已自动抠好，点「AI 精修」可再细化"
        var result: ByteArray

        val p = prob
        if (p != null) {
            result = buildMask(p, mode)
            val cov = coverage(result)
            if (cov < 0.012f || cov > 0.988f) {
                // AI 概率图几乎全黑或全白 → 这张图模型没认出来，换智能补抠
                val h = heuristicMask()
                val hCov = coverage(h)
                if (hCov > 0.012f && hCov < 0.988f) {
                    result = h
                    note = "AI 没认出这张图，已按背景色智能抠出"
                } else {
                    engine = "weak"
                    note = "AI 识别效果一般，建议用橡皮/魔棒修一下边"
                }
            } else {
                result = refineWithBackground(result)
                engine = "ai"
                note = "AI 已自动识别主体"
            }
        } else {
            val h = heuristicMask()
            if (coverage(h) in 0.012f..0.988f) {
                result = h
                note = when {
                    !ai -> "已自动抠好，点「AI 精修」可再细化"
                    skipped -> "内存不足，已用智能抠图（未加载 AI 模型）"
                    else -> "AI 没跑起来（${aiError ?: "未知原因"}），已用智能抠图"
                }
            } else {
                result = ByteArray(mw * mh) { 255.toByte() }
                engine = "weak"
                note = "这张图背景比较复杂，请用橡皮/魔棒手动抠一下"
            }
        }

        mask = result
        // 自动抠完做一遍清理：去噪点 + 填洞，复杂图主体被啃掉的小块会补上、碎背景会被去掉。
        result = cleanup(result)
        mask = result
        undoStack.clear()

        return mapOf(
            "preview" to renderPreview(0),
            "frames" to frames.indices.map { renderPreview(it) },
            "engine" to engine,
            "note" to note,
            "coverage" to coverage(result),
            // 降级结果照常可用：原因写进 note 给页面显示，不设 error，
            // 否则 Dart 侧 ok=false 会把这张可用的预览丢掉。
            "error" to ""
        )
    }

    /**
     * 推理：返回 [SIZE*SIZE] 的扁平概率图（0~1）。
     * 2026-11-19：引擎从 ORT 换成 MNN。预处理（RGB/255 减均值除方差、NCHW）在
     * MnnBridge 里做，native 层负责填张量→run→取第 0 个输出→min/max 归一化。
     * 全部照搬桌面已验证跑通的 verify.py（同模型、单线程、NCHW、输出 "1959"）。
     */
    private fun infer(bmp: Bitmap): FloatArray = MnnBridge.infer(bmp)

    /** 概率图 → alpha。阈值按本张图的概率分布自适应，不再死守 0.30/0.72。 */
    private fun buildMask(prob: FloatArray, mode: Int): ByteArray {
        // 直方图（每 8 个点采一个，够准又不慢）
        val hist = IntArray(256)
        var count = 0
        var i = 0
        while (i < prob.size) {
            val v = prob[i].coerceIn(0f, 1f)
            hist[(v * 255).toInt()]++
            count++
            i += 8
        }
        fun quantile(q: Float): Float {
            var acc = 0
            val target = (count * q).toInt()
            for (b in 0 until 256) {
                acc += hist[b]
                if (acc >= target) return b / 255f
            }
            return 1f
        }
        val lo = quantile(0.08f)
        val hi = quantile(0.92f)
        val span = (hi - lo).coerceAtLeast(0.12f)
        // mode 微调：精细多留（低阈值下移），干净多去（低阈值上移）
        val shift = when (mode) {
            1 -> -0.10f
            2 -> 0.12f
            else -> 0f
        }
        val low = (lo + span * (0.22f + shift)).coerceIn(0.01f, 0.80f)
        val high = (lo + span * (0.86f + shift * 0.4f)).coerceIn(low + 0.06f, 0.99f)

        val out = ByteArray(mw * mh)
        val sx = SIZE.toFloat() / mw
        val sy = SIZE.toFloat() / mh
        for (y in 0 until mh) {
            val fy = (y + 0.5f) * sy - 0.5f
            val y0 = fy.toInt().coerceIn(0, SIZE - 1)
            val y1 = (y0 + 1).coerceAtMost(SIZE - 1)
            val dy = fy - y0
            val row0 = y0 * SIZE
            val row1 = y1 * SIZE
            for (x in 0 until mw) {
                val fx = (x + 0.5f) * sx - 0.5f
                val x0 = fx.toInt().coerceIn(0, SIZE - 1)
                val x1 = (x0 + 1).coerceAtMost(SIZE - 1)
                val dx = fx - x0
                val v = (prob[row0 + x0] * (1 - dx) + prob[row0 + x1] * dx) * (1 - dy) +
                        (prob[row1 + x0] * (1 - dx) + prob[row1 + x1] * dx) * dy
                // 保留一点过渡带，头发丝这类细边才不会被切成一刀齐。
                val a = ((v - low) / (high - low)).coerceIn(0f, 1f)
                out[y * mw + x] = (a * 255).roundToInt().toByte()
            }
        }
        return blur(out, mw, mh, 1)
    }

    /** 不透明像素占比，用来判断 AI 有没有真的分出主体。 */
    private fun coverage(m: ByteArray): Float {
        if (m.isEmpty()) return 0f
        var opaque = 0
        var i = 0
        while (i < m.size) {
            if ((m[i].toInt() and 0xFF) > 128) opaque++
            i += 4
        }
        return opaque.toFloat() / (m.size / 4f)
    }

    /** 从四条边采样，估计纯色背景（Q 版人物、贴纸这类浅底图特别准）。 */
    private fun backgroundInfo(): Bg? {
        if (frames.isEmpty() || mw <= 0 || mh <= 0) return null
        val px = IntArray(mw * mh)
        frames[0].getPixels(px, 0, mw, 0, 0, mw, mh)
        val step = max(1, min(mw, mh) / 18)
        val rs = ArrayList<Int>()
        val gs = ArrayList<Int>()
        val bs = ArrayList<Int>()
        fun take(idx: Int) {
            val p = px[idx]
            // 本来就透明的点不算背景色
            if ((p ushr 24) < 128) return
            rs.add((p shr 16) and 0xFF)
            gs.add((p shr 8) and 0xFF)
            bs.add(p and 0xFF)
        }
        var x = 0
        while (x < mw) {
            take(x); take((mh - 1) * mw + x); x += step
        }
        var y = 0
        while (y < mh) {
            take(y * mw); take(y * mw + mw - 1); y += step
        }
        if (rs.size < 8) return null
        rs.sort(); gs.sort(); bs.sort()
        val mid = rs.size / 2
        val r = rs[mid]; val g = gs[mid]; val b = bs[mid]
        var dev = 0.0
        for (i in rs.indices) {
            val dr = rs[i] - r; val dg = gs[i] - g; val db = bs[i] - b
            dev += kotlin.math.sqrt((dr * dr + dg * dg + db * db).toDouble())
        }
        dev /= rs.size
        val tol = (max(22.0, dev * 2.4)).toInt().coerceAtMost(110)
        return Bg(r, g, b, tol * tol * 3, dev < 46.0)
    }

    /**
     * 纯色背景智能补抠：从四边漫水填充，把连成一片的背景整块变透明。
     * 2026-11-18：背景不纯（reliable=false，如海报/渐变/人像）时**绝不漫水**——
     * 否则颜色接近的背景把主体连片啃掉，图被抠成碎片（老板实测的高跟鞋海报就是这么废的）。
     * 这种图直接全保留，交给 AI（silueta 2 秒出、效果准）或手动修。
     */
    private fun heuristicMask(): ByteArray {
        val bg = backgroundInfo() ?: return ByteArray(mw * mh) { 255.toByte() }
        if (!bg.reliable) return ByteArray(mw * mh) { 255.toByte() }
        val px = IntArray(mw * mh)
        frames[0].getPixels(px, 0, mw, 0, 0, mw, mh)

        val out = ByteArray(mw * mh) { 255.toByte() }
        val seen = BooleanArray(mw * mh)
        val queue = IntArray(mw * mh)
        var head = 0
        var tail = 0

        fun offer(idx: Int) {
            if (seen[idx]) return
            seen[idx] = true
            val p = px[idx]
            if ((p ushr 24) < 128 || bg.dist2(p) < bg.tol2) queue[tail++] = idx
        }
        var x = 0
        while (x < mw) {
            offer(x); offer((mh - 1) * mw + x); x++
        }
        var y = 0
        while (y < mh) {
            offer(y * mw); offer(y * mw + mw - 1); y++
        }
        while (head < tail) {
            val idx = queue[head++]
            out[idx] = 0
            val cx = idx % mw
            val cy = idx / mw
            if (cx > 0) offer(idx - 1)
            if (cx < mw - 1) offer(idx + 1)
            if (cy > 0) offer(idx - mw)
            if (cy < mh - 1) offer(idx + mw)
        }
        return blur(out, mw, mh, 1)
    }

    /** AI 出图后，把明显还是背景色的半透明残留清干净（背景不纯时跳过）。 */
    private fun refineWithBackground(ai: ByteArray): ByteArray {
        val bg = backgroundInfo() ?: return ai
        if (!bg.reliable) return ai
        val px = IntArray(mw * mh)
        frames[0].getPixels(px, 0, mw, 0, 0, mw, mh)
        val out = ai.copyOf()
        for (i in out.indices) {
            if ((out[i].toInt() and 0xFF) > 200) continue // 主体不动
            if (bg.dist2(px[i]) < bg.tol2) out[i] = 0
        }
        return out
    }

    private fun blur(src: ByteArray, w: Int, h: Int, r: Int): ByteArray {
        if (r <= 0) return src
        val tmp = ByteArray(w * h)
        val out = ByteArray(w * h)
        val d = 2 * r + 1
        for (y in 0 until h) {
            var sum = 0
            for (i in -r..r) sum += src[y * w + i.coerceIn(0, w - 1)].toInt() and 0xFF
            for (x in 0 until w) {
                tmp[y * w + x] = (sum / d).toByte()
                val add = src[y * w + (x + r + 1).coerceAtMost(w - 1)].toInt() and 0xFF
                val sub = src[y * w + (x - r).coerceAtLeast(0)].toInt() and 0xFF
                sum += add - sub
            }
        }
        for (x in 0 until w) {
            var sum = 0
            for (i in -r..r) sum += tmp[i.coerceIn(0, h - 1) * w + x].toInt() and 0xFF
            for (y in 0 until h) {
                out[y * w + x] = (sum / d).toByte()
                val add = tmp[(y + r + 1).coerceAtMost(h - 1) * w + x].toInt() and 0xFF
                val sub = tmp[(y - r).coerceAtLeast(0) * w + x].toInt() and 0xFF
                sum += add - sub
            }
        }
        return out
    }

    /**
     * 抠完做一遍清理，让结果更干净、少毛刺：
     * ① 去掉面积过小的孤立噪点（多半是背景残留的碎块）；
     * ② 从四边 flood 透明区，没被淹到的透明像素 = 主体内部的小洞，填成不透明。
     * 这两项都不会动到大块主体，只修边缘瑕疵；复杂图「主体被啃掉一小块」会因此补上。
     */
    private fun cleanup(src: ByteArray): ByteArray {
        val w = mw
        val h = mh
        if (w <= 0 || h <= 0) return src
        val total = w * h
        val m = src.copyOf()

        // ① 连通分量（4 邻），记录每个不透明块的面积
        val comp = IntArray(total)
        val stack = IntArray(total)
        val counts = ArrayList<Int>()
        var label = 0
        for (i in 0 until total) {
            if ((m[i].toInt() and 0xFF) > 128 && comp[i] == 0) {
                label++
                var cnt = 0
                var sp = 0
                stack[sp++] = i
                comp[i] = label
                while (sp > 0) {
                    val idx = stack[--sp]
                    cnt++
                    val x = idx % w
                    val y = idx / w
                    if (x > 0) {
                        val n = idx - 1
                        if ((m[n].toInt() and 0xFF) > 128 && comp[n] == 0) {
                            comp[n] = label
                            stack[sp++] = n
                        }
                    }
                    if (x < w - 1) {
                        val n = idx + 1
                        if ((m[n].toInt() and 0xFF) > 128 && comp[n] == 0) {
                            comp[n] = label
                            stack[sp++] = n
                        }
                    }
                    if (y > 0) {
                        val n = idx - w
                        if ((m[n].toInt() and 0xFF) > 128 && comp[n] == 0) {
                            comp[n] = label
                            stack[sp++] = n
                        }
                    }
                    if (y < h - 1) {
                        val n = idx + w
                        if ((m[n].toInt() and 0xFF) > 128 && comp[n] == 0) {
                            comp[n] = label
                            stack[sp++] = n
                        }
                    }
                }
                counts.add(cnt)
            }
        }
        // 小于阈值的孤立块整块变透明（噪点）。阈值 = 0.4% 画面，最少 40 像素，避免误删小主体。
        val thr = max(40, (total * 0.004f).toInt())
        for (i in 0 until total) {
            val c = comp[i]
            if (c > 0 && counts[c - 1] < thr) m[i] = 0
        }

        // ② 孔洞填充：四边透明像素作为种子 flood，没被淹到的透明像素 = 主体内部空洞 → 填实。
        val visited = BooleanArray(total)
        val st2 = IntArray(total)
        var sp2 = 0
        fun seed(idx: Int) {
            if ((m[idx].toInt() and 0xFF) <= 128 && !visited[idx]) {
                visited[idx] = true
                st2[sp2++] = idx
            }
        }
        for (x in 0 until w) {
            seed(x)
            seed((h - 1) * w + x)
        }
        for (y in 0 until h) {
            seed(y * w)
            seed(y * w + w - 1)
        }
        while (sp2 > 0) {
            val idx = st2[--sp2]
            val x = idx % w
            val y = idx / w
            if (x > 0) seed(idx - 1)
            if (x < w - 1) seed(idx + 1)
            if (y > 0) seed(idx - w)
            if (y < h - 1) seed(idx + w)
        }
        for (i in 0 until total) {
            if ((m[i].toInt() and 0xFF) <= 128 && !visited[i]) m[i] = 255.toByte()
        }
        return m
    }

    // ---------------------------------------------------------------- A：手动补刀

    fun pushUndo() {
        if (mask.isEmpty()) return
        if (undoStack.size >= MAX_UNDO) undoStack.removeFirst()
        undoStack.addLast(mask.copyOf())
    }

    /**
     * 橡皮刷（erase=true 擦成透明）/ 恢复刷（erase=false 把原图补回来）。
     * newStroke=true 表示一笔的开始（只在这里存撤销点），手指移动的后续增量
     * 传 false，这样实时擦除时「撤销」仍是一笔回退一次。
     */
    fun stroke(
        points: List<Pair<Float, Float>>,
        radius: Float,
        erase: Boolean,
        newStroke: Boolean = true,
        fast: Boolean = false
    ): Map<String, Any> {
        if (mask.isEmpty() || points.isEmpty()) return emptyMap()
        if (newStroke) pushUndo()
        val r = radius.coerceAtLeast(1f)
        for (i in points.indices) {
            val a = points[i]
            if (i == 0) {
                stamp(a.first, a.second, r, erase)
            } else {
                val b = points[i - 1]
                val dist = kotlin.math.hypot(a.first - b.first, a.second - b.second)
                val steps = max(1, (dist / (r * 0.5f)).roundToInt())
                for (s in 1..steps) {
                    val t = s.toFloat() / steps
                    stamp(
                        b.first + (a.first - b.first) * t,
                        b.second + (a.second - b.second) * t,
                        r, erase
                    )
                }
            }
        }
        // fast=true：手指还在移动，只改蒙版、不生成预览 PNG。
        // 全分辨率 PNG 编码 + 跨通道回传 + 解码是「手停了还在走旧轨迹」的根源，
        // 这里改成纯内存操作（微秒级），画面由 Dart 侧本地轨迹 + 低频预览刷新同步。
        return if (fast) mapOf("ok" to true) else mapOf("preview" to renderPreview(0))
    }

    private fun stamp(cx: Float, cy: Float, r: Float, erase: Boolean) {
        val x0 = (cx - r).toInt().coerceAtLeast(0)
        val x1 = (cx + r).toInt().coerceAtMost(mw - 1)
        val y0 = (cy - r).toInt().coerceAtLeast(0)
        val y1 = (cy + r).toInt().coerceAtMost(mh - 1)
        val r2 = r * r
        for (y in y0..y1) {
            for (x in x0..x1) {
                val dx = x - cx
                val dy = y - cy
                if (dx * dx + dy * dy <= r2) {
                    mask[y * mw + x] = if (erase) 0.toByte() else 255.toByte()
                }
            }
        }
    }

    /** 魔棒：从点的颜色出发，把颜色相近的连通区域整片抠掉。 */
    fun magicWand(x: Float, y: Float, tolerance: Int = 34): Map<String, Any> {
        if (mask.isEmpty()) return emptyMap()
        val sx = x.toInt().coerceIn(0, mw - 1)
        val sy = y.toInt().coerceIn(0, mh - 1)
        pushUndo()

        val px = IntArray(mw * mh)
        frames[0].getPixels(px, 0, mw, 0, 0, mw, mh)
        val target = px[sy * mw + sx]
        val tr = (target shr 16) and 0xFF
        val tg = (target shr 8) and 0xFF
        val tb = target and 0xFF

        val visited = BooleanArray(mw * mh)
        val stack = IntArray(mw * mh)
        var top = 0
        stack[top++] = sy * mw + sx
        visited[sy * mw + sx] = true

        while (top > 0) {
            val idx = stack[--top]
            val p = px[idx]
            val dr = ((p shr 16) and 0xFF) - tr
            val dg = ((p shr 8) and 0xFF) - tg
            val db = (p and 0xFF) - tb
            if (dr * dr + dg * dg + db * db > tolerance * tolerance * 3) continue

            mask[idx] = 0
            val cx = idx % mw
            val cy = idx / mw
            if (cx > 0 && !visited[idx - 1]) {
                visited[idx - 1] = true; stack[top++] = idx - 1
            }
            if (cx < mw - 1 && !visited[idx + 1]) {
                visited[idx + 1] = true; stack[top++] = idx + 1
            }
            if (cy > 0 && !visited[idx - mw]) {
                visited[idx - mw] = true; stack[top++] = idx - mw
            }
            if (cy < mh - 1 && !visited[idx + mw]) {
                visited[idx + mw] = true; stack[top++] = idx + mw
            }
        }
        return mapOf("preview" to renderPreview(0))
    }

    fun undo(): Map<String, Any> {
        if (undoStack.isNotEmpty()) mask = undoStack.removeLast()
        return mapOf("preview" to renderPreview(0))
    }

    fun resetMask(): Map<String, Any> {
        if (mask.isNotEmpty()) {
            pushUndo()
            java.util.Arrays.fill(mask, 255.toByte())
        }
        return mapOf("preview" to renderPreview(0))
    }

    /**
     * 手动裁剪（老板 2026-11-21 加）：把当前所有帧和蒙版裁到指定矩形（图片像素坐标）。
     * 预览/导出/继续修图全都读 frames + mask + srcPath，这里一起更新，后续自动一致。
     * 裁剪后 union 缓存清空、基于新图重算（紧贴裁剪后的主体）；
     * 裁剪会改变蒙版尺寸，旧撤销点尺寸对不上，全部丢弃。
     */
    fun cropRegion(x: Int, y: Int, w: Int, h: Int): Map<String, Any> {
        require(frames.isNotEmpty()) { "还没有图" }
        if (mw <= 0 || mh <= 0) return currentResult("图片还没准备好")
        val x0 = x.coerceIn(0, mw - 1)
        val y0 = y.coerceIn(0, mh - 1)
        val w0 = w.coerceIn(1, mw - x0)
        val h0 = h.coerceIn(1, mh - y0)

        // 逐帧裁剪（createBitmap 总是返回新对象，旧帧可安全回收）
        val newFrames = ArrayList<Bitmap>(frames.size)
        for (f in frames) newFrames.add(Bitmap.createBitmap(f, x0, y0, w0, h0))
        frames.forEach { if (!it.isRecycled) it.recycle() }
        frames = newFrames

        // 蒙版同步裁剪
        val newMask = ByteArray(w0 * h0)
        for (row in 0 until h0) {
            System.arraycopy(mask, (y0 + row) * mw + x0, newMask, row * w0, w0)
        }
        mask = newMask
        mw = w0
        mh = h0

        // 把裁剪后的第 1 帧写成新的原图，更新 srcPath —— 「继续修图」打开的就是裁剪后的图。
        try {
            val dir = workDir ?: File(context.cacheDir, "cutout_${System.nanoTime()}").apply { mkdirs() }
            val originFile = File(dir, "crop_origin_${System.nanoTime()}.png")
            FileOutputStream(originFile).use { frames[0].compress(Bitmap.CompressFormat.PNG, 100, it) }
            srcPath = originFile.absolutePath
        } catch (_: Throwable) {
        }

        undoStack.clear()
        unionCache = null
        unionDone = false

        return mapOf(
            "preview" to renderPreview(0),
            "frames" to frames.indices.map { renderPreview(it) },
            "width" to mw,
            "height" to mh,
            "note" to "已裁剪到 ${w0}×${h0} 像素",
            "error" to ""
        )
    }

    // ---------------------------------------------------------------- 导出

    /** 动画播放用：把所有帧套上当前蒙版，返回 PNG 路径列表。 */
    fun renderAll(): List<String> = frames.indices.map { renderPreview(it) }

    /** 各帧主体外接框的并集（基于原图 alpha，不被蒙版误裁），一次算完缓存。 */
    private fun union(): Rect? {
        if (unionDone) return unionCache
        unionDone = true
        var b: Rect? = null
        for (f in frames) {
            val c = contentBounds(f) ?: continue
            b = if (b == null) c else Rect(
                min(b.left, c.left), min(b.top, c.top),
                max(b.right, c.right), max(b.bottom, c.bottom)
            )
        }
        unionCache = b
        return b
    }

    /** 一张图里真正有内容（alpha>6%）的区域。 */
    private fun contentBounds(bmp: Bitmap): Rect? {
        val w = bmp.width
        val h = bmp.height
        if (w <= 0 || h <= 0) return null
        val px = IntArray(w * h)
        bmp.getPixels(px, 0, w, 0, 0, w, h)
        var minX = w
        var minY = h
        var maxX = -1
        var maxY = -1
        for (y in 0 until h) {
            val row = y * w
            for (x in 0 until w) {
                if ((px[row + x] ushr 24) > 16) {
                    if (x < minX) minX = x
                    if (x > maxX) maxX = x
                    if (y < minY) minY = y
                    if (y > maxY) maxY = y
                }
            }
        }
        if (maxX < 0) return null
        return Rect(minX, minY, maxX + 1, maxY + 1)
    }

    /** 把图裁到指定矩形（基于原图画布平移，纯透明处自然留空）。 */
    private fun crop(src: Bitmap, r: Rect): Bitmap {
        val w = r.width()
        val h = r.height()
        if (w <= 0 || h <= 0) return src
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        Canvas(out).drawBitmap(src, (-r.left).toFloat(), (-r.top).toFloat(), null)
        return out
    }

    /** 把当前蒙版套到某一帧上，写一张临时 PNG，返回路径给 Flutter 显示。 */
    fun renderPreview(index: Int): String {
        val dir = workDir ?: File(context.cacheDir, "cutout").apply { mkdirs() }
        val i = index.coerceIn(0, frames.size - 1)
        var bmp = applyMask(frames[i])
        val u = union()
        if (u != null) {
            val c = crop(bmp, u)
            if (c !== bmp) {
                bmp.recycle()
                bmp = c
            }
        }
        // 编辑期预览降采样到长边 900：PNG 编码 / 回传 / 解码都快几倍，
        // 笔刷刷新才跟得上手。导出 commit() 仍走全分辨率，成品不受影响。
        val longest = max(bmp.width, bmp.height)
        if (longest > 900) {
            val k = 900f / longest
            val small = Bitmap.createScaledBitmap(
                bmp,
                (bmp.width * k).roundToInt().coerceAtLeast(1),
                (bmp.height * k).roundToInt().coerceAtLeast(1),
                true
            )
            if (small !== bmp) {
                bmp.recycle()
                bmp = small
            }
        }
        val f = File(dir, "p${previewSeq++}_$i.png")
        FileOutputStream(f).use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
        if (bmp !== frames[i]) bmp.recycle()
        return f.absolutePath
    }

    private fun applyMask(src: Bitmap): Bitmap {
        if (mask.isEmpty()) return src
        val w = src.width
        val h = src.height
        val px = IntArray(w * h)
        src.getPixels(px, 0, w, 0, 0, w, h)
        val mxs = mw.toFloat() / w
        val mys = mh.toFloat() / h
        for (y in 0 until h) {
            val my = (y * mys).toInt().coerceIn(0, mh - 1)
            for (x in 0 until w) {
                val mx = (x * mxs).toInt().coerceIn(0, mw - 1)
                val a = (mask[my * mw + mx].toInt() and 0xFF) * (px[y * w + x] ushr 24) / 255
                px[y * w + x] = (px[y * w + x] and 0x00FFFFFF) or (a shl 24)
            }
        }
        return Bitmap.createBitmap(px, w, h, Bitmap.Config.ARGB_8888)
    }

    /**
     * 保存到 App 私有目录：静图返回文件路径，动图返回帧目录。
     * targetPath 非空 = 「继续修图」覆盖原插图（不新建）；为空 = 首次抠图新建。
     * 不管哪种，都会把原图存进插图目录，方便下次「继续修图」重新打开。
     */
    fun commit(targetPath: String? = null): Map<String, Any> {
        require(frames.isNotEmpty()) { "还没有图" }
        val root = File(context.filesDir, "stickers").apply { mkdirs() }

        if (animated) {
            val dir = if (targetPath != null && File(targetPath).isDirectory) {
                // 继续修图：覆盖原目录，先清掉旧帧（保留 origin），再写新帧
                val d = File(targetPath)
                d.listFiles()?.forEach {
                    if (it.name.endsWith(".png") && !it.name.startsWith("origin")) it.delete()
                }
                d
            } else {
                File(root, "c_${System.currentTimeMillis()}").apply { mkdirs() }
            }
            // 存原图（继续修图时打开它重新抠）
            saveOrigin(File(dir, "origin"))
            val u = union()
            frames.forEachIndexed { i, f ->
                var b = applyMask(f)
                if (u != null) {
                    val c = crop(b, u)
                    if (c !== b) {
                        b.recycle()
                        b = c
                    }
                }
                FileOutputStream(File(dir, "f%02d.png".format(i))).use {
                    b.compress(Bitmap.CompressFormat.PNG, 100, it)
                }
                if (b !== f) b.recycle()
            }
            return mapOf("path" to dir.absolutePath, "animated" to true, "frames" to frames.size)
        }

        val out = if (targetPath != null && !File(targetPath).isDirectory) {
            File(targetPath)
        } else {
            File(root, "c_${System.currentTimeMillis()}.png")
        }
        // 存原图（成品同级，命名为 .origin.png），继续修图时打开它
        saveOrigin(File(out.parentFile, out.name + ".origin.png"))
        var b = applyMask(frames[0])
        val u = union()
        if (u != null) {
            val c = crop(b, u)
            if (c !== b) {
                b.recycle()
                b = c
            }
        }
        FileOutputStream(out).use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
        if (b !== frames[0]) b.recycle()
        return mapOf("path" to out.absolutePath, "animated" to false, "frames" to 1)
    }

    /** 把原图复制进插图目录（覆盖也不影响；源不存在就跳过，绝不报错）。 */
    private fun saveOrigin(dest: File) {
        val src = srcPath ?: return
        try {
            val f = File(src)
            if (!f.exists()) return
            dest.parentFile?.mkdirs()
            f.copyTo(dest, overwrite = true)
        } catch (_: Throwable) {
        }
    }

    // ---------------------------------------------- AI 精修（跑在独立进程）

    /**
     * 给独立进程用：只负责「载入原图 → 1024 推理 → 把 alpha 蒙版写进文件」。
     * 主进程完全不加载 44MB 模型、不分配 1024 张量，所以 AI 精修再怎么吃内存
     * 也只会杀掉子进程，主 App 不会闪退。
     */
    /** 独立进程可先单独加载模型并打点，区分「加载模型慢」还是「推理慢」。 */
    fun ensureModelReady() {
        ensureSession()
    }

    fun runAiToFile(path: String, mode: Int): Boolean {
        require(frames.isNotEmpty()) { "还没打开图片" }
        System.gc()
        ensureSession()
        val prob = infer(frames[0])
        var m = buildMask(prob, mode)
        val cov = coverage(m)
        if (cov < 0.012f || cov > 0.988f) return false
        m = refineWithBackground(m)
        val f = File(path)
        f.parentFile?.mkdirs()
        DataOutputStream(FileOutputStream(f)).use { ds ->
            ds.writeInt(mw)
            ds.writeInt(mh)
            ds.write(m)
        }
        return true
    }

    /** 主进程读回子进程算好的蒙版，替换当前 mask 并出预览。 */
    fun applyAiMaskFile(path: String): Map<String, Any> {
        val f = File(path)
        if (!f.exists()) return currentResult("AI 结果没拿到，已保留当前抠好的图")
        val m = try {
            DataInputStream(f.inputStream()).use { ds ->
                val w = ds.readInt()
                val h = ds.readInt()
                val bytes = ByteArray(w * h)
                ds.readFully(bytes)
                if (w == mw && h == mh && bytes.size == mask.size) bytes else null
            }
        } catch (_: Throwable) {
            null
        }
        f.delete()
        if (m == null) return currentResult("AI 结果尺寸对不上，已保留当前抠好的图")
        mask = m
        // 填洞 / 去噪点，让 AI 结果边缘更干净（不会动大块主体）。
        mask = cleanup(mask)
        undoStack.clear() // 手动修过的旧撤销点全部释放，省下几十 MB
        return mapOf(
            "preview" to renderPreview(0),
            "frames" to frames.indices.map { renderPreview(it) },
            "engine" to "ai",
            "note" to "AI 已自动识别主体",
            "coverage" to coverage(mask),
            "error" to ""
        )
    }

    /** AI 没成功时原样返回当前结果：绝对不覆盖用户已经手动修好的蒙版。 */
    fun currentResult(note: String): Map<String, Any> = mapOf(
        "preview" to renderPreview(0),
        "frames" to frames.indices.map { renderPreview(it) },
        "engine" to "manual",
        "note" to note,
        "coverage" to coverage(mask),
        "error" to ""
    )

    fun clear() {
        frames.forEach { if (!it.isRecycled) it.recycle() }
        frames.clear()
        mask = ByteArray(0)
        undoStack.clear()
        workDir?.deleteRecursively()
        workDir = null
        previewSeq = 0
        unionCache = null
        unionDone = false
        animated = false
        srcPath = null
        // 注意：静态 session 不在这里关，跨页面复用，避免反复加载 44MB 模型 / native OOM。
    }
}
