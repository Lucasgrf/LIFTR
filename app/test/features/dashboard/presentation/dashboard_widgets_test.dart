import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/core/widgets/liftr_workout_card.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/widgets/today_workout_banner.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/widgets/today_workout_carousel.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout.dart';
import 'package:personal_fitness_os/features/training/domain/entities/workout_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR', null);
  });

  const tWorkout = Workout(
    id: 'w-1',
    trainingPlanId: 'p-1',
    name: 'Treino A - Peito e Tríceps',
    dayOfWeek: 6,
  );

  final tSession = WorkoutSession(
    id: 's-1',
    userId: 'u-1',
    workoutName: 'Treino A - Peito e Tríceps',
    startedAt: DateTime(2026, 8, 22, 10, 0),
  );

  Widget createWidgetUnderTest(Widget child) {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(body: child),
      ),
    );
  }

  group('TodayWorkoutBanner Widget Test', () {
    testWidgets(
      'should render active session banner when ongoing session exists',
      (tester) async {
        await tester.pumpWidget(
          createWidgetUnderTest(
            TodayWorkoutBanner(
              activeSession: tSession,
              onStartWorkout: (_) async {},
            ),
          ),
        );

        expect(find.text('Sessão em andamento'), findsOneWidget);
        expect(find.text('Treino A - Peito e Tríceps'), findsOneWidget);
        expect(find.text('0 séries registradas.'), findsOneWidget);
      },
    );

    testWidgets(
      'should render today workout banner when scheduled workout exists',
      (tester) async {
        await tester.pumpWidget(
          createWidgetUnderTest(
            TodayWorkoutBanner(
              todayWorkout: tWorkout,
              onStartWorkout: (_) async {},
            ),
          ),
        );

        expect(find.text('Treino A - Peito e Tríceps'), findsOneWidget);
        expect(find.text('0 exercícios, 0 séries.'), findsOneWidget);
      },
    );
  });

  group('TodayWorkoutCarousel Widget Test', () {
    const workouts = [
      Workout(id: 'w-a', trainingPlanId: 'p-1', name: 'Push A', sortOrder: 0),
      Workout(id: 'w-b', trainingPlanId: 'p-1', name: 'Pull B', sortOrder: 1),
      Workout(id: 'w-c', trainingPlanId: 'p-1', name: 'Legs C', sortOrder: 2),
    ];

    testWidgets(
      'loops infinitely in both horizontal directions and selects landed workout',
      (tester) async {
        Workout? selected = workouts.first;
        var selectedIndex = 0;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light(),
              home: Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) => TodayWorkoutCarousel(
                    workouts: workouts,
                    selectedIndex: selectedIndex,
                    activePlan: null,
                    colorOverrides: const {},
                    isLoading: false,
                    onWorkoutSelected: (workout) {
                      setState(() {
                        selected = workout;
                        selectedIndex = workouts.indexWhere(
                          (item) => item.id == workout.id,
                        );
                      });
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(selected?.id, 'w-a');

        // Swipe right (backwards from index 0 wraps around to last workout)
        await tester.fling(find.byType(PageView), const Offset(300, 0), 800);
        await tester.pumpAndSettle();
        expect(selected?.id, 'w-c');

        // Swipe left (forwards from last workout wraps back to first)
        await tester.fling(find.byType(PageView), const Offset(-300, 0), 800);
        await tester.pumpAndSettle();
        expect(selected?.id, 'w-a');

        // Tap indicator for Pull B
        await tester.tap(
          find.bySemanticsLabel('Selecionar Pull B, ficha 2 de 3'),
        );
        await tester.pumpAndSettle();
        expect(selected?.id, 'w-b');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'uniformizes card height across workouts with different exercise counts',
      (tester) async {
        const tallExercises = [
          WorkoutExercise(
            id: 'we-1',
            workoutId: 'w-tall',
            exerciseId: 'ex-1',
            sortOrder: 0,
            exercise: Exercise(
              id: 'ex-1',
              name: 'Supino reto',
              primaryMuscleGroup: 'Peito',
            ),
          ),
          WorkoutExercise(
            id: 'we-2',
            workoutId: 'w-tall',
            exerciseId: 'ex-2',
            sortOrder: 1,
            exercise: Exercise(
              id: 'ex-2',
              name: 'Supino inclinado',
              primaryMuscleGroup: 'Peito',
            ),
          ),
          WorkoutExercise(
            id: 'we-3',
            workoutId: 'w-tall',
            exerciseId: 'ex-3',
            sortOrder: 2,
            exercise: Exercise(
              id: 'ex-3',
              name: 'Crucifixo',
              primaryMuscleGroup: 'Peito',
            ),
          ),
          WorkoutExercise(
            id: 'we-4',
            workoutId: 'w-tall',
            exerciseId: 'ex-4',
            sortOrder: 3,
            exercise: Exercise(
              id: 'ex-4',
              name: 'Tríceps corda',
              primaryMuscleGroup: 'Braços',
            ),
          ),
        ];

        const mixedWorkouts = [
          Workout(
            id: 'w-short',
            trainingPlanId: 'p-1',
            name: 'Core',
            sortOrder: 0,
          ),
          Workout(
            id: 'w-tall',
            trainingPlanId: 'p-1',
            name: 'Upper A',
            sortOrder: 1,
            exercises: tallExercises,
          ),
        ];

        await tester.pumpWidget(
          createWidgetUnderTest(
            Center(
              child: TodayWorkoutCarousel(
                workouts: mixedWorkouts,
                selectedIndex: 0,
                activePlan: null,
                colorOverrides: const {},
                isLoading: false,
                onWorkoutSelected: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final cardBoxes = find
            .byType(LiftrWorkoutCard)
            .evaluate()
            .map((e) => (e.renderObject! as RenderBox).size.height)
            .toList();

        expect(cardBoxes.length, greaterThanOrEqualTo(2));
        for (final height in cardBoxes) {
          expect(height, closeTo(cardBoxes.first, 0.5));
        }
        expect(cardBoxes.first, greaterThan(220));
      },
    );
  });
}
