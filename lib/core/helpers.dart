// ignore_for_file: constant_identifier_names
import 'package:flutter/material.dart';
import 'akuntansi.dart';
import 'entities.dart';
import 'jadwal_produksi.dart';

// ----------------------------------------------------
// 1. FORMATTERS & MARGIN / FEE RULES
// ----------------------------------------------------

/// Alasan barang tidak bisa dipilih di invoice: habis, atau sisa stok kurang dari MOQ-nya. null = boleh.
String? alasanBarangTidakBisaDipilih(int stok, int dipesan, int moq) {
  final tersedia = stok - dipesan;
  if (tersedia <= 0) return 'Barang habis';
  if (moq > 0 && tersedia < moq) return 'Tersedia ${Formatters.formatNumber(tersedia)}, kurang dari MOQ ${Formatters.formatNumber(moq)}';
  return null;
}

class Formatters {
  static const double MARGIN_MIN_PERSEN = 10.0;
  static const double MARGIN_HEALTHY_PERSEN = 15.0;

  static String formatRupiah(double amount) {
    final bool isNeg = amount < 0;
    final int val = amount.abs().round();
    final String str = formatNumber(val);
    return isNeg ? '-Rp $str' : 'Rp $str';
  }

  static String formatNumber(num number) {
    final int val = number.round();
    final bool isNeg = val < 0;
    final String digits = val.abs().toString();
    final StringBuffer sb = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        sb.write('.');
      }
      sb.write(digits[i]);
    }
    return isNeg ? '-${sb.toString()}' : sb.toString();
  }

  static String getCurrentDateStr() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  static String formatDateIndo(String? dateStr) {
    if (dateStr == null || dateStr.trim().isEmpty) return '-';
    final clean = dateStr.trim().split(' ').first;
    final parts = clean.split(RegExp(r'[-/]'));
    if (parts.length >= 3) {
      int y, m, d;
      if (parts[0].length == 4) {
        y = int.tryParse(parts[0]) ?? 2026;
        m = int.tryParse(parts[1]) ?? 1;
        d = int.tryParse(parts[2]) ?? 1;
      } else {
        d = int.tryParse(parts[0]) ?? 1;
        m = int.tryParse(parts[1]) ?? 1;
        y = int.tryParse(parts[2]) ?? 2026;
      }
      const bln = ['', 'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
      final b = (m >= 1 && m <= 12) ? bln[m] : '$m';
      return '$d $b $y';
    }
    return dateStr;
  }

  static String getCurrentDateTimeStr() {
    final now = DateTime.now();
    return '${getCurrentDateStr()} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
  }

  static String formatDueDateCountdown(int? dueDateMillis, {int? nowMillis}) {
    if (dueDateMillis == null || dueDateMillis <= 0) return 'Bayar di Tempat / COD';
    final int now = nowMillis ?? DateTime.now().millisecondsSinceEpoch;
    final DateTime dueDt = DateTime.fromMillisecondsSinceEpoch(dueDateMillis);
    final DateTime nowDt = DateTime.fromMillisecondsSinceEpoch(now);
    final DateTime dueDay = DateTime(dueDt.year, dueDt.month, dueDt.day);
    final DateTime nowDay = DateTime(nowDt.year, nowDt.month, nowDt.day);
    final int diffDays = dueDay.difference(nowDay).inDays;

    if (diffDays < 0) {
      return 'Terlambat ${-diffDays} Hari';
    } else if (diffDays == 0) {
      return 'Jatuh Tempo Hari Ini';
    } else {
      return 'Jatuh Tempo $diffDays Hari Lagi';
    }
  }

  static bool needsOwnerApproval({
    required double nominal,
    double diskonPersen = 0.0,
    double thresholdNominal = 5000000.0,
    double thresholdDiskon = 15.0,
  }) {
    return nominal >= thresholdNominal || diskonPersen >= thresholdDiskon;
  }

  static double? marginPersen(double hargaJual, double modal) {
    if (hargaJual <= 0.0 || modal <= 0.0) return null;
    return (hargaJual - modal) / hargaJual * 100.0;
  }

  /// Tabel owner (sama dengan Formatters.kt): <2,5jt 6%, 2,5-5jt 5%, 5-10jt 4%, 10-25jt 3%, >25jt 2%.
  static double feeMarketingPersen(double hargaJual) {
    if (hargaJual < 2500000.0) return 6.0;
    if (hargaJual <= 5000000.0) return 5.0;
    if (hargaJual <= 10000000.0) return 4.0;
    if (hargaJual <= 25000000.0) return 3.0;
    return 2.0;
  }
}

// ----------------------------------------------------
// 2. BOM PILLAR HELPER (CUSTOM PILLARS & RECIPE MATERIALS)
// ----------------------------------------------------

class CustomBomPillar {
  final String name;
  final double amount;

  const CustomBomPillar(this.name, this.amount);

  @override
  bool operator ==(Object other) =>
      other is CustomBomPillar && other.name == name && (other.amount - amount).abs() < 1e-6;

  @override
  int get hashCode => Object.hash(name, amount.round());
}

class BahanResep {
  final String kode;
  final double perPcs;

  const BahanResep(this.kode, this.perPcs);

  @override
  bool operator ==(Object other) =>
      other is BahanResep && other.kode == kode && (other.perPcs - perPcs).abs() < 1e-9;

