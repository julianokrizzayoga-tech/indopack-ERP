// Jadwal tentatif: invoice disetujui yang menunggu DP ikut dihitung di cek kapasitas
// dan tampil pudar di Gantt, tanpa mendorong tugas pasti.
import 'entities.dart';
import 'indopack_repository.dart';

extension JadwalTentatif on IndopackRepository {
  /// Invoice yang sudah disetujui tetapi belum masuk produksi karena menunggu DP.
  List<InvoiceEntity> invoiceMenungguDp() {
    return db.store.invoices.values.where((inv) {
      if (inv.statusApproval != 'Disetujui' || inv.statusPesanan.toLowerCase() == 'batal') return false;
      if (const {'Lunas', 'Siap Kirim', 'Dikirim', 'Selesai'}.contains(inv.statusPesanan)) return false;
      if (db.taskInvoiceRefs.any((r) => r.invoiceId == inv.id)) return false;
      final sudahBayar = db.store.payments.values.any((p) => p.invoiceId == inv.id && p.jumlah > 0);
      if (sudahBayar) return false;
      if (inv.produksiTanpaDp) return false;
      if (db.store.customers[inv.customerId]?.bolehTanpaDp == true) return false;
      return true;
    }).toList();
  }

  /// Tugas produksi virtual untuk pesanan yang menunggu DP.
  List<ProductionTaskEntity> tugasTentatif() {
    final hasil = <ProductionTaskEntity>[];
    for (final inv in invoiceMenungguDp()) {
      final items = db.store.invoiceItems.values
          .where((i) => i.invoiceId == inv.id && IndopackRepository.perluProduksi(i))
          .toList();
      for (int i = 0; i < items.length; i++) {
        final it = items[i];
        hasil.add(ProductionTaskEntity(
          id: 'TENTATIF-${inv.id}-$i',
          nomorTask: 'TENTATIF-${inv.nomorInvoice}',
          kodeBarang: it.kodeBarang,
          namaBarang: it.namaBarang,
          qtyTarget: it.qty,
          deadlineTanggal: inv.deadlineTanggal ?? '',
          deadlineJam: inv.jamDibutuhkan ?? '17:00',
          urgency: 'Sedang',
          createdAt: inv.createdAt > 0 ? inv.createdAt : 0x1fffffffffffff,
          catatan: 'Menunggu DP (tentatif)',
        ));
      }
    }
    return hasil;
  }
}
