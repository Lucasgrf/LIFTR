package com.personalfitnessos.personal_fitness_os

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.SystemClock

class RestTimerAlarmReceiver : BroadcastReceiver() {
    companion object {
        const val CHANNEL_ID = "liftr_rest_timer"
        const val CHANNEL_NAME = "Timer de descanso"
        const val ONGOING_CHANNEL_ID = "liftr_rest_timer_ongoing"
        const val ONGOING_CHANNEL_NAME = "Descanso em andamento"
        const val NOTIFICATION_ID = 4201
        const val ONGOING_NOTIFICATION_ID = 4203
        const val ACTION_ALARM_FIRED = "com.personalfitnessos.liftr.REST_TIMER_ALARM"
        const val ACTION_ADD_15S = "com.personalfitnessos.liftr.REST_TIMER_ADD_15S"
        const val ACTION_SKIP = "com.personalfitnessos.liftr.REST_TIMER_SKIP"
        const val EXTRA_TITLE = "extra_title"
        const val EXTRA_BODY = "extra_body"
        const val EXTRA_ENDS_AT_EPOCH_MS = "extra_ends_at_epoch_ms"
        const val EXTRA_EXERCISE_NAME = "extra_exercise_name"
        private const val PREFS_NAME = "liftr_rest_timer_state"
        private const val KEY_ENDS_AT = "ends_at_epoch_ms"
        private const val KEY_EXERCISE_NAME = "exercise_name"
        private const val KEY_SKIPPED = "skipped"
        private const val MAX_REST_MS = 600_000L
        private const val ADD_15S_MS = 15_000L
        private const val REQ_ADD_15S = 4211
        private const val REQ_SKIP = 4212
        val VIBRATION_PATTERN = longArrayOf(0, 180, 110, 260)

        @Volatile
        var onTimerActionListener: ((String, Long) -> Unit)? = null

        private fun pendingIntentFlags(): Int {
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
        }

        private fun hasNotificationPermission(context: Context): Boolean {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                return context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                    PackageManager.PERMISSION_GRANTED
            }
            return true
        }

        fun ensureNotificationChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                    ?: return
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                val audioAttributes = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()