  @override
  int get hashCode => Object.hash(kode, perPcs);
}

class ParsedBomCatatan {
  final String freeNote;
  final List<CustomBomPillar> pillars;

  const ParsedBomCatatan(this.freeNote, this.pillars);
}

class BomPillarHelper {
  static const String _tagPrefix = '[PILAR_TAMBAHAN:';
  static const String _bahanPrefix = '[BAHAN:';

  static ParsedBomCatatan parseCustomPillars(String? rawCatatan) {
    if (rawCatatan == null || rawCatatan.trim().isEmpty) {
      return const ParsedBomCatatan('', []);
    }
    final withoutBahan = _stripBlock(rawCatatan, _bahanPrefix);
    final idx = withoutBahan.indexOf(_tagPrefix);
    if (idx == -1) {
      return ParsedBomCatatan(withoutBahan.trim(), const []);
    }
    final freeNote = withoutBahan.substring(0, idx).trim();
    final endIdx = withoutBahan.indexOf(']', idx);
    if (endIdx == -1) {
      return ParsedBomCatatan(freeNote, const []);
    }
    final payload = withoutBahan.substring(idx + _tagPrefix.length, endIdx);
    final pillars = payload
        .split(';')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .map((entry) {
          final parts = entry.split('=');
          if (parts.length == 2) {
            final name = parts[0].trim();
            final amt = double.tryParse(parts[1].trim()) ?? 0.0;
            if (name.isNotEmpty) return CustomBomPillar(name, amt);
          }
          return null;
        })
        .whereType<CustomBomPillar>()
        .toList();
    return ParsedBomCatatan(freeNote, pillars);
  }

  static List<BahanResep> parseBahan(String? rawCatatan) {
    if (rawCatatan == null) return const [];
    final idx = rawCatatan.indexOf(_bahanPrefix);
    if (idx == -1) return const [];
    final end = rawCatatan.indexOf(']', idx);
    if (end == -1) return const [];
    return rawCatatan
        .substring(idx + _bahanPrefix.length, end)
        .split(';')
        .map((s) {
          final p = s.split('=');
          if (p.length != 2) return null;
          final kode = p[0].trim();
          final perPcs = double.tryParse(p[1].trim().replaceAll(',', '.'));
          if (kode.isEmpty || perPcs == null || perPcs <= 0.0) return null;
          return BahanResep(kode, perPcs);
        })
        .whereType<BahanResep>()
        .toList();
  }

  static String? encodeCustomPillars(
    String freeNote,
    List<CustomBomPillar> pillars, [
    List<BahanResep> bahan = const [],
  ]) {
    final cleanNote = _stripBlock(_stripBlock(freeNote, _tagPrefix), _bahanPrefix).trim();
    final validPillars = pillars
        .where((it) => it.name.trim().isNotEmpty && it.amount != 0.0)
        .map((it) => CustomBomPillar(
              it.name.trim().replaceAll(';', ',').replaceAll('=', ':').replaceAll(']', ')'),
              it.amount,
            ))
        .toList();
    final validBahan = bahan
        .where((it) => it.kode.trim().isNotEmpty && it.perPcs > 0.0)
        .map((it) => '${it.kode.trim().replaceAll(';', '').replaceAll('=', '')}=${it.perPcs}')
        .toList();

    final parts = <String>[
      if (cleanNote.isNotEmpty) cleanNote,
      if (validPillars.isNotEmpty)
        '$_tagPrefix${validPillars.map((p) => '${p.name}=${p.amount}').join(';')}]',
      if (validBahan.isNotEmpty) '$_bahanPrefix${validBahan.join(';')}]',
    ];
    return parts.isEmpty ? null : parts.join('\n');
  }

  static String _stripBlock(String s, String prefix) {
    final i = s.indexOf(prefix);
    if (i == -1) return s;
    final end = s.indexOf(']', i);
    return end == -1 ? s.substring(0, i) : s.replaceRange(i, end + 1, '');
  }
}

// ----------------------------------------------------
// 3. PENAWARAN HARGA & PENGINGAT TAGIHAN WA
// ----------------------------------------------------

// PenawaranHarga & PengingatTagihan: lihat pesan_wa.dart (port persis PenawaranHarga.kt).

// ----------------------------------------------------
// 4. IMPOR MUTASI BANK (CSV BCA / MANDIRI / UMUM)
// ----------------------------------------------------

class BarisMutasiBank {
  final String tanggal;
  final double nominal;
  final bool masuk;
  final String keterangan;
  final double? saldo;
  final String? referensiBank;

  const BarisMutasiBank({
    required this.tanggal,
    required this.nominal,
    required this.masuk,
    required this.keterangan,
    this.saldo,
    this.referensiBank,
  });
}

/// Port persis ImporMutasiBank.kt: kolom dikenali dari judul (tanggal, keterangan, lalu satu kolom nominal dengan
/// tanda CR/DB atau minus, atau kolom debit & kredit terpisah). Format yang tidak dikenali menghasilkan daftar kosong.
class ImporMutasiBank {
  /// Isi file .csv/.txt (pemisah ; atau , ditebak dari 5 baris pertama) lalu dibaca seperti [parseBaris].
  static List<BarisMutasiBank> parseCsv(String teks, {int tahunDefault = 2026}) {
    final lines = teks.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
    final awal = lines.take(5).join();
    final sep = ';'.allMatches(awal).length > ','.allMatches(awal).length ? ';' : ',';
    return parseBaris(lines.map((l) => _pecahKolom(l, sep)).toList(), tahunDefault: tahunDefault);
  }

