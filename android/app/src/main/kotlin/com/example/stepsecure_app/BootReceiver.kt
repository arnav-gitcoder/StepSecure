package com.example.stepsecure_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Goes on monitoring after a restart or an app update. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> Unit
            else -> return
        }
        // The keys that services.dart and wearer_store.dart write, with the
        // prefix that the shared_preferences plugin adds.
        val saved = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val wearer = saved.getString("flutter.phone_role", null) == "wearer"
        val band = saved.getString("flutter.wearer_band_id", null)
        if (wearer && band != null) {
            Notifications.createChannels(context)
            MonitorService.start(context, "Connecting to the band")
        }
    }
}
