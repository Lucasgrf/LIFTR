import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/constants/app_config.dart';
import 'package:personal_fitness_os/core/constants/supabase_config.dart';
import 'package:personal_fitness_os/core/errors/diagnostic_log_buffer.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/theme_provider.dart';
import 'package:personal_fitness_os/core/update/app_update_providers.dart';
import 'package:personal_fitness_os/core/update/app_update_service.dart';
import 'package:personal_fitness_os/core/update/app_update_widgets.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_confirm_dialog.dart';
import 'package:personal_fitness_os/core/widgets/liftr_editorial_page_header.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_list_group.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/body/data/repositories/weight_repository_impl.dart';
import 'package:personal_fitness_os/features/body/domain/entities/body_measurement_entry.dart';
import 'package:personal_fitness_os/features/body/domain/entities/weight_entry.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/body_measurements_provider.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/weight_providers.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/providers/exercise_providers.dart';
import 'package:personal_fitness_os/features/history/data/services/recap_export_service.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';
import 'package:personal_fitness_os/features/training/domain/entities/training_plan.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/weekly_comparison/presentation/providers/weekly_comparison_providers.dart';
import 'package:personal_fitness_os/features/workout_session/data/repositories/session_repository_impl.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/unilateral_load_provider.dart';
import 'package:personal_fitness_os/routing/app_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(appUpdateProvider.notifier).loadInstalledVersion());
    });
  }

  String _formatRestDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')} (${seconds}s)';
  }

  String _updateRowValue(AppUpdateState updateState) {
    if (updateState.phase == AppUpdatePhase.checking) {
      return 'Verificando...';
    }
    if (updateState.availableUpdate != null) {
      return 'v${updateState.availableUpdate!.versionName} disponível';
    }
    if (updateState.installedVersion != null) {
      return updateState.installedVersion!.formattedLabel;
    }
    return 'Verificar';
  }

  String _updateRowSubtitle(AppUpdateState updateState) {
    if (updateState.phase == AppUpdatePhase.checking) {
      return 'Verificando atualizações...';
    }
    if (updateState.availableUpdate != null) {
      return 'Nova versão pronta para instalar';
    }
    if (updateState.phase == AppUpdatePhase.upToDate) {
      return 'Você está na versão mais recente';
    }
    return 'Toque para verificar atualizações';
  }

  Future<void> _handleUpdateCheck(
    BuildContext context,
    AppUpdateState current,
  ) async {
    if (current.phase == AppUpdatePhase.downloading ||
        current.phase == AppUpdatePhase.verifying ||
        current.phase == AppUpdatePhase.permissionRequired ||
        current.phase == AppUpdatePhase.installing) {
      await showAppUpdateSheet(context);
      return;
    }

    final result = await ref.read(appUpdateProvider.notifier).checkManually();
    if (!context.mounted) return;

    switch (result.status) {
      case AppUpdateCheckStatus.available:
        await showAppUpdateSheet(context);
        break;
      case AppUpdateCheckStatus.upToDate:
        context.showSnackBar('Você já está na versão mais recente.');
        break;
      case AppUpdateCheckStatus.unsupported:
        context.showSnackBar(
          'Atualizações in-app disponíveis apenas no Android.',
        );
        break;
      case AppUpdateCheckStatus.failed:
        context.showSnackBar(
          result.errorMessage ?? 'Não foi possível verificar atualizações.',
          isError: true,
        );
        break;
    }
  }

  Future<void> _triggerManualSync(BuildContext context) async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    try {
      var anySynced = false;
      try {
        final sessionRepo = ref.read(sessionRepositoryProvider);
        if (sessionRepo is SessionRepositoryImpl) {
          if (await sessionRepo.syncPendingOperations()) {
            anySynced = true;
          }
        }
      } catch (_) {}
      try {
        final weightRepo = ref.read(weightRepositoryProvider);
        if (weightRepo is WeightRepositoryImpl) {
          if (await weightRepo.syncPendingOperations()) {
            anySynced = true;
            ref.invalidate(weightHistoryProvider);
            ref.invalidate(weightStatsProvider);
          }
        }
      } catch (_) {}

      final remaining = ref.read(pendingSyncCountProvider);
      if (context.mounted) {
        final ok = anySynced || remaining == 0;
        context.showSnackBar(
          ok
              ? 'Sincronização concluída!'
              : 'Não foi possível sincronizar agora.',
          isError: !ok,
        );
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final settings = ref.watch(userSettingsProvider);
    final themeMode = ref.watch(themeModeProvider);
    final offlineSimulationEnabled = ref.watch(
      offlineSimulationEnabledProvider,
    );
    final simulatedOffline =
        offlineSimulationEnabled && ref.watch(simulatedOfflineProvider);
    final isOfflineState = ref.watch(isOfflineModeProvider);
    final pendingCount = ref.watch(pendingSyncCountProvider);
    final updateState = ref.watch(appUpdateProvider);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            ResponsiveContainer(
              heightFactor: 1,
              child: LiftrEditorialPageHeader(
                title: 'Configurações',
                onBack: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/');
                  }
                },
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 12, bottom: 36),
                children: [
                  ResponsiveContainer(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LiftrListGroup(
                          header: 'Treino e equipamentos',
                          children: [
                            LiftrListRow(
                              label: 'Descanso padrão',
                              value: _formatRestDuration(
                                settings.defaultRestSeconds,
                              ),
                              onTap: () => _showRestDurationPicker(
                                context,
                                ref,
                                settings.defaultRestSeconds,
                              ),
                            ),
                            LiftrListRow(
                              label: 'Barra',
                              value:
                                  '+${settings.barbellIncrementKg.toStringAsFixed(1).replaceAll('.', ',')} kg',
                              onTap: () => _showIncrementPicker(
                                context,
                                title: 'Incremento — Barra',
                                current: settings.barbellIncrementKg,
                                onSelect: (v) => ref
                                    .read(userSettingsProvider.notifier)
                                    .setEquipmentIncrement(barbell: v),
                              ),
                            ),
                            LiftrListRow(
                              label: 'Halter',
                              value:
                                  '+${settings.dumbbellIncrementKg.toStringAsFixed(1).replaceAll('.', ',')} kg',
                              onTap: () => _showIncrementPicker(
                                context,
                                title: 'Incremento — Halter',
                                current: settings.dumbbellIncrementKg,
                                onSelect: (v) => ref
                                    .read(userSettingsProvider.notifier)
                                    .setEquipmentIncrement(dumbbell: v),
                              ),
                            ),
                            LiftrListRow(
                              label: 'Máquina / Polia',
                              value:
                                  '+${settings.machineIncrementKg.toStringAsFixed(1).replaceAll('.', ',')} kg',
                              onTap: () => _showIncrementPicker(
                                context,
                                title: 'Incremento — Máquina / Polia',
                                current: settings.machineIncrementKg,
                                onSelect: (v) => ref
                                    .read(userSettingsProvider.notifier)
                                    .setEquipmentIncrement(machine: v),
                              ),
                            ),
                            LiftrListRow.toggle(
                              label: 'Manter tela acesa no treino',
                              subtitle: 'Evita bloqueio durante a sessão',
                              value: settings.keepScreenAwake,
                              onChanged: (val) => ref
                                  .read(userSettingsProvider.notifier)
                                  .setKeepScreenAwake(val),
                            ),
                            LiftrListRow.toggle(
                              label: 'Som no fim do descanso',
                              value: settings.restTimerSoundEnabled,
                              onChanged: (val) => ref
                                  .read(userSettingsProvider.notifier)
                                  .setRestTimerSoundEnabled(val),
                            ),
                            LiftrListRow.toggle(
                              label: 'Vibração no fim do descanso',
                              value: settings.restTimerVibrationEnabled,
                              onChanged: (val) => ref
                                  .read(userSettingsProvider.notifier)
                                  .setRestTimerVibrationEnabled(val),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),

                        LiftrListGroup(
                          header: 'Aparência',
                          children: [
                            LiftrListRow(
                              label: 'Tema',
                              value: _themeLabel(themeMode),
                              onTap: () =>
                                  _showThemePicker(context, ref, themeMode),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),

                        LiftrListGroup(
                          header: 'Sincronização offline e dados',
                          children: [
                            if (offlineSimulationEnabled)
                              LiftrListRow.toggle(
                                label: 'Simular modo offline',
                                value: simulatedOffline,
                                onChanged: (val) =>
                                    ref
                                            .read(
                                              simulatedOfflineProvider.notifier,
                                            )
                                            .state =
                                        val,
                              ),
                            LiftrListRow(
                              label: 'Status local',
                              value: _isSyncing
                                  ? 'Sincronizando...'
                                  : isOfflineState
                                  ? (pendingCount > 0
                                        ? 'Offline · $pendingCount ${pendingCount == 1 ? 'pendência' : 'pendências'}'
                                        : 'Offline · Salvo localmente')
                                  : (pendingCount > 0
                                        ? 'Online · $pendingCount para sincronizar'
                                        : 'Online · Tudo sincronizado'),
                              valueColor: colors.textSecondary,
                              showChevron:
                                  !_isSyncing &&
                                  !isOfflineState &&
                                  pendingCount > 0,
                              onTap:
                                  (!_isSyncing &&
                                      !isOfflineState &&
                                      pendingCount > 0)
                                  ? () => _triggerManualSync(context)
                                  : null,
                            ),
                            LiftrListRow(
                              label: 'Exportar meus dados',
                              value: 'JSON v3',
                              onTap: () => _showExportModal(context, settings),
                            ),
                            LiftrListRow(
                              label: 'Restaurar backup',
                              value: 'Colar JSON',
                              onTap: () => _showRestoreModal(context),
                            ),
                            LiftrListRow(
                              label: 'Exportar diagnóstico',
                              value: '${DiagnosticLogBuffer.instance.length} eventos',
                              onTap: () => _exportDiagnostics(context, updateState),
                            ),
                            LiftrListRow(
                              label: 'Limpar cache temporário',
                              value: 'Recaps e exports',
                              onTap: () => _clearTempCache(context),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),

                        LiftrListGroup(
                          header: 'Conta',
                          children: [
                            LiftrListRow(
                              label: 'Meu Perfil',
                              value: 'Foto, dados e objetivo',
                              onTap: () => context.push('/profile'),
                            ),
                            if (Theme.of(context).platform !=
                                TargetPlatform.iOS)
                              LiftrListRow(
                                label: 'Atualizações do app',
                                value: _updateRowValue(updateState),
                                subtitle: _updateRowSubtitle(updateState),
                                valueColor: updateState.availableUpdate != null
                                    ? colors.textPrimary
                                    : null,
                                onTap: () =>
                                    _handleUpdateCheck(context, updateState),
                              ),
                            LiftrListRow(
                              label: 'Sair da conta',
                              labelColor: colors.danger,
                              value: '',
                              showChevron: false,
                              onTap: () => _confirmLogout(context, ref),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'liftr · Seus treinos ficam salvos offline no celular.',
                          style: context.textTheme.bodySmall?.copyWith(
                            color: colors.textTertiary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _themeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.dark:
        return 'Noite';
      case ThemeMode.light:
        return 'Claro';
      case ThemeMode.system:
        return 'Sistema';
    }
  }

  void _showRestDurationPicker(
    BuildContext context,
    WidgetRef ref,
    int currentSeconds,
  ) {
    const options = [60, 90, 120, 150, 180, 240];
    showLiftrSheet<void>(
      context: context,
      title: 'Descanso padrão entre séries',
      builder: (ctx) {
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: options.map((val) {
            final selected = currentSeconds == val;
            return _PickerPill(
              label: _formatRestDuration(val),
              selected: selected,
              onTap: () {
                ref
                    .read(userSettingsProvider.notifier)
                    .setDefaultRestSeconds(val);
                Navigator.pop(ctx);
              },
            );
          }).toList(),
        );
      },
    );
  }

  void _showIncrementPicker(
    BuildContext context, {
    required String title,
    required double current,
    required ValueChanged<double> onSelect,
  }) {
    const options = [0.5, 1.0, 1.25, 2.0, 2.5, 5.0];
    showLiftrSheet<void>(
      context: context,
      title: title,
      builder: (ctx) {
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: options.map((val) {
            final selected = (current - val).abs() < 0.01;
            return _PickerPill(
              label:
                  '+${val.toStringAsFixed(val % 1 == 0 ? 1 : 2).replaceAll('.', ',')} kg',
              selected: selected,
              onTap: () {
                onSelect(val);
                Navigator.pop(ctx);
              },
            );
          }).toList(),
        );
      },
    );
  }

  void _showThemePicker(
    BuildContext context,
    WidgetRef ref,
    ThemeMode currentMode,
  ) {
    showLiftrSheet<void>(
      context: context,
      title: 'Aparência do app',
      builder: (ctx) {
        final colors = ctx.appColors;
        return LiftrListGroup(
          children: [
            for (final mode in [
              ThemeMode.light,
              ThemeMode.dark,
              ThemeMode.system,
            ])
              Semantics(
                selected: currentMode == mode,
                button: true,
                child: LiftrListRow(
                  label: _themeLabel(mode),
                  showChevron: false,
                  trailing: currentMode == mode
                      ? LiftrIcon(LiftrIconName.check, color: colors.primary)
                      : null,
                  onTap: () {
                    ref.read(themeModeProvider.notifier).setThemeMode(mode);
                    Navigator.pop(ctx);
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Future<
      ({
        String json,
        int plansCount,
        int sessionsCount,
        int weightsCount,
        int measurementsCount,
        List<String> warnings,
      })> _buildFullExportBackup(UserSettingsState settings) async {
    final warnings = <String>[];
    final plans = <TrainingPlan>[];
    try {
      final loaded = ref.read(trainingPlansStateProvider).asData?.value;
      if (loaded != null && loaded.isNotEmpty) {
        plans.addAll(loaded);
      } else {
        final localPlans =
            ref.read(trainingLocalDataSourceProvider)?.getAllPlans();
        if (localPlans != null) {
          plans.addAll(localPlans.map((m) => m.toDomain()));
        }
      }
    } catch (e, stack) {
      appErrorLogger(e, stackTrace: stack, context: 'ExportBackup.plans');
      warnings.add('programas de treino');
    }

    final sessionsById = <String, WorkoutSession>{};
    if (SupabaseConfig.isConfigured) {
      try {
        final historyRepo = ref.read(historyRepositoryProvider);
        final res = await historyRepo.getCompletedSessions(limit: 500);
        res.fold((list) {
          for (final s in list) {
            sessionsById[s.id] = s;
          }
        }, (failure) {
          appErrorLogger(failure, context: 'ExportBackup.remoteSessions');
          warnings.add('histórico remoto de treinos');
        });
      } catch (e, stack) {
        appErrorLogger(
          e,
          stackTrace: stack,
          context: 'ExportBackup.remoteSessions',
        );
        warnings.add('histórico remoto de treinos');
      }
    }
    try {
      final cachedSessions =
          ref.read(sessionLocalDataSourceProvider)?.getAllCachedSessions() ??
              const [];
      for (final m in cachedSessions) {
        sessionsById.putIfAbsent(m.id, m.toDomain);
      }
    } catch (e, stack) {
      appErrorLogger(
        e,
        stackTrace: stack,
        context: 'ExportBackup.localSessions',
      );
      warnings.add('cache local de treinos');
    }
    final sessions = sessionsById.values.toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    final weightsById = <String, WeightEntry>{};
    if (SupabaseConfig.isConfigured) {
      try {
        final weightRepo = ref.read(weightRepositoryProvider);
        final res = await weightRepo.getWeightHistory(limit: 1000);
        res.fold((list) {
          for (final w in list) {
            weightsById[w.id] = w;
          }
        }, (failure) {
          appErrorLogger(failure, context: 'ExportBackup.remoteWeights');
          warnings.add('histórico remoto de peso');
        });
      } catch (e, stack) {
        appErrorLogger(
          e,
          stackTrace: stack,
          context: 'ExportBackup.remoteWeights',
        );
        warnings.add('histórico remoto de peso');
      }
    }
    try {
      final cachedWeights =
          ref.read(weightLocalDataSourceProvider)?.getAllEntries() ?? const [];
      for (final m in cachedWeights) {
        weightsById.putIfAbsent(m.id, m.toDomain);
      }
    } catch (e, stack) {
      appErrorLogger(
        e,
        stackTrace: stack,
        context: 'ExportBackup.localWeights',
      );
      warnings.add('cache local de peso');
    }
    final weights = weightsById.values.toList()
      ..sort((a, b) => b.measuredAt.compareTo(a.measuredAt));

    final measurements = ref.read(bodyMeasurementsProvider);
    final unilateralIds = ref.read(unilateralLoadProvider).toList()..sort();

    final personalNotes = <String, String>{};
    try {
      final exLocal = ref.read(exerciseLocalDataSourceProvider);
      if (exLocal != null) {
        for (final ex in exLocal.getExercises()) {
          final note = ex.personalNotes?.trim() ?? '';
          if (note.isNotEmpty) personalNotes[ex.id] = note;
        }
        personalNotes.addAll(exLocal.getPendingNotes());
      }
    } catch (e, stack) {
      appErrorLogger(e, stackTrace: stack, context: 'ExportBackup.notes');
      warnings.add('notas de exercícios');
    }

    var cardioLogsJson = <Map<String, dynamic>>[];
    var weeklySnapshotsJson = <Map<String, dynamic>>[];
    try {
      final wcLocal = ref.read(weeklyComparisonLocalDataSourceProvider);
      if (wcLocal != null) {
        cardioLogsJson =
            wcLocal.getAllCardioLogs().map((c) => c.toJson()).toList();
        weeklySnapshotsJson = wcLocal
            .getRecentWeeklySnapshots()
            .map((s) => s.toJson())
            .toList();
      }
    } catch (e, stack) {
      appErrorLogger(e, stackTrace: stack, context: 'ExportBackup.weekly');
      warnings.add('cardio e snapshots semanais');
    }

    final payload = const JsonEncoder.withIndent('  ').convert({
      'app': 'liftr',
      'schema_version': 3,
      'exported_at': DateTime.now().toIso8601String(),
      if (warnings.isNotEmpty) 'export_warnings': warnings,
      'profile': {
        'name': settings.displayName,
        'biological_sex': settings.biologicalSex,
        'weight_kg': settings.weightKg,
        'height_cm': settings.heightCm,
        'age': settings.age,
        if (settings.bodyFatPercent != null)
          'body_fat_percent': settings.bodyFatPercent,
        'goal': settings.goal.name,
        'experience': settings.experience.name,
        'activity_level': settings.activityLevel.name,
        'training_days_per_week': settings.trainingDaysPerWeek,
      },
      'training': {
        'default_rest_seconds': settings.defaultRestSeconds,
        'increments': {
          'barbell_kg': settings.barbellIncrementKg,
          'dumbbell_kg': settings.dumbbellIncrementKg,
          'machine_kg': settings.machineIncrementKg,
        },
      },
      'unilateral_exercise_ids': unilateralIds,
      'exercise_personal_notes': personalNotes,
      'body_measurements': [for (final m in measurements) m.toJson()],
      'cardio_logs': cardioLogsJson,
      'weekly_snapshots': weeklySnapshotsJson,
      'training_plans': [
        for (final plan in plans)
          {
            'id': plan.id,
            'name': plan.name,
            if (plan.description != null) 'description': plan.description,
            'is_active': plan.isActive,
            'workouts': [
              for (final w in plan.workouts)
                {
                  'id': w.id,
                  'name': w.name,
                  'sort_order': w.sortOrder,
                  'exercises': [
                    for (final we in w.exercises)
                      {
                        'exercise_id': we.exerciseId,
                        'name': we.exercise?.name,
                        'sort_order': we.sortOrder,
                        'sets_count': we.totalSetsCount,
                        if (we.notes != null) 'notes': we.notes,
                        if (we.setTemplates.isNotEmpty)
                          'set_templates': [
                            for (final st in we.setTemplates)
                              {
                                'set_number': st.setNumber,
                                'set_type': st.setType.name,
                                'target_reps_min': st.targetRepsMin,
                                'target_reps_max': st.targetRepsMax,
                                'rest_seconds': st.restSeconds,
                                if (st.targetRirMin != null)
                                  'target_rir_min': st.targetRirMin,
                                if (st.targetRirMax != null)
                                  'target_rir_max': st.targetRirMax,
                              },
                          ],
                      },
                  ],
                },
            ],
          },
      ],
      'workout_sessions': [
        for (final s in sessions)
          {
            'id': s.id,
            'workout_name': s.workoutName,
            'status': s.status.name,
            'started_at': s.startedAt.toIso8601String(),
            if (s.completedAt != null)
              'completed_at': s.completedAt!.toIso8601String(),
            'duration_seconds': s.durationSeconds,
            'total_volume_kg': s.totalVolumeKg,
            if (s.notes != null) 'notes': s.notes,
            'exercises': [
              for (final se in s.exercises)
                {
                  'exercise_id': se.exerciseId,
                  'name': se.exercise?.name,
                  'sets': [
                    for (final st in se.sets)
                      {
                        'set_number': st.setNumber,
                        'set_type': st.setType.name,
                        'weight_kg': st.weightKg,
                        'reps_completed': st.repsCompleted,
                        if (st.durationSeconds != null)
                          'duration_seconds': st.durationSeconds,
                        if (st.rirActual != null) 'rir_actual': st.rirActual,
                        if (st.dropSets.isNotEmpty)
                          'drop_sets': [
                            for (final d in st.dropSets) d.toJson(),
                          ],
                      },
                  ],
                },
            ],
          },
      ],
      'weight_history': [
        for (final w in weights)
          {
            'id': w.id,
            'weight_kg': w.weightKg,
            'measured_at': w.measuredAt.toIso8601String(),
            if (w.notes != null) 'notes': w.notes,
          },
      ],
    });

    return (
      json: payload,
      plansCount: plans.length,
      sessionsCount: sessions.length,
      weightsCount: weights.length,
      measurementsCount: measurements.length,
      warnings: warnings,
    );
  }

  Future<void> _showExportModal(
    BuildContext context,
    UserSettingsState settings,
  ) async {
    final backup = await _buildFullExportBackup(settings);
    if (!context.mounted) return;
    final summary =
        '${pluralize(backup.plansCount, 'programa', 'programas')} · '
        '${pluralize(backup.sessionsCount, 'treino', 'treinos')} · '
        '${pluralize(backup.weightsCount, 'peso', 'pesos')} · '
        '${pluralize(backup.measurementsCount, 'medida', 'medidas')}';

    showLiftrSheet<void>(
      context: context,
      title: 'Exportar dados',
      isScrollable: true,
      builder: (ctx) {
        final colors = ctx.appColors;
        final radius = ctx.appRadius;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              backup.warnings.isEmpty
                  ? 'Backup completo v3 ($summary)'
                  : 'Backup parcial v3 ($summary)',
              style: ctx.textTheme.labelMedium?.copyWith(
                color: colors.textSecondary,
                fontFeatures: AppTypography.tabularFeatures,
              ),
            ),
            if (backup.warnings.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(radius.small),
                  border: Border.all(
                    color: colors.danger.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  'Aviso: falha ao carregar ${backup.warnings.join(', ')}. O arquivo pode estar incompleto.',
                  style: ctx.textTheme.labelSmall?.copyWith(
                    color: colors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(radius.xl),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    backup.json,
                    style: ctx.textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            AppButton.primary(
              label: 'Compartilhar arquivo .json',
              liftrIcon: LiftrIconName.share,
              onPressed: () async {
                final dateSlug = DateTime.now().toIso8601String().split('T').first;
                final shared = await ref
                    .read(recapExportServiceProvider)
                    .shareTextFile(
                      fileName: 'liftr_backup_$dateSlug.json',
                      content: backup.json,
                      title: 'Salvar backup LIFTR',
                    );
                if (!shared) {
                  await Clipboard.setData(ClipboardData(text: backup.json));
                }
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) {
                  context.showSnackBar(
                    shared
                        ? 'Backup .json pronto para salvar ou enviar.'
                        : 'Backup copiado para a área de transferência.',
                  );
                }
              },
            ),
            const SizedBox(height: 8),
            AppButton.secondary(
              label: 'Copiar JSON',
              liftrIcon: LiftrIconName.copy,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: backup.json));
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) {
                  context.showSnackBar(
                    'Backup copiado para a área de transferência.',
                  );
                }
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _showRestoreModal(BuildContext context) async {
    await showLiftrSheet<void>(
      context: context,
      title: 'Restaurar backup',
      subtitle: 'Cole um JSON exportado pelo LIFTR (v2 ou v3)',
      isScrollable: true,
      builder: (_) => _RestoreBackupSheetBody(
        onRestore: (parsed) async {
          var restoredItems = 0;
          final rawMeasurements = parsed['body_measurements'];
          if (rawMeasurements is List) {
            final entries = <BodyMeasurementEntry>[];
            for (final item in rawMeasurements) {
              if (item is Map) {
                try {
                  final entry = BodyMeasurementEntry.fromJson(
                    Map<String, dynamic>.from(item),
                  );
                  if (entry.id.isNotEmpty && entry.hasAnyValue) {
                    entries.add(entry);
                  }
                } catch (_) {}
              }
            }
            if (entries.isNotEmpty) {
              await ref
                  .read(bodyMeasurementsProvider.notifier)
                  .replaceAll(entries);
              restoredItems += entries.length;
            }
          }

          final rawUnilateral = parsed['unilateral_exercise_ids'];
          if (rawUnilateral is List) {
            final ids = rawUnilateral.whereType<String>().toList();
            await ref.read(unilateralLoadProvider.notifier).replaceAll(ids);
            restoredItems += ids.length;
          }

          final rawNotes = parsed['exercise_personal_notes'];
          final exLocal = ref.read(exerciseLocalDataSourceProvider);
          if (rawNotes is Map && exLocal != null) {
            for (final entry in rawNotes.entries) {
              if (entry.key is String && entry.value is String) {
                await exLocal.setPendingNote(
                  entry.key as String,
                  entry.value as String,
                );
                restoredItems++;
              }
            }
          }

          final rawTraining = parsed['training'];
          if (rawTraining is Map) {
            final settingsNotifier = ref.read(userSettingsProvider.notifier);
            final rest = rawTraining['default_rest_seconds'];
            if (rest is int && rest >= 30 && rest <= 600) {
              settingsNotifier.setDefaultRestSeconds(rest);
            }
          }

          if (context.mounted) {
            context.showSnackBar(
              'Backup restaurado ($restoredItems itens locais aplicados).',
            );
          }
        },
      ),
    );
  }

  Future<void> _exportDiagnostics(
    BuildContext context,
    AppUpdateState updateState,
  ) async {
    final versionLabel =
        updateState.installedVersion?.formattedLabel ?? 'v1.8.0';
    final pendingSessions =
        ref.read(sessionLocalDataSourceProvider)?.pendingCount ?? 0;
    final pendingWeights =
        ref.read(weightLocalDataSourceProvider)?.pendingCount ?? 0;
    final report = DiagnosticLogBuffer.instance.buildDiagnosticsReport(
      appVersion: versionLabel,
      pendingSessionOps: pendingSessions,
      pendingWeightOps: pendingWeights,
      isDemoMode: AppConfig.isDemoMode,
    );
    final shared = await ref.read(recapExportServiceProvider).shareTextFile(
          fileName: 'liftr_diagnostics.json',
          content: report,
          title: 'Compartilhar diagnóstico LIFTR',
        );
    if (!shared) {
      await Clipboard.setData(ClipboardData(text: report));
    }
    if (context.mounted) {
      context.showSnackBar(
        shared
            ? 'Diagnóstico pronto para compartilhar (sem dados pessoais).'
            : 'Diagnóstico copiado (sem dados pessoais).',
      );
    }
  }

  Future<void> _clearTempCache(BuildContext context) async {
    try {
      final removed =
          await ref.read(recapExportServiceProvider).clearTemporaryExports();
      if (context.mounted) {
        context.showSnackBar(
          removed == 0
              ? 'Cache temporário já está limpo.'
              : '$removed ${removed == 1 ? 'arquivo removido' : 'arquivos removidos'} do cache.',
        );
      }
    } catch (e, stack) {
      appErrorLogger(e, stackTrace: stack, context: 'Settings.clearTempCache');
      if (context.mounted) {
        context.showSnackBar(
          'Não foi possível limpar o cache agora.',
          isError: true,
        );
      }
    }
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showLiftrConfirmDialog(
      context,
      title: 'Sair da conta?',
      message: 'Seus treinos locais continuam salvos no aparelho.',
      confirmLabel: 'Sair',
      liftrIcon: LiftrIconName.logout,
    );

    if (confirmed) {
      ref.read(restTimerNotifierProvider.notifier).stop();
      if (SupabaseConfig.isConfigured) {
        try {
          await Supabase.instance.client.auth.signOut();
        } catch (_) {}
      }
      syncActiveAuthSession(ref, isLoggedIn: false);
      if (context.mounted) {
        context.go('/login');
      }
    }
  }
}

class _RestoreBackupSheetBody extends StatefulWidget {
  const _RestoreBackupSheetBody({required this.onRestore});

  final Future<void> Function(Map<String, dynamic> parsed) onRestore;

  @override
  State<_RestoreBackupSheetBody> createState() =>
      _RestoreBackupSheetBodyState();
}

class _RestoreBackupSheetBodyState extends State<_RestoreBackupSheetBody> {
  final _ctrl = TextEditingController();
  Map<String, dynamic>? _parsed;
  String? _error;
  bool _restoring = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _validate() {
    final raw = _ctrl.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _parsed = null;
        _error = 'Cole o conteúdo JSON do backup.';
      });
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        setState(() {
          _parsed = null;
          _error = 'O JSON precisa ser um objeto válido.';
        });
        return;
      }
      final map = Map<String, dynamic>.from(decoded);
      final version = map['schema_version'];
      if (map['app'] != 'liftr' || (version != 2 && version != 3)) {
        setState(() {
          _parsed = null;
          _error = 'Arquivo incompatível (esperado backup LIFTR v2 ou v3).';
        });
        return;
      }
      setState(() {
        _parsed = map;
        _error = null;
      });
    } catch (_) {
      setState(() {
        _parsed = null;
        _error = 'JSON inválido. Verifique se o texto foi copiado por completo.';
      });
    }
  }

  Future<void> _confirmRestore() async {
    final data = _parsed;
    if (data == null || _restoring) return;
    setState(() => _restoring = true);
    try {
      await widget.onRestore(data);
      if (mounted) Navigator.pop(context);
    } catch (e, stack) {
      appErrorLogger(e, stackTrace: stack, context: 'Settings.restoreBackup');
      if (mounted) {
        setState(() {
          _restoring = false;
          _error = 'Falha ao restaurar dados locais.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final parsed = _parsed;
    final measurementsCount =
        parsed?['body_measurements'] is List
            ? (parsed!['body_measurements'] as List).length
            : 0;
    final unilateralCount =
        parsed?['unilateral_exercise_ids'] is List
            ? (parsed!['unilateral_exercise_ids'] as List).length
            : 0;
    final notesCount =
        parsed?['exercise_personal_notes'] is Map
            ? (parsed!['exercise_personal_notes'] as Map).length
            : 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppInput(
          label: 'JSON do backup',
          hint: '{ "app": "liftr", "schema_version": 3, ... }',
          controller: _ctrl,
          maxLines: 5,
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.danger,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        if (parsed != null) ...[
          const SizedBox(height: 10),
          Text(
            'Validado (v${parsed['schema_version']}): '
            '$measurementsCount medidas · $unilateralCount unilaterais · $notesCount notas.',
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w600,
              fontFeatures: AppTypography.tabularFeatures,
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (parsed == null)
          AppButton.primary(label: 'Validar JSON', onPressed: _validate)
        else
          AppButton.primary(
            label: _restoring ? 'Restaurando...' : 'Aplicar backup local',
            isLoading: _restoring,
            onPressed: _confirmRestore,
          ),
      ],
    );
  }
}

class _PickerPill extends StatelessWidget {
  const _PickerPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      label: label,
      selected: selected,
      button: true,
      child: Material(
        color: selected ? colors.textPrimary : colors.surfaceSubtle,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 72),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Text(
              label,
              style: context.textTheme.labelMedium?.copyWith(
                color: selected ? colors.background : colors.textPrimary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                fontFeatures: AppTypography.tabularFeatures,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
