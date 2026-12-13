import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:personal_fitness_os/core/constants/supabase_config.dart';
import 'package:personal_fitness_os/core/errors/user_facing_message.dart';
import 'package:personal_fitness_os/core/network/network_info.dart';
import 'package:personal_fitness_os/features/training/domain/entities/ai_generated_plan.dart';
import 'package:personal_fitness_os/features/training/domain/entities/ai_workout_request.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum AiWorkoutErrorCode {
  keyNotConfigured,
  functionNotDeployed,
  unauthorized,
  rateLimited,
  network,
  invalidResponse,
  unknown,
}

class AiWorkoutException implements Exception {
  const AiWorkoutException({
    required this.code,
    required this.message,
  });

  final AiWorkoutErrorCode code;
  final String message;

  @override
  String toString() => message;
}

abstract class AiWorkoutRemoteDataSource {
  Future<GeneratedTrainingPlan> generatePlan(AiWorkoutRequest request);
}

GeneratedTrainingPlan _parseGeneratedPlanData(dynamic rawData) {
  final Map<String, dynamic> dataMap;
  if (rawData is Map<String, dynamic>) {
    dataMap = rawData;
  } else if (rawData is Map) {
    dataMap = Map<String, dynamic>.from(rawData);
  } else if (rawData is String && rawData.trim().isNotEmpty) {
    final decoded = jsonDecode(rawData);
    if (decoded is! Map) {
      throw const AiWorkoutException(
        code: AiWorkoutErrorCode.invalidResponse,
        message: 'A IA retornou uma resposta em formato inesperado.',
      );
    }
    dataMap = Map<String, dynamic>.from(decoded);
  } else {
    throw const AiWorkoutException(
      code: AiWorkoutErrorCode.invalidResponse,
      message: 'Resposta vazia recebida do gerador de treinos.',
    );
  }

  final planMap = dataMap['plan'];
  if (planMap is! Map) {
    throw const AiWorkoutException(
      code: AiWorkoutErrorCode.invalidResponse,
      message: 'O programa gerado não pôde ser interpretado.',
    );
  }

  final plan = GeneratedTrainingPlan.fromJson(
    Map<String, dynamic>.from(planMap),
  );
  if (plan.workouts.isEmpty) {
    throw const AiWorkoutException(
      code: AiWorkoutErrorCode.invalidResponse,
      message: 'A IA não retornou sessões válidas. Tente gerar novamente.',
    );
  }
  return plan;
}

AiWorkoutException _mapHttpErrorPayload(int status, dynamic details) {
  String? errorCode;
  String? serverMessage;
  if (details is Map) {
    errorCode = details['error']?.toString();
    serverMessage = details['message']?.toString();
  } else if (details is String && details.trim().startsWith('{')) {
    try {
      final parsed = jsonDecode(details);
      if (parsed is Map) {
        errorCode = parsed['error']?.toString();
        serverMessage = parsed['message']?.toString();
      }
    } catch (_) {}
  }

  if (status == 429 ||
      errorCode == 'DEMO_RATE_LIMIT' ||
      errorCode == 'AI_QUOTA_EXCEEDED') {
    return AiWorkoutException(
      code: AiWorkoutErrorCode.rateLimited,
      message: serverMessage?.trim().isNotEmpty == true
          ? serverMessage!
          : 'Limite temporário de gerações com IA atingido. Aguarde alguns instantes e tente novamente.',
    );
  }

  if (status == 503 || errorCode == 'GEMINI_KEY_NOT_CONFIGURED') {
    return const AiWorkoutException(
      code: AiWorkoutErrorCode.keyNotConfigured,
      message:
          'A geração automática de treinos com IA está temporariamente indisponível no servidor.',
    );
  }

  if (status == 404) {
    return const AiWorkoutException(
      code: AiWorkoutErrorCode.functionNotDeployed,
      message:
          'A Edge Function "generate-workout-plan" ainda não foi publicada no Supabase. Faça o deploy da função para usar o gerador com IA.',
    );
  }

  if (status == 401 || errorCode == 'UNAUTHORIZED') {
    return const AiWorkoutException(
      code: AiWorkoutErrorCode.unauthorized,
      message:
          'Sua sessão expirou ou você não está autenticado. Entre na sua conta novamente.',
    );
  }

  return AiWorkoutException(
    code: AiWorkoutErrorCode.unknown,
    message: serverMessage?.trim().isNotEmpty == true
        ? serverMessage!
        : 'Erro ao gerar programa com IA (HTTP $status). Tente novamente.',
  );
}

