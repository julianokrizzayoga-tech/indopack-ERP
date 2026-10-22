// Daftar rute → layar. Rute dengan parameter memakai "nama:id" (mis. "order:INV-1").
import 'package:flutter/material.dart';

import 'nav.dart';
import 'widgets.dart';

void daftarRute() {
  halamanRute.addAll({
    'notifikasi': () => const Segera('Notifikasi'),
  });
}

/// Rute ber-id ("order:ID", "produk:KODE") belum punya layar → placeholder dengan judul ramah.
Widget ruteDenganId(String rute) => Segera(rute.split(':').first);
