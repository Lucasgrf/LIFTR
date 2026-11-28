import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Compares Flutter captures with browser-rendered HTML references.
///
/// Flutter and Chromium rasterize the same font outlines and vector edges
/// differently. Keep the HTML PNGs as the source of truth, while bounding both
/// the number of affected pixels and their average channel error so that layout
/// or surface changes still fail these reference tests.
class HtmlReferenceComparator extends LocalFileComparator {
  HtmlReferenceComparator(super.testFile);

  static const _maxDiffPercent = 0.11;
  static const _maxMeanChannelError = 7.0;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final goldenBytes = await getGoldenBytes(golden);
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      goldenBytes,
    );
    if (result.passed) {
      result.dispose();
      return true;
    }

    final meanChannelError = await _meanChannelError(
      imageBytes,
      Uint8List.fromList(goldenBytes),
    );
    final withinRendererTolerance =
        result.diffPercent <= _maxDiffPercent &&
        meanChannelError <= _maxMeanChannelError;
    if (withinRendererTolerance) {
      result.dispose();
      return true;
    }

    final feedback = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(
      '$feedback\n'
      'HTML reference limits: <= ${_maxDiffPercent * 100}% differing pixels '
      'and <= $_maxMeanChannelError mean RGB levels per channel. '
      'Observed: ${(result.diffPercent * 100).toStringAsFixed(2)}% and '
      '${meanChannelError.toStringAsFixed(2)}.',
    );
  }

  Future<double> _meanChannelError(
    Uint8List actualBytes,
    Uint8List goldenBytes,
  ) async {
    final actual = await _decode(actualBytes);
    final expected = await _decode(goldenBytes);
    try {
      if (actual.width != expected.width || actual.height != expected.height) {
        return double.infinity;
      }

      final actualPixels = await actual.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      final expectedPixels = await expected.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (actualPixels == null || expectedPixels == null) {
        return double.infinity;
      }

      final actualBytes = actualPixels.buffer.asUint8List(
        actualPixels.offsetInBytes,
        actualPixels.lengthInBytes,
      );
      final expectedBytes = expectedPixels.buffer.asUint8List(
        expectedPixels.offsetInBytes,
        expectedPixels.lengthInBytes,
      );
      var totalError = 0;
      for (var offset = 0; offset < actualBytes.length; offset += 4) {
        totalError += (actualBytes[offset] - expectedBytes[offset]).abs();
        totalError += (actualBytes[offset + 1] - expectedBytes[offset + 1])
            .abs();
        totalError += (actualBytes[offset + 2] - expectedBytes[offset + 2])
            .abs();
      }
      return totalError / (actual.width * actual.height * 3);
    } finally {
      actual.dispose();
      expected.dispose();
    }
  }

  Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }
}
