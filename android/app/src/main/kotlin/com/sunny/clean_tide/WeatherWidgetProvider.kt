package com.sunny.clean_tide

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.widget.RemoteViews
import java.util.concurrent.ConcurrentHashMap

/**
 * 荣耀 / 安卓桌面卡片。
 *
 * 刷新来源（老板 2026-11-12 要求「别卡住一个数据不变」）：
 *  ① App 打开 / 换地点 / 换插图 → Flutter 推数据，立刻重画
 *  ② 点一下卡片 → 立刻重新联网 + 重画
 *  ③ 后台闹钟 15 分钟一次（系统 updatePeriodMillis 30 分钟兜底）
 *  ④ 开机、时间/时区变化 → 重新排闹钟 + 刷新
 * 联网失败时保留上次数据，但卡片底部「更新于 HH:MM」会标旧，不会假装是实时。
 */
class WeatherWidgetProvider : AppWidgetProvider() {

    companion object {
        const val ACTION_REFRESH = "com.sunny.clean_tide.WIDGET_REFRESH"
        // 点按单独一个 action：只有用户手动点卡片才给「提亮 + 刷新中」反馈，
        // 15 分钟闹钟的后台刷新不该闪一下提亮（会显得卡片自己乱跳）。
        const val ACTION_TAP = "com.sunny.clean_tide.WIDGET_TAP"
        private const val ALARM_MS = 15 * 60 * 1000L

        private fun alarmIntent(ctx: Context): PendingIntent =
            PendingIntent.getBroadcast(
                ctx, 22,
                Intent(ctx, WeatherWidgetProvider::class.java).setAction(ACTION_REFRESH),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

        /** 排一个 15 分钟的重复闹钟（先取消旧的，避免越排越多）。 */
        fun schedule(ctx: Context) {
            try {
                val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                val pi = alarmIntent(ctx)
                am.cancel(pi)
                am.setInexactRepeating(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    SystemClock.elapsedRealtime() + ALARM_MS,
                    ALARM_MS,
                    pi,
                )
            } catch (_: Throwable) {
            }
        }

        /** 供 MainActivity 调用：Flutter 推数据或手动点「立即刷新」时重画。 */
        fun refreshNow(ctx: Context) {
            refreshAndSettle(ctx, null, null)
        }

        /**
         * 立即按当前尺寸重画一次，并在 ~700ms 后再重画一次。
         * 某些桌面（荣耀 / EMUI）在「刚放置 / 刚缩放」的瞬间先给默认尺寸、随后才给真实格子
         * 尺寸；延迟这一次能拿到真实尺寸，配合 ImageView 的 fitCenter 即可精确填满且绝不拉伸。
         * 关键：第二次重刷只在「尺寸真的变了」时才覆盖，绝不用默认下限（180×110）覆盖已经
         * 画好的真实尺寸——否则会退回成「细长条」（老板 11-13 实测）。
         */
        private fun refreshAndSettle(ctx: Context, ids: IntArray?, options: Bundle? = null) {
            Thread {
                try {
                    refreshAll(ctx, ids, options)
                    Thread.sleep(700)
                    refreshAll(ctx, ids, null)
                } catch (_: Throwable) {
                }
            }.start()
        }

        /** 每个 widget 最近一次「真实」渲染尺寸；用来挡掉桌面偶发的默认下限覆盖。 */
        private val lastDims = ConcurrentHashMap<Int, Pair<Int, Int>>()
        private const val DEF_W = 180
        private const val DEF_H = 110

        // 动图帧循环（仅插图是 >1 帧序列时开启；app 进程存活期间桌面卡片也动起来）。
        // 关键：循环跑在独立后台线程（HandlerThread），绝不占主线程 —— 否则每帧重绘
        // 会拖垮 App（ANR / 卡死）和卡片点击响应。
        private var frameThread: HandlerThread? = null
        private var frameHandler: Handler? = null
        private var frameRunnable: Runnable? = null
        private var framePerTarget: List<List<Bitmap>>? = null
        private var frameTargets: IntArray = intArrayOf()
        // 最近一次成功贴帧的时刻：亮屏重新点火时用来判断循环是不是还活着，
        // 活着就别重复预渲染（省电）；卡住 / 进程被回收才真正重启。
        @Volatile
        private var lastFrameAt = 0L
        // 动图帧循环：预渲染后每帧只贴图，间隔压到 ~100ms，既不掉帧也不卡主线程。
        private const val FRAME_MS = 100L
        // 动图帧最长边封顶 + 最多帧数，内存可控（桌面卡本来就小，画太大纯浪费）。
        private const val ANIM_CAP = 480
        private const val ANIM_MAX_FRAMES = 48

        /** 取帧循环专用后台 Handler（懒创建、进程内复用，不反复建线程）。 */
        private fun animHandler(): Handler {
            val t = frameThread ?: HandlerThread("widget-anim").also { it.start() }
            frameThread = t
            return frameHandler ?: Handler(t.looper).also { frameHandler = it }
        }

        private fun sizeOf(mgr: AppWidgetManager, id: Int, opt: Bundle): Pair<Int, Int> {
            var wDp = opt.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)
            var hDp = opt.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 150)
            // 桌面给到默认下限、但我们之前已经用更大的真实尺寸画过 → 别退回成细长条。
            val stored = lastDims[id]
            if (wDp == DEF_W && hDp == DEF_H && stored != null) {
                if (stored.first > DEF_W || stored.second > DEF_H) {
                    wDp = stored.first
                    hDp = stored.second
                }
            }
            if (!(wDp == DEF_W && hDp == DEF_H)) lastDims[id] = Pair(wDp, hDp)
            return Pair(wDp, hDp)
        }

