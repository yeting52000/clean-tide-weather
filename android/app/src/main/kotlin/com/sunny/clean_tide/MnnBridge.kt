package com.sunny.clean_tide

import android.graphics.Bitmap

/**
 * MNN 推理桥接（替代 ONNX Runtime）。
 *
 * ORT 在这台荣耀 arm64 真机上 s.run() 卡死（桌面 x86 正常，换版本/线程/架构都无效），
 * 换成腾讯 MNN —— 纯 C++、无第三方依赖、专为国产机优化，从 native 实现上绕开问题。
 *
 * native 层只做「填张量 → 推理 → 取输出 → 归一化」，本类负责把 Bitmap
 * 预处理成 NCHW + 归一化 float 数组（严格照搬桌面 verify.py 与旧 infer()）。
 */
object MnnBridge {
    private const val SIZE = 320

    /**
     * 2026-11-19 v1.1.45 加固：加载失败不再让 init 直接炸掉（那会变成 NoClassDefFoundError
     * 掩盖真实原因），而是记下真实错误；调用 native 前先 requireLoaded，
     * 失败时抛出的就是 dlopen 的原始报错，页面 note 能直接看到病根。
     */
    @Volatile
    var loadError: String? = null
        private set

    private val loadOk: Boolean = try {
        System.loadLibrary("mnn_bridge")
        true
    } catch (t: Throwable) {
        loadError = "libmnn_bridge 加载失败: ${t.message ?: t.javaClass.simpleName}"
        false
    }

    /** native 方法可用才继续；不可用抛带真实原因的异常（给 note 显示病根）。 */
    fun requireLoaded() {
        if (!loadOk) throw IllegalStateException(loadError ?: "libmnn_bridge 未加载")
    }

    /** 进程级加载模型；成功返回 true。可重复调用（native 侧有缓存）。 */
    external fun nativeLoad(modelPath: String): Boolean

    /** 输入 3*320*320 的 NCHW float，输出 320*320 概率图；失败返回空数组。 */
    external fun nativeInfer(input: FloatArray): FloatArray

    private val mean = floatArrayOf(0.485f, 0.456f, 0.406f)
    private val std = floatArrayOf(0.229f, 0.224f, 0.225f)

    /**
     * 把模型文件从 assets 拷到 filesDir 并返回路径（MNN 需要真实文件路径）。
     * 同时清理上一代 ORT 模型缓存（升级后白占空间）。
     */
    fun ensureModel(context: android.content.Context, assetName: String): String {
        for (legacy in arrayOf("u2netp.onnx", "silueta.onnx", "isnet_anime.onnx")) {
            try { java.io.File(context.filesDir, legacy).delete() } catch (_: Throwable) { }
        }
        val f = java.io.File(context.filesDir, assetName)
        if (!f.exists() || f.length() < 1024 * 1024) {
            context.assets.open(assetName).use { input ->
                java.io.FileOutputStream(f).use { out -> input.copyTo(out, 1 shl 16) }
            }
        }
        return f.absolutePath
    }

    /** 推理一张图，返回 SIZE*SIZE 概率图；失败抛异常由调用方兜底。 */
    fun infer(bmp: Bitmap): FloatArray {
        val scaled = Bitmap.createScaledBitmap(bmp, SIZE, SIZE, true)
        val px = IntArray(SIZE * SIZE)
        scaled.getPixels(px, 0, SIZE, 0, 0, SIZE, SIZE)
        scaled.recycle()

        val n = SIZE * SIZE
        val input = FloatArray(3 * n)
        for (c in 0 until 3) {
            val sh = 16 - 8 * c // R=16, G=8, B=0（ARGB_8888）
            val m = mean[c]
            val sd = std[c]
            for (i in 0 until n) {
                val ch = ((px[i] shr sh) and 0xFF).toFloat() / 255f
                input[c * n + i] = (ch - m) / sd
            }
        }
        val out = nativeInfer(input)
        if (out.size != n) throw IllegalStateException("MNN 推理无输出")
        return out
    }
}
