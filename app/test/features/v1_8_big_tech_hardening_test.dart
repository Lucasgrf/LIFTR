import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:personal_fitness_os/core/errors/diagnostic_log_buffer.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/core/theme/app_theme.dart';
import 'package:personal_fitness_os/core/update/app_update_info.dart';
import 'package:personal_fitness_os/core/update/app_update_platform.dart';
import 'package:personal_fitness_os/core/update/app_update_service.dart';
import 'package:personal_fitness_os/features/body/data/datasources/weight_local_datasource.dart';
import 'package:personal_fitness_os/features/body/data/datasources/weight_remote_datasource.dart';
import 'package:personal_fitness_os/features/body/data/models/weight_entry_model.dart';
import 'package:personal_fitness_os/features/body/data/repositories/weight_repository_impl.dart';
import 'package:personal_fitness_os/features/body/domain/entities/body_measurement_entry.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/body_measurements_provider.dart';
import 'package:personal_fitness_os/features/exercise_library/data/datasources/exercise_local_datasource.dart';
import 'package:personal_fitness_os/features/exercise_library/data/datasources/exercise_remote_datasource.dart';
import 'package:personal_fitness_os/features/exercise_library/data/models/exercise_model.dart';
import 'package:personal_fitness_os/features/exercise_library/data/repositories/exercise_repository_impl.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/history/data/services/recap_export_service.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/screens/liftr_recap_screen.dart';
import 'package:personal_fitness_os/features/settings/presentation/screens/settings_screen.dart';
import 'package:personal_fitness_os/features/workout_session/data/datasources/session_local_datasource.dart';
import 'package:personal_fitness_os/features/workout_session/data/datasources/session_remote_datasource.dart';
import 'package:personal_fitness_os/features/workout_session/data/models/logged_set_model.dart';
import 'package:personal_fitness_os/features/workout_session/data/repositories/session_repository_impl.dart';
import 'package:personal_fitness_os/features/workout_session/data/services/rest_timer_alert_service.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/unilateral_load_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _NoopUpdatePlatform implements AppUpdatePlatform {
  @override
  bool get isAndroidSupported => true;

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<InstalledAppVersion?> getInstalledVersion() async =>
      const InstalledAppVersion(versionName: '1.8.0', buildNumber: 130);

  @override
  Future<String?> getUpdatesCacheDir() async => Directory.systemTemp.path;

  @override
  Future<bool> installApk(String filePath) async => true;

  @override
  Future<bool> openInstallPermissionSettings() async => true;
}

class _FakeSessionRemote extends Fake implements SessionRemoteDataSource {
  int insertSetCalls = 0;
  PostgrestException? failWith;
  Duration delay = Duration.zero;

  @override
  Future<LoggedSetModel> insertLoggedSet(
    Map<String, dynamic> data,
  ) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    insertSetCalls++;
    if (failWith != null) throw failWith!;
    return LoggedSetModel(
      id: (data['id'] as String?) ?? 'set-1',
      sessionExerciseId: (data['session_exercise_id'] as String?) ?? 'se-1',
      setNumber: (data['set_number'] as num?)?.toInt() ?? 1,
      weightKg: (data['weight_kg'] as num?)?.toDouble() ?? 0,
      repsCompleted: (data['reps_completed'] as num?)?.toInt() ?? 0,
      completedAt: DateTime(2026, 12, 30),
    );
  }

  @override
  Future<void> deleteLoggedSet(String setId) async {}
}

class _FakeWeightRemote extends Fake implements WeightRemoteDataSource {
  Object? failWith;

  @override
  Future<WeightEntryModel> insertWeightEntry(Map<String, dynamic> data) async {
    if (failWith != null) throw failWith!;
    return WeightEntryModel(
      id: 'remote-1',
      userId: 'u1',
      weight: (data['weight'] as num).toDouble(),
      measuredAt: DateTime.parse(data['measured_at'] as String),
    );
  }

  @override
  Future<void> deleteWeightEntry(String entryId) async {
    if (failWith != null) throw failWith!;
  }
}

class _FakeExerciseRemote extends Fake implements ExerciseRemoteDataSource {
  _FakeExerciseRemote(this.items);
  List<ExerciseModel> items;
  final Map<String, String> updatedNotes = {};

  @override
  Future<List<ExerciseModel>> fetchExercises() async => items;

