import 'package:flutter/foundation.dart';

/// Pure Domain Entity representing a physical exercise.
@immutable
class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    required this.primaryMuscleGroup,
    this.userId,
    this.secondaryMuscles = const [],
    this.equipment,
    this.movementPattern,
    this.instructions,
    this.commonMistakes,
    this.videoUrl,
    this.personalNotes,
    this.isCustom = false,
    this.createdAt,
    this.deletedAt,
  });

  final String id;
  final String? userId;
  final String name;
  final String primaryMuscleGroup;
  final List<String> secondaryMuscles;
  final String? equipment;
  final String? movementPattern;
  final String? instructions;
  final String? commonMistakes;
  final String? videoUrl;
  final String? personalNotes;
  final bool isCustom;
  final DateTime? createdAt;
  final DateTime? deletedAt;

  bool get isGlobal => userId == null && !isCustom;

  /// Identifies cardio exercises tracked by duration rather than weight/reps.
  bool get isCardio {
    final pattern = movementPattern?.toLowerCase().trim() ?? '';
    final muscle = primaryMuscleGroup.toLowerCase().trim();
    final lowerName = name.toLowerCase().trim();
    return pattern == 'cardio' ||
        muscle == 'cardio' ||
        lowerName == 'cardio' ||
        lowerName.contains('esteira') ||
        lowerName.contains('bicicleta') ||
        lowerName.contains('ergométrica') ||
        lowerName.contains('ergometrica') ||
        lowerName.contains('elíptico') ||
        lowerName.contains('eliptico') ||
        lowerName.contains('escada') ||
        lowerName.contains('corrida') ||
        lowerName.contains('caminhada');
  }

  /// Normalizes PT-BR accents and punctuation for keyword checks.
  static String _normalizeForMatch(String input) {
    final lower = input.toLowerCase().trim();
    const map = <String, String>{
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'ä': 'a',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'í': 'i',
      'ì': 'i',
      'î': 'i',
      'ï': 'i',
      'ó': 'o',
      'ò': 'o',
      'ô': 'o',
      'õ': 'o',
      'ö': 'o',
      'ú': 'u',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'ç': 'c',
    };
    final buf = StringBuffer();
    for (var i = 0; i < lower.length; i++) {
      final ch = lower[i];
      buf.write(map[ch] ?? ch);
    }
    return buf
        .toString()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Identifies isometric, static hold, and carry exercises tracked in seconds
  /// rather than repetitions (e.g., plank, dead hang, static grip, wall sit,
  /// farmer's walk).
  bool get isTimedIsometric {
    if (isCardio) return false;
    final pattern = _normalizeForMatch(movementPattern ?? '');
    if (pattern == 'carry' || pattern == 'isometric' || pattern == 'timed') {
      return true;
    }
    final normName = _normalizeForMatch(name);
    const terms = <String>[
      'prancha',
      'plank',
      'pegada estatica',
      'dead hang',
      'suspensao na barra',
      'pendurado',
      'bar hang',
      'farmer walk',
      'farmers walk',
      'passeio do fazendeiro',
      'caminhada do fazendeiro',
      'suitcase carry',
      'wall sit',
      'cadeirinha isometrica',
      'isometria',
      'isometrico',
      'isometrica',
      'hollow',
      'l sit',
      'superman',
      'ponte isometrica',
      'sustentacao',
      'static hold',
    ];
    for (final term in terms) {
      if (normName.contains(term)) return true;
    }
    final tokens = normName.split(' ');
    return tokens.contains('hold');
  }

  /// Any exercise tracked by time (cardio in minutes or isometric in seconds).
  bool get isTimed => isCardio || isTimedIsometric;

  Exercise copyWith({
    String? id,
    String? userId,
    String? name,
    String? primaryMuscleGroup,
    List<String>? secondaryMuscles,
    String? equipment,
    String? movementPattern,
    String? instructions,
    String? commonMistakes,
    String? videoUrl,
    String? personalNotes,
    bool? isCustom,
    DateTime? createdAt,
    DateTime? deletedAt,
  }) {
    return Exercise(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      primaryMuscleGroup: primaryMuscleGroup ?? this.primaryMuscleGroup,
      secondaryMuscles: secondaryMuscles ?? this.secondaryMuscles,
      equipment: equipment ?? this.equipment,
      movementPattern: movementPattern ?? this.movementPattern,
      instructions: instructions ?? this.instructions,
      commonMistakes: commonMistakes ?? this.commonMistakes,
      videoUrl: videoUrl ?? this.videoUrl,
      personalNotes: personalNotes ?? this.personalNotes,
      isCustom: isCustom ?? this.isCustom,
      createdAt: createdAt ?? this.createdAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Exercise &&
        other.id == id &&
        other.userId == userId &&
        other.name == name &&
        other.primaryMuscleGroup == primaryMuscleGroup &&
        listEquals(other.secondaryMuscles, secondaryMuscles) &&
        other.equipment == equipment &&
        other.movementPattern == movementPattern &&
        other.instructions == instructions &&
        other.commonMistakes == commonMistakes &&
        other.videoUrl == videoUrl &&
        other.personalNotes == personalNotes &&
        other.isCustom == isCustom &&
        other.createdAt == createdAt &&
        other.deletedAt == deletedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        userId,
        name,
        primaryMuscleGroup,
        Object.hashAll(secondaryMuscles),
        equipment,
        movementPattern,
        instructions,
        commonMistakes,
        videoUrl,
        personalNotes,
        isCustom,
        createdAt,
        deletedAt,
      );

  @override
  String toString() => 'Exercise(id: $id, name: $name, primaryMuscle: $primaryMuscleGroup, isCustom: $isCustom)';
}
