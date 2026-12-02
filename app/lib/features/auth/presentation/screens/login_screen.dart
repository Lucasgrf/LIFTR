import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:personal_fitness_os/core/constants/supabase_config.dart';
import 'package:personal_fitness_os/core/errors/failures.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/extensions/context_extensions.dart';
import 'package:personal_fitness_os/core/network/network_info.dart';
import 'package:personal_fitness_os/core/theme/app_colors.dart';
import 'package:personal_fitness_os/core/theme/app_radius.dart';
import 'package:personal_fitness_os/core/theme/app_spacing.dart';
import 'package:personal_fitness_os/core/widgets/app_button.dart';
import 'package:personal_fitness_os/core/widgets/app_input.dart';
import 'package:personal_fitness_os/core/widgets/liftr_brand_mark.dart';
import 'package:personal_fitness_os/core/widgets/liftr_sheet.dart';
import 'package:personal_fitness_os/core/widgets/responsive_container.dart';
import 'package:personal_fitness_os/features/profile/presentation/providers/profile_providers.dart';
import 'package:personal_fitness_os/routing/app_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef PasswordResetSender = Future<void> Function(String email);
typedef ConfirmationResender = Future<void> Function(String email);

final passwordResetSenderProvider = Provider<PasswordResetSender>((ref) {
  return (email) async {
    if (!SupabaseConfig.isConfigured) return;
    await Supabase.instance.client.auth.resetPasswordForEmail(
      email,
      redirectTo: SupabaseConfig.passwordResetRedirectUrl,
    );
  };
});

