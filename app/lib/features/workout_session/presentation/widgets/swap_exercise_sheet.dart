import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet_header.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/providers/exercise_providers.dart';
import 'package:personal_fitness_os/features/exercise_library/presentation/widgets/exercise_card.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';

class SwapExerciseSheet extends ConsumerStatefulWidget {
  const SwapExerciseSheet({
    super.key,
    required this.currentExercise,
    required this.onSelect,
    this.eyebrow,
    this.subtitle,
    this.title,
    this.closeSemanticLabel,
    this.embedded = false,
  });

  final Exercise? currentExercise;
  final ValueChanged<Exercise> onSelect;
  final String? eyebrow;
  final String? subtitle;
  final String? title;
  final String? closeSemanticLabel;
  final bool embedded;

  static Future<void> show(
    BuildContext context, {
    required Exercise? currentExercise,
    required ValueChanged<Exercise> onSelect,
    String? eyebrow,
    String? subtitle,
    String? title,
    String? closeSemanticLabel,
  }) {
    return showLiftrSheet<void>(
      context: context,
      isScrollable: false,
      heightFactor: 0.78,
      builder: (_) => SwapExerciseSheet(
        currentExercise: currentExercise,
        onSelect: onSelect,
        eyebrow: eyebrow,
        subtitle: subtitle,
        title: title,
        closeSemanticLabel: closeSemanticLabel,
        embedded: true,
      ),
    );
  }

  @override
  ConsumerState<SwapExerciseSheet> createState() => _SwapExerciseSheetState();
}

