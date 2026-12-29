import 'package:personal_fitness_os/features/history/domain/entities/exercise_history_record.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/workout_session_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class HistoryRemoteDataSource {
  Future<List<WorkoutSessionModel>> fetchCompletedSessions({
    int limit = 50,
    int offset = 0,
  });

  Future<List<WorkoutSessionModel>> fetchSessionsInRange({
    required DateTime start,
    required DateTime end,
  });

  Future<List<ExerciseHistoryRecord>> fetchExerciseHistory(
    String exerciseId, {
    int limit = 30,
  });
}

class SupabaseHistoryRemoteDataSource implements HistoryRemoteDataSource {
  SupabaseHistoryRemoteDataSource(this._supabaseClient);

  final SupabaseClient _supabaseClient;

  static const _nestedQuery = '''
    *,
    workouts (name),
    workout_session_exercises (
      *,
      exercises!workout_session_exercises_exercise_id_fkey (*),
      logged_sets (*)
    )
  ''';

  @override
  Future<List<WorkoutSessionModel>> fetchCompletedSessions({
    int limit = 50,
    int offset = 0,
  }) async {
    final user = _supabaseClient.auth.currentUser;
    if (user == null) {
      throw const AuthException('Usuário não autenticado.');
    }

    final response = await _supabaseClient
        .from('workout_sessions')
        .select(_nestedQuery)
        .eq('user_id', user.id)
        .eq('status', 'completed')
        .order('completed_at', ascending: false)
        .range(offset, offset + limit - 1);

    return (response as List<dynamic>)
        .map((e) => WorkoutSessionModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<WorkoutSessionModel>> fetchSessionsInRange({
    required DateTime start,
    required DateTime end,
  }) async {
    final user = _supabaseClient.auth.currentUser;
    if (user == null) {
      throw const AuthException('Usuário não autenticado.');
    }

    final response = await _supabaseClient
        .from('workout_sessions')
        .select(_nestedQuery)
        .eq('user_id', user.id)
        .eq('status', 'completed')
        .gte('completed_at', start.toUtc().toIso8601String())
        .lte('completed_at', end.toUtc().toIso8601String())
        .order('completed_at', ascending: true);

    return (response as List<dynamic>)
        .map((e) => WorkoutSessionModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<ExerciseHistoryRecord>> fetchExerciseHistory(
    String exerciseId, {
    int limit = 30,
  }) async {
    final user = _supabaseClient.auth.currentUser;
    if (user == null) {
      throw const AuthException('Usuário não autenticado.');
    }

    final response = await _supabaseClient
        .from('workout_session_exercises')
        .select('''
          id,
          exercise_id,
          workout_sessions!inner (
            id,
            workout_name,
            started_at,
            completed_at,
            status,
            user_id,
            workouts (name)
          ),
          logged_sets (
            id,
            set_type,
            weight_kg,
            reps_completed,
            rir_actual
          )
        ''')
        .eq('exercise_id', exerciseId)
        .eq('workout_sessions.user_id', user.id)
        .eq('workout_sessions.status', 'completed')
        .order('workout_sessions(completed_at)', ascending: false)
        .limit(limit);

    final records = <ExerciseHistoryRecord>[];

    for (final row in response as List<dynamic>) {
      final data = row as Map<String, dynamic>;
      final sessionMap = data['workout_sessions'] as Map<String, dynamic>;
      final setsList = (data['logged_sets'] as List<dynamic>?) ?? [];

      String sessionName = sessionMap['workout_name'] as String? ?? 'Treino Avulso';
      if (sessionMap['workouts'] != null && sessionMap['workouts'] is Map<String, dynamic>) {
        sessionName = sessionMap['workouts']['name'] as String? ?? sessionName;
      }

      final date = DateTime.parse(
        (sessionMap['completed_at'] ?? sessionMap['started_at']) as String,
      ).toLocal();

      double maxWeight = 0.0;
      int maxReps = 0;
      double max1Rm = 0.0;

      for (final s in setsList) {
        final setMap = s as Map<String, dynamic>;
        final w = (setMap['weight_kg'] as num?)?.toDouble() ?? 0.0;
        final r = (setMap['reps_completed'] as int?) ?? 0;
        if (w > maxWeight) maxWeight = w;
        if (r > maxReps) maxReps = r;

        final estimated1Rm = w * (1.0 + r / 30.0);
        if (estimated1Rm > max1Rm) max1Rm = estimated1Rm;
      }

      records.add(
        ExerciseHistoryRecord(
          sessionId: sessionMap['id'] as String,
          sessionName: sessionName,
          date: date,
          setsCount: setsList.length,
          topWeightKg: maxWeight,
          topReps: maxReps,
          bestEstimated1Rm: max1Rm,
        ),
      );
    }

    records.sort((a, b) => b.date.compareTo(a.date));
    return records;
  }
}