                val channel = NotificationChannel(
                    CHANNEL_ID,
                    CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "Avisa quando o tempo de descanso entre séries termina."
                    enableVibration(true)
                    vibrationPattern = VIBRATION_PATTERN
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    setSound(soundUri, audioAttributes)
                }
                manager.createNotificationChannel(channel)
            }

            if (manager.getNotificationChannel(ONGOING_CHANNEL_ID) == null) {
                val ongoingChannel = NotificationChannel(
                    ONGOING_CHANNEL_ID,
                    ONGOING_CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    description = "Cronômetro de descanso ativo na tela de bloqueio."
                    enableVibration(false)
                    setSound(null, null)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }
                manager.createNotificationChannel(ongoingChannel)
            }
        }

        private fun buildAlarmPendingIntent(
            context: Context,
            title: String,
            body: String,
        ): PendingIntent {
            val intent = Intent(context, RestTimerAlarmReceiver::class.java).apply {
                action = ACTION_ALARM_FIRED
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_BODY, body)
            }
            return PendingIntent.getBroadcast(
                context,
                NOTIFICATION_ID,
                intent,
                pendingIntentFlags(),
            )
        }

        fun scheduleAlarm(
            context: Context,
            delayMs: Long,
            title: String,
            body: String,
        ): Boolean {
            if (delayMs <= 0L) return false
            ensureNotificationChannel(context)
            val alarmManager =
                context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return false
            val triggerAt = SystemClock.elapsedRealtime() + delayMs
            val pendingIntent = buildAlarmPendingIntent(context, title, body)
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
            return true
        }

        fun cancelAlarm(context: Context) {
            val alarmManager =
                context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            val pendingIntent = buildAlarmPendingIntent(context, "", "")
            alarmManager?.cancel(pendingIntent)
            pendingIntent.cancel()

            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.cancel(NOTIFICATION_ID)
        }

        fun showOngoingTimerNotification(
            context: Context,
            endsAtEpochMs: Long,
            exerciseName: String?,
        ) {
            if (endsAtEpochMs <= System.currentTimeMillis()) return
            saveTimerState(context, endsAtEpochMs, exerciseName, skipped = false)
            if (!hasNotificationPermission(context)) return

            ensureNotificationChannel(context)

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val contentIntent = PendingIntent.getActivity(
                context,
                ONGOING_NOTIFICATION_ID,
                launchIntent,
                pendingIntentFlags(),
            )

            val add15Intent = Intent(context, RestTimerAlarmReceiver::class.java).apply {
                action = ACTION_ADD_15S
            }
            val add15PendingIntent = PendingIntent.getBroadcast(
                context,
                REQ_ADD_15S,
                add15Intent,
                pendingIntentFlags(),
            )

            val skipIntent = Intent(context, RestTimerAlarmReceiver::class.java).apply {
                action = ACTION_SKIP
            }
            val skipPendingIntent = PendingIntent.getBroadcast(
                context,
                REQ_SKIP,
                skipIntent,
                pendingIntentFlags(),
            )

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, ONGOING_CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
                    .setPriority(Notification.PRIORITY_LOW)
            }

            val body = if (!exerciseName.isNullOrBlank()) {
                exerciseName
            } else {
                "Próxima série em contagem regressiva"
            }

            builder
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle("Descanso · liftr")
                .setContentText(body)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setCategory(Notification.CATEGORY_PROGRESS)
                .setWhen(endsAtEpochMs)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setContentIntent(contentIntent)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                builder.setChronometerCountDown(true)
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                builder.addAction(
                    Notification.Action.Builder(null, "+15s", add15PendingIntent).build(),
                )
                builder.addAction(
                    Notification.Action.Builder(null, "Pular", skipPendingIntent).build(),
                )
            } else {
                @Suppress("DEPRECATION")
                builder.addAction(0, "+15s", add15PendingIntent)
                @Suppress("DEPRECATION")
                builder.addAction(0, "Pular", skipPendingIntent)
            }

            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.notify(ONGOING_NOTIFICATION_ID, builder.build())
        }

        fun cancelOngoingTimerNotification(context: Context) {
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.cancel(ONGOING_NOTIFICATION_ID)
        }

        fun saveTimerState(
            context: Context,
            endsAtEpochMs: Long,
            exerciseName: String?,
            skipped: Boolean,
        ) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putLong(KEY_ENDS_AT, endsAtEpochMs)
                .putString(KEY_EXERCISE_NAME, exerciseName)
                .putBoolean(KEY_SKIPPED, skipped)
                .apply()
        }

        fun clearTimerState(context: Context) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .clear()
                .apply()
        }

        fun readTimerState(context: Context): Pair<Long, Boolean> {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            return Pair(
                prefs.getLong(KEY_ENDS_AT, 0L),
                prefs.getBoolean(KEY_SKIPPED, false),
            )
        }

        private fun readExerciseName(context: Context): String? {
            return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getString(KEY_EXERCISE_NAME, null)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_ADD_15S -> {
                val now = System.currentTimeMillis()
                val (storedEndsAt, _) = readTimerState(context)
                val base = maxOf(now, storedEndsAt)
                val newEndsAt = minOf(now + MAX_REST_MS, base + ADD_15S_MS)
                val exerciseName = readExerciseName(context)
                val body = if (!exerciseName.isNullOrBlank()) {
                    "$exerciseName · pronto para a próxima série"
                } else {
                    "Pronto para a próxima série"
                }
                scheduleAlarm(context, newEndsAt - now, "Descanso concluído", body)
                showOngoingTimerNotification(context, newEndsAt, exerciseName)
                onTimerActionListener?.invoke("add15", newEndsAt)
            }

            ACTION_SKIP -> {
                cancelAlarm(context)
                cancelOngoingTimerNotification(context)
                saveTimerState(context, 0L, null, skipped = true)
                onTimerActionListener?.invoke("skip", 0L)
            }

            else -> {
                cancelOngoingTimerNotification(context)
                clearTimerState(context)
                if (!hasNotificationPermission(context)) return
                ensureNotificationChannel(context)

                val title = intent.getStringExtra(EXTRA_TITLE) ?: "Descanso concluído"
                val body = intent.getStringExtra(EXTRA_BODY) ?: "Pronto para a próxima série"

                val launchIntent = Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                }
                val contentIntent = PendingIntent.getActivity(
                    context,
                    NOTIFICATION_ID,
                    launchIntent,
                    pendingIntentFlags(),
                )

                val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    Notification.Builder(context, CHANNEL_ID)
                } else {
                    @Suppress("DEPRECATION")
                    Notification.Builder(context)
                        .setPriority(Notification.PRIORITY_HIGH)
                        .setDefaults(Notification.DEFAULT_SOUND or Notification.DEFAULT_VIBRATE)
                }

                val notification = builder
                    .setSmallIcon(R.mipmap.ic_launcher)
                    .setContentTitle(title)
                    .setContentText(body)
                    .setVisibility(Notification.VISIBILITY_PUBLIC)
                    .setCategory(Notification.CATEGORY_ALARM)
                    .setAutoCancel(true)
                    .setContentIntent(contentIntent)
                    .build()

                val manager =
                    context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                manager?.notify(NOTIFICATION_ID, notification)
            }
        }
    }
}
