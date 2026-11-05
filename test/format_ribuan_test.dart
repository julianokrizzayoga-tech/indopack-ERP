import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/ui/format.dart';
import 'package:gudangku/ui/kit.dart';

void main() {
  test('kolom rupiah: titik ribuan otomatis dan terbaca balik', () {
    String ketik(String s) => const FormatRibuan().formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: s)).text;
    expect(ketik('1500000'), '1.500.000');
    expect(ketik('1.500.0001'), '15.000.001');
    expect(ketik('007'), '7');
    expect(ketik(''), '');
    expect(parseAngka(ketik('2500000')), 2500000);
  });

  test('tandaOleh: bagian depan email, kosong untuk data lama', () {
    expect(tandaOleh('rafkazrul@gmail.com'), ' · oleh rafkazrul');
    expect(tandaOleh(null), '');
    expect(tandaOleh(''), '');
  });
}
