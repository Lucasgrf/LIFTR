import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/providers/clock_provider.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/utils/pt_br_copy_utils.dart';
import 'package:personal_fitness_os/core/utils/pt_br_number_utils.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_confirm_dialog.dart';
import 'package:personal_fitness_os/core/widgets/liftr_editorial_page_header.dart';
import 'package:personal_fitness_os/core/widgets/liftr_icon.dart';
import 'package:personal_fitness_os/core/widgets/liftr_list_group.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/body/presentation/providers/weight_providers.dart';
import 'package:personal_fitness_os/features/profile/presentation/providers/profile_providers.dart';
import 'package:personal_fitness_os/features/settings/presentation/providers/settings_providers.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final settings = ref.watch(userSettingsProvider);
    final profileState = ref.watch(profileControllerProvider);

    final displayName = (settings.displayName?.trim().isNotEmpty ?? false)
        ? settings.displayName!.trim()
        : 'Atleta liftr';

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Column(
          children: [
            ResponsiveContainer(
              heightFactor: 1,
              child: LiftrEditorialPageHeader(
                title: 'Perfil',
                onBack: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/');
                  }
                },
                trailing: Semantics(
                  label: 'Abrir configurações',
                  button: true,
                  child: IconButton(
                    tooltip: 'Abrir configurações',
                    onPressed: () => context.push('/settings'),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: LiftrIcon(
                      LiftrIconName.settings,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 36),
                children: [
                  ResponsiveContainer(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Avatar & Identity Header
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 16,
                          ),
                          child: Column(
                            children: [
                              Semantics(
                                label: 'Alterar foto de perfil',
                                button: true,
                                container: true,
                                child: InkWell(
                                  onTap: profileState.isUploadingAvatar
                                      ? null
                                      : () => _showAvatarSourceSheet(
                                          context,
                                          ref,
                                          hasAvatar:
                                              settings.avatarUrl != null &&
                                              settings.avatarUrl!.isNotEmpty,
                                        ),
                                  borderRadius: BorderRadius.circular(999),
                                  child: ExcludeSemantics(
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        _ProfileAvatarCircle(
                                          avatarUrl: settings.avatarUrl,
                                          storagePath:
                                              settings.avatarStoragePath,
                                          displayName: displayName,
                                          size: 92,
                                        ),
                                        if (profileState.isUploadingAvatar)
                                          Positioned.fill(
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: colors.background
                                                    .withValues(alpha: 0.65),
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Center(
                                                child: SizedBox(
                                                  width: 24,
                                                  height: 24,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2.5,
                                                      ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        Positioned(
                                          right: -2,
                                          bottom: -2,
                                          child: Container(
                                            width: 32,
                                            height: 32,
                                            decoration: BoxDecoration(
                                              color: colors.textPrimary,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: colors.surface,
                                                width: 2,
                                              ),
                                            ),
                                            child: Center(
                                              child: LiftrIcon(
                                                LiftrIconName.camera,
                                                size: 16,
                                                color: colors.background,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Semantics(
                                label: 'Editar nome de exibição',
                                button: true,
                                child: InkWell(
                                  onTap: () => _showEditNameDialog(
                                    context,
                                    ref,
                                    displayName,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    radius.small,
                                  ),
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            displayName,
                                            style:
                                                context.textTheme.headlineSmall,
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Editar',
                                          style: context.textTheme.labelMedium
                                              ?.copyWith(
                                                color: colors.textSecondary,
                                                decoration:
                                                    TextDecoration.underline,
                                                decorationThickness: 1.5,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (profileState.email != null &&
                                  profileState.email!.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  profileState.email!,
                                  style: context.textTheme.bodySmall?.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Text(
                                '${settings.goal.label} · ${settings.experience.label}',
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: colors.textSecondary,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        LiftrListGroup(
                          header: 'Dados corporais e objetivo',
                          children: [
                            LiftrListRow(
                              label: 'Dados corporais',
                              value:
                                  '${formatPtBrDecimal(settings.weightKg, trimTrailingZero: false)} kg · ${settings.heightCm} cm · ${settings.age} anos',
                              subtitle: settings.bodyFatPercent != null
                                  ? '${formatBiologicalSexPtBr(settings.biologicalSex)} · ${formatPtBrDecimal(settings.bodyFatPercent!, trimTrailingZero: false)}% gordura'
                                  : formatBiologicalSexPtBr(
                                      settings.biologicalSex,
                                    ),
                              onTap: () =>
                                  _showBodyDataSheet(context, settings),
                            ),
                            LiftrListRow(
                              label: 'Objetivo atual',
                              value: settings.goal.label,
                              subtitle: settings.goal.weeklyRateTargetLabel,
                              onTap: () =>
                                  _showGoalPicker(context, ref, settings),
                            ),
                            LiftrListRow(
                              label: 'Experiência',
                              value: settings.experience.label,
                              onTap: () =>
                                  _showExperiencePicker(context, ref, settings),
                            ),
                            LiftrListRow(
                              label: 'Atividade diária',
                              value: settings.activityLevel.label,
                              onTap: () =>
                                  _showActivityPicker(context, ref, settings),
                            ),
                            LiftrListRow(
                              label: 'Metas calculadas',
                              value:
                                  '${settings.estimatedDailyCalories} kcal · ${settings.estimatedDailyProteinGrams} g prot',
                              subtitle:
                                  'Estimativa baseada nos seus dados corporais',
                              showChevron: false,
                            ),
                          ],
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

  Future<void> _pickAndUploadAvatar(
    BuildContext context,
    WidgetRef ref,
    ImageSource source,
  ) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 900,
      imageQuality: 85,
    );
    if (picked == null) return;

    final ok = await ref
        .read(profileControllerProvider.notifier)
        .uploadAvatar(picked.path);
    if (!context.mounted) return;
    if (ok) {
      context.showSnackBar('Foto de perfil atualizada!');
    } else {
      final err = ref.read(profileControllerProvider).errorMessage;
      context.showSnackBar(
        err ?? 'Erro ao atualizar foto de perfil.',
        isError: true,
      );
    }
  }

  void _showAvatarSourceSheet(
    BuildContext context,
    WidgetRef ref, {
    required bool hasAvatar,
  }) {
    final colors = context.appColors;
    showLiftrSheet<void>(
      context: context,
      title: 'Foto de perfil',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: LiftrIcon(
              LiftrIconName.camera,
              color: colors.textPrimary,
            ),
            title: const Text('Tirar foto'),
            onTap: () async {
              Navigator.pop(ctx);
              await _pickAndUploadAvatar(context, ref, ImageSource.camera);
            },
          ),
          Divider(height: 1, color: colors.divider),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: LiftrIcon(
              LiftrIconName.image,
              color: colors.textPrimary,
            ),
            title: const Text('Escolher da galeria'),
            onTap: () async {
              Navigator.pop(ctx);
              await _pickAndUploadAvatar(context, ref, ImageSource.gallery);
            },
          ),
          if (hasAvatar) ...[
            Divider(height: 1, color: colors.divider),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: LiftrIcon(
                LiftrIconName.trash,
                color: colors.danger,
              ),
              title: Text(
                'Remover foto',
                style: context.textTheme.bodyMedium?.copyWith(
                  color: colors.danger,
                ),
              ),
              onTap: () async {
                Navigator.pop(ctx);
                final confirmed = await showLiftrConfirmDialog(
                  context,
                  title: 'Remover foto de perfil?',
                  message:
                      'Sua foto de perfil será removida e substituída pelas suas iniciais.',
                  confirmLabel: 'Remover',
                  liftrIcon: LiftrIconName.trash,
                  isDestructive: true,
                );
                if (!confirmed || !context.mounted) return;
                final ok = await ref
                    .read(profileControllerProvider.notifier)
                    .removeAvatar();
                if (!context.mounted) return;
                if (ok) {
                  context.showSnackBar('Foto removida.');
                } else {
                  final err = ref.read(profileControllerProvider).errorMessage;
                  context.showSnackBar(
                    err ?? 'Erro ao remover foto de perfil.',
                    isError: true,
                  );
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showEditNameDialog(
    BuildContext context,
    WidgetRef ref,
    String currentName,
  ) async {
    final updated = await showLiftrSheet<String>(
      context: context,
      title: 'Seu nome',
      builder: (_) => _EditNameSheet(
        initialName: currentName == 'Atleta liftr' ? '' : currentName,
      ),
    );
    if (updated != null && updated.trim().isNotEmpty) {
      await ref
          .read(profileControllerProvider.notifier)
          .updateDisplayName(updated);
    }
  }

  void _showBodyDataSheet(BuildContext context, UserSettingsState settings) {
    showProfileBodyDataSheet(context, settings);
  }

  void _showGoalPicker(
    BuildContext context,
    WidgetRef ref,
    UserSettingsState settings,
  ) {
    showLiftrSheet<void>(
      context: context,
      title: 'Objetivo atual',
      builder: (ctx) {
        final colors = ctx.appColors;
        return LiftrListGroup(
          children: UserGoal.values.map((goal) {
            final selected = settings.goal == goal;
            return Semantics(
              selected: selected,
              button: true,
              child: LiftrListRow(
                label: goal.label,
                subtitle: goal.subtitle,
                showChevron: false,
                trailing: selected
                    ? LiftrIcon(LiftrIconName.check, color: colors.primary)
                    : null,
                onTap: () {
                  ref.read(userSettingsProvider.notifier).setGoal(goal);
                  ref
                      .read(profileControllerProvider.notifier)
                      .syncSettingsToRemote();
                  Navigator.pop(ctx);
                },
              ),
            );
          }).toList(),
        );
      },
    );
  }

  void _showExperiencePicker(
    BuildContext context,
    WidgetRef ref,
    UserSettingsState settings,
  ) {
    showLiftrSheet<void>(
      context: context,
      title: 'Experiência',
      builder: (ctx) {
        final colors = ctx.appColors;
        return LiftrListGroup(
          children: UserExperience.values.map((exp) {
            final selected = settings.experience == exp;
            return Semantics(
              selected: selected,
              button: true,
              child: LiftrListRow(
                label: exp.label,
                subtitle: exp.subtitle,
                showChevron: false,
                trailing: selected
                    ? LiftrIcon(LiftrIconName.check, color: colors.primary)
                    : null,
                onTap: () {
                  ref.read(userSettingsProvider.notifier).setExperience(exp);
                  ref
                      .read(profileControllerProvider.notifier)
                      .syncSettingsToRemote();
                  Navigator.pop(ctx);
                },
              ),
            );
          }).toList(),
        );
      },
    );
  }

  void _showActivityPicker(
    BuildContext context,
    WidgetRef ref,
    UserSettingsState settings,
  ) {
    showLiftrSheet<void>(
      context: context,
      title: 'Atividade diária',
      builder: (ctx) {
        final colors = ctx.appColors;
        return LiftrListGroup(
          children: ActivityLevel.values.map((lvl) {
            final selected = settings.activityLevel == lvl;
            return Semantics(
              selected: selected,
              button: true,
              child: LiftrListRow(
                label: lvl.label,
                subtitle: lvl.subtitle,
                showChevron: false,
                trailing: selected
                    ? LiftrIcon(LiftrIconName.check, color: colors.primary)
                    : null,
                onTap: () {
                  ref.read(userSettingsProvider.notifier).setActivityLevel(lvl);
                  ref
                      .read(profileControllerProvider.notifier)
                      .syncSettingsToRemote();
                  Navigator.pop(ctx);
                },
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _ProfileAvatarCircle extends StatelessWidget {
  const _ProfileAvatarCircle({
    required this.avatarUrl,
    required this.storagePath,
    required this.displayName,
    required this.size,
  });

  final String? avatarUrl;
  final String? storagePath;
  final String displayName;
  final double size;

  Widget _fallback(BuildContext context) {
    final colors = context.appColors;
    final parts = displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    final initials = parts.length >= 2
        ? '${parts.first[0]}${parts.last[0]}'.toUpperCase()
        : (parts.isNotEmpty ? parts.first[0].toUpperCase() : 'L');

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        shape: BoxShape.circle,
        border: Border.all(color: colors.divider, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: context.textTheme.headlineMedium?.copyWith(
          color: colors.textPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final url = avatarUrl?.trim() ?? '';
    if (url.isEmpty) {
      return _fallback(context);
    }

    final cachePx = (size * MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(64, 512);

    if (url.startsWith('http://') || url.startsWith('https://')) {
      return ClipOval(
        child: Container(
          width: size,
          height: size,
          color: colors.surfaceElevated,
          child: CachedNetworkImage(
            imageUrl: url,
            cacheKey: (storagePath != null && storagePath!.isNotEmpty)
                ? storagePath
                : url,
            width: size,
            height: size,
            memCacheWidth: cachePx,
            memCacheHeight: cachePx,
            fit: BoxFit.cover,
            placeholder: (_, _) => _fallback(context),
            errorWidget: (_, _, _) => _fallback(context),
          ),
        ),
      );
    }

    final file = File(url);
    return ClipOval(
      child: Image.file(
        file,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: cachePx,
        cacheHeight: cachePx,
        errorBuilder: (_, _, _) => _fallback(context),
      ),
    );
  }
}

class _EditNameSheet extends StatefulWidget {
  const _EditNameSheet({required this.initialName});

  final String initialName;

  @override
  State<_EditNameSheet> createState() => _EditNameSheetState();
}

class _EditNameSheetState extends State<_EditNameSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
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
          label: 'Nome de exibição',
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          hint: 'Como quer ser chamado',
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (v) => Navigator.pop(context, v),
        ),
        const SizedBox(height: 20),
        AppButton.primary(
          label: 'Salvar',
          onPressed: () => Navigator.pop(context, _controller.text),
        ),
        const SizedBox(height: 8),
        AppButton.text(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}

Future<void> showProfileBodyDataSheet(
  BuildContext context,
  UserSettingsState settings, {
  bool forceRecordWeight = false,
}) {
  return showLiftrSheet<void>(
    context: context,
    title: 'Dados corporais',
    builder: (_) => _BodyDataSheet(
      initialSettings: settings,
      forceRecordWeight: forceRecordWeight,
    ),
  );
}

class _BodyDataSheet extends ConsumerStatefulWidget {
  const _BodyDataSheet({
    required this.initialSettings,
    this.forceRecordWeight = false,
  });

  final UserSettingsState initialSettings;
  final bool forceRecordWeight;

  @override
  ConsumerState<_BodyDataSheet> createState() => _BodyDataSheetState();
}

class _BodyDataSheetState extends ConsumerState<_BodyDataSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _weightCtrl;
  late final TextEditingController _heightCtrl;
  late final TextEditingController _ageCtrl;
  late final TextEditingController _bodyFatCtrl;
  late String _sex;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.initialSettings;
    _weightCtrl = TextEditingController(
      text: formatPtBrDecimal(s.weightKg, trimTrailingZero: false),
    );
    _heightCtrl = TextEditingController(text: '${s.heightCm}');
    _ageCtrl = TextEditingController(text: '${s.age}');
    _bodyFatCtrl = TextEditingController(
      text: s.bodyFatPercent != null
          ? formatPtBrDecimal(s.bodyFatPercent!, trimTrailingZero: false)
          : '',
    );
    _sex = s.biologicalSex;
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    _heightCtrl.dispose();
    _ageCtrl.dispose();
    _bodyFatCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSaving = true);

    try {
      final w = parsePtBrDouble(_weightCtrl.text);
      final h = int.tryParse(_heightCtrl.text.trim());
      final a = int.tryParse(_ageCtrl.text.trim());
      final bfRaw = _bodyFatCtrl.text.trim();
      final bf = bfRaw.isEmpty ? null : parsePtBrDouble(bfRaw);

      final weightChanged = w != null && w != widget.initialSettings.weightKg;

      ref
          .read(userSettingsProvider.notifier)
          .updateBodyData(
            biologicalSex: _sex,
            weightKg: w,
            heightCm: h,
            age: a,
            bodyFatPercent: bf,
            clearBodyFat: bfRaw.isEmpty,
          );
      unawaited(
        ref.read(profileControllerProvider.notifier).syncSettingsToRemote(),
      );

      if (w != null && (weightChanged || widget.forceRecordWeight)) {
        final upsertWeight = ref.read(upsertDailyWeightUseCaseProvider);
        if (upsertWeight != null) {
          final result = await upsertWeight.execute(
            weightKg: w,
            measuredAt: ref.read(appClockProvider)(),
          );
          result.fold(
            (_) {},
            (failure) => appErrorLogger(
              failure,
              stackTrace: failure.stackTrace,
              context: 'ProfileScreen.BodyDataSheet.upsertDailyWeight',
            ),
          );
          ref.invalidate(weightHistoryProvider);
          ref.invalidate(weightStatsProvider);
        }
      }

      if (mounted) {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: context.appSpacing.space8,
            runSpacing: context.appSpacing.space8,
            children: [
              _SexPill(
                label: 'Masculino',
                selected: _sex == 'M',
                onTap: () => setState(() => _sex = 'M'),
              ),
              _SexPill(
                label: 'Feminino',
                selected: _sex == 'F',
                onTap: () => setState(() => _sex = 'F'),
              ),
            ],
          ),
          AppSpacing.verticalGap8,
          AppInput(
            label: 'Peso (kg)',
            hint: 'Ex: 78,5',
            controller: _weightCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [PtBrDecimalInputFormatter(maxDecimalDigits: 1)],
            textInputAction: TextInputAction.next,
            validator: (v) {
              final parsed = parsePtBrDouble(v);
              if (parsed == null || parsed < 20 || parsed > 400) {
                return 'Informe um peso entre 20 e 400 kg';
              }
              return null;
            },
          ),
          AppSpacing.verticalGap8,
          LayoutBuilder(
            builder: (context, constraints) {
              final heightField = AppInput(
                label: 'Altura (cm)',
                hint: 'Ex: 178',
                controller: _heightCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.next,
                validator: (v) {
                  final parsed = int.tryParse(v?.trim() ?? '');
                  if (parsed == null || parsed < 100 || parsed > 250) {
                    return 'Informe uma altura entre 100 e 250 cm';
                  }
                  return null;
                },
              );
              final ageField = AppInput(
                label: 'Idade (anos)',
                hint: 'Ex: 27',
                controller: _ageCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.next,
                validator: (v) {
                  final parsed = int.tryParse(v?.trim() ?? '');
                  if (parsed == null || parsed < 12 || parsed > 100) {
                    return 'Informe uma idade entre 12 e 100 anos';
                  }
                  return null;
                },
              );
              final stackVertically =
                  constraints.maxWidth < 260 ||
                  MediaQuery.textScalerOf(context).scale(1) >= 1.5;
              if (stackVertically) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [heightField, AppSpacing.verticalGap8, ageField],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: heightField),
                  const SizedBox(width: 12),
                  Expanded(child: ageField),
                ],
              );
            },
          ),
          AppSpacing.verticalGap8,
          AppInput(
            label: '% de gordura (opcional)',
            hint: 'Ex: 15,0',
            controller: _bodyFatCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [PtBrDecimalInputFormatter(maxDecimalDigits: 1)],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            validator: (v) {
              final trimmed = v?.trim() ?? '';
              if (trimmed.isEmpty) return null;
              final parsed = parsePtBrDouble(trimmed);
              if (parsed == null || parsed < 3 || parsed > 60) {
                return 'Informe entre 3% e 60%';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          AppButton.primary(
            label: 'Salvar',
            isLoading: _isSaving,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class _SexPill extends StatelessWidget {
  const _SexPill({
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
            constraints: const BoxConstraints(minHeight: 48, minWidth: 96),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            alignment: Alignment.center,
            child: Text(
              label,
              style: context.textTheme.labelMedium?.copyWith(
                color: selected ? colors.background : colors.textPrimary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
