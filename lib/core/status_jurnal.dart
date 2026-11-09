// Status posting jurnal (audit 2026-11 A1). Jurnal hanya dibuat di HP pembukuan, jadi laporan di semua HP bisa
// tertinggal tanpa tanda. Dihitung dari data yang sudah ada (tanpa field baru), supaya tidak ada tulisan ke profil
// usaha setiap posting yang bisa menimpa perubahan dari HP lain.
import 'akuntansi.dart';
import 'entities.dart';
import 'indopack_repository.dart';

/// [dipostingPada] = waktu jurnal terakhir dibuat (ms), dari `JurnalEntity.createdAt`.
typedef StatusJurnal = ({String? jurnalSampai, String? transaksiSampai, int hariTertinggal, int? dipostingPada});

String? _maks(Iterable<String> tanggal) => tanggal.isEmpty ? null : tanggal.reduce((a, b) => a.compareTo(b) >= 0 ? a : b);

/// [hariTertinggal] = selisih hari antara transaksi terbaru (kas sah, invoice terkirim) dan jurnal terbaru.
/// shortcut: transaksi baru bertanggal lebih lama dari jurnal terakhir tidak terdeteksi; cukup untuk "lupa buka HP pembukuan".
StatusJurnal hitungStatusJurnal(Iterable<JurnalEntity> jurnal, Iterable<CashflowTransactionEntity> kas, Iterable<InvoiceEntity> invoice) {
  final sah = [for (final x in jurnal) if (x.kunci != KUNCI_TUTUP_BUKU) x];
  final j = _maks([for (final x in sah) if (x.dibalikDari == null) normalTanggal(x.tanggal)]);
  final posting = sah.isEmpty ? null : sah.map((x) => x.createdAt).reduce((a, b) => a > b ? a : b);
  final t = _maks([
    for (final x in kas) if (jurnalKas(x, null) != null) normalTanggal(x.tanggal),
    for (final i in invoice) if (i.tanggalKirim != null && i.statusApproval == 'Disetujui' && i.statusPesanan.toLowerCase() != 'batal') normalTanggal(i.tanggalKirim!),
  ]);
  final dt = t == null ? null : DateTime.tryParse(t), dj = j == null ? null : DateTime.tryParse(j);
  final hari = dt == null ? 0 : (dj == null ? 999 : dt.difference(dj).inDays);
  return (jurnalSampai: j, transaksiSampai: t, hariTertinggal: hari < 0 ? 0 : hari, dipostingPada: posting);
}

extension StatusJurnalRepo on IndopackRepository {
  StatusJurnal statusJurnal() => hitungStatusJurnal(db.store.jurnals.values, db.store.cashflowTransactions.values, db.store.invoices.values);

  /// HP ini yang memposting jurnal (atau belum ada HP pembukuan).
  bool get hpPembukuan {
    final hp = db.store.companyProfile?.perangkatJurnal ?? '';
    return hp.isEmpty || hp == IndopackRepository.kodePerangkat;
  }
}
