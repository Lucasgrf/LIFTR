import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/network/connectivity_providers.dart';
import 'package:personal_fitness_os/core/providers/clock_provider.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/core/utils/duration_formatter.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/error_widget.dart';
import 'package:personal_fitness_os/core/widgets/liftr_blank_fiche.dart';
import 'package:personal_fitness_os/core/widgets/liftr_confirm_dialog.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_progress_bar.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/core/widgets/offline_banner_widget.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/providers/exercise_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/exercise_history_modal.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';
import 'package:personal_fitness_os/features/training/domain/entities/training_plan.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/training_providers.dart';
import 'package:personal_fitness_os/features/training/presentation/providers/workout_card_colors_provider.dart';
import 'package:personal_fitness_os/features/workout_session/data/services/keep_awake_service.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/rest_duration_resolver.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/superset_service.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/session_providers.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/finish_workout_modal.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/rest_timer_widget.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/session_elapsed_text.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/session_exercise_card.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/swap_exercise_sheet.dart';

class WorkoutSessionScreen extends ConsumerStatefulWidget {
  const WorkoutSessionScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<WorkoutSessionScreen> createState() =>
      _WorkoutSessionScreenState();
}

class _WorkoutSessionScreenState extends ConsumerState<WorkoutSessionScreen> {
  int _expandedIndex = 0;
  int _collapseManualSignal = 0;
  bool _leavingSession = false;
  bool _isAbandoning = false;
  bool _popHandled = false;
  KeepAwakeService? _keepAwake;
  final Map<String, Exercise> _swappedExercises = {};
  final Map<String, String> _exerciseNotesOverrides = {};
  final Map<String, String?> _supersetOverrides = {};
  List<String>? _orderedExerciseIds;
  final Map<String, SessionExerciseGuard> _exerciseGuards = {};

  @override
  void initState() {
    super.initState();
    _keepAwake = ref.read(keepAwakeServiceProvider);
    final keepAwakeEnabled = ref.read(userSettingsProvider).keepScreenAwake;
    if (keepAwakeEnabled) {
      _keepAwake?.setEnabled(true);
    }
  }

  @override
  void dispose() {
    _keepAwake?.setEnabled(false);
    super.dispose();
  }

  bool get _hasPendingInvalidEdit =>
      _exerciseGuards.values.any((g) => g.hasInvalidUnsavedEdit());

