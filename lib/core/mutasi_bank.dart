// Rekonsiliasi mutasi bank dan cek saldo rekening koran.
import 'dart:convert';

import 'package:cryptography/dart.dart';

import 'akuntansi.dart' show normalTanggal;
import 'aturan_mutasi.dart';
import 'catat_galat.dart';
import 'entities.dart';
import 'firestore_sync_manager.dart';
import 'helpers.dart' show BarisMutasiBank, Formatters, PREFIX_MUTASI_KELUAR, PREFIX_MUTASI_MASUK;
import 'indopack_repository.dart';
import 'kategori_kas.dart';
import 'mutasi_bayar.dart';

const kataUmumMutasi = {
  'TRSF', 'TRF', 'TRANSFER', 'BANKING', 'CR', 'DB', 'KE', 'DARI', 'BIF', 'ATM', 'MCM', 'INHOUSE', 'SWITCHING',
  'BI', 'FAST', 'ONLINE', 'MOBILE', 'KR', 'OTOMATIS', 'TANGGAL', 'PEMBAYARAN', 'SETORAN', 'TUNAI', 'QR', 'QRIS',
};

/// Kata kunci keterangan mutasi (kata bermakna pertama), mis. "TRSF E-BANKING DB PLN 1234" → "PLN".
String? kataKunciMutasiBank(String keterangan) {
  final ket = keterangan.replaceFirst(PREFIX_MUTASI_MASUK, '').replaceFirst(PREFIX_MUTASI_KELUAR, '').toUpperCase();
  for (final w in ket.split(RegExp('[^A-Z]+'))) {
    if (w.length >= 3 && !kataUmumMutasi.contains(w)) return w;
  }
  return null;
}

/// Jumlah hari kerja (Senin–Jumat) antara [tglA] dan [tglB].
int selisihHariKerja(String tglA, String tglB) {
  final a = DateTime.tryParse(normalTanggal(tglA));
  final b = DateTime.tryParse(normalTanggal(tglB));
  if (a == null || b == null) return 9999;
  final start = a.isBefore(b) ? a : b;
  final end = a.isBefore(b) ? b : a;
  var cur = DateTime.utc(start.year, start.month, start.day);
  final limit = DateTime.utc(end.year, end.month, end.day);
  var count = 0;
  while (cur.isBefore(limit)) {
    cur = cur.add(const Duration(days: 1));
    if (cur.weekday != DateTime.saturday && cur.weekday != DateTime.sunday) {
      count++;
    }
  }
  return count;
}

bool _cocokMutasiDanKas(BankMutationEntity mut, CashflowTransactionEntity tx) {
  final nearDate = selisihHariKerja(tx.tanggal, mut.tanggal) <= 3;
  final matchRef = tx.referensiTransaksi != null &&
      tx.referensiTransaksi!.trim().isNotEmpty &&
      mut.keterangan.toLowerCase().contains(tx.referensiTransaksi!.toLowerCase());
  final matchKet = tx.keterangan.trim().isNotEmpty &&
      mut.keterangan.toLowerCase().contains(tx.keterangan.toLowerCase());
  return nearDate || matchRef || matchKet;
}

class RekonsiliasiSaldoInfo {
  final String rekening;
  final String tanggal;
  final double saldoBank;
  final double saldoApp;
  final double selisih;
  final List<BankMutationEntity> belumCocok;

  const RekonsiliasiSaldoInfo({
    required this.rekening,
    required this.tanggal,
    required this.saldoBank,
    required this.saldoApp,
    required this.selisih,
    this.belumCocok = const [],
  });
}

extension MutasiBankExtension on IndopackRepository {
  List<BankMutationEntity> getAllBankMutations() =>
      List.unmodifiable(db.bankMutations);

  Future<void> insertBankMutation(BankMutationEntity mutation) async {
    db.bankMutations.add(mutation);
    await runPersistentBankReconciliation();
  }

