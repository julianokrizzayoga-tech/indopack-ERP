// ignore_for_file: constant_identifier_names
import 'package:flutter/material.dart';
import 'akuntansi.dart';
import 'entities.dart';
import 'jadwal_produksi.dart';

// ----------------------------------------------------
// 1. FORMATTERS & MARGIN / FEE RULES
// ----------------------------------------------------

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

class BarisPenawaran {
  final String namaBarang;
  final int qty;
  final String unit;
  final double hargaSatuan;
  final String? printSablon;
  final String? warnaSablon;
  final String? warnaTutup;

  const BarisPenawaran({
    required this.namaBarang,
    required this.qty,
    this.unit = 'PCS',
    required this.hargaSatuan,
    this.printSablon,
    this.warnaSablon,
    this.warnaTutup,
  });

  double get subtotal => qty * hargaSatuan;
}

class PenawaranHarga {
  static String susunTeks({
    required String namaPerusahaan,
    required String namaCustomer,
    required List<BarisPenawaran> baris,
    double diskonPersen = 0.0,
    int berlakuHari = 7,
    String? catatan,
  }) {
    final subtotal = baris.fold<double>(0.0, (acc, b) => acc + b.subtotal);
    final potongan = subtotal * (diskonPersen.clamp(0.0, 100.0) / 100.0);
    final total = (subtotal - potongan).clamp(0.0, double.infinity);

    final sb = StringBuffer();
    sb.writeln('*PENAWARAN HARGA — ${namaPerusahaan.toUpperCase()}*');
    sb.writeln('Kepada Yth. *${namaCustomer.trim().isEmpty ? 'Pelanggan' : namaCustomer.trim()}*');
    sb.writeln();
    sb.writeln('Berikut penawaran harga dari kami:');
    for (int i = 0; i < baris.length; i++) {
      final b = baris[i];
      final spek = <String>[
        if (b.printSablon != null && b.printSablon!.isNotEmpty && b.printSablon != 'Polos')
          '${b.printSablon}${b.warnaSablon != null && b.warnaSablon!.isNotEmpty ? ' ${b.warnaSablon}' : ''}'
              .trim(),
        if (b.warnaTutup != null && b.warnaTutup!.isNotEmpty && b.warnaTutup != '-')
          'Tutup ${b.warnaTutup}',
      ].join(', ');
      sb.write('${i + 1}. *${b.namaBarang}*');
      if (spek.isNotEmpty) sb.write(' ($spek)');
      sb.writeln();
      sb.writeln(
          '   ${Formatters.formatNumber(b.qty)} ${b.unit} x ${Formatters.formatRupiah(b.hargaSatuan)} = *${Formatters.formatRupiah(b.subtotal)}*');
    }
    sb.writeln();
    if (potongan > 0.0) {
      sb.writeln('Subtotal: ${Formatters.formatRupiah(subtotal)}');
      sb.writeln('Diskon (${diskonPersen.toInt()}%): -${Formatters.formatRupiah(potongan)}');
    }
    sb.writeln('*Total: ${Formatters.formatRupiah(total)}*');
    if (catatan != null && catatan.trim().isNotEmpty) {
      sb.writeln('Catatan: ${catatan.trim()}');
    }
    sb.writeln('Harga berlaku $berlakuHari hari. Silakan balas pesan ini bila sudah cocok, kami siap proses pesanannya. Terima kasih.');
    return sb.toString().trimRight();
  }
}

class PengingatTagihan {
  static String susunTeks({
    required String namaPerusahaan,
    required String namaCustomer,
    required String nomorInvoice,
    required double totalTagihan,
    required double sisaTagihan,
    String? jatuhTempo,
    String? rekeningBank,
  }) {
    final sapaan = namaCustomer.trim().isEmpty ? 'Bapak/Ibu' : namaCustomer.trim();
    final sb = StringBuffer();
    sb.writeln('Halo *$sapaan*,');
    sb.writeln(
        'Kami dari *$namaPerusahaan* ingin mengingatkan tagihan pesanan *$nomorInvoice*:');
    sb.writeln('• Total invoice: ${Formatters.formatRupiah(totalTagihan)}');
    sb.writeln('• *Sisa tagihan: ${Formatters.formatRupiah(sisaTagihan)}*');
    if (jatuhTempo != null && jatuhTempo.trim().isNotEmpty) {
      sb.writeln('• Status jatuh tempo: $jatuhTempo');
    }
    if (rekeningBank != null && rekeningBank.trim().isNotEmpty) {
      sb.writeln('• Pembayaran ke: $rekeningBank');
    }
    sb.write(
        'Mohon konfirmasi dan kirim bukti transfer bila sudah melakukan pembayaran. Terima kasih.');
    return sb.toString();
  }