  void _showActiveSessionRemainingSnackBar() {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Treino continua ativo. Você pode retomá-lo em "Hoje".',
          ),
        ),
      );
  }

  Future<bool> _resolveInvalidEditsBeforeLeave(
    List<SessionExercise> exercises,
  ) async {
    if (!_hasPendingInvalidEdit) return true;
    final shouldDiscard = await showLiftrConfirmDialog(
      context,
      title: 'Há uma série com valores inválidos',
      message:
          'Corrija os valores antes de continuar ou descarte as alterações não salvas.',
      confirmLabel: 'Descartar',
      cancelLabel: 'Corrigir',
      liftrIcon: LiftrIconName.info,
    );

    if (!mounted) return false;
    if (shouldDiscard) {
      for (final guard in _exerciseGuards.values) {
        if (guard.hasInvalidUnsavedEdit()) {
          guard.discardInvalidEdits();
        }
      }
      return true;
    }

    for (var i = 0; i < exercises.length; i++) {
      final guard = _exerciseGuards[exercises[i].id];
      if (guard != null && guard.hasInvalidUnsavedEdit()) {
        if (_expandedIndex != i) {
          setState(() => _expandedIndex = i);
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) guard.focusInvalidEdit();
        });
        break;
      }
    }
    return false;
  }

  Future<void> _handlePopWithInvalidEdits(
    List<SessionExercise> exercises,
  ) async {
    final canLeave = await _resolveInvalidEditsBeforeLeave(exercises);
    if (!canLeave || !mounted) return;
    _showActiveSessionRemainingSnackBar();
    _popHandled = true;
    Navigator.of(context).pop();
  }

  bool _isExerciseComplete(SessionExercise se) {
    if (se.isCardio) return se.totalCardioDurationSeconds > 0;
    return se.targetSetsCount > 0 &&
        se.completedWorkingSetsCount >= se.targetSetsCount;
  }

  int? _findNextIncompleteExerciseIndex(
    List<SessionExercise> exercises,
    int currentIndex,
  ) {
    for (var i = currentIndex + 1; i < exercises.length; i++) {
      if (!_isExerciseComplete(exercises[i])) return i;
    }
    for (var i = 0; i < currentIndex; i++) {
      if (!_isExerciseComplete(exercises[i])) return i;
    }
    return null;
  }

  Future<void> _handleLogSet({
    required String sessionExerciseId,
    required int setNumber,
    required SetType setType,
    required double weightKg,
    required int repsCompleted,
    int? durationSeconds,
    int? rirActual,
    int restSeconds = AppConstants.defaultRestSeconds,
    bool isFailure = false,
    List<DropSetEntry> dropSets = const [],
    String? existingSetId,
    String? exerciseName,
    bool isCardio = false,
    WorkoutSession? session,
    SessionExercise? currentExercise,
    int? exerciseIndex,
  }) async {
    final useCase = ref.read(logSetUseCaseProvider);
    final result = await useCase.execute(
      sessionExerciseId: sessionExerciseId,
      setNumber: setNumber,
      setType: setType,
      weightKg: weightKg,
      repsCompleted: repsCompleted,
      durationSeconds: durationSeconds,
      rirActual: rirActual,
      isWarmup: setType == SetType.warmup,
      isFailure: isFailure,
      dropSets: dropSets,
      existingSetId: existingSetId,
    );

    result.fold(
      (_) {
        ref.invalidate(liveSessionDetailProvider(widget.sessionId));
        final effectiveList = session != null
            ? _effectiveExercises(session)
            : const <SessionExercise>[];
        final effectiveIdx = currentExercise != null
            ? effectiveList.indexWhere((e) => e.id == currentExercise.id)
            : (exerciseIndex ?? -1);
        final postSet = (existingSetId == null &&
                session != null &&
                effectiveIdx >= 0)
            ? SupersetService.resolvePostSetAction(
                exercises: effectiveList,
                currentIndex: effectiveIdx,
                loggedSetType: setType,
              )
            : (shouldStartRestTimer: true, nextPartnerIndex: null);

        if (!isCardio && restSeconds > 0 && postSet.shouldStartRestTimer) {
          ref
              .read(restTimerNotifierProvider.notifier)
              .start(
                restSeconds,
                exerciseName: exerciseName,
                setNumber: setNumber,
              );
        }

        if (mounted &&
            existingSetId == null &&
            session != null &&
            currentExercise != null &&
            effectiveList.length > 1) {
          if (postSet.nextPartnerIndex != null) {
            setState(() => _expandedIndex = postSet.nextPartnerIndex!);
          } else {
            final justCompletedExercise = isCardio
                ? currentExercise.totalCardioDurationSeconds <= 0 &&
                    (durationSeconds ?? 0) > 0
                : setType != SetType.warmup &&
                    currentExercise.targetSetsCount > 0 &&
                    currentExercise.completedWorkingSetsCount <
                        currentExercise.targetSetsCount &&
                    (currentExercise.completedWorkingSetsCount + 1) >=
                        currentExercise.targetSetsCount;
            if (justCompletedExercise) {
              final nextIdx = _findNextIncompleteExerciseIndex(
                effectiveList,
                effectiveIdx >= 0 ? effectiveIdx : (exerciseIndex ?? 0),
              );
              if (nextIdx != null) {
                setState(() => _expandedIndex = nextIdx);
              }
            }
          }
        }
      },
      (failure) {
        context.showSnackBar(
          'Erro ao registrar série: ${failure.message}',
          isError: true,
        );
      },
    );
  }

  Future<void> _handleRestoreSet(LoggedSet deletedSet) async {
    final useCase = ref.read(restoreLoggedSetUseCaseProvider);
    final result = await useCase.execute(deletedSet);
    if (!mounted) return;

    result.fold(
      (_) {
        ref.invalidate(liveSessionDetailProvider(widget.sessionId));
      },
      (failure) {
        context.showSnackBar(
          'Erro ao restaurar série: ${failure.message}',
          isError: true,
        );
      },
    );
  }

  Future<void> _handleDeleteSet(
    String setId, {
    String? exerciseName,
    String? sessionExerciseId,
    LoggedSet? deletedSet,
    bool isCardio = false,
  }) async {
    final useCase = ref.read(deleteLoggedSetUseCaseProvider);
    final result = await useCase.execute(setId);
    if (!mounted) return;

    result.fold(
      (_) {
        ref.invalidate(liveSessionDetailProvider(widget.sessionId));
        final timerState = ref.read(restTimerNotifierProvider);
        if (timerState.isVisible &&
            deletedSet != null &&
            timerState.setNumber == deletedSet.setNumber &&
            (exerciseName == null || timerState.exerciseName == exerciseName)) {
          ref.read(restTimerNotifierProvider.notifier).stop();
        }
        if (deletedSet != null) {
          final isWarmup =
              deletedSet.isWarmup || deletedSet.setType == SetType.warmup;
          final label = isWarmup
              ? 'Aquecimento desmarcado'
              : 'Série ${deletedSet.setNumber} desmarcada';
          context.showUndoSnackBar(
            label,
            onUndo: () => _handleRestoreSet(deletedSet),
          );
        } else {
          context.showSnackBar('Série desfeita.');
        }
      },
      (failure) {
        context.showSnackBar(
          'Erro ao desfazer série: ${failure.message}',
          isError: true,
        );
      },
    );
  }

  Future<void> _handleAddExercise(
    WorkoutSession session,
    Exercise chosen,
  ) async {
    final useCase = ref.read(addExerciseToSessionUseCaseProvider);
    final result = await useCase.execute(
      sessionId: session.id,
      exerciseId: chosen.id,
      sortOrder: session.exercises.length,
    );

    if (!mounted) return;
    result.fold(
      (_) {
        setState(() => _expandedIndex = session.exercises.length);
        ref.invalidate(liveSessionDetailProvider(widget.sessionId));
      },
      (failure) {
        context.showSnackBar(
          'Erro ao adicionar exercício: ${failure.message}',
          isError: true,
        );
      },
    );
  }

  Future<void> _handleSwapExercise(
    SessionExercise currentSe,
    Exercise chosen,
  ) async {
    final previous = _swappedExercises[currentSe.id];
    setState(() {
      _swappedExercises[currentSe.id] = chosen;
    });

    final useCase = ref.read(swapSessionExerciseUseCaseProvider);
    final result = await useCase.execute(
      sessionExerciseId: currentSe.id,
      newExerciseId: chosen.id,
      replacedExerciseId: currentSe.replacedExerciseId ?? currentSe.exerciseId,
    );

    if (!mounted) return;
    result.fold(
      (_) {
        ref.invalidate(liveSessionDetailProvider(widget.sessionId));
      },
      (failure) {
        setState(() {
          if (previous != null) {
            _swappedExercises[currentSe.id] = previous;
          } else {
            _swappedExercises.remove(currentSe.id);
          }
        });
        context.showSnackBar(
          'Erro ao trocar exercício: ${failure.message}',
          isError: true,
        );
      },
    );
  }

  List<SessionExercise> _effectiveExercises(WorkoutSession session) {
    final base = session.exercises.map((rawSe) {
      final swapped = _swappedExercises[rawSe.id];
      var resolved = swapped != null
          ? rawSe.copyWith(
              exerciseId: swapped.id,
              exercise: swapped,
              replacedExerciseId: rawSe.replacedExerciseId ?? rawSe.exerciseId,
            )
          : rawSe;
      if (_supersetOverrides.containsKey(rawSe.id)) {
        final nextGroup = _supersetOverrides[rawSe.id];
        resolved = resolved.copyWith(
          supersetGroupId: nextGroup,
          clearSupersetGroup: nextGroup == null || nextGroup.trim().isEmpty,
        );
      }
      return resolved;
    }).toList();

    final order = _orderedExerciseIds;
    if (order == null || order.isEmpty) return base;
    final rankById = <String, int>{
      for (var i = 0; i < order.length; i++) order[i]: i,
    };
    base.sort((a, b) {
      final ra = rankById[a.id] ?? (order.length + a.sortOrder);
      final rb = rankById[b.id] ?? (order.length + b.sortOrder);
      return ra.compareTo(rb);
    });
    return [
      for (var i = 0; i < base.length; i++) base[i].copyWith(sortOrder: i),
    ];
  }

  Future<void> _handleSaveExerciseNote(String exerciseId, String notes) async {
    final previous = _exerciseNotesOverrides[exerciseId];
    setState(() => _exerciseNotesOverrides[exerciseId] = notes);
    final useCase = ref.read(updateExerciseNotesUseCaseProvider);
    final result = await useCase.execute(exerciseId: exerciseId, notes: notes);
    if (!mounted) return;
    result.fold(
      (_) {
        ref.invalidate(exerciseListStateProvider);
        context.showSnackBar(
          notes.isEmpty ? 'Nota removida.' : 'Nota salva no exercício.',
        );
      },
      (failure) {
        setState(() {
          if (previous != null) {
            _exerciseNotesOverrides[exerciseId] = previous;
          } else {
            _exerciseNotesOverrides.remove(exerciseId);
          }
        });
        context.showSnackBar(
          'Erro ao salvar nota: ${failure.message}',
          isError: true,
        );
      },
    );
  }

  Future<void> _openReorderSheet(WorkoutSession session) async {
    final ordered = _effectiveExercises(session);
    if (ordered.length < 2) return;
    final working = List<SessionExercise>.from(ordered);
    final savedOrder = await showLiftrSheet<List<String>>(
      context: context,
      title: 'Reordenar exercícios',
      subtitle: 'Ajuste a ordem para esta sessão',
      isScrollable: false,
      heightFactor: 0.72,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final sheetColors = ctx.appColors;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  itemCount: working.length,
                  onReorderItem: (oldIndex, newIndex) {
                    setSheetState(() {
                      final item = working.removeAt(oldIndex);
                      working.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (itemCtx, idx) {
                    final item = working[idx];
                    return Container(
                      key: ValueKey('reorder_${item.id}'),
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
                      decoration: BoxDecoration(
                        color: sheetColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: sheetColors.borderSubtle),
                      ),
                      child: Row(
                        children: [
                          ReorderableDragStartListener(
                            index: idx,
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: Center(
                                child: LiftrIcon(
                                  LiftrIconName.reorder,
                                  color: sheetColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              item.exercise?.name ?? 'Exercício',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: itemCtx.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip:
                                'Subir ${item.exercise?.name ?? 'exercício'}',
                            onPressed: idx == 0
                                ? null
                                : () => setSheetState(() {
                                    final moved = working.removeAt(idx);
                                    working.insert(idx - 1, moved);
                                  }),
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            icon: LiftrIcon(
                              LiftrIconName.chevronUp,
                              color: idx == 0
                                  ? sheetColors.textTertiary
                                  : sheetColors.textPrimary,
                            ),
                          ),
                          IconButton(
                            tooltip:
                                'Descer ${item.exercise?.name ?? 'exercício'}',
                            onPressed: idx == working.length - 1
                                ? null
                                : () => setSheetState(() {
                                    final moved = working.removeAt(idx);
                                    working.insert(idx + 1, moved);
                                  }),
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            icon: LiftrIcon(
                              LiftrIconName.chevronDown,
                              color: idx == working.length - 1
                                  ? sheetColors.textTertiary
                                  : sheetColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              AppButton.primary(
                label: 'Salvar ordem',
                onPressed: () => Navigator.pop(
                  ctx,
                  working.map((e) => e.id).toList(),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (savedOrder == null || !mounted) return;
    final previousOrder = _orderedExerciseIds;
    final previousExpandedId =
        (_expandedIndex >= 0 && _expandedIndex < ordered.length)
        ? ordered[_expandedIndex].id
        : null;
    setState(() {
      _orderedExerciseIds = savedOrder;
      if (previousExpandedId != null) {
        final nextIdx = savedOrder.indexOf(previousExpandedId);
        if (nextIdx >= 0) _expandedIndex = nextIdx;
      }
    });

    final useCase = ref.read(reorderSessionExercisesUseCaseProvider);
    final result = await useCase.execute(
      sessionId: session.id,
      orderedSessionExerciseIds: savedOrder,
    );
    if (!mounted) return;
    result.fold(
      (_) {
        ref.invalidate(liveSessionDetailProvider(widget.sessionId));
      },
      (failure) {
        setState(() => _orderedExerciseIds = previousOrder);
        context.showSnackBar(
          'Erro ao reordenar exercícios: ${failure.message}',
          isError: true,
        );
      },
    );
  }

  Color _supersetColorFor(BuildContext context, String groupId) {
    final colors = context.appColors;
    const palette = <int>[0xFF1C3FAA, 0xFF9A5B13, 0xFF1B7A58, 0xFF7A2E6F];
    final code = groupId.toUpperCase().codeUnits.firstOrNull ?? 65;
    final idx = (code - 65).abs() % palette.length;
    if (idx == 0) return colors.primary;
    return Color(palette[idx]);
  }

  Future<void> _openSupersetSheet(WorkoutSession session) async {
    final ordered = _effectiveExercises(session);
    if (ordered.length < 2) return;
    final existingGroups = ordered
        .map((e) => e.supersetGroupId)
        .whereType<String>()
        .where((g) => g.trim().isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final selectedIds = <String>{};

    final action = await showLiftrSheet<({String kind, String? groupId, Set<String> ids})>(
      context: context,
      title: 'Bi-sets e superséries',
      subtitle: 'O descanso dispara só ao concluir o bloco',
      isScrollable: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final sheetColors = ctx.appColors;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (existingGroups.isNotEmpty) ...[
                for (final group in existingGroups)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: sheetColors.surfaceSubtle,
                          border: Border(
                            left: BorderSide(
                              color: _supersetColorFor(ctx, group),
                              width: 4,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Bi-set $group (${ordered.where((e) => e.supersetGroupId == group).length} exercícios)',
                                style: ctx.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(
                                ctx,
                                (
                                  kind: 'unlink',
                                  groupId: group,
                                  ids: const <String>{},
                                ),
                              ),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                              ),
                              child: const Text('Desfazer'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Divider(height: 16, color: sheetColors.divider),
              ],
              Text(
                'Selecione 2 ou mais exercícios para agrupar:',
                style: ctx.textTheme.bodySmall?.copyWith(
                  color: sheetColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              for (final se in ordered)
                if (!se.isCardio)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: selectedIds.contains(se.id),
                    title: Text(
                      se.exercise?.name ?? 'Exercício',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: se.supersetGroupId != null
                        ? Text('Atualmente no Bi-set ${se.supersetGroupId}')
                        : null,
                    onChanged: (checked) => setSheetState(() {
                      if (checked == true) {
                        selectedIds.add(se.id);
                      } else {
                        selectedIds.remove(se.id);
                      }
                    }),
                  ),
              const SizedBox(height: 12),
              AppButton.primary(
                label: selectedIds.length >= 2
                    ? 'Agrupar ${selectedIds.length} em bi-set'
                    : 'Selecione pelo menos 2',
                onPressed: selectedIds.length < 2
                    ? null
                    : () => Navigator.pop(
                          ctx,
                          (
                            kind: 'group',
                            groupId: null,
                            ids: Set<String>.from(selectedIds),
                          ),
                        ),
              ),
            ],
          );
        },
      ),
    );

    if (action == null || !mounted) return;
    final supersetUseCase = ref.read(updateSessionSupersetUseCaseProvider);
    final reorderUseCase = ref.read(reorderSessionExercisesUseCaseProvider);

    if (action.kind == 'unlink' && action.groupId != null) {
      final changes = <String, String?>{
        for (final se in ordered)
          if (se.supersetGroupId == action.groupId) se.id: null,
      };
      setState(() => _supersetOverrides.addAll(changes));
      final res = await supersetUseCase.execute(
        sessionId: session.id,
        supersetByExerciseId: changes,
      );
      if (!mounted) return;
      res.fold(
        (_) {
          ref.invalidate(liveSessionDetailProvider(widget.sessionId));
          context.showSnackBar('Bi-set ${action.groupId} desfeito.');
        },
        (f) => context.showSnackBar(
          'Erro ao desfazer bi-set: ${f.message}',
          isError: true,
        ),
      );
      return;
    }

    if (action.kind == 'group' && action.ids.length >= 2) {
      final groupId = SupersetService.nextAvailableGroupId(ordered);
      final changes = <String, String?>{
        for (final id in action.ids) id: groupId,
      };

      // Move grouped exercises adjacent right where the first selected sits.
      final firstSelectedIdx =
          ordered.indexWhere((e) => action.ids.contains(e.id));
      final groupedItems =
          ordered.where((e) => action.ids.contains(e.id)).toList();
      final before = ordered
          .take(firstSelectedIdx)
          .where((e) => !action.ids.contains(e.id))
          .toList();
      final after = ordered
          .skip(firstSelectedIdx)
          .where((e) => !action.ids.contains(e.id))
          .toList();
      final newOrder = [
        ...before,
        ...groupedItems,
        ...after,
      ].map((e) => e.id).toList();

      setState(() {
        _supersetOverrides.addAll(changes);
        _orderedExerciseIds = newOrder;
        _expandedIndex = before.length;
      });

      final ssRes = await supersetUseCase.execute(
        sessionId: session.id,
        supersetByExerciseId: changes,
      );
      await reorderUseCase.execute(
        sessionId: session.id,
        orderedSessionExerciseIds: newOrder,
      );
      if (!mounted) return;
      ssRes.fold(
        (_) {
          ref.invalidate(liveSessionDetailProvider(widget.sessionId));
          context.showSnackBar(
            'Bi-set $groupId criado (${action.ids.length} exercícios).',
          );
        },
        (f) => context.showSnackBar(
          'Erro ao criar bi-set: ${f.message}',
          isError: true,
        ),
      );
    }
  }

  Future<void> _openSessionMenu(WorkoutSession session) async {
    final colors = context.appColors;
    final keepAwakeEnabled = ref.read(userSettingsProvider).keepScreenAwake;
    await showLiftrSheet<void>(
      context: context,
      title: session.workoutName,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (session.exercises.length > 1) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: LiftrIcon(
                LiftrIconName.swap,
                color: colors.textSecondary,
              ),
              title: const Text('Bi-sets / Superséries'),
              subtitle: const Text('Agrupe exercícios com descanso ao final'),
              onTap: () {
                Navigator.pop(ctx);
                _openSupersetSheet(session);
              },
            ),
            Divider(height: 1, color: colors.divider),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: LiftrIcon(
                LiftrIconName.reorder,
                color: colors.textSecondary,
              ),
              title: const Text('Reordenar exercícios'),
              subtitle: const Text('Mude a ordem para esta sessão'),
              onTap: () {
                Navigator.pop(ctx);
                _openReorderSheet(session);
              },
            ),
            Divider(height: 1, color: colors.divider),
          ],
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: LiftrIcon(
              LiftrIconName.settings,
              color: colors.textSecondary,
            ),
            title: const Text('Manter tela acesa'),
            subtitle: Text(
              keepAwakeEnabled ? 'Ativado durante o treino' : 'Desativado',
            ),
            trailing: Switch.adaptive(
              value: keepAwakeEnabled,
              activeTrackColor: colors.textPrimary,
              onChanged: (next) {
                ref
                    .read(userSettingsProvider.notifier)
                    .setKeepScreenAwake(next);
                _keepAwake?.setEnabled(next);
                Navigator.pop(ctx);
              },
            ),
          ),
          Divider(height: 1, color: colors.divider),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: LiftrIcon(LiftrIconName.trash, color: colors.danger),
            title: Text(
              'Descartar treino',
              style: TextStyle(
                color: colors.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: const Text('Remove as séries registradas nesta sessão'),
            onTap: () {
              Navigator.pop(ctx);
              _confirmAbandonSession();
            },
          ),
        ],
      ),
    );
  }

  Future<void> _confirmAbandonSession() async {
    if (_isAbandoning) return;
    final confirmed = await showLiftrConfirmDialog(
      context,
      title: 'Descartar treino?',
      message: 'As séries registradas nesta sessão serão perdidas.',
      confirmLabel: 'Descartar treino',
      cancelLabel: 'Continuar treinando',
      liftrIcon: LiftrIconName.close,
    );

    if (!confirmed || !mounted) return;
    _isAbandoning = true;
    try {
      final useCase = ref.read(abandonWorkoutSessionUseCaseProvider);
      final result = await useCase.execute(widget.sessionId);
      if (!mounted) return;
      result.fold(
        (_) {
          ref.read(restTimerNotifierProvider.notifier).stop();
          ref.invalidate(liveSessionDetailProvider(widget.sessionId));
          ref.invalidate(dashboardDataProvider);
          ref.invalidate(historyListProvider);
          _leavingSession = true;
          context.go('/');
        },
        (failure) {
          context.showSnackBar(
            'Erro ao descartar treino: ${failure.message}',
            isError: true,
          );
        },
      );
    } finally {
      _isAbandoning = false;
    }
  }

  Future<void> _openFinishModal(WorkoutSession session) async {
    final effective = session.copyWith(
      exercises: _effectiveExercises(session),
    );
    final canProceed = await _resolveInvalidEditsBeforeLeave(
      effective.exercises,
    );
    if (!canProceed || !mounted) return;
    final elapsedSeconds = SessionElapsedText.computeElapsedSeconds(
      effective.startedAt,
      now: ref.read(appClockProvider)(),
    );
    showLiftrSheet<void>(
      context: context,
      builder: (ctx) => FinishWorkoutModal(
        session: effective,
        elapsedSeconds: elapsedSeconds,
        embedded: true,
        onFinished: () {
          ref.read(restTimerNotifierProvider.notifier).stop();
          if (mounted) {
            _leavingSession = true;
          }
          context.go('/session/${effective.id}/summary');
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final spacing = context.appSpacing;
    final settings = ref.watch(userSettingsProvider);
    ref.watch(sessionAutoSyncProvider);
    final isOffline = ref.watch(isOfflineModeProvider);
    final pendingSyncCount = ref.watch(pendingSyncCountProvider);
    final sessionAsync = ref.watch(liveSessionDetailProvider(widget.sessionId));
    final colorOverrides = ref.watch(workoutCardColorsProvider);
    final cachedPlans =
        ref.watch(trainingPlansStateProvider).asData?.value ??
        const <TrainingPlan>[];
    final restVisible = ref.watch(
      restTimerNotifierProvider.select((s) => s.isVisible),
    );
    final restMinimized = ref.watch(
      restTimerNotifierProvider.select((s) => s.isMinimized),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          if (_popHandled) {
            _popHandled = false;
            return;
          }
          if (!_leavingSession) {
            _showActiveSessionRemainingSnackBar();
          }
          return;
        }
        if (!_hasPendingInvalidEdit) {
          if (!_leavingSession) {
            _showActiveSessionRemainingSnackBar();
          }
          _popHandled = true;
          Navigator.of(context).pop();
          return;
        }
        final exercises =
            sessionAsync.asData?.value.exercises ?? const <SessionExercise>[];
        _handlePopWithInvalidEdits(exercises);
      },
      child: Scaffold(
        backgroundColor: colors.background,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              if (isOffline)
                OfflineBannerWidget(pendingChangesCount: pendingSyncCount),
              Expanded(
                child: sessionAsync.when(
                  loading: () => const LiftrScreenSkeleton(showHero: false),
                  error: (err, st) => ErrorStateWidget(
                    message: userFacingMessage(
                      err,
                      stackTrace: st,
                      context: 'WorkoutSessionScreen.build',
                    ),
                    safetyNote: offlineSafetyNoteFor(err),
                    onRetry: () => ref.invalidate(
                      liveSessionDetailProvider(widget.sessionId),
                    ),
                  ),
                  data: (session) {
                    final totalTargetSets = session.exercises
                        .where((e) => !e.isCardio)
                        .fold<int>(0, (sum, e) => sum + e.targetSetsCount);
                    final completedSets = session.totalWorkingSetsCount;
                    final cardioExercises = session.exercises
                        .where((e) => e.isCardio)
                        .toList();
                    final cardioCompleted = cardioExercises
                        .where((e) => e.totalCardioDurationSeconds > 0)
                        .length;
                    final totalProgressUnits =
                        totalTargetSets + cardioExercises.length;
                    final completedProgressUnits =
                        completedSets + cardioCompleted;
                    final sessionProgress = totalProgressUnits > 0
                        ? (completedProgressUnits / totalProgressUnits).clamp(
                            0.0,
                            1.0,
                          )
                        : 0.0;
                    final allCompleted =
                        totalProgressUnits > 0 &&
                        completedProgressUnits >= totalProgressUnits;
                    final cardioSeconds = session.totalCardioDurationSeconds;
                    final metaParts = [
                      if (totalTargetSets > 0 || completedSets > 0)
                        '$completedSets/$totalTargetSets séries',
                      if (cardioSeconds > 0)
                        '${formatCardioSeconds(cardioSeconds)} cardio',
                    ];
                    final subtitleStyle = context.textTheme.labelSmall
                        ?.copyWith(
                          color: colors.textSecondary,
                          fontFeatures: AppTypography.tabularFeatures,
                        );
                    final compactHeaderAction =
                        MediaQuery.textScalerOf(context).scale(16) >= 24;
                    final isNarrowScreen =
                        MediaQuery.sizeOf(context).width < 360;

                    final fichaColor = resolveWorkoutCardColorById(
                      workoutId: session.workoutId,
                      workoutName: session.workoutName,
                      plans: cachedPlans,
                      overrides: colorOverrides,
                    );

                    return Column(
                      children: [
                        // Sticky Top Session Header
                        Container(
                          color: colors.surfaceSubtle,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(height: 4, color: fichaColor),
                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  spacing.space4,
                                  spacing.space8,
                                  isNarrowScreen
                                      ? spacing.space4
                                      : spacing.space12,
                                  spacing.space8,
                                ),
                                child: Row(
                                  children: [
                                    IconButton(
                                      onPressed: () {
                                        if (!_hasPendingInvalidEdit) {
                                          _showActiveSessionRemainingSnackBar();
                                          _popHandled = true;
                                          if (context.canPop()) {
                                            context.pop();
                                          } else {
                                            context.go('/');
                                          }
                                          return;
                                        }
                                        _handlePopWithInvalidEdits(
                                          session.exercises,
                                        );
                                      },
                                      tooltip: 'Voltar mantendo treino ativo',
                                      constraints: const BoxConstraints(
                                        minWidth: 48,
                                        minHeight: 48,
                                      ),
                                      icon: LiftrIcon(
                                        LiftrIconName.back,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                    SizedBox(
                                      width: isNarrowScreen ? 0 : spacing.space4,
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                width: 12,
                                                height: 12,
                                                decoration: BoxDecoration(
                                                  color: fichaColor,
                                                  borderRadius:
                                                      BorderRadius.circular(3),
                                                  border: Border.all(
                                                    color: WorkoutCardPalette
                                                        .ink
                                                        .withValues(
                                                          alpha: 0.25,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  session.workoutName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: context
                                                      .textTheme
                                                      .titleLarge,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Wrap(
                                            children: [
                                              SessionElapsedText(
                                                startedAt: session.startedAt,
                                                nowProvider: ref.watch(
                                                  appClockProvider,
                                                ),
                                                style: subtitleStyle,
                                              ),
                                              if (metaParts.isNotEmpty)
                                                Text(
                                                  ' · ${metaParts.join(' · ')}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: subtitleStyle,
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(
                                      width: isNarrowScreen
                                          ? spacing.space4
                                          : spacing.space8,
                                    ),
                                    Semantics(
                                      label: 'Finalizar treino',
                                      button: true,
                                      child: Material(
                                        color: allCompleted
                                            ? colors.textPrimary
                                            : colors.background,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            radius.small,
                                          ),
                                          side: allCompleted
                                              ? BorderSide.none
                                              : BorderSide(
                                                  color: colors.border,
                                                ),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          onTap: () {
                                            HapticFeedback.lightImpact();
                                            _openFinishModal(session);
                                          },
                                          borderRadius: BorderRadius.circular(
                                            radius.small,
                                          ),
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              minHeight: 48,
                                              minWidth: 48,
                                            ),
                                            child: Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: compactHeaderAction
                                                    ? 0
                                                    : (isNarrowScreen
                                                        ? spacing.space8
                                                        : spacing.space12),
                                              ),
                                              child: Center(
                                                widthFactor: 1,
                                                child: compactHeaderAction
                                                    ? LiftrIcon(
                                                        LiftrIconName.check,
                                                        color: allCompleted
                                                            ? colors.background
                                                            : colors
                                                                  .textPrimary,
                                                      )
                                                    : Text(
                                                        'Finalizar',
                                                        style: context
                                                            .textTheme
                                                            .labelMedium
                                                            ?.copyWith(
                                                              color:
                                                                  allCompleted
                                                                  ? colors
                                                                        .background
                                                                  : colors
                                                                        .textPrimary,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                            ),
                                                      ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: isNarrowScreen ? 0 : spacing.space4,
                                    ),
                                    IconButton(
                                      onPressed: () =>
                                          _openSessionMenu(session),
                                      tooltip: 'Mais opções da sessão',
                                      constraints: const BoxConstraints(
                                        minWidth: 48,
                                        minHeight: 48,
                                      ),
                                      icon: Icon(
                                        Icons.more_vert_rounded,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              LiftrProgressBar(
                                progress: sessionProgress,
                                height: 4,
                                color: colors.primary,
                                trackColor: colors.divider,
                                borderRadius: 0,
                              ),
                            ],
                          ),
                        ),

                        // Exercises + Docked Rest Timer
                        Expanded(
                          child: session.exercises.isEmpty
                              ? Column(
                                  children: [
                                    Expanded(
                                      child: SingleChildScrollView(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 20,
                                          vertical: 28,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            const LiftrBlankFiche(
                                              title:
                                                  'Nenhum exercício na sessão',
                                              description:
                                                  'Adicione exercícios para começar seu treino.',
                                            ),
                                            const SizedBox(height: 16),
                                            AppButton.primary(
                                              label: 'Adicionar exercício',
                                              liftrIcon: LiftrIconName.plus,
                                              onPressed: () =>
                                                  SwapExerciseSheet.show(
                                                context,
                                                currentExercise: null,
                                                title: 'Adicionar exercício',
                                                subtitle:
                                                    'Catálogo de exercícios',
                                                closeSemanticLabel:
                                                    'Fechar seleção de exercício',
                                                onSelect: (chosen) =>
                                                    _handleAddExercise(
                                                      session,
                                                      chosen,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    SafeArea(
                                      top: false,
                                      bottom: restVisible,
                                      child: const RestTimerWidget(
                                        stepSeconds: 15,
                                      ),
                                    ),
                                  ],
                                )
                              : Stack(
                                  children: [
                                    NotificationListener<
                                      ScrollUpdateNotification
                                    >(
                                      onNotification: (notification) {
                                        final delta = notification.scrollDelta;
                                        if (delta != null && delta > 1.5) {
                                          final timerState = ref.read(
                                            restTimerNotifierProvider,
                                          );
                                          if (timerState.isVisible &&
                                              !timerState.isMinimized) {
                                            ref
                                                .read(
                                                  restTimerNotifierProvider
                                                      .notifier,
                                                )
                                                .minimize();
                                          }
                                        }
                                        return false;
                                      },
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.translucent,
                                        excludeFromSemantics: true,
                                        onTap: () => setState(
                                          () => _collapseManualSignal++,
                                        ),
                                        child: ListView.builder(
                                          padding: EdgeInsets.fromLTRB(
                                            0,
                                            spacing.space12,
                                            0,
                                            (!restVisible
                                                    ? 40.0
                                                    : (restMinimized
                                                          ? 84.0
                                                          : 188.0)) +
                                                (allCompleted ? 88.0 : 0.0),
                                          ),
                                          itemCount:
                                              session.exercises.length + 1,
                                          itemBuilder: (context, index) {
                                            if (index ==
                                                session.exercises.length) {
                                              return ResponsiveContainer(
                                                child: Padding(
                                                  padding: EdgeInsets.only(
                                                    top: spacing.space8,
                                                    bottom: spacing.space12,
                                                  ),
                                                  child: AppButton.secondary(
                                                    label:
                                                        'Adicionar exercício',
                                                    liftrIcon:
                                                        LiftrIconName.plus,
                                                    onPressed: () =>
                                                        SwapExerciseSheet.show(
                                                      context,
                                                      currentExercise: null,
                                                      title:
                                                          'Adicionar exercício',
                                                      subtitle:
                                                          'Catálogo de exercícios',
                                                      closeSemanticLabel:
                                                          'Fechar seleção de exercício',
                                                      onSelect: (chosen) =>
                                                          _handleAddExercise(
                                                        session,
                                                        chosen,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              );
                                            }
                                            final orderedExercises =
                                                _effectiveExercises(session);
                                            final se = orderedExercises[index];
                                            final rawSe = session.exercises
                                                .firstWhere(
                                                  (e) => e.id == se.id,
                                                  orElse: () => se,
                                                );

                                            final increment = settings
                                                .incrementForEquipment(
                                                  se.exercise?.equipment,
                                                );

                                            return ResponsiveContainer(
                                              child: Padding(
                                                padding: EdgeInsets.only(
                                                  bottom: spacing.space8,
                                                ),
                                                child: SessionExerciseCard(
                                                  sessionExercise: se,
                                                  fichaColor: fichaColor,
                                                  supersetGroupId:
                                                      se.supersetGroupId,
                                                  supersetAccentColor:
                                                      se.supersetGroupId != null
                                                          ? _supersetColorFor(
                                                              context,
                                                              se.supersetGroupId!,
                                                            )
                                                          : null,
                                                  prBaseline: ref
                                                      .watch(
                                                        sessionPrBaselinesProvider(
                                                          widget.sessionId,
                                                        ),
                                                      )
                                                      .asData
                                                      ?.value[se.exerciseId],
                                                  plateauInsight: ref
                                                      .watch(
                                                        sessionPlateauInsightsProvider(
                                                          widget.sessionId,
                                                        ),
                                                      )
                                                      .asData
                                                      ?.value[se.exerciseId],
                                                  isExpanded:
                                                      _expandedIndex == index,
                                                  exerciseIndex: index,
                                                  totalExercises:
                                                      orderedExercises.length,
                                                  weightIncrement: increment,
                                                  showRir: false,
                                                  collapseSignal:
                                                      _collapseManualSignal,
                                                  exerciseNoteOverride:
                                                      _exerciseNotesOverrides[se
                                                          .exerciseId],
                                                  onSaveExerciseNote: (notes) =>
                                                      _handleSaveExerciseNote(
                                                        se.exerciseId,
                                                        notes,
                                                      ),
                                                  onOpenHistory: () =>
                                                      ExerciseHistoryModal.show(
                                                        context,
                                                        exerciseId:
                                                            se.exerciseId,
                                                        exerciseName:
                                                            se.exercise?.name ??
                                                            'Exercício',
                                                        exercise: se.exercise,
                                                        isCustom:
                                                            se.exercise
                                                                ?.isCustom ??
                                                            false,
                                                      ),
                                                  onRegisterExerciseGuard:
                                                      (guard) {
                                                        if (guard == null) {
                                                          _exerciseGuards
                                                              .remove(se.id);
                                                        } else {
                                                          _exerciseGuards[se
                                                                  .id] =
                                                              guard;
                                                        }
                                                      },
                                                  onToggleExpand: () =>
                                                      setState(() {
                                                        _expandedIndex =
                                                            _expandedIndex ==
                                                                index
                                                            ? -1
                                                            : index;
                                                      }),
                                                  onSwapExercise: () =>
                                                      SwapExerciseSheet.show(
                                                        context,
                                                        currentExercise:
                                                            se.exercise,
                                                        onSelect: (chosen) =>
                                                            _handleSwapExercise(
                                                              rawSe,
                                                              chosen,
                                                            ),
                                                      ),
                                                  onLogSet:
                                                      ({
                                                        required sessionExerciseId,
                                                        required setNumber,
                                                        required setType,
                                                        required weightKg,
                                                        required repsCompleted,
                                                        durationSeconds,
                                                        rirActual,
                                                        restSeconds = AppConstants
                                                            .defaultRestSeconds,
                                                        isFailure = false,
                                                        dropSets = const [],
                                                        existingSetId,
                                                      }) {
                                                        final resolvedRest =
                                                            se.isCardio
                                                            ? 0
                                                            : RestDurationResolver.resolve(
                                                                targetRepsMin: se
                                                                    .targetRepsMin,
                                                                targetRepsMax: se
                                                                    .targetRepsMax,
                                                                movementPattern: se
                                                                    .exercise
                                                                    ?.movementPattern,
                                                                primaryMuscleGroup: se
                                                                    .exercise
                                                                    ?.primaryMuscleGroup,
                                                                equipment: se
                                                                    .exercise
                                                                    ?.equipment,
                                                                isCardio:
                                                                    se.isCardio,
                                                                setType:
                                                                    setType,
                                                                explicitTemplateRestSeconds:
                                                                    restSeconds >
                                                                        0
                                                                    ? restSeconds
                                                                    : null,
                                                              );
                                                        return _handleLogSet(
                                                          sessionExerciseId:
                                                              sessionExerciseId,
                                                          setNumber: setNumber,
                                                          setType: setType,
                                                          weightKg: weightKg,
                                                          repsCompleted:
                                                              repsCompleted,
                                                          durationSeconds:
                                                              durationSeconds,
                                                          rirActual: rirActual,
                                                          restSeconds:
                                                              resolvedRest,
                                                          isFailure: isFailure,
                                                          dropSets: dropSets,
                                                          existingSetId:
                                                              existingSetId,
                                                          exerciseName:
                                                              se.exercise?.name,
                                                          isCardio: se.isCardio,
                                                          session: session,
                                                          currentExercise: se,
                                                          exerciseIndex: index,
                                                        );
                                                      },
                                                  onDeleteSet: (setId) {
                                                    final matched = se.sets
                                                        .where(
                                                          (s) => s.id == setId,
                                                        )
                                                        .firstOrNull;
                                                    return _handleDeleteSet(
                                                      setId,
                                                      exerciseName:
                                                          se.exercise?.name,
                                                      sessionExerciseId: se.id,
                                                      deletedSet: matched,
                                                      isCardio: se.isCardio,
                                                    );
                                                  },
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      bottom: 0,
                                      left: 0,
                                      right: 0,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          SafeArea(
                                            top: false,
                                            bottom:
                                                restVisible && !allCompleted,
                                            child: const RestTimerWidget(
                                              stepSeconds: 15,
                                            ),
                                          ),
                                          if (allCompleted)
                                            Material(
                                              color: colors.background,
                                              child: SafeArea(
                                                top: false,
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    border: Border(
                                                      top: BorderSide(
                                                        color: colors.divider,
                                                      ),
                                                    ),
                                                  ),
                                                  padding: EdgeInsets.symmetric(
                                                    horizontal: spacing.space16,
                                                    vertical: spacing.space12,
                                                  ),
                                                  child: ResponsiveContainer(
                                                    child: AppButton.primary(
                                                      label: 'Finalizar treino',
                                                      liftrIcon:
                                                          MediaQuery.textScalerOf(
                                                                context,
                                                              ).scale(16) >=
                                                              24
                                                          ? null
                                                          : LiftrIconName.check,
                                                      onPressed: () {
                                                        HapticFeedback.lightImpact();
                                                        _openFinishModal(
                                                          session,
                                                        );
                                                      },
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
