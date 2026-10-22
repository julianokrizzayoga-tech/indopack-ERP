part of '../main.dart';

const _bulan = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

/// 1234567 -> "1.234.567"
String angka(num v) {
  final s = v.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '${v < 0 ? '-' : ''}$b';
}

String rp(num v) => v < 0 ? '-Rp ${angka(-v)}' : 'Rp ${angka(v)}';

String rpRingkas(num v) {
  if (v.abs() >= 1000000) {
    return 'Rp ${(v / 1000000).toStringAsFixed(1).replaceAll('.', ',')} jt';
  }
  if (v.abs() >= 1000) return 'Rp ${(v / 1000).round()} rb';
  return rp(v);
}

String persen(double v) => '${(v * 100).toStringAsFixed(1).replaceAll('.', ',')}%';

String tgl(DateTime d) => '${d.day} ${_bulan[d.month - 1]} ${d.year}';
String tglPendek(DateTime d) => '${d.day} ${_bulan[d.month - 1]}';

int parseAngka(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
