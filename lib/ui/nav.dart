// Satu tempat untuk membuka layar, supaya tautan antar layar konsisten.
import 'package:flutter/material.dart';

import 'widgets.dart';

/// Navigator utama (dipakai ketukan notifikasi HP yang datang tanpa BuildContext).
final kunciNavigasi = GlobalKey<NavigatorState>();

/// Diisi oleh shell: pindah tab bawah (0 Dashboard, 1 Invoices, 2 Produksi, 3 Lainnya).
void Function(int tab)? pindahTab;

/// Buka tujuan dari teks rute (dipakai kartu "Perlu tindakan", notifikasi, tautan antar layar).
/// Rute dengan id ditulis "nama:id", mis. "order:INV-1".
void bukaRute(BuildContext context, String rute) {
  // Dari halaman yang ditumpuk (mis. Buat invoice), pindah tab tidak terlihat: buka layarnya di atas.
  final ditumpuk = Navigator.of(context).canPop();
  switch (rute) {
    case 'invoices' when !ditumpuk:
      pindahTab?.call(1);
      return;
    case 'production' when !ditumpuk:
      pindahTab?.call(2);
      return;
  }
  final i = rute.indexOf(':');
  if (i > 0) {
    final f = halamanRuteId[rute.substring(0, i)];
    go(context, f?.call(rute.substring(i + 1)) ?? Segera(rute.substring(0, i)));
    return;
  }
  final aksi = aksiRute[rute];
  if (aksi != null) {
    aksi(context);
    return;
  }
  go(context, halamanRute[rute]?.call() ?? Segera(rute));
}

/// Rute → layar (lihat routes.dart).
final Map<String, Widget Function()> halamanRute = {};

/// Rute ber-id → layar.
final Map<String, Widget Function(String id)> halamanRuteId = {};

/// Rute yang membuka sheet/dialog, bukan layar.
final Map<String, void Function(BuildContext context)> aksiRute = {};
