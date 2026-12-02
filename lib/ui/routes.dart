// Daftar rute → layar. Rute dengan parameter memakai "nama:id" (mis. "order:INV-1").
import 'screens/template_chat.dart';
import '../core/jadwal_produksi.dart';
import 'nav.dart';
import 'screens/asisten_ai.dart';
import 'screens/buat_invoice.dart';
import 'screens/hpp.dart';
import 'screens/impor_indopack.dart';
import 'screens/invoices.dart';
import 'screens/lacak_batch_qr.dart';
import 'screens/order_detail.dart';
import 'screens/gantt_produksi.dart';
import 'screens/papan_produksi.dart';
import 'screens/pemeliharaan_mesin.dart';
import 'screens/produksi.dart';
import 'screens/rak_screen_cetakan.dart';
import 'screens/restock.dart';
import 'screens/sistem.dart';
import 'screens/stok.dart';
import 'screens/surat_jalan.dart';
import 'screens/tindak_lanjut.dart';
import 'screens/kontak.dart';
import '../core/analitik.dart' show JenisGrafik;
import 'screens/grafik.dart';
import 'screens/legal.dart';
import 'screens/log_afkir_scrap.dart';
import 'screens/laporan.dart';
import 'screens/ekspor.dart';
import 'screens/backup.dart';
import 'screens/notif_tema.dart';
import 'screens/onboarding.dart';
import 'screens/error_screen.dart';
import 'screens/uang.dart';
import 'screens/etalase.dart';
import 'screens/gaji.dart';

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
    'papan_produksi': () => const PapanProduksiScreen(),
    'gantt_produksi': () => const GanttProduksiScreen(),
    'kelengkapan_barang': () => const KelengkapanBarangScreen(),
    'tindak_lanjut': () => const TindakLanjutScreen(),
    'etalase': () => const EtalaseScreen(),
    'opname': () => const StokOpnameScreen(),
    'master_list': () => const MasterListScreen(),
    'produk_baru': () => const ProdukFormScreen(),
    'stock/restock': () => const RestockScreen(),
    'po_baru': () => const POBaruScreen(),
    'terima_barang': () => const TerimaBarangScreen(),
    'barang_masuk': () => const BarangMasukScreen(),
    'riwayat_restock': () => const RiwayatRestockScreen(),
    'cocok_pembelian': () => const RestockScreen(),
    'cashflow': () => const CashflowScreen(),
    'hutang_piutang': () => const HutangPiutangScreen(),
    'umur_piutang': () => const HutangPiutangScreen(piutang: true),
    'modal': () => const ModalDividenScreen(),
    'rekonsiliasi': () => const RekonsiliasiScreen(),
    'kategori_beban': () => const KategoriBebanScreen(),
    'ppn': () => const PpnScreen(),
    'beban_rutin': () => const BebanRutinScreen(),
    'nilai_stok': () => const NilaiStokScreen(),
    'gaji': () => const GajiScreen(),
    'tagihan_lain': () => const TagihanLainScreen(),
    'laporan': () => const LaporanScreen(),
    'ekspor': () => const EksporScreen(),
    'laba_rugi': () => const LabaRugiScreen(),
    'neraca': () => const NeracaScreen(),
    'jurnal': () => const JurnalScreen(),
    'laba_pesanan': () => const LabaPesananScreen(),
    'laporan_ongkir': () => const LaporanOngkirScreen(),
    'analisis_customer': () => const LabaPesananScreen(customer: true),
    'laporan_produksi': () => const LaporanProduksiScreen(),
    'stok_lambat': () => const StokLambatScreen(),
    'kunci_periode': () => const KunciPeriodeScreen(),
    'surat_jalan': () => const SuratJalanListScreen(),
    'notifikasi': () => const NotifikasiScreen(),
    'approvals': () => const PersetujuanScreen(),
    'pengaturan': () => const PengaturanScreen(),
    'impor_indopack': () => const ImporIndopackScreen(),
    'profil_usaha': () => const ProfilUsahaScreen(),
    'rekening': () => const RekeningScreen(),
    'template_chat': () => const TemplateChatScreen(),
    'aturan_produksi': () => const AturanProduksiScreen(),
    'staf': () => const StafScreen(),
    'log': () => const LogScreen(),
    'backup': () => const BackupScreen(),
    'notif_tema': () => const NotifTemaScreen(),
    'onboarding': () => const OnboardingScreen(),
    'error_screen': () => const ErrorScreen(),
    'asisten_ai': () => const AsistenAiScreen(),
    'lacak_batch': () => const LacakBatchQrScreen(),
    'log_afkir': () => const LogAfkirScrapScreen(),
    'pemeliharaan_mesin': () => const PemeliharaanMesinScreen(),
    'rak_screen': () => const RakScreenCetakanScreen(),
    'hpp_customer': () => const HppCustomerScreen(),
    'penyesuaian_harga': () => const PenyesuaianHargaScreen(),
    'customers': () => const CustomersScreen(),
    'customer_baru': () => const CustomerFormScreen(),
    'prospek': () => const ProspekScreen(),
    'suppliers': () => const SuppliersScreen(),
    'supplier_baru': () => const SupplierFormScreen(),
  });
  aksiRute.addAll({
    'tugas_manual': tugasManualSheet,
    'catat_kas': catatKasSheet,
    'transfer': transferSheet,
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
    'customer': (id) => CustomerDetailScreen(id),
    'hpp_untuk': (id) => HppCustomerScreen(customerId: id),
    'customer_edit': (id) => CustomerFormScreen(id: id),
    'grafik': (id) => GrafikScreen(JenisGrafik.values.firstWhere((x) => x.name == id, orElse: () => JenisGrafik.penjualan)),
    'legal': (jenis) => LegalScreen(jenis),
    'supplier': (id) => SupplierDetailScreen(id),
    'supplier_edit': (id) => SupplierFormScreen(id: id),
    'jurnal': (ref) => JurnalScreen(referensi: ref),
  });
}