  /// Sama dengan bacaBaris di Kotlin (baris dari CSV atau sheet .xlsx).
  static List<BarisMutasiBank> parseBaris(List<List<String>> rows, {int tahunDefault = 2026}) {
    final iHeader = rows.indexWhere((r) => r.any((x) {
          final k = x.toLowerCase();
          return k.contains('tanggal') || k.contains('tgl') || k == 'date';
        }));
    if (iHeader < 0) return const [];
    final h = rows[iHeader].map((x) => x.toLowerCase()).toList();
    int kolom(List<String> kata) => h.indexWhere((judul) => kata.any(judul.contains));
    final cTanggal = kolom(['tanggal', 'tgl', 'date']);
    final cKet = kolom(['keterangan', 'deskripsi', 'description', 'uraian', 'remark']);
    final cDebit = kolom(['debit', 'debet', 'keluar']);
    final cKredit = kolom(['kredit', 'credit', 'masuk']);
    final cJumlah = kolom(['jumlah', 'nominal', 'amount', 'mutasi']);
    final cSaldo = kolom(['saldo', 'balance']);
    final cRef = h.indexWhere((judul) => const {
      'nomor referensi', 'no referensi', 'no. referensi', 'reference number',
    }.contains(judul.trim()));
    // Kolom debit & kredit terpisah didahulukan: judul "Mutasi Debit" juga cocok dengan kata "mutasi".
    final pakaiDebitKredit = cDebit >= 0 && cKredit >= 0 && cDebit != cKredit;
    if (cTanggal < 0 || (cJumlah < 0 && !pakaiDebitKredit)) return const [];
    String sel(List<String> r, int c) => c >= 0 && c < r.length ? r[c] : '';

    final bankFeeRe = RegExp(
      r'biaya\s*adm|adm\s*bulanan|biaya\s*transfer|bi-?fast|rtgs|skn|pajak\s*bunga|bunga\s*bank|\bfee\b|\badmin\b',
      caseSensitive: false,
    );
    final out = <BarisMutasiBank>[];
    String? lastDate;
    for (final r in rows.skip(iHeader + 1)) {
      final parsedTgl = tanggalIso(sel(r, cTanggal), tahunDefault);
      if (parsedTgl != null) lastDate = parsedTgl;
      final ketText = sel(r, cKet);
      final tanggal = parsedTgl ?? (bankFeeRe.hasMatch(ketText) ? lastDate : null);
      if (tanggal == null) continue;
      double nominal;
      bool masuk;
      if (pakaiDebitKredit) {
        final k = angka(sel(r, cKredit)) ?? 0, d = angka(sel(r, cDebit)) ?? 0;
        (nominal, masuk) = k > 0 ? (k, true) : (d, false);
      } else {
        // Rekening koran BCA: tanda CR/DB bisa di kolom sesudah Jumlah ("250,000.00" | "DB").
        final tanda = sel(r, cJumlah + 1).trim().toUpperCase();
        final teks = '${sel(r, cJumlah)}${tanda == 'DB' || tanda == 'CR' ? ' $tanda' : ''}';
        final n = angka(teks);
        if (n == null) continue;
        final keluar = teks.toUpperCase().contains('DB') || n < 0;
        (nominal, masuk) = (n.abs(), !keluar);
      }
      final double? saldo = cSaldo >= 0 ? angka(sel(r, cSaldo)) : null;
      if (nominal > 0) {
        final referensi = sel(r, cRef).trim();
        out.add(BarisMutasiBank(tanggal: tanggal, nominal: nominal, masuk: masuk,
          keterangan: sel(r, cKet), saldo: saldo,
          referensiBank: referensi.isEmpty ? null : referensi));
      }
    }
    return out;
  }

  /// "1.250.000,00" / "1,250,000.00" / "1250000 CR" / "-50.000" -> angka
  static double? angka(String s) {
    var t = s.toUpperCase().replaceAll('CR', '').replaceAll('DB', '').replaceAll('RP', '').replaceAll(' ', '').trim();
    if (t.isEmpty) return null;
    // Angka mentah dari sel .xlsx ("1250000.5"): titik = desimal, kecuali pola ribuan "1.250.000".
    if (RegExp(r'^-?\d+(\.\d+)?$').hasMatch(t) && !RegExp(r'^-?\d{1,3}(\.\d{3})+$').hasMatch(t)) return double.parse(t);
    final minus = t.startsWith('-') || (t.startsWith('(') && t.endsWith(')'));
    t = t.replaceAll(RegExp(r'^[-()]+|[-()]+$'), '');
    final koma = t.lastIndexOf(','), titik = t.lastIndexOf('.');
    if (koma > titik && t.length - koma == 3) {
      t = t.replaceAll('.', '').replaceAll(',', '.'); // 1.250.000,00
    } else if (titik > koma && t.length - titik == 3) {
      t = t.replaceAll(',', ''); // 1,250,000.00
    } else {
      t = t.replaceAll('.', '').replaceAll(',', ''); // 1.250.000 / 1,250,000
    }
    final v = double.tryParse(t);
    return v == null ? null : (minus ? -v : v);
  }