  @override
  Future<ExerciseModel> updateExerciseNotes(
    String exerciseId,
    String notes,
  ) async {
    updatedNotes[exerciseId] = notes;
    final idx = items.indexWhere((e) => e.id == exerciseId);
    final updated = ExerciseModel.fromDomain(
      items[idx].toDomain().copyWith(personalNotes: notes),
    );
    items[idx] = updated;
    return updated;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  group('DiagnosticLogBuffer', () {
    test('redacts tokens, JWTs, emails, query secrets and caps size', () {
      final buffer = DiagnosticLogBuffer(maxEntries: 3);
      buffer.record(
        error: Exception(
          'Bearer abc123.def.ghi eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.sig123 user@example.com ?key=MY_SECRET',
        ),
        context: 'TestCtx',
      );
      buffer.record(error: 'err2');
      buffer.record(error: 'err3');
      buffer.record(error: 'err4');

      expect(buffer.length, 3);
      expect(buffer.entries.first.message, 'err2');

      final report = DiagnosticLogBuffer(maxEntries: 5)
        ..record(
          error: 'Authorization: Bearer secret_token user@liftr.app apikey=xyz999',
          context: 'Auth',
        );
      final jsonStr = report.buildDiagnosticsReport(
        appVersion: 'v1.8.0 (build 130)',
        pendingSessionOps: 2,
        pendingWeightOps: 1,
        isDemoMode: false,
      );
      expect(jsonStr.contains('secret_token'), isFalse);
      expect(jsonStr.contains('user@liftr.app'), isFalse);
      expect(jsonStr.contains('xyz999'), isFalse);
      expect(jsonStr.contains('[REDACTED]'), isTrue);
      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
      expect(decoded['outbox']['pending_session_ops'], 2);
      expect(decoded['outbox']['pending_weight_ops'], 1);
    });
  });

  group('AppUpdateService hardening', () {
    test('rejects HTTP, untrusted hosts, and missing SHA-256 (fail-closed)', () async {
      final service = AppUpdateService(platform: _NoopUpdatePlatform());

      expect(
        AppUpdateService.isTrustedDownloadUri(
          Uri.parse('https://github.com/Lucasgrf/LIFTR/releases/download/v1/a.apk'),
        ),
        isTrue,
      );
      expect(
        AppUpdateService.isTrustedDownloadUri(
          Uri.parse('http://github.com/Lucasgrf/LIFTR/releases/download/v1/a.apk'),
        ),
        isFalse,
      );
      expect(
        AppUpdateService.isTrustedDownloadUri(
          Uri.parse('https://evil.example.com/a.apk'),
        ),
        isFalse,
      );

      const missingSha = AppUpdateInfo(
        tagName: 'v1.8.0-build.130',
        versionName: '1.8.0',
        buildNumber: 130,
        releaseNotes: '',
        apkDownloadUrl:
            'https://github.com/Lucasgrf/LIFTR/releases/download/v1.8.0-build.130/app.apk',
        apkFileName: 'app.apk',
        apkSizeBytes: 100,
      );
      await expectLater(
        () => service.downloadAndVerifyApk(missingSha),
        throwsA(isA<AppUpdateIntegrityException>()),
      );

      const untrustedHost = AppUpdateInfo(
        tagName: 'v1.8.0-build.130',
        versionName: '1.8.0',
        buildNumber: 130,
        releaseNotes: '',
        apkDownloadUrl: 'https://evil.example.com/app.apk',
        apkFileName: 'app.apk',
        apkSizeBytes: 100,
        sha256DownloadUrl: 'https://evil.example.com/app.apk.sha256',
      );
      await expectLater(
        () => service.downloadAndVerifyApk(untrustedHost),
        throwsA(isA<AppUpdateIntegrityException>()),
      );
    });
  });

  group('Offline outbox reliability', () {
    test('SessionRepositoryImpl coalesces concurrent sync calls', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final local = SessionLocalDataSource(prefs, userId: 'u1');
      final remote = _FakeSessionRemote()
        ..delay = const Duration(milliseconds: 40);
      await local.enqueueOp(
        PendingSessionOp(
          id: 'op-1',
          type: PendingSessionOpType.logSet,
          payload: const {'id': 'set-1', 'weight_kg': 80},
          createdAt: DateTime(2026, 12, 30),
        ),
      );
      final repo = SessionRepositoryImpl(remote, localDataSource: local);

      final results = await Future.wait([
        repo.syncPendingOperations(),
        repo.syncPendingOperations(),
      ]);
      expect(results, [true, true]);
      expect(remote.insertSetCalls, 1);
      expect(local.pendingCount, 0);
    });

    test('SessionRepositoryImpl quarantines permanent 22P02 poison op after 3 failures', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final local = SessionLocalDataSource(prefs, userId: 'u1');
      final remote = _FakeSessionRemote()
        ..failWith = const PostgrestException(message: 'invalid uuid', code: '22P02');
      await local.enqueueOp(
        PendingSessionOp(
          id: 'poison-1',
          type: PendingSessionOpType.logSet,
          payload: const {'id': 'bad-uuid'},
          createdAt: DateTime(2026, 12, 30),
        ),
      );
      final repo = SessionRepositoryImpl(remote, localDataSource: local);

      expect(await repo.syncPendingOperations(), isFalse);
      expect(await repo.syncPendingOperations(), isFalse);
      // 3rd failure quarantines op and completes loop cleanly.
      expect(await repo.syncPendingOperations(), isTrue);
      expect(local.pendingCount, 0);
      expect(prefs.getString('liftr_dead_letter_ops_v1_u1'), isNotNull);
    });

    test('WeightRepositoryImpl preserves ops on 500/401 server errors', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final local = WeightLocalDataSource(prefs, userId: 'u1');
      final remote = _FakeWeightRemote()
        ..failWith = const PostgrestException(message: 'server error', code: '500');
      await local.enqueueOp(
        PendingWeightOp(
          id: 'w-op-1',
          type: PendingWeightOpType.logWeight,
          payload: {
            'weight': 78.5,
            'measured_at': DateTime(2026, 12, 30).toIso8601String(),
          },
          createdAt: DateTime(2026, 12, 30),
        ),
      );
      final repo = WeightRepositoryImpl(remote, localDataSource: local);
      await repo.syncPendingOperations();
      expect(local.pendingCount, 1);
    });

