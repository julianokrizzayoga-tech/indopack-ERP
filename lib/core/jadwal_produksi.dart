// JadwalProduksi (Flutter) — 1:1 port dari com.gudangku.admin.utils.JadwalProduksi.kt.
// Menghitung jam persiapan screen + sablon dan menyusun antrean kerja harian (Odoo Work Center).

class LocalDate implements Comparable<LocalDate> {
  final int year;
  final int month;
  final int day;

  const LocalDate(this.year, this.month, this.day);

  static LocalDate of(int year, int month, int day) =>
      LocalDate(year, month, day);

  factory LocalDate.fromDateTime(DateTime dt) =>
      LocalDate(dt.year, dt.month, dt.day);

  static LocalDate now() => LocalDate.fromDateTime(DateTime.now());

  static LocalDate parse(String s) {
    final clean = s.trim();
    final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(clean);
    if (iso != null) {
      final y = int.parse(iso.group(1)!);
      final m = int.parse(iso.group(2)!);
      final d = int.parse(iso.group(3)!);
      if (m < 1 || m > 12 || d < 1 || d > 31) {
        throw FormatException('Invalid LocalDate: $s');
      }
      final check = DateTime.utc(y, m, d);
      if (check.year != y || check.month != m || check.day != d) {
        throw FormatException('Invalid calendar date: $s');
      }
      return LocalDate(y, m, d);
    }
    final dmy = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(clean);
    if (dmy != null) {
      final d = int.parse(dmy.group(1)!);
      final m = int.parse(dmy.group(2)!);
      final y = int.parse(dmy.group(3)!);
      final check = DateTime.utc(y, m, d);
      if (check.year != y || check.month != m || check.day != d) {
        throw FormatException('Invalid calendar date: $s');
      }
      return LocalDate(y, m, d);
    }
    throw FormatException('Invalid LocalDate: $s');
  }

  static LocalDate? tryParse(String? s) {
    if (s == null || s.trim().isEmpty) return null;
    try {
      return LocalDate.parse(s);
    } catch (_) {
      return null;
    }
  }

  DateTime toDateTimeUtc() => DateTime.utc(year, month, day);

  DateTime toDateTime() => DateTime.utc(year, month, day);

  int get weekday => toDateTimeUtc().weekday; // 1 = Mon .. 6 = Sat, 7 = Sun

  LocalDate plusDays(int days) {
    final dt = toDateTimeUtc().add(Duration(days: days));
    return LocalDate(dt.year, dt.month, dt.day);
  }

  bool operator <(LocalDate other) => compareTo(other) < 0;
  bool operator <=(LocalDate other) => compareTo(other) <= 0;
  bool operator >(LocalDate other) => compareTo(other) > 0;
  bool operator >=(LocalDate other) => compareTo(other) >= 0;

