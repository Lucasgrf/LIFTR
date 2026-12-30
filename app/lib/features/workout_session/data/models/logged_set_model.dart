import 'dart:convert';

import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/logged_set.dart';

/// DTO for `logged_sets` table in Supabase.
class LoggedSetModel {
  const LoggedSetModel({
    required this.id,
    required this.sessionExerciseId,
    required this.setNumber,
    this.setType = 'working',
    required this.weightKg,
    required this.repsCompleted,
    this.durationSeconds,
    this.rirActual,
    this.rpeActual,
    this.restSecondsActual,
    this.executionQuality,
    this.isWarmup = false,
    this.isFailure = false,
    this.notes,
    this.dropSets = const [],
    this.completedAt,
  });

  static const String dropMarkerPrefix = '__DROPS__:';
  static const String durationMarkerPrefix = '__DUR_SEC__:';
  static const String failureMarkerPrefix = '__FAIL__:';

  final String id;
  final String sessionExerciseId;
  final int setNumber;
  final String setType;
  final double weightKg;
  final int repsCompleted;
  final int? durationSeconds;
  final int? rirActual;
  final double? rpeActual;
  final int? restSecondsActual;
  final String? executionQuality;
  final bool isWarmup;
  final bool isFailure;
  final String? notes;
  final List<DropSetEntry> dropSets;
  final DateTime? completedAt;