        private fun tapIntent(ctx: Context, id: Int): PendingIntent =
            PendingIntent.getBroadcast(
                ctx, 11 + id,
                Intent(ctx, WeatherWidgetProvider::class.java).setAction(ACTION_TAP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

        private fun refreshAll(
            ctx: Context,
            ids: IntArray?,
            options: Bundle? = null,
            withAnim: Boolean = true,
        ): Boolean {
            val mgr = AppWidgetManager.getInstance(ctx)
            val targets = ids
                ?: mgr.getAppWidgetIds(ComponentName(ctx, WeatherWidgetProvider::class.java))
            if (targets.isEmpty()) return false

            // 后台自己拉一次天气；失败就保留上次数据，让时间戳如实变旧。
            var d = WidgetStore.load(ctx)
            val fresh = WidgetNetwork.fetch(d)
            val fetched = fresh != null
            if (fetched) {
                d = fresh!!
                WidgetStore.save(ctx, d)
            }

            val staleMin = if (d.updated > 0L) {
                (System.currentTimeMillis() - d.updated) / 60_000L
            } else {
                999L
            }
            val density = ctx.resources.displayMetrics.density

            for (id in targets) {
                // 缩放（onAppWidgetOptionsChanged）时优先用系统传入的「当前真实格子尺寸」newOptions；
                // 其余入口回退 getAppWidgetOptions()。荣耀等桌面会偶发给默认下限，用 lastDims 挡掉。
                val opt = options ?: mgr.getAppWidgetOptions(id)
                val (wDp, hDp) = sizeOf(mgr, id, opt)
                // 按当前档位真实像素重画。宽高必须用同一个比例夹上限，分别 coerceIn 会把宽高比拧掉。
                var wPx = (wDp * density).toInt().coerceAtLeast(200)
                var hPx = (hDp * density).toInt().coerceAtLeast(140)
                val cap = 900f / kotlin.math.max(wPx, hPx)
                if (cap < 1f) {
                    wPx = (wPx * cap).toInt().coerceAtLeast(200)
                    hPx = (hPx * cap).toInt().coerceAtLeast(140)
                }
                val bmp = WidgetArt.render(ctx, d, wPx, hPx, staleMin)

                val rv = RemoteViews(ctx.packageName, R.layout.weather_widget)
                // fitCenter：位图与格子比例一致时刚好填满；比例略差时等比居中、绝不拉伸变形。
                rv.setImageViewBitmap(R.id.card, bmp)
                rv.setOnClickPendingIntent(R.id.card, tapIntent(ctx, id))
                mgr.updateAppWidget(id, rv)
            }
            // 动图：插图是 >1 帧序列才开帧循环；否则回落静态首帧（停掉可能存在的旧循环）。
            // withAnim=false：点按反馈期间先别启动帧循环，否则「提亮/刷新中」会被下一帧盖掉。
            if (withAnim) startFrameLoop(ctx, d, staleMin, density)
            else stopFrameLoop()
            return fetched
        }

        /**
         * 只重画一次（不走联网），并可选地：① 提亮整卡（点按反馈）② 覆盖底部状态文案。
         * 用来在点刷新瞬间立刻给反馈、或刷新失败后给提示，都不必等网络。
         */
        private fun pushState(ctx: Context, pressed: Boolean, note: String?) {
            val mgr = AppWidgetManager.getInstance(ctx)
            val targets = mgr.getAppWidgetIds(
                ComponentName(ctx, WeatherWidgetProvider::class.java)
            )
            if (targets.isEmpty()) return
            val d = WidgetStore.load(ctx)
            val staleMin = if (d.updated > 0L) {
                (System.currentTimeMillis() - d.updated) / 60_000L
            } else {
                999L
            }
            val density = ctx.resources.displayMetrics.density
            for (id in targets) {
                val opt = mgr.getAppWidgetOptions(id)
                val (wDp, hDp) = sizeOf(mgr, id, opt)
                var wPx = (wDp * density).toInt().coerceAtLeast(200)
                var hPx = (hDp * density).toInt().coerceAtLeast(140)
                val cap = 900f / kotlin.math.max(wPx, hPx)
                if (cap < 1f) {
                    wPx = (wPx * cap).toInt().coerceAtLeast(200)
                    hPx = (hPx * cap).toInt().coerceAtLeast(140)
                }
                val bmp = WidgetArt.render(ctx, d, wPx, hPx, staleMin, 0, pressed, note)
                val rv = RemoteViews(ctx.packageName, R.layout.weather_widget)
                rv.setImageViewBitmap(R.id.card, bmp)
                rv.setOnClickPendingIntent(R.id.card, tapIntent(ctx, id))
                mgr.updateAppWidget(id, rv)
            }
        }

        /** 亮屏/解锁后重新点火动图循环（进程可能被息屏期间回收），避免「息屏再亮就不动了」。 */
        private fun rearmLoop(ctx: Context) {
            // 循环还活着（1 秒内刚贴过帧）就别重启，省一次全帧预渲染。
            if (frameRunnable != null && SystemClock.elapsedRealtime() - lastFrameAt < 1000L) return
            val mgr = AppWidgetManager.getInstance(ctx)
            val targets = mgr.getAppWidgetIds(
                ComponentName(ctx, WeatherWidgetProvider::class.java)
            )
            if (targets.isEmpty()) return
            val d = WidgetStore.load(ctx)
            if (d.stickerFrames.size <= 1) return
            val staleMin = if (d.updated > 0L) {
                (System.currentTimeMillis() - d.updated) / 60_000L
            } else {
                999L
            }
            startFrameLoop(ctx, d, staleMin, ctx.resources.displayMetrics.density)
        }

        /**
         * 动图帧循环：先把每一帧「整张天气卡」预渲染成 Bitmap 存进内存，循环里只做
         * setImageViewBitmap（极轻），不再每帧重绘整张卡 —— 之前每帧重绘是掉帧/卡顿的根因。
         * 仅插图是 >1 帧序列时真正开循环；否则回落静态首帧。
         * app 进程被杀后循环自然停止，卡片停在最后一次渲染的静态帧。
         */
        private fun startFrameLoop(ctx: Context, d: WidgetData, staleMin: Long, density: Float) {
            stopFrameLoop()
            val mgr = AppWidgetManager.getInstance(ctx)
            val targets = mgr.getAppWidgetIds(
                ComponentName(ctx, WeatherWidgetProvider::class.java)
            )
            if (targets.isEmpty() || d.stickerFrames.size <= 1) return

            // 预渲染：每个 widget 按其当前尺寸把每一帧整卡先画好存内存。
            // 帧数 / 分辨率都压住（ANIM_CAP / ANIM_MAX_FRAMES），避免吃爆内存。
            val srcCount = d.stickerFrames.size
            val step = if (srcCount > ANIM_MAX_FRAMES) srcCount / ANIM_MAX_FRAMES else 1
            val outCount = (srcCount + step - 1) / step

            val perTarget = ArrayList<List<Bitmap>>(targets.size)
            for (id in targets) {
                val opt = mgr.getAppWidgetOptions(id)
                val (wDp, hDp) = sizeOf(mgr, id, opt)
                var wPx = (wDp * density).toInt().coerceAtLeast(200)
                var hPx = (hDp * density).toInt().coerceAtLeast(140)
                val cap = ANIM_CAP.toFloat() / kotlin.math.max(wPx, hPx)
                if (cap < 1f) {
                    wPx = (wPx * cap).toInt().coerceAtLeast(200)
                    hPx = (hPx * cap).toInt().coerceAtLeast(140)
                }
                val list = ArrayList<Bitmap>(outCount)
                for (k in 0 until outCount) {
                    list.add(WidgetArt.render(ctx, d, wPx, hPx, staleMin, k * step))
                }
                perTarget.add(list)
            }
            if (perTarget.isEmpty()) return
            framePerTarget = perTarget
            frameTargets = targets

            // 跑在后台线程，绝不占主线程（否则重绘卡死 App / 卡片点不动）。
            val handler = animHandler()
            var idx = 0
            val runnable = object : Runnable {
                override fun run() {
                    // 已重开过循环：旧 runnable 自动退出，避免新旧两套循环一起跑。
                    if (this !== frameRunnable) return
                    try {
                        val pts = framePerTarget ?: return
                        val n = pts.firstOrNull()?.size ?: 1
                        if (n <= 1) {
                            stopFrameLoop()
                            return
                        }
                        var painted = false
                        for (j in frameTargets.indices) {
                            val bmp = pts.getOrNull(j)?.getOrNull(idx % n) ?: continue
                            val rv = RemoteViews(ctx.packageName, R.layout.weather_widget)
                            rv.setImageViewBitmap(R.id.card, bmp)
                            rv.setOnClickPendingIntent(R.id.card, tapIntent(ctx, frameTargets[j]))
                            mgr.updateAppWidget(frameTargets[j], rv)
                            painted = true
                        }
                        if (painted) lastFrameAt = SystemClock.elapsedRealtime()
                    } catch (_: Throwable) {
                    }
                    val n = framePerTarget?.firstOrNull()?.size ?: 1
                    if (n <= 1) {
                        stopFrameLoop()
                        return
                    }
                    idx = (idx + 1) % n
                    frameHandler?.postDelayed(this, FRAME_MS)
                }
            }
            frameRunnable = runnable
            handler.post(runnable)
        }

        /** 停掉动图循环（插图变静态 / 重新放置 / 进程退出时）。 */
        private fun stopFrameLoop() {
            frameRunnable?.let { frameHandler?.removeCallbacks(it) }
            frameRunnable = null
            frameHandler = null
            framePerTarget = null
        }
    }

    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        schedule(ctx)
        refreshAndSettle(ctx, ids, null)
    }

