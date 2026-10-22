// Konfigurasi Firebase untuk project indopack-lestari (sama persis dengan aplikasi Kotlin).
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      TargetPlatform.iOS => android,
      TargetPlatform.macOS => android,
      TargetPlatform.windows => web,
      TargetPlatform.linux => web,
      _ => android,
    };
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyA5HigEj9SkPh5XFxE133X76Z5y0sWjAD8',
    appId: '1:913160744284:android:0031e03caaf6ad03942599',
    messagingSenderId: '913160744284',
    projectId: 'indopack-lestari',
    storageBucket: 'indopack-lestari.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyA5HigEj9SkPh5XFxE133X76Z5y0sWjAD8',
    appId: '1:913160744284:android:0031e03caaf6ad03942599',
    messagingSenderId: '913160744284',
    projectId: 'indopack-lestari',
    storageBucket: 'indopack-lestari.firebasestorage.app',
  );
}
