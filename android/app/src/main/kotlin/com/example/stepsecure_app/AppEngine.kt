package com.example.stepsecure_app

import android.annotation.SuppressLint
import android.content.Context
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * The one Flutter engine of this app. It is started by the window or, after a
 * restart, by [MonitorService] with no window at all.
 */
object AppEngine {
    private const val CHANNEL = "stepsecure/phone"

    // Holds the application context only, so nothing can leak.
    @SuppressLint("StaticFieldLeak")
    private var engine: FlutterEngine? = null

    /** Call on the main thread. */
    fun get(context: Context): FlutterEngine {
        engine?.let { return it }
        val app = context.applicationContext
        Notifications.createChannels(app)

        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationComplete(app, null)

        // The constructor registers the plugins.
        val created = FlutterEngine(app)
        MethodChannel(created.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler(PhoneChannel(app))
        created.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint.createDefault(),
        )
        engine = created
        return created
    }
}
