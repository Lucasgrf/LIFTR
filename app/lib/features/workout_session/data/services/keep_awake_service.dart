import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Platform bridge that toggles Android's `FLAG_KEEP_SCREEN_ON` window flag
/// during active workout sessions so the screen stays awake between sets.
///
/// Safely degrades to a no-op on non-Android platforms and in tests.
class KeepAwakeService {
  const KeepAwakeService();

  static const MethodChannel _channel = MethodChannel(
    'com.personalfitnessos.liftr/device_keep_awake',
  );

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> setEnabled(bool enabled) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('setKeepScreenAwake', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // Test environment or unsupported host — safely ignore.
    } catch (e, stack) {
      if (kDebugMode) {
        debugPrint('KeepAwakeService.setEnabled($enabled) failed: $e\n$stack');
      }
    }
  }
}
