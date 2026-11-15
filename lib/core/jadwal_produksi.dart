import 'dart:math' as math;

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

  /// Jam dinding mulai kerja (9.0 = 09.00) dan istirahat; dipakai untuk slot jam di papan jadwal.
  final double jamMulai;
  final double istirahatMulai;
  final double istirahatLama;

  /// Hari kerja kirim ekspedisi sebelum deadline customer (Odoo: security lead time). 0 = tanpa jeda.
  final int hariKirim;

  /// Efisiensi cetak (%): waktu cetak = qty ÷ (kecepatan × efisiensi). Screen tidak ikut.
  final int efisiensiPersen;

  const JadwalAturan({
    this.jamKerjaPerHari = 7.0,
    this.jamKhusus = const {},
    this.jamScreenBaru = 2.0,
    this.jamScreenAda = 1.0,
    this.pcsPerJamCup = 1000,
    this.pcsPerJamBowl = 500,
    this.jamMulai = 9.0,
    this.istirahatMulai = 12.0,
    this.istirahatLama = 1.0,
    this.hariKirim = 0,
    this.efisiensiPersen = 100,
  });

  JadwalAturan copyWith({
    double? jamKerjaPerHari,
    Map<LocalDate, double>? jamKhusus,
    double? jamScreenBaru,
    double? jamScreenAda,
    int? pcsPerJamCup,
    int? pcsPerJamBowl,
    double? jamMulai,
    double? istirahatMulai,
    double? istirahatLama,
    int? hariKirim,
    int? efisiensiPersen,
  }) =>
      JadwalAturan(
        jamKerjaPerHari: jamKerjaPerHari ?? this.jamKerjaPerHari,
        jamKhusus: jamKhusus ?? this.jamKhusus,
        jamScreenBaru: jamScreenBaru ?? this.jamScreenBaru,
        jamScreenAda: jamScreenAda ?? this.jamScreenAda,
        pcsPerJamCup: pcsPerJamCup ?? this.pcsPerJamCup,
        pcsPerJamBowl: pcsPerJamBowl ?? this.pcsPerJamBowl,
        jamMulai: jamMulai ?? this.jamMulai,
        istirahatMulai: istirahatMulai ?? this.istirahatMulai,
        istirahatLama: istirahatLama ?? this.istirahatLama,
        hariKirim: hariKirim ?? this.hariKirim,
        efisiensiPersen: efisiensiPersen ?? this.efisiensiPersen,
      );

  /// "09:00-17:00;12:00-13:00" → jam mulai, kapasitas (tanpa istirahat), istirahat. Isian rusak → null.
  static ({double mulai, double kapasitas, double istirahatMulai, double istirahatLama})? bacaJamKerja(String teks) {
    double? jam(String s) {
      final p = s.trim().split(':');
      if (p.length != 2) return null;
      final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
      if (h == null || m == null || h < 0 || h > 24 || m < 0 || m > 59) return null;
      return h + m / 60;
    }

    final bagian = teks.split(';');
    final kerja = bagian.first.split('-');
    if (kerja.length != 2) return null;
    final mulai = jam(kerja[0]), selesai = jam(kerja[1]);
    if (mulai == null || selesai == null || selesai <= mulai) return null;
    var iMulai = 0.0, iLama = 0.0;
    if (bagian.length > 1 && bagian[1].trim().isNotEmpty) {
      final ist = bagian[1].split('-');
      final a = ist.length == 2 ? jam(ist[0]) : null, b = ist.length == 2 ? jam(ist[1]) : null;
      if (a != null && b != null && b > a && a >= mulai && b <= selesai) {
        iMulai = a;
        iLama = b - a;
      }
    }
    return (mulai: mulai, kapasitas: selesai - mulai - iLama, istirahatMulai: iMulai, istirahatLama: iLama);
  }
}

class JadwalItem {
  final String id;
  final double jam;
  final LocalDate? deadline;

  /// Deadline lengkap dengan jam (tanggal + jam dibutuhkan). Bila ada, telat dihitung sampai menit.
  final DateTime? deadlineWaktu;

  /// Mulai yang dikunci admin: tanggal + jam dinding. Ditempatkan sebelum antrean otomatis.
  final DateTime? kunci;

