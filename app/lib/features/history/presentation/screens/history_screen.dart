import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/weight_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/providers/history_providers.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/progress_body_view.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/progress_consistency_view.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/progress_exercises_view.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/progress_segmented_control.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/progress_weight_view.dart';
import 'package:personal_fitness_os/features/history/presentation/widgets/progress_workouts_view.dart';

/// 0: Exercícios, 1: Peso, 2: Consistência, 3: Treinos, 4: Corpo
final historyViewModeProvider = StateProvider.autoDispose<int>((ref) => 0);

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewMode = ref.watch(historyViewModeProvider);

    Future<void> refreshHistory() async {
      final hadPrimaryData = viewMode == 1
          ? ref.read(weightHistoryProvider).hasValue
          : ref.read(historyListProvider).hasValue;
      Object? refreshError;
      StackTrace? refreshStack;
      if (viewMode == 1) {
        await Future.wait<void>([
          ref
              .refresh(weightHistoryProvider.future)
              .then<void>(
                (_) {},
                onError: (Object error, StackTrace stack) {
                  refreshError = error;
                  refreshStack = stack;
                },
              ),
          ref
              .refresh(weightStatsProvider.future)
              .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
        ]);
      } else {
        await ref
            .refresh(historyListProvider.future)
            .then<void>(
              (_) {},
              onError: (Object error, StackTrace stack) {
                refreshError = error;
                refreshStack = stack;
              },
            );
      }
      if (refreshError != null && hadPrimaryData && context.mounted) {
        final message = userFacingMessage(
          refreshError!,
          stackTrace: refreshStack,
          context: 'HistoryScreen.refreshHistory',
        );
        context.showSnackBar('$message Mostrando dados salvos.');
      }
    }

    return Scaffold(
      backgroundColor: context.appColors.background,
      body: RefreshIndicator(
        color: context.appColors.primary,
        onRefresh: refreshHistory,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(0, 26, 0, 36),
          children: [
            ResponsiveContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Progresso',
                          style: context.textTheme.displayMedium,
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: 'Abrir LIFTR Recap',
                        child: Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            onTap: () => context.push('/recap'),
                            customBorder: const StadiumBorder(),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              child: Center(
                                widthFactor: 1,
                                child: Ink(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: context.appColors.surfaceSubtle,
                                    borderRadius: BorderRadius.circular(
                                      context.appRadius.full,
                                    ),
                                    border: Border.all(
                                      color: context.appColors.borderSubtle,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      LiftrIcon(
                                        LiftrIconName.share,
                                        size: 15,
                                        color: context.appColors.primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          'Recap',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.textTheme.labelMedium
                                              ?.copyWith(
                                                color: context
                                                    .appColors
                                                    .textPrimary,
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
                  const SizedBox(height: 14),
                  ProgressSegmentedControl(
                    selectedIndex: viewMode,
                    onChanged: (index) {
                      ref.read(historyViewModeProvider.notifier).state = index;
                    },
                  ),
                  const SizedBox(height: 14),
                  if (viewMode == 0)
                    const ProgressExercisesView()
                  else if (viewMode == 1)
                    const ProgressWeightView()
                  else if (viewMode == 2)
                    const ProgressConsistencyView()
                  else if (viewMode == 3)
                    const ProgressWorkoutsView()
                  else
                    const ProgressBodyView(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
