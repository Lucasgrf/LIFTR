import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Platform bridge for Android rest-timer alerts:
/// - Schedules a background notification via AlarmManager when rest finishes
///   while the screen is locked or another app is open.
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
