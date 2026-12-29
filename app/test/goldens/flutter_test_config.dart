import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tolerates minor OS-level Skia font-hinting differences between Linux CI
/// (`ubuntu-latest`) and Windows workstations while still failing real layout
/// or visual regressions.
class _CrossPlatformGoldenComparator extends LocalFileComparator {
  _CrossPlatformGoldenComparator(super.testFile);

  static const double _maxDiffPercent = 0.035;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    final passed = result.passed || result.diffPercent <= _maxDiffPercent;
    if (passed) {
      result.dispose();
      return true;
    }

    final feedback = await generateFailureOutput(result, golden, basedir);
    final diffPercent = (result.diffPercent * 100).toStringAsFixed(2);
    result.dispose();
    throw FlutterError(
      '$feedback\n'
      'Cross-platform golden limit: <= ${(_maxDiffPercent * 100).toStringAsFixed(1)}% '
      'differing pixels. Observed: $diffPercent%.',
    );
  }
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  goldenFileComparator = _CrossPlatformGoldenComparator(
    Uri.file('${Directory.current.path}/test/goldens/baseline_goldens_test.dart'),
  );
  await testMain();
}
