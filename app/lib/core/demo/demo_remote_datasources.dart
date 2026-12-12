import 'package:personal_fitness_os/core/constants/app_config.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/features/exercise_library/data/datasources/exercise_local_datasource.dart';
import 'package:personal_fitness_os/features/exercise_library/data/datasources/exercise_remote_datasource.dart';
import 'package:personal_fitness_os/features/exercise_library/data/models/exercise_model.dart';
import 'package:personal_fitness_os/features/training/data/datasources/training_local_datasource.dart';
import 'package:personal_fitness_os/features/training/data/datasources/training_remote_datasource.dart';
import 'package:personal_fitness_os/features/training/data/models/set_template_model.dart';
import 'package:personal_fitness_os/features/training/data/models/training_plan_model.dart';
import 'package:personal_fitness_os/features/training/data/models/workout_exercise_model.dart';
import 'package:personal_fitness_os/features/training/data/models/workout_model.dart';
import 'package:uuid/uuid.dart';

/// Local-only implementation of [TrainingRemoteDataSource] used when
/// `AppConfig.isDemoMode` is enabled so visitors can create, edit, activate,
/// reorder, and delete programs (including AI-generated plans) in browser
/// `SharedPreferences` without hitting production Supabase.
class DemoTrainingRemoteDataSource implements TrainingRemoteDataSource {
  DemoTrainingRemoteDataSource(this._local, this._exerciseLocal);

  final TrainingLocalDataSource _local;
  final ExerciseLocalDataSource _exerciseLocal;
  static const _uuid = Uuid();

  @override
  Future<List<TrainingPlanModel>> fetchTrainingPlans() async =>
      _local.getAllPlans();

  @override
  Future<TrainingPlanModel?> fetchActiveTrainingPlan() async =>
      _local.getActivePlan();

  @override
  Future<TrainingPlanModel> fetchTrainingPlanById(String id) async {
    final plan = _local.getPlanById(id);
    if (plan == null) {
      throw StateError('Programa não encontrado ($id).');
    }
    return plan;
  }

  @override
  Future<TrainingPlanModel> insertTrainingPlan(Map<String, dynamic> data) async {
    final now = DateTime.now();
    final plan = TrainingPlanModel(
      id: 'demo-plan-${_uuid.v4()}',
      userId: AppConfig.demoUserId,
      name: data['name'] as String? ?? 'Programa LIFTR',
      description: data['description'] as String?,
      isActive: data['is_active'] as bool? ?? false,
      startDate: data['start_date'] != null
          ? DateTime.tryParse(data['start_date'] as String)
          : now,
      endDate: data['end_date'] != null
          ? DateTime.tryParse(data['end_date'] as String)
          : null,
      workouts: const [],
      createdAt: now,
    );
    await _local.savePlan(plan);
    return plan;
  }

  @override
  Future<TrainingPlanModel> setActivePlan(String planId) async {
    final all = _local.getAllPlans();
    TrainingPlanModel? activated;
    final updated = <TrainingPlanModel>[];
    for (final plan in all) {
      final isTarget = plan.id == planId;
      final next = TrainingPlanModel(
        id: plan.id,
        userId: plan.userId,
        name: plan.name,
        description: plan.description,
        isActive: isTarget,
        startDate: plan.startDate,
        endDate: plan.endDate,
        workouts: plan.workouts,
        createdAt: plan.createdAt,
        deletedAt: plan.deletedAt,
      );
      updated.add(next);
      if (isTarget) activated = next;
    }
    await _local.savePlans(updated);
    if (activated == null) {
      throw StateError('Programa não encontrado ($planId).');
    }
    return activated;
  }

  @override
  Future<WorkoutModel> insertWorkout(Map<String, dynamic> data) async {
    final planId = data['training_plan_id'] as String;
    final plan = await fetchTrainingPlanById(planId);
    final workout = WorkoutModel(
      id: 'demo-wk-${_uuid.v4()}',
      trainingPlanId: planId,
      name: data['name'] as String? ?? 'Treino',
      dayOfWeek: data['day_of_week'] as int?,
      sortOrder: data['sort_order'] as int? ?? plan.workouts.length,
      notes: data['notes'] as String?,
      estimatedDurationMinutes: data['estimated_duration_minutes'] as int?,
      exercises: const [],
      createdAt: DateTime.now(),
    );
    await _local.savePlan(
      TrainingPlanModel(
        id: plan.id,
        userId: plan.userId,
        name: plan.name,
        description: plan.description,
        isActive: plan.isActive,
        startDate: plan.startDate,
        endDate: plan.endDate,
        workouts: [...plan.workouts, workout],
        createdAt: plan.createdAt,
        deletedAt: plan.deletedAt,
      ),
    );
    return workout;
  }

