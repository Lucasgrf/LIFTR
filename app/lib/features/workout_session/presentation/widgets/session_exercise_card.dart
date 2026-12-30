import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_motion.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/utils/duration_formatter.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_eyebrow.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_card.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_movement_preview.dart';
import 'package:personal_fitness_os/features/progression/domain/entities/progression_recommendation.dart';
import 'package:personal_fitness_os/features/progression/domain/services/plateau_deload_service.dart';
import 'package:personal_fitness_os/features/progression/presentation/providers/progression_providers.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/initial_weight_estimator.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/personal_record_service.dart';
import 'package:personal_fitness_os/features/workout_session/domain/services/warmup_generator.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/unilateral_load_provider.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/logged_set_row.dart';

typedef SessionExerciseGuard = ({
  bool Function() hasInvalidUnsavedEdit,
  VoidCallback focusInvalidEdit,
  VoidCallback discardInvalidEdits,
});

class SessionExerciseCard extends ConsumerStatefulWidget {
  const SessionExerciseCard({
    super.key,
    required this.sessionExercise,
    required this.onLogSet,
    this.onDeleteSet,
    this.onAddExtraSet,
    this.isExpanded = true,
    this.onToggleExpand,
    this.onSwapExercise,
    this.onOpenHistory,
    this.exerciseNoteOverride,
    this.onSaveExerciseNote,
    this.exerciseIndex,
    this.totalExercises,
    this.weightIncrement = 2.5,
    this.showRir = true,
    this.collapseSignal = 0,
    this.onRegisterExerciseGuard,
    this.fichaColor,
    this.prBaseline,
    this.plateauInsight,
    this.supersetGroupId,
    this.supersetAccentColor,
  });

  final SessionExercise sessionExercise;
  final Future<void> Function({
    required String sessionExerciseId,
    required int setNumber,
    required SetType setType,
    required double weightKg,
    required int repsCompleted,
    int? durationSeconds,
    int? rirActual,
    int restSeconds,
    bool isFailure,
    List<DropSetEntry> dropSets,
    String? existingSetId,
  })
  onLogSet;
  final Future<void> Function(String setId)? onDeleteSet;
  final VoidCallback? onAddExtraSet;
  final bool isExpanded;
  final VoidCallback? onToggleExpand;
  final VoidCallback? onSwapExercise;
  final VoidCallback? onOpenHistory;
  final String? exerciseNoteOverride;
  final Future<void> Function(String notes)? onSaveExerciseNote;
  final int? exerciseIndex;
  final int? totalExercises;
  final double weightIncrement;
  final bool showRir;
  final int collapseSignal;
  final void Function(SessionExerciseGuard? guard)? onRegisterExerciseGuard;
  final Color? fichaColor;
  final ExercisePrBaseline? prBaseline;
  final ExercisePlateauInsight? plateauInsight;
  final String? supersetGroupId;
  final Color? supersetAccentColor;

  @override
  ConsumerState<SessionExerciseCard> createState() =>
      _SessionExerciseCardState();
}

class _SessionExerciseCardState extends ConsumerState<SessionExerciseCard> {
  int _minRowCount = 0;
  final Map<int, SetType> _extraRowTypes = {};
  final Map<int, ({double weightKg, int reps})> _prefilledBySetNumber = {};
  final Map<int, ({double weightKg, int reps})> _draftBySetNumber = {};
  int _syncToken = 0;
  bool _isBulkCompleting = false;
  bool _warmupsGenerated = false;
  int? _manuallyExpandedSetNumber;
  int? _pendingCompletedSetForAutoFocus;
  final Map<int, FocusNode> _rowFocusNodes = {};
  final Map<int, GlobalKey> _rowKeys = {};
  final Map<int, LoggedSetRowGuard> _rowGuards = {};

  FocusNode _focusNodeForSet(int setNumber) => _rowFocusNodes.putIfAbsent(
    setNumber,
    () => FocusNode(debugLabel: 'set_row_$setNumber'),
  );

  GlobalKey _rowKeyForSet(int setNumber) =>
      _rowKeys.putIfAbsent(setNumber, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    widget.onRegisterExerciseGuard?.call(_buildExerciseGuard());
  }

  SessionExerciseGuard _buildExerciseGuard() => (
    hasInvalidUnsavedEdit: _hasInvalidUnsavedEdit,
    focusInvalidEdit: _focusInvalidEdit,
    discardInvalidEdits: _discardInvalidEdits,
  );

  bool _hasInvalidUnsavedEdit() {
    if (widget.sessionExercise.isCardio) return false;
    return _rowGuards.values.any((g) => g.hasInvalidUnsavedEdit());
  }