    test('WeightLocalDataSource skips malformed item and coalesces same-day upserts', () async {
      SharedPreferences.setMockInitialValues({
        'liftr_cached_weight_entries_v1_u1': jsonEncode([
          'broken',
          {
            'id': 'w1',
            'user_id': 'u1',
            'weight': 80.0,
            'measured_at': DateTime(2026, 12, 30, 8).toIso8601String(),
          },
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final local = WeightLocalDataSource(prefs, userId: 'u1');
      final entries = local.getAllEntries();
      expect(entries.length, 1);
      expect(entries.first.weight, 80.0);

      final otherUser = WeightLocalDataSource(prefs, userId: 'u2');
      expect(otherUser.getAllEntries(), isEmpty);

      await local.enqueueOp(
        PendingWeightOp(
          id: 'op-a',
          type: PendingWeightOpType.upsertDaily,
          payload: {
            'weight': 80.1,
            'measured_at': DateTime(2026, 12, 30, 8).toIso8601String(),
          },
          createdAt: DateTime(2026, 12, 30, 8),
        ),
      );
      await local.enqueueOp(
        PendingWeightOp(
          id: 'op-b',
          type: PendingWeightOpType.upsertDaily,
          payload: {
            'weight': 80.4,
            'measured_at': DateTime(2026, 12, 30, 20).toIso8601String(),
          },
          createdAt: DateTime(2026, 12, 30, 20),
        ),
      );
      expect(local.pendingCount, 1);
      expect(local.getPendingOps().single.id, 'op-b');
    });

    test('ExerciseRepositoryImpl preserves offline personal notes across refresh and flushes online', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final local = ExerciseLocalDataSource(prefs, userId: 'u1');
      final base = ExerciseModel(
        id: 'ex-1',
        name: 'Supino',
        primaryMuscleGroup: 'chest',
        createdAt: DateTime(2026, 1, 1),
      );
      await local.saveExercises([base]);
      final remote = _FakeExerciseRemote([base]);

      var offline = true;
      final repo = ExerciseRepositoryImpl(
        remote,
        localDataSource: local,
        isOfflineMode: () => offline,
      );

      await repo.updateExerciseNotes(exerciseId: 'ex-1', notes: 'Banco furo 4');
      expect(local.getPendingNotes()['ex-1'], 'Banco furo 4');

      // Reconnect and fetch -> flushes pending note before overwriting cache.
      offline = false;
      final fetched = await repo.getExercises();
      expect(remote.updatedNotes['ex-1'], 'Banco furo 4');
      expect(local.getPendingNotes(), isEmpty);
      expect(
        fetched.fold((l) => l.first.personalNotes, (_) => null),
        'Banco furo 4',
      );
    });
  });

  group('Platform services & providers', () {
    test('RestTimerAlertService handles MissingPluginException safely', () async {
      const channel = MethodChannel('com.personalfitnessos.liftr/rest_timer_alert');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) => throw MissingPluginException());
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );

      const service = RestTimerAlertService();
      expect(await service.getNativeTimerState(), isNull);
      await service.scheduleCompletionAlert(
        delay: const Duration(seconds: 60),
        exerciseName: 'Supino',
      );
      await service.cancelCompletionAlert();
    });

