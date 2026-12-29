package com.personalfitnessos.personal_fitness_os

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.personalfitnessos.liftr/app_updater"
        private const val REST_TIMER_CHANNEL = "com.personalfitnessos.liftr/rest_timer_alert"
        private const val KEEP_AWAKE_CHANNEL = "com.personalfitnessos.liftr/device_keep_awake"
        private const val REQ_POST_NOTIFICATIONS = 4202
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppVersion" -> handleGetAppVersion(result)
                    "getUpdatesCacheDir" -> handleGetUpdatesCacheDir(result)
                    "canRequestPackageInstalls" -> handleCanRequestPackageInstalls(result)
                    "openInstallPermissionSettings" -> handleOpenInstallPermissionSettings(result)
                    "installApk" -> handleInstallApk(call.argument<String>("filePath"), result)
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, REST_TIMER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestNotificationPermission" -> handleRequestNotificationPermission(result)
                    "scheduleCompletionAlert" -> handleScheduleCompletionAlert(
                        delayMs = (call.argument<Number>("delayMs"))?.toLong() ?: 0L,
                        title = call.argument<String>("title") ?: "Descanso concluído",
                        body = call.argument<String>("body") ?: "Pronto para a próxima série",
                        result = result,
                    )
                    "cancelCompletionAlert" -> handleCancelCompletionAlert(result)
                    "playCompletionFeedback" -> handlePlayCompletionFeedback(
                        soundEnabled = call.argument<Boolean>("soundEnabled") ?: true,
                        vibrationEnabled = call.argument<Boolean>("vibrationEnabled") ?: true,
                        result = result,
                    )
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, KEEP_AWAKE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setKeepScreenAwake" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        runOnUiThread {
                            try {
                                if (enabled) {
                                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                                } else {
                                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                                }
                                result.success(true)
                            } catch (e: Exception) {
                                result.error("KEEP_AWAKE_FAILED", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun handleRequestNotificationPermission(result: MethodChannel.Result) {
        try {
            RestTimerAlarmReceiver.ensureNotificationChannel(this)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val granted = checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                    PackageManager.PERMISSION_GRANTED
                if (!granted) {
                    requestPermissions(
                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                        REQ_POST_NOTIFICATIONS,
                    )
                }
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("NOTIFICATION_PERMISSION_ERROR", e.message, null)
        }
    }

    private fun buildRestTimerPendingIntent(title: String, body: String): PendingIntent {
        val intent = Intent(this, RestTimerAlarmReceiver::class.java).apply {
            putExtra(RestTimerAlarmReceiver.EXTRA_TITLE, title)
            putExtra(RestTimerAlarmReceiver.EXTRA_BODY, body)
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getBroadcast(
            this,
            RestTimerAlarmReceiver.NOTIFICATION_ID,
            intent,
            flags,
        )
    }

    private fun handleScheduleCompletionAlert(
        delayMs: Long,
        title: String,
        body: String,
        result: MethodChannel.Result,
    ) {
        if (delayMs <= 0L) {
            result.success(false)
            return
        }
        try {
            RestTimerAlarmReceiver.ensureNotificationChannel(this)
            val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            if (alarmManager == null) {
                result.success(false)
                return
            }
            val triggerAt = SystemClock.elapsedRealtime() + delayMs
            val pendingIntent = buildRestTimerPendingIntent(title, body)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (alarmManager.canScheduleExactAlarms()) {
                    alarmManager.setExactAndAllowWhileIdle(
                        AlarmManager.ELAPSED_REALTIME_WAKEUP,
                        triggerAt,
                        pendingIntent,
                    )
                } else {
                    alarmManager.setAndAllowWhileIdle(
                        AlarmManager.ELAPSED_REALTIME_WAKEUP,
                        triggerAt,
                        pendingIntent,
                    )
                }
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    triggerAt,
                    pendingIntent,
                )
            } else {
                alarmManager.setExact(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    triggerAt,
                    pendingIntent,
                )
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("SCHEDULE_ALERT_ERROR", e.message, null)
        }
    }

    private fun handleCancelCompletionAlert(result: MethodChannel.Result) {
        try {
            val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            val pendingIntent = buildRestTimerPendingIntent("", "")
            alarmManager?.cancel(pendingIntent)
            pendingIntent.cancel()

            val notificationManager =
                getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            notificationManager?.cancel(RestTimerAlarmReceiver.NOTIFICATION_ID)
            result.success(true)
        } catch (e: Exception) {
            result.error("CANCEL_ALERT_ERROR", e.message, null)
        }
    }

    private fun handlePlayCompletionFeedback(
        soundEnabled: Boolean,
        vibrationEnabled: Boolean,
        result: MethodChannel.Result,
    ) {
        try {
            if (soundEnabled) {
                val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                if (soundUri != null) {
                    val ringtone = RingtoneManager.getRingtone(applicationContext, soundUri)
                    ringtone?.play()
                }
            }

            if (vibrationEnabled) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val vibratorManager =
                        getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                    vibratorManager?.defaultVibrator?.vibrate(
                        VibrationEffect.createWaveform(
                            RestTimerAlarmReceiver.VIBRATION_PATTERN,
                            -1,
                        ),
                    )
                } else {
                    @Suppress("DEPRECATION")
                    val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        vibrator?.vibrate(
                            VibrationEffect.createWaveform(
                                RestTimerAlarmReceiver.VIBRATION_PATTERN,
                                -1,
                            ),
                        )
                    } else {
                        @Suppress("DEPRECATION")
                        vibrator?.vibrate(RestTimerAlarmReceiver.VIBRATION_PATTERN, -1)
                    }
                }
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("FEEDBACK_ERROR", e.message, null)
        }
    }

    private fun handleGetAppVersion(result: MethodChannel.Result) {
        try {
            val info: PackageInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, 0)
            }
            val versionCode: Long = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
            result.success(
                mapOf(
                    "versionName" to (info.versionName ?: "0.0.0"),
                    "buildNumber" to versionCode.toInt(),
                ),
            )
        } catch (e: Exception) {
            result.error("VERSION_ERROR", e.message, null)
        }
    }

    private fun handleGetUpdatesCacheDir(result: MethodChannel.Result) {
        try {
            val dir = File(cacheDir, "updates").apply { mkdirs() }
            result.success(dir.absolutePath)
        } catch (e: Exception) {
            result.error("CACHE_DIR_ERROR", e.message, null)
        }
    }

    private fun handleCanRequestPackageInstalls(result: MethodChannel.Result) {
        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            packageManager.canRequestPackageInstalls()
        } else {
            true
        }
        result.success(allowed)
    }

    private fun handleOpenInstallPermissionSettings(result: MethodChannel.Result) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val intent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName"),
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("SETTINGS_ERROR", e.message, null)
        }
    }

    private fun handleInstallApk(filePath: String?, result: MethodChannel.Result) {
        if (filePath.isNullOrBlank()) {
            result.error("INVALID_ARGS", "Missing filePath", null)
            return
        }
        try {
            val updatesDir = File(cacheDir, "updates").canonicalFile
            val apkFile = File(filePath).canonicalFile
            if (!apkFile.exists() || !apkFile.path.startsWith(updatesDir.path + File.separator)) {
                result.error("INVALID_FILE", "APK file not found in updates cache directory", null)
                return
            }
            val contentUri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                apkFile,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(contentUri, "application/vnd.android.package-archive")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION
            }
            startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("INSTALL_ERROR", e.message, null)
        }
    }
}