    /** 长按拖动改大小时按新尺寸重画（用系统传入的当前真实格子尺寸）。 */
    override fun onAppWidgetOptionsChanged(
        ctx: Context,
        mgr: AppWidgetManager,
        id: Int,
        newOptions: Bundle,
    ) {
        refreshAndSettle(ctx, intArrayOf(id), newOptions)
    }

    override fun onReceive(ctx: Context, intent: Intent) {
        super.onReceive(ctx, intent)
        when (intent.action) {
            // 用户手动点卡片：唯一给「提亮 + 刷新中」反馈的入口（老板要的「真点上了」）。
            ACTION_TAP -> {
                val pending = goAsync()
                Thread {
                    try {
                        schedule(ctx)
                        // ① 先停动图，否则帧循环下一帧（100ms）会把点按反馈立刻盖掉。
                        stopFrameLoop()
                        // ② 立刻给点按反馈：整卡提亮 + 底部「刷新中…」。
                        pushState(ctx, pressed = true, note = null)
                        Thread.sleep(500) // 让提亮态停留半秒，肉眼能看清
                        // ③ 联网刷新并重画（这次不启动帧循环）；失败给明确提示。
                        val ok = refreshAll(ctx, null, null, withAnim = false)
                        if (!ok) pushState(ctx, pressed = false, note = "刷新失败 · 点我重试")
                        // ④ 隔一会儿恢复动图（独立线程，不占广播 goAsync 的 10s 窗口）。
                        // 失败时多留 2.5 秒，让「刷新失败」看得清，别被动图立刻盖掉。
                        val app = ctx.applicationContext
                        val hold = if (ok) 700L else 2500L
                        Thread {
                            try {
                                Thread.sleep(hold)
                                rearmLoop(app)
                            } catch (_: Throwable) {
                            }
                        }.start()
                    } catch (_: Throwable) {
                    } finally {
                        pending.finish()
                    }
                }.start()
            }
            // 15 分钟闹钟 / 系统兜底：静默刷新，不闪提亮（卡片不会自己乱跳）。
            ACTION_REFRESH -> {
                val pending = goAsync()
                Thread {
                    try {
                        schedule(ctx)
                        refreshAll(ctx, null, null)
                    } catch (_: Throwable) {
                    } finally {
                        pending.finish()
                    }
                }.start()
            }
            // 亮屏 / 解锁：重新点火动图循环，避免「息屏再亮就基本不动了」。
            // 注：SCREEN_ON 多数 ROM 只允许动态注册，这里主要靠 USER_PRESENT（系统豁免静态广播）。
            Intent.ACTION_USER_PRESENT,
            Intent.ACTION_SCREEN_ON -> {
                val pending = goAsync()
                Thread { try { rearmLoop(ctx) } catch (_: Throwable) {} finally { pending.finish() } }.start()
            }
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> {
                val pending = goAsync()
                Thread {
                    try {
                        schedule(ctx)
                        refreshAll(ctx, null, null)
                        Thread.sleep(600)
                        refreshAll(ctx, null, null)
                    } catch (_: Throwable) {
                    } finally {
                        pending.finish()
                    }
                }.start()
            }
        }
    }
}
