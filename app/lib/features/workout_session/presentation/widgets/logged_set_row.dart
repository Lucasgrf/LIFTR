import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_motion.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/fitness_colors.dart';
import 'package:personal_fitness_os/core/utils/pt_br_number_utils.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/rest_timer_widget.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/set_row/logged_set_compact_row.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/set_row/logged_set_timed_row.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/set_row/plate_calculator_sheet.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/widgets/set_row/tactile_stepper.dart';

typedef LoggedSetRowGuard = ({
  bool Function({bool deferSetState}) prepareForCollapse,
  bool Function() hasInvalidUnsavedEdit,
  VoidCallback showValidationErrors,
  VoidCallback discardEdits,
});

class LoggedSetRow extends StatefulWidget {
  const LoggedSetRow({
    super.key,
    required this.setNumber,
    this.displaySetNumber,
    this.initialType = SetType.working,
    this.loggedSet,
    this.defaultWeight = 0.0,
    this.defaultReps = 10,
    this.defaultDurationMinutes = 15,
    this.defaultDurationSeconds = 45,
    this.defaultRir = 2,
    this.weightIncrement = 2.5,
    this.showRir = true,
    this.isCardio = false,
    this.isTimedIsometric = false,
    this.isPr = false,
    this.showPlateCalculator = false,
    this.isExpanded = true,
    this.syncToken = 0,
    required this.onSave,
    this.onDelete,
    this.onToggleWarmup,
    this.onApplyToRemaining,
    this.onDraftChanged,
    this.onRequestExpand,
    this.onRegisterRowGuard,
    this.onDiscardEdits,
    this.focusNode,
  });

  final int setNumber;
  final int? displaySetNumber;
  final SetType initialType;
  final LoggedSet? loggedSet;
  final double defaultWeight;
  final int defaultReps;
  final int defaultDurationMinutes;
  final int defaultDurationSeconds;
  final int defaultRir;
  final double weightIncrement;
  final bool showRir;
  final bool isCardio;
  final bool isTimedIsometric;
  final bool isPr;
  final bool showPlateCalculator;
  final bool isExpanded;
  final int syncToken;
  final Future<void> Function({
    required double weightKg,
    required int repsCompleted,
    int? durationSeconds,
    int? rirActual,
    required SetType setType,
    bool isFailure,
    List<DropSetEntry> dropSets,
    String? existingSetId,
  }) onSave;
  final VoidCallback? onDelete;
  final VoidCallback? onToggleWarmup;
  final void Function(double weightKg, int repsCompleted)? onApplyToRemaining;
  final void Function(double weightKg, int repsCompleted)? onDraftChanged;
  final VoidCallback? onRequestExpand;
  final void Function(LoggedSetRowGuard? guard)? onRegisterRowGuard;
  final VoidCallback? onDiscardEdits;
  final FocusNode? focusNode;

  @override
  State<LoggedSetRow> createState() => _LoggedSetRowState();
}

class _LoggedSetRowState extends State<LoggedSetRow> {
  late double _weight;
  late int _reps;
  late int _durationMinutes;
  late int _durationSeconds;
  late int? _rir;
  late SetType _setType;
  bool _isFailure = false;
  List<DropSetEntry> _dropSets = <DropSetEntry>[];
  bool _userEditedWeight = false;
  bool _userEditedReps = false;
  bool _weightCleared = false;
  bool _repsCleared = false;
  String? _weightError;
  String? _repsError;
  bool _collapseHandledByGuard = false;
  bool _isSaving = false;

  bool get _isCompleted => widget.loggedSet != null;
  bool get _isTimedMode => widget.isCardio || widget.isTimedIsometric;
  int get _effectiveDisplayNumber => widget.displaySetNumber ?? widget.setNumber;
  String get _effectiveSetLabel => _setType == SetType.warmup
      ? 'Aquecimento'
      : _isFailure
          ? 'Série $_effectiveDisplayNumber (Falha)'
          : _setType == SetType.myoRep
              ? 'Série $_effectiveDisplayNumber (Myo-Reps)'
              : 'Série $_effectiveDisplayNumber';

  bool get _hasUnsavedEdits {
    final logged = widget.loggedSet;
    if (logged == null) return false;
    if (widget.isCardio) {
      return _durationMinutes != _resolveDurationMinutes();
    }
    if (widget.isTimedIsometric) {
      return _durationSeconds != _resolveDurationSeconds();
    }
    return _weightCleared ||
        _repsCleared ||
        _weight != logged.weightKg ||
        _reps != logged.repsCompleted ||
        _setType != logged.setType ||
        _isFailure != logged.isFailure ||
        !listEquals(_dropSets, logged.dropSets);
  }

  int _resolveDurationMinutes() {
    final logged = widget.loggedSet;
    if (logged != null) {
      if (logged.durationMinutes > 0) return logged.durationMinutes;
      if (logged.repsCompleted > 0) return logged.repsCompleted;
    }
    return widget.defaultDurationMinutes > 0
        ? widget.defaultDurationMinutes
        : 15;
  }

  int _resolveDurationSeconds() {
    final logged = widget.loggedSet;
    if (logged != null) {
      if (logged.durationSeconds != null && logged.durationSeconds! > 0) {
        return logged.durationSeconds!;
      }
      if (logged.repsCompleted > 0) return logged.repsCompleted;
    }
    return widget.defaultDurationSeconds > 0
        ? widget.defaultDurationSeconds
        : 45;
  }

  @override
  void initState() {
    super.initState();
    _weight = widget.loggedSet?.weightKg ?? widget.defaultWeight;
    _reps = widget.loggedSet?.repsCompleted ?? widget.defaultReps;
    _durationMinutes = _resolveDurationMinutes();
    _durationSeconds = _resolveDurationSeconds();
    _rir = widget.loggedSet?.rirActual ?? widget.defaultRir;
    _setType = widget.loggedSet?.setType ?? widget.initialType;
    _isFailure = widget.loggedSet?.isFailure ?? false;
    final existingDrops = widget.loggedSet?.dropSets;
    if (existingDrops != null && existingDrops.isNotEmpty) {
      _dropSets = List<DropSetEntry>.from(existingDrops);
    } else if (_setType == SetType.dropSet) {
      _dropSets = [_createSuggestedDrop(baseWeight: _weight, currentDrops: const [])];
    } else {
      _dropSets = <DropSetEntry>[];
    }
    widget.onRegisterRowGuard?.call(_buildRowGuard());
  }