  /// dd/MM/yyyy, dd-MM-yyyy, yyyy-MM-dd, atau dd/MM (tahun dari [tahunDefault], seperti rekening koran BCA).
  static String? tanggalIso(String s, int tahunDefault) {
    var t = s.trim();
    if (t.startsWith("'")) t = t.substring(1);
    // Sel tanggal .xlsx tersimpan sebagai nomor seri Excel (hari sejak 30-12-1899), mis. "46303" = 2026-10-07.
    final seri = RegExp(r'^(\d{5})(\.\d+)?$').firstMatch(t);
    if (seri != null) {
      final d = DateTime.utc(1899, 12, 30).add(Duration(days: int.parse(seri[1]!)));
      if (d.year < 2000 || d.year > 2100) return null;
      return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }
    final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(t);
    if (iso != null) return '${iso[1]}-${iso[2]!.padLeft(2, '0')}-${iso[3]!.padLeft(2, '0')}';
    final m = RegExp(r'^(\d{1,2})[/-](\d{1,2})(?:[/-](\d{2,4}))?').firstMatch(t);
    if (m == null) return null;
    final mo = int.tryParse(m[2]!) ?? 0;
    if (mo < 1 || mo > 12) return null;
    final yRaw = m[3] ?? '';
    var y = yRaw.isEmpty ? tahunDefault : int.parse(yRaw.length == 2 ? '20$yRaw' : yRaw);
    // Tanpa tahun (BCA "01/12"): mutasi Desember yang diimpor Januari jatuh ke tahun lalu, bukan masa depan.
    final hari = int.tryParse(m[1]!) ?? 1;
    if (yRaw.isEmpty && DateTime(y, mo, hari).isAfter(DateTime.now().add(const Duration(days: 1)))) y--;
    return '$y-${m[2]!.padLeft(2, '0')}-${m[1]!.padLeft(2, '0')}';
  }

  static List<String> _pecahKolom(String line, String sep) {
    final res = <String>[];
    final sb = StringBuffer();
    var inQuote = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        inQuote = !inQuote;
      } else if (!inQuote && ch == sep) {
        res.add(sb.toString().trim());
        sb.clear();
      } else {
        sb.write(ch);
      }
    }
    res.add(sb.toString().trim());
    return res;
  }
}

// ----------------------------------------------------
// 5. OCR BUKTI TRANSFER (port persis OcrReceiptHelper.kt; teks dibaca ML Kit di lib/ui/ocr.dart)
// OCR faktur supplier sengaja tidak ada: keputusan owner.
// ----------------------------------------------------

class OcrReceiptResult {
  final String rawText;
  final double? nominal;
  final String tanggal;
  final String? bankName;
  final String? nomorReferensi;
  final bool confidenceAccurate;

  const OcrReceiptResult({required this.rawText, this.nominal, required this.tanggal, this.bankName, this.nomorReferensi, this.confidenceAccurate = false});
}

class OcrReceiptHelper {
  /// "2.175.000,00" (gaya Indonesia) maupun "2,175,000.00" (gaya m-banking) -> 2175000.0; 2 digit terakhir setelah pemisah = sen.
  static double? parseAngkaRupiah(String raw) {
    final sen = RegExp(r'[.,](\d{2})$').firstMatch(raw);
    final bulat = sen != null ? raw.substring(0, sen.start) : raw;
    final digit = bulat.replaceAll(RegExp(r'[^0-9]'), '');
    if (digit.isEmpty) return null;
    return double.tryParse('$digit.${sen?.group(1) ?? '0'}');
  }

  static OcrReceiptResult parseExtractedText(String raw) {
    double? nominal;
    String? tanggal, bankName, refNumber;
    final lines = raw.split('\n').map((l) => l.trim()).toList();

    // 1. Deteksi bank umum Indonesia
    const banks = ['BCA', 'MANDIRI', 'BRI', 'BNI', 'BSI', 'PERMATA', 'CIMB', 'JAGO', 'DANA', 'OVO', 'GOPAY', 'QRIS'];
    for (final line in lines) {
      final upper = line.toUpperCase();
      for (final b in banks) {
        if (upper.contains(b)) {
          bankName = switch (b) {
            'BCA' => 'Transfer Bank BCA',
            'MANDIRI' => 'Transfer Mandiri',
            'BRI' => 'Transfer BRI',
            'BNI' => 'Transfer BNI',
            'BSI' => 'Bank Syariah Indonesia (BSI)',
            'QRIS' => 'QRIS Dinamis',
            _ => b,
          };
          break;
        }
      }
      if (bankName != null) break;
    }

    // 2. Deteksi nominal: pola Rp, IDR, atau angka ribuan
    final nominalRegex = RegExp(r'(?:RP|IDR|JUMLAH|TOTAL|NOMINAL)?\s*[:=]?\s*([0-9]{1,3}(?:[.,][0-9]{3})*(?:[.,][0-9]{2})?)', caseSensitive: false);
    for (final line in lines) {
      final upper = line.toUpperCase();
      if (['RP', 'IDR', 'TOTAL', 'JUMLAH', 'NOMINAL', 'TRANSFER'].any(upper.contains)) {
        final m = nominalRegex.firstMatch(line);
        final parsed = m?.group(1) == null ? null : parseAngkaRupiah(m!.group(1)!);
        if (parsed != null && parsed >= 1000) {
          nominal = parsed;
          break;
        }
      }
    }

    // 3. Deteksi tanggal (DD/MM/YYYY, DD-MMM-YYYY, ...)
    final dateRegex = RegExp(r'(\d{1,2})[/\-.](\d{1,2}|[A-Za-z]{3,9})[/\-.](\d{2,4})');
    for (final line in lines) {
      final m = dateRegex.firstMatch(line);
      if (m != null) {
        tanggal = m.group(0);
        break;
      }
    }

    // 4. Deteksi nomor referensi
    final refRegex = RegExp(r'(?:REFF?|REF|NO\.?\s*TRANS|REFERENSI)\s*[:=]?\s*([A-Za-z0-9\-]{6,25})', caseSensitive: false);
    for (final line in lines) {
      final m = refRegex.firstMatch(line);
      if (m != null) {
        refNumber = m.group(1);
        break;
      }
    }

    return OcrReceiptResult(
      rawText: raw,
      nominal: nominal,
      tanggal: tanggal ?? Formatters.getCurrentDateStr(),
      bankName: bankName,
      nomorReferensi: refNumber,
      confidenceAccurate: nominal != null && bankName != null,
    );
  }
}