final confirmationResenderProvider = Provider<ConfirmationResender>((ref) {
  return (email) async {
    if (!SupabaseConfig.isConfigured) return;
    await Supabase.instance.client.auth.resend(
      type: OtpType.signup,
      email: email,
      emailRedirectTo: SupabaseConfig.authCallbackRedirectUrl,
    );
  };
});

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _showForgotPasswordSheet() async {
    await showLiftrSheet<void>(
      context: context,
      title: 'Redefinir senha',
      builder: (_) => _EmailLinkSheet(
        prompt:
            'Informe o e-mail da sua conta para receber o link de recuperação.',
        sentMessage:
            'Se houver uma conta com esse e-mail, enviaremos um link para redefinir sua senha.',
        logContext: 'ForgotPasswordSheet._submit',
        initialEmail: _emailController.text.trim(),
        onSend: ref.read(passwordResetSenderProvider),
      ),
    );
  }

  Future<void> _showResendConfirmationSheet() async {
    await showLiftrSheet<void>(
      context: context,
      title: 'Reenviar confirmação',
      builder: (_) => _EmailLinkSheet(
        prompt:
            'Informe o e-mail cadastrado para receber um novo link de confirmação.',
        sentMessage:
            'Se houver um cadastro pendente para esse e-mail, enviaremos um novo link de confirmação.',
        logContext: 'ResendConfirmationSheet._submit',
        initialEmail: _emailController.text.trim(),
        onSend: ref.read(confirmationResenderProvider),
      ),
    );
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      String? signedInUserId;
      if (SupabaseConfig.isConfigured) {
        final response = await Supabase.instance.client.auth.signInWithPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
        signedInUserId = response.user?.id;
      }
      if (!mounted) return;
      TextInput.finishAutofillContext();
      syncActiveAuthSession(
        ref,
        isLoggedIn: true,
        overrideUserId: signedInUserId,
      );
      unawaited(ref.read(profileControllerProvider.notifier).loadProfile());
      context.go('/');
    } catch (e, st) {
      if (!mounted) return;
      context.showSnackBar(
        userFacingMessage(e, stackTrace: st, context: 'LoginScreen._submit'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final radius = context.appRadius;
    final spacing = context.appSpacing;
    final recoveryError = ref.watch(passwordRecoveryErrorProvider);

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
                    Text('Entrar', style: context.textTheme.displaySmall),
                    const SizedBox(height: 8),
                    Text(
                      'Seu próximo treino, sem calendário fixo.',
                      style: context.textTheme.bodyLarge?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 32),
                    if (recoveryError != null) ...[
                      Container(
                        padding: EdgeInsets.all(spacing.space16),
                        decoration: BoxDecoration(
                          color: colors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(radius.xl),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              recoveryError,
                              style: context.textTheme.bodyMedium?.copyWith(
                                color: colors.textPrimary,
                              ),
                            ),
                            AppSpacing.verticalGap8,
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                AppButton.text(
                                  label: 'Solicitar novo link',
                                  onPressed: () {
                                    ref
                                            .read(
                                              passwordRecoveryErrorProvider
                                                  .notifier,
                                            )
                                            .state =
                                        null;
                                    _showForgotPasswordSheet();
                                  },
                                ),
                                AppButton.text(
                                  label: 'Reenviar confirmação',
                                  onPressed: () {
                                    ref
                                            .read(
                                              passwordRecoveryErrorProvider
                                                  .notifier,
                                            )
                                            .state =
                                        null;
                                    _showResendConfirmationSheet();
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      AppSpacing.verticalGap16,
                    ],
                    AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppInput(
                            label: 'E-mail',
                            hint: 'voce@exemplo.com',
                            controller: _emailController,
                            focusNode: _emailFocus,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.email],
                            onFieldSubmitted: (_) =>
                                _passwordFocus.requestFocus(),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Informe seu e-mail';
                              }
                              if (!value.contains('@')) {
                                return 'Informe um e-mail válido';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          AppInput(
                            label: 'Senha',
                            hint: '••••••••',
                            controller: _passwordController,
                            focusNode: _passwordFocus,
                            obscureText: true,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.password],
                            onFieldSubmitted: (_) => _submit(),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Informe sua senha';
                              }
                              if (value.length < 6) {
                                return 'Mínimo de 6 caracteres';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: AppButton.text(
                        label: 'Esqueci minha senha',
                        onPressed: _isLoading ? null : _showForgotPasswordSheet,
                      ),
                    ),
                    const SizedBox(height: 18),
                    AppButton.primary(
                      label: 'Entrar',
                      isLoading: _isLoading,
                      onPressed: _submit,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Ainda não tem conta?',
                          style: context.textTheme.bodyMedium?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                        AppButton.text(
                          label: 'Criar conta',
                          onPressed: _isLoading
                              ? null
                              : () => context.go('/register'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      '100% offline-first · Seus treinos ficam salvos localmente no aparelho.',
                      textAlign: TextAlign.center,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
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

class _EmailLinkSheet extends StatefulWidget {
  const _EmailLinkSheet({
    required this.prompt,
    required this.sentMessage,
    required this.logContext,
    required this.initialEmail,
    required this.onSend,
  });

  final String prompt;
  final String sentMessage;
  final String logContext;
  final String initialEmail;
  final Future<void> Function(String email) onSend;

  @override
  State<_EmailLinkSheet> createState() => _EmailLinkSheetState();
}

class _EmailLinkSheetState extends State<_EmailLinkSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController = TextEditingController(
    text: widget.initialEmail,
  );
  bool _isSubmitting = false;
  bool _sent = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  bool _isTransientDeliveryError(Object error) {
    if (error is NetworkFailure ||
        error is SocketException ||
        error is TimeoutException ||
        isNetworkError(error)) {
      return true;
    }
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      return error.statusCode == '429' || msg.contains('rate limit');
    }
    return false;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      await widget.onSend(_emailController.text.trim());
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _sent = true;
      });
    } catch (e, st) {
      appErrorLogger(e, stackTrace: st, context: widget.logContext);
      if (!mounted) return;
      if (_isTransientDeliveryError(e)) {
        setState(() {
          _isSubmitting = false;
          _errorMessage = userFacingMessage(
            e,
            stackTrace: st,
            context: widget.logContext,
            logError: false,
          );
        });
      } else {
        setState(() {
          _isSubmitting = false;
          _sent = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    if (_sent) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.sentMessage,
            style: context.textTheme.bodyMedium?.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 20),
          AppButton.primary(
            label: 'Fechar',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      );
    }

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.prompt,
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          AppInput(
            label: 'E-mail',
            hint: 'voce@exemplo.com',
            controller: _emailController,
            enabled: !_isSubmitting,
            autofocus: widget.initialEmail.isEmpty,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            errorText: _errorMessage,
            onFieldSubmitted: (_) => _submit(),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Informe seu e-mail';
              }
              if (!value.contains('@')) {
                return 'Informe um e-mail válido';
              }
              return null;
            },
          ),
          const SizedBox(height: 20),
          AppButton.primary(
            label: _isSubmitting ? 'Enviando...' : 'Enviar link',
            isLoading: _isSubmitting,
            onPressed: _submit,
          ),
          const SizedBox(height: 8),
          AppButton.text(
            label: 'Cancelar',
            onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
