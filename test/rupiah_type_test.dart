import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  test('I5: Rupiah adalah int dengan konversi bulat keRupiah & rupiahDariFirestore', () {
    const Rupiah nominal = 150000;
    expect(nominal, isA<int>());

    expect(keRupiah(1234.5), 1235);
    expect(keRupiah(1234.4), 1234);
    expect(keRupiah(-100.6), -101);
    expect(keRupiah(50000), 50000);

    expect(rupiahDariFirestore(null), 0);
    expect(rupiahDariFirestore(25000), 25000);
    expect(rupiahDariFirestore(25000.7), 25001);
    expect(rupiahDariFirestore('75000'), 75000);
    expect(rupiahDariFirestore('75000.4'), 75000);
    expect(rupiahDariFirestore('bukan-angka'), 0);

    final d = rupiahKeDouble(nominal);
    expect(d, 150000.0);
    expect(d, isA<double>());
    expect(bulatAkun(1234.6), 1235.0);
  });
}