  @override
  void dispose() {
    widget.onRegisterRowGuard?.call(null);
    super.dispose();
  }

  LoggedSetRowGuard _buildRowGuard() => (
        prepareForCollapse: _handleBeforeCollapse,
        hasInvalidUnsavedEdit: _hasInvalidUnsavedEdit,
        showValidationErrors: _showValidationErrors,
        discardEdits: _discardEdits,
      );

  bool _hasInvalidUnsavedEdit() {
    if (_isTimedMode || !_hasUnsavedEdits) return false;
    final validation = _validateStrengthInputs();
    return validation.weightError != null || validation.repsError != null;
  }

  void _showValidationErrors() {
    if (!mounted) return;
    final validation = _validateStrengthInputs();
    setState(() {
      _weightError = validation.weightError;
      _repsError = validation.repsError;
    });
  }

  void _discardEdits({bool notifyParent = false}) {
    final logged = widget.loggedSet;
    if (logged == null || !mounted) return;
    setState(() {
      _weight = logged.weightKg;
      _reps = logged.repsCompleted;
      _durationMinutes = _resolveDurationMinutes();
      _rir = logged.rirActual ?? widget.defaultRir;
      _setType = logged.setType;
      _isFailure = logged.isFailure;
      _dropSets = List<DropSetEntry>.from(logged.dropSets);
      _userEditedWeight = false;
      _userEditedReps = false;
      _weightCleared = false;
      _repsCleared = false;
      _weightError = null;
      _repsError = null;
      _collapseHandledByGuard = false;
    });
    if (notifyParent) {
      widget.onDiscardEdits?.call();
    }
  }

  ({String? weightError, String? repsError}) _validateStrengthInputs() {
    final String? weightError;
    if (_weightCleared) {
      weightError = 'Informe a carga.';
    } else if (_weight < 0 || _weight > 1000) {
      weightError = 'Informe uma carga entre 0 e 1000 kg.';
    } else {
      weightError = null;
    }
    final String? repsError;
    if (_repsCleared || _reps <= 0) {
      repsError = 'Informe as repetições (mín. 1).';
    } else if (_setType == SetType.dropSet &&
        _dropSets.where((d) => d.repsCompleted > 0).isEmpty) {
      repsError = 'Informe as repetições do drop-set.';
    } else {
      repsError = null;
    }
    return (weightError: weightError, repsError: repsError);
  }

  bool _handleBeforeCollapse({bool deferSetState = false}) {
    if (_isTimedMode || !_hasUnsavedEdits || _isSaving) return true;
    final validation = _validateStrengthInputs();
    if (validation.weightError != null || validation.repsError != null) {
      void applyErrors() {
        if (!mounted) return;
        setState(() {
          _weightError = validation.weightError;
          _repsError = validation.repsError;
        });
      }

      if (deferSetState) {
        WidgetsBinding.instance.addPostFrameCallback((_) => applyErrors());
      } else {
        applyErrors();
      }
      return false;
    }

    if (_weightError != null || _repsError != null) {
      void clearErrors() {
        if (!mounted) return;
        setState(() {
          _weightError = null;
          _repsError = null;
        });
      }

      if (deferSetState) {
        WidgetsBinding.instance.addPostFrameCallback((_) => clearErrors());
      } else {
        clearErrors();
      }
    }

    _collapseHandledByGuard = true;
    Future.microtask(() {
      if (mounted && _hasUnsavedEdits && !_isSaving) {
        _handleSave();
      }
    });
    return true;
  }

  @override
  void didUpdateWidget(covariant LoggedSetRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onRegisterRowGuard != widget.onRegisterRowGuard) {
      oldWidget.onRegisterRowGuard?.call(null);
      widget.onRegisterRowGuard?.call(_buildRowGuard());
    }
    if (widget.isExpanded && !oldWidget.isExpanded) {
      _collapseHandledByGuard = false;
    }
    if (oldWidget.loggedSet != widget.loggedSet && widget.loggedSet != null) {
      _weight = widget.loggedSet!.weightKg;
      _reps = widget.loggedSet!.repsCompleted;
      _durationMinutes = _resolveDurationMinutes();
      _durationSeconds = _resolveDurationSeconds();
      _rir = widget.loggedSet!.rirActual ?? widget.defaultRir;
      _setType = widget.loggedSet!.setType;
      _isFailure = widget.loggedSet!.isFailure;
      _dropSets = List<DropSetEntry>.from(widget.loggedSet!.dropSets);
      _userEditedWeight = false;
      _userEditedReps = false;
      _weightCleared = false;
      _repsCleared = false;
      _weightError = null;
      _repsError = null;
      _collapseHandledByGuard = false;
    } else if (widget.loggedSet == null) {
      final forceSync = oldWidget.syncToken != widget.syncToken;
      if (forceSync) {
        _userEditedWeight = false;
        _userEditedReps = false;
        _weightCleared = false;
        _repsCleared = false;
        _weightError = null;
        _repsError = null;
      }
      if (oldWidget.initialType != widget.initialType) {
        _setType = widget.initialType;
        if (_setType == SetType.dropSet && _dropSets.isEmpty) {
          _dropSets = [_createSuggestedDrop(baseWeight: _weight)];
        }
      }
      if (!_userEditedWeight &&
          (forceSync || oldWidget.defaultWeight != widget.defaultWeight)) {
        _weight = widget.defaultWeight;
        if (_setType == SetType.dropSet &&
            _dropSets.length == 1 &&
            _dropSets.first.weightKg == 0 &&
            _weight > 0) {
          _dropSets = [_createSuggestedDrop(baseWeight: _weight, currentDrops: const [])];
        }
      }
      if (!_userEditedReps &&
          (forceSync || oldWidget.defaultReps != widget.defaultReps)) {
        _reps = widget.defaultReps;
      }
    }

