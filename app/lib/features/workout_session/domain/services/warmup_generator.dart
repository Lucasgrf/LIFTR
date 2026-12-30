/// Specification for a single auto-generated warmup (`AQ`) set.
class WarmupSetSpec {
  const WarmupSetSpec({
    required this.weightKg,
    required this.reps,
  });

  final double weightKg;
  final int reps;
}

/// Generates a progressive warmup (`AQ`) ramp strictly lighter than
/// [workingWeightKg], rounded to the equipment's [weightIncrementKg] with
/// duplicate weights eliminated.
///
/// - `< 25 kg`: 1 set (`50% × 10`)
/// - `25–59.9 kg`: 2 sets (`50% × 8`, `75% × 4`)
/// - `>= 60 kg`: 3 sets (`50% × 8`, `75% × 4`, `90% × 2`)
List<WarmupSetSpec> generateWarmupRamp({
  required double workingWeightKg,
  double weightIncrementKg = 2.5,
  double minWeightKg = 0.0,
}) {
  if (workingWeightKg <= 0) return const <WarmupSetSpec>[];

  final step = weightIncrementKg > 0 ? weightIncrementKg : 1.0;

  double roundToStep(double value) => (value / step).round() * step;

  final List<({double ratio, int reps})> template;
  if (workingWeightKg < 25) {
    template = const [(ratio: 0.50, reps: 10)];
  } else if (workingWeightKg < 60) {
    template = const [(ratio: 0.50, reps: 8), (ratio: 0.75, reps: 4)];
  } else {
    template = const [
      (ratio: 0.50, reps: 8),
      (ratio: 0.75, reps: 4),
      (ratio: 0.90, reps: 2),
    ];
  }

  final result = <WarmupSetSpec>[];
  final seenWeights = <double>{};
  for (final item in template) {
    final raw = workingWeightKg * item.ratio;
    final rounded = roundToStep(raw);
    if (rounded <= 0 || rounded < minWeightKg || rounded >= workingWeightKg) {
      continue;
    }
    final normalized = double.parse(rounded.toStringAsFixed(2));
    if (seenWeights.add(normalized)) {
      result.add(WarmupSetSpec(weightKg: normalized, reps: item.reps));
    }
  }
  return result;
}
