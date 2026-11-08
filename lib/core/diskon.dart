// Diskon invoice untuk ACC Owner & margin: diskon persen atau diskon rupiah (diskonNominal), mana yang lebih besar.
// Dulu hanya diskonPersen yang dicek, jadi diskon rupiah besar tidak memicu ACC.
import 'dart:math' as math;

import 'entities.dart';

/// Diskon efektif (%) dari [inv] terhadap [subtotalBaris] (jumlah subtotal baris barang sebelum diskon).
double diskonEfektifPersen(InvoiceEntity inv, double subtotalBaris) =>
    math.max(inv.diskonPersen, subtotalBaris > 0 ? inv.diskonNominal / subtotalBaris * 100.0 : 0.0);
