import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/pesan_wa.dart';
import 'package:gudangku/core/template_chat.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('kolom terisi; data yang tidak ada membuang barisnya; kolom tak dikenal dibiarkan', () {
    expect(isiTemplate('Halo {nama}\nRek: {rekening}\nDikirim{kurir}.\n{salah}', {'nama': 'Budi', 'rekening': null, 'kurir': ''}), 'Halo Budi\nDikirim.\n{salah}');
  });

  test('tiap template bawaan hanya memakai kolom yang dijelaskan', () {
    for (final t in daftarTemplateChat) {
      final dipakai = RegExp(r'\{([a-z_]+)\}').allMatches(t.bawaan).map((m) => m[1]).toSet();
      expect(dipakai, t.kolom.keys.toSet(), reason: t.id);
    }
  });

  test('teks bawaan penagihan tidak berubah, dan teks yang disimpan dipakai', () {
    const rek = RekeningWa('BCA', '123', 'Indopack');
    expect(PengingatTagihan.pesanPengingat('Toni', 'INV-1', 1000, '2026-10-20', '2026-10-16', rek),
        'Halo Toni, kami dari Indopack Lestari ingin mengingatkan tagihan INV-1 sebesar *Rp 1.000*, jatuh tempo 2026-10-20.\nPembayaran bisa ditransfer ke BCA 123 a.n. Indopack.\nAbaikan pesan ini jika sudah membayar. Terima kasih.');
    expect(PengingatTagihan.pesanPengingat('Toni', 'INV-1', 1000, null, '2026-10-16', null, const {'ingat_lunas': 'Pak {nama} tagihan {sisa}\n{rekening}'}), 'Pak Toni tagihan Rp 1.000');
  });

  test('simpan template tersinkron lewat profil; dikosongkan kembali ke bawaan', () async {
    final r = IndopackRepository(AppDatabase());
    await r.simpanTemplateChat('po', 'PO {nomor}');
    expect(r.chat('po', {'nomor': 'P1'}), 'PO P1');
    expect(r.db.store.companyProfile!.templateChat, contains('PO {nomor}'));
    await r.simpanTemplateChat('po', '  ');
    expect(r.chat('po', {'nama': 'A', 'nomor': 'P1', 'rincian': '- x', 'total': 'Rp 1', 'tanggal': null}), 'Halo A, kami pesan (P1):\n- x\nTotal Rp 1.\nTerima kasih. — Indopack Lestari');
    expect(r.db.store.companyProfile!.templateChat, '');
  });
}
