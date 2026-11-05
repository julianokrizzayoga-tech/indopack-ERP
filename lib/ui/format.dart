// Format angka & tanggal Indonesia untuk tampilan.

const bulanPendek = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
const bulanPanjang = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
const hariPendek = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
const hariPanjang = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

/// 1234567 -> "1.234.567"
String angka(num v) {
  final s = v.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '${v.round() < 0 ? '-' : ''}$b';
}

/// Rp 1.250.000
String rp(num v) => v.round() < 0 ? '−Rp ${angka(-v)}' : 'Rp ${angka(v)}';

/// Rp 12,4 jt / Rp 950 rb
String rpRingkas(num v) => v < 0 ? '−${rpRingkas(-v)}' : 'Rp ${ringkas(v)}';

/// 12,4 jt / 950 rb / 800
String ringkas(num v) {
  final a = v.abs();
  final s = v < 0 ? '−' : '';
  if (a >= 1e9) return '$s${_desimal(a / 1e9)} M';
  if (a >= 1e6) return '$s${_desimal(a / 1e6)} jt';
  if (a >= 1e3) return '$s${(a / 1e3).round()} rb';
  return '$s${angka(a)}';
}

String _desimal(num v) {
  final t = v.toStringAsFixed(v >= 100 ? 0 : (v == v.roundToDouble() ? 0 : 1));
  return t.replaceAll('.', ',');
}

/// 0.208 -> "20,8%"
String persen(double rasio) => '${(rasio * 100).toStringAsFixed(1).replaceAll('.', ',')}%';

/// 6.5 -> "6,5"
String desimal(double v, [int d = 1]) {
  final t = v.toStringAsFixed(d);
  return (t.endsWith('.0') ? t.substring(0, t.length - 2) : t).replaceAll('.', ',');
}

/// "2026-10-22" -> DateTime (null bila kosong/salah).
DateTime? parseTgl(String? s) => (s == null || s.isEmpty) ? null : DateTime.tryParse(s);

/// DateTime -> "2026-10-22" (format simpan di database).
String isoTgl(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 22 Okt 2026
String tgl(DateTime d) => '${d.day} ${bulanPendek[d.month - 1]} ${d.year}';

/// 22 Okt
String tglPendek(DateTime d) => '${d.day} ${bulanPendek[d.month - 1]}';

/// Kamis, 22 Okt 2026
String tglHari(DateTime d) => '${hariPanjang[d.weekday - 1]}, ${tgl(d)}';

/// "2026-10-22" -> "22 Okt 2026" (atau teks asli bila tak terbaca).
String tglDari(String? s) {
  final d = parseTgl(s);
  return d == null ? (s ?? '-') : tgl(d);
}

/// " · oleh rafkazrul" dari email pencatat, kosong untuk data lama. Bagian depan email cukup untuk membedakan staf.
String tandaOleh(String? email) {
  final nama = (email ?? '').split('@').first.trim();
  return nama.isEmpty ? '' : ' · oleh $nama';
}

String jam(DateTime d) => '${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';

/// Waktu relatif singkat: "baru saja", "12 menit lalu", "3 jam lalu", "2 hari lalu".
String lalu(DateTime d, [DateTime? now]) {
  final diff = (now ?? DateTime.now()).difference(d);
  if (diff.inMinutes < 1) return 'baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  return '${diff.inDays} hari lalu';
}

int parseAngka(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
