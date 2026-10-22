// Daftar rute → layar. Rute dengan parameter memakai "nama:id" (mis. "order:INV-1").
import 'nav.dart';
import 'screens/buat_invoice.dart';
import 'screens/invoices.dart';
import 'screens/order_detail.dart';

void daftarRute() {
  halamanRute.addAll({
    'invoices': () => const InvoicesScreen(),
    'catat_bayar': () => const PilihInvoiceBayar(),
    'invoice_baru': () => const BuatInvoiceScreen(),
    'penawaran': () => const BuatInvoiceScreen(),
  });
  halamanRuteId.addAll({
    'order': (id) => OrderDetailScreen(id),
    'pesan_lagi': (id) => BuatInvoiceScreen(dariInvoice: id),
    'invoice_untuk': (id) => BuatInvoiceScreen(customerId: id),
  });
}
