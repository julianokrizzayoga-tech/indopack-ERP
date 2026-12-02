// Baca teks foto bukti transfer di HP dengan ML Kit (sama dengan OcrReceiptHelper.parseReceiptImage di Kotlin).
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../core/entities.dart';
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

/// Ekstrak teks umum dari dokumen fisik (surat jalan supplier, faktur, nota).
Future<String?> ekstrakTeksDokumen(String pathLokal) async {
  if (kIsWeb) return null;
  final pembaca = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final hasil = await pembaca.processImage(InputImage.fromFilePath(pathLokal));
    return hasil.text;
  } catch (e) {
    debugPrint('OCR teks dokumen gagal: $e');
    return null;
  } finally {
    await pembaca.close();
  }
}

/// Cari PO aktif yang paling cocok dari hasil teks scan Surat Jalan Supplier.
PurchaseOrderEntity? cariPoDariTeksSuratJalan(
  String rawText,
  Iterable<PurchaseOrderEntity> activePos, {
  Map<String, SupplierEntity>? suppliers,
  Map<String, List<PurchaseOrderItemEntity>>? itemsByPo,
}) {
  final clean = rawText.toUpperCase();

  // 1. Prioritas utama: Nomor PO langsung tertera pada surat jalan (mis. "PO-2611-001" atau "PO/IPL/...")
  for (final po in activePos) {
    final noPo = po.nomorPO.toUpperCase().trim();
    if (noPo.isNotEmpty && clean.contains(noPo)) {
      return po;
    }
  }

  // 2. Prioritas kedua: Nama supplier tertera jelas di kop surat jalan
  for (final po in activePos) {
    final sNama = (suppliers?[po.supplierId]?.nama ?? po.supplierId).toUpperCase().trim();
    if (sNama.length >= 3 && clean.contains(sNama)) {
      return po;
    }
  }

  // 3. Prioritas ketiga: Nama produk atau kode barang yang sedang dipesan
  if (itemsByPo != null) {
    for (final po in activePos) {
      final poItems = itemsByPo[po.id] ?? const [];
      for (final it in poItems) {
        final bNama = it.namaBarang.toUpperCase().trim();
        final bKode = it.kodeBarang.toUpperCase().trim();
        if ((bNama.length >= 4 && clean.contains(bNama)) || (bKode.length >= 4 && clean.contains(bKode))) {
          return po;
        }
      }
    }
  }

  return null;
}