  static String susunRekap({
    required String namaPerusahaan,
    required String namaCustomer,
    required List<(String, String, double)> tagihan,
    String? rekeningBank,
  }) {
    final sapaan = namaCustomer.trim().isEmpty ? 'Bapak/Ibu' : namaCustomer.trim();
    final total = tagihan.fold<double>(0.0, (acc, t) => acc + t.$3);
    final sb = StringBuffer();
    sb.writeln('Halo *$sapaan*,');
    sb.writeln('Berikut rekap tagihan pesanan di *$namaPerusahaan*:');
    for (final (nomor, tgl, sisa) in tagihan) {
      sb.writeln('• *$nomor* ($tgl): ${Formatters.formatRupiah(sisa)}');
    }
    sb.writeln('*Total belum lunas: ${Formatters.formatRupiah(total)}*');
    if (rekeningBank != null && rekeningBank.trim().isNotEmpty) {
      sb.writeln('Pembayaran ke: $rekeningBank');
    }
    sb.write(
        'Mohon konfirmasi bila sudah melakukan pembayaran. Terima kasih atas kerja samanya.');
    return sb.toString();
  }
}

// ----------------------------------------------------
// 4. IMPOR MUTASI BANK (CSV BCA / MANDIRI / UMUM)
// ----------------------------------------------------

class BarisMutasiBank {
  final String tanggal;
  final double nominal;
  final bool masuk;
  final String keterangan;

  const BarisMutasiBank({
    required this.tanggal,
    required this.nominal,
    required this.masuk,
    required this.keterangan,
  });
}

class ImporMutasiBank {
  static List<BarisMutasiBank> parseCsv(
    String teks, {
    int tahunDefault = 2026,
  }) {
    final lines = teks
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return const [];
    final sep = lines.take(5).any((l) => ';'.allMatches(l).length >= 2) ? ';' : ',';
    return parseBaris(lines.map((l) => _pecahKolom(l, sep)).toList(), tahunDefault: tahunDefault);
  }

  /// Baris yang sudah dipecah per kolom (dari CSV atau sheet .xlsx), sama dengan ImporMutasiBank.bacaBaris di Kotlin.
  static List<BarisMutasiBank> parseBaris(List<List<String>> semua, {int tahunDefault = 2026}) {
    final rows = semua.where((r) => r.where((c) => c.trim().isNotEmpty).length >= 2).toList();
    if (rows.isEmpty) return const [];

    final headerIdx = rows.indexWhere((r) => r.any((c) {
          final cl = c.toLowerCase();
          return cl.contains('tanggal') ||
              cl == 'date' ||
              cl.contains('mutasi') ||
              cl.contains('jumlah') ||
              cl.contains('amount') ||
              cl.contains('kredit') ||
              cl.contains('credit');
        }));
    final header = headerIdx >= 0
        ? rows[headerIdx].map((c) => c.toLowerCase().trim()).toList()
        : <String>[];
    final dataRows = headerIdx >= 0 ? rows.sublist(headerIdx + 1) : rows;

    int? kolom(List<String> kata) {
      final idx = header.indexWhere((h) => kata.any((k) => h.contains(k)));
      return idx >= 0 ? idx : null;
    }

    final idxTgl = kolom(['tanggal', 'date', 'tgl']) ?? 0;
    final idxKet = kolom(['keterangan', 'uraian', 'description', 'berita', 'remark']);
    final idxDebit = kolom(['debet', 'debit', 'keluar', 'db']);
    final idxKredit = kolom(['kredit', 'credit', 'masuk', 'cr']);
    final idxJumlah = kolom(['jumlah', 'mutasi', 'nominal', 'amount']);

    final out = <BarisMutasiBank>[];
    for (final cols in dataRows) {
      final tgl = _parseTanggal(cols.elementAtOrNull(idxTgl) ?? '', tahunDefault);
      if (tgl == null) continue;
      final ket = (idxKet != null ? cols.elementAtOrNull(idxKet) : cols.elementAtOrNull(1))
              ?.trim() ??
          '';

      (double, bool)? nomArah;
      if (idxDebit != null && idxKredit != null && idxDebit != idxKredit) {
        final d = _parseAngka(cols.elementAtOrNull(idxDebit));
        final k = _parseAngka(cols.elementAtOrNull(idxKredit));
        if (k != null && k > 0) {
          nomArah = (k, true);
        } else if (d != null && d > 0) {
          nomArah = (d, false);
        }
      } else {
        nomArah = _parseMutasiTunggal(cols, idxJumlah);
      }
      if (nomArah == null || nomArah.$1 <= 0.0) continue;

      out.add(BarisMutasiBank(
        tanggal: tgl,
        nominal: nomArah.$1,
        masuk: nomArah.$2,
        keterangan: ket.isEmpty ? 'Mutasi Bank' : ket,
      ));
    }
    return out;
  }

