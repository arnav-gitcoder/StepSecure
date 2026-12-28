package com.example.stepsecure_app

import android.content.Context
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {

    // The engine belongs to the app, not to this window, so monitoring goes
    // on when the window is swiped away.
    override fun provideFlutterEngine(context: Context): FlutterEngine =
        AppEngine.get(context)

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Alarm.onChange = { runOnUiThread(::showOverLockScreen) }
        showOverLockScreen()
    }

    override fun onResume() {
        super.onResume()
        // Android only lets the service use the location if the app has been
        // on screen since the service started.
        MonitorService.refresh(this)
    }

    override fun onDestroy() {
        Alarm.onChange = null
        super.onDestroy()
    }

    /** Only during an alarm. Otherwise the lock screen must do its job. */
    private fun showOverLockScreen() {
        val on = Alarm.active
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) window.addFlags(flags) else window.clearFlags(flags)
        }
        val keepOn = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (on) window.addFlags(keepOn) else window.clearFlags(keepOn)
    }
}
