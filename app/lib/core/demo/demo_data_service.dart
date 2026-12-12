import 'dart:convert';

import 'package:personal_fitness_os/core/constants/app_config.dart';
import 'package:personal_fitness_os/core/demo/demo_catalog.dart';
import 'package:personal_fitness_os/features/body/data/datasources/weight_local_datasource.dart';
import 'package:personal_fitness_os/features/body/data/models/weight_entry_model.dart';
import 'package:personal_fitness_os/features/exercise_library/data/datasources/exercise_local_datasource.dart';
import 'package:personal_fitness_os/features/exercise_library/data/models/exercise_model.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';
import 'package:personal_fitness_os/features/training/data/datasources/training_local_datasource.dart';
import 'package:personal_fitness_os/features/training/data/models/set_template_model.dart';
import 'package:personal_fitness_os/features/training/data/models/training_plan_model.dart';
import 'package:personal_fitness_os/features/training/data/models/workout_exercise_model.dart';
import 'package:personal_fitness_os/features/training/data/models/workout_model.dart';
import 'package:personal_fitness_os/features/weekly_comparison/data/datasources/weekly_comparison_local_datasource.dart';
import 'package:personal_fitness_os/features/weekly_comparison/data/models/cardio_log_model.dart';
import 'package:personal_fitness_os/features/workout_session/data/datasources/session_local_datasource.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/logged_set_model.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/session_exercise_model.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/workout_session_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Seeds and resets realistic local demo data in [SharedPreferences] so
/// `--dart-define=DEMO_MODE=true` works immediately without touching Supabase DB.
abstract final class DemoDataService {
  static const String _seededKey = 'liftr_demo_seeded_v1';
  static const String _uid = AppConfig.demoUserId;

  static ExerciseModel _exById(String id) {
    return kDemoBaseExercises.firstWhere(
      (e) => e.id == id,
      orElse: () => kDemoBaseExercises.first,
    );
  }

  static List<SetTemplateModel> _templates(
    String workoutExerciseId, {
    int count = 3,
    int repsMin = 8,
    int repsMax = 12,
    double targetWeight = 60,
    int restSeconds = 120,
  }) {
    return [
      for (var i = 1; i <= count; i++)
        SetTemplateModel(
          id: 'demo-st-$workoutExerciseId-$i',
          workoutExerciseId: workoutExerciseId,
          setNumber: i,
          setType: 'working',
          targetRepsMin: repsMin,
          targetRepsMax: repsMax,
          targetRirMin: 1,
          targetRirMax: 2,
          targetWeight: targetWeight,
          restSeconds: restSeconds,
        ),
    ];
  }

  static WorkoutExerciseModel _workoutExercise({
    required String id,
    required String workoutId,
    required String exerciseId,
    required int sortOrder,
    int sets = 3,
    int repsMin = 8,
    int repsMax = 12,
    double weightKg = 60,
    int restSeconds = 120,
  }) {
    return WorkoutExerciseModel(
      id: id,
      workoutId: workoutId,
      exerciseId: exerciseId,
      sortOrder: sortOrder,
      exercise: _exById(exerciseId),
      setTemplates: _templates(
        id,
        count: sets,
        repsMin: repsMin,
        repsMax: repsMax,
        targetWeight: weightKg,
        restSeconds: restSeconds,
      ),
    );
  }

