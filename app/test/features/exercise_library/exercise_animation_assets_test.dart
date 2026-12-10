import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_animation_assets.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_diagram.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_movement_preview.dart';

void main() {
  group('exercise animation assets', () {
    test('maps curated exercises to existing bundled GIFs and WebP previews', () {
      expect(exerciseAnimationAssetsByName, hasLength(48));

      for (final entry in exerciseAnimationAssetsByName.entries) {
        final gifPath = exerciseAnimationAssetForName(entry.key);
        final previewPath = exercisePreviewAssetForName(entry.key);

        expect(
          gifPath,
          entry.value,
          reason: 'Unexpected GIF mapping for ${entry.key}',
        );
        expect(
          previewPath,
          endsWith('.webp'),
          reason: 'Missing still preview mapping for ${entry.key}',
        );
        expect(
          File(gifPath).existsSync(),
          isTrue,
          reason: 'Bundled GIF file missing on disk: $gifPath',
        );
        expect(
          File(previewPath).existsSync(),
          isTrue,
          reason: 'Bundled WebP preview missing on disk: $previewPath',
        );
      }
    });

    test('resolves custom, imported, accent-free, and variant exercises to real GIFs', () {
      const variants = <String, String>{
        'Agachamento Livre':
            'assets/exercise_gifs/pernas_gluteos/15_agachamento_livre_barra.gif',
        'Agachamento Frontal':
            'assets/exercise_gifs/pernas_gluteos/15_agachamento_livre_barra.gif',
        'Supino Reto': 'assets/exercise_gifs/peito/01_supino_reto_barra.gif',
        'Supino Inclinado na Barra':
            'assets/exercise_gifs/peito/02_supino_inclinado_halteres.gif',
        'Supino Articulado': 'assets/exercise_gifs/peito/04_supino_maquina.gif',
        'Crossover na polia': 'assets/exercise_gifs/peito/05_peck_deck.gif',
        'Crucifixo Inverso':
            'assets/exercise_gifs/ombros/35_crucifixo_inverso_maquina.gif',
        'Leg Press':
            'assets/exercise_gifs/pernas_gluteos/16_leg_press_45.gif',
        'Hack machine':
            'assets/exercise_gifs/pernas_gluteos/17_hack_squat.gif',
        'Agachamento bulgaro':
            'assets/exercise_gifs/pernas_gluteos/18_agachamento_bulgaro_halteres.gif',
        'Elevacao pelvica':
            'assets/exercise_gifs/pernas_gluteos/21_elevacao_pelvica_barra.gif',
        'Hip Thrust':
            'assets/exercise_gifs/pernas_gluteos/21_elevacao_pelvica_barra.gif',
        'RDL com halteres':
            'assets/exercise_gifs/pernas_gluteos/20_stiff_barra.gif',
        'Panturrilha em pé':
            'assets/exercise_gifs/pernas_gluteos/25_panturrilha_em_pe_maquina.gif',
        'Panturrilha sentada':
            'assets/exercise_gifs/pernas_gluteos/30_panturrilha_sentado_maquina.gif',
        'Remada Curvada':
            'assets/exercise_gifs/costas/07_remada_curvada_barra.gif',
        'Remada Serrote':
            'assets/exercise_gifs/costas/09_remada_unilateral_halter.gif',
        'Puxada Aberta':
            'assets/exercise_gifs/costas/11_puxada_frontal_cabo.gif',
        'Puxada Triangulo':
            'assets/exercise_gifs/costas/14_puxada_triangulo_cabo.gif',
        'Desenvolvimento em máquina':
            'assets/exercise_gifs/ombros/31_desenvolvimento_halteres.gif',
        'Elevacao lateral':
            'assets/exercise_gifs/ombros/33_elevacao_lateral_halteres.gif',
        'Face pull': 'assets/exercise_gifs/ombros/34_face_pull_cabo.gif',
        'Rosca Scott': 'assets/exercise_gifs/bracos/36_rosca_direta_barra.gif',
        'Rosca inclinada com halteres':
            'assets/exercise_gifs/bracos/37_rosca_alternada_halteres.gif',
        'Rosca Martelo':
            'assets/exercise_gifs/bracos/40_rosca_martelo_halteres.gif',
        'Tríceps na polia':
            'assets/exercise_gifs/bracos/38_triceps_polia_corda.gif',
        'Tríceps Francês':
            'assets/exercise_gifs/bracos/39_triceps_testa_barra.gif',
        'Abdominal infra':
            'assets/exercise_gifs/core/41_abdominal_crunch_cabo.gif',
        'Prancha': 'assets/exercise_gifs/core/42_prancha_isometrica.gif',
        'Esteira': 'assets/exercise_gifs/cardio_opcional/43_esteira.gif',
        'Bicicleta':
            'assets/exercise_gifs/cardio_opcional/44_bicicleta_ergometrica.gif',
        'Elíptico': 'assets/exercise_gifs/cardio_opcional/45_eliptico.gif',
        'Escada': 'assets/exercise_gifs/cardio_opcional/46_escada.gif',
      };

      for (final entry in variants.entries) {
        final gifPath = exerciseAnimationAssetForName(
          entry.key,
          isCustom: true,
        );
        final previewPath = exercisePreviewAssetForName(
          entry.key,
          isCustom: true,
        );
        expect(
          gifPath,
          entry.value,
          reason: 'Unexpected mapping for variant "${entry.key}"',
        );
        expect(File(gifPath).existsSync(), isTrue);
        expect(File(previewPath).existsSync(), isTrue);
      }
    });

    test('falls back to valid GIF via exercise metadata and ultimate default', () {
      const customGlute = Exercise(
        id: 'custom-1',
        name: 'Movimento Personalizado X',
        primaryMuscleGroup: 'glutes',
        movementPattern: 'hinge',
        isCustom: true,
      );
      final gluteGif = exerciseAnimationAssetForName(
        customGlute.name,
        exercise: customGlute,
        isCustom: true,
      );
      expect(
        gluteGif,
        'assets/exercise_gifs/pernas_gluteos/21_elevacao_pelvica_barra.gif',
      );
      expect(File(gluteGif).existsSync(), isTrue);

      final unknownGif = exerciseAnimationAssetForName(
        'Exercicio Inventado 999',
        isCustom: true,
      );
      expect(unknownGif, defaultExerciseAnimationAsset);
      expect(File(unknownGif).existsSync(), isTrue);
      expect(
        File(exercisePreviewAssetFromAnimation(unknownGif)).existsSync(),
        isTrue,
      );
    });

    test('ignores case and surrounding whitespace', () {
      expect(
        exerciseAnimationAssetForName('  SUPINO RETO COM BARRA  '),
        exerciseAnimationAssetsByName['supino reto com barra'],
      );
    });

    testWidgets(
      'ExerciseMovementPreview renders bundled GIF/WebP and never falls back to SVG',
      (tester) async {
        const customUnknown = Exercise(
          id: 'custom-unknown',
          name: 'Exercicio Customizado Especial',
          primaryMuscleGroup: 'back',
          movementPattern: 'horizontal_pull',
          equipment: 'cable',
          isCustom: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: const Scaffold(
              body: Column(
                children: [
                  ExerciseMovementPreview(
                    exerciseName: 'Agachamento Livre',
                    size: 180,
                    animate: true,
                  ),
                  ExerciseMovementPreview(
                    exerciseName: 'Exercicio Customizado Especial',
                    exercise: customUnknown,
                    isCustom: true,
                    size: 180,
                    animate: true,
                  ),
                  ExerciseMovementPreview(
                    exerciseName: 'Totalmente Desconhecido',
                    size: 56,
                    animate: false,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(Image), findsNWidgets(3));
        expect(find.byType(ExerciseDiagram), findsNothing);
        expect(find.byType(SvgPicture), findsNothing);
      },
    );
  });
}
