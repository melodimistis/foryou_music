package com.melodimistis.foryou

import android.app.Activity
import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.display.DisplayManager
import android.view.Display
import android.view.Surface
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import java.lang.ref.WeakReference
import kotlin.math.hypot

class ShakeSensor private constructor(context: Context) :
    EventChannel.StreamHandler, SensorEventListener {
    private val sensors = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
    private val displays = context.getSystemService(Context.DISPLAY_SERVICE) as? DisplayManager
    private var sink: EventChannel.EventSink? = null
    private var restX = 0f
    private var restY = 0f
    private var settled = false

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        val manager = sensors ?: return
        val sensor = manager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return
        manager.unregisterListener(this)
        settled = false
        sink = events
        manager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        sensors?.unregisterListener(this)
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    override fun onSensorChanged(event: SensorEvent) {
        val x = event.values[0]
        val y = event.values[1]
        if (!settled) {
            settled = true
            restX = x
            restY = y
            return
        }
        restX += (x - restX) * REST
        restY += (y - restY) * REST
        val dx = x - restX
        val dy = y - restY
        if (hypot(dx, dy) < QUIET) return
        val rotation = displays?.getDisplay(Display.DEFAULT_DISPLAY)?.rotation
        val (right, up) = when (rotation) {
            Surface.ROTATION_90 -> -dy to dx
            Surface.ROTATION_180 -> -dx to -dy
            Surface.ROTATION_270 -> dy to -dx
            else -> dx to dy
        }
        sink?.success(listOf(-right.toDouble(), up.toDouble()))
    }

    companion object {
        private const val CHANNEL = "foryou/shake"
        private const val REST = 0.1f
        private const val QUIET = 4f

        private var known = WeakReference<BinaryMessenger>(null)
        private var current: ShakeSensor? = null

        fun attach(activity: Activity, messenger: BinaryMessenger) {
            if (known.get() === messenger) return
            current?.onCancel(null)
            val made = ShakeSensor(activity.applicationContext)
            known = WeakReference(messenger)
            current = made
            EventChannel(messenger, CHANNEL).setStreamHandler(made)
        }
    }
}
