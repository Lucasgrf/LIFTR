import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/result.dart';
import 'package:personal_fitness_os/features/workout_session/domain/repositories/session_repository.dart';

/// Persists superset/bi-set group assignments for exercises in an active session.
class UpdateSessionSupersetUseCase {
  const UpdateSessionSupersetUseCase(this._repository);

  final SessionRepository _repository;

  Future<Result<void, Failure>> execute({
    required String sessionId,
    required Map<String, String?> supersetByExerciseId,
  }) {
    if (sessionId.trim().isEmpty) {
      return Future.value(
        const Err(ValidationFailure('ID da sessão não pode ser vazio.')),
      );
    }
    if (supersetByExerciseId.isEmpty) {
      return Future.value(const Success(null));
    }
    return _repository.updateSessionExerciseSuperset(
      sessionId: sessionId.trim(),
      supersetByExerciseId: supersetByExerciseId,
    );
  }
}