  @override
  int compareTo(LocalDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

class JadwalAturan {
  final double jamKerjaPerHari;
  final Map<LocalDate, double> jamKhusus;
  final double jamScreenBaru;
  final double jamScreenAda;
  final int pcsPerJamCup;
  final int pcsPerJamBowl;

  const JadwalAturan({
    this.jamKerjaPerHari = 10.0,
    this.jamKhusus = const {},
    this.jamScreenBaru = 2.0,
    this.jamScreenAda = 1.0,
    this.pcsPerJamCup = 1000,
    this.pcsPerJamBowl = 500,
  });

  JadwalAturan copyWith({
    double? jamKerjaPerHari,
    Map<LocalDate, double>? jamKhusus,
    double? jamScreenBaru,
    double? jamScreenAda,
    int? pcsPerJamCup,
    int? pcsPerJamBowl,
  }) =>
      JadwalAturan(
        jamKerjaPerHari: jamKerjaPerHari ?? this.jamKerjaPerHari,
        jamKhusus: jamKhusus ?? this.jamKhusus,
        jamScreenBaru: jamScreenBaru ?? this.jamScreenBaru,
        jamScreenAda: jamScreenAda ?? this.jamScreenAda,
        pcsPerJamCup: pcsPerJamCup ?? this.pcsPerJamCup,
        pcsPerJamBowl: pcsPerJamBowl ?? this.pcsPerJamBowl,
      );
}

class JadwalItem {
  final String id;
  final double jam;
  final LocalDate? deadline;

  const JadwalItem({
    required this.id,
    required this.jam,
    this.deadline,
  });
}

class JadwalRencana {
  final String id;
  final double jam;
  final Map<LocalDate, double> perHari;
  final LocalDate? selesai;
  final bool telat;

  const JadwalRencana({
    required this.id,
    required this.jam,
    required this.perHari,
    required this.selesai,
    required this.telat,
  });

  LocalDate? get mulai => perHari.keys.isNotEmpty ? perHari.keys.first : null;
}

class JadwalHasil {
  final List<JadwalRencana> rencana;
  final Map<LocalDate, double> beban;

  const JadwalHasil(this.rencana, this.beban);

  JadwalRencana? untuk(String id) {
    for (final r in rencana) {
      if (r.id == id) return r;
    }
    return null;
  }
}

class JadwalProduksi {
  static const double _eps = 1e-9;

  static bool isBowl(String namaBarang) {
    final lower = namaBarang.toLowerCase();
    return lower.contains('bowl') || lower.contains('mangkok');
  }

  static int kecepatan(String namaBarang, JadwalAturan a) =>
      isBowl(namaBarang) ? a.pcsPerJamBowl : a.pcsPerJamCup;

  static double jamTask(
    int qty,
    bool logoBaru,
    int kecepatan, [
    JadwalAturan a = const JadwalAturan(),
  ]) {
    final screen = logoBaru ? a.jamScreenBaru : a.jamScreenAda;
    final safeQty = qty < 0 ? 0 : qty;
    final safeSpeed = kecepatan < 1 ? 1 : kecepatan;
    return screen + safeQty.toDouble() / safeSpeed;
  }

  static double kapasitas(LocalDate tgl, JadwalAturan a) {
    if (a.jamKhusus.containsKey(tgl)) {
      return a.jamKhusus[tgl]!;
    }
    if (tgl.weekday == DateTime.saturday || tgl.weekday == DateTime.sunday) {
      return 0.0;
    }
    return a.jamKerjaPerHari;
  }

  static JadwalHasil susun(
    List<JadwalItem> antrean,
    LocalDate dari,
    JadwalAturan a, {
    int batasHari = 366,
  }) {
    final beban = <LocalDate, double>{};
    final akhir = dari.plusDays(batasHari);
    var tgl = dari;
    var sisaHari = kapasitas(tgl, a);
    final rencana = <JadwalRencana>[];

    for (final item in antrean) {
      var sisa = item.jam;
      final perHari = <LocalDate, double>{};
      while (sisa > _eps && tgl < akhir) {
        if (sisaHari <= _eps) {
          tgl = tgl.plusDays(1);
          sisaHari = kapasitas(tgl, a);
          continue;
        }
        final pakai = sisa < sisaHari ? sisa : sisaHari;
        perHari[tgl] = (perHari[tgl] ?? 0.0) + pakai;
        beban[tgl] = (beban[tgl] ?? 0.0) + pakai;
        sisa -= pakai;
        sisaHari -= pakai;
      }
      final selesai = sisa > _eps
          ? null
          : (perHari.keys.isNotEmpty ? perHari.keys.last : tgl);
      final telat = selesai == null ||
          (item.deadline != null && selesai > item.deadline!);
      rencana.add(
        JadwalRencana(
          id: item.id,
          jam: item.jam,
          perHari: perHari,
          selesai: selesai,
          telat: telat,
        ),
      );
    }
    return JadwalHasil(rencana, beban);
  }

  /// Format simpan: "yyyy-MM-dd=jam;..." (jam 0 = libur). Baris rusak dilewati.
  static Map<LocalDate, double> bacaJamKhusus(String? teks) {
    if (teks == null || teks.trim().isEmpty) return {};
    final map = <LocalDate, double>{};
    for (final bagian in teks.split(';')) {
      final parts = bagian.split('=');
      if (parts.length != 2) continue;
      final tgl = LocalDate.tryParse(parts[0].trim());
      if (tgl == null) continue;
      final jam = double.tryParse(parts[1].trim());
      if (jam == null || jam < 0) continue;
      map[tgl] = jam;
    }
    return map;
  }

  static String tulisJamKhusus(Map<LocalDate, double> m) {
    final sortedKeys = m.keys.toList()..sort();
    return sortedKeys.map((t) {
      final j = m[t]!;
      final jStr = (j % 1.0 == 0.0) ? j.toInt().toString() : j.toString();
      return '$t=$jStr';
    }).join(';');
  }
}