  static Future<void> ensureSeeded(
    SharedPreferences prefs, {
    bool force = false,
  }) async {
    if (!force && prefs.getBool(_seededKey) == true) return;

    if (force) {
      await _clearDemoKeys(prefs);
    }

    final now = DateTime.now();

    // 1. Profile & settings
    const settings = UserSettingsState(
      displayName: AppConfig.demoDisplayName,
      goal: UserGoal.bulking,
      experience: UserExperience.intermediate,
      activityLevel: ActivityLevel.moderatelyActive,
      trainingDaysPerWeek: 4,
      selectedSplitName: 'Upper / Lower',
      biologicalSex: 'M',
      age: 27,
      heightCm: 178,
      weightKg: 78.4,
      onboardingCompleted: true,
    );
    await prefs.setString(
      UserSettingsNotifier.storageKeyForUser(_uid),
      jsonEncode(settings.toJson()),
    );

    // 2. Bundled exercise catalog
    final exerciseLocal = ExerciseLocalDataSource(prefs, userId: _uid);
    await exerciseLocal.saveExercises(kDemoBaseExercises);

    // 3. Active Upper/Lower hypertrophy program
    const planId = 'demo-plan-ul';
    final upperA = WorkoutModel(
      id: 'demo-wk-upper-a',
      trainingPlanId: planId,
      name: 'Upper A',
      dayOfWeek: 1,
      sortOrder: 0,
      estimatedDurationMinutes: 55,
      exercises: [
        _workoutExercise(
          id: 'demo-we-ua-1',
          workoutId: 'demo-wk-upper-a',
          exerciseId: 'e3eeecf9-33fb-4460-b777-022605a2e1d9',
          sortOrder: 0,
          sets: 4,
          repsMin: 6,
          repsMax: 10,
          weightKg: 72.5,
          restSeconds: 150,
        ),
        _workoutExercise(
          id: 'demo-we-ua-2',
          workoutId: 'demo-wk-upper-a',
          exerciseId: '10209d56-dab0-4b41-acc5-e2137abb3140',
          sortOrder: 1,
          sets: 3,
          repsMin: 8,
          repsMax: 12,
          weightKg: 65,
          restSeconds: 120,
        ),
        _workoutExercise(
          id: 'demo-we-ua-3',
          workoutId: 'demo-wk-upper-a',
          exerciseId: '890d8920-68d0-48e8-81a0-c04788d4f898',
          sortOrder: 2,
          sets: 3,
          repsMin: 8,
          repsMax: 12,
          weightKg: 22,
          restSeconds: 120,
        ),
        _workoutExercise(
          id: 'demo-we-ua-4',
          workoutId: 'demo-wk-upper-a',
          exerciseId: '3820d5b0-f4ff-48b1-97b5-124a4bdf0efe',
          sortOrder: 3,
          sets: 3,
          repsMin: 10,
          repsMax: 15,
          weightKg: 30,
          restSeconds: 90,
        ),
      ],
    );

    final lowerA = WorkoutModel(
      id: 'demo-wk-lower-a',
      trainingPlanId: planId,
      name: 'Lower A',
      dayOfWeek: 2,
      sortOrder: 1,
      estimatedDurationMinutes: 60,
      exercises: [
        _workoutExercise(
          id: 'demo-we-la-1',
          workoutId: 'demo-wk-lower-a',
          exerciseId: 'bcc872bb-e208-4a02-baef-91b311a112c2',
          sortOrder: 0,
          sets: 4,
          repsMin: 6,
          repsMax: 10,
          weightKg: 95,
          restSeconds: 180,
        ),
        _workoutExercise(
          id: 'demo-we-la-2',
          workoutId: 'demo-wk-lower-a',
          exerciseId: '44523a6f-a4dd-4141-81df-3c4139e72b8b',
          sortOrder: 1,
          sets: 3,
          repsMin: 8,
          repsMax: 12,
          weightKg: 85,
          restSeconds: 150,
        ),
        _workoutExercise(
          id: 'demo-we-la-3',
          workoutId: 'demo-wk-lower-a',
          exerciseId: 'd14ef1c1-5db2-4f0b-8e01-3a6f447d1600',
          sortOrder: 2,
          sets: 3,
          repsMin: 10,
          repsMax: 15,
          weightKg: 180,
          restSeconds: 120,
        ),
        _workoutExercise(
          id: 'demo-we-la-4',
          workoutId: 'demo-wk-lower-a',
          exerciseId: '5062e81e-2c0c-4506-bbde-004162de4607',
          sortOrder: 3,
          sets: 3,
          repsMin: 10,
          repsMax: 15,
          weightKg: 50,
          restSeconds: 90,
        ),
      ],
    );

    final upperB = WorkoutModel(
      id: 'demo-wk-upper-b',
      trainingPlanId: planId,
      name: 'Upper B',
      dayOfWeek: 4,
      sortOrder: 2,
      estimatedDurationMinutes: 55,
      exercises: [
        _workoutExercise(
          id: 'demo-we-ub-1',
          workoutId: 'demo-wk-upper-b',
          exerciseId: '0ca56a7c-6882-43a4-818e-f10e88218572',
          sortOrder: 0,
          sets: 4,
          repsMin: 8,
          repsMax: 12,
          weightKg: 28,
          restSeconds: 120,
        ),
        _workoutExercise(
          id: 'demo-we-ub-2',
          workoutId: 'demo-wk-upper-b',
          exerciseId: '7c8ef3cf-c3fc-4f9a-ae36-64dfb20b79aa',
          sortOrder: 1,
          sets: 3,
          repsMin: 8,
          repsMax: 12,
          weightKg: 60,
          restSeconds: 120,
        ),
        _workoutExercise(
          id: 'demo-we-ub-3',
          workoutId: 'demo-wk-upper-b',
          exerciseId: 'a1d63696-e050-4b6c-a955-b768bf9bb91c',
          sortOrder: 2,
          sets: 3,
          repsMin: 12,
          repsMax: 15,
          weightKg: 12,
          restSeconds: 90,
        ),
        _workoutExercise(
          id: 'demo-we-ub-4',
          workoutId: 'demo-wk-upper-b',
          exerciseId: '96aaae61-e34b-41a4-8763-46b80005fba8',
          sortOrder: 3,
          sets: 3,
          repsMin: 8,
          repsMax: 12,
          weightKg: 32,
          restSeconds: 90,
        ),
      ],
    );

    final lowerB = WorkoutModel(
      id: 'demo-wk-lower-b',
      trainingPlanId: planId,
      name: 'Lower B',
      dayOfWeek: 5,
      sortOrder: 3,
      estimatedDurationMinutes: 55,
      exercises: [
        _workoutExercise(
          id: 'demo-we-lb-1',
          workoutId: 'demo-wk-lower-b',
          exerciseId: 'ed22f937-a396-4fa8-b123-625ef5467b17',
          sortOrder: 0,
          sets: 4,
          repsMin: 8,
          repsMax: 12,
          weightKg: 110,
          restSeconds: 150,
        ),
        _workoutExercise(
          id: 'demo-we-lb-2',
          workoutId: 'demo-wk-lower-b',
          exerciseId: '82f1db74-e3fe-4d03-9fa4-5c0f11a0470e',
          sortOrder: 1,
          sets: 3,
          repsMin: 8,
          repsMax: 12,
          weightKg: 100,
          restSeconds: 120,
        ),
        _workoutExercise(
          id: 'demo-we-lb-3',
          workoutId: 'demo-wk-lower-b',
          exerciseId: '144ac098-25b0-4e0d-9791-b7b24b74ea9c',
          sortOrder: 2,
          sets: 3,
          repsMin: 10,
          repsMax: 15,
          weightKg: 65,
          restSeconds: 90,
        ),
        _workoutExercise(
          id: 'demo-we-lb-4',
          workoutId: 'demo-wk-lower-b',
          exerciseId: 'caf13084-e309-4bab-b9af-a0668fcdf5b2',
          sortOrder: 3,
          sets: 3,
          repsMin: 12,
          repsMax: 15,
          weightKg: 70,
          restSeconds: 60,
        ),
      ],
    );

    final demoPlan = TrainingPlanModel(
      id: planId,
      userId: _uid,
      name: 'Hipertrofia Upper / Lower',
      description: 'Programa de demonstração focado em dupla progressão.',
      isActive: true,
      startDate: now.subtract(const Duration(days: 28)),
      workouts: [upperA, lowerA, upperB, lowerB],
      createdAt: now.subtract(const Duration(days: 28)),
    );
    final trainingLocal = TrainingLocalDataSource(prefs, userId: _uid);
    await trainingLocal.savePlans([demoPlan]);

    // 4. Completed sessions for progress charts, calendar stamps & previous loads
    final sessionLocal = SessionLocalDataSource(prefs, userId: _uid);
    final sessions = <WorkoutSessionModel>[
      _buildCompletedSession(
        id: 'demo-sess-1',
        workout: upperA,
        when: now.subtract(const Duration(days: 17)),
        durationSeconds: 3120,
        weightOffset: -5,
        reps: 9,
      ),
      _buildCompletedSession(
        id: 'demo-sess-2',
        workout: lowerA,
        when: now.subtract(const Duration(days: 14)),
        durationSeconds: 3420,
        weightOffset: -5,
        reps: 9,
      ),
      _buildCompletedSession(
        id: 'demo-sess-3',
        workout: upperB,
        when: now.subtract(const Duration(days: 11)),
        durationSeconds: 3000,
        weightOffset: -2.5,
        reps: 10,
      ),
      _buildCompletedSession(
        id: 'demo-sess-4',
        workout: lowerB,
        when: now.subtract(const Duration(days: 8)),
        durationSeconds: 3250,
        weightOffset: -2.5,
        reps: 10,
      ),
      _buildCompletedSession(
        id: 'demo-sess-5',
        workout: upperA,
        when: now.subtract(const Duration(days: 4)),
        durationSeconds: 3180,
        weightOffset: 0,
        reps: 10,
      ),
      _buildCompletedSession(
        id: 'demo-sess-6',
        workout: lowerB,
        when: now.subtract(const Duration(days: 2)),
        durationSeconds: 3300,
        weightOffset: 0,
        reps: 11,
      ),
    ];
    for (final session in sessions) {
      await sessionLocal.saveSession(session);
    }

    // 5. Weight history entries for weight trend chart
    final weightLocal = WeightLocalDataSource(prefs, userId: _uid);
    final weightPoints = <(int daysAgo, double kg)>[
      (24, 79.6),
      (20, 79.3),
      (16, 79.1),
      (12, 78.9),
      (9, 78.8),
      (6, 78.6),
      (3, 78.5),
      (0, 78.4),
    ];
    final weightModels = [
      for (var i = 0; i < weightPoints.length; i++)
        WeightEntryModel(
          id: 'demo-weight-$i',
          userId: _uid,
          weight: weightPoints[i].$2,
          measuredAt: now.subtract(Duration(days: weightPoints[i].$1)).toUtc(),
          createdAt: now.subtract(Duration(days: weightPoints[i].$1)).toUtc(),
        ),
    ];
    await weightLocal.saveEntries(weightModels);

    // 6. Cardio logs for weekly comparison
    final weeklyLocal = WeeklyComparisonLocalDataSource(prefs, userId: _uid);
    final cardioLogs = [
      CardioLogModel(
        id: 'demo-cardio-1',
        userId: _uid,
        modality: 'Esteira inclinada',
        durationSeconds: 1500,
        performedAt: now.subtract(const Duration(days: 3)),
        createdAt: now.subtract(const Duration(days: 3)),
      ),
      CardioLogModel(
        id: 'demo-cardio-2',
        userId: _uid,
        modality: 'Bicicleta ergométrica',
        durationSeconds: 1200,
        performedAt: now.subtract(const Duration(days: 9)),
        createdAt: now.subtract(const Duration(days: 9)),
      ),
    ];
    for (final log in cardioLogs) {
      await weeklyLocal.saveCardioLog(log);
    }

    await prefs.setBool(_seededKey, true);
  }

