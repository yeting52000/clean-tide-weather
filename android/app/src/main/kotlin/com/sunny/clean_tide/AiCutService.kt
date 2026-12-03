package com.sunny.clean_tide

import android.app.Service
import android.content.Intent
import android.os.IBinder
import java.io.File

/**
 * AI 精修独立进程（2026-11-11 起）。
 *
 * 模型（2026-11-18 起为通用 silueta，输入 [1,3,320,320]）在手机上 native 峰值内存
 * 较高；之前放在主进程跑，用户手动修过图（蒙版副本 + 预览位图占着内存）后再点
 * 「AI 精修」就会被系统直接杀掉进程 —— 表现是「转圈后闪退」，Java 层 catch 不到。
 *
 * 这里把推理整个挪到 :ai_cut 进程：它有自己独立的内存配额，就算被系统回收，
 * 主 App 也只是等不到结果、原样保留用户手动修好的图，绝不会闪退。
 * 结果通过文件回传（mask.bin + meta.txt），不走 Binder，避免 1MB 限制。
 */
class AiCutService : Service() {

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // 预热请求（App 启动时发）：只在独立进程里把 44MB 模型加载进 session 内存，
        // 不做推理、不回传文件。模型常驻在 companion 的 sharedSession 里，
        // 后面真正推理时直接命中 → 2 秒出结果，不用再冷启动加载。
        if (intent?.getBooleanExtra("warmup", false) == true) {
            Thread {
                try {
                    CutoutEngine(applicationContext).warmup()
                } catch (_: Throwable) {
                }
            }.start()
            return START_STICKY
        }

        val src = intent?.getStringExtra("src")
        val maskPath = intent?.getStringExtra("mask")
        val metaPath = intent?.getStringExtra("meta")
        val mode = intent?.getIntExtra("mode", 0) ?: 0

        if (src == null || maskPath == null || metaPath == null) {
            stopSelf(startId)
            return START_NOT_STICKY
        }

        Thread {
            // 2026-11-19 分步进度：每完成一步就写 meta，超时后主进程据此定位卡在哪一步。
            // 注意只写「进行中」标记，最终成功/失败会覆盖。
            fun mark(s: String) {
                try { File(metaPath).writeText("step:$s") } catch (_: Throwable) { }
            }
            mark("started")
            var result = "ok"
            try {
                mark("creating_engine")
                val engine = CutoutEngine(applicationContext)
                mark("decoding_image")
                engine.beginForAi(src)
                mark("loading_model")
                engine.ensureModelReady()
                mark("inferring")
                if (!engine.runAiToFile(maskPath, mode)) {
                    result = "fail:模型没认出主体"
                    try { File(maskPath).delete() } catch (_: Throwable) { }
                }
                engine.clear()
            } catch (t: Throwable) {
                result = "fail:${t.message ?: t.javaClass.simpleName}"
            }
            try {
                File(metaPath).writeText(result)
            } catch (_: Throwable) {
            }
        }.start()

        // START_STICKY：让进程尽量活着，预热加载的模型 session 常驻，
        // 下次抠图直接命中不重复加载。内存紧张时系统仍可回收，主界面不受影响。
        return START_STICKY
    }
}
