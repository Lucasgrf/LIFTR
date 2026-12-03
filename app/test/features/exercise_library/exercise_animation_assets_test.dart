import 'package:flutter_test/flutter_test.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_animation_assets.dart';

void main() {
  group('exercise animation assets', () {
    test('maps curated exercises to bundled GIFs and still previews', () {
      expect(exerciseAnimationAssetsByName, hasLength(48));

      for (final entry in exerciseAnimationAssetsByName.entries) {
        expect(
          exerciseAnimationAssetForName(entry.key),
          entry.value,
          reason: 'Unexpected GIF mapping for ${entry.key}',
        );
        expect(
          exercisePreviewAssetForName(entry.key),
          endsWith('.webp'),
          reason: 'Missing still preview mapping for ${entry.key}',
        );
      }
    });

    test('returns no GIF for custom exercises', () {
      expect(
        exerciseAnimationAssetForName(
          'Supino reto com barra',
          isCustom: true,
        ),
        isNull,
      );
      expect(
        exercisePreviewAssetForName(
          'Supino reto com barra',
          isCustom: true,
        ),
        isNull,
      );
    });

    test('ignores case and surrounding whitespace', () {
      expect(
        exerciseAnimationAssetForName('  SUPINO RETO COM BARRA  '),
        exerciseAnimationAssetsByName['supino reto com barra'],
      );
    });
  });
}
