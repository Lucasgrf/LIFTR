import 'package:flutter/foundation.dart';

/// Offline-first body circumference measurement record (`cm`).
@immutable
class BodyMeasurementEntry {
  const BodyMeasurementEntry({
    required this.id,
    required this.measuredAt,
    this.waistCm,
    this.armCm,
    this.chestCm,
    this.thighCm,
    this.notes,
  });

  final String id;
  final DateTime measuredAt;
  final double? waistCm;
  final double? armCm;
  final double? chestCm;
  final double? thighCm;
  final String? notes;

  bool get hasAnyValue =>
      waistCm != null || armCm != null || chestCm != null || thighCm != null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'measured_at': measuredAt.toUtc().toIso8601String(),
        if (waistCm != null) 'waist_cm': waistCm,
        if (armCm != null) 'arm_cm': armCm,
        if (chestCm != null) 'chest_cm': chestCm,
        if (thighCm != null) 'thigh_cm': thighCm,
        if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
      };

  factory BodyMeasurementEntry.fromJson(Map<String, dynamic> json) {
    return BodyMeasurementEntry(
      id: json['id'] as String? ?? '',
      measuredAt: DateTime.tryParse(json['measured_at'] as String? ?? '')
              ?.toLocal() ??
          DateTime.now(),
      waistCm: (json['waist_cm'] as num?)?.toDouble(),
      armCm: (json['arm_cm'] as num?)?.toDouble(),
      chestCm: (json['chest_cm'] as num?)?.toDouble(),
      thighCm: (json['thigh_cm'] as num?)?.toDouble(),
      notes: json['notes'] as String?,
    );
  }

  BodyMeasurementEntry copyWith({
    String? id,
    DateTime? measuredAt,
    double? waistCm,
    double? armCm,
    double? chestCm,
    double? thighCm,
    String? notes,
  }) {
    return BodyMeasurementEntry(
      id: id ?? this.id,
      measuredAt: measuredAt ?? this.measuredAt,
      waistCm: waistCm ?? this.waistCm,
      armCm: armCm ?? this.armCm,
      chestCm: chestCm ?? this.chestCm,
      thighCm: thighCm ?? this.thighCm,
      notes: notes ?? this.notes,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BodyMeasurementEntry &&
        other.id == id &&
        other.measuredAt == measuredAt &&
        other.waistCm == waistCm &&
        other.armCm == armCm &&
        other.chestCm == chestCm &&
        other.thighCm == thighCm &&
        other.notes == notes;
  }

  @override
  int get hashCode =>
      Object.hash(id, measuredAt, waistCm, armCm, chestCm, thighCm, notes);
}
