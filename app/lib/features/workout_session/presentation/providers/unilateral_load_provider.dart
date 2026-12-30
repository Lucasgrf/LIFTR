import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/storage/shared_preferences_provider.dart';
import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';
import 'package:personal_fitness_os/routing/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists which exercises the user logs with per-side / per-dumbbell load
/// (`×2` volume calculation) vs total combined load.
class UnilateralLoadNotifier extends StateNotifier<Set<String>> {
  UnilateralLoadNotifier({
    required SharedPreferences? prefs,
    required String userId,
  })  : _prefs = prefs,
        _storageKey = 'liftr_unilateral_per_side_ids_$userId',
        super(_readInitial(prefs, 'liftr_unilateral_per_side_ids_$userId'));

  final SharedPreferences? _prefs;
  final String _storageKey;

  static Set<String> _readInitial(SharedPreferences? prefs, String key) {
    if (prefs == null) return const <String>{};
    final list = prefs.getStringList(key);
    if (list == null || list.isEmpty) return const <String>{};
    return Set<String>.unmodifiable(list.where((id) => id.trim().isNotEmpty));
  }

  bool isPerSide(String exerciseId) => state.contains(exerciseId);

  Future<void> setPerSide(String exerciseId, bool perSide) async {
    final trimmed = exerciseId.trim();
    if (trimmed.isEmpty) return;
    final next = Set<String>.from(state);
    final changed = perSide ? next.add(trimmed) : next.remove(trimmed);
    if (!changed || !mounted) return;
    state = Set<String>.unmodifiable(next);
    await _prefs?.setStringList(_storageKey, next.toList()..sort());
  }

  Future<void> replaceAll(Iterable<String> exerciseIds) async {
    final cleaned = exerciseIds.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    if (!mounted) return;
    state = Set<String>.unmodifiable(cleaned);
    await _prefs?.setStringList(_storageKey, cleaned.toList()..sort());
  }

  Future<void> toggle(String exerciseId) =>
      setPerSide(exerciseId, !state.contains(exerciseId));
}

final unilateralLoadProvider =
    StateNotifierProvider<UnilateralLoadNotifier, Set<String>>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final userId = ref.watch(activeUserIdProvider) ?? 'guest';
  return UnilateralLoadNotifier(prefs: prefs, userId: userId);
});

/// Identifies exercises commonly logged with per-side / per-dumbbell load so
/// the UI can surface the quick `Carga total` / `Por lado (×2)` toggle cleanly.
bool isLikelyUnilateralExercise(Exercise? exercise) {
  if (exercise == null || exercise.isTimed) return false;
  final equipment = (exercise.equipment ?? '').toLowerCase().trim();
  if (equipment == 'dumbbell' ||
      equipment == 'kettlebell' ||
      equipment == 'halter' ||
      equipment == 'halteres') {
    return true;
  }
  final normalized = exercise.name
      .toLowerCase()
      .replaceAll('ú', 'u')
      .replaceAll('á', 'a')
      .replaceAll('ã', 'a')
      .replaceAll('â', 'a')
      .replaceAll('é', 'e')
      .replaceAll('ê', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ô', 'o')
      .replaceAll('ç', 'c');
  const keywords = <String>[
    'unilateral',
    'halter',
    'serrote',
    'bulgaro',
    'afundo',
    'alternad',
    'coice',
    'concentrada',
    'martelo',
  ];
  return keywords.any(normalized.contains);
}