// ----------------------------------------------------
// 6. SURAT JALAN PDF DATA MODELS & STITCH DESIGN TOKENS
// ----------------------------------------------------

class SuratJalanItem {
  final int no;
  final String kodeBarang;
  final String namaBarang;
  final String spesifikasi;
  final int qty;
  final String unit;
  final String keterangan;

  const SuratJalanItem({
    required this.no,
    required this.kodeBarang,
    required this.namaBarang,
    required this.spesifikasi,
    required this.qty,
    this.unit = 'PCS',
    this.keterangan = '-',
  });
}

class SuratJalanItemTutup {
  final int no;
  final String namaTutup;
  final String warnaTutup;
  final int qty;
  final String unit;
  final String keterangan;

  const SuratJalanItemTutup({
    required this.no,
    required this.namaTutup,
    required this.warnaTutup,
    required this.qty,
    this.unit = 'PCS',
    this.keterangan = '-',
  });
}

class SuratJalanData {
  final String nomorSuratJalan;
  final String nomorInvoice;
  final String tanggal;
  final String customerName;
  final String customerCompany;
  final String customerAddress;
  final String customerPhone;
  final String? ekspedisi;
  final String? jenisPengiriman;
  final List<SuratJalanItem> items;
  final List<SuratJalanItemTutup> itemsTutup;
  final String? catatan;
  final String namaPengirim;
  final String? namaKurir;
  final String namaKepalaGudang;
  final String? namaPenerima;

  const SuratJalanData({
    required this.nomorSuratJalan,
    required this.nomorInvoice,
    required this.tanggal,
    required this.customerName,
    this.customerCompany = '',
    this.customerAddress = '',
    this.customerPhone = '',
    this.ekspedisi,
    this.jenisPengiriman,
    required this.items,
    this.itemsTutup = const [],
    this.catatan,
    this.namaPengirim = 'Admin Gudang',
    this.namaKurir,
    this.namaKepalaGudang = 'Kepala Gudang Indopack',
    this.namaPenerima,
  });
}

class StitchOption {
  final String id;
  final String label;
  final String? sublabel;
  final Color? colorDot;
  final String nama;
  final bool isActive;
  final String hexColor;

  const StitchOption({
    this.id = '',
    this.label = '',
    this.sublabel,
    this.colorDot,
    this.nama = '',
    this.isActive = true,
    this.hexColor = '',
  });

  StitchOption copyWith({
    String? id,
    String? label,
    String? sublabel,
    Color? colorDot,
    String? nama,
    bool? isActive,
    String? hexColor,
  }) =>
      StitchOption(
        id: id ?? this.id,
        label: label ?? this.label,
        sublabel: sublabel ?? this.sublabel,
        colorDot: colorDot ?? this.colorDot,
        nama: nama ?? this.nama,
        isActive: isActive ?? this.isActive,
        hexColor: hexColor ?? this.hexColor,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StitchOption &&
          other.nama == nama &&
          other.isActive == isActive &&
          other.hexColor == hexColor;

  @override
  int get hashCode => Object.hash(nama, isActive, hexColor);
}

class StitchDesignTokens {
  static List<StitchOption> withColorList(List<StitchOption> options, String nama, String hexColor) {
    final bersih = nama.trim();
    final ada = options.indexWhere((o) => o.nama.toLowerCase() == bersih.toLowerCase());
    if (ada >= 0) {
      return [
        for (var i = 0; i < options.length; i++)
          if (i == ada) options[i].copyWith(isActive: true) else options[i]
      ];
    } else {
      return [...options, StitchOption(nama: bersih, isActive: true, hexColor: hexColor)];
    }
  }