  Future<int> imporMutasiBank(List<BarisMutasiBank> baris, {String? rekening, String? rekeningId}) async {
    String kunci(String tgl, double nominal, String ket, String? rek) => '${normalTanggal(tgl)}|${nominal.round()}|$ket|${rek ?? ''}';
    // Dihitung per kemunculan, bukan himpunan: dua transaksi sah yang sama persis di satu hari (mis. dua QRIS
    // Rp 50.000) tetap masuk dua-duanya, sedangkan impor ulang file yang sama tidak menambah apa pun.
    final sudahAda = <String, int>{};
    for (final m in db.bankMutations) {
      final k = kunci(m.tanggal, m.nominal, m.keterangan, m.rekening ?? rekening);
      sudahAda[k] = (sudahAda[k] ?? 0) + 1;
    }
    final waktu = DateTime.now().millisecondsSinceEpoch;
    final baru = <BankMutationEntity>[];
    final denganReferensi = {
      for (final m in db.bankMutations)
        if (m.id.startsWith('BM-BCA-') || m.id.startsWith('BM-REK-')) m.id: m,
    };
    final diFile = <String, int>{};
    for (int i = 0; i < baris.length; i++) {
      final b = baris[i];
      final ket =
          '${b.masuk ? PREFIX_MUTASI_MASUK : PREFIX_MUTASI_KELUAR}${b.keterangan}';
      final key = kunci(b.tanggal, b.nominal, ket, rekening);
      final ref = b.referensiBank?.trim();
      if (pembayaranStaging != null && b.masuk &&
          rekening != null && rekening.trim().isNotEmpty &&
          ref != null && ref.isNotEmpty && ref != '-') {
        final rekTerdaftar = pembayaranStaging!.cariRekening(rekeningId ?? rekening);
        final idRekening = (rekeningId != null && rekeningId.trim().isNotEmpty)
            ? rekeningId.trim()
            : rekTerdaftar?.id;
        final nama = rekening.trim().toLowerCase();
        final lamaBca = idRekening == 'bca_default' ||
            (idRekening == null && nama.contains('bca'));
        final identitas = lamaBca ? ref : jsonEncode([idRekening ?? nama, ref]);
        final hash = const DartSha256().hashSync(utf8.encode(identitas));
        final prefix = lamaBca ? 'BM-BCA-' : 'BM-REK-';
        final id = '$prefix${base64UrlEncode(hash.bytes).replaceAll('=', '')}';
        final lama = denganReferensi[id];
        if (lama != null) {
          if (normalTanggal(lama.tanggal) != normalTanggal(b.tanggal) ||
              lama.nominal != b.nominal) {
            throw StateError('Referensi pada rekening yang sama memiliki tanggal atau nominal berbeda.');
          }
          continue;
        }
        final mutasi = BankMutationEntity(
          id: id, tanggal: b.tanggal, nominal: b.nominal, keterangan: ket,
          rekening: rekening, saldo: b.saldo,
        );
        denganReferensi[id] = mutasi;
        baru.add(mutasi);
        continue;
      }
      final ke = diFile[key] = (diFile[key] ?? 0) + 1;
      if (ke <= (sudahAda[key] ?? 0)) {
        if (b.saldo != null) {
          final idx = db.bankMutations.indexWhere((m) =>
              m.saldo == null &&
              kunci(m.tanggal, m.nominal, m.keterangan, m.rekening ?? rekening) == key);
          if (idx >= 0) {
            db.bankMutations[idx] = db.bankMutations[idx].copyWith(saldo: b.saldo);
          }
        }
        continue;
      }
      baru.add(BankMutationEntity(
        id: 'BM-$waktu-$i',
        tanggal: b.tanggal,
        nominal: b.nominal,
        keterangan: ket,
        rekening: rekening,
        saldo: b.saldo,
      ));
    }
    db.bankMutations.addAll(baru);
    await runPersistentBankReconciliation();
    for (final b in baru) {
      final terkini = db.bankMutations.where((m) => m.id == b.id).firstOrNull ?? b;
      try {
        await syncClient.syncDoc('bank_mutations', terkini.id, _bankMutationMap(terkini));
      } catch (e) {
        catatGalat('repo.syncBankMutation', e);
      }
    }
    return baru.length;
  }

  Map<String, dynamic> _bankMutationMap(BankMutationEntity m) => {
        'id': m.id,
        'tanggal': m.tanggal,
        'nominal': m.nominal,
        'keterangan': m.keterangan,
        'isMatched': m.isMatched,
        'matchedTransactionId': m.matchedTransactionId,
        'rekening': m.rekening,
        'saldo': m.saldo,
      };