class _SwapExerciseSheetState extends ConsumerState<SwapExerciseSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final exercisesAsync = ref.watch(exerciseListStateProvider);
    final historyAsync = ref.watch(historyListProvider);

    final allExercises = exercisesAsync.asData?.value ?? _offlineFallback;
    final currentMuscle =
        widget.currentExercise?.primaryMuscleGroup.toLowerCase() ?? '';
    final currentId = widget.currentExercise?.id;

    // Extract previously used exercises and their last working weight from history
    final lastWeightByExerciseId = <String, double>{};
    final usedExercisesById = <String, Exercise>{};
    final sessions = historyAsync.asData?.value ?? const [];
    for (final session in sessions) {
      for (final se in session.exercises) {
        if (se.exercise != null && se.sets.isNotEmpty) {
          usedExercisesById.putIfAbsent(se.exerciseId, () => se.exercise!);
          lastWeightByExerciseId.putIfAbsent(
            se.exerciseId,
            () => se.sets.first.weightKg,
          );
        }
      }
    }

    final filtered = allExercises.where((e) {
      if (e.id == currentId) return false;
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      final musclePt = ExerciseCard.getMuscleLabel(
        e.primaryMuscleGroup,
      ).toLowerCase();
      final equipmentPt = formatEquipmentPtBr(e.equipment).toLowerCase();
      return e.name.toLowerCase().contains(q) ||
          e.primaryMuscleGroup.toLowerCase().contains(q) ||
          musclePt.contains(q) ||
          (e.equipment?.toLowerCase().contains(q) ?? false) ||
          equipmentPt.contains(q);
    }).toList();

    final sameMuscleUsed = filtered
        .where(
          (e) =>
              currentMuscle.isNotEmpty &&
              e.primaryMuscleGroup.toLowerCase() == currentMuscle &&
              usedExercisesById.containsKey(e.id),
        )
        .toList();
    final sameMuscleOther = filtered
        .where(
          (e) =>
              currentMuscle.isNotEmpty &&
              e.primaryMuscleGroup.toLowerCase() == currentMuscle &&
              !usedExercisesById.containsKey(e.id),
        )
        .toList();
    final suggestedList = [...sameMuscleUsed, ...sameMuscleOther];
    final suggestedIds = suggestedList.map((e) => e.id).toSet();

    final usedOtherList = filtered
        .where(
          (e) =>
              !suggestedIds.contains(e.id) &&
              usedExercisesById.containsKey(e.id),
        )
        .toList();
    final usedOtherIds = usedOtherList.map((e) => e.id).toSet();

    final catalogList = filtered
        .where((e) => !suggestedIds.contains(e.id) && !usedOtherIds.contains(e.id))
        .toList();

    String subtitleFor(Exercise ex, {String? fallback}) {
      final parts = <String>[];
      final lastWeight = lastWeightByExerciseId[ex.id];
      if (lastWeight != null) {
        parts.add('Última: ${formatWeightKgPtBr(lastWeight)}');
      } else if (fallback != null && fallback.isNotEmpty) {
        parts.add(fallback);
      }
      final equip = formatEquipmentPtBr(ex.equipment);
      if (equip.isNotEmpty) parts.add(equip);
      return parts.join(' · ');
    }

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiftrSheetHeader(
          eyebrow: (widget.eyebrow != null || widget.subtitle == null)
              ? (widget.eyebrow ??
                  (currentMuscle.isNotEmpty
                      ? ExerciseCard.getMuscleLabel(currentMuscle)
                      : null))
              : null,
          title: widget.title ?? 'Trocar exercício',
          subtitle: widget.subtitle,
          trailing: Semantics(
            label: widget.closeSemanticLabel ?? 'Fechar troca de exercício',
            button: true,
            child: IconButton(
              tooltip: widget.closeSemanticLabel ?? 'Fechar troca de exercício',
              onPressed: () => Navigator.pop(context),
              constraints: const BoxConstraints(
                minWidth: 48,
                minHeight: 48,
              ),
              icon: Icon(
                Icons.close_rounded,
                color: colors.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _query = value.trim()),
          decoration: InputDecoration(
            hintText: 'Buscar exercício, músculo ou tipo...',
            prefixIcon: Padding(
              padding: const EdgeInsets.all(14),
              child: LiftrIcon(
                LiftrIconName.search,
                size: 18,
                color: colors.textTertiary,
              ),
            ),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    icon: LiftrIcon(
                      LiftrIconName.close,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                    tooltip: 'Limpar busca',
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                  )
                : null,
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: CustomScrollView(
            slivers: [
              const SliverPadding(padding: EdgeInsets.only(top: 4)),
              if (suggestedList.isNotEmpty) ...[
                const SliverToBoxAdapter(
                  child: _SheetSectionLabel('Mesmo grupo muscular'),
                ),
                SliverList.builder(
                  itemCount: suggestedList.length,
                  itemBuilder: (ctx, i) {
                    final ex = suggestedList[i];
                    return _SwapOptionRow(
                      exercise: ex,
                      subtitle: subtitleFor(ex, fallback: 'Mesmo grupo muscular'),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onSelect(ex);
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
              ],
              if (usedOtherList.isNotEmpty) ...[
                const SliverToBoxAdapter(
                  child: _SheetSectionLabel('Outros usados por você'),
                ),
                SliverList.builder(
                  itemCount: usedOtherList.length,
                  itemBuilder: (ctx, i) {
                    final ex = usedOtherList[i];
                    return _SwapOptionRow(
                      exercise: ex,
                      subtitle: subtitleFor(
                        ex,
                        fallback: ExerciseCard.getMuscleLabel(
                          ex.primaryMuscleGroup,
                        ),
                      ),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onSelect(ex);
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
              ],
              if (catalogList.isNotEmpty) ...[
                const SliverToBoxAdapter(
                  child: _SheetSectionLabel('Catálogo completo'),
                ),
                SliverList.builder(
                  itemCount: catalogList.length,
                  itemBuilder: (ctx, i) {
                    final ex = catalogList[i];
                    return _SwapOptionRow(
                      exercise: ex,
                      subtitle: subtitleFor(
                        ex,
                        fallback: ExerciseCard.getMuscleLabel(
                          ex.primaryMuscleGroup,
                        ),
                      ),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onSelect(ex);
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ],
              if (suggestedList.isEmpty &&
                  usedOtherList.isEmpty &&
                  catalogList.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Nenhum exercício encontrado para "$_query".',
                          textAlign: TextAlign.center,
                          style: context.textTheme.bodyMedium?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                        if (_query.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          AppButton.text(
                            label: 'Limpar busca',
                            liftrIcon: LiftrIconName.close,
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.only(bottom: widget.embedded ? 0 : 24),
              ),
            ],
          ),
        ),
      ],
    );

    if (widget.embedded) {
      return body;
    }

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.78,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius.xl)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
          child: body,
        ),
      ),
    );
  }
}

class _SheetSectionLabel extends StatelessWidget {
  const _SheetSectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Text(
        label,
        style: context.textTheme.labelMedium?.copyWith(
          color: colors.textSecondary,
        ),
      ),
    );
  }
}

class _SwapOptionRow extends StatelessWidget {
  const _SwapOptionRow({
    required this.exercise,
    required this.subtitle,
    required this.onTap,
  });

  final Exercise exercise;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.divider)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(exercise.name, style: context.textTheme.titleSmall),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            LiftrIcon(LiftrIconName.chevron, color: colors.textTertiary),
          ],
        ),
      ),
    );
  }
}

const List<Exercise> _offlineFallback = [
  Exercise(
    id: 'fallback-hack',
    name: 'Hack Squat',
    primaryMuscleGroup: 'legs',
    equipment: 'machine',
  ),
  Exercise(
    id: 'fallback-front-squat',
    name: 'Agachamento Frontal',
    primaryMuscleGroup: 'legs',
    equipment: 'barbell',
  ),
  Exercise(
    id: 'fallback-leg-ext',
    name: 'Cadeira Extensora',
    primaryMuscleGroup: 'legs',
    equipment: 'machine',
  ),
  Exercise(
    id: 'fallback-incline-db',
    name: 'Supino Inclinado com Halteres',
    primaryMuscleGroup: 'chest',
    equipment: 'dumbbell',
  ),
  Exercise(
    id: 'fallback-row',
    name: 'Remada Curvada',
    primaryMuscleGroup: 'back',
    equipment: 'barbell',
  ),
];
