# LIFTR — ProGuard / R8 keep rules for release builds

# Flutter core & embedding
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.embedding.engine.FlutterJNI { *; }
-keep public class * implements io.flutter.plugin.common.PluginRegistry$PluginRegistrantCallback { *; }

# Keep native LIFTR entrypoints referenced by AndroidManifest & MethodChannels
-keep class com.personalfitnessos.personal_fitness_os.MainActivity { *; }
-keep class com.personalfitnessos.personal_fitness_os.RestTimerAlarmReceiver { *; }
-keep class com.personalfitnessos.personal_fitness_os.RestTimerAlarmReceiver$** { *; }

# Keep AndroidX FileProvider / SharedPreferences / Preference helpers
-keep class androidx.core.content.FileProvider { *; }
-keep class androidx.preference.** { *; }
-keep public class androidx.sharedpreferences.** { *; }

# Keep Supabase / OkHttp / Gson reflection metadata safely
-keep class io.supabase.** { *; }
-dontwarn io.supabase.**
-dontwarn org.slf4j.**
-dontwarn java.lang.invoke.StringConcatFactory
-keepclassmembers class * {
    @com.google.gson.annotations.SerializedName <fields>;
}

# Kotlin metadata & coroutines
-dontwarn kotlin.**
-keepclassmembers class kotlin.Metadata { *; }
-keep class kotlin.coroutines.** { *; }

# Flutter engine optional Play Core deferred components (unused in direct APK)
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**