  /// Saran kategori: aturan, lalu kategori tersering untuk kata kunci yang sama, lalu tebakan bawaan.
  String? saranKategoriMutasi(BankMutationEntity m) {
    final aturan = aturanUntukMutasi(m);
    if (aturan != null) return aturan.kategori;
    final masuk = m.keterangan.startsWith(PREFIX_MUTASI_MASUK);
    final kunci = kataKunciMutasiBank(m.keterangan);
    if (kunci != null) {
      // Yang paling sering dipakai untuk kata kunci ini jadi bawaan (dulu yang terakhir dipakai).
      final sering = kategoriSeringUntukKata(kunci, masuk, kecualiMutasi: m.id);
      if (sering != null) return sering;
    }
    final up = m.keterangan.toUpperCase();
    if (masuk) return up.contains('BUNGA') ? 'Bunga bank' : null;
    if (up.contains('BIAYA') || up.contains('ADM')) return 'Biaya bank';
    if (up.contains('PLN') || up.contains('LISTRIK')) return 'Listrik';
    if (up.contains('GAJI')) return 'Gaji';
    if (up.contains('BENSIN') || up.contains('PERTAMINA') || up.contains('SPBU')) return 'Bensin & ongkir';
    return null;
  }

  /// Uang masuk yang nominalnya = sisa tagihan satu invoice → saran pelunasan (bukan pemasukan lepas).
  InvoiceEntity? saranPelunasanMutasi(BankMutationEntity m) => saranInvoiceMutasi(m);

  /// Uang keluar yang nominalnya = sisa satu hutang supplier → saran bayar hutang.
  HutangPiutangEntity? saranHutangMutasi(BankMutationEntity m) {
    if (!m.keterangan.startsWith(PREFIX_MUTASI_KELUAR)) return null;
    final cocok = db.store.hutangPiutangs.values.where((h) =>
        h.tipe == 'HUTANG' && h.status != 'Lunas' && (sisaHutangPiutang(h) - m.nominal).abs() < 1);
    return cocok.length == 1 ? cocok.single : null;
  }

