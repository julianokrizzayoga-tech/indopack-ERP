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

# Kotlin stdlib & coroutines: jembatan JNI shared_preferences mencari kelas Kotlin lewat nama aslinya
# (CoroutineSingletons, lalu Result$Failure). Kelas yang dinamai ulang R8 membuat reset & sinkron gagal,
# jadi seluruh paket kotlin.** disimpan, bukan satu per satu.
-keep class kotlin.** { *; }
-keep interface kotlin.** { *; }
-keep class kotlinx.coroutines.** { *; }
-keep interface kotlinx.coroutines.** { *; }
-dontwarn kotlin.coroutines.**
-dontwarn kotlinx.coroutines.**
