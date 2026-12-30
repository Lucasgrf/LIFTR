import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Platform bridge for Android rest-timer alerts:
/// - Schedules a background notification via AlarmManager when rest finishes
///   while the screen is locked or another app is open.
/// - Displays an ongoing lockscreen countdown notification with `+15s` and
///   `Pular` action buttons (Android API 24+ native countdown chronometer).
/// - Plays an audible system notification chime + double-pulse vibration
///   when the rest timer completes in the foreground.
///
/// Safely degrades to a no-op on non-Android platforms and in unit/widget tests.
class RestTimerAlertService {
  const RestTimerAlertService();

  static const MethodChannel _channel = MethodChannel(
    'com.personalfitnessos.liftr/rest_timer_alert',
  );

  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void setNativeActionHandler(
    void Function(String action, DateTime? newEndsAt)? handler,
  ) {
    if (!_isAndroid) return;
    try {
      if (handler == null) {
        _channel.setMethodCallHandler(null);
        return;
      }
      _channel.setMethodCallHandler((call) async {
        if (call.method != 'onNativeTimerAction') return;
        final args = call.arguments;
        if (args is! Map) return;
        final action = args['action'] as String?;
        if (action == null) return;
        final epochMs = (args['endsAtEpochMs'] as num?)?.toInt() ?? 0;
        final endsAt = epochMs > 0
            ? DateTime.fromMillisecondsSinceEpoch(epochMs)
            : null;
        handler(action, endsAt);
      });
    } catch (_) {
      // Headless unit test without initialized binary messenger — safely ignore.
    }
  }

  Future<void> requestPermissionIfNeeded() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('requestNotificationPermission');
    } on MissingPluginException {
      // Test environment or unsupported host — safely ignore.
    } catch (_) {
      // Non-fatal: timer continues without OS notification permission.
    }
  }

  Future<void> startOngoingTimer({
    required DateTime endsAt,
    String? exerciseName,
  }) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('startOngoingTimer', {
        'endsAtEpochMs': endsAt.millisecondsSinceEpoch,
        if (exerciseName != null && exerciseName.trim().isNotEmpty)
          'exerciseName': exerciseName.trim(),
      });
    } on MissingPluginException {
      // Test environment — ignore.
    } catch (_) {
      // Non-fatal.
    }
  }

  Future<void> cancelOngoingTimer() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('cancelOngoingTimer');
    } on MissingPluginException {
      // Test environment — ignore.
    } catch (_) {
      // Non-fatal.
    }
  }

  Future<({DateTime? endsAt, bool skipped})?> getNativeTimerState() async {
    if (!_isAndroid) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getNativeTimerState',
      );
      if (raw == null) return null;
      final skipped = raw['skipped'] as bool? ?? false;
      final epochMs = (raw['endsAtEpochMs'] as num?)?.toInt() ?? 0;
      return (
        endsAt: epochMs > 0
            ? DateTime.fromMillisecondsSinceEpoch(epochMs)
            : null,
        skipped: skipped,
      );
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> scheduleCompletionAlert({
    required Duration delay,
    String? exerciseName,
  }) async {
    if (!_isAndroid || delay.inMilliseconds <= 0) return;
    final body = exerciseName != null && exerciseName.trim().isNotEmpty
        ? '$exerciseName · pronto para a próxima série'
        : 'Pronto para a próxima série';
    try {
      await _channel.invokeMethod<void>('scheduleCompletionAlert', {
        'delayMs': delay.inMilliseconds,
        'title': 'Descanso concluído',
        'body': body,
      });
    } on MissingPluginException {
      // Test environment — ignore.
    } catch (_) {
      // Non-fatal.
    }
  }

  Future<void> cancelCompletionAlert() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('cancelCompletionAlert');
    } on MissingPluginException {
      // Test environment — ignore.
    } catch (_) {
      // Non-fatal.
    }
  }

  Future<void> playCompletionFeedback({
    bool soundEnabled = true,
    bool vibrationEnabled = true,
  }) async {
    if (!_isAndroid || (!soundEnabled && !vibrationEnabled)) return;
    try {
      await _channel.invokeMethod<void>('playCompletionFeedback', {
        'soundEnabled': soundEnabled,
        'vibrationEnabled': vibrationEnabled,
      });
    } on MissingPluginException {
      // Test environment — ignore.
    } catch (_) {
      // Non-fatal.
    }
  }
}
