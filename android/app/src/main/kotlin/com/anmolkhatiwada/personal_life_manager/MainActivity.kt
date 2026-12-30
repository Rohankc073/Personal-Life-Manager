package com.anmolkhatiwada.personal_life_manager

import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.AlarmClock
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val CLOCK_CHANNEL = "com.anmolkhatiwada.personal_life_manager/clock_alarm"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CLOCK_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setClockAlarm" -> {
                        val hour = call.argument<Int>("hour")
                        val minute = call.argument<Int>("minute")
                        val label = call.argument<String>("label") ?: "Alarm"
                        val weekdays = call.argument<List<Int>>("weekdays")
                        val skipUi = call.argument<Boolean>("skipUi") ?: true

                        if (hour == null || minute == null || hour !in 0..23 || minute !in 0..59) {
                            result.success(mapOf("ok" to false, "reason" to "Invalid alarm time."))
                            return@setMethodCallHandler
                        }

                        val intent = Intent(AlarmClock.ACTION_SET_ALARM).apply {
                            putExtra(AlarmClock.EXTRA_HOUR, hour)
                            putExtra(AlarmClock.EXTRA_MINUTES, minute)
                            putExtra(AlarmClock.EXTRA_MESSAGE, label)
                            putExtra(AlarmClock.EXTRA_VIBRATE, true)
                            putExtra(AlarmClock.EXTRA_SKIP_UI, skipUi)
                            if (!weekdays.isNullOrEmpty()) {
                                putIntegerArrayListExtra(AlarmClock.EXTRA_DAYS, ArrayList(weekdays))
                            }
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }

                        try {
                            if (intent.resolveActivity(packageManager) != null) {
                                startActivity(intent)
                                result.success(mapOf("ok" to true, "mode" to "clock_app"))
                            } else {
                                result.success(
                                    mapOf(
                                        "ok" to false,
                                        "reason" to "No Clock app found to handle alarm intents."
                                    )
                                )
                            }
                        } catch (e: ActivityNotFoundException) {
                            result.success(
                                mapOf("ok" to false, "reason" to "Clock app unavailable.")
                            )
                        } catch (e: Exception) {
                            result.success(
                                mapOf("ok" to false, "reason" to (e.message ?: "Clock alarm failed."))
                            )
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
