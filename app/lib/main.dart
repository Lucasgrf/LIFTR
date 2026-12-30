import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:personal_fitness_os/app.dart';
import 'package:personal_fitness_os/core/constants/app_config.dart';
import 'package:personal_fitness_os/core/constants/supabase_config.dart';
import 'package:personal_fitness_os/core/demo/demo_data_service.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void _installGlobalErrorHandlers() {
  FlutterError.onError = (FlutterErrorDetails details) {
    appErrorLogger(
      details.exception,
      stackTrace: details.stack,
      context: 'FlutterError.${details.library ?? 'framework'}',
    );
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    appErrorLogger(error, stackTrace: stack, context: 'PlatformDispatcher');
    return !kDebugMode;
  };

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: const Color(0xFF151A2E),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                color: Color(0xFFFF8A7A),
                size: 40,
              ),
              const SizedBox(height: 12),
              const Text(
                'Algo deu errado nesta tela.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFF4F5F0),
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                kDebugMode
                    ? details.exceptionAsString()
                    : 'Seus treinos continuam salvos neste aparelho. Feche e reabra a tela.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFA9B0C2),
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  };
}

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      _installGlobalErrorHandlers();

      final initFutures = <Future<Object?>>[
        SharedPreferences.getInstance(),
        initializeDateFormatting('pt_BR', null),
        if (!kIsWeb)
          SystemChrome.setPreferredOrientations(const [
            DeviceOrientation.portraitUp,
          ]),
      ];
      final results = await Future.wait(initFutures);
      final prefs = results.first! as SharedPreferences;

      if (AppConfig.isDemoMode) {
        await DemoDataService.ensureSeeded(prefs);
      } else if (SupabaseConfig.isConfigured) {
        await Supabase.initialize(
          url: SupabaseConfig.url,
          publishableKey: SupabaseConfig.anonKey,
          authOptions: const FlutterAuthClientOptions(
            authFlowType: AuthFlowType.pkce,
          ),
        );
      }

      runApp(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: const App(),
        ),
      );
    },
    (Object error, StackTrace stack) {
      appErrorLogger(error, stackTrace: stack, context: 'runZonedGuarded');
    },
  );
}
