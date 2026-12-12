/// Build-time application configuration injected via `--dart-define`.
abstract final class AppConfig {
  /// Enables standalone web/local demo mode (`--dart-define=DEMO_MODE=true`).
  ///
  /// In demo mode:
  /// - Login is bypassed with a pre-seeded local athlete profile.
  /// - Personal workouts, sessions, history, and body measurements stay
  ///   isolated in local memory + `SharedPreferences` (never written to prod DB).
  /// - AI workout generation (`generate-workout-plan`) remains live.
  static const bool isDemoMode = bool.fromEnvironment('DEMO_MODE');

  static const String demoUserId = 'demo-athlete';
  static const String demoDisplayName = 'Atleta Demo';
}
