package com.melodimistis.foryou

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import com.ryanheise.audioservice.AudioService
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

class RoomService : Service() {
    private var awake: PowerManager.WakeLock? = null
    private var wifi: WifiManager.WifiLock? = null
    private var bound = false

    private val bond = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, binder: IBinder?) = Unit

        override fun onServiceDisconnected(name: ComponentName?) = Unit
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        running = this
        val stay = stay
        try {
            val card = card(this, stay ?: last)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(ID, card, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
            } else {
                startForeground(ID, card)
            }
        } catch (e: Exception) {
            Log.w(TAG, "The room could not stay in the foreground", e)
        }
        if (stay == null) finish() else hold()
        return START_NOT_STICKY
    }

    @Suppress("DEPRECATION")
    private fun hold() {
        if (!bound) {
            bound = true
            bindService(Intent(this, AudioService::class.java), bond, Context.BIND_AUTO_CREATE)
        }
        val power = getSystemService(PowerManager::class.java)
        val lock = awake ?: power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "foryou:room").also {
            it.setReferenceCounted(false)
            awake = it
        }
        lock.acquire(LONGEST)
        if (wifi != null) return
        val manager = applicationContext.getSystemService(WifiManager::class.java) ?: return
        wifi = manager.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "foryou:room").also {
            it.setReferenceCounted(false)
            it.acquire()
        }
    }

    private fun finish() {
        if (running === this) running = null
        @Suppress("DEPRECATION")
        stopForeground(true)
        stopSelf()
    }

    override fun onDestroy() {
        if (running === this) running = null
        awake?.let { if (it.isHeld) it.release() }
        wifi?.let { if (it.isHeld) it.release() }
        awake = null
        wifi = null
        if (bound) unbindService(bond)
        bound = false
        super.onDestroy()
    }

    class Taps : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                LEAVE -> tell("leave")
                ANSWER -> {
                    val knock = intent.getIntExtra("knock", 0)
                    notes(context).cancel(KNOCK, knock)
                    tell("answer", mapOf("knock" to knock, "yes" to intent.getBooleanExtra("yes", false)))
                }
            }
        }
    }

    class Stay(
        val title: String = "",
        val text: String = "",
        val leave: String = "",
        val channel: String = "ForYou",
        val open: Boolean = false,
    )

    companion object {
        private const val TAG = "ForYouRoom"
        private const val ID = 4711
        private const val STAY = "com.melodimistis.foryou.room"
        private const val KNOCK = "com.melodimistis.foryou.knock"
        private const val LEAVE = "com.melodimistis.foryou.ROOM_LEAVE"
        private const val ANSWER = "com.melodimistis.foryou.ROOM_ANSWER"
        private const val SHOW = "foryouRoomShow"
        private const val ASKED = "askedNotifications"
        private const val LONGEST = 6L * 60 * 60 * 1000
        private const val PATIENCE = 3L * 60 * 1000

        private var channel: MethodChannel? = null
        private var known = WeakReference<FlutterEngine>(null)
        private var screen = WeakReference<Activity>(null)
        private var running: RoomService? = null
        private var stay: Stay? = null
        private var last = Stay()
        private var ears: WifiManager.MulticastLock? = null
        private var searching = false

        fun attach(activity: Activity, engine: FlutterEngine) {
            val app = activity.applicationContext
            screen = WeakReference(activity)
            val created = MethodChannel(engine.dartExecutor.binaryMessenger, "foryou/room")
            created.setMethodCallHandler { call, result ->
                when (call.method) {
                    "deviceName" -> result.success(deviceName(app))
                    "listen" -> {
                        searching = call.argument<Boolean>("on") == true
                        tune(app)
                        result.success(null)
                    }
                    "stay" -> {
                        stay(
                            app,
                            Stay(
                                title = call.argument<String>("title").orEmpty(),
                                text = call.argument<String>("text").orEmpty(),
                                leave = call.argument<String>("leave").orEmpty(),
                                channel = call.argument<String>("channel").orEmpty(),
                                open = call.argument<Boolean>("open") == true,
                            ),
                        )
                        result.success(null)
                    }
                    "rest" -> {
                        rest(app)
                        result.success(null)
                    }
                    "knock" -> {
                        knock(
                            app,
                            call.argument<Int>("knock") ?: 0,
                            call.argument<String>("title").orEmpty(),
                            call.argument<String>("text").orEmpty(),
                            call.argument<String>("yes").orEmpty(),
                            call.argument<String>("no").orEmpty(),
                            call.argument<String>("channel").orEmpty(),
                        )
                        result.success(null)
                    }
                    "answered" -> {
                        notes(app).cancel(KNOCK, call.argument<Int>("knock") ?: 0)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
            channel = created
            if (known.get() === engine) return
            known = WeakReference(engine)
            engine.addEngineLifecycleListener(object : FlutterEngine.EngineLifecycleListener {
                override fun onPreEngineRestart() = rest(app)

                override fun onEngineWillDestroy() {
                    if (known.get() === engine) channel = null
                    rest(app)
                }
            })
        }

        fun noteLaunch(intent: Intent?) {
            if (intent?.getBooleanExtra(SHOW, false) != true) return
            intent.removeExtra(SHOW)
            Handler(Looper.getMainLooper()).post { tell("show") }
        }

        fun notePermission(context: Context, asked: Int) {
            val stay = stay ?: return
            if (asked != ID || running == null) return
            val app = context.applicationContext
            notes(app).notify(ID, card(app, stay))
        }

        private fun tell(method: String, value: Any? = null) {
            channel?.invokeMethod(method, value)
        }

        private fun deviceName(app: Context): String =
            Settings.Global.getString(app.contentResolver, "device_name")
                ?.takeIf { it.isNotBlank() }
                ?: Build.MODEL

        private fun notes(app: Context) = app.getSystemService(NotificationManager::class.java)

        private fun stay(app: Context, next: Stay) {
            stay = next
            last = next
            tune(app)
            if (next.open) askNotifications(app)
            running?.let {
                notes(app).notify(ID, card(app, next))
                it.hold()
                return
            }
            val intent = Intent(app, RoomService::class.java)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    app.startForegroundService(intent)
                } else {
                    app.startService(intent)
                }
            } catch (e: IllegalStateException) {
                Log.w(TAG, "The room could not start its service", e)
            }
        }

        private fun rest(app: Context) {
            stay = null
            tune(app)
            running?.finish()
            for (note in notes(app).activeNotifications) {
                if (note.tag == KNOCK) notes(app).cancel(KNOCK, note.id)
            }
        }

        private fun tune(app: Context) {
            val need = searching || stay?.open == true
            val held = ears
            if (need == (held != null)) return
            if (held != null) {
                if (held.isHeld) held.release()
                ears = null
                return
            }
            val manager = app.getSystemService(WifiManager::class.java) ?: return
            ears = manager.createMulticastLock("foryou:room").also {
                it.setReferenceCounted(false)
                it.acquire()
            }
        }

        private fun askNotifications(app: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
            val wish = Manifest.permission.POST_NOTIFICATIONS
            if (app.checkSelfPermission(wish) == PackageManager.PERMISSION_GRANTED) return
            val kept = app.getSharedPreferences("foryou_room", Context.MODE_PRIVATE)
            if (kept.getBoolean(ASKED, false)) return
            val activity = screen.get() ?: return
            kept.edit().putBoolean(ASKED, true).apply()
            activity.requestPermissions(arrayOf(wish), ID)
        }

        private fun builder(app: Context, id: String, name: String, importance: Int): Notification.Builder {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                @Suppress("DEPRECATION")
                return Notification.Builder(app).setPriority(
                    if (importance >= NotificationManager.IMPORTANCE_HIGH) {
                        Notification.PRIORITY_HIGH
                    } else {
                        Notification.PRIORITY_LOW
                    }
                )
            }
            val made = NotificationChannel(id, name.ifEmpty { "ForYou" }, importance)
            made.setShowBadge(false)
            notes(app).createNotificationChannel(made)
            return Notification.Builder(app, id)
        }

        private fun page(app: Context): PendingIntent = PendingIntent.getActivity(
            app,
            ID,
            Intent(app, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra(SHOW, true),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        private fun button(app: Context, label: String, code: Int, intent: Intent) =
            Notification.Action.Builder(
                null,
                label,
                PendingIntent.getBroadcast(
                    app,
                    code,
                    intent.setClass(app, Taps::class.java),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            ).build()

        private fun card(app: Context, stay: Stay): Notification =
            builder(app, STAY, stay.channel, NotificationManager.IMPORTANCE_LOW)
                .setSmallIcon(R.drawable.ic_stat_foryou)
                .setContentTitle(stay.title)
                .setContentText(stay.text)
                .setContentIntent(page(app))
                .setOngoing(true)
                .setShowWhen(false)
                .setCategory(Notification.CATEGORY_SERVICE)
                .addAction(button(app, stay.leave, 0, Intent(LEAVE)))
                .build()

        private fun knock(
            app: Context,
            id: Int,
            title: String,
            text: String,
            yes: String,
            no: String,
            name: String,
        ) {
            fun answer(yes: Boolean) = Intent(ANSWER).putExtra("knock", id).putExtra("yes", yes)
            val note = builder(app, KNOCK, name, NotificationManager.IMPORTANCE_HIGH)
                .setSmallIcon(R.drawable.ic_stat_foryou)
                .setContentTitle(title)
                .setContentText(text)
                .setContentIntent(page(app))
                .setAutoCancel(true)
                .setCategory(Notification.CATEGORY_SOCIAL)
                .addAction(button(app, no, id * 2 + 2, answer(false)))
                .addAction(button(app, yes, id * 2 + 1, answer(true)))
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) note.setTimeoutAfter(PATIENCE)
            notes(app).notify(KNOCK, id, note.build())
        }
    }
}