  static (double, bool)? _parseMutasiTunggal(List<String> cols, int? idxJumlah) {
    final joined = cols.join(' ').toUpperCase();
    final isDb = RegExp(r'\bDB\b|\bDEBIT\b|\bDEBET\b').hasMatch(joined);
    final isCr = RegExp(r'\bCR\b|\bCREDIT\b|\bKREDIT\b').hasMatch(joined);
    final raw = idxJumlah != null
        ? cols.elementAtOrNull(idxJumlah)
        : cols.skip(1).firstWhere((c) => _parseAngka(c) != null && _parseAngka(c)! > 0, orElse: () => '');
    final v = _parseAngka(raw);
    if (v == null) return null;
    final masuk = isCr ? true : (isDb ? false : v >= 0);
    return (v.abs(), masuk);
  }

  static double? _parseAngka(String? s) {
    if (s == null) return null;
    final b = s.replaceAll(RegExp(r'[^0-9,.\-]'), '').trim();
    if (b.isEmpty || b == '-' || b == '.' || b == ',') return null;
    final lastComma = b.lastIndexOf(',');
    final lastDot = b.lastIndexOf('.');
    String norm;
    if (lastComma > lastDot && b.length - lastComma - 1 <= 2) {
      norm = b.replaceAll('.', '').replaceAll(',', '.');
    } else if (lastDot > lastComma && b.length - lastDot - 1 <= 2) {
      norm = b.replaceAll(',', '');
    } else {
      norm = b.replaceAll('.', '').replaceAll(',', '');
    }
    return double.tryParse(norm);
  }

