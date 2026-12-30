import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Renders a [RepaintBoundary] to a 9:16 PNG file inside `cacheDir/recaps/`
/// and invokes the native Android share sheet (`Intent.ACTION_SEND`) without
/// requiring any extra third-party share plugin.
class RecapExportService {
  const RecapExportService();

  static const MethodChannel _channel = MethodChannel(
    'com.personalfitnessos.liftr/share',
  );

  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<String?> captureAndShare({
    required GlobalKey boundaryKey,
    required String slug,
    String? shareText,
  }) async {
    final boundary = boundaryKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) return null;

    final image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) return null;

    final safeSlug = slug.replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
    final tempDir = await getTemporaryDirectory();
    final recapsDir = Directory('${tempDir.path}/recaps');
    if (!await recapsDir.exists()) {
      await recapsDir.create(recursive: true);
    }
    final file = File('${recapsDir.path}/liftr_recap_$safeSlug.png');
    await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);

    if (_isAndroid) {
      try {
        await _channel.invokeMethod<bool>('shareImage', {
          'filePath': file.path,
          if (shareText != null && shareText.trim().isNotEmpty)
            'text': shareText.trim(),
        });
      } on MissingPluginException {
        // Test environment or unsupported host — file still created cleanly.
      }
    }

    return file.path;
  }
}

final recapExportServiceProvider = Provider<RecapExportService>((ref) {
  return const RecapExportService();
});