  @override
  Future<WorkoutExerciseModel> insertWorkoutExercise(
    Map<String, dynamic> data,
  ) async {
    final workoutId = data['workout_id'] as String;
    final exerciseId = data['exercise_id'] as String;
    final exerciseModel = _exerciseLocal.getExerciseById(exerciseId);

    for (final plan in _local.getAllPlans()) {
      final wIdx = plan.workouts.indexWhere((w) => w.id == workoutId);
      if (wIdx < 0) continue;

      final workout = plan.workouts[wIdx];
      final created = WorkoutExerciseModel(
        id: 'demo-we-${_uuid.v4()}',
        workoutId: workoutId,
        exerciseId: exerciseId,
        sortOrder: data['sort_order'] as int? ?? workout.exercises.length,
        notes: data['notes'] as String?,
        exercise: exerciseModel,
        setTemplates: const [],
        createdAt: DateTime.now(),
      );

      final updatedWorkouts = [...plan.workouts];
      updatedWorkouts[wIdx] = WorkoutModel(
        id: workout.id,
        trainingPlanId: workout.trainingPlanId,
        name: workout.name,
        dayOfWeek: workout.dayOfWeek,
        sortOrder: workout.sortOrder,
        notes: workout.notes,
        estimatedDurationMinutes: workout.estimatedDurationMinutes,
        exercises: [...workout.exercises, created],
        createdAt: workout.createdAt,
      );

      await _local.savePlan(
        TrainingPlanModel(
          id: plan.id,
          userId: plan.userId,
          name: plan.name,
          description: plan.description,
          isActive: plan.isActive,
          startDate: plan.startDate,
          endDate: plan.endDate,
          workouts: updatedWorkouts,
          createdAt: plan.createdAt,
          deletedAt: plan.deletedAt,
        ),
      );
      return created;
    }

    throw StateError('Sessão de treino não encontrada ($workoutId).');
  }

  @override
  Future<List<SetTemplateModel>> setExerciseTemplates(
    String workoutExerciseId,
    List<Map<String, dynamic>> templates,
  ) async {
    final models = [
      for (var i = 0; i < templates.length; i++)
        SetTemplateModel(
          id: 'demo-st-${_uuid.v4()}',
          workoutExerciseId: workoutExerciseId,
          setNumber: templates[i]['set_number'] as int? ?? (i + 1),
          setType: templates[i]['set_type'] as String? ?? 'working',
          targetRepsMin: templates[i]['target_reps_min'] as int?,
          targetRepsMax: templates[i]['target_reps_max'] as int?,
          targetRirMin: templates[i]['target_rir_min'] as int?,
          targetRirMax: templates[i]['target_rir_max'] as int?,
          targetWeight: (templates[i]['target_weight'] as num?)?.toDouble(),
          restSeconds:
              templates[i]['rest_seconds'] as int? ??
              AppConstants.defaultRestSeconds,
          notes: templates[i]['notes'] as String?,
          createdAt: DateTime.now(),
        ),
    ];

    for (final plan in _local.getAllPlans()) {
      var changed = false;
      final updatedWorkouts = <WorkoutModel>[];
      for (final workout in plan.workouts) {
        final updatedExercises = <WorkoutExerciseModel>[];
        for (final we in workout.exercises) {
          if (we.id == workoutExerciseId) {
            changed = true;
            updatedExercises.add(
              WorkoutExerciseModel(
                id: we.id,
                workoutId: we.workoutId,
                exerciseId: we.exerciseId,
                sortOrder: we.sortOrder,
                notes: we.notes,
                replacedExerciseId: we.replacedExerciseId,
                replacedAt: we.replacedAt,
                exercise: we.exercise,
                setTemplates: models,
                createdAt: we.createdAt,
              ),
            );
          } else {
            updatedExercises.add(we);
          }
        }
        updatedWorkouts.add(
          WorkoutModel(
            id: workout.id,
            trainingPlanId: workout.trainingPlanId,
            name: workout.name,
            dayOfWeek: workout.dayOfWeek,
            sortOrder: workout.sortOrder,
            notes: workout.notes,
            estimatedDurationMinutes: workout.estimatedDurationMinutes,
            exercises: updatedExercises,
            createdAt: workout.createdAt,
          ),
        );
      }
      if (changed) {
        await _local.savePlan(
          TrainingPlanModel(
            id: plan.id,
            userId: plan.userId,
            name: plan.name,
            description: plan.description,
            isActive: plan.isActive,
            startDate: plan.startDate,
            endDate: plan.endDate,
            workouts: updatedWorkouts,
            createdAt: plan.createdAt,
            deletedAt: plan.deletedAt,
          ),
        );
        return models;
      }
    }
    return models;
  }

