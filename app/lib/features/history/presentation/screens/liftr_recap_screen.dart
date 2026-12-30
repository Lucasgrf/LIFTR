import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/theme/workout_card_palette.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/liftr_blank_fiche.dart';
import 'package:personal_fitness_os/core/widgets/liftr_completion_stamp.dart';
import 'package:personal_fitness_os/core/widgets/liftr_eyebrow.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/features/history/data/services/recap_export_service.dart';
import 'package:personal_fitness_os/features/history/domain/services/liftr_recap_service.dart';
import 'package:personal_fitness_os/features/history/domain/services/muscle_volume_heatmap_service.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/anatomical_body_heatmap.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/unilateral_load_provider.dart';

/// Interactive 9:16 Stories experience (`Anual` & `Mensal`) styled with LIFTR's
/// ficha + `FEITO` stamp visual identity and 1-tap PNG export for Instagram Stories.
class LiftrRecapScreen extends ConsumerStatefulWidget {
  const LiftrRecapScreen({super.key});

  @override
  ConsumerState<LiftrRecapScreen> createState() => _LiftrRecapScreenState();
}

class _LiftrRecapScreenState extends ConsumerState<LiftrRecapScreen> {
  static const int _totalSlides = 5;

  RecapPeriod _period = RecapPeriod.annual;
  int _slideIndex = 0;
  bool _isExporting = false;
  final GlobalKey _posterKey = GlobalKey();

  void _nextSlide() {
    if (_slideIndex >= _totalSlides - 1) return;
    HapticFeedback.selectionClick();
    setState(() => _slideIndex++);
  }

  void _prevSlide() {
    if (_slideIndex <= 0) return;
    HapticFeedback.selectionClick();
    setState(() => _slideIndex--);
  }

  void _switchPeriod(RecapPeriod next) {
    if (_period == next) return;
    HapticFeedback.selectionClick();
    setState(() {
      _period = next;
      _slideIndex = 0;
    });
  }