class SupabaseAiWorkoutRemoteDataSource implements AiWorkoutRemoteDataSource {
  const SupabaseAiWorkoutRemoteDataSource([this._client]);

  final SupabaseClient? _client;

  SupabaseClient _resolveClient() {
    final client = _client;
    if (client != null) return client;
    if (!SupabaseConfig.isConfigured) {
      throw const AiWorkoutException(
        code: AiWorkoutErrorCode.network,
        message:
            'Conexão com o Supabase não configurada neste ambiente. Conecte sua conta para usar o gerador com IA.',
      );
    }
    try {
      return Supabase.instance.client;
    } catch (_) {
      throw const AiWorkoutException(
        code: AiWorkoutErrorCode.network,
        message: 'Serviço do Supabase ainda não inicializado.',
      );
    }
  }

  @override
  Future<GeneratedTrainingPlan> generatePlan(AiWorkoutRequest request) async {
    final client = _resolveClient();

    try {
      final response = await client.functions.invoke(
        'generate-workout-plan',
        body: request.toJson(),
      );
      return _parseGeneratedPlanData(response.data);
    } on AiWorkoutException {
      rethrow;
    } on FunctionException catch (e) {
      throw _mapHttpErrorPayload(e.status, e.details);
    } on TimeoutException {
      throw const AiWorkoutException(
        code: AiWorkoutErrorCode.network,
        message:
            'A geração do treino demorou mais que o esperado. Tente novamente em instantes.',
      );
    } catch (e, st) {
      if (isNetworkError(e)) {
        throw const AiWorkoutException(
          code: AiWorkoutErrorCode.network,
          message:
              'Sem conexão com a internet. Verifique sua rede e tente novamente.',
        );
      }
      throw AiWorkoutException(
        code: AiWorkoutErrorCode.unknown,
        message: userFacingMessage(
          e,
          stackTrace: st,
          context: 'SupabaseAiWorkoutRemoteDataSource.generateWorkoutPlan',
        ),
      );
    }
  }
}

/// Calls the live `generate-workout-plan` Edge Function in public demo mode
/// without requiring a personal Supabase login or exposing `service_role`.
class DemoAiWorkoutRemoteDataSource implements AiWorkoutRemoteDataSource {
  DemoAiWorkoutRemoteDataSource({
    http.Client? httpClient,
    this.supabaseUrl,
    this.supabaseAnonKey,
  }) : _httpClient = httpClient;

  final http.Client? _httpClient;
  final String? supabaseUrl;
  final String? supabaseAnonKey;

  @override
  Future<GeneratedTrainingPlan> generatePlan(AiWorkoutRequest request) async {
    final effectiveUrl = (supabaseUrl ?? SupabaseConfig.url).trim();
    final effectiveKey = (supabaseAnonKey ?? SupabaseConfig.anonKey).trim();
    if (effectiveUrl.isEmpty || effectiveKey.isEmpty) {
      throw const AiWorkoutException(
        code: AiWorkoutErrorCode.network,
        message:
            'Geração por IA indisponível neste build local da demo (configure SUPABASE_URL e SUPABASE_ANON_KEY).',
      );
    }

    final baseUrl = effectiveUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$baseUrl/functions/v1/generate-workout-plan');
    final client = _httpClient ?? http.Client();
    final shouldClose = _httpClient == null;

    try {
      final response = await client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'apikey': effectiveKey,
              'Authorization': 'Bearer $effectiveKey',
              'x-liftr-demo': 'true',
            },
            body: jsonEncode(request.toJson()),
          )
          .timeout(const Duration(seconds: 90));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw _mapHttpErrorPayload(response.statusCode, response.body);
      }

      return _parseGeneratedPlanData(response.body);
    } on AiWorkoutException {
      rethrow;
    } on TimeoutException {
      throw const AiWorkoutException(
        code: AiWorkoutErrorCode.network,
        message:
            'A geração do treino demorou mais que o esperado. Tente novamente em instantes.',
      );
    } catch (e, st) {
      if (isNetworkError(e)) {
        throw const AiWorkoutException(
          code: AiWorkoutErrorCode.network,
          message:
              'Sem conexão com a internet. Verifique sua rede e tente novamente.',
        );
      }
      throw AiWorkoutException(
        code: AiWorkoutErrorCode.unknown,
        message: userFacingMessage(
          e,
          stackTrace: st,
          context: 'DemoAiWorkoutRemoteDataSource.generateWorkoutPlan',
        ),
      );
    } finally {
      if (shouldClose) {
        client.close();
      }
    }
  }
}