  static StitchOption withColor(String id, String label, [String? sublabel]) {
    final lower = label.toLowerCase();
    Color? dot;
    if (lower.contains('hitam')) {
      dot = const Color(0xFF1F2937);
    } else if (lower.contains('putih') || lower.contains('susu')) {
      dot = const Color(0xFFF3F4F6);
    } else if (lower.contains('bening') || lower.contains('transparan') || lower.contains('natural')) {
      dot = const Color(0xFFBAE6FD);
    } else if (lower.contains('merah')) {
      dot = const Color(0xFFEF4444);
    } else if (lower.contains('biru')) {
      dot = const Color(0xFF3B82F6);
    } else if (lower.contains('hijau')) {
      dot = const Color(0xFF10B981);
    } else if (lower.contains('kuning')) {
      dot = const Color(0xFFFACC15);
    } else if (lower.contains('emas') || lower.contains('gold')) {
      dot = const Color(0xFFD97706);
    } else if (lower.contains('pink') || lower.contains('merah muda')) {
      dot = const Color(0xFFEC4899);
    } else if (lower.contains('ungu') || lower.contains('purple')) {
      dot = const Color(0xFF8B5CF6);
    } else if (lower.contains('oranye') || lower.contains('orange')) {
      dot = const Color(0xFFF97316);
    } else if (lower.contains('coklat') || lower.contains('brown')) {
      dot = const Color(0xFF78350F);
    } else if (lower.contains('silver') || lower.contains('abu')) {
      dot = const Color(0xFF9CA3AF);
    }
    return StitchOption(id: id, label: label, sublabel: sublabel, colorDot: dot);
  }
}

// ----------------------------------------------------
// 7. DOMAIN HELPERS FROM REPOSITORY & GALLERY
// ----------------------------------------------------

class CustomerLama {
  final String nama;
  final String? lokasi;
  const CustomerLama(this.nama, [this.lokasi]);
}

class DesainCustomer {
  final String invoiceId;
  final String nomorInvoice;
  final String tanggal;
  final String customerId;
  final String namaCustomer;
  final String desainPath;
  final String ringkasanBarang;

  const DesainCustomer({
    required this.invoiceId,
    required this.nomorInvoice,
    required this.tanggal,
    required this.customerId,
    required this.namaCustomer,
    required this.desainPath,
    required this.ringkasanBarang,
  });
}

List<DesainCustomer> galeriDesain(
  List<InvoiceEntity> invoices,
  List<CustomerEntity> customers,
  Map<String, List<InvoiceItemEntity>> itemsByInvoice,
) {
  final custMap = {for (final c in customers) c.id: c.namaCustomer};
  final seen = <String>{};
  final sorted = invoices
      .where((i) =>
          i.desainPath != null &&
          i.desainPath!.trim().isNotEmpty &&
          i.statusPesanan.toLowerCase() != 'batal')
      .toList()
    // Terbaru dulu seperti GaleriDesain.kt (createdAt), tanggal sebagai cadangan untuk data lama tanpa createdAt.
    ..sort((a, b) => b.createdAt != a.createdAt ? b.createdAt.compareTo(a.createdAt) : normalTanggal(b.tanggal).compareTo(normalTanggal(a.tanggal)));

  final out = <DesainCustomer>[];
  for (final inv in sorted) {
    final key = '${inv.customerId}|${inv.desainPath}';
    if (!seen.add(key)) continue;
    final items = itemsByInvoice[inv.id] ?? const [];
    final ringkasan = items
        .map((it) {
          final sablon = [it.printSablon, it.warnaSablon]
              .where((s) => s != null && s.isNotEmpty && s != '-' && s != 'Polos')
              .join(' ');
          return sablon.isEmpty ? it.namaBarang : '${it.namaBarang} ($sablon)';
        })
        .toSet()
        .join(', ');
    out.add(DesainCustomer(
      invoiceId: inv.id,
      nomorInvoice: inv.nomorInvoice,
      tanggal: inv.tanggal,
      customerId: inv.customerId,
      namaCustomer: custMap[inv.customerId] ?? 'Customer',
      desainPath: inv.desainPath!,
      ringkasanBarang: ringkasan,
    ));
  }
  return out;
}

int urutanTerbesar(List<String> nomor, String prefix) {
  int maxVal = 0;
  for (final n in nomor) {
    if (!n.startsWith(prefix)) continue;
    final rest = n.substring(prefix.length);
    final digits = RegExp(r'^\d+').firstMatch(rest)?.group(0);
    if (digits != null) {
      final v = int.tryParse(digits) ?? 0;
      if (v > maxVal) maxVal = v;
    }
  }
  return maxVal;
}

int qtyRestock(int perkiraan, int min, int maks, int isiDus) {
  if (min <= 0 || perkiraan > min) return 0;
  final target = maks > min ? maks : min * 2;
  final dus = isiDus < 1 ? 1 : isiDus;
  return ((target - perkiraan + dus - 1) ~/ dus) * dus;
}

(double, double)? parseUkuranCm(String? s) {
  if (s == null) return null;
  final m = RegExp(r'^\s*(\d+(?:[.,]\d+)?)\s*[xX×*]\s*(\d+(?:[.,]\d+)?)\s*$').firstMatch(s);
  if (m == null) return null;
  final a = double.tryParse(m.group(1)!.replaceAll(',', '.'));
  final b = double.tryParse(m.group(2)!.replaceAll(',', '.'));
  if (a == null || b == null) return null;
  return (a, b);
}

String? cekAreaCetak(String? ukuranLogo, String? areaCetak) {
  final l = parseUkuranCm(ukuranLogo);
  final a = parseUkuranCm(areaCetak);
  if (l == null || a == null) return null;
  if (l.$1 <= a.$1 && l.$2 <= a.$2) return null;
  String f(double v) => v % 1.0 == 0.0 ? v.toInt().toString() : v.toString();
  return 'Logo ${f(l.$1)}x${f(l.$2)} cm lebih besar dari area cetak cup ${f(a.$1)}x${f(a.$2)} cm';
}

class HargaBarangVendor {
  final String kodeBarang;
  final String namaBarang;
  final double hargaTerakhir;
  final String tanggal;
  final double? hargaSebelumnya;