  Future<void> _exportCurrentSlide(LiftrRecapData recap) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final path = await ref.read(recapExportServiceProvider).captureAndShare(
            boundaryKey: _posterKey,
            slug: '${recap.period.name}_${recap.year}_${recap.month ?? 'all'}_$_slideIndex',
            shareText: 'Meu liftr recap ${recap.periodLabel} · ${recap.totalWorkouts} treinos!',
          );
      if (!mounted) return;
      if (path != null) {
        context.showSnackBar('Recap PNG salvo e pronto para compartilhar.');
      } else {
        context.showSnackBar(
          'Não foi possível gerar a imagem agora.',
          isError: true,
        );
      }
    } catch (_) {
      if (mounted) {
        context.showSnackBar(
          'Não foi possível exportar o recap.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final historyAsync = ref.watch(historyListProvider);
    final perSideIds = ref.watch(unilateralLoadProvider);
    final now = DateTime.now();

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: historyAsync.when(
          loading: () => const LiftrScreenSkeleton(showHero: false),
          error: (err, _) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const LiftrBlankFiche(
                  title: 'Não foi possível carregar o Recap',
                  description: 'Tente novamente em alguns instantes.',
                ),
                const SizedBox(height: 16),
                AppButton.secondary(
                  label: 'Tentar novamente',
                  onPressed: () => ref.invalidate(historyListProvider),
                ),
              ],
            ),
          ),
          data: (sessions) {
            final recap = LiftrRecapService.build(
              sessions: sessions,
              period: _period,
              year: now.year,
              month: now.month,
              perSideExerciseIds: perSideIds,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Story progress bars
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: Row(
                    children: [
                      for (var i = 0; i < _totalSlides; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        Expanded(
                          child: Container(
                            height: 3,
                            decoration: BoxDecoration(
                              color: i <= _slideIndex
                                  ? colors.textPrimary
                                  : colors.divider,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // Top controls (Anual / Mensal + Close)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final p in RecapPeriod.values) ...[
                                _RecapPeriodChip(
                                  label: p.label,
                                  selected: _period == p,
                                  onTap: () => _switchPeriod(p),
                                ),
                                const SizedBox(width: 6),
                              ],
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fechar Recap',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: () {
                          final router = GoRouter.maybeOf(context);
                          if (router != null && router.canPop()) {
                            router.pop();
                          } else if (Navigator.maybeOf(context)?.canPop() ??
                              false) {
                            Navigator.of(context).pop();
                          } else {
                            router?.go('/history');
                          }
                        },
                        icon: LiftrIcon(
                          LiftrIconName.close,
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                // 9:16 interactive story canvas
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Center(
                      child: recap.isEmpty
                          ? LiftrBlankFiche(
                              title: 'Sem treinos em ${recap.periodLabel}',
                              description:
                                  'Conclua treinos neste período para desbloquear seu liftr recap.',
                            )
                          : AspectRatio(
                              aspectRatio: 9 / 16,
                              child: RepaintBoundary(
                                key: _posterKey,
                                child: MediaQuery(
                                  data: MediaQuery.of(context).copyWith(
                                    textScaler: TextScaler.noScaling,
                                  ),
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTapUp: (details) {
                                      final box = context.findRenderObject()
                                          as RenderBox?;
                                      final width = box?.size.width ?? 360;
                                      if (details.localPosition.dx <
                                          width * 0.30) {
                                        _prevSlide();
                                      } else {
                                        _nextSlide();
                                      }
                                    },
                                    child: _RecapSlideFrame(
                                      recap: recap,
                                      slideIndex: _slideIndex,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
                // Accessible slide nav + PNG export CTA
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!recap.isEmpty) ...[
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            TextButton(
                              onPressed: _slideIndex > 0 ? _prevSlide : null,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                              ),
                              child: const Text('Anterior'),
                            ),
                            Text(
                              '${_slideIndex + 1} / $_totalSlides',
                              style: context.textTheme.labelMedium?.copyWith(
                                color: colors.textSecondary,
                                fontFeatures: AppTypography.tabularFeatures,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            TextButton(
                              onPressed: _slideIndex < _totalSlides - 1
                                  ? _nextSlide
                                  : null,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                              ),
                              child: const Text('Próximo'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        AppButton.primary(
                          label: _isExporting
                              ? 'Gerando PNG...'
                              : 'Exportar PNG (Stories)',
                          liftrIcon: LiftrIconName.share,
                          isLoading: _isExporting,
                          onPressed: () => _exportCurrentSlide(recap),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RecapPeriodChip extends StatelessWidget {
  const _RecapPeriodChip({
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
    final radius = context.appRadius;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Recap $label',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              widthFactor: 1,
              child: Ink(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: selected ? colors.textPrimary : colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(radius.full),
                  border: Border.all(
                    color: selected ? colors.textPrimary : colors.borderSubtle,
                  ),
                ),
                child: Text(
                  label,
                  style: context.textTheme.labelSmall?.copyWith(
                    color: selected ? colors.background : colors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecapSlideFrame extends StatelessWidget {
  const _RecapSlideFrame({
    required this.recap,
    required this.slideIndex,
  });

  final LiftrRecapData recap;
  final int slideIndex;

  @override
  Widget build(BuildContext context) {
    final isCoverOrPoster = slideIndex == 0 || slideIndex == 4;
    final cardBg = isCoverOrPoster
        ? WorkoutCardPalette.colors.first
        : context.appColors.surfaceSubtle;
    final primaryInk =
        isCoverOrPoster ? WorkoutCardPalette.ink : context.appColors.textPrimary;
    final secondaryInk = isCoverOrPoster
        ? WorkoutCardPalette.secondaryInk
        : context.appColors.textSecondary;
    final accentInk = isCoverOrPoster
        ? WorkoutCardPalette.penInk
        : context.appColors.primary;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isCoverOrPoster
              ? WorkoutCardPalette.ink.withValues(alpha: 0.14)
              : context.appColors.borderSubtle,
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: 300,
          height: 520,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'liftr recap',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.labelLarge?.copyWith(
                        color: primaryInk,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    recap.periodLabel,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: secondaryInk,
                      fontWeight: FontWeight.w700,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: switch (slideIndex) {
                  0 => _CoverSlide(
                      recap: recap,
                      cardBg: cardBg,
                      primaryInk: primaryInk,
                      secondaryInk: secondaryInk,
                      accentInk: accentInk,
                    ),
                  1 => _TonnageSlide(
                      recap: recap,
                      primaryInk: primaryInk,
                      secondaryInk: secondaryInk,
                      accentInk: accentInk,
                    ),
                  2 => _BodySlide(
                      recap: recap,
                      primaryInk: primaryInk,
                      secondaryInk: secondaryInk,
                      accentInk: accentInk,
                    ),
                  3 => _EvolutionsSlide(
                      recap: recap,
                      primaryInk: primaryInk,
                      secondaryInk: secondaryInk,
                      accentInk: accentInk,
                    ),
                  _ => _PosterSummarySlide(
                      recap: recap,
                      cardBg: cardBg,
                      primaryInk: primaryInk,
                      secondaryInk: secondaryInk,
                      accentInk: accentInk,
                    ),
                },
              ),
              const SizedBox(height: 10),
              Text(
                'liftr · progresso real, sem ruído',
                textAlign: TextAlign.center,
                style: context.textTheme.labelSmall?.copyWith(
                  color: secondaryInk,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoverSlide extends StatelessWidget {
  const _CoverSlide({
    required this.recap,
    required this.cardBg,
    required this.primaryInk,
    required this.secondaryInk,
    required this.accentInk,
  });

  final LiftrRecapData recap;
  final Color cardBg;
  final Color primaryInk;
  final Color secondaryInk;
  final Color accentInk;

  @override
  Widget build(BuildContext context) {
    final hoursText = recap.totalHours >= 10
        ? '${recap.totalHours.round()}h'
        : '${recap.totalHours.toStringAsFixed(1).replaceAll('.', ',')}h';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: LiftrCompletionStamp(
            surfaceColor: cardBg,
            date: recap.periodLabel.toUpperCase(),
            animate: false,
          ),
        ),
        const SizedBox(height: 20),
        LiftrEyebrow(
          recap.period == RecapPeriod.annual
              ? 'Seu ano em números'
              : 'Seu mês em números',
          color: secondaryInk,
        ),
        const SizedBox(height: 8),
        Text(
          '${recap.totalWorkouts}',
          style: context.textTheme.displayLarge?.copyWith(
            fontSize: 64,
            height: 0.95,
            color: primaryInk,
            fontFeatures: AppTypography.tabularFeatures,
          ),
        ),
        Text(
          recap.totalWorkouts == 1 ? 'treino concluído' : 'treinos concluídos',
          style: context.textTheme.titleLarge?.copyWith(color: primaryInk),
        ),
        const SizedBox(height: 24),
        _RecapMetricLine(
          label: 'Tempo total',
          value: hoursText,
          primaryInk: primaryInk,
          secondaryInk: secondaryInk,
          accentInk: accentInk,
        ),
        const SizedBox(height: 10),
        _RecapMetricLine(
          label: 'Maior sequência',
          value: recap.streakLabel,
          primaryInk: primaryInk,
          secondaryInk: secondaryInk,
          accentInk: accentInk,
        ),
      ],
    );
  }
}

class _TonnageSlide extends StatelessWidget {
  const _TonnageSlide({
    required this.recap,
    required this.primaryInk,
    required this.secondaryInk,
    required this.accentInk,
  });

  final LiftrRecapData recap;
  final Color primaryInk;
  final Color secondaryInk;
  final Color accentInk;

  @override
  Widget build(BuildContext context) {
    final fmtVol = NumberFormat('#,##0', 'pt_BR').format(recap.totalVolumeKg.round());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        LiftrEyebrow('Tonelagem total', color: secondaryInk),
        const SizedBox(height: 12),
        Text(
          '$fmtVol kg',
          style: context.textTheme.displayLarge?.copyWith(
            fontSize: 46,
            height: 1.0,
            color: accentInk,
            fontFeatures: AppTypography.tabularFeatures,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          recap.tonnageAnalogy,
          style: context.textTheme.titleLarge?.copyWith(
            color: primaryInk,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Soma de todas as séries válidas realizadas no período.',
          style: context.textTheme.bodyMedium?.copyWith(color: secondaryInk),
        ),
      ],
    );
  }
}

class _BodySlide extends StatelessWidget {
  const _BodySlide({
    required this.recap,
    required this.primaryInk,
    required this.secondaryInk,
    required this.accentInk,
  });

  final LiftrRecapData recap;
  final Color primaryInk;
  final Color secondaryInk;
  final Color accentInk;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        LiftrEyebrow('Mapa muscular', color: secondaryInk),
        const SizedBox(height: 10),
        AnatomicalBodyHeatmap(
          report: recap.muscleReport,
          compact: true,
        ),
        const SizedBox(height: 16),
        if (recap.topMuscle != null)
          _RecapMetricLine(
            label: 'Músculo mais treinado',
            value:
                '${recap.topMuscle!.label} (${MuscleVolumeHeatmapService.formatSets(recap.topMuscleSets)})',
            primaryInk: primaryInk,
            secondaryInk: secondaryInk,
            accentInk: accentInk,
          ),
        if (recap.signatureExerciseName != null) ...[
          const SizedBox(height: 8),
          _RecapMetricLine(
            label: 'Exercício assinatura',
            value: recap.signatureExerciseName!,
            primaryInk: primaryInk,
            secondaryInk: secondaryInk,
            accentInk: accentInk,
          ),
        ],
      ],
    );
  }
}

class _EvolutionsSlide extends StatelessWidget {
  const _EvolutionsSlide({
    required this.recap,
    required this.primaryInk,
    required this.secondaryInk,
    required this.accentInk,
  });

  final LiftrRecapData recap;
  final Color primaryInk;
  final Color secondaryInk;
  final Color accentInk;

  String _fmtKg(double value) => value == value.roundToDouble()
      ? '${value.round()}'
      : value.toStringAsFixed(1).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        LiftrEyebrow('Top 3 evoluções', color: secondaryInk),
        const SizedBox(height: 12),
        if (recap.topEvolutions.isEmpty)
          Text(
            'Continue registrando suas cargas para ver suas maiores evoluções aqui.',
            style: context.textTheme.bodyMedium?.copyWith(color: secondaryInk),
          )
        else
          for (var i = 0; i < recap.topEvolutions.length; i++) ...[
            if (i > 0) Divider(height: 20, color: secondaryInk.withValues(alpha: 0.25)),
            () {
              final e = recap.topEvolutions[i];
              final detail = e.weightDeltaKg > 0.05
                  ? '${_fmtKg(e.startWeightKg)} → ${_fmtKg(e.bestWeightKg)} kg (+${_fmtKg(e.weightDeltaKg)} kg)'
                  : 'Melhor: ${_fmtKg(e.bestWeightKg)} kg · 1RM ${_fmtKg(e.bestEstimated1Rm)} kg';
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '0${i + 1}',
                    style: context.textTheme.titleMedium?.copyWith(
                      color: accentInk,
                      fontWeight: FontWeight.w700,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.exerciseName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.titleSmall?.copyWith(
                            color: primaryInk,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          detail,
                          style: context.textTheme.bodySmall?.copyWith(
                            color: secondaryInk,
                            fontFeatures: AppTypography.tabularFeatures,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }(),
          ],
      ],
    );
  }
}

class _PosterSummarySlide extends StatelessWidget {
  const _PosterSummarySlide({
    required this.recap,
    required this.cardBg,
    required this.primaryInk,
    required this.secondaryInk,
    required this.accentInk,
  });

  final LiftrRecapData recap;
  final Color cardBg;
  final Color primaryInk;
  final Color secondaryInk;
  final Color accentInk;

  @override
  Widget build(BuildContext context) {
    final fmtVol = NumberFormat('#,##0', 'pt_BR').format(recap.totalVolumeKg.round());
    final hoursText = recap.totalHours >= 10
        ? '${recap.totalHours.round()}h'
        : '${recap.totalHours.toStringAsFixed(1).replaceAll('.', ',')}h';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    recap.periodLabel,
                    style: context.textTheme.displayMedium?.copyWith(
                      fontSize: 38,
                      height: 1.0,
                      color: primaryInk,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${recap.totalWorkouts} treinos · $hoursText',
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: secondaryInk,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
                ],
              ),
            ),
            LiftrCompletionStamp(
              surfaceColor: cardBg,
              date: 'RECAP',
              animate: false,
            ),
          ],
        ),
        const SizedBox(height: 18),
        Divider(color: primaryInk, thickness: 2, height: 2),
        const SizedBox(height: 14),
        _RecapMetricLine(
          label: 'Volume total',
          value: '$fmtVol kg',
          primaryInk: primaryInk,
          secondaryInk: secondaryInk,
          accentInk: accentInk,
        ),
        const SizedBox(height: 8),
        _RecapMetricLine(
          label: 'Maior sequência',
          value: recap.streakLabel,
          primaryInk: primaryInk,
          secondaryInk: secondaryInk,
          accentInk: accentInk,
        ),
        if (recap.topMuscle != null) ...[
          const SizedBox(height: 8),
          _RecapMetricLine(
            label: 'Foco principal',
            value: recap.topMuscle!.label,
            primaryInk: primaryInk,
            secondaryInk: secondaryInk,
            accentInk: accentInk,
          ),
        ],
        if (recap.signatureExerciseName != null) ...[
          const SizedBox(height: 8),
          _RecapMetricLine(
            label: 'Assinatura',
            value: recap.signatureExerciseName!,
            primaryInk: primaryInk,
            secondaryInk: secondaryInk,
            accentInk: accentInk,
          ),
        ],
        const SizedBox(height: 14),
        Text(
          recap.tonnageAnalogy,
          style: context.textTheme.bodySmall?.copyWith(
            color: secondaryInk,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}

class _RecapMetricLine extends StatelessWidget {
  const _RecapMetricLine({
    required this.label,
    required this.value,
    required this.primaryInk,
    required this.secondaryInk,
    required this.accentInk,
  });

  final String label;
  final String value;
  final Color primaryInk;
  final Color secondaryInk;
  final Color accentInk;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.bodySmall?.copyWith(
              color: secondaryInk,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: context.textTheme.bodyMedium?.copyWith(
              color: accentInk,
              fontWeight: FontWeight.w700,
              fontFeatures: AppTypography.tabularFeatures,
            ),
          ),
        ),
      ],
    );
  }
}
