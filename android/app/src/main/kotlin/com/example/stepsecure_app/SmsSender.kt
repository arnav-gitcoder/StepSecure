package com.example.stepsecure_app

import android.Manifest
import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import androidx.core.content.ContextCompat
import java.util.UUID

/**
 * Sends a text and reports whether the network took it. That is the most a
 * phone can know: it doesn't mean the message was read.
 */
class SmsSender(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())

    fun send(number: String, text: String, done: (Boolean) -> Unit) {
        val allowed = ContextCompat.checkSelfPermission(
            context, Manifest.permission.SEND_SMS,
        ) == PackageManager.PERMISSION_GRANTED
        if (!allowed) return done(false)

        val manager = smsManager()
        val parts = manager.divideMessage(text)
        val action = "${context.packageName}.SMS_SENT.${UUID.randomUUID()}"
        var waiting = parts.size
        var allSent = true
        var finished = false

        lateinit var receiver: BroadcastReceiver
        fun finish(ok: Boolean) {
            if (finished) return
            finished = true
            main.removeCallbacksAndMessages(receiver)
            context.unregisterReceiver(receiver)
            done(ok)
        }

        receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (resultCode != Activity.RESULT_OK) allSent = false
                if (--waiting == 0) finish(allSent)
            }
        }
        ContextCompat.registerReceiver(
            context, receiver, IntentFilter(action), ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        // Without signal, some phones never answer.
        main.postAtTime(
            { finish(false) }, receiver, android.os.SystemClock.uptimeMillis() + TIMEOUT_MS,
        )

        val sent = parts.indices.map { i ->
            PendingIntent.getBroadcast(
                context,
                i,
                Intent(action).setPackage(context.packageName),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_ONE_SHOT,
            )
        }
        try {
            manager.sendMultipartTextMessage(number, null, parts, ArrayList(sent), null)
        } catch (e: Exception) {
            finish(false)
        }
    }

    /** The SIM chosen for SMS, or the phone's default when none is chosen. */
    private fun smsManager(): SmsManager {
        var id = SubscriptionManager.getDefaultSmsSubscriptionId()
        if (id == SubscriptionManager.INVALID_SUBSCRIPTION_ID) {
            id = SubscriptionManager.getDefaultSubscriptionId()
        }
        val known = id != SubscriptionManager.INVALID_SUBSCRIPTION_ID
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = context.getSystemService(SmsManager::class.java)
            return if (known) manager.createForSubscriptionId(id) else manager
        }
        @Suppress("DEPRECATION")
        return if (known) SmsManager.getSmsManagerForSubscriptionId(id) else SmsManager.getDefault()
    }

    private companion object {
        const val TIMEOUT_MS = 30_000L
    }
}
