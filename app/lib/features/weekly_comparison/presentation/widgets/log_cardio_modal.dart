import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/providers/clock_provider.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/utils/duration_formatter.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet_header.dart';
import 'package:personal_fitness_os/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:personal_fitness_os/features/weekly_comparison/domain/entities/cardio_log.dart';
import 'package:personal_fitness_os/features/weekly_comparison/presentation/providers/weekly_comparison_providers.dart';

class LogCardioModal extends ConsumerStatefulWidget {
  const LogCardioModal({super.key, this.embedded = false});

  final bool embedded;

  static Future<bool?> show(BuildContext context) {
    return showLiftrSheet<bool>(
      context: context,
      builder: (_) => const LogCardioModal(embedded: true),
    );
  }

  @override
  ConsumerState<LogCardioModal> createState() => _LogCardioModalState();
}

class _LogCardioModalState extends ConsumerState<LogCardioModal> {
  String _modality = CardioLog.modalities.first;
  int _minutes = 20;
  DateTime? _selectedDate;
  bool _isEditingMinutes = false;
  final TextEditingController _minutesController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  bool _isSaving = false;

  static const List<int> _presets = [15, 20, 30, 45, 60];

  @override
  void dispose() {
    _minutesController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _stepMinutes(int delta) {
    HapticFeedback.selectionClick();
    setState(() {
      _minutes = (_minutes + delta).clamp(1, 300);
      _isEditingMinutes = false;
    });
  }

  void _toggleInlineMinutesEdit() {
    HapticFeedback.selectionClick();
    setState(() {
      if (_isEditingMinutes) {
        _applyInlineMinutes();
      } else {
        _minutesController.text = '$_minutes';
        _isEditingMinutes = true;
      }
    });
  }

  void _applyInlineMinutes() {
    final parsed = int.tryParse(_minutesController.text.trim());
    setState(() {
      if (parsed != null && parsed > 0) {
        _minutes = parsed.clamp(1, 300);
      }
      _isEditingMinutes = false;
    });
  }

  Future<void> _pickCustomDate(DateTime now) async {
    final base = _selectedDate ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: base.isAfter(now) ? now : base,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedDate = DateTime(picked.year, picked.month, picked.day, 12);
    });
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _submit() async {
    if (_isSaving || _minutes <= 0) return;
    if (_isEditingMinutes) {
      _applyInlineMinutes();
    }
    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);

    final now = ref.read(appClockProvider)();
    final performedAt = _selectedDate ?? now;

    final repo = ref.read(weeklyComparisonRepositoryProvider);
    final result = await repo.logStandaloneCardio(
      modality: _modality,
      durationSeconds: _minutes * 60,
      performedAt: performedAt,
      notes: _notesController.text.trim().isNotEmpty
          ? _notesController.text.trim()
          : null,
    );

    if (!mounted) return;
    setState(() => _isSaving = false);

