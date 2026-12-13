import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:personal_fitness_os/core/constants/app_config.dart';
import 'package:personal_fitness_os/core/demo/demo_data_service.dart';
import 'package:personal_fitness_os/core/demo/demo_remote_datasources.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/core/widgets/demo_banner_widget.dart';
import 'package:personal_fitness_os/features/body/data/datasources/weight_local_datasource.dart';
import 'package:personal_fitness_os/features/exercise_library/data/datasources/exercise_local_datasource.dart';
import 'package:personal_fitness_os/features/training/data/datasources/ai_workout_remote_datasource.dart';
import 'package:personal_fitness_os/features/training/data/datasources/training_local_datasource.dart';
import 'package:personal_fitness_os/features/training/domain/entities/ai_workout_request.dart';
import 'package:personal_fitness_os/features/training/domain/services/training_plan_share_codec.dart';
import 'package:personal_fitness_os/features/workout_session/data/datasources/session_local_datasource.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('DemoDataService & DemoRemoteDataSources', () {
    test('seeds and resets realistic demo data cleanly in SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await DemoDataService.ensureSeeded(prefs);

      final exLocal = ExerciseLocalDataSource(
        prefs,
        userId: AppConfig.demoUserId,
      );
      final trainingLocal = TrainingLocalDataSource(
        prefs,
        userId: AppConfig.demoUserId,
      );
      final sessionLocal = SessionLocalDataSource(
        prefs,
        userId: AppConfig.demoUserId,
      );
      final weightLocal = WeightLocalDataSource(
        prefs,
        userId: AppConfig.demoUserId,
      );

      expect(exLocal.getExercises(), isNotEmpty);
      expect(trainingLocal.getActivePlan()?.name, 'Hipertrofia Upper / Lower');
      expect(trainingLocal.getActivePlan()?.workouts, hasLength(4));
      expect(sessionLocal.getAllCachedSessions(), hasLength(6));
      expect(weightLocal.getAllEntries(), hasLength(8));

      // Mutate local state via DemoTrainingRemoteDataSource
      final remote = DemoTrainingRemoteDataSource(trainingLocal, exLocal);
      final created = await remote.insertTrainingPlan({
        'name': 'Plano IA Teste',
        'is_active': true,
      });
      expect(trainingLocal.getActivePlan()?.id, created.id);

      // Reset restores original demo seed
      await DemoDataService.ensureSeeded(prefs, force: true);
      expect(trainingLocal.getActivePlan()?.name, 'Hipertrofia Upper / Lower');
      expect(trainingLocal.getPlanById(created.id), isNull);
    });

    test('TrainingPlanShareCodec round-trips using cross-platform archive gzip', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await DemoDataService.ensureSeeded(prefs);
      final plan = TrainingLocalDataSource(
        prefs,
        userId: AppConfig.demoUserId,
      ).getActivePlan()!.toDomain();

      final code = TrainingPlanShareCodec.encode(plan);
      final decoded = TrainingPlanShareCodec.decode(code);

      expect(decoded.planName, plan.name);
      expect(decoded.workouts.length, plan.workouts.length);
    });

    test('DemoAiWorkoutRemoteDataSource maps rate limit 429 cleanly', () async {
      final mockHttp = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'error': 'DEMO_RATE_LIMIT',
            'message': 'Limite da demo atingido (5 gerações por hora).',
          }),
          429,
        ),
      );
      final ds = DemoAiWorkoutRemoteDataSource(
        httpClient: mockHttp,
        supabaseUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'demo-anon-key',
      );

      expect(
        () => ds.generatePlan(
          const AiWorkoutRequest(
            goal: AiWorkoutGoal.hypertrophy,
            experience: AiWorkoutExperience.intermediate,
            daysPerWeek: 4,
            sessionMinutes: 60,
          ),
        ),
        throwsA(
          isA<AiWorkoutException>().having(
            (e) => e.message,
            'message',
            contains('Limite'),
          ),
        ),
      );
    });

    test('DemoAiWorkoutRemoteDataSource maps TimeoutException without blaming connectivity', () async {
      final mockHttp = MockClient(
        (_) => Future<http.Response>.error(TimeoutException('timeout')),
      );
      final ds = DemoAiWorkoutRemoteDataSource(
        httpClient: mockHttp,
        supabaseUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'demo-anon-key',
      );

      expect(
        () => ds.generatePlan(
          const AiWorkoutRequest(
            goal: AiWorkoutGoal.hypertrophy,
            experience: AiWorkoutExperience.intermediate,
            daysPerWeek: 4,
            sessionMinutes: 60,
          ),
        ),
        throwsA(
          isA<AiWorkoutException>().having(
            (e) => e.message,
            'message',
            contains('demorou mais que o esperado'),
          ),
        ),
      );
    });
  });

  group('DemoBannerWidget', () {
    testWidgets('renders label and triggers Resetar callback with 48dp target', (tester) async {
      var resetTapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: DemoBannerWidget(onReset: () => resetTapped = true),
          ),
        ),
      );

      expect(find.text('Modo Demo (dados locais · IA ativa)'), findsOneWidget);
      final buttonSize = tester.getSize(find.byType(TextButton));
      expect(buttonSize.width, greaterThanOrEqualTo(48));
      expect(buttonSize.height, greaterThanOrEqualTo(48));

      await tester.tap(find.text('Resetar'));
      expect(resetTapped, isTrue);
    });
  });
}
