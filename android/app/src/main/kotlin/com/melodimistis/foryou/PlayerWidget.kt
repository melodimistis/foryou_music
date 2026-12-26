package com.melodimistis.foryou

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.widget.RemoteViews
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.lang.ref.WeakReference

class PlayerWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) render(context, manager, id, true)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) {
        render(context, manager, id, true)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action != ACTION_CONTROL) return
        val action = intent.getStringExtra(EXTRA_ACTION) ?: return
        val live = channel
        if (live != null) {
            live.invokeMethod("action", action)
        } else {
            open(context, if (action == "toggle") "play" else null)
        }
    }

    enum class Kind { SMALL, LONG, PANEL }

    companion object {
        const val ACTION_CONTROL = "com.melodimistis.foryou.WIDGET_CONTROL"
        const val EXTRA_ACTION = "foryouWidgetAction"
        private const val PREFS = "foryou_widget"
        private const val SMALL_WIDTH = 200
        private const val PANEL_HEIGHT = 220
        private const val LYRIC_HEIGHT = 110
        private const val COVER_SIDE = 384
        private const val BLUR_SIDE = 12
        private const val BLUR_OUT = 96

        @Volatile
        var channel: MethodChannel? = null
        private var known = WeakReference<FlutterEngine>(null)
        private var pendingLaunch: String? = null
        private var images: Images? = null
        private var drawnVisual: String? = null

        private class Images(
            val path: String,
            val cover: Bitmap?,
            val rounded: Bitmap?,
            val blur: Bitmap?,
        )

        fun attach(context: Context, engine: FlutterEngine) {
            val app = context.applicationContext
            val created = MethodChannel(engine.dartExecutor.binaryMessenger, "foryou/home_widget")
            created.setMethodCallHandler { call, result ->
                when (call.method) {
                    "update" -> {
                        @Suppress("UNCHECKED_CAST")
                        save(app, call.arguments as? Map<String, Any?> ?: emptyMap())
                        refresh(app)
                        result.success(null)
                    }
                    "takeLaunchAction" -> {
                        result.success(pendingLaunch)
                        pendingLaunch = null
                    }
                    else -> result.notImplemented()
                }
            }
            channel = created
            if (known.get() === engine) return
            known = WeakReference(engine)
            engine.addEngineLifecycleListener(object : FlutterEngine.EngineLifecycleListener {
                override fun onPreEngineRestart() = Unit

                override fun onEngineWillDestroy() {
                    if (known.get() === engine) channel = null
                }
            })
        }

        fun noteLaunch(intent: Intent?) {
            val action = intent?.getStringExtra(EXTRA_ACTION) ?: return
            intent.removeExtra(EXTRA_ACTION)
            val live = channel
            if (live != null) {
                Handler(Looper.getMainLooper()).post { live.invokeMethod("action", action) }
            } else {
                pendingLaunch = action
            }
        }

        private fun open(context: Context, action: String?) {
            val intent = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            if (action != null) intent.putExtra(EXTRA_ACTION, action)
            context.startActivity(intent)
        }

        private fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        private fun save(context: Context, data: Map<String, Any?>) {
            val edit = prefs(context).edit()
            for ((key, value) in data) {
                when (value) {
                    is Boolean -> edit.putBoolean(key, value)
                    is Int -> edit.putLong(key, value.toLong())
                    is Long -> edit.putLong(key, value)
                    is String -> edit.putString(key, value)
                    null -> edit.remove(key)
                }
            }
            edit.apply()
        }

        private fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, PlayerWidget::class.java))
            if (ids.isEmpty()) return
            val p = prefs(context)
            val visual = "${p.getBoolean("hasSong", false)}|${p.getString("cover", "")}"
            val full = visual != drawnVisual
            drawnVisual = visual
            for (id in ids) render(context, manager, id, full)
        }

        private fun kindOf(options: Bundle): Kind {
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 110)
            if (width < SMALL_WIDTH) return Kind.SMALL
            if (height >= PANEL_HEIGHT) return Kind.PANEL
            return Kind.LONG
        }

        private fun render(context: Context, manager: AppWidgetManager, id: Int, full: Boolean) {
            val options = manager.getAppWidgetOptions(id)
            val kind = kindOf(options)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 110)
            val layout = when (kind) {
                Kind.SMALL -> R.layout.widget_small
                Kind.LONG -> R.layout.widget_long
                Kind.PANEL -> R.layout.widget_panel
            }
            val views = RemoteViews(context.packageName, layout)
            fill(context, views, kind, height >= LYRIC_HEIGHT, full)
            if (full) {
                manager.updateAppWidget(id, views)
            } else {
                manager.partiallyUpdateAppWidget(id, views)
            }
        }

        private fun fill(
            context: Context,
            views: RemoteViews,
            kind: Kind,
            roomForLyric: Boolean,
            withImages: Boolean,
        ) {
            val p = prefs(context)
            val hasSong = p.getBoolean("hasSong", false)
            val playing = p.getBoolean("playing", false)
            val lyric = p.getString("lyric", "") ?: ""
            val duration = p.getLong("duration", 0)
            val position = p.getLong("position", 0)

            views.setTextViewText(R.id.title, p.getString("title", null) ?: "ForYou Music")
            views.setTextViewText(R.id.artist, p.getString("artist", "") ?: "")

            val showLyric = kind != Kind.SMALL && lyric.isNotEmpty() &&
                (kind == Kind.PANEL || roomForLyric)
            views.setTextViewText(R.id.lyric, lyric)
            views.setViewVisibility(R.id.lyric, if (showLyric) View.VISIBLE else View.GONE)

            val showBar = kind != Kind.SMALL && hasSong && duration > 0
            views.setViewVisibility(R.id.progress, if (showBar) View.VISIBLE else View.GONE)
            if (showBar) {
                val value = (position.coerceIn(0, duration) * 1000 / duration).toInt()
                views.setProgressBar(R.id.progress, 1000, value, false)
            }

            views.setImageViewResource(
                R.id.play,
                if (playing) R.drawable.ic_w_pause else R.drawable.ic_w_play,
            )
            views.setContentDescription(
                R.id.play,
                p.getString(if (playing) "pauseLabel" else "playLabel", "") ?: "",
            )
            views.setViewVisibility(R.id.play, if (hasSong) View.VISIBLE else View.GONE)

            val controls = if (kind != Kind.SMALL && hasSong) View.VISIBLE else View.GONE
            views.setViewVisibility(R.id.prev, controls)
            views.setViewVisibility(R.id.next, controls)
            views.setViewVisibility(R.id.fav, controls)
            views.setContentDescription(R.id.prev, p.getString("previousLabel", "") ?: "")
            views.setContentDescription(R.id.next, p.getString("nextLabel", "") ?: "")
            val hasNext = p.getBoolean("hasNext", true)
            views.setInt(R.id.next, "setImageAlpha", if (hasNext) 255 else 90)
            val favourite = p.getBoolean("favourite", false)
            views.setImageViewResource(
                R.id.fav,
                if (favourite) R.drawable.ic_w_star else R.drawable.ic_w_star_outline,
            )
            views.setContentDescription(
                R.id.fav,
                p.getString(if (favourite) "unfavouriteLabel" else "favouriteLabel", "") ?: "",
            )

            views.setOnClickPendingIntent(android.R.id.background, openIntent(context))
            views.setOnClickPendingIntent(R.id.play, control(context, "toggle", 1))
            views.setOnClickPendingIntent(R.id.prev, control(context, "previous", 2))
            views.setOnClickPendingIntent(R.id.next, control(context, "next", 3))
            views.setOnClickPendingIntent(R.id.fav, control(context, "favourite", 4))

            if (withImages) drawImages(views, kind, p.getString("cover", "") ?: "")
        }

        private fun drawImages(views: RemoteViews, kind: Kind, path: String) {
            val set = imagesFor(path)
            if (kind == Kind.SMALL) {
                if (set.cover != null) {
                    views.setImageViewBitmap(R.id.bg, set.cover)
                } else {
                    views.setImageViewResource(R.id.bg, R.drawable.ic_w_cover)
                }
                return
            }
            if (set.blur != null) {
                views.setImageViewBitmap(R.id.bg, set.blur)
            } else {
                views.setImageViewResource(R.id.bg, android.R.color.transparent)
            }
            if (set.rounded != null) {
                views.setImageViewBitmap(R.id.cover, set.rounded)
            } else {
                views.setImageViewResource(R.id.cover, R.drawable.ic_w_cover)
            }
        }

        private fun imagesFor(path: String): Images {
            images?.let { if (it.path == path) return it }
            val cover = if (path.isEmpty()) null else decode(path)
            val made = Images(
                path,
                cover,
                cover?.let { rounded(it) },
                cover?.let { blurred(it) },
            )
            images = made
            return made
        }

        private fun decode(path: String): Bitmap? {
            val file = File(path)
            if (!file.exists()) return null
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, bounds)
            var sample = 1
            while (bounds.outWidth / (sample * 2) >= COVER_SIDE &&
                bounds.outHeight / (sample * 2) >= COVER_SIDE
            ) {
                sample *= 2
            }
            val raw = BitmapFactory.decodeFile(
                path,
                BitmapFactory.Options().apply { inSampleSize = sample },
            ) ?: return null
            val side = minOf(raw.width, raw.height)
            val square = Bitmap.createBitmap(
                raw,
                (raw.width - side) / 2,
                (raw.height - side) / 2,
                side,
                side,
            )
            val target = minOf(side, COVER_SIDE)
            return if (target == side) square else Bitmap.createScaledBitmap(square, target, target, true)
        }

        private fun rounded(source: Bitmap): Bitmap {
            val out = Bitmap.createBitmap(source.width, source.height, Bitmap.Config.ARGB_8888)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
            }
            val radius = source.width * 0.08f
            Canvas(out).drawRoundRect(
                RectF(0f, 0f, source.width.toFloat(), source.height.toFloat()),
                radius,
                radius,
                paint,
            )
            return out
        }

        private fun blurred(source: Bitmap): Bitmap {
            val tiny = Bitmap.createScaledBitmap(source, BLUR_SIDE, BLUR_SIDE, true)
            return Bitmap.createScaledBitmap(tiny, BLUR_OUT, BLUR_OUT, true)
        }

        private fun openIntent(context: Context): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
            return PendingIntent.getActivity(
                context,
                0,
                intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }

        private fun control(context: Context, action: String, code: Int): PendingIntent {
            val intent = Intent(context, PlayerWidget::class.java)
                .setAction(ACTION_CONTROL)
                .putExtra(EXTRA_ACTION, action)
            return PendingIntent.getBroadcast(
                context,
                code,
                intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }
    }
}