  static WorkoutSessionModel _buildCompletedSession({
    required String id,
    required WorkoutModel workout,
    required DateTime when,
    required int durationSeconds,
    required double weightOffset,
    required int reps,
  }) {
    final startedAt = DateTime(when.year, when.month, when.day, 18, 0);
    final completedAt = startedAt.add(Duration(seconds: durationSeconds));
    return WorkoutSessionModel(
      id: id,
      userId: _uid,
      workoutId: workout.id,
      workoutName: workout.name,
      startedAt: startedAt,
      completedAt: completedAt,
      durationSeconds: durationSeconds,
      status: 'completed',
      perceivedExertion: 8.0,
      executionScore: 92,
      mood: 'strong',
      exercises: [
        for (final we in workout.exercises)
          SessionExerciseModel(
            id: '$id-${we.id}',
            sessionId: id,
            exerciseId: we.exerciseId,
            sortOrder: we.sortOrder,
            exercise: we.exercise,
            targetRestSeconds: we.setTemplates.isNotEmpty
                ? we.setTemplates.first.restSeconds
                : 120,
            targetSetsCount: we.setTemplates.length,
            targetRepsMin: we.setTemplates.isNotEmpty
                ? (we.setTemplates.first.targetRepsMin ?? 8)
                : 8,
            targetRepsMax: we.setTemplates.isNotEmpty
                ? (we.setTemplates.first.targetRepsMax ?? 12)
                : 12,
            sets: [
              for (final st in we.setTemplates)
                LoggedSetModel(
                  id: '$id-${we.id}-s${st.setNumber}',
                  sessionExerciseId: '$id-${we.id}',
                  setNumber: st.setNumber,
                  setType: st.setType,
                  weightKg: ((st.targetWeight ?? 40) + weightOffset).clamp(
                    5.0,
                    500.0,
                  ),
                  repsCompleted: reps.clamp(
                    st.targetRepsMin ?? 6,
                    st.targetRepsMax ?? 15,
                  ),
                  rirActual: 2,
                  completedAt: completedAt,
                ),
            ],
          ),
      ],
      createdAt: startedAt,
    );
  }

  static Future<void> _clearDemoKeys(SharedPreferences prefs) async {
    final keysToRemove = prefs
        .getKeys()
        .where(
          (k) =>
              k == _seededKey ||
              k.endsWith('_$_uid') ||
              k.contains('_$_uid') ||
              k.startsWith('liftr_workout_queue_') ||
              k.startsWith('liftr_workout_card_colors'),
        )
        .toList();
    for (final key in keysToRemove) {
      await prefs.remove(key);
    }
  }
}
