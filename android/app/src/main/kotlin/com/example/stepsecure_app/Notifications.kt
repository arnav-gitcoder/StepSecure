package com.example.stepsecure_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat

object Notifications {
    const val MONITORING = "monitoring"
    const val PROBLEM = "monitoring_problem"
    const val ALARM = "alarm"
    const val CAREGIVER = "caregiver_alerts"

    const val ID_MONITORING = 1
    const val ID_PROBLEM = 2
    const val ID_ALARM = 3

    fun manager(context: Context): NotificationManager =
        context.getSystemService(NotificationManager::class.java)

    fun createChannels(context: Context) {
        fun channel(id: String, name: String, about: String, importance: Int) =
            NotificationChannel(id, name, importance).apply { description = about }
        manager(context).createNotificationChannels(
            listOf(
                channel(
                    MONITORING, "Monitoring",
                    "Shown while StepSecure is connected to the band",
                    NotificationManager.IMPORTANCE_LOW,
                ),
                channel(
                    PROBLEM, "Monitoring problems",
                    "When falls are not being detected",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
                // Alarm.kt plays the sound, so that it can loop and stop.
                channel(
                    ALARM, "Fall and SOS alarm",
                    "Opens the alarm on this phone",
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    setSound(null, null)
                    enableVibration(false)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                },
                channel(
                    CAREGIVER, "Alerts from people you look after",
                    "Falls and SOS, sent over the internet",
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply { enableVibration(true) },
            ),
        )
    }

    fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun builder(context: Context, channel: String): NotificationCompat.Builder =
        NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(0xFFA3112D.toInt())
            .setContentIntent(openApp(context))
}