    if (oldWidget.isExpanded && !widget.isExpanded) {
      final alreadyHandled = _collapseHandledByGuard;
      _collapseHandledByGuard = false;
      if (!alreadyHandled &&
          !_isTimedMode &&
          _hasUnsavedEdits &&
          !_isSaving) {
        final validation = _validateStrengthInputs();
        if (validation.weightError != null || validation.repsError != null) {
          _weightError = validation.weightError;
          _repsError = validation.repsError;
        } else {
          Future.microtask(() {
            if (mounted &&
                !widget.isExpanded &&
                _hasUnsavedEdits &&
                !_isSaving) {
              _handleSave();
            }
          });
        }
      }
    }
  }

  DropSetEntry _createSuggestedDrop({
    double? baseWeight,
    List<DropSetEntry>? currentDrops,
  }) {
    final dropsList = currentDrops ?? _dropSets;
    final sourceWeight = baseWeight ??
        (dropsList.isNotEmpty ? dropsList.last.weightKg : _weight);
    final inc = widget.weightIncrement > 0 ? widget.weightIncrement : 2.5;
    final reduced = sourceWeight > 0
        ? ((sourceWeight * 0.75) / inc).round() * inc
        : 0.0;
    return DropSetEntry(
      weightKg: reduced.clamp(0.0, 999.0),
      repsCompleted: 3,
    );
  }

  String _formatWeight(double w) {
    if (w == w.toInt()) return w.toInt().toString();
    return w.toStringAsFixed(1);
  }

  void _stepWeight(double delta) {
    HapticFeedback.selectionClick();
    setState(() {
      _userEditedWeight = true;
      _weightCleared = false;
      _weightError = null;
      _weight = (_weight + delta).clamp(0.0, 999.0);
    });
    widget.onDraftChanged?.call(_weight, _reps);
  }

  void _stepReps(int delta) {
    HapticFeedback.selectionClick();
    setState(() {
      _userEditedReps = true;
      _repsCleared = false;
      _reps = (_reps + delta).clamp(0, 999);
      if (_reps > 0) {
        _repsError = null;
      }
    });
    widget.onDraftChanged?.call(_weight, _reps);
  }

  void _stepTimedDurationSeconds(int deltaSeconds) {
    HapticFeedback.selectionClick();
    setState(() {
      if (widget.isCardio) {
        final deltaMin = (deltaSeconds / 60).round();
        _durationMinutes =
            (_durationMinutes +
                    (deltaMin == 0 ? (deltaSeconds > 0 ? 1 : -1) : deltaMin))
                .clamp(1, 300);
      } else {
        _durationSeconds = (_durationSeconds + deltaSeconds).clamp(5, 3600);
      }
    });
  }

  void _cycleSetType() {
    HapticFeedback.selectionClick();
    setState(() {
      switch (_setType) {
        case SetType.working:
          if (_isFailure) {
            _isFailure = false;
            _setType = SetType.myoRep;
          } else {
            _setType = SetType.warmup;
          }
          break;
        case SetType.warmup:
          _isFailure = false;
          _setType = SetType.dropSet;
          if (_dropSets.isEmpty) {
            _dropSets = [_createSuggestedDrop(baseWeight: _weight, currentDrops: const [])];
          }
          break;
        case SetType.dropSet:
          _setType = SetType.working;
          _isFailure = true;
          _rir = 0;
          _dropSets = [];
          break;
        case SetType.mobility:
        case SetType.rampUp:
        case SetType.myoRep:
          _isFailure = false;
          _setType = SetType.working;
          _dropSets = [];
          break;
      }
    });
    widget.onToggleWarmup?.call();
  }

  void _selectSetType(SetType nextType, {bool isFailure = false}) {
    HapticFeedback.selectionClick();
    setState(() {
      _setType = nextType;
      _isFailure = isFailure;
      if (isFailure) {
        _rir = 0;
      }
      if (nextType == SetType.dropSet) {
        if (_dropSets.isEmpty) {
          _dropSets = [_createSuggestedDrop(baseWeight: _weight, currentDrops: const [])];
        }
      } else {
        _dropSets = [];
      }
    });
    widget.onToggleWarmup?.call();
  }

  Future<void> _showSetTypePicker() async {
    final colors = context.appColors;
    final chosen = await showLiftrSheet<({SetType type, bool isFailure})>(
      context: context,
      title: _setType == SetType.warmup
          ? 'Tipo da série (AQ)'
          : 'Tipo da série $_effectiveDisplayNumber',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Série válida'),
            subtitle: const Text('Conta para progressão e volume'),
            trailing: _setType == SetType.working && !_isFailure
                ? LiftrIcon(LiftrIconName.check, color: colors.primary)
                : null,
            onTap: () => Navigator.pop(
              ctx,
              (type: SetType.working, isFailure: false),
            ),
          ),
          Divider(height: 1, color: colors.divider),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Aquecimento (AQ)'),
            subtitle: const Text('Não entra na progressão nem no volume'),
            trailing: _setType == SetType.warmup
                ? LiftrIcon(LiftrIconName.check, color: colors.primary)
                : null,
            onTap: () => Navigator.pop(
              ctx,
              (type: SetType.warmup, isFailure: false),
            ),
          ),
          Divider(height: 1, color: colors.divider),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Drop-set (DROP)'),
            subtitle: const Text('Redução de carga imediata após a série'),
            trailing: _setType == SetType.dropSet
                ? LiftrIcon(LiftrIconName.check, color: colors.primary)
                : null,
            onTap: () => Navigator.pop(
              ctx,
              (type: SetType.dropSet, isFailure: false),
            ),
          ),
          Divider(height: 1, color: colors.divider),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Falha (F)'),
            subtitle: const Text('Série levada até a falha concêntrica (RIR 0)'),
            trailing: _setType == SetType.working && _isFailure
                ? LiftrIcon(LiftrIconName.check, color: colors.danger)
                : null,
            onTap: () => Navigator.pop(
              ctx,
              (type: SetType.working, isFailure: true),
            ),
          ),
          Divider(height: 1, color: colors.divider),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Myo-Reps / Rest-Pause (MYO)'),
            subtitle: const Text('Mini-séries curtas com pausas de 10–20s'),
            trailing: _setType == SetType.myoRep
                ? LiftrIcon(LiftrIconName.check, color: colors.primary)
                : null,
            onTap: () => Navigator.pop(
              ctx,
              (type: SetType.myoRep, isFailure: false),
            ),
          ),
        ],
      ),
    );
    if (chosen != null && mounted) {
      _selectSetType(chosen.type, isFailure: chosen.isFailure);
    }
  }

  void _stepDropWeight(int index, double delta) {
    HapticFeedback.selectionClick();
    setState(() {
      final current = _dropSets[index];
      _dropSets[index] = current.copyWith(
        weightKg: (current.weightKg + delta).clamp(0.0, 999.0),
      );
    });
  }

  void _stepDropReps(int index, int delta) {
    HapticFeedback.selectionClick();
    setState(() {
      final current = _dropSets[index];
      _dropSets[index] = current.copyWith(
        repsCompleted: (current.repsCompleted + delta).clamp(1, 999),
      );
    });
  }

  void _addAnotherDrop() {
    HapticFeedback.lightImpact();
    setState(() {
      _setType = SetType.dropSet;
      _dropSets.add(_createSuggestedDrop());
    });
  }

  void _removeDrop(int index) {
    HapticFeedback.selectionClick();
    setState(() {
      _dropSets.removeAt(index);
      if (_dropSets.isEmpty) {
        _setType = SetType.working;
      }
    });
  }

  Future<void> _editNumericDialog({
    required String title,
    required String initialValue,
    required bool decimal,
    required ValueChanged<String> onConfirm,
    List<int>? quickRepsOptions,
    List<double>? quickWeightDeltas,
    ValueChanged<double>? onOpenPlateCalculator,
  }) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => NumericEditDialog(
        title: title,
        initialValue: initialValue,
        decimal: decimal,
        quickRepsOptions: quickRepsOptions,
        quickWeightDeltas: quickWeightDeltas,
        formatWeight: _formatWeight,
        minValue: decimal ? 0.0 : null,
        maxValue: decimal ? 1000.0 : null,
        rangeErrorMessage:
            decimal ? 'Informe uma carga entre 0 e 1000 kg' : null,
        onOpenPlateCalculator: onOpenPlateCalculator,
      ),
    );
    if (result != null) {
      onConfirm(result);
    }
  }

  Future<void> _handleCheckPressed() async {
    if (_isSaving) return;
    if (_isCompleted && !_hasUnsavedEdits && widget.onDelete != null) {
      HapticFeedback.lightImpact();
      widget.onDelete!();
      return;
    }
    await _handleSave();
  }

  Future<void> _handleSave({int? overrideDurationSeconds}) async {
    if (widget.isCardio) {
      final totalSeconds = overrideDurationSeconds ?? (_durationMinutes * 60);
      if (totalSeconds <= 0) {
        context.showSnackBar(
          'Informe o tempo do cardio em minutos.',
          isError: true,
        );
        return;
      }
      HapticFeedback.mediumImpact();
      setState(() => _isSaving = true);
      try {
        await widget.onSave(
          weightKg: 0.0,
          repsCompleted: 0,
          durationSeconds: totalSeconds,
          rirActual: null,
          setType: SetType.working,
          dropSets: const <DropSetEntry>[],
          existingSetId: widget.loggedSet?.id,
        );
      } finally {
        if (mounted) setState(() => _isSaving = false);
      }
      return;
    }

    if (widget.isTimedIsometric) {
      final totalSeconds = overrideDurationSeconds ?? _durationSeconds;
      if (totalSeconds <= 0) {
        context.showSnackBar(
          'Informe o tempo da série em segundos.',
          isError: true,
        );
        return;
      }
      HapticFeedback.mediumImpact();
      setState(() {
        _durationSeconds = totalSeconds;
        _isSaving = true;
      });
      try {
        await widget.onSave(
          weightKg: _weight,
          repsCompleted: 0,
          durationSeconds: totalSeconds,
          rirActual: null,
          setType: _setType,
          dropSets: const <DropSetEntry>[],
          existingSetId: widget.loggedSet?.id,
        );
      } finally {
        if (mounted) setState(() => _isSaving = false);
      }
      return;
    }

    final validation = _validateStrengthInputs();
    if (validation.weightError != null || validation.repsError != null) {
      setState(() {
        _weightError = validation.weightError;
        _repsError = validation.repsError;
      });
      return;
    }

    final validDrops = _setType == SetType.dropSet
        ? _dropSets.where((d) => d.repsCompleted > 0).toList()
        : const <DropSetEntry>[];

    HapticFeedback.mediumImpact();
    setState(() {
      _weightError = null;
      _repsError = null;
      _isSaving = true;
    });
    try {
      await widget.onSave(
        weightKg: _weight,
        repsCompleted: _reps,
        rirActual: _isFailure
            ? 0
            : (widget.showRir ? _rir : widget.loggedSet?.rirActual),
        setType: _setType,
        isFailure: _isFailure && _setType != SetType.warmup,
        dropSets: List<DropSetEntry>.unmodifiable(validDrops),
        existingSetId: widget.loggedSet?.id,
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  ({String label, Color bg, Color fg, Color? border}) _badgeAppearance(
    BuildContext context,
  ) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isActive = widget.isExpanded;

    final String label;
    final Color bg;
    final Color fg;
    Color? border;

    switch (_setType) {
      case SetType.mobility:
        label = 'MOB';
        bg = isActive ? colors.textPrimary : colors.surfaceSubtle;
        fg = isActive ? colors.background : colors.textSecondary;
        border = isActive ? null : colors.borderSubtle;
        break;
      case SetType.warmup:
        label = 'AQ';
        bg = isActive ? colors.textPrimary : colors.surfaceSubtle;
        fg = isActive ? colors.background : colors.textSecondary;
        border = isActive ? null : colors.borderInteractive;
        break;
      case SetType.rampUp:
        label = 'REC';
        bg = isActive ? colors.textPrimary : colors.surfaceSubtle;
        fg = isActive ? colors.background : colors.textSecondary;
        border = isActive ? null : colors.borderSubtle;
        break;
      case SetType.dropSet:
        label = 'DROP';
        bg = isActive
            ? colors.primary
            : colors.primary.withValues(alpha: isDark ? 0.22 : 0.14);
        fg = isActive ? colors.onPrimary : colors.primary;
        border = isActive ? null : colors.primary.withValues(alpha: 0.45);
        break;
      case SetType.myoRep:
        label = 'MYO';
        bg = isActive
            ? colors.primary
            : colors.primary.withValues(alpha: isDark ? 0.22 : 0.14);
        fg = isActive ? colors.onPrimary : colors.primary;
        border = isActive ? null : colors.primary.withValues(alpha: 0.45);
        break;
      case SetType.working:
        if (_isFailure) {
          label = 'F';
          bg = isActive
              ? colors.danger
              : colors.danger.withValues(alpha: isDark ? 0.24 : 0.14);
          fg = isActive ? colors.background : colors.danger;
          border = isActive ? null : colors.danger.withValues(alpha: 0.45);
          break;
        }
        label = '$_effectiveDisplayNumber';
        if (isActive && !_isCompleted) {
          bg = colors.textPrimary;
          fg = colors.background;
          border = null;
        } else if (_isCompleted) {
          bg = colors.primary.withValues(alpha: isDark ? 0.24 : 0.14);
          fg = colors.primary;
          border = colors.primary.withValues(alpha: 0.4);
        } else {
          bg = Colors.transparent;
          fg = colors.textSecondary;
          border = colors.borderSubtle;
        }
        break;
    }

    return (label: label, bg: bg, fg: fg, border: border);
  }

  Widget _buildBadgeBox(BuildContext context) {
    final radius = context.appRadius;
    final appearance = _badgeAppearance(context);
    return SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: Container(
          width: 34,
          height: 34,
          padding: EdgeInsets.symmetric(horizontal: context.appSpacing.space4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: appearance.bg,
            borderRadius: BorderRadius.circular(radius.small),
            border: appearance.border != null
                ? Border.all(color: appearance.border!)
                : null,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              appearance.label,
              maxLines: 1,
              style: context.textTheme.labelMedium?.copyWith(
                color: appearance.fg,
                fontWeight: FontWeight.w700,
                fontFeatures: AppTypography.tabularFeatures,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBadge(BuildContext context) {
    final radius = context.appRadius;

    return Semantics(
      label: _setType == SetType.warmup
          ? 'Série de aquecimento. Toque para alternar tipo'
          : _setType == SetType.dropSet
              ? 'Série drop-set. Toque para alternar tipo'
              : _setType == SetType.myoRep
                  ? 'Série myo-reps. Toque para alternar tipo'
                  : _isFailure
                      ? 'Série até a falha. Toque para alternar tipo'
                      : 'Série $_effectiveDisplayNumber. Toque para alternar tipo ou segure para mais opções',
      button: true,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: _cycleSetType,
          onLongPress: _showSetTypePicker,
          borderRadius: BorderRadius.circular(radius.small),
          child: _buildBadgeBox(context),
        ),
      ),
    );
  }

  Widget _buildCompletedActionsStrip(BuildContext context) {
    final colors = context.appColors;
    final fitnessColors = context.fitnessColors;
    final radius = context.appRadius;

    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 38),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!_isTimedMode && _setType != SetType.dropSet)
              Semantics(
                label: 'Adicionar drop-set na $_effectiveSetLabel',
                button: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: () => _selectSetType(SetType.dropSet),
                    borderRadius: BorderRadius.circular(radius.small),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      child: Center(
                        widthFactor: 1,
                        child: Ink(
                          padding: EdgeInsets.symmetric(
                            horizontal: context.appSpacing.space8,
                            vertical: context.appSpacing.space8,
                          ),
                          decoration: BoxDecoration(
                            color: fitnessColors.dropSetTag.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(radius.small),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              LiftrIcon(
                                LiftrIconName.plus,
                                size: 14,
                                color: fitnessColors.dropSetTag,
                              ),
                              AppSpacing.horizontalGap4,
                              Flexible(
                                child: Text(
                                  '+ Drop-set',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: fitnessColors.dropSetTag,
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
            if (_hasUnsavedEdits)
              Semantics(
                label: 'Salvar alteração na série ${widget.setNumber}',
                button: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: _isSaving ? null : _handleSave,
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
                            color: colors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(radius.full),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              LiftrIcon(
                                LiftrIconName.check,
                                size: 14,
                                color: colors.primary,
                              ),
                              AppSpacing.horizontalGap4,
                              Flexible(
                                child: Text(
                                  'Salvar alteração',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textTheme.labelSmall?.copyWith(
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
            if (!_isTimedMode && widget.onApplyToRemaining != null)
              Semantics(
                label: 'Aplicar carga e repetições às séries restantes',
                button: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: _isSaving
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            widget.onApplyToRemaining!(_weight, _reps);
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
                            color: colors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(radius.full),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              LiftrIcon(
                                LiftrIconName.copy,
                                size: 14,
                                color: colors.primary,
                              ),
                              AppSpacing.horizontalGap4,
                              Flexible(
                                child: Text(
                                  'Aplicar às restantes',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: colors.primary,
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
            if (widget.onDelete != null)
              Semantics(
                label: 'Desfazer série ${widget.setNumber}',
                button: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: _isSaving
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            widget.onDelete!();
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
                            color: colors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(radius.full),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              LiftrIcon(
                                LiftrIconName.refresh,
                                size: 14,
                                color: colors.textSecondary,
                              ),
                              AppSpacing.horizontalGap4,
                              Flexible(
                                child: Text(
                                  'Desfazer',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: colors.textSecondary,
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
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final fitnessColors = context.fitnessColors;
    final radius = context.appRadius;
    final isDone = _isCompleted;
    final hasPendingEdit = isDone && _hasUnsavedEdits;

    if (_isTimedMode) {
      final currentSeconds = widget.isCardio
          ? _durationMinutes * 60
          : _durationSeconds;
      final targetSeconds = widget.isCardio
          ? (widget.defaultDurationMinutes > 0
                ? widget.defaultDurationMinutes * 60
                : 900)
          : (widget.defaultDurationSeconds > 0
                ? widget.defaultDurationSeconds
                : 45);
      return LoggedSetTimedRow(
        setNumber: _effectiveDisplayNumber,
        isCardio: widget.isCardio,
        isDone: isDone,
        hasPendingEdit: hasPendingEdit,
        isSaving: _isSaving,
        durationSeconds: currentSeconds,
        targetSeconds: targetSeconds,
        weightKg: _weight,
        onDurationChanged: (elapsedSeconds) {
          setState(() {
            if (widget.isCardio) {
              _durationMinutes = ((elapsedSeconds + 59) ~/ 60).clamp(1, 300);
            } else {
              _durationSeconds = elapsedSeconds.clamp(1, 3600);
            }
          });
        },
        onStepDuration: _stepTimedDurationSeconds,
        onEditDurationDialog: () => _editNumericDialog(
          title: widget.isCardio
              ? 'Tempo de cardio (min)'
              : 'Tempo da série (segundos)',
          initialValue: widget.isCardio
              ? '$_durationMinutes'
              : '$_durationSeconds',
          decimal: false,
          quickRepsOptions: widget.isCardio
              ? const [10, 15, 20, 30, 45]
              : const [20, 30, 45, 60, 90],
          onConfirm: (val) {
            final parsed = int.tryParse(val.trim());
            if (parsed != null && parsed > 0) {
              setState(() {
                if (widget.isCardio) {
                  _durationMinutes = parsed.clamp(1, 300);
                } else {
                  _durationSeconds = parsed.clamp(1, 3600);
                }
              });
            }
          },
        ),
        onCheckPressed: _handleCheckPressed,
        onCompleteWithDuration: (finalSeconds) {
          _handleSave(overrideDurationSeconds: finalSeconds);
        },
        onLongPressCheck: isDone ? widget.onDelete : null,
        completedActionsStrip:
            isDone ? _buildCompletedActionsStrip(context) : null,
      );
    }

    final isDropSet = _setType == SetType.dropSet;

    final weightStepper = TactileStepper(
      valueText: _weightCleared ? '—' : _formatWeight(_weight),
      unitLabel: _weightCleared ? null : 'kg',
      isPenInk: _isCompleted || _userEditedWeight,
      hasError: _weightError != null,
      valueLabel: _weightCleared
          ? 'Editar carga: vazia'
          : 'Editar carga: ${_formatWeight(_weight)} kg',
      decrementLabel: 'Diminuir carga',
      incrementLabel: 'Aumentar carga',
      onDecrement: () => _stepWeight(-widget.weightIncrement),
      onIncrement: () => _stepWeight(widget.weightIncrement),
      onTapValue: () => _editNumericDialog(
        title: 'Carga (kg)',
        initialValue: _weightCleared ? '' : _formatWeight(_weight),
        decimal: true,
        quickWeightDeltas: const [-5.0, -2.5, 2.5, 5.0],
        onOpenPlateCalculator: widget.showPlateCalculator
            ? (weight) => showPlateCalculatorSheet(
                context,
                targetWeightKg: weight,
              )
            : null,
        onConfirm: (val) {
          final trimmed = val.trim();
          if (trimmed.isEmpty) {
            setState(() {
              _userEditedWeight = true;
              _weightCleared = true;
              _weightError = null;
            });
            return;
          }
          final parsed = parsePtBrDouble(trimmed);
          if (parsed != null && parsed >= 0 && parsed <= 1000) {
            setState(() {
              _userEditedWeight = true;
              _weightCleared = false;
              _weightError = null;
              _weight = parsed;
            });
            widget.onDraftChanged?.call(_weight, _reps);
          }
        },
      ),
    );

    final repsStepper = TactileStepper(
      valueText: _repsCleared ? '—' : '$_reps',
      unitLabel: _repsCleared ? null : 'reps',
      isPenInk: _isCompleted || _userEditedReps,
      hasError: _repsError != null,
      valueLabel: _repsCleared
          ? 'Editar repetições: vazia'
          : 'Editar repetições: $_reps reps',
      decrementLabel: 'Diminuir repetições',
      incrementLabel: 'Aumentar repetições',
      onDecrement: () => _stepReps(-1),
      onIncrement: () => _stepReps(1),
      onTapValue: () => _editNumericDialog(
        title: 'Repetições',
        initialValue: _repsCleared ? '' : '$_reps',
        decimal: false,
        quickRepsOptions: const [6, 8, 10, 12, 15],
        onConfirm: (val) {
          final trimmed = val.trim();
          if (trimmed.isEmpty) {
            setState(() {
              _userEditedReps = true;
              _repsCleared = true;
              _repsError = null;
            });
            return;
          }
          final parsed = int.tryParse(trimmed);
          if (parsed != null && parsed >= 0) {
            setState(() {
              _userEditedReps = true;
              _repsCleared = false;
              _reps = parsed.clamp(0, 999);
              if (_reps > 0) {
                _repsError = null;
              }
            });
            widget.onDraftChanged?.call(_weight, _reps);
          }
        },
      ),
    );

    final rirSelector = Container(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      padding: EdgeInsets.symmetric(horizontal: context.appSpacing.space8),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(radius.small),
      ),
      alignment: Alignment.center,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          value: _rir,
          isDense: true,
          dropdownColor: colors.surfaceElevated,
          style: context.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
            fontFeatures: AppTypography.tabularFeatures,
          ),
          items: [0, 1, 2, 3, 4].map((val) {
            return DropdownMenuItem<int?>(
              value: val,
              child: Text('RIR $val'),
            );
          }).toList(),
          onChanged: (v) => setState(() => _rir = v),
        ),
      ),
    );

    final checkButton = Semantics(
      label: hasPendingEdit
          ? 'Atualizar série ${widget.setNumber}'
          : isDone
              ? 'Desfazer série ${widget.setNumber}'
              : 'Marcar série ${widget.setNumber} como concluída',
      button: true,
      selected: isDone,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: _isSaving ? null : _handleCheckPressed,
          onLongPress: isDone ? widget.onDelete : null,
          borderRadius: BorderRadius.circular(radius.medium),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Ink(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: hasPendingEdit
                      ? colors.primary.withValues(alpha: 0.16)
                      : isDone
                          ? colors.primary
                          : colors.textPrimary,
                  borderRadius: BorderRadius.circular(radius.full),
                  border: hasPendingEdit
                      ? Border.all(color: colors.primary, width: 2)
                      : null,
                ),
                child: _isSaving
                    ? Padding(
                        padding: EdgeInsets.all(context.appSpacing.space8),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: hasPendingEdit
                              ? colors.primary
                              : isDone
                                  ? colors.onPrimary
                                  : colors.background,
                        ),
                      )
                    : Center(
                        child: LiftrIcon(
                          LiftrIconName.check,
                          size: 20,
                          color: hasPendingEdit
                              ? colors.primary
                              : isDone
                                  ? colors.onPrimary
                                  : colors.background,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );

    final compactCheckButton = Semantics(
      container: true,
      button: true,
      selected: isDone,
      label: isDone
          ? 'Desmarcar série ${widget.setNumber}'
          : 'Concluir série ${widget.setNumber}',
      onTap: _isSaving ? null : _handleCheckPressed,
      onLongPress: isDone ? widget.onDelete : null,
      child: ExcludeSemantics(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: _isSaving ? null : _handleCheckPressed,
            onLongPress: isDone ? widget.onDelete : null,
            borderRadius: BorderRadius.circular(radius.medium),
            child: SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: Ink(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: hasPendingEdit
                        ? colors.primary.withValues(alpha: 0.16)
                        : isDone
                            ? colors.primary
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(radius.full),
                    border: Border.all(
                      color: hasPendingEdit
                          ? colors.primary
                          : isDone
                              ? colors.primary
                              : colors.borderInteractive,
                      width: hasPendingEdit ? 2 : 1.5,
                    ),
                  ),
                  child: _isSaving
                      ? Padding(
                          padding: EdgeInsets.all(context.appSpacing.space8),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: isDone
                                ? colors.onPrimary
                                : colors.textPrimary,
                          ),
                        )
                      : Center(
                          child: LiftrIcon(
                            LiftrIconName.check,
                            size: 18,
                            color: hasPendingEdit
                                ? colors.primary
                                : isDone
                                    ? colors.onPrimary
                                    : colors.textTertiary,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Widget buildCompactRow() {
      final weightText = _weightCleared ? '—' : _formatWeight(_weight);
      final repsText = _repsCleared ? '—' : '$_reps';
      return LoggedSetCompactRow(
        displayLabel: _effectiveSetLabel,
        badgeBox: _buildBadgeBox(context),
        weightText: weightText,
        repsText: repsText,
        rirText: 'RIR ${_rir ?? widget.defaultRir}',
        showRir: widget.showRir,
        isDone: isDone,
        isPr: widget.isPr,
        isDropSet: isDropSet,
        dropSets: _dropSets,
        formatWeight: _formatWeight,
        compactCheckButton: compactCheckButton,
        onRequestExpand: widget.onRequestExpand,
      );
    }

    Widget buildExpandedContent(double innerMaxWidth) {
      final wideBreakpoint = widget.showRir ? 520.0 : 448.0;
      final isWide = innerMaxWidth >= wideBreakpoint;
      final isDropWide = (innerMaxWidth - 22.5) >= 420.0;

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isWide)
            Row(
              children: [
                _buildBadge(context),
                AppSpacing.horizontalGap8,
                Expanded(flex: 12, child: weightStepper),
                AppSpacing.horizontalGap8,
                Expanded(flex: 10, child: repsStepper),
                if (widget.showRir) ...[
                  AppSpacing.horizontalGap8,
                  rirSelector,
                ],
                AppSpacing.horizontalGap8,
                checkButton,
              ],
            )
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _buildBadge(context),
                    AppSpacing.horizontalGap8,
                    Expanded(child: weightStepper),
                  ],
                ),
                AppSpacing.verticalGap8,
                Row(
                  children: [
                    Expanded(child: repsStepper),
                    AppSpacing.horizontalGap8,
                    checkButton,
                  ],
                ),
                if (widget.showRir) ...[
                  AppSpacing.verticalGap8,
                  Align(
                    alignment: Alignment.centerLeft,
                    child: rirSelector,
                  ),
                ],
              ],
            ),

        if (_weightError != null || _repsError != null) ...[
          Padding(
            padding: EdgeInsets.only(
              top: context.appSpacing.space8,
              left: context.appSpacing.space4,
            ),
            child: Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  LiftrIcon(
                    LiftrIconName.info,
                    size: 14,
                    color: colors.danger,
                  ),
                  AppSpacing.horizontalGap4,
                  Expanded(
                    child: Text(
                      [
                        ?_weightError,
                        ?_repsError,
                      ].join(' '),
                      style: context.textTheme.labelSmall?.copyWith(
                        color: colors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.loggedSet != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                label: 'Descartar alterações da série ${widget.setNumber}',
                button: true,
                excludeSemantics: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _discardEdits(notifyParent: true);
                    },
                    borderRadius: BorderRadius.circular(radius.small),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.appSpacing.space8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            LiftrIcon(
                              LiftrIconName.refresh,
                              size: 14,
                              color: colors.textSecondary,
                            ),
                            AppSpacing.horizontalGap4,
                            Text(
                              'Descartar alterações',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: colors.textSecondary,
                                fontWeight: FontWeight.w600,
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

        // Drop-set sub-widget anchored directly below this set row
        if (isDropSet)
          Container(
            margin: EdgeInsets.only(
              top: context.appSpacing.space8,
              left: context.appSpacing.space4,
            ),
            padding: EdgeInsets.all(context.appSpacing.space8),
            decoration: BoxDecoration(
              color: fitnessColors.dropSetTag.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(radius.small),
              border: Border(
                left: BorderSide(
                  color: fitnessColors.dropSetTag,
                  width: 2.5,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: context.appSpacing.space8,
                  runSpacing: context.appSpacing.space4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LiftrIcon(
                          LiftrIconName.chevron,
                          size: 13,
                          color: fitnessColors.dropSetTag,
                        ),
                        AppSpacing.horizontalGap4,
                        Text(
                          'DROP-SET',
                          style: context.textTheme.labelSmall?.copyWith(
                            color: fitnessColors.dropSetTag,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    Semantics(
                      label: 'Adicionar outro drop',
                      button: true,
                      excludeSemantics: true,
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          onTap: _addAnotherDrop,
                          borderRadius: BorderRadius.circular(radius.small),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            child: Center(
                              widthFactor: 1,
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: context.appSpacing.space8,
                                  vertical: context.appSpacing.space4,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    LiftrIcon(
                                      LiftrIconName.plus,
                                      size: 14,
                                      color: fitnessColors.dropSetTag,
                                    ),
                                    AppSpacing.horizontalGap4,
                                    Flexible(
                                      child: Text(
                                        'Outro drop',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.textTheme.labelSmall
                                            ?.copyWith(
                                          color: fitnessColors.dropSetTag,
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
                for (var i = 0; i < _dropSets.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: context.appSpacing.space8),
                    child: Builder(
                      builder: (context) {
                        final dIndicator = SizedBox(
                          width: 28,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              LiftrIcon(
                                LiftrIconName.chevron,
                                size: 13,
                                color: fitnessColors.dropSetTag,
                              ),
                              Text(
                                _dropSets.length > 1 ? 'D${i + 1}' : '',
                                style: context.textTheme.labelSmall?.copyWith(
                                  color: fitnessColors.dropSetTag,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        );
                        final dropWeightStepper = TactileStepper(
                          valueText: _formatWeight(_dropSets[i].weightKg),
                          unitLabel: 'kg',
                          valueLabel:
                              'Editar carga do drop ${i + 1}: ${_formatWeight(_dropSets[i].weightKg)} kg',
                          decrementLabel: 'Diminuir carga do drop ${i + 1}',
                          incrementLabel: 'Aumentar carga do drop ${i + 1}',
                          onDecrement: () =>
                              _stepDropWeight(i, -widget.weightIncrement),
                          onIncrement: () =>
                              _stepDropWeight(i, widget.weightIncrement),
                          onTapValue: () => _editNumericDialog(
                            title: 'Carga do drop (kg)',
                            initialValue: _formatWeight(_dropSets[i].weightKg),
                            decimal: true,
                            quickWeightDeltas: const [-5.0, -2.5, 2.5, 5.0],
                            onConfirm: (val) {
                              final parsed = parsePtBrDouble(val);
                              if (parsed != null &&
                                  parsed >= 0 &&
                                  parsed <= 1000) {
                                setState(() {
                                  _dropSets[i] = _dropSets[i].copyWith(
                                    weightKg: parsed,
                                  );
                                });
                              }
                            },
                          ),
                        );
                        final dropRepsStepper = TactileStepper(
                          valueText: '+${_dropSets[i].repsCompleted}',
                          unitLabel: 'reps',
                          valueLabel:
                              'Editar repetições do drop ${i + 1}: ${_dropSets[i].repsCompleted} reps',
                          decrementLabel:
                              'Diminuir repetições do drop ${i + 1}',
                          incrementLabel:
                              'Aumentar repetições do drop ${i + 1}',
                          onDecrement: () => _stepDropReps(i, -1),
                          onIncrement: () => _stepDropReps(i, 1),
                          onTapValue: () => _editNumericDialog(
                            title: 'Repetições do drop',
                            initialValue: '${_dropSets[i].repsCompleted}',
                            decimal: false,
                            quickRepsOptions: const [3, 5, 6, 8, 10],
                            onConfirm: (val) {
                              final parsed = int.tryParse(val.trim());
                              if (parsed != null && parsed > 0) {
                                setState(() {
                                  _dropSets[i] = _dropSets[i].copyWith(
                                    repsCompleted: parsed.clamp(1, 999),
                                  );
                                });
                              }
                            },
                          ),
                        );
                        final removeButton = Semantics(
                          label: 'Remover drop ${i + 1}',
                          button: true,
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              onTap: () => _removeDrop(i),
                              borderRadius: BorderRadius.circular(radius.small),
                              child: SizedBox(
                                width: 48,
                                height: 48,
                                child: Center(
                                  child: LiftrIcon(
                                    LiftrIconName.close,
                                    size: 16,
                                    color: colors.textTertiary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );

                        if (isDropWide) {
                          return Row(
                            children: [
                              dIndicator,
                              AppSpacing.horizontalGap8,
                              Expanded(flex: 12, child: dropWeightStepper),
                              AppSpacing.horizontalGap8,
                              Expanded(flex: 10, child: dropRepsStepper),
                              AppSpacing.horizontalGap8,
                              removeButton,
                            ],
                          );
                        }

                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                dIndicator,
                                AppSpacing.horizontalGap4,
                                Expanded(child: dropWeightStepper),
                              ],
                            ),
                            AppSpacing.verticalGap8,
                            Row(
                              children: [
                                Expanded(child: dropRepsStepper),
                                AppSpacing.horizontalGap8,
                                removeButton,
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),

        if (isDone)
          _buildCompletedActionsStrip(context)
        else if (!widget.isCardio &&
            widget.onApplyToRemaining != null &&
            (_userEditedWeight || _userEditedReps))
          Padding(
            padding: EdgeInsets.only(
              top: context.appSpacing.space8,
              left: context.appSpacing.space12,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                label: 'Aplicar carga e repetições às séries restantes',
                button: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: _isSaving
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            widget.onApplyToRemaining!(_weight, _reps);
                          },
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
                            color: colors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(radius.full),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              LiftrIcon(
                                LiftrIconName.copy,
                                size: 14,
                                color: colors.primary,
                              ),
                              AppSpacing.horizontalGap4,
                              Flexible(
                                child: Text(
                                  'Aplicar às restantes',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: colors.primary,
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
            ),
          ),
      ],
    );
    }

    final animDuration =
        context.appMotion.resolve(context, context.appMotion.standard);
    final animatedBody = LayoutBuilder(
      builder: (context, constraints) {
        final content = widget.isExpanded
            ? buildExpandedContent(constraints.maxWidth)
            : buildCompactRow();
        if (animDuration == Duration.zero) {
          return content;
        }
        return AnimatedSize(
          duration: animDuration,
          curve: context.appMotion.curveStandard,
          alignment: Alignment.topCenter,
          child: content,
        );
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final BoxDecoration rowDecoration;
    final EdgeInsets rowPadding;
    final EdgeInsets rowMargin;

    if (widget.isExpanded) {
      rowDecoration = BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(radius.small),
        border: Border.all(
          color: colors.primary,
          width: 1.5,
        ),
      );
      rowPadding = const EdgeInsets.symmetric(horizontal: 6, vertical: 8);
      rowMargin = const EdgeInsets.symmetric(vertical: 4);
    } else if (isDone) {
      rowDecoration = BoxDecoration(
        color: colors.primary.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(radius.small),
      );
      rowPadding = EdgeInsets.symmetric(
        horizontal: context.appSpacing.space4,
        vertical: context.appSpacing.space4,
      );
      rowMargin = const EdgeInsets.symmetric(vertical: 2);
    } else {
      rowDecoration = BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.divider)),
      );
      rowPadding = EdgeInsets.symmetric(
        horizontal: context.appSpacing.space4,
        vertical: context.appSpacing.space4,
      );
      rowMargin = EdgeInsets.zero;
    }

    final rowContainer = widget.isExpanded
        ? TapRegion(
            groupId: kExpandedSetTapGroup,
            child: GestureDetector(
              behavior: HitTestBehavior.deferToChild,
              onLongPress: _showSetTypePicker,
              excludeFromSemantics: true,
              child: Container(
                constraints: const BoxConstraints(minHeight: 58),
                margin: rowMargin,
                padding: rowPadding,
                decoration: rowDecoration,
                child: animatedBody,
              ),
            ),
          )
        : Container(
            constraints: const BoxConstraints(minHeight: 58),
            margin: rowMargin,
            padding: rowPadding,
            decoration: rowDecoration,
            child: animatedBody,
          );

    if (widget.focusNode != null) {
      return Focus(
        focusNode: widget.focusNode,
        child: rowContainer,
      );
    }
    return rowContainer;
  }
}
