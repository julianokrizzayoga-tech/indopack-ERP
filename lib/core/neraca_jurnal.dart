// Kartu kekayaan dari jurnal (audit 2026-11 A2). Dulu dihitung dari data sumber: piutang ikut invoice yang belum
// dikirim dan laba ditahan hanya sisa hitungan, sehingga berbeda dengan layar Neraca.
import 'akuntansi.dart';
import 'indopack_repository.dart';

/// Ringkasan neraca dari saldo jurnal: kas, piutang (usaha + lain), persediaan, aset lain, kewajiban, ekuitas setor.
Neraca neracaDariJurnal(LaporanKeuangan lap) {
  double saldo(String akun) => lap.neracaSaldo.where((s) => s.akun == akun).fold(0.0, (a, s) => a + s.saldo);
  final kas = saldo(Akun.KAS), persediaan = saldo(Akun.PERSEDIAAN);
  final piutang = saldo(Akun.PIUTANG_USAHA) + saldo(Akun.PIUTANG_LAIN);
  return Neraca(
    kas: kas,
    piutang: piutang,
    persediaan: persediaan,
    asetLain: lap.totalAset - kas - piutang - persediaan,
    utang: lap.totalKewajiban,
    modalDisetor: lap.ekuitas,
  );
}

extension NeracaJurnal on IndopackRepository {
  /// Neraca per [sampai] (yyyy-MM-dd) dari jurnal; data sumber hanya kalau jurnal belum pernah diposting.
  Future<Neraca> neracaKekayaan(String sampai) async {
    final lj = await laporanJurnal('2000-01-01', sampai);
    return lj == null ? neraca() : neracaDariJurnal(lj.laporan);
  }
}