  /// Catat banyak mutasi sekaligus ke buku kas (kategori + keterangan dari admin). Ditautkan ke mutasinya
  /// lewat referensi `MUTASI-<id>` sehingga tidak tercatat dua kali.
  Future<int> catatMutasiKeKas(List<({String mutasiId, String kategori, String keterangan})> pilihan, {String? rekeningBawaan}) async {
    if (pembayaranStaging != null) {
      throw StateError('Staging mendukung mutasi masuk bank yang dicocokkan ke invoice.');
    }
    // Semua baris dicek dulu (audit R5): dulu baris di periode tutup buku membuat pencatatan berhenti di tengah.
    final ditolak = <String>[];
    for (final p in pilihan) {
      final m = db.bankMutations.where((x) => x.id == p.mutasiId).firstOrNull;
      if (m == null || m.isMatched) continue;
      if (p.kategori.trim().isEmpty) throw ArgumentError('Pilih kategori untuk semua baris yang dicatat.');

      // P1-5 (temuan LB-7): Kategori "Penjualan" ditolak untuk mutasi masuk yang cocok dengan invoice terbuka.
      final masuk = m.keterangan.startsWith(PREFIX_MUTASI_MASUK);
      if (masuk && p.kategori.trim().toLowerCase().startsWith('penjualan')) {
        final cocok = saranInvoiceMutasi(m) != null ||
            db.store.invoices.values.any((i) =>
                i.statusApproval == 'Disetujui' &&
                i.statusPesanan.toLowerCase() != 'batal' &&
                i.remainingAmount > 0.5 &&
                (i.remainingAmount - m.nominal).abs() < 1);
        if (cocok) {
          throw ArgumentError(
            'Mutasi masuk ${Formatters.formatRupiah(m.nominal)} cocok dengan invoice terbuka. '
            'Gunakan lunasiDariMutasi agar tidak terjadi pencatatan penjualan ganda.',
          );
        }
      }

      try {
        cekPeriode(normalTanggal(m.tanggal));
      } on Object {
        ditolak.add(normalTanggal(m.tanggal));
      }
    }
    if (ditolak.isNotEmpty) {
      throw ArgumentError('${ditolak.length} mutasi bertanggal di periode yang sudah tutup buku (${ditolak.toSet().take(3).join(', ')}). '
          'Lepas centangnya dulu; tidak ada yang dicatat.');
    }
    var n = 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final p in pilihan) {
      final m = db.bankMutations.where((x) => x.id == p.mutasiId).firstOrNull;
      if (m == null || m.isMatched) continue;
      final masuk = m.keterangan.startsWith(PREFIX_MUTASI_MASUK);
      final ket = m.keterangan.replaceFirst(PREFIX_MUTASI_MASUK, '').replaceFirst(PREFIX_MUTASI_KELUAR, '');
      await recordManualCashflow(CashflowTransactionEntity(
        id: 'CSH-MUT-$now-${n++}',
        tanggal: normalTanggal(m.tanggal),
        timestamp: now,
        nominal: m.nominal,
        kategori: p.kategori.trim(),
        tipe: masuk ? 'MASUK' : 'KELUAR',
        metodePembayaran: 'Transfer Bank',
        sumberDana: m.rekening ?? rekeningBawaan,
        keterangan: p.keterangan.trim().isEmpty ? ket : p.keterangan.trim(),
        referensiTransaksi: 'MUTASI-${m.id}',
        createdAt: now,
      ));
    }
    await runPersistentBankReconciliation();
    return n;
  }

  Future<void> runPersistentBankReconciliation() async {
    final transactions = db.store.cashflowTransactions.values.toList();
    // Mutasi bank hanya ada di HP yang mengimpor. Kas "MUTASI-<id>" dari HP lain tetap boleh dicocokkan di sini,
    // supaya mutasi yang sama tidak dicatat dua kali dari dua HP.
    final idMutasiLokal = {for (final m in db.bankMutations) 'MUTASI-${m.id}'};
    for (int i = 0; i < db.bankMutations.length; i++) {
      final mut = db.bankMutations[i];
      final arah = mut.keterangan.startsWith(PREFIX_MUTASI_MASUK)
          ? 'MASUK'
          : (mut.keterangan.startsWith(PREFIX_MUTASI_KELUAR) ? 'KELUAR' : null);
      final tautan = transactions.indexWhere((tx) =>
          tx.referensiTransaksi == 'MUTASI-${mut.id}' ||
          tx.buktiPath == 'MUTASI-${mut.id}' ||
          (mut.matchedTransactionId != null && tx.id == mut.matchedTransactionId));
      if (tautan >= 0) {
        final match = transactions.removeAt(tautan);
        db.bankMutations[i] = mut.copyWith(
          isMatched: true,
          matchedTransactionId: match.id,
        );
      } else {
        final candidateIndices = <int>[];
        for (int tIdx = 0; tIdx < transactions.length; tIdx++) {
          final tx = transactions[tIdx];
          if ((tx.nominal - mut.nominal).abs() >= 0.01) continue;
          if (mut.rekening != null && (tx.sumberDana ?? '').isNotEmpty && tx.sumberDana != mut.rekening) continue;
          if (idMutasiLokal.contains(tx.referensiTransaksi)) continue;
          if (arah != null && tx.tipe != arah) continue;
          if (tx.metodePembayaran.toLowerCase().contains('tunai')) continue;
          if (_cocokMutasiDanKas(mut, tx)) {
            candidateIndices.add(tIdx);
          }
        }
        // Audit R3 (D2): jika >1 kas calon pasangan, JANGAN pasangkan otomatis
        if (candidateIndices.length == 1) {
          final match = transactions.removeAt(candidateIndices.first);
          db.bankMutations[i] = mut.copyWith(
            isMatched: true,
            matchedTransactionId: match.id,
          );
        } else {
          db.bankMutations[i] = mut.copyWith(
            isMatched: false,
            matchedTransactionId: null,
          );
        }
      }
    }
  }

  /// Cek saldo bank vs app untuk [rekening] pada tanggal mutasi terakhir yang memiliki kolom saldo.
  RekonsiliasiSaldoInfo? cekSaldoRekeningKoran(String rekening) {
    final target = rekening.trim().toLowerCase();
    final mutasiRek = db.bankMutations.where((m) {
      if (m.saldo == null) return false;
      final rek = (m.rekening ?? '').trim().toLowerCase();
      return rek == target || (rek.isEmpty && (target == 'bank' || target == 'semua'));
    }).toList();
    if (mutasiRek.isEmpty) return null;

    // Cari tanggal terakhir dari mutasi yang memiliki saldo
    final tanggalTerakhir = mutasiRek
        .map((m) => normalTanggal(m.tanggal))
        .reduce((a, b) => a.compareTo(b) > 0 ? a : b);

    final mutasiTgl = mutasiRek
        .where((m) => normalTanggal(m.tanggal) == tanggalTerakhir)
        .toList();

    // Tentukan saldo bank pada baris terakhir di tanggal tersebut
    // Jika file ascending (tanggal pertama <= terakhir), ambil mutasiTgl.last
    // Jika file descending, ambil mutasiTgl.first
    final pertama = mutasiRek.first;
    final terakhir = mutasiRek.last;
    final ascending = normalTanggal(pertama.tanggal).compareTo(normalTanggal(terakhir.tanggal)) <= 0;
    final saldoBank = ascending ? mutasiTgl.last.saldo! : mutasiTgl.first.saldo!;

    // Hitung saldo buku kas di app sampai tanggal mutasi terakhir untuk rekening ini
    var saldoApp = 0.0;
    for (final t in db.store.cashflowTransactions.values) {
      if (const {'Menunggu Persetujuan', 'Ditolak', 'PENDING', 'REJECTED'}.contains(t.statusApproval)) continue;
      final s = t.sumberDana?.trim();
      final rekTx = (s != null && s.isNotEmpty)
          ? s
          : (t.metodePembayaran.toLowerCase().contains('tunai') ? 'Kas Tunai' : 'Bank');
      if (rekTx.trim().toLowerCase() != target && !(rekTx.toLowerCase() == 'bank' && target.isEmpty)) continue;
      if (normalTanggal(t.tanggal).compareTo(tanggalTerakhir) <= 0) {
        saldoApp += (t.tipe.toUpperCase() == 'MASUK' ? t.nominal : -t.nominal);
      }
    }

    final belumCocok = db.bankMutations.where((m) {
      if (m.isMatched) return false;
      final rek = (m.rekening ?? '').trim().toLowerCase();
      final rekCocok = rek == target || (rek.isEmpty && (target == 'bank' || target == 'semua'));
      return rekCocok && normalTanggal(m.tanggal).compareTo(tanggalTerakhir) <= 0;
    }).toList();

    final selisih = (saldoBank - saldoApp).roundToDouble();
    return RekonsiliasiSaldoInfo(
      rekening: rekening,
      tanggal: tanggalTerakhir,
      saldoBank: saldoBank,
      saldoApp: saldoApp,
      selisih: selisih,
      belumCocok: belumCocok,
    );
  }

  /// Transaksi kas yang nominal, tanggal, dan arahnya sama dengan mutasi bank
  List<CashflowTransactionEntity> calonPasanganKas(BankMutationEntity mut) {
    final arah = mut.keterangan.startsWith(PREFIX_MUTASI_MASUK)
        ? 'MASUK'
        : (mut.keterangan.startsWith(PREFIX_MUTASI_KELUAR) ? 'KELUAR' : null);
    final idMutasiLokal = {for (final m in db.bankMutations) 'MUTASI-${m.id}'};
    final matchedKasIds = {
      for (final m in db.bankMutations)
        if (m.isMatched && m.matchedTransactionId != null && m.id != mut.id)
          m.matchedTransactionId!
    };

    return db.store.cashflowTransactions.values.where((tx) {
      if (matchedKasIds.contains(tx.id)) return false;
      if ((tx.nominal - mut.nominal).abs() >= 0.01) return false;
      if (mut.rekening != null && (tx.sumberDana ?? '').isNotEmpty && tx.sumberDana != mut.rekening) return false;
      if (idMutasiLokal.contains(tx.referensiTransaksi) && tx.referensiTransaksi != 'MUTASI-${mut.id}') return false;
      if (arah != null && tx.tipe != arah) return false;
      if (tx.metodePembayaran.toLowerCase().contains('tunai')) return false;
      return _cocokMutasiDanKas(mut, tx);
    }).toList();
  }

  /// Pasangkan mutasi bank secara manual dengan transaksi kas pilihan admin.
  Future<void> pasangkanMutasiDenganKas(String mutasiId, String kasId) async {
    final mIdx = db.bankMutations.indexWhere((m) => m.id == mutasiId);
    if (mIdx < 0) return;
    final tx = db.store.cashflowTransactions[kasId];
    if (tx == null) return;
    final updatedMut = db.bankMutations[mIdx].copyWith(
      isMatched: true,
      matchedTransactionId: kasId,
    );
    db.bankMutations[mIdx] = updatedMut;
    try {
      await syncClient.syncDoc('bank_mutations', updatedMut.id, _bankMutationMap(updatedMut));
    } catch (e) {
      catatGalat('repo.syncBankMutation', e);
    }
    if ((tx.referensiTransaksi ?? '').isEmpty) {
      db.store.cashflowTransactions[kasId] = tx.copyWith(referensiTransaksi: 'MUTASI-$mutasiId');
      try {
        await FirestoreSyncManager.syncCashflowTransaction(db.store.cashflowTransactions[kasId]!);
      } catch (e) {
        catatGalat('repo.pasangkanMutasi', e);
      }
    }
  }
}
