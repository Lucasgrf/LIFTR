import 'package:personal_fitness_os/core/constants/app_constants.dart';
import 'package:personal_fitness_os/features/workout_session/domain/entities/session_exercise.dart';

/// Pure domain helpers for grouping exercises into Bi-sets / Supersets without
/// requiring any database migration (group IDs are encoded in
/// `workout_session_exercises.notes` via `__SS__:<groupId>`).
class SupersetService {
  const SupersetService._();

  static const String markerPrefix = '__SS__:';

  /// Extracts a superset group label (e.g. `'A'`, `'B'`) from raw notes,
  /// returning clean user-visible notes without the structured marker.
  static ({String? cleanNotes, String? groupId}) parseSupersetFromNotes(
    String? rawNotes,
  ) {
    if (rawNotes == null || rawNotes.isEmpty) {
      return (cleanNotes: rawNotes, groupId: null);
    }
    final markerIdx = rawNotes.indexOf(markerPrefix);
    if (markerIdx == -1) {
      return (cleanNotes: rawNotes, groupId: null);
    }
    final before = rawNotes.substring(0, markerIdx).trimRight();
    final afterMarker = rawNotes.substring(markerIdx + markerPrefix.length);
    final newlineIdx = afterMarker.indexOf('\n');
    final rawGroup =
        (newlineIdx == -1 ? afterMarker : afterMarker.substring(0, newlineIdx))
            .trim()
            .toUpperCase();
    final trailing =
        newlineIdx == -1 ? '' : afterMarker.substring(newlineIdx + 1).trim();
    final combinedClean = [
      if (before.isNotEmpty) before,
      if (trailing.isNotEmpty) trailing,
    ].join('\n');
    return (
      cleanNotes: combinedClean.isEmpty ? null : combinedClean,
      groupId: rawGroup.isEmpty ? null : rawGroup,
    );
  }

  /// Attaches or removes the `__SS__:<groupId>` marker in notes cleanly.
  static String? attachSupersetMarkerToNotes(
    String? cleanNotes,
    String? groupId,
  ) {
    final base = parseSupersetFromNotes(cleanNotes).cleanNotes?.trim();
    final trimmedGroup = groupId?.trim().toUpperCase();
    if (trimmedGroup == null || trimmedGroup.isEmpty) {
      return (base == null || base.isEmpty) ? null : base;
    }
    if (base == null || base.isEmpty) {
      return '$markerPrefix$trimmedGroup';
    }
    return '$base\n$markerPrefix$trimmedGroup';
  }

  /// Returns the next unused single-letter superset label (`A`, `B`, `C`...).
  static String nextAvailableGroupId(List<SessionExercise> exercises) {
    final used = exercises
        .map((e) => e.supersetGroupId?.trim().toUpperCase())
        .whereType<String>()
        .where((g) => g.isNotEmpty)
        .toSet();
    for (var code = 65; code <= 90; code++) {
      final candidate = String.fromCharCode(code);
      if (!used.contains(candidate)) return candidate;
    }
    return 'SS${used.length + 1}';
  }

  /// Returns all indices belonging to the same superset group as [groupId].
  static List<int> memberIndicesForGroup(
    List<SessionExercise> exercises,
    String groupId,
  ) {
    final target = groupId.trim().toUpperCase();
    return [
      for (var i = 0; i < exercises.length; i++)
        if (exercises[i].supersetGroupId?.trim().toUpperCase() == target) i,
    ];
  }

  /// Determines whether the rest timer should start right after logging a set
  /// and which exercise index to focus next.
  ///
  /// For a superset with 2+ members:
  /// - Warmup sets never defer rest.
  /// - If a partner still owes the current round (has fewer completed working
  ///   sets than the just-logged exercise will have, and still has pending
  ///   target sets), defer the rest timer and auto-focus that partner.
  /// - Once all partners finish the round, start the rest timer and focus the
  ///   first incomplete partner for the next round (if any).
  static ({bool shouldStartRestTimer, int? nextPartnerIndex})
      resolvePostSetAction({
    required List<SessionExercise> exercises,
    required int currentIndex,
    required SetType loggedSetType,
  }) {
    if (currentIndex < 0 || currentIndex >= exercises.length) {
      return (shouldStartRestTimer: true, nextPartnerIndex: null);
    }
    final current = exercises[currentIndex];
    final groupId = current.supersetGroupId?.trim();
    if (groupId == null ||
        groupId.isEmpty ||
        current.isCardio ||
        loggedSetType == SetType.warmup) {
      return (shouldStartRestTimer: true, nextPartnerIndex: null);
    }

    final members = memberIndicesForGroup(exercises, groupId);
    if (members.length < 2) {
      return (shouldStartRestTimer: true, nextPartnerIndex: null);
    }

    final nextCompletedForCurrent = current.completedWorkingSetsCount + 1;
    final posInGroup = members.indexOf(currentIndex);
    final rotatedMembers = [
      ...members.sublist(posInGroup + 1),
      ...members.sublist(0, posInGroup),
    ];

    // Check if any partner still needs to complete the current round.
    for (final partnerIdx in rotatedMembers) {
      final partner = exercises[partnerIdx];
      if (partner.isCardio) continue;
      if (partner.completedWorkingSetsCount < nextCompletedForCurrent &&
          partner.completedWorkingSetsCount < partner.targetSetsCount) {
        return (shouldStartRestTimer: false, nextPartnerIndex: partnerIdx);
      }
    }

    // Whole round finished! Fire rest timer now and point back to first partner
    // that still has sets remaining for the next round.
    for (final memberIdx in members) {
      final member = exercises[memberIdx];
      final effectiveCompleted = memberIdx == currentIndex
          ? nextCompletedForCurrent
          : member.completedWorkingSetsCount;
      if (effectiveCompleted < member.targetSetsCount) {
        return (shouldStartRestTimer: true, nextPartnerIndex: memberIdx);
      }
    }

    return (shouldStartRestTimer: true, nextPartnerIndex: null);
  }
}
