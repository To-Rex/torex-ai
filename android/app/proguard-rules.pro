# Torex AI — R8 shrinking rules.
#
# Flutter's engine and most plugins ship their own consumer rules. These keep
# the reflection-heavy paths that analytics-free binaries still need safe under
# `isMinifyEnabled = true`.

# Flutter embedding
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Plugins that resolve classes by name
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keep class com.mr.flutter.plugin.filepicker.** { *; }
-keep class com.baseflow.permissionhandler.** { *; }
-keep class com.csdcorp.speech_to_text.** { *; }

# Drift / sqlite3 native bindings are reached through JNI.
-keep class com.tekartik.sqflite.** { *; }
-keep class org.sqlite.** { *; }
-dontwarn org.sqlite.**

# Keep annotations used at runtime by the plugins above.
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod

# Suppress warnings that only matter for optional transitive dependencies.
-dontwarn com.google.android.play.core.**
-dontwarn javax.annotation.**
