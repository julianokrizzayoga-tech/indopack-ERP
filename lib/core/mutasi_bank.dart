// Rekonsiliasi mutasi bank dan cek saldo rekening koran.
import 'akuntansi.dart' show normalTanggal;
import 'catat_galat.dart';
import 'entities.dart';
import 'firestore_sync_manager.dart';
import 'helpers.dart' show PREFIX_MUTASI_KELUAR, PREFIX_MUTASI_MASUK;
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

  /// Transaksi kas yang nominal, tanggal, dan arahnya sama dengan mutasi bank
  List<CashflowTransactionEntity> calonPasanganKas(BankMutationEntity mut) {
    final arah = mut.keterangan.startsWith(PREFIX_MUTASI_MASUK)
        ? 'MASUK'
        : (mut.keterangan.startsWith(PREFIX_MUTASI_KELUAR) ? 'KELUAR' : null);
    final idMutasiLokal = {for (final m in db.bankMutations) 'MUTASI-${m.id}'};
    final matchedKasIds = {
      for (final m in db.bankMutations)
        if (m.isMatched && m.matchedTransactionId != null && m.id != mut.id)
          m.matchedTransactionId!
    };

    return db.store.cashflowTransactions.values.where((tx) {
      if (matchedKasIds.contains(tx.id)) return false;
      if ((tx.nominal - mut.nominal).abs() >= 0.01) return false;
      if (mut.rekening != null && (tx.sumberDana ?? '').isNotEmpty && tx.sumberDana != mut.rekening) return false;
      if (idMutasiLokal.contains(tx.referensiTransaksi) && tx.referensiTransaksi != 'MUTASI-${mut.id}') return false;
      if (arah != null && tx.tipe != arah) return false;
      if (tx.metodePembayaran.toLowerCase().contains('tunai')) return false;
      final sameDate = normalTanggal(tx.tanggal) == normalTanggal(mut.tanggal);
      final matchRef = tx.referensiTransaksi != null &&
          tx.referensiTransaksi!.trim().isNotEmpty &&
          mut.keterangan.toLowerCase().contains(tx.referensiTransaksi!.toLowerCase());
      final matchKet = tx.keterangan.trim().isNotEmpty &&
          mut.keterangan.toLowerCase().contains(tx.keterangan.toLowerCase());
      return sameDate || matchRef || matchKet;
    }).toList();
  }

  /// Pasangkan mutasi bank secara manual dengan transaksi kas pilihan admin.
  Future<void> pasangkanMutasiDenganKas(String mutasiId, String kasId) async {
    final mIdx = db.bankMutations.indexWhere((m) => m.id == mutasiId);
    if (mIdx < 0) return;
    final tx = db.store.cashflowTransactions[kasId];
    if (tx == null) return;
    db.bankMutations[mIdx] = db.bankMutations[mIdx].copyWith(
      isMatched: true,
      matchedTransactionId: kasId,
    );
    if ((tx.referensiTransaksi ?? '').isEmpty) {
      db.store.cashflowTransactions[kasId] = tx.copyWith(referensiTransaksi: 'MUTASI-$mutasiId');
      try {
        await FirestoreSyncManager.syncCashflowTransaction(db.store.cashflowTransactions[kasId]!);
      } catch (e) {
        catatGalat('repo.pasangkanMutasi', e);
      }
    }
  }
}
