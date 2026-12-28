package com.example.stepsecure_app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Keeps the app alive while a band is saved, and shows in the notification
 * bar whether the wearer is being monitored. The work itself is done in Dart.
 */
class MonitorService : Service() {

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!enterForeground()) {
            stopSelf()
            return START_NOT_STICKY
        }
        running = true
        // Does nothing if the app is already open. After a restart, this is
        // what starts it.
        AppEngine.get(this)
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        super.onDestroy()
    }

    private fun enterForeground(): Boolean {
        val notification = notification(this)
        val device = ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
        val located = ContextCompat.checkSelfPermission(
            this, Manifest.permission.ACCESS_COARSE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
        val wanted =
            if (located) device or ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION else device
        // Android refuses the location type when the app isn't on screen, for
        // example after a restart. Monitoring matters more, so go on without.
        for (type in listOf(wanted, device)) {
            try {
                ServiceCompat.startForeground(
                    this, Notifications.ID_MONITORING, notification,
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) type else 0,
                )
                return true
            } catch (e: Exception) {
                Log.w("StepSecure", "Foreground type refused: ${e.javaClass.simpleName}")
            }
        }
        return false
    }

    companion object {
        private const val PROBLEM_DELAY_MS = 60_000L

        private var running = false
        private var status = "Starting"
        private val main = Handler(Looper.getMainLooper())
        private var problem: Runnable? = null

        private fun notification(context: Context) =
            Notifications.builder(context, Notifications.MONITORING)
                .setContentTitle("StepSecure")
                .setContentText(status)
                .setStyle(NotificationCompat.BigTextStyle().bigText(status))
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setForegroundServiceBehavior(
                    NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE,
                )
                .build()

        fun start(context: Context, text: String) {
            status = text
            launch(context)
        }

        /** Starts the service again, so that it can gain location access. */
        fun refresh(context: Context) {
            if (running) launch(context)
        }

        /**
         * Android ends the whole app if a service like this starts and then
         * isn't allowed to stay, so check first.
         */
        private fun allowed(context: Context) =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                ContextCompat.checkSelfPermission(
                    context, Manifest.permission.BLUETOOTH_CONNECT,
                ) == PackageManager.PERMISSION_GRANTED

        private fun launch(context: Context) {
            if (!allowed(context)) return
            try {
                ContextCompat.startForegroundService(
                    context, Intent(context, MonitorService::class.java),
                )
            } catch (e: Exception) {
                Log.w("StepSecure", "Service not started: ${e.javaClass.simpleName}")
            }
        }

        // Without the notification permission this simply shows nothing.
        @SuppressLint("MissingPermission")
        fun update(context: Context, text: String, warning: Boolean) {
            status = text
            val manager = Notifications.manager(context)
            if (running) manager.notify(Notifications.ID_MONITORING, notification(context))

            problem?.let(main::removeCallbacks)
            problem = null
            if (!warning) {
                manager.cancel(Notifications.ID_PROBLEM)
                return
            }
            // Walking to the next room breaks the connection for a moment.
            // Only a problem that lasts deserves a sound.
            problem = Runnable {
                manager.notify(
                    Notifications.ID_PROBLEM,
                    Notifications.builder(context, Notifications.PROBLEM)
                        .setContentTitle("StepSecure needs your attention")
                        .setContentText(text)
                        .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                        .setOnlyAlertOnce(true)
                        .setAutoCancel(true)
                        .build(),
                )
            }.also { main.postDelayed(it, PROBLEM_DELAY_MS) }
        }

        fun stop(context: Context) {
            problem?.let(main::removeCallbacks)
            problem = null
            Notifications.manager(context).cancel(Notifications.ID_PROBLEM)
            context.stopService(Intent(context, MonitorService::class.java))
        }
    }
}