  void _focusInvalidEdit() {
    if (widget.sessionExercise.isCardio || !mounted) return;
    final sortedKeys = _rowGuards.keys.toList()..sort();
    for (final setNumber in sortedKeys) {
      final guard = _rowGuards[setNumber];
      if (guard != null && guard.hasInvalidUnsavedEdit()) {
        setState(() {
          _manuallyExpandedSetNumber = setNumber;
        });
        guard.showValidationErrors();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _ensureRowVisible(setNumber);
        });
        return;
      }
    }
  }

  void _discardInvalidEdits() {
    for (final guard in _rowGuards.values) {
      if (guard.hasInvalidUnsavedEdit()) {
        guard.discardEdits();
      }
    }
    if (mounted) {
      setState(() => _manuallyExpandedSetNumber = null);
    }
  }

  @override
  void dispose() {
    widget.onRegisterExerciseGuard?.call(null);
    _rowGuards.clear();
    for (final node in _rowFocusNodes.values) {
      node.dispose();
    }
    _rowFocusNodes.clear();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SessionExerciseCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onRegisterExerciseGuard != widget.onRegisterExerciseGuard) {
      oldWidget.onRegisterExerciseGuard?.call(null);
      widget.onRegisterExerciseGuard?.call(_buildExerciseGuard());
    }
    if (oldWidget.sessionExercise.id != widget.sessionExercise.id) {
      _prefilledBySetNumber.clear();
      _draftBySetNumber.clear();
      _extraRowTypes.clear();
      _rowGuards.clear();
      _minRowCount = 0;
      _syncToken++;
      _isBulkCompleting = false;
      _warmupsGenerated = false;
      _manuallyExpandedSetNumber = null;
      _pendingCompletedSetForAutoFocus = null;
      return;
    }

    if (oldWidget.collapseSignal != widget.collapseSignal &&
        _manuallyExpandedSetNumber != null) {
      if (_canLeaveExpandedSet(deferSetState: true)) {
        _manuallyExpandedSetNumber = null;
      }
    }

    if (!widget.sessionExercise.isCardio &&
        _pendingCompletedSetForAutoFocus != null) {
      final completedSetNumber = _pendingCompletedSetForAutoFocus!;
      if (_findLoggedSetForNumber(completedSetNumber) != null) {
        _pendingCompletedSetForAutoFocus = null;
        if (_manuallyExpandedSetNumber == completedSetNumber) {
          _manuallyExpandedSetNumber = null;
        }
        final nextPending = _firstPendingSetNumber();
        if (nextPending != null && nextPending != completedSetNumber) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _focusNodeForSet(nextPending).requestFocus();
            _ensureRowVisible(nextPending);
          });
        }
      }
    }
  }

  int? _firstPendingSetNumber() {
    final total = _totalRowsCount;
    for (var n = 1; n <= total; n++) {
      if (_findLoggedSetForNumber(n) == null) return n;
    }
    return null;
  }

  bool _canLeaveExpandedSet({bool deferSetState = false}) {
    if (widget.sessionExercise.isCardio) return true;
    final currentExpanded =
        _manuallyExpandedSetNumber ?? _firstPendingSetNumber();
    if (currentExpanded == null) return true;
    final guard = _rowGuards[currentExpanded];
    if (guard != null &&
        !guard.prepareForCollapse(deferSetState: deferSetState)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureRowVisible(currentExpanded);
      });
      return false;
    }
    return true;
  }

  void _expandSet(int setNumber) {
    final currentExpanded =
        _manuallyExpandedSetNumber ?? _firstPendingSetNumber();
    if (currentExpanded != null &&
        currentExpanded != setNumber &&
        !_canLeaveExpandedSet()) {
      return;
    }
    setState(() {
      _manuallyExpandedSetNumber = setNumber;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ensureRowVisible(setNumber);
    });
  }

  void _clearManualExpandedSet() {
    if (_manuallyExpandedSetNumber == null) return;
    if (!_canLeaveExpandedSet()) return;
    setState(() {
      _manuallyExpandedSetNumber = null;
    });
  }

  void _ensureRowVisible(int setNumber) {
    final rowContext = _rowKeys[setNumber]?.currentContext;
    if (rowContext == null || !rowContext.mounted) return;
    if (Scrollable.maybeOf(rowContext) == null) return;
    final motion = context.appMotion;
    final duration = motion.resolve(context, motion.fast);
    Scrollable.ensureVisible(
      rowContext,
      duration: duration,
      curve: motion.curveStandard,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
    Scrollable.ensureVisible(
      rowContext,
      duration: duration,
      curve: motion.curveStandard,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    );
  }

  int get _totalRowsCount {
    final se = widget.sessionExercise;
    final maxLoggedSetNumber = se.sets.fold<int>(
      0,
      (m, s) => s.setNumber > m ? s.setNumber : m,
    );
    return [
      se.targetSetsCount,
      se.prescribedSetTypes.length,
      se.sets.length,
      maxLoggedSetNumber,
      _minRowCount,
    ].reduce(math.max);
  }

  LoggedSet? _findLoggedSetForNumber(int setNumber) {
    for (final s in widget.sessionExercise.sets) {
      if (s.setNumber == setNumber) return s;
    }
    return null;
  }

  ({double weightKg, int reps}) _resolveDefaultsForSet({
    required int setNumber,
    required double defaultWeight,
  }) {
    final prefilled = _prefilledBySetNumber[setNumber];
    if (prefilled != null) {
      return prefilled;
    }

    LoggedSet? latestPrev;
    for (final s in widget.sessionExercise.sets) {
      if (s.isWarmup || s.setType == SetType.warmup) continue;
      if (s.setNumber < setNumber &&
          (latestPrev == null || s.setNumber > latestPrev.setNumber)) {
        latestPrev = s;
      }
    }

    final prevWeight = latestPrev != null ? latestPrev.weightKg : defaultWeight;
    final prevReps = latestPrev != null && latestPrev.repsCompleted > 0
        ? latestPrev.repsCompleted
        : widget.sessionExercise.targetRepsMin;
    return (weightKg: prevWeight, reps: prevReps);
  }

  void _generateWarmupSets(double workingWeight) {
    final se = widget.sessionExercise;
    final ramp = generateWarmupRamp(
      workingWeightKg: workingWeight,
      weightIncrementKg: widget.weightIncrement,
    );
    if (ramp.isEmpty) {
      if (mounted) {
        context.showSnackBar(
          'Defina uma carga de trabalho maior para gerar o aquecimento.',
        );
      }
      return;
    }

    HapticFeedback.selectionClick();
    final workingCount = se.targetSetsCount > 0 ? se.targetSetsCount : 3;
    final targetReps = se.targetRepsMin > 0 ? se.targetRepsMin : 10;

    setState(() {
      _extraRowTypes.clear();
      _prefilledBySetNumber.clear();
      _draftBySetNumber.clear();
      for (var i = 0; i < ramp.length; i++) {
        final row = i + 1;
        _extraRowTypes[row] = SetType.warmup;
        _prefilledBySetNumber[row] = (
          weightKg: ramp[i].weightKg,
          reps: ramp[i].reps,
        );
      }
      for (var j = 0; j < workingCount; j++) {
        final row = ramp.length + j + 1;
        _extraRowTypes[row] = SetType.working;
        _prefilledBySetNumber[row] = (
          weightKg: workingWeight,
          reps: targetReps,
        );
      }
      _minRowCount = ramp.length + workingCount;
      _warmupsGenerated = true;
      _manuallyExpandedSetNumber = 1;
      _syncToken++;
    });

    if (mounted) {
      final preview = ramp
          .map((s) => '${_formatWeight(s.weightKg)}\u00A0kg×${s.reps}')
          .join(', ');
      context.showSnackBar('Aquecimento gerado: $preview');
    }
  }

  Future<void> _openNoteEditorSheet(String currentNote) async {
    final onSave = widget.onSaveExerciseNote;
    if (onSave == null) return;
    final result = await showLiftrSheet<String>(
      context: context,
      title: 'Nota e regulagem',
      subtitle: widget.sessionExercise.exercise?.name,
      builder: (_) => _ExerciseNoteEditorBody(initialNote: currentNote),
    );
    if (result == null || !mounted) return;
    await onSave(result);
  }

  void _applyToRemainingSets(int fromSetNumber, double weightKg, int reps) {
    final total = _totalRowsCount;
    var updatedCount = 0;
    setState(() {
      if (_findLoggedSetForNumber(fromSetNumber) == null) {
        _prefilledBySetNumber[fromSetNumber] = (weightKg: weightKg, reps: reps);
        _draftBySetNumber[fromSetNumber] = (weightKg: weightKg, reps: reps);
      }
      for (var n = fromSetNumber + 1; n <= total; n++) {
        if (_findLoggedSetForNumber(n) == null) {
          _prefilledBySetNumber[n] = (weightKg: weightKg, reps: reps);
          _draftBySetNumber.remove(n);
          updatedCount++;
        }
      }
      _syncToken++;
    });
    if (updatedCount > 0 && mounted) {
      context.showSnackBar(
        'Aplicado ${_formatWeight(weightKg)} kg × $reps reps às $updatedCount séries restantes.',
      );
    }
  }

  void _repeatLastSession(ProgressionRecommendation rec) {
    final se = widget.sessionExercise;
    final prevWorking = rec.previousWorkingSets;
    final total = _totalRowsCount;
    var updatedCount = 0;
    setState(() {
      for (var n = 1; n <= total; n++) {
        if (_findLoggedSetForNumber(n) != null) continue;
        final sourceSet = prevWorking.isNotEmpty
            ? prevWorking[(n - 1).clamp(0, prevWorking.length - 1)]
            : null;
        final targetWeight = rec.isIncrease && rec.suggestedWeightKg > 0
            ? rec.suggestedWeightKg
            : (sourceSet != null && sourceSet.weightKg > 0
                  ? sourceSet.weightKg
                  : rec.suggestedWeightKg);
        final targetReps = rec.isIncrease
            ? se.targetRepsMin
            : (sourceSet != null && sourceSet.repsCompleted > 0
                  ? sourceSet.repsCompleted
                  : se.targetRepsMin);
        if (targetReps > 0) {
          _prefilledBySetNumber[n] = (weightKg: targetWeight, reps: targetReps);
          _draftBySetNumber.remove(n);
          updatedCount++;
        }
      }
      _syncToken++;
    });
    if (updatedCount > 0 && mounted) {
      HapticFeedback.lightImpact();
      context.showSnackBar(
        rec.isIncrease
            ? 'Nova meta (${_formatWeight(rec.suggestedWeightKg)} kg) aplicada nas séries pendentes.'
            : 'Última sessão aplicada nas $updatedCount séries pendentes.',
      );
    }
  }

  Future<void> _completeAllRemainingSets({
    required double defaultWeight,
  }) async {
    if (_isBulkCompleting) return;
    final se = widget.sessionExercise;
    final total = _totalRowsCount;
    final pendingNumbers = <int>[
      for (var n = 1; n <= total; n++)
        if (_findLoggedSetForNumber(n) == null) n,
    ];
    if (pendingNumbers.isEmpty) return;

    setState(() => _isBulkCompleting = true);
    HapticFeedback.mediumImpact();
    try {
      for (final n in pendingNumbers) {
        final idx = n - 1;
        final setType =
            _extraRowTypes[n] ??
            (idx < se.prescribedSetTypes.length
                ? se.prescribedSetTypes[idx]
                : SetType.working);
        final resolved =
            _draftBySetNumber[n] ??
            _resolveDefaultsForSet(setNumber: n, defaultWeight: defaultWeight);
        final repsToLog = resolved.reps > 0
            ? resolved.reps
            : math.max(1, se.targetRepsMin);
        await widget.onLogSet(
          sessionExerciseId: se.id,
          setNumber: n,
          setType: setType,
          weightKg: resolved.weightKg,
          repsCompleted: repsToLog,
          rirActual: widget.showRir ? se.targetRir : null,
          restSeconds: se.targetRestSeconds,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBulkCompleting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final se = widget.sessionExercise;
    final isCardio = se.isCardio;
    final isTimedIsometric = se.isTimedIsometric;
    final isTimed = isCardio || isTimedIsometric;
    final exerciseName = se.exercise?.name ?? 'Exercício';
    final muscle = se.exercise?.primaryMuscleGroup;
    final muscleLabel = muscle != null && muscle.trim().isNotEmpty
        ? ExerciseCard.getMuscleLabel(muscle)
        : null;
    final equipmentLabel = formatEquipmentPtBr(se.exercise?.equipment);
    final isBarbellLike = const {
      'barbell',
      'smith',
      'smith_machine',
      'smithmachine',
      'ez_bar',
    }.contains(se.exercise?.equipment?.toLowerCase().trim() ?? '');
    final isAllDone = isCardio
        ? se.totalCardioDurationSeconds >= math.max(1, se.targetRepsMin) * 60
        : se.completedWorkingSetsCount >= se.targetSetsCount;
    final ProgressionRecommendation? collapsedRec = isTimed
        ? null
        : ref
              .watch(
                exerciseProgressionProvider(
                  ExerciseProgressionParams(
                    exerciseId: se.exerciseId,
                    targetRepsMin: se.targetRepsMin,
                    targetRepsMax: se.targetRepsMax,
                    targetRir: se.targetRir,
                    equipment: se.exercise?.equipment,
                  ),
                ),
              )
              .asData
              ?.value;

    if (!widget.isExpanded) {
      final idxLabel = ((widget.exerciseIndex ?? 0) + 1).toString().padLeft(
        2,
        '0',
      );
      final hasProgress = isCardio
          ? se.totalCardioDurationSeconds > 0
          : se.completedWorkingSetsCount > 0;
      final collapsedSubtitle = isCardio
          ? (se.totalCardioDurationSeconds > 0
                ? '${formatCardioSeconds(se.totalCardioDurationSeconds)} concluído'
                : 'Meta ${se.targetRepsMin == se.targetRepsMax ? '${se.targetRepsMin}' : '${se.targetRepsMin}–${se.targetRepsMax}'} min')
          : (isAllDone
                ? '${se.completedWorkingSetsCount}/${se.targetSetsCount} concluídas'
                : '${se.completedWorkingSetsCount}/${se.targetSetsCount} séries');

      final effectiveSuperset = widget.supersetGroupId ?? se.supersetGroupId;
      final hasSuperset =
          effectiveSuperset != null && effectiveSuperset.trim().isNotEmpty;
      final ssColor = widget.supersetAccentColor ?? colors.primary;

      return Semantics(
        button: true,
        label: '$exerciseName${hasSuperset ? ', bi-set $effectiveSuperset' : ''}, recolhido, $collapsedSubtitle. Toque para abrir',
        child: Material(
          color: colors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius.small),
            side: BorderSide(
              color: isAllDone
                  ? colors.primary.withValues(alpha: 0.28)
                  : colors.divider,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onToggleExpand?.call();
            },
            child: Container(
              decoration: hasSuperset
                  ? BoxDecoration(
                      border: Border(
                        left: BorderSide(color: ssColor, width: 4),
                      ),
                    )
                  : null,
              constraints: const BoxConstraints(minHeight: 68),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: context.appSpacing.space12,
                  vertical: context.appSpacing.space12,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isAllDone
                            ? colors.primary
                            : hasProgress
                            ? colors.primary.withValues(alpha: 0.14)
                            : colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(
                          isAllDone ? radius.full : radius.small,
                        ),
                        border: hasProgress && !isAllDone
                            ? Border.all(
                                color: colors.primary.withValues(alpha: 0.45),
                              )
                            : null,
                      ),
                      child: isAllDone
                          ? LiftrIcon(
                              LiftrIconName.check,
                              size: 15,
                              color: colors.onPrimary,
                            )
                          : Text(
                              idxLabel,
                              style: context.textTheme.labelSmall?.copyWith(
                                color: hasProgress
                                    ? colors.primary
                                    : colors.textSecondary,
                                fontWeight: FontWeight.w700,
                                fontFeatures: AppTypography.tabularFeatures,
                              ),
                            ),
                    ),
                    const SizedBox(width: 10),
                    ExerciseMovementPreview(
                      exerciseName: exerciseName,
                      exercise: se.exercise,
                      size: 40,
                      animate: false,
                      excludeSemantics: true,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (hasSuperset) ...[
                            Text(
                              'BI-SET ${effectiveSuperset.toUpperCase()}',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: ssColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 10,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 1),
                          ],
                          Text(
                            exerciseName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.titleSmall?.copyWith(
                              color: isAllDone
                                  ? colors.textSecondary
                                  : colors.textPrimary,
                            ),
                          ),
                          SizedBox(height: context.appSpacing.space4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isAllDone) ...[
                                LiftrIcon(
                                  LiftrIconName.check,
                                  size: 13,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Flexible(
                                child: Text(
                                  collapsedSubtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: (isAllDone || hasProgress)
                                        ? colors.primary
                                        : colors.textTertiary,
                                    fontWeight: (isAllDone || hasProgress)
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    fontFeatures: AppTypography.tabularFeatures,
                                  ),
                                ),
                              ),
                              if (!isAllDone &&
                                  collapsedRec != null &&
                                  collapsedRec.isIncrease) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.primary,
                                    borderRadius: BorderRadius.circular(
                                      radius.xs,
                                    ),
                                  ),
                                  child: Text(
                                    '↑ +${_formatWeight(collapsedRec.weightDeltaKg)} kg',
                                    style: context.textTheme.labelSmall
                                        ?.copyWith(
                                          color: colors.onPrimary,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 11,
                                          fontFeatures:
                                              AppTypography.tabularFeatures,
                                        ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    LiftrIcon(
                      LiftrIconName.chevron,
                      color: colors.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final settings = ref.watch(userSettingsProvider);
    final perSideIds = ref.watch(unilateralLoadProvider);
    final isPerSide = perSideIds.contains(se.exerciseId);
    final showUnilateralToggle =
        !isTimed && (isPerSide || isLikelyUnilateralExercise(se.exercise));
    final ProgressionRecommendation? rec = collapsedRec;

    final hasHistoryWeight = rec != null && rec.suggestedWeightKg > 0;
    final estimatedInitial = (!isTimed && !hasHistoryWeight)
        ? InitialWeightEstimator.estimate(
            exercise: se.exercise,
            experience: settings.experience,
            bodyWeightKg: settings.weightKg,
            biologicalSex: settings.biologicalSex,
            targetRepsMin: se.targetRepsMin,
            targetRepsMax: se.targetRepsMax,
            equipmentIncrement: widget.weightIncrement,
          )
        : null;

    final double defaultWeight = hasHistoryWeight
        ? rec.suggestedWeightKg
        : (estimatedInitial?.weightKg ?? 0.0);
    final bool isUsingInitialEstimate =
        !isCardio &&
        !hasHistoryWeight &&
        (estimatedInitial?.isEstimated ?? false) &&
        defaultWeight > 0;
    final targetWeightText = defaultWeight > 0
        ? '${_formatWeight(defaultWeight)} kg · '
        : '';

    final totalTargetReps = se.targetSetsCount * se.targetRepsMax;
    final loggedWorkingReps = se.sets
        .where((s) => s.isWorkingSet)
        .fold(0, (sum, s) => sum + s.repsCompleted);
    final repsRemaining = (totalTargetReps - loggedWorkingReps).clamp(0, 999);
    final cardioLoggedMin = (se.totalCardioDurationSeconds / 60).round();
    final cardioTargetMin = math.max(1, se.targetRepsMin);
    final cardioRangeLabel = se.targetRepsMin == se.targetRepsMax
        ? '${se.targetRepsMin} min'
        : '${se.targetRepsMin}–${se.targetRepsMax} min';

    final badgeLabel = isCardio
        ? (se.totalCardioDurationSeconds > 0
              ? formatCardioSeconds(se.totalCardioDurationSeconds)
              : 'Cardio')
        : '${se.completedWorkingSetsCount}/${se.targetSetsCount} séries';

    final firstPending = isTimed ? null : _firstPendingSetNumber();
    final expandedSetNumber = isTimed
        ? null
        : (_manuallyExpandedSetNumber ?? firstPending);
    final hasCompactRow =
        !isTimed && (_totalRowsCount > 1 || expandedSetNumber == null);

    final innerHorizontalPadding =
        MediaQuery.sizeOf(context).width < 360 ? 8.0 : 12.0;
    final accentColor = widget.fichaColor ?? colors.primary;
    final effectiveSuperset = widget.supersetGroupId ?? se.supersetGroupId;
    final hasSuperset =
        effectiveSuperset != null && effectiveSuperset.trim().isNotEmpty;
    final ssColor = widget.supersetAccentColor ?? colors.primary;

    void openExercisePreviewSheet() {
      showLiftrSheet<void>(
        context: context,
        title: exerciseName,
        builder: (sheetCtx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: ExerciseMovementPreview(
                exerciseName: exerciseName,
                exercise: se.exercise,
                size: 220,
                animate: true,
              ),
            ),
            if (muscleLabel != null || equipmentLabel.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                [?muscleLabel, if (equipmentLabel.isNotEmpty) equipmentLabel]
                    .join(' · '),
                textAlign: TextAlign.center,
                style: sheetCtx.textTheme.labelMedium?.copyWith(
                  color: sheetCtx.appColors.textSecondary,
                ),
              ),
            ],
            if (se.exercise?.instructions?.trim().isNotEmpty ?? false) ...[
              const SizedBox(height: 12),
              Text(
                se.exercise!.instructions!.trim(),
                style: sheetCtx.textTheme.bodyMedium?.copyWith(
                  color: sheetCtx.appColors.textPrimary,
                ),
              ),
            ],
          ],
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      onTap: isTimed ? null : _clearManualExpandedSet,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(radius.medium),
          border: Border.all(color: colors.borderSubtle),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(height: 4, color: accentColor),
            Padding(
              padding: EdgeInsets.fromLTRB(
                innerHorizontalPadding,
                12,
                innerHorizontalPadding,
                10,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
            // Header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  button: true,
                  label: 'Ver demonstração de $exerciseName',
                  child: InkWell(
                    onTap: openExercisePreviewSheet,
                    borderRadius: BorderRadius.circular(radius.small),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 10, top: 2),
                      child: ExerciseMovementPreview(
                        exerciseName: exerciseName,
                        exercise: se.exercise,
                        size: 48,
                        animate: false,
                        excludeSemantics: true,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: widget.onToggleExpand,
                      borderRadius: BorderRadius.circular(radius.small),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (hasSuperset) ...[
                            LiftrEyebrow(
                              'Bi-set ${effectiveSuperset.toUpperCase()}',
                              color: ssColor,
                            ),
                            const SizedBox(height: 2),
                          ],
                          if (widget.exerciseIndex != null &&
                              widget.totalExercises != null)
                            LiftrEyebrow(
                              'Exercício ${widget.exerciseIndex! + 1} de ${widget.totalExercises}',
                            ),
                          if (muscleLabel != null || equipmentLabel.isNotEmpty)
                            Text(
                              [
                                ?muscleLabel,
                                if (equipmentLabel.isNotEmpty) equipmentLabel,
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.labelSmall?.copyWith(
                                color: colors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            exerciseName,
                            style: context.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isCardio
                                ? 'Meta: $cardioRangeLabel · registro por tempo'
                                : isTimedIsometric
                                ? 'Meta: ${se.targetRepsMin == se.targetRepsMax ? '${se.targetRepsMin}s' : '${se.targetRepsMin}–${se.targetRepsMax}s'} · ${se.targetRestSeconds}s descanso'
                                : 'Alvo: $targetWeightText${se.targetRepsMin}–${se.targetRepsMax} reps · ${se.targetRestSeconds}s',
                            style: context.textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                              fontFeatures: AppTypography.tabularFeatures,
                            ),
                          ),
                          if (!isCardio &&
                              rec?.previousSummary != null &&
                              rec!.previousSummary!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Última: ${rec.previousSummary}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.labelSmall?.copyWith(
                                color: colors.primary,
                                fontFeatures: AppTypography.tabularFeatures,
                              ),
                            ),
                          ] else if (isUsingInitialEstimate) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Carga inicial sugerida (${settings.experience.label}) · ajuste se necessário',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.labelSmall?.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Builder(
                  builder: (context) {
                    final compactActions =
                        MediaQuery.textScalerOf(context).scale(16) >= 24 &&
                        MediaQuery.sizeOf(context).width < 360;
                    return ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: compactActions ? 116 : 160,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (widget.onSwapExercise != null)
                            Semantics(
                              container: true,
                              label: 'Trocar exercício',
                              button: true,
                              child: Material(
                                type: MaterialType.transparency,
                                child: InkWell(
                                  onTap: widget.onSwapExercise,
                                  borderRadius: BorderRadius.circular(
                                    radius.small,
                                  ),
                                  child: ExcludeSemantics(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minWidth: 48,
                                        minHeight: 48,
                                      ),
                                      child: Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: compactActions
                                              ? 0
                                              : (MediaQuery.sizeOf(context)
                                                          .width <
                                                      360
                                                  ? context.appSpacing.space8
                                                  : context.appSpacing.space12),
                                        ),
                                        child: compactActions
                                            ? Center(
                                                widthFactor: 1,
                                                child: LiftrIcon(
                                                  LiftrIconName.swap,
                                                  size: 18,
                                                  color: colors.primary,
                                                ),
                                              )
                                            : Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  LiftrIcon(
                                                    LiftrIconName.swap,
                                                    size: 16,
                                                    color: colors.primary,
                                                  ),
                                                  AppSpacing.horizontalGap4,
                                                  Flexible(
                                                    child: Text(
                                                      'Trocar',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: context
                                                          .textTheme
                                                          .labelMedium
                                                          ?.copyWith(
                                                            color:
                                                                colors.primary,
                                                          ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isAllDone
                                  ? colors.primary
                                  : colors.background,
                              borderRadius: BorderRadius.circular(radius.small),
                              border: isAllDone
                                  ? null
                                  : Border.all(color: colors.borderSubtle),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                badgeLabel,
                                maxLines: 1,
                                style: context.textTheme.labelSmall?.copyWith(
                                  color: isAllDone
                                      ? colors.onPrimary
                                      : colors.textSecondary,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                            ),
                          ),
                          if (!isCardio && rec != null && rec.isIncrease) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Subir +${_formatWeight(rec.weightDeltaKg)} kg',
                              textAlign: TextAlign.right,
                              style: context.textTheme.labelSmall?.copyWith(
                                color: colors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (!isTimed && rec != null && rec.isIncrease) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(radius.small),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.trending_up_rounded,
                      size: 20,
                      color: colors.onPrimary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Subir carga hoje: ${_formatWeight(rec.suggestedWeightKg - rec.weightDeltaKg)}\u00A0kg → ${_formatWeight(rec.suggestedWeightKg)}\u00A0kg (+${_formatWeight(rec.weightDeltaKg)}\u00A0kg)',
                            style: context.textTheme.labelMedium?.copyWith(
                              color: colors.onPrimary,
                              fontWeight: FontWeight.w700,
                              fontFeatures: AppTypography.tabularFeatures,
                            ),
                          ),
                          Text(
                            'Você bateu o topo de repetições na última sessão.',
                            style: context.textTheme.labelSmall?.copyWith(
                              color: colors.onPrimary.withValues(alpha: 0.9),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (!isTimed && widget.plateauInsight != null) ...[
              _SessionPlateauBanner(insight: widget.plateauInsight!),
            ],
            Text(
              isCardio
                  ? (cardioLoggedMin >= cardioTargetMin
                        ? 'Meta de cardio concluída ($cardioLoggedMin min)!'
                        : '$cardioLoggedMin/$cardioTargetMin min registrados')
                  : isTimedIsometric
                  ? 'Use o botão Start para cronometrar cada série (${se.targetRepsMin == se.targetRepsMax ? '${se.targetRepsMin}s' : '${se.targetRepsMin}–${se.targetRepsMax}s'}).'
                  : (repsRemaining == 0
                        ? 'Topo batido! Próxima sessão: +${_formatWeight(widget.weightIncrement)} kg'
                        : '$loggedWorkingReps/$totalTargetReps reps · faltam $repsRemaining para o topo da faixa'),
              style: context.textTheme.labelSmall?.copyWith(
                color:
                    (isCardio
                        ? isAllDone
                        : (!isTimedIsometric && repsRemaining == 0))
                    ? colors.primary
                    : colors.textSecondary,
                fontWeight: (!isTimed && repsRemaining == 0)
                    ? FontWeight.w700
                    : null,
                fontFeatures: AppTypography.tabularFeatures,
              ),
            ),
            () {
              final effectiveNote = (widget.exerciseNoteOverride ??
                      se.exercise?.personalNotes ??
                      '')
                  .trim();
              final canGenerateAq = !isTimed &&
                  se.sets.isEmpty &&
                  !_warmupsGenerated &&
                  defaultWeight > 0;
              final hasQuickActions = widget.onOpenHistory != null ||
                  widget.onSaveExerciseNote != null ||
                  canGenerateAq ||
                  showUnilateralToggle;
              if (effectiveNote.isEmpty && !hasQuickActions) {
                return const SizedBox.shrink();
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (effectiveNote.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Semantics(
                      button: widget.onSaveExerciseNote != null,
                      label: 'Nota do exercício: $effectiveNote',
                      child: Material(
                        color: colors.background,
                        borderRadius: BorderRadius.circular(radius.small),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: widget.onSaveExerciseNote != null
                              ? () => _openNoteEditorSheet(effectiveNote)
                              : null,
                          child: Container(
                            width: double.infinity,
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius:
                                  BorderRadius.circular(radius.small),
                              border: Border.all(color: colors.borderSubtle),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  width: 3,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: colors.primary,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    effectiveNote,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.textTheme.bodySmall
                                        ?.copyWith(
                                          color: colors.textPrimary,
                                        ),
                                  ),
                                ),
                                if (widget.onSaveExerciseNote != null) ...[
                                  const SizedBox(width: 6),
                                  LiftrIcon(
                                    LiftrIconName.edit,
                                    size: 16,
                                    color: colors.textTertiary,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (hasQuickActions) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (widget.onOpenHistory != null)
                          _CardQuickChip(
                            label: 'Histórico',
                            icon: Icons.history_rounded,
                            onTap: widget.onOpenHistory!,
                          ),
                        if (widget.onSaveExerciseNote != null)
                          _CardQuickChip(
                            label:
                                effectiveNote.isEmpty ? 'Nota' : 'Editar nota',
                            icon: Icons.sticky_note_2_outlined,
                            onTap: () => _openNoteEditorSheet(effectiveNote),
                          ),
                        if (canGenerateAq)
                          _CardQuickChip(
                            label: 'Gerar AQ',
                            icon: Icons.local_fire_department_outlined,
                            onTap: () => _generateWarmupSets(defaultWeight),
                          ),
                        if (showUnilateralToggle)
                          _CardQuickChip(
                            label: isPerSide ? 'Por lado (×2)' : 'Carga total',
                            icon: Icons.sync_alt_rounded,
                            isActive: isPerSide,
                            onTap: () {
                              final next = !isPerSide;
                              ref
                                  .read(unilateralLoadProvider.notifier)
                                  .setPerSide(se.exerciseId, next);
                              if (mounted) {
                                context.showSnackBar(
                                  next
                                      ? 'Carga por lado ativada (volume ×2).'
                                      : 'Carga total ativada.',
                                );
                              }
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              );
            }(),
            if (!isTimed && widget.prBaseline != null) ...[
              () {
                final anySetIsPr = se.sets.any(
                  (s) =>
                      PersonalRecordService.evaluateSetPr(
                        exercise: se,
                        set: s,
                        baseline: widget.prBaseline,
                        isPerSide: isPerSide,
                      ) !=
                      null,
                );
                if (anySetIsPr) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Icon(
                          Icons.emoji_events_outlined,
                          size: 16,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Novo PR batido neste exercício!',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                final activeWeight = expandedSetNumber != null
                    ? (_draftBySetNumber[expandedSetNumber]?.weightKg ??
                        _resolveDefaultsForSet(
                          setNumber: expandedSetNumber,
                          defaultWeight: defaultWeight,
                        ).weightKg)
                    : defaultWeight;
                final hint = PersonalRecordService.computeGoalHint(
                  weightKg: activeWeight,
                  targetRepsMin: se.targetRepsMin,
                  targetRepsMax: se.targetRepsMax,
                  baseline: widget.prBaseline,
                );
                if (hint == null) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.emoji_events_outlined,
                        size: 15,
                        color: colors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          hint.message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.labelSmall?.copyWith(
                            color: colors.textSecondary,
                            fontWeight: FontWeight.w600,
                            fontFeatures: AppTypography.tabularFeatures,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }(),
            ],
            if (!isTimed &&
                [
                  for (var n = 1; n <= _totalRowsCount; n++)
                    if (_findLoggedSetForNumber(n) == null) n,
                ].isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (rec != null && rec.previousWorkingSets.isNotEmpty)
                    Semantics(
                      label: 'Repetir carga e repetições da última sessão',
                      button: true,
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          onTap: () => _repeatLastSession(rec),
                          customBorder: const StadiumBorder(),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            child: Center(
                              widthFactor: 1,
                              child: Ink(
                                padding: EdgeInsets.symmetric(
                                  horizontal: context.appSpacing.space12,
                                  vertical: context.appSpacing.space8,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.background,
                                  borderRadius: BorderRadius.circular(
                                    radius.full,
                                  ),
                                  border: Border.all(
                                    color: colors.borderSubtle,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    LiftrIcon(
                                      LiftrIconName.refresh,
                                      size: 15,
                                      color: colors.primary,
                                    ),
                                    AppSpacing.horizontalGap4,
                                    Flexible(
                                      child: Text(
                                        'Repetir última',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.textTheme.labelSmall
                                            ?.copyWith(
                                              color: colors.textPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (defaultWeight > 0 || se.sets.isNotEmpty)
                    Semantics(
                      label: 'Concluir séries restantes deste exercício',
                      button: true,
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          onTap: _isBulkCompleting
                              ? null
                              : () => _completeAllRemainingSets(
                                  defaultWeight: defaultWeight,
                                ),
                          customBorder: const StadiumBorder(),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            child: Center(
                              widthFactor: 1,
                              child: Ink(
                                padding: EdgeInsets.symmetric(
                                  horizontal: context.appSpacing.space12,
                                  vertical: context.appSpacing.space8,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.background,
                                  borderRadius: BorderRadius.circular(
                                    radius.full,
                                  ),
                                  border: Border.all(
                                    color: colors.primary.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_isBulkCompleting)
                                      SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: colors.primary,
                                        ),
                                      )
                                    else
                                      LiftrIcon(
                                        LiftrIconName.check,
                                        size: 15,
                                        color: colors.primary,
                                      ),
                                    AppSpacing.horizontalGap4,
                                    Flexible(
                                      child: Text(
                                        'Concluir restantes',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.textTheme.labelSmall
                                            ?.copyWith(
                                              color: colors.primary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),

            // Column Labels
            LayoutBuilder(
              builder: (context, constraints) {
                if (!isTimed &&
                    !hasCompactRow &&
                    constraints.maxWidth < (widget.showRir ? 520.0 : 448.0)) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: EdgeInsets.only(
                    left: context.appSpacing.space4,
                    right: context.appSpacing.space4,
                    bottom: context.appSpacing.space8,
                  ),
                  child: isTimed
                      ? Row(
                          children: [
                            SizedBox(
                              width: 34,
                              child: Semantics(
                                label: isCardio ? 'Bloco' : 'Série',
                                excludeSemantics: true,
                                child: Text(
                                  isCardio ? 'BL.' : 'SÉR.',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: colors.textTertiary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            AppSpacing.horizontalGap8,
                            Expanded(
                              child: Text(
                                isCardio ? 'TEMPO (MIN)' : 'TEMPO (S)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: context.textTheme.labelSmall?.copyWith(
                                  color: colors.textTertiary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            AppSpacing.horizontalGap8,
                            SizedBox(
                              width: 48,
                              child: Text(
                                'FEITO',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: context.textTheme.labelSmall?.copyWith(
                                  color: colors.textTertiary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            SizedBox(
                              width: 48,
                              child: Semantics(
                                label: 'Série',
                                excludeSemantics: true,
                                child: Text(
                                  'SÉR.',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: colors.textTertiary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            AppSpacing.horizontalGap8,
                            Expanded(
                              flex: 12,
                              child: Text(
                                isPerSide ? 'KG/LADO' : 'KG',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: context.textTheme.labelSmall?.copyWith(
                                  color: isPerSide
                                      ? colors.primary
                                      : colors.textTertiary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            AppSpacing.horizontalGap8,
                            Expanded(
                              flex: 10,
                              child: Text(
                                'REPS',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: context.textTheme.labelSmall?.copyWith(
                                  color: colors.textTertiary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (widget.showRir) ...[
                              AppSpacing.horizontalGap8,
                              SizedBox(
                                width: 52,
                                child: Text(
                                  'RIR',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: colors.textTertiary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                            AppSpacing.horizontalGap8,
                            SizedBox(
                              width: 48,
                              child: Text(
                                'FEITO',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: context.textTheme.labelSmall?.copyWith(
                                  color: colors.textTertiary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                );
              },
            ),

            // Set Rows (AQ warmups do not count as working set #1)
            ...() {
              var workingCounter = 0;
              return List.generate(_totalRowsCount, (idx) {
                final setNumber = idx + 1;
                final LoggedSet? logged = _findLoggedSetForNumber(setNumber);

                final resolvedDefaults = _resolveDefaultsForSet(
                  setNumber: setNumber,
                  defaultWeight: defaultWeight,
                );
                final hasRemainingUnlogged = [
                  for (var n = setNumber + 1; n <= _totalRowsCount; n++)
                    if (_findLoggedSetForNumber(n) == null) n,
                ].isNotEmpty;

                final initialType =
                    _extraRowTypes[setNumber] ??
                    (idx < se.prescribedSetTypes.length
                        ? se.prescribedSetTypes[idx]
                        : SetType.working);
                final effectiveType = logged?.setType ?? initialType;
                final isWarmupRow =
                    effectiveType == SetType.warmup ||
                    (logged?.isWarmup ?? false);
                final displaySetNumber =
                    isWarmupRow ? 0 : (++workingCounter);
                final isSetPr = logged != null &&
                    PersonalRecordService.evaluateSetPr(
                          exercise: se,
                          set: logged,
                          baseline: widget.prBaseline,
                          isPerSide: isPerSide,
                        ) !=
                        null;

                return KeyedSubtree(
                  key: _rowKeyForSet(setNumber),
                  child: LoggedSetRow(
                    key: ValueKey('set_${se.id}_$setNumber'),
                    setNumber: setNumber,
                    displaySetNumber: isWarmupRow ? null : displaySetNumber,
                    initialType: initialType,
                    loggedSet: logged,
                    defaultWeight: resolvedDefaults.weightKg,
                    defaultReps: resolvedDefaults.reps,
                    defaultDurationMinutes: se.targetRepsMin > 0
                        ? se.targetRepsMin
                        : 15,
                    defaultDurationSeconds: se.targetRepsMin > 0
                        ? se.targetRepsMin
                        : 45,
                    defaultRir: se.targetRir,
                    weightIncrement: widget.weightIncrement,
                    showRir: widget.showRir,
                    isCardio: isCardio,
                    isTimedIsometric: isTimedIsometric,
                    isPr: isSetPr,
                    showPlateCalculator: !isTimed && isBarbellLike,
                    isExpanded: isTimed || expandedSetNumber == setNumber,
                    syncToken: _syncToken,
                    focusNode: isTimed ? null : _focusNodeForSet(setNumber),
                    onRequestExpand: isTimed
                        ? null
                        : () => _expandSet(setNumber),
                    onRegisterRowGuard: isTimed
                        ? null
                        : (guard) {
                            if (guard == null) {
                              _rowGuards.remove(setNumber);
                            } else {
                              _rowGuards[setNumber] = guard;
                            }
                          },
                    onDiscardEdits: isTimed
                        ? null
                        : () {
                            if (_manuallyExpandedSetNumber == setNumber) {
                              setState(() => _manuallyExpandedSetNumber = null);
                            }
                          },
                    onApplyToRemaining: (!isTimed && hasRemainingUnlogged)
                        ? (w, r) => _applyToRemainingSets(setNumber, w, r)
                        : null,
                    onDraftChanged: isTimed
                        ? null
                        : (w, r) {
                            _draftBySetNumber[setNumber] = (
                              weightKg: w,
                              reps: r,
                            );
                          },
                    onSave:
                        ({
                          required double weightKg,
                          required int repsCompleted,
                          int? durationSeconds,
                          int? rirActual,
                          required SetType setType,
                          bool isFailure = false,
                          List<DropSetEntry> dropSets = const [],
                          String? existingSetId,
                        }) {
                          if (!isTimed && logged == null) {
                            _pendingCompletedSetForAutoFocus = setNumber;
                            if (_manuallyExpandedSetNumber == setNumber) {
                              setState(() => _manuallyExpandedSetNumber = null);
                            }
                          }
                          return widget.onLogSet(
                            sessionExerciseId: se.id,
                            setNumber: setNumber,
                            setType: setType,
                            weightKg: weightKg,
                            repsCompleted: repsCompleted,
                            durationSeconds: durationSeconds,
                            rirActual: rirActual,
                            restSeconds: isCardio ? 0 : se.targetRestSeconds,
                            isFailure: isFailure,
                            dropSets: dropSets,
                            existingSetId: existingSetId,
                          );
                        },
                    onDelete: logged != null && widget.onDeleteSet != null
                        ? () => widget.onDeleteSet!(logged.id)
                        : null,
                  ),
                );
              });
            }(),

            const SizedBox(height: 6),
            if (!isTimed) ...[
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'AQ',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'DROP',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'F',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'MYO',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Toque no nº para alternar ou segure para escolher',
                    style: context.textTheme.bodySmall?.copyWith(
                      color: colors.textTertiary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              AppSpacing.verticalGap8,
              Row(
                children: [
                  Expanded(
                    child: AppButton.text(
                      label: 'Adicionar série',
                      liftrIcon: LiftrIconName.plus,
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        setState(() {
                          _minRowCount = _totalRowsCount + 1;
                        });
                        widget.onAddExtraSet?.call();
                      },
                    ),
                  ),
                  Expanded(
                    child: AppButton.text(
                      label: 'Drop-set',
                      liftrIcon: LiftrIconName.plus,
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        setState(() {
                          final nextRow = _totalRowsCount + 1;
                          _minRowCount = nextRow;
                          _extraRowTypes[nextRow] = SetType.dropSet;
                          _manuallyExpandedSetNumber = nextRow;
                        });
                        widget.onAddExtraSet?.call();
                      },
                    ),
                  ),
                ],
              ),
            ] else ...[
              AppButton.text(
                label: isCardio
                    ? 'Adicionar bloco de cardio'
                    : 'Adicionar série',
                liftrIcon: LiftrIconName.plus,
                onPressed: () {
                  HapticFeedback.lightImpact();
                  setState(() {
                    _minRowCount = _totalRowsCount + 1;
                  });
                  widget.onAddExtraSet?.call();
                },
              ),
            ],
                ],
              ),
            ),
          ],
        ),
        if (hasSuperset)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 4,
            child: ColoredBox(color: ssColor),
          ),
        ],
        ),
      ),
    );
  }

  String _formatWeight(double w) {
    if (w == w.toInt()) return w.toInt().toString();
    return w.toStringAsFixed(1).replaceAll('.', ',');
  }
}

class _ExerciseNoteEditorBody extends StatefulWidget {
  const _ExerciseNoteEditorBody({required this.initialNote});

  final String initialNote;

  @override
  State<_ExerciseNoteEditorBody> createState() =>
      _ExerciseNoteEditorBodyState();
}

class _ExerciseNoteEditorBodyState extends State<_ExerciseNoteEditorBody> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppInput(
          label: 'Anotação fixa do exercício',
          hint: 'Ex: Banco furo 4, polia altura 12, pegada neutra...',
          controller: _controller,
          maxLines: 3,
          autofocus: true,
          keyboardType: TextInputType.multiline,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            if (widget.initialNote.isNotEmpty) ...[
              Expanded(
                child: AppButton.secondary(
                  label: 'Limpar',
                  onPressed: () => Navigator.pop(context, ''),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: AppButton.primary(
                label: 'Salvar',
                onPressed: () => Navigator.pop(context, _controller.text.trim()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SessionPlateauBanner extends StatefulWidget {
  const _SessionPlateauBanner({required this.insight});

  final ExercisePlateauInsight insight;

  @override
  State<_SessionPlateauBanner> createState() => _SessionPlateauBannerState();
}

class _SessionPlateauBannerState extends State<_SessionPlateauBanner> {
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();
    final insight = widget.insight;
    final colors = context.appColors;
    final radius = context.appRadius;
    final deloadText = insight.suggestedDeloadWeightKg > 0
        ? 'Deload sugerido: ${PlateauDeloadService.formatKg(insight.suggestedDeloadWeightKg)} kg (−12,5%)'
        : 'Considere semana de deload (−12,5%)';

    return Semantics(
      button: true,
      label:
          'Platô detectado em ${insight.exerciseName}. Toque para ver opções de deload',
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: colors.background,
          borderRadius: BorderRadius.circular(radius.small),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => showLiftrSheet<void>(
              context: context,
              title: 'Sugestão de deload',
              subtitle: insight.exerciseName,
              builder: (ctx) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    insight.reason,
                    style: ctx.textTheme.bodyMedium?.copyWith(
                      color: ctx.appColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final tip in insight.tips)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tip.title,
                            style: ctx.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            tip.subtitle,
                            style: ctx.textTheme.bodySmall?.copyWith(
                              color: ctx.appColors.textSecondary,
                              fontFeatures: AppTypography.tabularFeatures,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  AppButton.secondary(
                    label: 'Dispensar nesta sessão',
                    onPressed: () {
                      Navigator.pop(ctx);
                      if (mounted) setState(() => _dismissed = true);
                    },
                  ),
                ],
              ),
            ),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius.small),
                border: Border.all(
                  color: colors.danger.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.trending_flat_rounded,
                    size: 18,
                    color: colors.danger,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Platô detectado · $deloadText',
                      style: context.textTheme.labelSmall?.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppTypography.tabularFeatures,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Opções',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardQuickChip extends StatelessWidget {
  const _CardQuickChip({
    required this.label,
    required this.icon,
    required this.onTap,
    this.isActive = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    return Semantics(
      button: true,
      selected: isActive,
      label: label,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              widthFactor: 1,
              child: Ink(
                padding: EdgeInsets.symmetric(
                  horizontal: context.appSpacing.space12,
                  vertical: context.appSpacing.space8,
                ),
                decoration: BoxDecoration(
                  color: isActive
                      ? colors.primary.withValues(alpha: 0.14)
                      : colors.background,
                  borderRadius: BorderRadius.circular(radius.full),
                  border: Border.all(
                    color: isActive ? colors.primary : colors.borderSubtle,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 15,
                      color: isActive ? colors.primary : colors.textSecondary,
                    ),
                    AppSpacing.horizontalGap4,
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.labelSmall?.copyWith(
                          color: isActive ? colors.primary : colors.textPrimary,
                          fontWeight:
                              isActive ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
