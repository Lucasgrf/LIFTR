import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/result.dart';
import 'package:personal_fitness_os/features/workout_session/domain/repositories/session_repository.dart';

class ReorderSessionExercisesUseCase {
  const ReorderSessionExercisesUseCase(this._repository);

  final SessionRepository _repository;

  Future<Result<void, Failure>> execute({
    required String sessionId,
    required List<String> orderedSessionExerciseIds,
  }) {
    return _repository.reorderSessionExercises(
      sessionId: sessionId,
      orderedSessionExerciseIds: orderedSessionExerciseIds,
    );
  }
}
