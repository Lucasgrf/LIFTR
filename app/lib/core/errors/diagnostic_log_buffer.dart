import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Single structured diagnostic entry captured inside [DiagnosticLogBuffer].
@immutable
class DiagnosticLogEntry {
  const DiagnosticLogEntry({
    required this.timestamp,
    required this.level,
    required this.context,
    required this.errorType,
    required this.message,
    this.stackTrace,
  });

  final DateTime timestamp;
  final String level;
  final String context;
  final String errorType;
  final String message;
  final String? stackTrace;

  Map<String, dynamic> toJson() => {
    'timestamp': timestamp.toUtc().toIso8601String(),
    'level': level,
    'context': context,
    'error_type': errorType,
    'message': message,
    if (stackTrace != null && stackTrace!.isNotEmpty) 'stack_trace': stackTrace,
  };
}

/// Zero-dependency, zero-cost in-memory ring buffer of recent runtime errors
/// with automatic PII/secret redaction for solo-maintainer diagnostics.
class DiagnosticLogBuffer {
  DiagnosticLogBuffer({this.maxEntries = 200});

  static final DiagnosticLogBuffer instance = DiagnosticLogBuffer();

  final int maxEntries;
  final Queue<DiagnosticLogEntry> _entries = Queue<DiagnosticLogEntry>();

  static final RegExp _bearerRegex = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );
  static final RegExp _jwtRegex = RegExp(
    r'\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{6,}\b',
  );
  static final RegExp _emailRegex = RegExp(
    r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b',
  );
  static final RegExp _secretParamRegex = RegExp(
    r'(apikey|api_key|key|token|password)=[^&\s]+',
    caseSensitive: false,
  );

  /// Redacts tokens, JWTs, emails, and query-param secrets before storage.
  static String sanitize(String input, {int maxLength = 600}) {
    var out = input
        .replaceAll(_bearerRegex, 'Bearer [REDACTED]')
        .replaceAll(_jwtRegex, '[JWT_REDACTED]')
        .replaceAll(_emailRegex, '[EMAIL_REDACTED]')
        .replaceAllMapped(_secretParamRegex, (m) => '${m.group(1)}=[REDACTED]');
    if (out.length > maxLength) {
      out = '${out.substring(0, maxLength)}…';
    }
    return out;
  }

  List<DiagnosticLogEntry> get entries =>
      List<DiagnosticLogEntry>.unmodifiable(_entries);

  int get length => _entries.length;

  void record({
    required Object error,
    StackTrace? stackTrace,
    String? context,
    String level = 'error',
  }) {
    final trimmedStack = stackTrace == null
        ? null
        : sanitize(stackTrace.toString(), maxLength: 1200);
    _entries.addLast(
      DiagnosticLogEntry(
        timestamp: DateTime.now().toUtc(),
        level: level,
        context: context?.trim().isNotEmpty == true
            ? sanitize(context!.trim(), maxLength: 120)
            : 'app',
        errorType: error.runtimeType.toString(),
        message: sanitize(error.toString(), maxLength: 600),
        stackTrace: trimmedStack,
      ),
    );
    while (_entries.length > maxEntries) {
      _entries.removeFirst();
    }
  }

  void clear() {
    _entries.clear();
  }

  /// Builds a privacy-safe JSON diagnostic bundle (no PII, no workout data).
  String buildDiagnosticsReport({
    required String appVersion,
    required int pendingSessionOps,
    required int pendingWeightOps,
    required bool isDemoMode,
    String? platform,
  }) {
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'liftr',
      'report_type': 'diagnostics',
      'generated_at': DateTime.now().toUtc().toIso8601String(),
      'app_version': appVersion,
      'platform': platform ?? defaultTargetPlatform.name,
      'is_demo_mode': isDemoMode,
      'release_mode': kReleaseMode,
      'outbox': {
        'pending_session_ops': pendingSessionOps,
        'pending_weight_ops': pendingWeightOps,
      },
      'events_count': _entries.length,
      'events': [for (final e in _entries) e.toJson()],
    });
  }
}
