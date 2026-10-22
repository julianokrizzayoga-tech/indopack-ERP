// Baca teks foto bukti transfer di HP dengan ML Kit (sama dengan OcrReceiptHelper.parseReceiptImage di Kotlin).
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../core/helpers.dart' show OcrReceiptHelper, OcrReceiptResult;

/// Null bila gagal atau tidak didukung (web/tes); pengguna tetap bisa isi nominal manual.
Future<OcrReceiptResult?> bacaBuktiTransfer(String pathLokal) async {
  if (kIsWeb) return null;
  final pembaca = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final hasil = await pembaca.processImage(InputImage.fromFilePath(pathLokal));
    return OcrReceiptHelper.parseExtractedText(hasil.text);
  } catch (e) {
    debugPrint('OCR bukti gagal: $e');
    return null;
  } finally {
    await pembaca.close();
  }
}
