# ML Kit Text Recognition optional language modules
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
-dontwarn com.google.mlkit.vision.text.**

# shared_preferences_android dipanggil dari Dart lewat JNI, jadi R8 tidak melihat pemanggilnya dan membuang
# method-nya: di APK rilis muncul NoSuchMethodError SharedPreferencesApiRegistrar.getAll.
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-keep class com.github.dart_lang.jni.** { *; }
-keep class kotlin.coroutines.Continuation { *; }
