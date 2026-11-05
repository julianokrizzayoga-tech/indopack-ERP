import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/opname_bersama.dart';

void main() {
  const a = HitungBersama(hitungan: 90, sistem: 100, oleh: 'a@x');

  test('dokumen dibaca per barang, baris rusak dilewati, dokumen kosong jadi sesi kosong', () {
    final b = barisDariDokumen({
      'baris': {
        'CUP': a.toMap(),
        'RUSAK': {'hitungan': 'x'},
      },
    });
    expect(b.keys, ['CUP']);
    expect((b['CUP']!.hitungan, b['CUP']!.sistem, b['CUP']!.oleh), (90, 100, 'a@x'));
    expect(barisDariDokumen(null), isEmpty);
  });

  test('menyalakan opsi hanya mengunggah hitungan yang belum ada di cloud', () {
    final u = barisUntukDiunggah({'CUP': 50, 'LID': 7}, {'CUP': 60, 'LID': 8}, {'CUP': a}, 'b@x');
    expect(u.keys, ['LID']);
    expect((u['LID']!.hitungan, u['LID']!.sistem, u['LID']!.oleh), (7, 8, 'b@x'));
  });

  test('konflik hanya bila orang lain sudah menghitung dengan angka berbeda', () {
    expect(konflikHitung(a, 80, 'b@x'), isTrue);
    expect(konflikHitung(a, 90, 'b@x'), isFalse, reason: 'angka sama');
    expect(konflikHitung(a, 80, 'a@x'), isFalse, reason: 'mengoreksi hitungan sendiri');
    expect(konflikHitung(null, 80, 'b@x'), isFalse, reason: 'belum dihitung');
  });
}
