// Satu tempat untuk membuka layar, supaya tautan antar layar konsisten.
import 'package:flutter/material.dart';

import 'widgets.dart';

/// Diisi oleh shell: pindah tab bawah (0 Dashboard, 1 Invoices, 2 Produksi, 3 Lainnya).
void Function(int tab)? pindahTab;

/// Buka tujuan dari teks rute (dipakai kartu "Perlu tindakan" & notifikasi).
void bukaRute(BuildContext context, String rute) {
  switch (rute) {
    case 'invoices':
      pindahTab?.call(1);
    case 'production':
      pindahTab?.call(2);
    default:
      final page = halamanRute[rute];
      go(context, page?.call() ?? Segera(rute));
  }
}

/// Peta rute → layar. Layar yang selesai dibuat mendaftarkan diri di sini (lihat routes.dart).
final Map<String, Widget Function()> halamanRute = {};