  static ({String? cleanNotes, List<DropSetEntry> drops}) extractDropsFromNotes(
    String? rawNotes,
  ) {
    if (rawNotes == null || rawNotes.isEmpty) {
      return (cleanNotes: rawNotes, drops: const []);
    }
    final markerIdx = rawNotes.indexOf(dropMarkerPrefix);
    if (markerIdx == -1) {
      return (cleanNotes: rawNotes, drops: const []);
    }
    final before = rawNotes.substring(0, markerIdx).trimRight();
    final afterMarker = rawNotes.substring(markerIdx + dropMarkerPrefix.length);
    final newlineIdx = afterMarker.indexOf('\n');
    final jsonPart =
        (newlineIdx == -1 ? afterMarker : afterMarker.substring(0, newlineIdx))
            .trim();
    final trailing =
        newlineIdx == -1 ? '' : afterMarker.substring(newlineIdx + 1).trim();
    final combinedClean = [
      if (before.isNotEmpty) before,
      if (trailing.isNotEmpty) trailing,
    ].join('\n');

    try {
      final decoded = jsonDecode(jsonPart);
      if (decoded is List) {
        final drops = decoded
            .whereType<Map>()
            .map((e) => DropSetEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        return (
          cleanNotes: combinedClean.isEmpty ? null : combinedClean,
          drops: drops,
        );
      }
    } catch (_) {}
    return (cleanNotes: rawNotes, drops: const []);
  }

  static String? attachDropsMarkerToNotes(
    String? cleanNotes,
    List<DropSetEntry> drops,
  ) {
    final trimmed = cleanNotes?.trim();
    if (drops.isEmpty) {
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    }
    final encoded = jsonEncode(drops.map((d) => d.toJson()).toList());
    if (trimmed == null || trimmed.isEmpty) {
      return '$dropMarkerPrefix$encoded';
    }
    return '$trimmed\n$dropMarkerPrefix$encoded';
  }

  static ({String? cleanNotes, int? durationSeconds}) extractDurationFromNotes(
    String? rawNotes,
  ) {
    if (rawNotes == null || rawNotes.isEmpty) {
      return (cleanNotes: rawNotes, durationSeconds: null);
    }
    final markerIdx = rawNotes.indexOf(durationMarkerPrefix);
    if (markerIdx == -1) {
      return (cleanNotes: rawNotes, durationSeconds: null);
    }
    final before = rawNotes.substring(0, markerIdx).trimRight();
    final afterMarker =
        rawNotes.substring(markerIdx + durationMarkerPrefix.length);
    final newlineIdx = afterMarker.indexOf('\n');
    final numPart =
        (newlineIdx == -1 ? afterMarker : afterMarker.substring(0, newlineIdx))
            .trim();
    final trailing =
        newlineIdx == -1 ? '' : afterMarker.substring(newlineIdx + 1).trim();
    final parsed = int.tryParse(numPart);
    if (parsed == null || parsed < 0) {
      return (cleanNotes: rawNotes, durationSeconds: null);
    }
    final combinedClean = [
      if (before.isNotEmpty) before,
      if (trailing.isNotEmpty) trailing,
    ].join('\n');
    return (
      cleanNotes: combinedClean.isEmpty ? null : combinedClean,
      durationSeconds: parsed,
    );
  }

  static String? attachDurationMarkerToNotes(
    String? cleanNotes,
    int? durationSeconds,
  ) {
    final trimmed = cleanNotes?.trim();
    if (durationSeconds == null || durationSeconds <= 0) {
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    }
    if (trimmed == null || trimmed.isEmpty) {
      return '$durationMarkerPrefix$durationSeconds';
    }
    return '$trimmed\n$durationMarkerPrefix$durationSeconds';
  }

  static ({String? cleanNotes, bool isFailure}) extractFailureFromNotes(
    String? rawNotes,
  ) {
    if (rawNotes == null || rawNotes.isEmpty) {
      return (cleanNotes: rawNotes, isFailure: false);
    }
    final markerIdx = rawNotes.indexOf(failureMarkerPrefix);
    if (markerIdx == -1) {
      return (cleanNotes: rawNotes, isFailure: false);
    }
    final before = rawNotes.substring(0, markerIdx).trimRight();
    final afterMarker =
        rawNotes.substring(markerIdx + failureMarkerPrefix.length);
    final newlineIdx = afterMarker.indexOf('\n');
    final flagPart =
        (newlineIdx == -1 ? afterMarker : afterMarker.substring(0, newlineIdx))
            .trim();
    final trailing =
        newlineIdx == -1 ? '' : afterMarker.substring(newlineIdx + 1).trim();
    final combinedClean = [
      if (before.isNotEmpty) before,
      if (trailing.isNotEmpty) trailing,
    ].join('\n');
    return (
      cleanNotes: combinedClean.isEmpty ? null : combinedClean,
      isFailure: flagPart == '1' || flagPart.toLowerCase() == 'true',
    );
  }

  static String? attachFailureMarkerToNotes(
    String? cleanNotes,
    bool isFailure,
  ) {
    final base = extractFailureFromNotes(cleanNotes).cleanNotes?.trim();
    if (!isFailure) {
      return (base == null || base.isEmpty) ? null : base;
    }
    if (base == null || base.isEmpty) {
      return '${failureMarkerPrefix}1';
    }
    return '$base\n${failureMarkerPrefix}1';
  }

  static List<DropSetEntry> _parseDropSets(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => DropSetEntry.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  factory LoggedSetModel.fromJson(Map<String, dynamic> json) {
    final columnDrops = _parseDropSets(json['drop_sets']);
    final notesParsed = extractDropsFromNotes(json['notes'] as String?);
    final durationParsed = extractDurationFromNotes(notesParsed.cleanNotes);
    final failureParsed = extractFailureFromNotes(durationParsed.cleanNotes);
    final resolvedDrops =
        columnDrops.isNotEmpty ? columnDrops : notesParsed.drops;
    final resolvedDuration =
        (json['duration_seconds'] as num?)?.toInt() ??
        durationParsed.durationSeconds;

    return LoggedSetModel(
      id: json['id'] as String,
      sessionExerciseId: json['session_exercise_id'] as String,
      setNumber: json['set_number'] as int? ?? 1,
      setType: json['set_type'] as String? ?? 'working',
      weightKg: (json['weight_kg'] as num?)?.toDouble() ?? 0.0,
      repsCompleted: json['reps_completed'] as int? ?? 0,
      durationSeconds: resolvedDuration,
      rirActual: json['rir_actual'] as int?,
      rpeActual: (json['rpe_actual'] as num?)?.toDouble(),
      restSecondsActual: json['rest_seconds_actual'] as int?,
      executionQuality: json['execution_quality'] as String?,
      isWarmup: json['is_warmup'] as bool? ?? false,
      isFailure: failureParsed.isFailure,
      notes: failureParsed.cleanNotes,
      dropSets: resolvedDrops,
      completedAt: json['completed_at'] != null
          ? DateTime.tryParse(json['completed_at'] as String)?.toLocal()
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    final encodedNotes = attachFailureMarkerToNotes(notes, isFailure);
    return {
      'id': id,
      'session_exercise_id': sessionExerciseId,
      'set_number': setNumber,
      'set_type': setType,
      'weight_kg': weightKg,
      'reps_completed': repsCompleted,
      if (durationSeconds != null) 'duration_seconds': durationSeconds,
      if (rirActual != null) 'rir_actual': rirActual,
      if (rpeActual != null) 'rpe_actual': rpeActual,
      if (restSecondsActual != null) 'rest_seconds_actual': restSecondsActual,
      if (executionQuality != null) 'execution_quality': executionQuality,
      'is_warmup': isWarmup,
      if (encodedNotes != null) 'notes': encodedNotes,
      if (dropSets.isNotEmpty)
        'drop_sets': dropSets.map((d) => d.toJson()).toList(),
      if (completedAt != null)
        'completed_at': completedAt!.toUtc().toIso8601String(),
    };
  }

  static SetType parseSetType(String raw) {
    switch (raw.toLowerCase()) {
      case 'mobility':
        return SetType.mobility;
      case 'warmup':
        return SetType.warmup;
      case 'ramp_up':
      case 'rampup':
        return SetType.rampUp;
      case 'working':
        return SetType.working;
      case 'drop_set':
      case 'dropset':
        return SetType.dropSet;
      case 'myo_rep':
      case 'myorep':
        return SetType.myoRep;
      default:
        return SetType.working;
    }
  }

  static String setTypeToString(SetType type) {
    switch (type) {
      case SetType.mobility:
        return 'mobility';
      case SetType.warmup:
        return 'warmup';
      case SetType.rampUp:
        return 'ramp_up';
      case SetType.working:
        return 'working';
      case SetType.dropSet:
        return 'drop_set';
      case SetType.myoRep:
        return 'myo_rep';
    }
  }

  static ExecutionQuality? parseExecutionQuality(String? raw) {
    if (raw == null) return null;
    switch (raw.toLowerCase()) {
      case 'poor':
        return ExecutionQuality.poor;
      case 'fair':
      case 'acceptable':
        return ExecutionQuality.fair;
      case 'good':
        return ExecutionQuality.good;
      case 'excellent':
      case 'perfect':
        return ExecutionQuality.excellent;
      default:
        return null;
    }
  }

  static String? executionQualityToString(ExecutionQuality? quality) {
    if (quality == null) return null;
    return quality.name;
  }

  LoggedSet toDomain() {
    return LoggedSet(
      id: id,
      sessionExerciseId: sessionExerciseId,
      setNumber: setNumber,
      setType: parseSetType(setType),
      weightKg: weightKg,
      repsCompleted: repsCompleted,
      durationSeconds: durationSeconds,
      rirActual: rirActual,
      rpeActual: rpeActual,
      restSecondsActual: restSecondsActual,
      executionQuality: parseExecutionQuality(executionQuality),
      isWarmup: isWarmup,
      isFailure: isFailure,
      notes: notes,
      dropSets: dropSets,
      completedAt: completedAt,
    );
  }

  factory LoggedSetModel.fromDomain(LoggedSet entity) {
    return LoggedSetModel(
      id: entity.id,
      sessionExerciseId: entity.sessionExerciseId,
      setNumber: entity.setNumber,
      setType: setTypeToString(entity.setType),
      weightKg: entity.weightKg,
      repsCompleted: entity.repsCompleted,
      durationSeconds: entity.durationSeconds,
      rirActual: entity.rirActual,
      rpeActual: entity.rpeActual,
      restSecondsActual: entity.restSecondsActual,
      executionQuality: executionQualityToString(entity.executionQuality),
      isWarmup: entity.isWarmup,
      isFailure: entity.isFailure,
      notes: entity.notes,
      dropSets: entity.dropSets,
      completedAt: entity.completedAt,
    );
  }

  LoggedSetModel copyWith({
    String? id,
    String? sessionExerciseId,
    int? setNumber,
    String? setType,
    double? weightKg,
    int? repsCompleted,
    int? durationSeconds,
    int? rirActual,
    double? rpeActual,
    int? restSecondsActual,
    String? executionQuality,
    bool? isWarmup,
    bool? isFailure,
    String? notes,
    List<DropSetEntry>? dropSets,
    DateTime? completedAt,
  }) {
    return LoggedSetModel(
      id: id ?? this.id,
      sessionExerciseId: sessionExerciseId ?? this.sessionExerciseId,
      setNumber: setNumber ?? this.setNumber,
      setType: setType ?? this.setType,
      weightKg: weightKg ?? this.weightKg,
      repsCompleted: repsCompleted ?? this.repsCompleted,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      rirActual: rirActual ?? this.rirActual,
      rpeActual: rpeActual ?? this.rpeActual,
      restSecondsActual: restSecondsActual ?? this.restSecondsActual,
      executionQuality: executionQuality ?? this.executionQuality,
      isWarmup: isWarmup ?? this.isWarmup,
      isFailure: isFailure ?? this.isFailure,
      notes: notes ?? this.notes,
      dropSets: dropSets ?? this.dropSets,
      completedAt: completedAt ?? this.completedAt,
    );
  }
}
