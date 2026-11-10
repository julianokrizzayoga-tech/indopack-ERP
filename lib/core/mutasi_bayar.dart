// Mutasi bank → pembayaran invoice / hutang dalam satu tombol (audit 2026-11 R1, R2). Dulu saran hanya membuka layar
// lain, dan transfer DP/cicilan (nominal ≠ sisa tagihan) jatuh ke catat kas biasa sehingga omzet bisa tercatat dua kali.
// Acuan: Odoo bank reconciliation (invoice matching), ERPNext Bank Reconciliation Tool.
import 'akuntansi.dart' show normalTanggal;
import 'entities.dart';
import 'helpers.dart' show PREFIX_MUTASI_MASUK, PREFIX_MUTASI_KELUAR;
import 'indopack_repository.dart';

/// Penanda bukti pembayaran dari mutasi bank: mutasi itu sendiri buktinya (tidak perlu foto).
String buktiMutasi(BankMutationEntity m) => 'MUTASI-${m.id}';

extension MutasiBayar on IndopackRepository {
  /// Invoice untuk uang masuk: sisa tagihan sama persis, atau DP/cicilan (≤ sisa) dari customer yang namanya
  /// ada di keterangan mutasi. Hanya kalau calonnya tepat satu.
  InvoiceEntity? saranInvoiceMutasi(BankMutationEntity m) {
    if (!m.keterangan.startsWith(PREFIX_MUTASI_MASUK)) return null;
    final terbuka = db.store.invoices.values
        .where((i) => i.statusApproval == 'Disetujui' && i.statusPesanan.toLowerCase() != 'batal' && i.remainingAmount > 0.5)
        .toList();
    final pas = terbuka.where((i) => (i.remainingAmount - m.nominal).abs() < 1).toList();
    if (pas.length == 1) return pas.single;
    final ket = m.keterangan.toUpperCase();
    bool namaAda(InvoiceEntity i) {
      final c = db.store.customers[i.customerId];
      return [c?.namaCustomer, c?.namaBisnis]
          .whereType<String>()
          .expand((n) => n.toUpperCase().split(RegExp('[^A-Z0-9]+')))
          .any((w) => w.length >= 4 && ket.contains(w));
    }
    final sebagian = terbuka.where((i) => m.nominal <= i.remainingAmount + 1 && (namaAda(i) || ket.contains(i.nomorInvoice.toUpperCase()))).toList();
    return sebagian.length == 1 ? sebagian.single : null;
  }

  /// Catat mutasi sebagai pembayaran [invoiceId] (uang masuk) atau [hutangId] (uang keluar), tertaut ke mutasinya.
  Future<void> lunasiDariMutasi(String mutasiId, {String? invoiceId, String? hutangId}) async {
    final m = db.bankMutations.where((x) => x.id == mutasiId).firstOrNull;
    if (m == null) throw ArgumentError('Mutasi tidak ditemukan.');
    if (m.isMatched) throw StateError('Mutasi ini sudah tercatat di buku kas.');
    final ket = m.keterangan.replaceFirst(PREFIX_MUTASI_MASUK, '').replaceFirst(PREFIX_MUTASI_KELUAR, '').trim();
    final tanggal = normalTanggal(m.tanggal);
    if (invoiceId != null) {
      await recordInvoicePaymentWithProof(
        invoiceId: invoiceId,
        jumlah: m.nominal,
        tanggal: tanggal,
        metode: 'Transfer Bank ${m.rekening ?? ''}'.trim(),
        buktiPath: buktiMutasi(m),
        sumberDana: m.rekening,
        catatan: 'Dari mutasi bank: $ket',
      );
    } else if (hutangId != null) {
      await recordHutangPiutangPayment(
        id: hutangId,
        jumlah: m.nominal,
        tanggal: tanggal,
        metode: 'Transfer Bank',
        sumberDana: m.rekening,
        catatan: 'Dari mutasi bank: $ket',
        buktiPath: buktiMutasi(m),
      );
    } else {
      throw ArgumentError('Pilih invoice atau hutang.');
    }
    await runPersistentBankReconciliation();
  }
}
