package com.sunny.clean_tide

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

/**
 * 插图从相册导入 + 端上抠图。
 *
 * - pickImage：系统「打开文档」选图，复制到 App 私有目录（不需要存储权限）。
 * - cutBegin / cutAuto / cutStroke / cutWand / cutUndo / cutReset / cutRenderAll / cutCommit：
 *   交给 CutoutEngine 在后台线程跑（44MB 模型推理在主线程会卡死界面）。
 * - 选进来的图不满意就长按删除，Dart 侧删文件/目录即可。
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.sunny.clean_tide/sticker"
        private const val REQ_PICK = 1001
    }

    private var pendingResult: MethodChannel.Result? = null

    /** 抠图是串行的：一次只跑一个任务，避免多张图同时抢内存。 */
    private val worker = Executors.newSingleThreadExecutor()
    private var engine: CutoutEngine? = null
    private var sourcePath: String? = null // AI 精修要传给独立进程的原图路径

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val cut = CutoutEngine(applicationContext)
        engine = cut
        // 2026-11-19：主进程跑模型两版都闪退（与模型大小无关，是主进程内存环境的死穴），
        // 彻底回到 :ai_cut 独立进程。App 一启动就让独立进程后台预热模型，
        // 进抠图页时那边已就绪 → 快速出结果；进程崩了也绝不连累主界面。
        try {
            startService(Intent(this, AiCutService::class.java).apply { putExtra("warmup", true) })
        } catch (_: Throwable) {
        }

        // ── 桌面卡片：Flutter 推数据过来就存下并立刻重画 ──
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.sunny.clean_tide/widget")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "update" -> {
                        @Suppress("UNCHECKED_CAST")
                        val m = call.arguments as? Map<String, Any?> ?: emptyMap()
                        WidgetStore.save(applicationContext, WidgetStore.fromMap(applicationContext, m))
                        WeatherWidgetProvider.schedule(applicationContext)
                        WeatherWidgetProvider.refreshNow(applicationContext)
                        result.success(null)
                    }
                    "refresh" -> {
                        WeatherWidgetProvider.schedule(applicationContext)
                        WeatherWidgetProvider.refreshNow(applicationContext)
                        result.success(null)
                    }
                    "openAppSettings" -> {
                        // 荣耀 70 Pro：引导去「应用启动管理」允许自启动 / 后台活动
                        try {
                            val i = Intent(
                                android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(i)
                        } catch (_: Throwable) {
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        // App 每次启动都把 15 分钟刷新闹钟排上（没添加卡片也无害）
        WeatherWidgetProvider.schedule(applicationContext)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickImage" -> {
                        pendingResult?.success(null)
                        pendingResult = result
                        val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                            type = "image/*"
                            addCategory(Intent.CATEGORY_OPENABLE)
                        }
                        try {
                            startActivityForResult(
                                Intent.createChooser(intent, "选一张插图"),
                                REQ_PICK
                            )
                        } catch (e: Exception) {
                            pendingResult = null
                            result.success(null)
                        }
                    }
                    "deleteFile" -> {
                        val path = call.argument<String>("path")
                        val ok = try {
                            if (path == null) false else File(path).delete()
                        } catch (e: Exception) {
                            false
                        }
                        result.success(ok)
                    }

                    // ------------------------------------------------ 端上抠图
                    "cutBegin" -> runCut(result) {
                        val p = call.argument<String>("path") ?: ""
                        sourcePath = p
                        cut.begin(p)
                    }
                    "cutAuto" -> runCut(result) {
                        val mode = (call.argument<Number>("mode") ?: 0).toInt()
                        val ai = call.argument<Boolean>("ai") ?: false
                        // 2026-11-19：主进程跑模型两版都闪退，回到独立进程。
                        // AI 失败/超时不再保留原图，而是降级智能抠图（保证有变化）+ 写明原因。
                        if (ai) aiRefine(cut, mode) else cut.autoCut(mode, false)
                    }
                    "cutPreview" -> runCut(result) {
                        mapOf("preview" to cut.renderPreview(0))
                    }
                    "cutStroke" -> runCut(result) {
                        @Suppress("UNCHECKED_CAST")
                        val flat = (call.argument<List<Double>>("points") ?: emptyList())
                            .map { it.toFloat() }
                        val pts = ArrayList<Pair<Float, Float>>(flat.size / 2)
                        var i = 0
                        while (i + 1 < flat.size) {
                            pts.add(flat[i] to flat[i + 1])
                            i += 2
                        }
                        cut.stroke(
                            pts,
                            (call.argument<Double>("radius") ?: 28.0).toFloat(),
                            call.argument<Boolean>("erase") ?: true,
                            call.argument<Boolean>("newStroke") ?: true,
                            call.argument<Boolean>("fast") ?: false
                        )
                    }
                    "cutWand" -> runCut(result) {
                        cut.magicWand(
                            (call.argument<Double>("x") ?: 0.0).toFloat(),
                            (call.argument<Double>("y") ?: 0.0).toFloat()
                        )
                    }
                    "cutUndo" -> runCut(result) { cut.undo() }
                    "cutReset" -> runCut(result) { cut.resetMask() }
                    "cutCrop" -> runCut(result) {
                        cut.cropRegion(
                            (call.argument<Number>("x") ?: 0).toInt(),
                            (call.argument<Number>("y") ?: 0).toInt(),
                            (call.argument<Number>("w") ?: 0).toInt(),
                            (call.argument<Number>("h") ?: 0).toInt()
                        )
                    }
                    "cutRenderAll" -> runCut(result) { cut.renderAll() }
                    "cutCommit" -> runCut(result) { cut.commit() }
                    "cutCommitTo" -> runCut(result) {
                        val target = call.argument<String>("target") ?: ""
                        cut.commit(if (target.isEmpty()) null else target)
                    }
                    "cutCancel" -> runCut(result) {
                        cut.clear()
                        true
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * AI 精修：:ai_cut 独立进程跑 u2netp，文件回传蒙版。主进程绝不加载模型（会闪退）。
     * 2026-11-19 关键改进：AI 没出结果时不再「保留原图」，而是降级到智能抠图，
     * 保证用户看到的图一定有变化，并把失败的真实原因写进 note 供页面显示、便于定位。
     */
    private fun aiRefine(cut: CutoutEngine, mode: Int): Map<String, Any> {
        val src = sourcePath
        if (src == null) return cut.autoCut(mode, false).toMutableMap().apply {
            put("note", "没拿到原图，已用智能抠图处理")
        }

        // AI 没成功时的统一兜底：跑智能抠图（有实际变化），写明原因。
        fun fallback(reason: String): Map<String, Any> =
            cut.autoCut(mode, false).toMutableMap().apply {
                put("note", "$reason，已自动改用智能抠图（可用橡皮/魔棒继续修边）")
            }

        val dir = File(cacheDir, "ai_cut").apply { mkdirs() }
        val cacheF = File(dir, "ok_${(src + "_" + mode).hashCode()}.bin")
        val maskF = File(dir, "mask.bin")
        val metaF = File(dir, "meta.txt")

        // 同一张图、同一档位算成功过：直接复用缓存，秒出。
        if (cacheF.exists() && cacheF.length() > 8) {
            try { cacheF.copyTo(maskF, overwrite = true) } catch (_: Throwable) { }
            val hit = cut.applyAiMaskFile(maskF.absolutePath).toMutableMap()
            if (hit["engine"] == "ai") {
                hit["note"] = "AI 精修完成（复用上次结果 · 秒出）"
                return hit
            }
            cacheF.delete()
        }

        maskF.delete()
        metaF.delete()

        val intent = Intent(this, AiCutService::class.java).apply {
            putExtra("src", src)
            putExtra("mask", maskF.absolutePath)
            putExtra("meta", metaF.absolutePath)
            putExtra("mode", mode)
        }
        try {
            startService(intent)
        } catch (e: Throwable) {
            return fallback("AI 服务启动失败（${e.message ?: "未知"}）")
        }

        // u2netp 模型 4.7MB，预热后约 1-2 秒；10 秒还没结果基本是进程没起来，
        // 果断降级智能抠图，不让用户干等（失败原因会写进 note）。
        val t0 = System.currentTimeMillis()
        val deadline = t0 + 25_000L
        var meta = ""
        // 只在最终结果（ok / fail:）出现时才停；step: 是过程中的进度标记，继续等。
        while (System.currentTimeMillis() < deadline) {
            if (metaF.exists()) {
                val m = try { metaF.readText().trim() } catch (_: Throwable) { "" }
                if (m == "ok" || m.startsWith("fail:")) { meta = m; break }
            }
            try { Thread.sleep(50) } catch (_: Throwable) { break }
        }
        val secs = (System.currentTimeMillis() - t0) / 1000
        if (meta.isEmpty() && metaF.exists()) {
            // 超时了，读最后一步进度，写进 note 供定位（老板截图就能看到卡在哪）。
            meta = try { metaF.readText().trim() } catch (_: Throwable) { "" }
        }
        metaF.delete()

        return when {
            meta == "ok" -> {
                try { maskF.copyTo(cacheF, overwrite = true) } catch (_: Throwable) { }
                val out = cut.applyAiMaskFile(maskF.absolutePath).toMutableMap()
                if (out["engine"] == "ai") {
                    out["note"] = "AI 精修完成（${secs}秒），主体边缘已重新识别"
                    out
                } else {
                    cacheF.delete()
                    fallback("AI 结果尺寸对不上（${secs}秒）")
                }
            }
            meta.startsWith("fail:") ->
                fallback("AI 失败（${meta.removePrefix("fail:")} · ${secs}秒）")
            meta.startsWith("step:") ->
                fallback("AI 卡在「${meta.removePrefix("step:")}」(${secs}秒，子进程中途停住)")
            else -> fallback("AI 超时（${secs}秒，子进程没启动或没回话）")
        }
    }

    private fun runCut(result: MethodChannel.Result, block: () -> Any?) {
        worker.execute {
            val out: Any?
            try {
                out = block()
            } catch (e: Throwable) {
                runOnUiThread { result.error("cutout", e.message ?: "抠图失败", null) }
                return@execute
            }
            runOnUiThread { result.success(out) }
        }
    }

    override fun onDestroy() {
        try {
            engine?.clear()
        } catch (_: Throwable) {
        }
        worker.shutdownNow()
        super.onDestroy()
    }

    @Suppress("OVERRIDE_DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_PICK) return
        val result = pendingResult ?: return
        pendingResult = null

        val uri: Uri? = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            val dir = File(filesDir, "stickers").apply { mkdirs() }
            val out = File(dir, "s_${UUID.randomUUID()}.img")
            contentResolver.openInputStream(uri)?.use { input ->
                out.outputStream().use { output -> input.copyTo(output) }
            } ?: run {
                result.success(null)
                return
            }
            result.success(out.absolutePath)
        } catch (e: Exception) {
            result.success(null)
        }
    }
}