  const HargaBarangVendor({
    required this.kodeBarang,
    required this.namaBarang,
    required this.hargaTerakhir,
    required this.tanggal,
    this.hargaSebelumnya,
  });

  HargaBarangVendor copyWith({double? hargaSebelumnya}) => HargaBarangVendor(
        kodeBarang: kodeBarang,
        namaBarang: namaBarang,
        hargaTerakhir: hargaTerakhir,
        tanggal: tanggal,
        hargaSebelumnya: hargaSebelumnya ?? this.hargaSebelumnya,
      );
}

List<HargaBarangVendor> hargaTerakhirPerBarang(
  List<(PurchaseOrderEntity, List<PurchaseOrderItemEntity>)> posTerbaruDulu,
) {
  final hasil = <String, HargaBarangVendor>{};
  for (final (po, items) in posTerbaruDulu) {
    for (final item in items) {
      final ada = hasil[item.kodeBarang];
      if (ada == null) {
        hasil[item.kodeBarang] = HargaBarangVendor(
          kodeBarang: item.kodeBarang,
          namaBarang: item.namaBarang,
          hargaTerakhir: item.hargaSatuan,
          tanggal: po.tanggalPesan,
        );
      } else if (ada.hargaSebelumnya == null) {
        hasil[item.kodeBarang] = ada.copyWith(hargaSebelumnya: item.hargaSatuan);
      }
    }
  }
  return hasil.values.toList();
}

const String KATEGORI_TRANSFER_INTERNAL = 'Transfer Internal';
const Set<String> KATEGORI_EKUITAS = {'Setoran Modal', 'Pengembalian Modal / Dividen'};
/// Uang pribadi pemilik yang dibayar dari rekening gabungan (catatan "Pemakaian Andre" di file Indopack):
/// bukan beban usaha, mengurangi bagian deviden pemiliknya.
const String KATEGORI_PEMAKAIAN_OWNER = 'Pemakaian Owner';
/// Saldo pembuka per rekening (jurnal pembuka Odoo: Kas lawan Ekuitas Saldo Awal). Bukan pendapatan.
const String KATEGORI_SALDO_AWAL = 'Saldo Awal';

final RegExp _saldoAwalRe = RegExp(r'saldo\s*awal|opening\s*balance|saldo_awal', caseSensitive: false);

/// Deteksi semua varian baris saldo awal (termasuk "SALDO AWAL TGL 05", "Saldo Awal", "Opening Balance").
bool isSaldoAwalKategori(String kategori, [String keterangan = '']) =>
    _saldoAwalRe.hasMatch('$kategori $keterangan');

/// Normalisasi nama kategori agar duplikat beda huruf besar/kecil (mis. ENTERTAIN vs Entertain) tergabung.
String normalisasiKategoriKas(String kategori) {
  final cleaned = kategori.trim().replaceAll(RegExp(r'\s+'), ' ');
  return cleaned.isEmpty ? 'OPERASIONAL' : cleaned.toUpperCase();
}

bool dihitungDiLaba(String kategori) =>
    kategori != KATEGORI_TRANSFER_INTERNAL &&
    !isSaldoAwalKategori(kategori) &&
    // Kasbon = piutang karyawan, Setor PPN = pelunasan utang pajak: bukan biaya.
    kategori != 'Kasbon karyawan' &&
    kategori != 'Setor PPN' &&
    kategori != KATEGORI_PEMAKAIAN_OWNER &&
    !KATEGORI_EKUITAS.contains(kategori);

const String KATEGORI_ONGKIR_KIRIM = 'Ongkir Pengiriman';
const String REF_TUTUP_BUNDLING = '(Bundling Tutup)';
const List<String> PREFIX_KREDIT_CUSTOMER = ['HTG-RETUR-', 'HTG-LEBIH-', 'HTG-REFUND-'];
const String KATEGORI_BAHAN = 'Bahan Produksi';
const String KELUAR_PEMAKAIAN_PRODUKSI = 'PEMAKAIAN_PRODUKSI';
const double MODAL_SABLON_BAWAAN = 40.0;
const String TIPE_SABLON_LEBIH = 'SABLON_LEBIH';
const String TIPE_SABLON_PAKAI = 'SABLON_PAKAI';
const String PREFIX_MUTASI_MASUK = '[MASUK] ';
const String PREFIX_MUTASI_KELUAR = '[KELUAR] ';
const String METODE_KREDIT_RETUR = 'Kredit Retur';
const int MAKS_PEMBAYARAN_INVOICE = 3;
const double TARGET_MARGIN_BAWAAN = 20.0;
const List<String> TAHAP_PROSPEK = ['Baru', 'Dihubungi', 'Penawaran', 'Deal', 'Batal'];

const List<String> ALASAN_TELAT_BAWAAN = [
  'Cup/bahan belum datang',
  'Desain belum ACC customer',
  'Screen rusak / buat ulang',
  'Tinta habis',
  'Mesin rusak',
  'Operator kurang',
  'Mati listrik',
  'Antrean penuh',
];

const List<String> ALASAN_REJECT_BAWAAN = [
  'Cup cacat dari pabrik',
  'Salah cetak',
  'Luntur / tidak rata',
  'Pecah / penyok',
];

List<String> daftarAlasan(String? teks, List<String> bawaan) {
  final list = (teks ?? '')
      .split(RegExp(r'\r?\n'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  return list.isEmpty ? bawaan : list;
}

int bobotUrgensi(String urgency) {
  switch (urgency.toLowerCase()) {
    case 'urgent':
      return 4;
    case 'tinggi':
      return 3;
    case 'rendah':
      return 1;
    default:
      return 2;
  }
}

LocalDate? tanggalLokal(String s) {
  final t = s.trim();
  if (t.isEmpty) return null;
  try {
    if (t.contains('/')) {
      final p = t.split('/');
      return LocalDate.of(int.parse(p[2].trim()), int.parse(p[1].trim()), int.parse(p[0].trim()));
    }
    return LocalDate.parse(t.length >= 10 ? t.substring(0, 10) : t);
  } catch (_) {
    return null;
  }
}

double kerugianPersediaan(List<StockMovementEntity> movements) {
  double sum = 0.0;
  for (final m in movements) {
    if (m.tipe == 'SCRAP' || m.tipe == 'REJECT') {
      sum += m.qty * m.hargaSatuan;
    } else if (m.tipe == 'OPNAME') {
      final match = RegExp(r'Selisih: (-?\d+)').firstMatch(m.referensi);
      final selisih = match != null ? (int.tryParse(match.group(1)!) ?? 0) : 0;
      sum += -selisih * m.hargaSatuan;
    }
  }
  return sum;
}

const _satuanTerbilang = [
  '',
  'Satu',
  'Dua',
  'Tiga',
  'Empat',
  'Lima',
  'Enam',
  'Tujuh',
  'Delapan',
  'Sembilan',
  'Sepuluh',
  'Sebelas'
];

String terbilang(int nilai) {
  final n = nilai.abs();
  String res;
  if (n < 12) {
    res = _satuanTerbilang[n];
  } else if (n < 20) {
    res = '${terbilang(n - 10)} Belas';
  } else if (n < 100) {
    res = '${terbilang(n ~/ 10)} Puluh ${terbilang(n % 10)}';
  } else if (n < 200) {
    res = 'Seratus ${terbilang(n - 100)}';
  } else if (n < 1000) {
    res = '${terbilang(n ~/ 100)} Ratus ${terbilang(n % 100)}';
  } else if (n < 2000) {
    res = 'Seribu ${terbilang(n - 1000)}';
  } else if (n < 1000000) {
    res = '${terbilang(n ~/ 1000)} Ribu ${terbilang(n % 1000)}';
  } else if (n < 1000000000) {
    res = '${terbilang(n ~/ 1000000)} Juta ${terbilang(n % 1000000)}';
  } else if (n < 1000000000000) {
    res = '${terbilang(n ~/ 1000000000)} Miliar ${terbilang(n % 1000000000)}';
  } else {
    res = '${terbilang(n ~/ 1000000000000)} Triliun ${terbilang(n % 1000000000000)}';
  }
  return res.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String formatTerbilangRupiah(double amount) {
  final roundVal = amount.round();
  if (roundVal == 0) return 'Nol Rupiah';
  return '${terbilang(roundVal)} Rupiah';
}

/// SKU otomatis persis buildKodeAndNama (ProductDialogs.kt):
/// cup `MAT-MATUK-MODEL-BENTUK-WARNA` (PET-PET16-C001-F-CKL), tutup `LID-MATUK-MODEL-WARNA`.
String kodeSkuOtomatis({
  required String material,
  required String ukuran,
  required String bentuk,
  required String warna,
  required String model,
  required String kategori,
}) {
  final mat = material.trim().toUpperCase();
  final uk = ukuran.trim().toUpperCase().replaceAll('OZ', '').replaceAll('MM', '').replaceAll(' ', '');
  final b = bentuk.trim().toLowerCase();
  final bInit = b.contains('oval')
      ? 'O'
      : (b.contains('flat') || b.contains('datar'))
          ? 'F'
          : (b.isEmpty ? 'X' : b[0].toUpperCase());
  final w = warna.trim().toUpperCase();
  final wInit = w.contains('BENING')
      ? 'BNG'
      : w.contains('HITAM')
          ? 'HTM'
          : w.contains('PUTIH')
              ? 'PTH'
              : (w.contains('COKLAT') || w.contains('COKELAT'))
                  ? 'CKL'
                  : (w.isEmpty ? 'X' : (w.length > 3 ? w.substring(0, 3) : w));
  final tutup = kategori.toUpperCase() == 'TUTUP';
  final mdl = model.trim().isEmpty ? (tutup ? 'L001' : 'C001') : model.trim().toUpperCase();
  if (kategori == KATEGORI_BAHAN) return ['BHN', mat.replaceAll(RegExp(r'[^A-Z0-9]'), ''), uk].where((x) => x.isNotEmpty).join('-');
  return tutup ? 'LID-$mat$uk-$mdl-$wInit' : '$mat-$mat$uk-$mdl-$bInit-$wInit';
}

