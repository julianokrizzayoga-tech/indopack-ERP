// Daftar rute → layar. Rute dengan parameter memakai "nama:id" (mis. "order:INV-1").
import '../core/jadwal_produksi.dart';
import 'nav.dart';
import 'screens/buat_invoice.dart';
import 'screens/invoices.dart';
import 'screens/order_detail.dart';
import 'screens/produksi.dart';

void daftarRute() {
  halamanRute.addAll({
    'invoices': () => const InvoicesScreen(),
    'catat_bayar': () => const PilihInvoiceBayar(),
    'invoice_baru': () => const BuatInvoiceScreen(),
    'penawaran': () => const BuatInvoiceScreen(),
    'production': () => const ProduksiScreen(),
    'tugas_saya': () => const TugasSayaScreen(),
    'sisa_sablon': () => const SisaSablonScreen(),
  });
  aksiRute.addAll({
    'tugas_manual': tugasManualSheet,
    'atur_jam': (c) => aturJamSheet(c, LocalDate.now()),
  });
  halamanRuteId.addAll({
    'order': (id) => OrderDetailScreen(id),
    'pesan_lagi': (id) => BuatInvoiceScreen(dariInvoice: id),
    'invoice_untuk': (id) => BuatInvoiceScreen(customerId: id),
    'tugas': (id) => TugasDetailScreen(id),
  });
}