    result.fold(
      (_) {
        ref.invalidate(currentWeekSummaryProvider);
        ref.invalidate(weeklyComparisonProvider);
        ref.invalidate(dashboardDataProvider);
        context.showSnackBar(
          'Cardio registrado (${formatCardioSeconds(_minutes * 60)}).',
        );
        Navigator.of(context).pop(true);
      },
      (failure) {
        context.showSnackBar(
          'Erro ao salvar cardio: ${failure.message}',
          isError: true,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final now = ref.watch(appClockProvider)();
    final today = _dateOnly(now);
    final yesterday = today.subtract(const Duration(days: 1));
    final activeDate = _selectedDate ?? now;
    final isToday = _isSameDay(activeDate, today);
    final isYesterday = _isSameDay(activeDate, yesterday);
    final isCustomDate = !isToday && !isYesterday;

    final customLabel = isCustomDate
        ? '${activeDate.day.toString().padLeft(2, '0')}/${activeDate.month.toString().padLeft(2, '0')}'
        : 'Outro dia';

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LiftrSheetHeader(title: 'Registrar cardio'),
        const SizedBox(height: 16),
        Text(
          'Data',
          style: context.textTheme.labelMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _DatePill(
              label: 'Hoje',
              selected: isToday,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedDate = null);
              },
            ),
            _DatePill(
              label: 'Ontem',
              selected: isYesterday,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(
                  () => _selectedDate = DateTime(
                    yesterday.year,
                    yesterday.month,
                    yesterday.day,
                    12,
                  ),
                );
              },
            ),
            _DatePill(
              label: customLabel,
              selected: isCustomDate,
              leadingIcon: LiftrIconName.calendar,
              onTap: () => _pickCustomDate(now),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          'Modalidade',
          style: context.textTheme.labelMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: CardioLog.modalities.map((mod) {
            final selected = _modality == mod;
            return Semantics(
              label: mod,
              button: true,
              selected: selected,
              child: Material(
                color: selected ? colors.textPrimary : colors.surfaceSubtle,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _modality = mod);
                  },
                  child: Container(
                    constraints: const BoxConstraints(
                      minHeight: 48,
                      minWidth: 48,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Text(
                      mod,
                      style: context.textTheme.labelMedium?.copyWith(
                        color: selected
                            ? colors.background
                            : colors.textPrimary,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),
        Text(
          'Duração',
          style: context.textTheme.labelMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          constraints: const BoxConstraints(minHeight: 64),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.divider)),
          ),
          child: Row(
            children: [
              Semantics(
                label: 'Diminuir 5 minutos',
                button: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: () => _stepMinutes(-5),
                    borderRadius: BorderRadius.circular(radius.full),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: LiftrIcon(
                          LiftrIconName.minus,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _isEditingMinutes
                    ? Row(
                        children: [
                          Expanded(
                            child: AppInput(
                              label: 'Minutos',
                              hint: 'Ex: 25',
                              controller: _minutesController,
                              usePenInk: true,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _applyInlineMinutes(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          AppButton.text(
                            label: 'Aplicar',
                            onPressed: _applyInlineMinutes,
                          ),
                        ],
                      )
                    : Semantics(
                        label: 'Editar duração de cardio',
                        button: true,
                        child: InkWell(
                          onTap: _toggleInlineMinutesEdit,
                          borderRadius: BorderRadius.circular(radius.small),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                formatCardioSeconds(_minutes * 60),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                softWrap: false,
                                style: context.textTheme.displaySmall?.copyWith(
                                  color: colors.primary,
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
              Semantics(
                label: 'Aumentar 5 minutos',
                button: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: () => _stepMinutes(5),
                    borderRadius: BorderRadius.circular(radius.full),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: LiftrIcon(
                          LiftrIconName.plus,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _presets.map((preset) {
            final isSelected = _minutes == preset;
            return Semantics(
              label: '$preset minutos',
              button: true,
              selected: isSelected,
              child: Material(
                color: isSelected ? colors.textPrimary : colors.surfaceSubtle,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _minutes = preset;
                      _isEditingMinutes = false;
                    });
                  },
                  child: Container(
                    constraints: const BoxConstraints(
                      minHeight: 48,
                      minWidth: 52,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${preset}m',
                      style: context.textTheme.labelMedium?.copyWith(
                        color: isSelected
                            ? colors.background
                            : colors.textSecondary,
                        fontFeatures: AppTypography.tabularFeatures,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        AppInput(
          label: 'Observações (opcional)',
          hint: 'Ex: Inclinação 6%, ritmo leve pós-treino...',
          controller: _notesController,
          maxLines: 2,
        ),
        const SizedBox(height: 20),
        AppButton.primary(
          label: 'Salvar cardio',
          liftrIcon: LiftrIconName.check,
          isLoading: _isSaving,
          onPressed: _submit,
        ),
      ],
    );

    if (widget.embedded) {
      return content;
    }

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius.xl)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(child: content),
    );
  }
}

class _DatePill extends StatelessWidget {
  const _DatePill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.leadingIcon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final LiftrIconName? leadingIcon;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.textPrimary : colors.surfaceSubtle,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leadingIcon != null) ...[
                  LiftrIcon(
                    leadingIcon!,
                    size: 16,
                    color: selected ? colors.background : colors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: context.textTheme.labelMedium?.copyWith(
                      color: selected ? colors.background : colors.textPrimary,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
