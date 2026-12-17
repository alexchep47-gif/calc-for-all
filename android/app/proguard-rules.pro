# Keep ML Kit OCR classes used by google_mlkit_text_recognition
-keep class com.google.mlkit.vision.text.** { *; }
-keep class com.google.mlkit.vision.text.chinese.** { *; }
-keep class com.google.mlkit.vision.text.devanagari.** { *; }
-keep class com.google.mlkit.vision.text.japanese.** { *; }
-keep class com.google.mlkit.vision.text.korean.** { *; }

# Keep Play Core / deferred component classes used by Flutter Android embedding
-keep class com.google.android.play.core.** { *; }
-keep class com.google.android.play.core.splitcompat.SplitCompatApplication { *; }
-keep class com.google.android.play.core.splitinstall.** { *; }
-keep class com.google.android.play.core.tasks.** { *; }
-keep class io.flutter.embedding.engine.deferredcomponents.** { *; }
-keep class io.flutter.embedding.android.FlutterPlayStoreSplitApplication { *; }

# Keep general Android/Flutter plugin classes
-keep class io.flutter.plugin.common.** { *; }
-keep class io.flutter.embedding.** { *; }

# Prevent warnings from being treated as fatal for ML Kit / Play Core
-dontwarn com.google.mlkit.vision.text.**
-dontwarn com.google.android.play.core.**

# ML Kit enregistre ses composants par réflexion au démarrage (MlKitInitProvider,
# ComponentRegistrar déclarés dans le manifeste). Avec R8 en mode complet (AGP 9),
# ces classes étaient renommées/retirées et l'application s'arrêtait au lancement :
# "Unsatisfied dependency for component ... class nf". On conserve tout ML Kit.
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-keep class com.google.android.odml.** { *; }
-keep class com.google.firebase.components.** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.internal.mlkit_**
