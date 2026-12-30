package com.personalfitnessos.personal_fitness_os

import android.Manifest
import android.app.NotificationManager
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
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
        private const val SHARE_CHANNEL = "com.personalfitnessos.liftr/share"
        private const val REQ_POST_NOTIFICATIONS = 4202
    }

    private var restTimerChannel: MethodChannel? = null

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

        val timerChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, REST_TIMER_CHANNEL)
        restTimerChannel = timerChannel
        RestTimerAlarmReceiver.onTimerActionListener = { action, endsAtEpochMs ->
            runOnUiThread {
                timerChannel.invokeMethod(
                    "onNativeTimerAction",
                    mapOf(
                        "action" to action,
                        "endsAtEpochMs" to endsAtEpochMs,
                    ),
                )
            }
        }
        timerChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "requestNotificationPermission" -> handleRequestNotificationPermission(result)
                "scheduleCompletionAlert" -> handleScheduleCompletionAlert(
                    delayMs = (call.argument<Number>("delayMs"))?.toLong() ?: 0L,
                    title = call.argument<String>("title") ?: "Descanso concluído",
                    body = call.argument<String>("body") ?: "Pronto para a próxima série",
                    result = result,
                )
                "cancelCompletionAlert" -> handleCancelCompletionAlert(result)
                "startOngoingTimer" -> handleStartOngoingTimer(
                    endsAtEpochMs = (call.argument<Number>("endsAtEpochMs"))?.toLong() ?: 0L,
                    exerciseName = call.argument<String>("exerciseName"),
                    result = result,
                )
                "cancelOngoingTimer" -> handleCancelOngoingTimer(result)
                "getNativeTimerState" -> handleGetNativeTimerState(result)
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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "shareImage" -> handleShareImage(
                        filePath = call.argument<String>("filePath"),
                        text = call.argument<String>("text"),
                        result = result,
                    )
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        RestTimerAlarmReceiver.onTimerActionListener = null
        restTimerChannel = null
        super.onDestroy()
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
            val scheduled = RestTimerAlarmReceiver.scheduleAlarm(this, delayMs, title, body)
            result.success(scheduled)
        } catch (e: Exception) {
            result.error("SCHEDULE_ALERT_ERROR", e.message, null)
        }
    }

    private fun handleCancelCompletionAlert(result: MethodChannel.Result) {
        try {
            RestTimerAlarmReceiver.cancelAlarm(this)
            result.success(true)
        } catch (e: Exception) {
            result.error("CANCEL_ALERT_ERROR", e.message, null)
        }
    }

    private fun handleStartOngoingTimer(
        endsAtEpochMs: Long,
        exerciseName: String?,
        result: MethodChannel.Result,
    ) {
        try {
            RestTimerAlarmReceiver.showOngoingTimerNotification(this, endsAtEpochMs, exerciseName)
            result.success(true)
        } catch (e: Exception) {
            result.error("ONGOING_TIMER_ERROR", e.message, null)
        }
    }

    private fun handleCancelOngoingTimer(result: MethodChannel.Result) {
        try {
            RestTimerAlarmReceiver.cancelOngoingTimerNotification(this)
            RestTimerAlarmReceiver.clearTimerState(this)
            result.success(true)
        } catch (e: Exception) {
            result.error("CANCEL_ONGOING_ERROR", e.message, null)
        }
    }

    private fun handleGetNativeTimerState(result: MethodChannel.Result) {
        try {
            val (endsAtEpochMs, skipped) = RestTimerAlarmReceiver.readTimerState(this)
            result.success(
                mapOf(
                    "endsAtEpochMs" to endsAtEpochMs,
                    "skipped" to skipped,
                ),
            )
        } catch (e: Exception) {
            result.error("NATIVE_TIMER_STATE_ERROR", e.message, null)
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

    private fun handleShareImage(
        filePath: String?,
        text: String?,
        result: MethodChannel.Result,
    ) {
        if (filePath.isNullOrBlank()) {
            result.error("INVALID_ARGS", "Missing filePath", null)
            return
        }
        try {
            val recapsDir = File(cacheDir, "recaps").canonicalFile
            val imageFile = File(filePath).canonicalFile
            if (!imageFile.exists() || !imageFile.path.startsWith(recapsDir.path + File.separator)) {
                result.error("INVALID_FILE", "Recap image not found in cache directory", null)
                return
            }
            val contentUri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                imageFile,
            )
            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = "image/png"
                putExtra(Intent.EXTRA_STREAM, contentUri)
                clipData = ClipData.newUri(contentResolver, "LIFTR Recap", contentUri)
                if (!text.isNullOrBlank()) {
                    putExtra(Intent.EXTRA_TEXT, text)
                }
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val chooser = Intent.createChooser(sendIntent, "Compartilhar LIFTR Recap").apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(chooser)
            result.success(true)
        } catch (e: Exception) {
            result.error("SHARE_ERROR", e.message, null)
        }
    }
}
