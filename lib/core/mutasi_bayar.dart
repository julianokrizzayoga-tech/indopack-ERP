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
  double _sisaTagihanTerbuka(InvoiceEntity inv) {
    final bayar = db.store.payments.values
        .where((p) => p.invoiceId == inv.id)
        .fold<double>(0.0, (s, p) => s + p.jumlah);
    if (bayar > 0) return (inv.totalAkhir - bayar).clamp(0.0, inv.totalAkhir);
    return inv.remainingAmount > 0 ? inv.remainingAmount : inv.totalAkhir;
  }

  /// Invoice untuk uang masuk: sisa tagihan sama persis dalam ±3 hari kerja,
  /// atau DP/cicilan (≤ sisa) dari customer yang namanya ada di keterangan mutasi. Hanya kalau calonnya tepat satu.
  InvoiceEntity? saranInvoiceMutasi(
    BankMutationEntity m, {
    Set<String> kecualiInvoiceIds = const {},
  }) {
    if (!m.keterangan.startsWith(PREFIX_MUTASI_MASUK)) return null;
    final terbuka = db.store.invoices.values
        .where((i) =>
            !kecualiInvoiceIds.contains(i.id) &&
            i.statusApproval == 'Disetujui' &&
            i.statusPesanan.toLowerCase() != 'batal' &&
            _sisaTagihanTerbuka(i) > 0.5)
        .toList();
    final pas = terbuka
        .where((i) => (_sisaTagihanTerbuka(i) - m.nominal).abs() < 1)
        .toList();
    if (pas.length == 1) return pas.single;
    final pasTgl = pas
        .where((i) => selisihHariKerja(i.tanggal, m.tanggal) <= 3)
        .toList();
    if (pasTgl.length == 1) return pasTgl.single;
    final ket = m.keterangan.toUpperCase();
    bool namaAda(InvoiceEntity i) {
      final c = db.store.customers[i.customerId];
      return [c?.namaCustomer, c?.namaBisnis]
          .whereType<String>()
          .expand((n) => n.toUpperCase().split(RegExp('[^A-Z0-9]+')))
          .any((w) => w.length >= 4 && ket.contains(w));
    }
    final sebagian = terbuka
        .where((i) =>
            m.nominal <= _sisaTagihanTerbuka(i) + 1 &&
            (namaAda(i) || ket.contains(i.nomorInvoice.toUpperCase())))
        .toList();
    return sebagian.length == 1 ? sebagian.single : null;
  }

  /// Pasangkan mutasi masuk yang belum cocok 1-ke-1 dengan invoice terbuka (nominal persis & ±3 hari kerja),
  /// tanpa pernah memasangkan dua mutasi berbeda ke invoice yang sama.
  Map<String, InvoiceEntity> pasangkanMutasiKeInvoice() {
    final mutasiMasuk = db.bankMutations
        .where((m) =>
            !m.isMatched && m.keterangan.startsWith(PREFIX_MUTASI_MASUK))
        .toList()
      ..sort((a, b) => normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal)));

    final invoiceTerbuka = db.store.invoices.values
        .where((i) =>
            i.statusApproval == 'Disetujui' &&
            i.statusPesanan.toLowerCase() != 'batal' &&
            _sisaTagihanTerbuka(i) > 0.5)
        .toList()
      ..sort((a, b) => normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal)));

    final dipakai = <String>{};
    final hasil = <String, InvoiceEntity>{};

    for (final m in mutasiMasuk) {
      final kandidat = invoiceTerbuka
          .where((i) =>
              !dipakai.contains(i.id) &&
              (_sisaTagihanTerbuka(i) - m.nominal).abs() < 1 &&
              selisihHariKerja(i.tanggal, m.tanggal) <= 3)
          .toList()
        ..sort((a, b) => selisihHariKerja(a.tanggal, m.tanggal)
            .compareTo(selisihHariKerja(b.tanggal, m.tanggal)));
      if (kandidat.isEmpty) continue;
      final pilih = kandidat.first;
      dipakai.add(pilih.id);
      hasil[m.id] = pilih;
    }
    return hasil;
  }

  /// Lunasi seluruh pasangan mutasi->invoice 1-ke-1 secara berurutan tanpa dobel bayar.
  Future<int> lunasiOtomatisDariMutasi() async {
    final pairs = pasangkanMutasiKeInvoice();
    var count = 0;
    for (final e in pairs.entries) {
      await lunasiDariMutasi(e.key, invoiceId: e.value.id);
      count++;
    }
    return count;
  }

  /// Catat mutasi sebagai pembayaran [invoiceId] (uang masuk) atau [hutangId] (uang keluar), tertaut ke mutasinya.
  Future<void> lunasiDariMutasi(String mutasiId, {String? invoiceId, String? hutangId}) async {
    final m = db.bankMutations.where((x) => x.id == mutasiId).firstOrNull;
    if (m == null) throw ArgumentError('Mutasi tidak ditemukan.');
    if (m.isMatched) throw StateError('Mutasi ini sudah tercatat di buku kas.');
    final ket = m.keterangan.replaceFirst(PREFIX_MUTASI_MASUK, '').replaceFirst(PREFIX_MUTASI_KELUAR, '').trim();
    final tanggal = normalTanggal(m.tanggal);
    if (invoiceId != null) {
      if (pembayaranStaging case final staging?) {
        if (!(m.id.startsWith('BM-BCA-') || m.id.startsWith('BM-REK-')) ||
            !m.keterangan.startsWith(PREFIX_MUTASI_MASUK) || m.rekening == null) {
          throw StateError('Pencocokan staging memerlukan rekening dan nomor referensi bank.');
        }
        if (!db.store.invoices.containsKey(invoiceId)) throw ArgumentError('Invoice tidak ditemukan.');
        await staging.bayar(
          db, invoiceId: invoiceId, nominal: m.nominal, tanggal: tanggal,
          metode: 'Transfer Bank', sumberDana: m.rekening, buktiPath: buktiMutasi(m),
          catatan: 'Dari mutasi bank: $ket', mutasiBankId: m.id,
        );
      } else {
        await recordInvoicePaymentWithProof(
          invoiceId: invoiceId,
          jumlah: m.nominal,
          tanggal: tanggal,
          metode: 'Transfer Bank ${m.rekening ?? ''}'.trim(),
          buktiPath: buktiMutasi(m),
          sumberDana: m.rekening,
          catatan: 'Dari mutasi bank: $ket',
        );
      }
    } else if (hutangId != null) {
      if (pembayaranStaging != null) throw StateError('Pencocokan hutang staging belum tersedia.');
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