  @override
  Future<void> reorderWorkoutExercises(
    String workoutId,
    List<String> orderedIds,
  ) async {
    for (final plan in _local.getAllPlans()) {
      final wIdx = plan.workouts.indexWhere((w) => w.id == workoutId);
      if (wIdx < 0) continue;
      final workout = plan.workouts[wIdx];
      final byId = {for (final ex in workout.exercises) ex.id: ex};
      final reordered = <WorkoutExerciseModel>[];
      for (var i = 0; i < orderedIds.length; i++) {
        final ex = byId[orderedIds[i]];
        if (ex != null) {
          reordered.add(
            WorkoutExerciseModel(
              id: ex.id,
              workoutId: ex.workoutId,
              exerciseId: ex.exerciseId,
              sortOrder: i,
              notes: ex.notes,
              replacedExerciseId: ex.replacedExerciseId,
              replacedAt: ex.replacedAt,
              exercise: ex.exercise,
              setTemplates: ex.setTemplates,
              createdAt: ex.createdAt,
            ),
          );
        }
      }
      final updatedWorkouts = [...plan.workouts];
      updatedWorkouts[wIdx] = WorkoutModel(
        id: workout.id,
        trainingPlanId: workout.trainingPlanId,
        name: workout.name,
        dayOfWeek: workout.dayOfWeek,
        sortOrder: workout.sortOrder,
        notes: workout.notes,
        estimatedDurationMinutes: workout.estimatedDurationMinutes,
        exercises: reordered,
        createdAt: workout.createdAt,
      );
      await _local.savePlan(
        TrainingPlanModel(
          id: plan.id,
          userId: plan.userId,
          name: plan.name,
          description: plan.description,
          isActive: plan.isActive,
          startDate: plan.startDate,
          endDate: plan.endDate,
          workouts: updatedWorkouts,
          createdAt: plan.createdAt,
          deletedAt: plan.deletedAt,
        ),
      );
      return;
    }
  }

  @override
  Future<void> reorderPlanWorkouts(
    String trainingPlanId,
    List<String> orderedIds,
  ) async {
    final plan = _local.getPlanById(trainingPlanId);
    if (plan == null) return;
    final byId = {for (final w in plan.workouts) w.id: w};
    final reordered = <WorkoutModel>[];
    for (var i = 0; i < orderedIds.length; i++) {
      final w = byId[orderedIds[i]];
      if (w != null) {
        reordered.add(
          WorkoutModel(
            id: w.id,
            trainingPlanId: w.trainingPlanId,
            name: w.name,
            dayOfWeek: w.dayOfWeek,
            sortOrder: i,
            notes: w.notes,
            estimatedDurationMinutes: w.estimatedDurationMinutes,
            exercises: w.exercises,
            createdAt: w.createdAt,
          ),
        );
      }
    }
    await _local.savePlan(
      TrainingPlanModel(
        id: plan.id,
        userId: plan.userId,
        name: plan.name,
        description: plan.description,
        isActive: plan.isActive,
        startDate: plan.startDate,
        endDate: plan.endDate,
        workouts: reordered,
        createdAt: plan.createdAt,
        deletedAt: plan.deletedAt,
      ),
    );
  }

  @override
  Future<void> softDeleteTrainingPlan(String planId) =>
      _local.removePlan(planId);

