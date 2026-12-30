import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';

enum RecapExportStatus { shared, savedOnly, failed }

@immutable
class RecapExportResult {
  const RecapExportResult({
    required this.status,
    this.filePath,
    this.errorMessage,
  });

  final RecapExportStatus status;
  final String? filePath;
  final String? errorMessage;

  bool get isSuccess =>
      status == RecapExportStatus.shared || status == RecapExportStatus.savedOnly;
}

/// Renders a [RepaintBoundary] to a 9:16 PNG file inside `cacheDir/recaps/`,
/// prunes stale exports to keep cache usage bounded, and invokes the native
/// Android share sheet (`Intent.ACTION_SEND`) without extra share plugins.
class RecapExportService {
  const RecapExportService();

  static const MethodChannel _channel = MethodChannel(
    'com.personalfitnessos.liftr/share',
  );
  static const int maxCachedExports = 5;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Sanitizes user/period slugs to safe filename characters.
  static String sanitizeSlug(String slug) =>
      slug.replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');

  /// Deletes older files inside [dir], retaining at most [keepLatest] items.
  static Future<int> pruneDirectory(
    Directory dir, {
    int keepLatest = maxCachedExports,
  }) async {
    if (!dir.existsSync()) return 0;
    final files = <File>[];
    await for (final entity in dir.list()) {
      if (entity is File) files.add(entity);
    }
    if (files.length <= keepLatest) return 0;

    final withStats = <({File file, DateTime modified})>[];
    for (final file in files) {
      try {
        final stat = file.statSync();
        withStats.add((file: file, modified: stat.modified));
      } catch (_) {
        // Ignore racing file removal.
      }
    }
    withStats.sort((a, b) => b.modified.compareTo(a.modified));
    var deleted = 0;
    for (final item in withStats.skip(keepLatest)) {
      try {
        await item.file.delete();
        deleted++;
      } catch (_) {
        // Best-effort cleanup.
      }
    }
    return deleted;
  }

  /// Removes temporary PNG recap and JSON export files from app cache.
  Future<int> clearTemporaryExports() async {
    var removed = 0;
    final tempDir = await getTemporaryDirectory();
    for (final sub in const ['recaps', 'exports']) {
      final dir = Directory('${tempDir.path}/$sub');
      removed += await pruneDirectory(dir, keepLatest: 0);
    }
    return removed;
  }

  Future<RecapExportResult> captureAndShareResult({
    required GlobalKey boundaryKey,
    required String slug,
    String? shareText,
  }) async {
    final boundary =
        boundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) {
      return const RecapExportResult(
        status: RecapExportStatus.failed,
        errorMessage: 'Não foi possível capturar o card agora.',
      );
    }

    final image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) {
      return const RecapExportResult(
        status: RecapExportStatus.failed,
        errorMessage: 'Falha ao codificar a imagem PNG.',
      );
    }

    final safeSlug = sanitizeSlug(slug);
    final tempDir = await getTemporaryDirectory();
    final recapsDir = Directory('${tempDir.path}/recaps');
    if (!recapsDir.existsSync()) {
      await recapsDir.create(recursive: true);
    }
    await pruneDirectory(recapsDir, keepLatest: maxCachedExports - 1);

    final file = File('${recapsDir.path}/liftr_recap_$safeSlug.png');
    await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);

    if (_isAndroid) {
      try {
        await _channel.invokeMethod<bool>('shareImage', {
          'filePath': file.path,
          if (shareText != null && shareText.trim().isNotEmpty)
            'text': shareText.trim(),
        });
        return RecapExportResult(
          status: RecapExportStatus.shared,
          filePath: file.path,
        );
      } on MissingPluginException {
        return RecapExportResult(
          status: RecapExportStatus.savedOnly,
          filePath: file.path,
        );
      } on PlatformException catch (e, stack) {
        appErrorLogger(
          e,
          stackTrace: stack,
          context: 'RecapExportService.shareImage',
        );
        return RecapExportResult(
          status: RecapExportStatus.savedOnly,
          filePath: file.path,
          errorMessage: e.message,
        );
      }
    }

    return RecapExportResult(
      status: RecapExportStatus.savedOnly,
      filePath: file.path,
    );
  }

  /// Writes a temporary file under `cacheDir/exports/` and opens the native
  /// Android share sheet (`shareFile`). Returns true if handed off to Android.
  Future<bool> shareTextFile({
    required String fileName,
    required String content,
    String mimeType = 'application/json',
    String title = 'Compartilhar arquivo LIFTR',
    String? text,
  }) async {
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_');
    final tempDir = await getTemporaryDirectory();
    final exportsDir = Directory('${tempDir.path}/exports');
    if (!exportsDir.existsSync()) {
      await exportsDir.create(recursive: true);
    }
    await pruneDirectory(exportsDir, keepLatest: maxCachedExports - 1);

    final file = File('${exportsDir.path}/$safeName');
    await file.writeAsString(content, flush: true);

    if (!_isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('shareFile', {
        'filePath': file.path,
        'mimeType': mimeType,
        'subdir': 'exports',
        'title': title,
        if (text != null && text.trim().isNotEmpty) 'text': text.trim(),
      });
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e, stack) {
      appErrorLogger(
        e,
        stackTrace: stack,
        context: 'RecapExportService.shareTextFile',
      );
      return false;
    }
  }
}

final recapExportServiceProvider = Provider<RecapExportService>((ref) {
  return const RecapExportService();
});
