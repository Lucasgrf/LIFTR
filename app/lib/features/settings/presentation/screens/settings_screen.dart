import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/constants/supabase_config.dart';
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
import 'package:personal_fitness_os/core/widgets/liftr_confirm_dialog.dart';
import 'package:personal_fitness_os/core/widgets/liftr_editorial_page_header.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_list_group.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/body/data/repositories/weight_repository_impl.dart';
import 'package:personal_fitness_os/features/body/domain/entities/weight_entry.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/weight_providers.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';
import 'package:personal_fitness_os/features/training/domain/entities/training_plan.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/workout_session/data/repositories/session_repository_impl.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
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
                              value: 'JSON',
                              onTap: () => _showExportModal(context, settings),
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

  Future<({String json, int plansCount, int sessionsCount, int weightsCount})>
      _buildFullExportBackup(UserSettingsState settings) async {
    final plans = <TrainingPlan>[];
    try {
      final loaded = ref.read(trainingPlansStateProvider).asData?.value;
      if (loaded != null && loaded.isNotEmpty) {
        plans.addAll(loaded);
      } else {
        final localPlans = ref.read(trainingLocalDataSourceProvider)?.getAllPlans();
        if (localPlans != null) {
          plans.addAll(localPlans.map((m) => m.toDomain()));
        }
      }
    } catch (_) {}

    final sessionsById = <String, WorkoutSession>{};
    if (SupabaseConfig.isConfigured) {
      try {
        final historyRepo = ref.read(historyRepositoryProvider);
        final res = await historyRepo.getCompletedSessions(limit: 200);
        res.fold((list) {
          for (final s in list) {
            sessionsById[s.id] = s;
          }
        }, (_) {});
      } catch (_) {}
    }
    try {
      final cachedSessions =
          ref.read(sessionLocalDataSourceProvider)?.getAllCachedSessions() ??
              const [];
      for (final m in cachedSessions) {
        sessionsById.putIfAbsent(m.id, m.toDomain);
      }
    } catch (_) {}
    final sessions = sessionsById.values.toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    final weightsById = <String, WeightEntry>{};
    if (SupabaseConfig.isConfigured) {
      try {
        final weightRepo = ref.read(weightRepositoryProvider);
        final res = await weightRepo.getWeightHistory(limit: 365);
        res.fold((list) {
          for (final w in list) {
            weightsById[w.id] = w;
          }
        }, (_) {});
      } catch (_) {}
    }
    try {
      final cachedWeights =
          ref.read(weightLocalDataSourceProvider)?.getAllEntries() ?? const [];
      for (final m in cachedWeights) {
        weightsById.putIfAbsent(m.id, m.toDomain);
      }
    } catch (_) {}
    final weights = weightsById.values.toList()
      ..sort((a, b) => b.measuredAt.compareTo(a.measuredAt));

    final payload = const JsonEncoder.withIndent('  ').convert({
      'app': 'liftr',
      'schema_version': 2,
      'exported_at': DateTime.now().toIso8601String(),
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
        '${pluralize(backup.weightsCount, 'registro de peso', 'registros de peso')}';

    showLiftrSheet<void>(
      context: context,
      title: 'Exportar dados',
      builder: (ctx) {
        final colors = ctx.appColors;
        final radius = ctx.appRadius;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Backup completo ($summary)',
              style: ctx.textTheme.labelMedium?.copyWith(
                color: colors.textSecondary,
                fontFeatures: AppTypography.tabularFeatures,
              ),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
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
            const SizedBox(height: 16),
            AppButton.primary(
              label: 'Copiar JSON',
              liftrIcon: LiftrIconName.copy,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: backup.json));
                Navigator.pop(ctx);
                context.showSnackBar(
                  'Backup completo copiado para a área de transferência',
                );
              },
            ),
          ],
        );
      },
    );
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
