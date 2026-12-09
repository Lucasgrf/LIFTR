import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:personal_fitness_os/core/errors/result.dart';
import 'package:personal_fitness_os/features/history/data/datasources/history_remote_datasource.dart';
import 'package:personal_fitness_os/features/history/data/repositories/history_repository_impl.dart';
import 'package:personal_fitness_os/features/history/domain/entities/exercise_history_record.dart';
import 'package:personal_fitness_os/features/history/domain/usecases/get_exercise_history.dart';

class MockHistoryRemoteDataSource extends Mock
    implements HistoryRemoteDataSource {}

void main() {
  late MockHistoryRemoteDataSource mockDataSource;
  late HistoryRepositoryImpl repository;
  late GetExerciseHistoryUseCase getExerciseHistoryUseCase;

  final tExerciseRecord = ExerciseHistoryRecord(
    sessionId: 's-1',
    sessionName: 'Treino A',
    date: DateTime(2026, 8, 23),
    setsCount: 4,
    topWeightKg: 80.0,
    topReps: 10,
    bestEstimated1Rm: 106.7,
  );

  setUp(() {
    mockDataSource = MockHistoryRemoteDataSource();
    repository = HistoryRepositoryImpl(mockDataSource);
    getExerciseHistoryUseCase = GetExerciseHistoryUseCase(repository);
  });

  group('History Integration Test', () {
    test('should fetch exercise progression records with computed stats', () async {
      when(() => mockDataSource.fetchExerciseHistory(
            'ex-1',
            limit: any(named: 'limit'),
          )).thenAnswer((_) async => [tExerciseRecord]);

      final result = await getExerciseHistoryUseCase.execute('ex-1');

      expect(result.isSuccess, isTrue);
      final records = (result as Success<List<ExerciseHistoryRecord>, dynamic>).value;
      expect(records.length, 1);
      expect(records.first.topWeightKg, 80.0);
      expect(records.first.bestEstimated1Rm, 106.7);
    });
  });
}