  static String? _parseTanggal(String raw, int tahunDefault) {
    final s = raw.trim().replaceAll('"', '');
    if (s.toUpperCase() == 'PEND') return null;
    final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
    if (iso != null) return iso.group(0);

    final dmy = RegExp(r'^(\d{1,2})[/\-](\d{1,2})(?:[/\-](\d{2,4}))?').firstMatch(s);
    if (dmy != null) {
      final d = int.parse(dmy.group(1)!);
      final m = int.parse(dmy.group(2)!);
      final yRaw = dmy.group(3);
      final y = yRaw == null
          ? tahunDefault
          : (yRaw.length == 2 ? 2000 + int.parse(yRaw) : int.parse(yRaw));
      if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        return '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
      }
    }
    return null;
  }

  static List<String> _pecahKolom(String line, String sep) {
    final res = <String>[];
    final sb = StringBuffer();
    bool inQuote = false;
    for (int i = 0; i < line.length; i++) {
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
// 5. OCR RECEIPT & OCR SURAT JALAN PARSER
// ----------------------------------------------------

class OcrReceiptResult {
  final double? detectedNominal;
  final String? detectedBank;
  final String? detectedDate;
  final String? detectedReference;
  final String rawText;

  const OcrReceiptResult({
    this.detectedNominal,
    this.detectedBank,
    this.detectedDate,
    this.detectedReference,
    required this.rawText,
  });
}

class OcrReceiptHelper {
  static OcrReceiptResult parseRawReceiptText(String text) {
    final upperText = text.toUpperCase();
    String? bank;
    if (upperText.contains('BCA') || upperText.contains('BANK CENTRAL ASIA')) {
      bank = 'BCA';
    } else if (upperText.contains('MANDIRI') || upperText.contains('LIVIN')) {
      bank = 'Mandiri';
    } else if (upperText.contains('BRI') || upperText.contains('BRIMO')) {
      bank = 'BRI';
    } else if (upperText.contains('BNI')) {
      bank = 'BNI';
    } else if (upperText.contains('QRIS') ||
        upperText.contains('GOPAY') ||
        upperText.contains('OVO') ||
        upperText.contains('DANA')) {
      bank = 'QRIS';
    }

    double? nominal;
    final rpRegex = RegExp(
      r'(?:RP\.?|IDR|NOMINAL|JUMLAH|TOTAL\s*BAYAR|TOTAL)\s*[:.]?\s*([0-9]{1,3}(?:[.,][0-9]{3})+(?:[.,][0-9]{2})?)',
      caseSensitive: false,
    );
    final matches = rpRegex.allMatches(text);
    final candidates = <double>[];
    for (final m in matches) {
      final numStr = m.group(1);
      if (numStr != null) {
        final cleaned = numStr
            .replaceAll(RegExp(r'[.,][0-9]{2}$'), '')
            .replaceAll('.', '')
            .replaceAll(',', '');
        final val = double.tryParse(cleaned);
        if (val != null && val >= 1000) {
          candidates.add(val);
        }
      }
    }
    if (candidates.isNotEmpty) {
      nominal = candidates.reduce((a, b) => a > b ? a : b);
    } else {
      final fallbackRegex = RegExp(r'\b([1-9][0-9]{0,2}(?:[.,][0-9]{3}){1,3})\b');
      final fbMatches = fallbackRegex
          .allMatches(text)
          .map((m) => double.tryParse(m.group(1)!.replaceAll('.', '').replaceAll(',', '')))
          .whereType<double>()
          .where((v) => v >= 10000)
          .toList();
      if (fbMatches.isNotEmpty) {
        nominal = fbMatches.reduce((a, b) => a > b ? a : b);
      }
    }

    String? detectedDate;
    final dateRegex1 = RegExp(r'\b(\d{2})[/\-](\d{2})[/\-](20\d{2})\b');
    final dMatch1 = dateRegex1.firstMatch(text);
    if (dMatch1 != null) {
      detectedDate = '${dMatch1.group(3)}-${dMatch1.group(2)}-${dMatch1.group(1)}';
    } else {
      final dateRegex2 = RegExp(r'\b(20\d{2})[/\-](\d{2})[/\-](\d{2})\b');
      final dMatch2 = dateRegex2.firstMatch(text);
      if (dMatch2 != null) {
        detectedDate = '${dMatch2.group(1)}-${dMatch2.group(2)}-${dMatch2.group(3)}';
      }
    }

    String? refNumber;
    final refRegex = RegExp(
      r'(?:(?:NO\.?|NOMOR)\s*REFERENSI|REFERENSI|NO\.?\s*REF|REF\s*ID|RRN|NO\.?\s*TRANSAKSI|ID\s*TRANSAKSI|REF)\s*[:.]?\s*([A-Z0-9\-]{6,24})',
      caseSensitive: false,
    );
    final rMatch = refRegex.firstMatch(text);
    if (rMatch != null) {
      refNumber = rMatch.group(1);
    }

    return OcrReceiptResult(
      detectedNominal: nominal,
      detectedBank: bank,
      detectedDate: detectedDate,
      detectedReference: refNumber,
      rawText: text,
    );
  }
}

class OcrSuratJalanResult {
  final String? detectedNomorSj;
  final String? detectedNomorInvoice;
  final String? detectedPenerima;
  final String rawText;

  const OcrSuratJalanResult({
    this.detectedNomorSj,
    this.detectedNomorInvoice,
    this.detectedPenerima,
    required this.rawText,
  });
}

class OcrSuratJalanHelper {
  static OcrSuratJalanResult parseRawText(String text) {
    final sjRegex = RegExp(
      r'(OUT/IPL/\d{2}/\d{2}/\d{3,6}|SJ[-/][A-Z0-9\-/]{3,20})',
      caseSensitive: false,
    );
    final sjMatch = sjRegex.firstMatch(text)?.group(1)?.toUpperCase();

    final invRegex = RegExp(
      r'(INV/IPL/\d{2}/\d{2}/\d{3,6}|INV[-/][A-Z0-9\-/]{3,20})',
      caseSensitive: false,
    );
    final invMatch = invRegex.firstMatch(text)?.group(1)?.toUpperCase();

    final penerimaRegex = RegExp(
      r'(?:PENERIMA|DITERIMA\s*OLEH|RECEIVED\s*BY)\s*[:.]?\s*([A-Za-z .]{2,30})',
      caseSensitive: false,
    );
    final penerimaMatch = penerimaRegex
        .firstMatch(text)
        ?.group(1)
        ?.trim()
        .split('\n')
        .first
        .trim();

    return OcrSuratJalanResult(
      detectedNomorSj: sjMatch,
      detectedNomorInvoice: invMatch,
      detectedPenerima: (penerimaMatch != null && penerimaMatch.isNotEmpty) ? penerimaMatch : null,
      rawText: text,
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
bool dihitungDiLaba(String kategori) =>
    kategori != KATEGORI_TRANSFER_INTERNAL && !KATEGORI_EKUITAS.contains(kategori);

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