    test('RecapExportService sanitizeSlug & pruneDirectory work cleanly', () async {
      expect(
        RecapExportService.sanitizeSlug('annual/2026 .. slide 1!'),
        'annual_2026_slide_1_',
      );
      final dir = await Directory.systemTemp.createTemp('liftr_prune_test_');
      addTearDown(() async {
        if (dir.existsSync()) await dir.delete(recursive: true);
      });
      for (var i = 0; i < 6; i++) {
        final f = File('${dir.path}/file_$i.png');
        await f.writeAsString('x');
        await f.setLastModified(DateTime(2026, 12, 1 + i));
      }
      final removed = await RecapExportService.pruneDirectory(dir, keepLatest: 3);
      expect(removed, 3);
      final remaining = dir.listSync().length;
      expect(remaining, 3);
    });

    test('BodyMeasurementsNotifier handles corrupt item, updateEntry and restoreEntry', () async {
      SharedPreferences.setMockInitialValues({
        'liftr_body_measurements_u1': jsonEncode([
          'invalid',
          {
            'id': 'm1',
            'measured_at': DateTime(2026, 12, 20).toIso8601String(),
            'waist_cm': 82.0,
          },
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final notifier = BodyMeasurementsNotifier(prefs: prefs, userId: 'u1');
      expect(notifier.state.length, 1);

      final original = notifier.state.first;
      await notifier.updateEntry(
        BodyMeasurementEntry(
          id: original.id,
          measuredAt: original.measuredAt,
          waistCm: 81.0,
          notes: 'Em jejum',
        ),
      );
      expect(notifier.state.first.waistCm, 81.0);
      expect(notifier.state.first.notes, 'Em jejum');

      await notifier.deleteEntry(original.id);
      expect(notifier.state, isEmpty);
      await notifier.restoreEntry(original);
      expect(notifier.state.length, 1);
    });
  });

  group('UI polish smoke tests', () {
    testWidgets('LiftrRecapScreen navigates previous year at 320dp @ 2.0x', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      const ex = Exercise(id: 'ex-1', name: 'Supino', primaryMuscleGroup: 'chest');
      final sessions = [
        WorkoutSession(
          id: 's-prev',
          userId: 'u1',
          workoutName: 'Push',
          status: SessionStatus.completed,
          startedAt: DateTime(now.year - 1, 6, 10, 10),
          completedAt: DateTime(now.year - 1, 6, 10, 11),
          exercises: [
            SessionExercise(
              id: 'se-1',
              sessionId: 's-prev',
              exerciseId: 'ex-1',
              exercise: ex,
              sortOrder: 0,
              sets: [
                LoggedSet(
                  id: 'l-1',
                  sessionExerciseId: 'se-1',
                  setNumber: 1,
                  weightKg: 80,
                  repsCompleted: 8,
                  completedAt: DateTime(now.year - 1, 6, 10, 10, 10),
                ),
              ],
            ),
          ],
        ),
        WorkoutSession(
          id: 's-now',
          userId: 'u1',
          workoutName: 'Push',
          status: SessionStatus.completed,
          startedAt: DateTime(now.year, now.month, 2, 10),
          completedAt: DateTime(now.year, now.month, 2, 11),
          exercises: [
            SessionExercise(
              id: 'se-2',
              sessionId: 's-now',
              exerciseId: 'ex-1',
              exercise: ex,
              sortOrder: 0,
              sets: [
                LoggedSet(
                  id: 'l-2',
                  sessionExerciseId: 'se-2',
                  setNumber: 1,
                  weightKg: 85,
                  repsCompleted: 8,
                  completedAt: DateTime(now.year, now.month, 2, 10, 10),
                ),
              ],
            ),
          ],
        ),
      ];

      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            historyListProvider.overrideWith((_) async => sessions),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const MediaQuery(
              data: MediaQueryData(
                size: Size(320, 900),
                textScaler: TextScaler.linear(2.0),
              ),
              child: LiftrRecapScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Período anterior'), findsOneWidget);
      await tester.tap(find.byTooltip('Período anterior'));
      await tester.pumpAndSettle();
      expect(find.text('${now.year - 1}'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SettingsScreen exposes backup v3, restore, diagnostics and cache cleanup', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            unilateralLoadProvider.overrideWith(
              (_) => UnilateralLoadNotifier(prefs: prefs, userId: 'guest')
                ..setPerSide('ex-db', true),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('JSON v3'), findsOneWidget);
      expect(find.text('Restaurar backup'), findsOneWidget);
      expect(find.text('Exportar diagnóstico'), findsOneWidget);
      expect(find.text('Limpar cache temporário'), findsOneWidget);
    });
  });
}
