package com.example.stepsecure_app

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import androidx.core.app.NotificationCompat

/** Sound, vibration, and the alarm screen, also over the lock screen. */
object Alarm {
    // Long enough for the countdown, the messages and all their retries.
    private const val AWAKE_MS = 4 * 60_000L
    private const val LONGEST_SOUND_MS = 90_000L

    var active = false
        private set

    /** Tells the open window that [active] changed. */
    var onChange: (() -> Unit)? = null

    private val main = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private var vibrator: Vibrator? = null

    @SuppressLint("StaticFieldLeak", "MissingPermission")
    fun start(context: Context, title: String, text: String) {
        // Without this the phone can fall asleep in the middle of the
        // countdown. It releases itself.
        context.getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "stepsecure:alarm")
            .acquire(AWAKE_MS)

        active = true
        onChange?.invoke()

        val open = Notifications.openApp(context)
        Notifications.manager(context).notify(
            Notifications.ID_ALARM,
            Notifications.builder(context, Notifications.ALARM)
                .setContentTitle(title)
                .setContentText(text)
                .setCategory(NotificationCompat.CATEGORY_ALARM)
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setOngoing(true)
                .setFullScreenIntent(open, true)
                .build(),
        )
        play(context)
        vibrate(context)
        main.removeCallbacksAndMessages(null)
        main.postDelayed({ silence() }, LONGEST_SOUND_MS)
    }

    fun stop(context: Context) {
        active = false
        main.removeCallbacksAndMessages(null)
        silence()
        Notifications.manager(context).cancel(Notifications.ID_ALARM)
        onChange?.invoke()
    }

    private fun play(context: Context) {
        if (player != null) return
        val sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
            ?: return
        try {
            player = MediaPlayer().apply {
                // The alarm volume, which silent mode leaves alone.
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                setDataSource(context, sound)
                isLooping = true
                prepare()
                start()
            }
        } catch (e: Exception) {
            Log.w("StepSecure", "Alarm sound failed: ${e.javaClass.simpleName}")
            player?.release()
            player = null
        }
    }

    private fun vibrate(context: Context) {
        val device = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Vibrator::class.java)
        }
        vibrator = device
        val pattern = longArrayOf(0, 700, 400)
        device.vibrate(VibrationEffect.createWaveform(pattern, 0))
    }

    private fun silence() {
        player?.run {
            runCatching { stop() }
            release()
        }
        player = null
        vibrator?.cancel()
        vibrator = null
    }
}
