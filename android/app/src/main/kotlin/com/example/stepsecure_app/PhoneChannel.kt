package com.example.stepsecure_app

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import android.telecom.TelecomManager
import android.util.Log
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Answers the calls made by `AndroidPhoneServices` in phone_services.dart. */
class PhoneChannel(private val context: Context) : MethodChannel.MethodCallHandler {
    private val sms = SmsSender(context)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "sendSms" -> sms.send(
                    call.argument<String>("number")!!,
                    call.argument<String>("text")!!,
                ) { ok -> result.success(ok) }

                "call" -> result.success(placeCall(call.argument<String>("number")!!))

                "startBackground" -> {
                    MonitorService.start(context, call.argument<String>("status")!!)
                    result.success(null)
                }
                "updateBackground" -> {
                    MonitorService.update(
                        context,
                        call.argument<String>("status")!!,
                        call.argument<Boolean>("warning") ?: false,
                    )
                    result.success(null)
                }
                "stopBackground" -> {
                    MonitorService.stop(context)
                    result.success(null)
                }

                "startAlarm" -> {
                    Alarm.start(
                        context,
                        call.argument<String>("title")!!,
                        call.argument<String>("text")!!,
                    )
                    result.success(null)
                }
                "stopAlarm" -> {
                    Alarm.stop(context)
                    result.success(null)
                }

                "ignoresBatteryOptimisation" -> result.success(ignoresBattery())
                "requestIgnoreBatteryOptimisation" -> {
                    requestIgnoreBattery()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            // The reason can hold a phone number, so only its type is logged.
            Log.w("StepSecure", "${call.method} failed: ${e.javaClass.simpleName}")
            result.error("failed", e.javaClass.simpleName, null)
        }
    }

    /** Through Telecom, because it also works with the app in the background. */
    @SuppressLint("MissingPermission")
    private fun placeCall(number: String): Boolean {
        val allowed = ContextCompat.checkSelfPermission(
            context, Manifest.permission.CALL_PHONE,
        ) == PackageManager.PERMISSION_GRANTED
        val telecom = context.getSystemService(TelecomManager::class.java)
        if (!allowed || telecom == null) return false
        telecom.placeCall(Uri.fromParts("tel", number, null), null)
        return true
    }

    private fun ignoresBattery(): Boolean =
        context.getSystemService(PowerManager::class.java)
            .isIgnoringBatteryOptimizations(context.packageName)

    // Allowed for apps whose main job is a safety link to a device.
    @SuppressLint("BatteryLife")
    private fun requestIgnoreBattery() {
        context.startActivity(
            Intent(
                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                Uri.fromParts("package", context.packageName, null),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }
}
