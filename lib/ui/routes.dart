// Daftar rute → layar. Rute dengan parameter memakai "nama:id" (mis. "order:INV-1").
import '../core/jadwal_produksi.dart';
import 'nav.dart';
import 'screens/buat_invoice.dart';
import 'screens/invoices.dart';
import 'screens/order_detail.dart';
import 'screens/produksi.dart';
import 'screens/restock.dart';
import 'screens/stok.dart';

void daftarRute() {
  halamanRute.addAll({
    'invoices': () => const InvoicesScreen(),
    'catat_bayar': () => const PilihInvoiceBayar(),
    'invoice_baru': () => const BuatInvoiceScreen(),
    'penawaran': () => const BuatInvoiceScreen(),
    'production': () => const ProduksiScreen(),
    'tugas_saya': () => const TugasSayaScreen(),
    'sisa_sablon': () => const SisaSablonScreen(),
    'stock': () => const StokScreen(),
    'opname': () => const StokOpnameScreen(),
    'master_list': () => const MasterListScreen(),
    'produk_baru': () => const ProdukFormScreen(),
    'stock/restock': () => const RestockScreen(),
    'po_baru': () => const POBaruScreen(),
    'terima_barang': () => const TerimaBarangScreen(),
    'cocok_pembelian': () => const RestockScreen(),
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
    'produk': (id) => ProdukDetailScreen(id),
    'po': (id) => PODetailScreen(id),
    'po_untuk': (id) => POBaruScreen(supplierId: id),
  });
}
