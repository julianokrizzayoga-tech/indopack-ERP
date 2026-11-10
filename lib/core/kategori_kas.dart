// Kategori kas yang sering dipakai (owner 2026-11-09): impor mutasi cukup pilih kategori; yang sering jadi bawaan.
import 'entities.dart';
import 'helpers.dart' show KATEGORI_SALDO_AWAL, KATEGORI_TRANSFER_INTERNAL;
import 'indopack_repository.dart';

/// Kategori terbanyak dari [kas] (kas lepas, tanpa invoice/hutang) searah [masuk]; seri → yang terakhir dipakai.
List<String> urutKategoriSering(Iterable<CashflowTransactionEntity> kas, bool masuk) {
  final n = <String, int>{}, akhir = <String, int>{};
  var i = 0;
  for (final t in kas) {
    i++;
    final k = t.kategori.trim();
    if ((t.tipe == 'MASUK') != masuk || k.isEmpty || t.invoiceId != null || t.hutangPiutangId != null) continue;
    if (k == KATEGORI_TRANSFER_INTERNAL || k == KATEGORI_SALDO_AWAL) continue;
    n[k] = (n[k] ?? 0) + 1;
    akhir[k] = i;
  }
  return n.keys.toList()..sort((a, b) => n[b] != n[a] ? n[b]!.compareTo(n[a]!) : akhir[b]!.compareTo(akhir[a]!));
}

extension KategoriKas on IndopackRepository {
  /// [batas] kategori kas yang paling sering dipakai untuk arah [masuk].
  List<String> kategoriSering(bool masuk, {int batas = 5}) =>
      urutKategoriSering(db.store.cashflowTransactions.values, masuk).take(batas).toList();

  /// Kategori yang paling sering dipakai untuk mutasi dengan kata kunci [kunci] (mis. "PLN"); null = belum pernah.
  String? kategoriSeringUntukKata(String kunci, bool masuk, {String? kecualiMutasi}) {
    final kas = [
      for (final m in db.bankMutations)
        if (m.id != kecualiMutasi && m.matchedTransactionId != null && IndopackRepository.kataKunciMutasi(m.keterangan) == kunci)
          ?db.store.cashflowTransactions[m.matchedTransactionId],
    ];
    return urutKategoriSering(kas, masuk).firstOrNull;
  }
}
