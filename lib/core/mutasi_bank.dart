// Rekonsiliasi mutasi bank dan cek saldo rekening koran.
import 'akuntansi.dart' show normalTanggal;
import 'indopack_repository.dart';

class RekonsiliasiSaldoInfo {
  final String rekening;
  final String tanggal;
  final double saldoBank;
  final double saldoApp;
  final double selisih;

  const RekonsiliasiSaldoInfo({
    required this.rekening,
    required this.tanggal,
    required this.saldoBank,
    required this.saldoApp,
    required this.selisih,
  });
}

extension MutasiBankSaldo on IndopackRepository {
  /// Cek saldo bank vs app untuk [rekening] pada tanggal mutasi terakhir yang memiliki kolom saldo.
  RekonsiliasiSaldoInfo? cekSaldoRekeningKoran(String rekening) {
    final target = rekening.trim().toLowerCase();
    final mutasiRek = db.bankMutations.where((m) {
      if (m.saldo == null) return false;
      final rek = (m.rekening ?? '').trim().toLowerCase();
      return rek == target || (rek.isEmpty && (target == 'bank' || target == 'semua'));
    }).toList();
    if (mutasiRek.isEmpty) return null;

    // Cari tanggal terakhir dari mutasi yang memiliki saldo
    final tanggalTerakhir = mutasiRek
        .map((m) => normalTanggal(m.tanggal))
        .reduce((a, b) => a.compareTo(b) > 0 ? a : b);

    final mutasiTgl = mutasiRek
        .where((m) => normalTanggal(m.tanggal) == tanggalTerakhir)
        .toList();

    // Tentukan saldo bank pada baris terakhir di tanggal tersebut
    // Jika file ascending (tanggal pertama <= terakhir), ambil mutasiTgl.last
    // Jika file descending, ambil mutasiTgl.first
    final pertama = mutasiRek.first;
    final terakhir = mutasiRek.last;
    final ascending = normalTanggal(pertama.tanggal).compareTo(normalTanggal(terakhir.tanggal)) <= 0;
    final saldoBank = ascending ? mutasiTgl.last.saldo! : mutasiTgl.first.saldo!;

    // Hitung saldo buku kas di app sampai tanggal mutasi terakhir untuk rekening ini
    var saldoApp = 0.0;
    for (final t in db.store.cashflowTransactions.values) {
      if (const {'Menunggu Persetujuan', 'Ditolak', 'PENDING', 'REJECTED'}.contains(t.statusApproval)) continue;
      final s = t.sumberDana?.trim();
      final rekTx = (s != null && s.isNotEmpty)
          ? s
          : (t.metodePembayaran.toLowerCase().contains('tunai') ? 'Kas Tunai' : 'Bank');
      if (rekTx.trim().toLowerCase() != target && !(rekTx.toLowerCase() == 'bank' && target.isEmpty)) continue;
      if (normalTanggal(t.tanggal).compareTo(tanggalTerakhir) <= 0) {
        saldoApp += (t.tipe.toUpperCase() == 'MASUK' ? t.nominal : -t.nominal);
      }
    }

    final selisih = (saldoBank - saldoApp).roundToDouble();
    return RekonsiliasiSaldoInfo(
      rekening: rekening,
      tanggal: tanggalTerakhir,
      saldoBank: saldoBank,
      saldoApp: saldoApp,
      selisih: selisih,
    );
  }
}
