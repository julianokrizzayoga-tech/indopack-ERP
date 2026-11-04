// Aturan otomatis mutasi bank (Odoo: Reconciliation Models): kata kunci + arah uang -> kategori kas.
// Baris yang cocok bisa dicatat sekaligus. Pencatatannya memakai catatMutasiKeKas, jadi tidak bisa tercatat dua kali.
import 'entities.dart';
import 'helpers.dart' show PREFIX_MUTASI_KELUAR, PREFIX_MUTASI_MASUK;
import 'indopack_repository.dart';

class AturanMutasi {
  const AturanMutasi({required this.kata, required this.masuk, required this.kategori, this.keterangan = ''});

  final String kata, kategori;
  final bool masuk;

  /// Kosong = keterangan dari bank dipakai apa adanya.
  final String keterangan;

  /// Cocok per kata utuh: "ADM" tidak cocok dengan "MADMUN".
  bool cocok(String teks, bool masukMutasi) {
    if (masuk != masukMutasi) return false;
    return RegExp('(?<![A-Z0-9])${RegExp.escape(kata.trim().toUpperCase())}(?![A-Z0-9])').hasMatch(teks.toUpperCase());
  }
}

/// Satu aturan per baris: kata|MASUK atau KELUAR|kategori|keterangan.
List<AturanMutasi> bacaAturanMutasi(String? teks) => [
      for (final b in (teks ?? '').split('\n'))
        if (b.split('|') case [final kata, final arah, final kategori, ...final sisa] when kata.trim().isNotEmpty && kategori.trim().isNotEmpty)
          AturanMutasi(kata: kata.trim(), masuk: arah == 'MASUK', kategori: kategori.trim(), keterangan: sisa.isEmpty ? '' : sisa.first.trim()),
    ];

String _bersih(String s) => s.replaceAll('|', '/').replaceAll('\n', ' ').trim();

String tulisAturanMutasi(List<AturanMutasi> l) =>
    l.map((a) => [_bersih(a.kata), a.masuk ? 'MASUK' : 'KELUAR', _bersih(a.kategori), _bersih(a.keterangan)].join('|')).join('\n');

/// Aturan yang berlaku untuk satu keterangan. Dua aturan berbeda cocok = null, supaya dicek manusia.
AturanMutasi? aturanCocok(List<AturanMutasi> daftar, String teks, bool masuk) {
  final l = daftar.where((a) => a.cocok(teks, masuk)).toList();
  return l.length == 1 ? l.single : null;
}

extension AturanMutasiRepo on IndopackRepository {
  List<AturanMutasi> get aturanMutasi => bacaAturanMutasi(db.store.companyProfile?.aturanMutasi);

  Future<void> simpanAturanMutasi(List<AturanMutasi> daftar) async {
    final kunci = <String>{};
    for (final a in daftar) {
      if (a.kata.trim().length < 3) throw ArgumentError('Kata kunci minimal 3 huruf.');
      if (a.kategori.trim().isEmpty) throw ArgumentError('Pilih kategori untuk "${a.kata}".');
      if (!kunci.add('${a.kata.trim().toUpperCase()}|${a.masuk}')) throw ArgumentError('Kata kunci "${a.kata}" sudah ada.');
    }
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    await saveCompanyProfile(p.copyWith(aturanMutasi: tulisAturanMutasi(daftar), updatedAt: DateTime.now().millisecondsSinceEpoch));
  }

  AturanMutasi? aturanUntukMutasi(BankMutationEntity m) {
    final masuk = !m.keterangan.startsWith(PREFIX_MUTASI_KELUAR);
    final teks = m.keterangan.replaceFirst(PREFIX_MUTASI_MASUK, '').replaceFirst(PREFIX_MUTASI_KELUAR, '');
    return aturanCocok(aturanMutasi, teks, masuk);
  }

  /// Mutasi yang boleh dicatat otomatis. Nominal yang sama dengan tagihan/hutang tidak ikut, karena
  /// harus lewat pelunasan supaya piutang/hutangnya tertutup.
  List<({BankMutationEntity mutasi, AturanMutasi aturan})> mutasiSiapAturan(Iterable<BankMutationEntity> daftar) => [
        for (final m in daftar)
          if (!m.isMatched && saranPelunasanMutasi(m) == null && saranHutangMutasi(m) == null)
            if (aturanUntukMutasi(m) case final a?) (mutasi: m, aturan: a),
      ];

  Future<int> catatMutasiSesuaiAturan(Iterable<BankMutationEntity> daftar, {String? rekeningBawaan}) => catatMutasiKeKas(
        [for (final x in mutasiSiapAturan(daftar)) (mutasiId: x.mutasi.id, kategori: x.aturan.kategori, keterangan: x.aturan.keterangan)],
        rekeningBawaan: rekeningBawaan,
      );
}