  @override
  Future<void> deleteWorkout(String workoutId) async {
    for (final plan in _local.getAllPlans()) {
      if (!plan.workouts.any((w) => w.id == workoutId)) continue;
      await _local.savePlan(
        TrainingPlanModel(
          id: plan.id,
          userId: plan.userId,
          name: plan.name,
          description: plan.description,
          isActive: plan.isActive,
          startDate: plan.startDate,
          endDate: plan.endDate,
          workouts: plan.workouts.where((w) => w.id != workoutId).toList(),
          createdAt: plan.createdAt,
          deletedAt: plan.deletedAt,
        ),
      );
      return;
    }
  }

  @override
  Future<void> deleteWorkoutExercise(String workoutExerciseId) async {
    for (final plan in _local.getAllPlans()) {
      var changed = false;
      final updatedWorkouts = <WorkoutModel>[];
      for (final w in plan.workouts) {
        final filtered = w.exercises
            .where((e) => e.id != workoutExerciseId)
            .toList();
        if (filtered.length != w.exercises.length) {
          changed = true;
        }
        updatedWorkouts.add(
          WorkoutModel(
            id: w.id,
            trainingPlanId: w.trainingPlanId,
            name: w.name,
            dayOfWeek: w.dayOfWeek,
            sortOrder: w.sortOrder,
            notes: w.notes,
            estimatedDurationMinutes: w.estimatedDurationMinutes,
            exercises: filtered,
            createdAt: w.createdAt,
          ),
        );
      }
      if (changed) {
        await _local.savePlan(
          TrainingPlanModel(
            id: plan.id,
            userId: plan.userId,
            name: plan.name,
            description: plan.description,
            isActive: plan.isActive,
            startDate: plan.startDate,
            endDate: plan.endDate,
            workouts: updatedWorkouts,
            createdAt: plan.createdAt,
            deletedAt: plan.deletedAt,
          ),
        );
        return;
      }
    }
  }
}

/// Local-only implementation of [ExerciseRemoteDataSource] for Demo Mode.
class DemoExerciseRemoteDataSource implements ExerciseRemoteDataSource {
  DemoExerciseRemoteDataSource(this._local);

  final ExerciseLocalDataSource _local;
  static const _uuid = Uuid();

  @override
  Future<List<ExerciseModel>> fetchExercises() async => _local.getExercises();

  @override
  Future<ExerciseModel> fetchExerciseById(String id) async {
    final found = _local.getExerciseById(id);
    if (found == null) {
      throw StateError('Exercício não encontrado ($id).');
    }
    return found;
  }

  @override
  Future<ExerciseModel> insertCustomExercise(Map<String, dynamic> data) async {
    final created = ExerciseModel(
      id: 'demo-ex-${_uuid.v4()}',
      userId: AppConfig.demoUserId,
      name: data['name'] as String? ?? 'Exercício personalizado',
      primaryMuscleGroup: data['primary_muscle_group'] as String? ?? 'chest',
      secondaryMuscles: (data['secondary_muscles'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      equipment: data['equipment'] as String?,
      movementPattern: data['movement_pattern'] as String?,
      instructions: data['instructions'] as String?,
      commonMistakes: data['common_mistakes'] as String?,
      personalNotes: data['personal_notes'] as String?,
      isCustom: true,
      createdAt: DateTime.now(),
    );
    await _local.upsertExercise(created);
    return created;
  }

  @override
  Future<ExerciseModel> updateExerciseNotes(
    String exerciseId,
    String notes,
  ) async {
    final existing = await fetchExerciseById(exerciseId);
    final updated = ExerciseModel(
      id: existing.id,
      userId: existing.userId,
      name: existing.name,
      primaryMuscleGroup: existing.primaryMuscleGroup,
      secondaryMuscles: existing.secondaryMuscles,
      equipment: existing.equipment,
      movementPattern: existing.movementPattern,
      instructions: existing.instructions,
      commonMistakes: existing.commonMistakes,
      videoUrl: existing.videoUrl,
      personalNotes: notes,
      isCustom: existing.isCustom,
      createdAt: existing.createdAt,
      deletedAt: existing.deletedAt,
    );
    await _local.upsertExercise(updated);
    return updated;
  }

  @override
  Future<void> softDeleteExercise(String id) async {
    final remaining = _local.getExercises().where((e) => e.id != id).toList();
    await _local.saveExercises(remaining);
  }
}
