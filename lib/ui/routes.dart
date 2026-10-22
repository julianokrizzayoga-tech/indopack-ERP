// Daftar rute → layar. Rute dengan parameter memakai "nama:id" (mis. "order:INV-1").
import 'nav.dart';
import 'screens/invoices.dart';
import 'screens/order_detail.dart';

void daftarRute() {
  halamanRute.addAll({
    'invoices': () => const InvoicesScreen(),
    'catat_bayar': () => const PilihInvoiceBayar(),
  });
  halamanRuteId.addAll({
    'order': (id) => OrderDetailScreen(id),
  });
}
