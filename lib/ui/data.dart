// Turunan data untuk tampilan (status pesanan, nama customer, total bayar) dari repository.
import '../core/entities.dart';
import 'app.dart';
import 'kit.dart';

InMemorySyncStoreView get _s => InMemorySyncStoreView();

/// Akses baca ringkas ke tabel lokal.
class InMemorySyncStoreView {
  Iterable<InvoiceEntity> get invoices => gk.db.store.invoices.values;
  Iterable<InvoiceItemEntity> get items => gk.db.store.invoiceItems.values;
  Iterable<PaymentEntity> get payments => gk.db.store.payments.values;
}

/// Tahap pesanan seperti di kartu Invoices: Konfirmasi → DP → Produksi → Kirim → Lunas.
enum Tahap {
  draft('Draft', Soft.gray, 0),
  approval('Menunggu Owner', Soft.ink, 1),
  ditolak('Ditolak', Soft.red, 1),
  menungguDp('Menunggu DP', Soft.amber, 2),
  diproses('Diproses', Soft.sky, 3),
  siapKirim('Siap kirim', Soft.red, 4),
  dikirim('Dikirim', Soft.ok, 5),
  lunas('Lunas', Soft.ok, 6),
  batal('Batal', Soft.gray, 0);

  const Tahap(this.label, this.soft, this.done);
  final String label;
  final Soft soft;

  /// Jumlah tahap selesai di StageTrack (6 tahap: Draft, Konfirmasi, DP, Produksi, Dikirim, Lunas).
  final int done;
}

const tahapLabels = ['Draft', 'Konfirmasi', 'DP', 'Produksi', 'Dikirim', 'Lunas'];

Tahap tahapInvoice(InvoiceEntity i) {
  if (i.statusPesanan.toLowerCase() == 'batal') return Tahap.batal;
  switch (i.statusApproval) {
    case 'Draft':
      return Tahap.draft;
    case 'Menunggu Persetujuan':
    case 'PENDING':
      return Tahap.approval;
    case 'Ditolak':
      return Tahap.ditolak;
  }
  final lunas = i.remainingAmount <= 0.5;
  if (i.tanggalKirim != null || i.statusPesanan == 'Dikirim' || i.statusPesanan == 'Selesai') {
    return lunas ? Tahap.lunas : Tahap.dikirim;
  }
  if (i.statusPesanan == 'Siap Kirim') return Tahap.siapKirim;
  if (lunas && i.statusPesanan == 'Lunas') return Tahap.lunas;
  final adaTask = gk.db.taskInvoiceRefs.any((r) => r.invoiceId == i.id);
  final adaBayar = _s.payments.any((p) => p.invoiceId == i.id);
  final bebasDp = gk.db.store.customers[i.customerId]?.bolehTanpaDp == true || i.produksiTanpaDp;
  if (!adaTask && !adaBayar && !bebasDp) return Tahap.menungguDp;
  return Tahap.diproses;
}

String namaCustomer(String id) {
  final c = gk.db.store.customers[id];
  if (c == null) return 'Customer';
  final b = c.namaBisnis?.trim();
  return (b != null && b.isNotEmpty) ? b : c.namaCustomer;
}

List<InvoiceItemEntity> itemsOf(String invoiceId) =>
    _s.items.where((it) => it.invoiceId == invoiceId).toList()..sort((a, b) => a.no.compareTo(b.no));

List<PaymentEntity> paymentsOf(String invoiceId) =>
    _s.payments.where((p) => p.invoiceId == invoiceId).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));

double terbayar(InvoiceEntity i) => i.totalAkhir - i.remainingAmount;

/// Ringkasan barang di kartu: "PP 12 oz × 5.000 · 2 warna".
String ringkasBarang(String invoiceId, String Function(num) angka) {
  final body = itemsOf(invoiceId).where((it) => it.itemType != 'TUTUP').toList();
  if (body.isEmpty) return 'Belum ada barang';
  final first = body.first;
  final more = body.length > 1 ? ' +${body.length - 1} barang' : '';
  return '${first.namaBarang} × ${angka(first.qty)}$more';
}

/// Invoice terbaru dulu.
List<InvoiceEntity> invoicesTerbaru() =>
    _s.invoices.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
