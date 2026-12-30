import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_typography.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/liftr_blank_fiche.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/loading_widget.dart';
import 'package:personal_fitness_os/features/history/data/services/recap_export_service.dart';
import 'package:personal_fitness_os/features/history/domain/services/liftr_recap_service.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/recap_slides.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/workout_session.dart';
import 'package:personal_fitness_os/features/workout_session/presentation/providers/unilateral_load_provider.dart';

/// Interactive 9:16 Stories experience (`Anual` & `Mensal`) styled with LIFTR's
/// ficha + `FEITO` stamp visual identity, period navigation across past
/// years/months, and 1-tap PNG export for Instagram Stories.
class LiftrRecapScreen extends ConsumerStatefulWidget {
  const LiftrRecapScreen({super.key});

  @override
  ConsumerState<LiftrRecapScreen> createState() => _LiftrRecapScreenState();
}

class _LiftrRecapScreenState extends ConsumerState<LiftrRecapScreen> {
  static const int _totalSlides = 5;

  RecapPeriod _period = RecapPeriod.annual;
  int? _selectedYear;
  int? _selectedMonth;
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

  void _stepPeriod(int delta, DateTime now) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_period == RecapPeriod.annual) {
        final nextYear = (_selectedYear ?? now.year) + delta;
        if (nextYear > now.year) return;
        _selectedYear = nextYear;
      } else {
        final base = DateTime(
          _selectedYear ?? now.year,
          (_selectedMonth ?? now.month) + delta,
        );
        final currentMonthStart = DateTime(now.year, now.month);
        if (base.isAfter(currentMonthStart)) return;
        _selectedYear = base.year;
        _selectedMonth = base.month;
      }
      _slideIndex = 0;
    });
  }

  void _ensureInitialPeriod(List<WorkoutSession> sessions, DateTime now) {
    if (_selectedYear != null && _selectedMonth != null) return;
    final completed = sessions.where((s) => s.status == SessionStatus.completed);
    final hasCurrentYear = completed.any(
      (s) => (s.completedAt ?? s.startedAt).year == now.year,
    );
    if (!hasCurrentYear && now.month == 1) {
      final hasPrevYear = completed.any(
        (s) => (s.completedAt ?? s.startedAt).year == now.year - 1,
      );
      if (hasPrevYear) {
        _selectedYear ??= now.year - 1;
        _selectedMonth ??= 12;
        return;
      }
    }
    _selectedYear ??= now.year;
    _selectedMonth ??= now.month;
  }

  Future<void> _exportCurrentSlide(LiftrRecapData recap) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final result = await ref
          .read(recapExportServiceProvider)
          .captureAndShareResult(
            boundaryKey: _posterKey,
            slug:
                '${recap.period.name}_${recap.year}_${recap.month ?? 'all'}_$_slideIndex',
            shareText:
                'Meu liftr recap ${recap.periodLabel} · ${recap.totalWorkouts} treinos!',
          );
      if (!mounted) return;
      switch (result.status) {
        case RecapExportStatus.shared:
          context.showSnackBar('Recap PNG pronto para compartilhar.');
        case RecapExportStatus.savedOnly:
          context.showSnackBar(
            'Recap PNG salvo no aparelho.',
          );
        case RecapExportStatus.failed:
          context.showSnackBar(
            result.errorMessage ?? 'Não foi possível gerar a imagem agora.',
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
            _ensureInitialPeriod(sessions, now);
            final activeYear = _selectedYear ?? now.year;
            final activeMonth = _selectedMonth ?? now.month;

            final minYear = sessions.isEmpty
                ? now.year
                : sessions
                      .map((s) => (s.completedAt ?? s.startedAt).year)
                      .reduce((a, b) => a < b ? a : b);
            final canStepBack = _period == RecapPeriod.annual
                ? activeYear > minYear
                : DateTime(activeYear, activeMonth).isAfter(DateTime(minYear));
            final canStepForward = _period == RecapPeriod.annual
                ? activeYear < now.year
                : DateTime(activeYear, activeMonth)
                      .isBefore(DateTime(now.year, now.month));

            final recap = LiftrRecapService.build(
              sessions: sessions,
              period: _period,
              year: activeYear,
              month: activeMonth,
              perSideExerciseIds: perSideIds,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Story progress bars with screen-reader label
                Semantics(
                  label: 'Slide ${_slideIndex + 1} de $_totalSlides',
                  child: Padding(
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
                                RecapPeriodChip(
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
                // Period stepper (< 2026 > / < Dez/2026 >)
                if (canStepBack || canStepForward)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          tooltip: 'Período anterior',
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: canStepBack
                              ? () => _stepPeriod(-1, now)
                              : null,
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        Flexible(
                          child: Text(
                            recap.periodLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.labelMedium?.copyWith(
                              color: colors.textSecondary,
                              fontWeight: FontWeight.w700,
                              fontFeatures: AppTypography.tabularFeatures,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Próximo período',
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: canStepForward
                              ? () => _stepPeriod(1, now)
                              : null,
                          icon: const Icon(Icons.chevron_right_rounded),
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
                                  child: LayoutBuilder(
                                    builder: (cardCtx, constraints) =>
                                        GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTapUp: (details) {
                                            if (details.localPosition.dx <
                                                constraints.maxWidth * 0.30) {
                                              _prevSlide();
                                            } else {
                                              _nextSlide();
                                            }
                                          },
                                          child: RecapSlideFrame(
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