  /// Paling cepat boleh mulai (mis. barang baru datang dari PO). Tidak menggeser antrean di belakangnya.
  final DateTime? mulaiPaling;

  const JadwalItem({
    required this.id,
    required this.jam,
    this.deadline,
    this.deadlineWaktu,
    this.kunci,
    this.mulaiPaling,
  });
}

/// Potongan kerja satu tugas pada satu hari (jam dinding).
class JadwalSegmen {
  final LocalDate tanggal;
  final DateTime mulai;
  final DateTime selesai;
  final double jam;
  const JadwalSegmen(this.tanggal, this.mulai, this.selesai, this.jam);
}

class JadwalRencana {
  final String id;
  final double jam;
  final Map<LocalDate, double> perHari;
  final LocalDate? selesai;
  final bool telat;
  final List<JadwalSegmen> segmen;
  final bool dikunci;

  const JadwalRencana({
    required this.id,
    required this.jam,
    required this.perHari,
    required this.selesai,
    required this.telat,
    this.segmen = const [],
    this.dikunci = false,
  });

  LocalDate? get mulai => perHari.keys.isNotEmpty ? perHari.keys.first : null;
  DateTime? get mulaiPada => segmen.isEmpty ? null : segmen.first.mulai;
  DateTime? get selesaiPada => segmen.isEmpty ? null : segmen.last.selesai;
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
    final efisiensi = a.efisiensiPersen <= 0 ? 1.0 : a.efisiensiPersen / 100.0;
    return screen + safeQty.toDouble() / (safeSpeed * efisiensi);
  }

  /// Mundur [hari] hari kerja (hari berkapasitas > 0, libur dilewati) dengan jam dinding yang sama.
  static DateTime mundurHariKerja(DateTime waktu, int hari, JadwalAturan a) {
    var d = waktu;
    for (var sisa = hari, aman = 0; sisa > 0 && aman < 366; aman++) {
      d = DateTime(d.year, d.month, d.day - 1, d.hour, d.minute);
      if (kapasitas(LocalDate(d.year, d.month, d.day), a) > 0) sisa--;
    }
    return d;
  }

  /// Maju [hari] hari kerja dari [waktu] (libur dan akhir pekan dilewati), jam dinding sama.
  static DateTime majuHariKerja(DateTime waktu, int hari, JadwalAturan a) {
    var d = waktu;
    for (var sisa = hari, aman = 0; sisa > 0 && aman < 366; aman++) {
      d = DateTime(d.year, d.month, d.day + 1, d.hour, d.minute);
      if (kapasitas(LocalDate(d.year, d.month, d.day), a) > 0) sisa--;
    }
    return d;
  }

  static double kapasitas(LocalDate tgl, JadwalAturan a, {String? jamKerjaHarian}) {
    if (a.jamKhusus.containsKey(tgl)) {
      return a.jamKhusus[tgl]!;
    }
    if (tgl.weekday == DateTime.saturday || tgl.weekday == DateTime.sunday) {
      return 0.0;
    }
    if (jamKerjaHarian != null && jamKerjaHarian.trim().isNotEmpty) {
      final parsed = JadwalAturan.bacaJamKerja(jamKerjaHarian);
      if (parsed != null) return parsed.kapasitas;
    }
    return a.jamKerjaPerHari;
  }

  /// Jam kerja ke-[offset] pada [tgl] → jam dinding (lewati istirahat). [akhir]: ujung potongan,
  /// sehingga potongan yang berakhir tepat saat istirahat tertulis 12.00, bukan 13.00.
  static DateTime jamDinding(LocalDate tgl, double offset, JadwalAturan a, {bool akhir = false}) {
    final sebelumIstirahat = a.istirahatMulai - a.jamMulai;
    final lewat = a.istirahatLama > 0 && sebelumIstirahat > 0 && (akhir ? offset > sebelumIstirahat + _eps : offset >= sebelumIstirahat - _eps);
    final jam = a.jamMulai + offset + (lewat ? a.istirahatLama : 0);
    final menit = (jam * 60).round();
    return DateTime(tgl.year, tgl.month, tgl.day).add(Duration(minutes: menit));
  }

  /// Kebalikan [jamDinding]: jam dinding → jam kerja ke-berapa pada hari itu (dibatasi 0..kapasitas).
  static double offsetDari(DateTime waktu, JadwalAturan a) {
    final jam = waktu.hour + waktu.minute / 60;
    var o = jam - a.jamMulai;
    if (a.istirahatLama > 0 && jam >= a.istirahatMulai) {
      o -= jam >= a.istirahatMulai + a.istirahatLama ? a.istirahatLama : jam - a.istirahatMulai;
    }
    final kap = kapasitas(LocalDate(waktu.year, waktu.month, waktu.day), a);
    return o < 0 ? 0 : (o > kap ? kap : o);
  }

  /// Jam kerja yang tersedia dari [dari] sampai [sampai] (kapasitas harian, jam khusus, akhir pekan).
  static double jamKerjaAntara(DateTime dari, DateTime sampai, JadwalAturan a) {
    if (!sampai.isAfter(dari)) return 0;
    var total = 0.0;
    final awalHari = LocalDate(dari.year, dari.month, dari.day);
    final akhir = LocalDate(sampai.year, sampai.month, sampai.day);
    var d = awalHari;
    while (d <= akhir) {
      final kap = kapasitas(d, a);
      final awal = d == awalHari ? offsetDari(dari, a) : 0.0;
      final ujung = d == akhir ? offsetDari(sampai, a) : kap;
      if (ujung > awal) total += ujung - awal;
      d = d.plusDays(1);
    }
    return total;
  }

  /// Susun antrean: tugas yang dikunci admin menempati slotnya dulu, sisanya mengisi waktu kosong
  /// berurutan dari [dari] (+ [mulaiOffset] jam kerja yang sudah lewat hari ini). Tugas boleh terpotong
  /// istirahat, slot terkunci, atau pergantian hari.
  static JadwalHasil susun(
    List<JadwalItem> antrean,
    LocalDate dari,
    JadwalAturan a, {
    int batasHari = 366,
    double mulaiOffset = 0,
  }) {
    final hari = <LocalDate>[for (var i = 0; i < batasHari; i++) dari.plusDays(i)];
    final kap = [for (final d in hari) kapasitas(d, a)];
    final terpakai = <int, List<(double, double)>>{};
    if (mulaiOffset > _eps && kap.isNotEmpty) {
      terpakai[0] = [(0.0, mulaiOffset < kap[0] ? mulaiOffset : kap[0])];
    }

    List<(int, double, double)> tempatkan(int hariMulai, double offMulai, double jam) {
      final seg = <(int, double, double)>[];
      var sisa = jam;
      var i = hariMulai;
      var o = offMulai;
      while (sisa > _eps && i < hari.length) {
        final pakai = [...?terpakai[i]]..sort((x, y) => x.$1.compareTo(y.$1));
        var cari = o;
        for (final (s, e) in [...pakai, (kap[i], kap[i])]) {
          if (cari < s - _eps) {
            final ambil = sisa < s - cari ? sisa : s - cari;
            seg.add((i, cari, cari + ambil));
            (terpakai[i] ??= []).add((cari, cari + ambil));
            sisa -= ambil;
            cari += ambil;
            if (sisa <= _eps) break;
          }
          if (e > cari) cari = e;
        }
        if (sisa > _eps) {
          i++;
          o = 0;
        }
      }
      return seg;
    }

    final hasil = <String, (List<(int, double, double)>, bool)>{};
    // 1. Slot yang dikunci admin (yang belum lewat).
    for (final item in antrean.where((x) => x.kunci != null)) {
      final k = item.kunci!;
      final idx = LocalDate(k.year, k.month, k.day).toDateTime().difference(dari.toDateTime()).inDays;
      if (idx < 0 || idx >= hari.length) continue;
      hasil[item.id] = (tempatkan(idx, offsetDari(k, a), item.jam), true);
    }
    // 2. Antrean otomatis berurutan.
    var ci = 0;
    var co = 0.0;
    for (final item in antrean.where((x) => !hasil.containsKey(x.id))) {
      final paling = item.mulaiPaling;
      if (paling != null) {
        final idx = LocalDate(paling.year, paling.month, paling.day).toDateTime().difference(dari.toDateTime()).inDays;
        final off = idx < 0 ? 0.0 : offsetDari(paling, a);
        if (idx > ci || (idx == ci && off > co + _eps)) {
          // Menunggu barang: ditempatkan di celah sejak barang datang; antrean lain tetap jalan dari posisinya.
          hasil[item.id] = (idx < hari.length ? tempatkan(idx, off, item.jam) : <(int, double, double)>[], false);
          continue;
        }
      }
      final seg = tempatkan(ci, co, item.jam);
      hasil[item.id] = (seg, false);
      if (seg.isNotEmpty) {
        ci = seg.last.$1;
        co = seg.last.$3;
      }
    }

    final beban = <LocalDate, double>{};
    final rencana = <JadwalRencana>[];
    for (final item in antrean) {
      final (seg, dikunci) = hasil[item.id]!;
      final perHari = <LocalDate, double>{};
      final segmen = <JadwalSegmen>[];
      for (final (i, s, e) in seg) {
        final d = hari[i];
        perHari[d] = (perHari[d] ?? 0.0) + (e - s);
        beban[d] = (beban[d] ?? 0.0) + (e - s);
        segmen.add(JadwalSegmen(d, jamDinding(d, s, a), jamDinding(d, e, a, akhir: true), e - s));
      }
      final terjadwal = seg.fold<double>(0.0, (t, x) => t + x.$3 - x.$2);
      final lengkap = item.jam - terjadwal <= _eps;
      final selesai = lengkap ? (perHari.keys.isNotEmpty ? perHari.keys.last : dari) : null;
      final telat = selesai == null ||
          (item.deadlineWaktu != null && segmen.isNotEmpty
              ? segmen.last.selesai.isAfter(item.deadlineWaktu!)
              : (item.deadline != null && selesai > item.deadline!));
      rencana.add(JadwalRencana(
        id: item.id,
        jam: item.jam,
        perHari: perHari,
        selesai: selesai,
        telat: telat,
        segmen: segmen,
        dikunci: dikunci,
      ));
    }
    return JadwalHasil(rencana, beban);
  }

  /// Format simpan: "yyyy-MM-dd=jam;..." (jam 0 = libur). Baris rusak dilewati.
  /// Libur nasional & cuti bersama dari kalender Google "Hari libur di Indonesia" (.ics publik).
  /// Hanya acara berketerangan "Hari libur nasional" (bukan "Perayaan" seperti 1 Ramadan).
  static List<(LocalDate, String)> bacaLiburIcs(String ics) {
    final hasil = <(LocalDate, String)>[];
    for (final ev in RegExp(r'BEGIN:VEVENT(.*?)END:VEVENT', dotAll: true).allMatches(ics)) {
      final isi = ev.group(1)!;
      final d = RegExp(r'DTSTART;VALUE=DATE:(\d{4})(\d{2})(\d{2})').firstMatch(isi);
      final nama = RegExp(r'SUMMARY:(.*)').firstMatch(isi)?.group(1)?.trim() ?? '';
      if (d == null || !isi.contains('DESCRIPTION:Hari libur nasional')) continue;
      final tgl = LocalDate.tryParse('${d.group(1)}-${d.group(2)}-${d.group(3)}');
      if (tgl != null) hasil.add((tgl, nama));
    }
    return hasil..sort((a, b) => a.$1.compareTo(b.$1));
  }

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

/// Mesin sablon (Odoo: work center): berapa warna sekali jalan dan kecepatan cetaknya.
class Mesin {
  const Mesin(this.id, this.nama, {this.warna = 1, this.pcsPerJam = 1000, this.aktif = true});
  final String id, nama;
  final int warna, pcsPerJam;
  final bool aktif;

  String get teks => '$id|$nama|$warna|$pcsPerJam|${aktif ? 1 : 0}';

  /// Berapa kali jalan untuk [jumlahWarna] warna (2 warna di mesin 1 warna = 2 kali).
  int jalan(int jumlahWarna) => (jumlahWarna + warna - 1) ~/ warna;

  static List<Mesin> baca(String? teks) => [
        for (final b in (teks ?? '').split('\n'))
          if (b.split('|') case [final id, final nama, final w, final p, final a] when id.trim().isNotEmpty)
            Mesin(id.trim(), nama.trim(), warna: (int.tryParse(w.trim()) ?? 1).clamp(1, 8), pcsPerJam: math.max(1, int.tryParse(p.trim()) ?? 1000), aktif: a.trim() != '0'),
      ];

  static String tulis(List<Mesin> l) => l.map((m) => m.teks).join('\n');
}

