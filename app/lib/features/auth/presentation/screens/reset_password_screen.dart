import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/constants/supabase_config.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_brand_mark.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/routing/app_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef PasswordUpdater = Future<void> Function(String newPassword);

final passwordUpdaterProvider = Provider<PasswordUpdater>((ref) {
  return (newPassword) async {
    if (!SupabaseConfig.isConfigured) return;
    await Supabase.instance.client.auth.updateUser(
      UserAttributes(password: newPassword),
    );
  };
});

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();
  bool _isLoading = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      await ref.read(passwordUpdaterProvider)(_passwordController.text);
      TextInput.finishAutofillContext();
      if (!mounted) return;
      ref.read(passwordRecoveryPendingProvider.notifier).state = false;
      context.showSnackBar('Senha atualizada com sucesso.');
      final isLoggedIn = ref.read(authStateProvider);
      context.go(isLoggedIn ? '/' : '/login');
    } catch (e, st) {
      if (!mounted) return;
      final message = userFacingMessage(
        e,
        stackTrace: st,
        context: 'ResetPasswordScreen._submit',
      );
      if (isExpiredOrUsedAuthLinkError(e)) {
        ref.read(passwordRecoveryPendingProvider.notifier).state = false;
        ref.read(passwordRecoveryErrorProvider.notifier).state = message;
        context.go('/login');
        return;
      }
      context.showSnackBar(message, isError: true);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _cancelRecovery() {
    if (_isLoading) return;
    ref.read(passwordRecoveryPendingProvider.notifier).state = false;
    context.go('/login');
  }

  bool _hasActiveRecoverySession() {
    if (!SupabaseConfig.isConfigured) return true;
    if (ref.watch(passwordRecoveryPendingProvider)) return true;
    try {
      return Supabase.instance.client.auth.currentSession != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final spacing = context.appSpacing;
    final hasSession = _hasActiveRecoverySession();

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: ResponsiveContainer(
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: LiftrWordmark(),
                    ),
                    const SizedBox(height: 18),
                    Text('Nova senha', style: context.textTheme.displaySmall),
                    const SizedBox(height: 8),
                    Text(
                      'Defina sua nova senha para voltar aos treinos.',
                      style: context.textTheme.bodyLarge?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    AppSpacing.verticalGap24,
                    if (!hasSession) ...[
                      Container(
                        padding: EdgeInsets.all(spacing.space16),
                        decoration: BoxDecoration(
                          color: colors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(radius.xl),
                        ),
                        child: Text(
                          'Link de recuperação ausente ou expirado. Volte ao login para solicitar um novo link.',
                          style: context.textTheme.bodyMedium?.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      AppSpacing.verticalGap20,
                    ],
                    AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppInput(
                            label: 'Nova senha',
                            hint: 'Mínimo 6 caracteres',
                            controller: _passwordController,
                            focusNode: _passwordFocus,
                            obscureText: true,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.newPassword],
                            onFieldSubmitted: (_) =>
                                _confirmFocus.requestFocus(),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Informe sua nova senha';
                              }
                              if (value.length < 6) {
                                return 'A senha deve ter ao menos 6 caracteres';
                              }
                              return null;
                            },
                          ),
                          AppSpacing.verticalGap16,
                          AppInput(
                            label: 'Confirmar nova senha',
                            hint: 'Repita a nova senha',
                            controller: _confirmController,
                            focusNode: _confirmFocus,
                            obscureText: true,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.newPassword],
                            onFieldSubmitted: (_) => _submit(),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Confirme sua nova senha';
                              }
                              if (value != _passwordController.text) {
                                return 'As senhas não coincidem';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.verticalGap24,
                    AppButton.primary(
                      label: 'Salvar nova senha',
                      isLoading: _isLoading,
                      onPressed: _isLoading ? null : _submit,
                    ),
                    AppSpacing.verticalGap12,
                    Center(
                      child: AppButton.text(
                        label: 'Voltar ao login',
                        onPressed: _isLoading ? null : _cancelRecovery,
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
