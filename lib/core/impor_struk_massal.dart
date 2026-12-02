// Input kas massal dari banyak foto struk / nota / bukti transfer sebagai opsi pendamping mutasi bank.
import 'dart:convert';

import 'akuntansi.dart' show normalTanggal;
import 'entities.dart';
import 'indopack_repository.dart';
import 'vps_sync_client.dart';

class DraftStrukKas {
  const DraftStrukKas({
    required this.id,
    required this.namaFile,
    required this.buktiPath,
    required this.tanggal,
    required this.nominal,
    required this.masuk,
    required this.kategori,
    required this.keterangan,
    this.referensi,
    this.invoiceId,
  });

  final String id;
  final String namaFile;
  final String buktiPath;
  final String tanggal;
  final double nominal;
  final bool masuk;
  final String kategori;
  final String keterangan;
  final String? referensi;
  final String? invoiceId;

  /// Buat draf awal dari nama file struk (ekstrak petunjuk tanggal & nominal bila ada, tetap wajib ditinjau user).
  factory DraftStrukKas.dariFile({
    required String id,
    required String namaFile,
    required String buktiPath,
    required String tanggalDefault,
  }) {
    final tanpaEkstensi = namaFile.replaceFirst(RegExp(r'\.[^.]+$'), '');
    final tglMatch = RegExp(r'(20\d{2}[-_]\d{2}[-_]\d{2})')
        .firstMatch(tanpaEkstensi);
    final tanggal = tglMatch != null
        ? tglMatch.group(1)!.replaceAll('_', '-')
        : normalTanggal(tanggalDefault);
    final tanpaTgl = tanpaEkstensi.replaceAll(
      RegExp(r'20\d{2}[-_]\d{2}[-_]\d{2}'),
      '',
    );
    final nomMatch = RegExp(r'(\d{4,9})').firstMatch(tanpaTgl);
    final nominal = nomMatch != null
        ? (double.tryParse(nomMatch.group(1)!) ?? 0.0)
        : 0.0;
    final keluar = RegExp(
      r'beli|bayar|supplier|ongkir|bensin|listrik|gaji|nota|struk',
      caseSensitive: false,
    ).hasMatch(tanpaEkstensi);
    final ket = tanpaEkstensi.replaceAll(RegExp(r'[_-]+'), ' ').trim();
    return DraftStrukKas(
      id: id,
      namaFile: namaFile,
      buktiPath: buktiPath,
      tanggal: tanggal,
      nominal: nominal,
      masuk: !keluar,
      kategori: keluar ? 'Biaya operasional' : 'Pemasukan usaha',
      keterangan: ket.isEmpty ? namaFile : ket,
    );
  }

  DraftStrukKas copyWith({
    String? buktiPath,
    String? tanggal,
    double? nominal,
    bool? masuk,
    String? kategori,
    String? keterangan,
    String? referensi,
    String? invoiceId,
  }) => DraftStrukKas(
    id: id,
    namaFile: namaFile,
    buktiPath: buktiPath ?? this.buktiPath,
    tanggal: tanggal ?? this.tanggal,
    nominal: nominal ?? this.nominal,
    masuk: masuk ?? this.masuk,
    kategori: kategori ?? this.kategori,
    keterangan: keterangan ?? this.keterangan,
    referensi: referensi ?? this.referensi,
    invoiceId: invoiceId ?? this.invoiceId,
  );
}

extension ImporStrukMassalExtension on IndopackRepository {
  /// Simpan banyak struk/nota/bukti transfer yang sudah ditinjau user ke buku kas.
  /// Seluruh baris divalidasi terlebih dahulu (nominal, kategori, periode tutup buku, & referensi duplikat).
  Future<int> simpanBatchStrukKeKas(
    List<DraftStrukKas> daftar, {
    required String rekening,
    String? requestId,
  }) async {
    if (daftar.isEmpty) return 0;
    final rekBersih = rekening.trim();
    if (rekBersih.isEmpty) {
      throw ArgumentError('Rekening kas/bank wajib dipilih.');
    }

    final refSudahAda = <String>{
      for (final tx in db.store.cashflowTransactions.values)
        if ((tx.referensiTransaksi ?? '').trim().isNotEmpty)
          tx.referensiTransaksi!.trim().toLowerCase(),
    };
    final refDiBatch = <String>{};
    final idDiBatch = <String>{};
    final tujuanInvoice = daftar
        .where((d) => (d.invoiceId ?? '').trim().isNotEmpty)
        .toList();
    if (tujuanInvoice.isNotEmpty &&
        (daftar.length != 1 || !tujuanInvoice.single.masuk)) {
      throw ArgumentError(
        'Simpan pembayaran invoice satu per satu lewat menu Faktur.',
      );
    }

    String idKas(DraftStrukKas d) =>
        'CSH-STRUK-${base64UrlEncode(utf8.encode(jsonEncode([rekBersih.toLowerCase(), d.id]))).replaceAll('=', '')}';

    for (var i = 0; i < daftar.length; i++) {
      final d = daftar[i];
      if (!d.nominal.isFinite || d.nominal <= 0) {
        throw ArgumentError(
          'Struk #${i + 1} (${d.namaFile}): nominal harus lebih dari 0.',
        );
      }
      if (d.kategori.trim().isEmpty ||
          d.id.trim().isEmpty ||
          d.buktiPath.trim().isEmpty) {
        throw ArgumentError('Struk #${i + 1}: kategori dan bukti wajib diisi.');
      }
      final tanggal = normalTanggal(d.tanggal);
      if (DateTime.tryParse(tanggal)?.toIso8601String().split('T').first !=
          tanggal) {
        throw ArgumentError('Tanggal ${d.namaFile} tidak valid.');
      }
      cekPeriode(tanggal);
      final id = idKas(d);
      if (!idDiBatch.add(id) || db.store.cashflowTransactions.containsKey(id)) {
        throw ArgumentError(
          'Bukti ${d.namaFile} sudah tercatat untuk rekening ini.',
        );
      }

      final ref = d.referensi?.trim() ?? '';
      if (ref.isNotEmpty) {
        final kunciRef = 'struk-${ref.toLowerCase()}';
        if (!refDiBatch.add(kunciRef) || refSudahAda.contains(kunciRef)) {
          throw ArgumentError(
            'Referensi "$ref" pada ${d.namaFile} sudah tercatat / duplikat.',
          );
        }
      }
    }

    final sortedIds = daftar.map((d) => d.id.trim()).toList()..sort();
    final rawId = base64UrlEncode(
      utf8.encode(jsonEncode([rekBersih.toLowerCase(), sortedIds])),
    ).replaceAll('=', '');
    final batchReqId = (requestId != null && requestId.trim().isNotEmpty)
        ? requestId.trim()
        : 'STRUK-${rawId.length > 40 ? rawId.substring(0, 40) : rawId}';

    if (VpsSyncClient.batchStrukAktif) {
      await VpsSyncClient.kirimBatchStrukKas({
        'requestId': batchReqId,
        'rekening': rekBersih,
        'items': [
          for (final d in daftar)
            {
              'nominal': d.nominal,
              'tanggal': normalTanggal(d.tanggal),
              'arah': d.masuk ? 'MASUK' : 'KELUAR',
              'kategori': d.kategori.trim(),
              'keterangan': d.keterangan.trim().isEmpty
                  ? d.namaFile
                  : d.keterangan.trim(),
              'buktiPath': d.buktiPath.trim(),
              if ((d.referensi ?? '').trim().isNotEmpty)
                'referensi': d.referensi!.trim(),
            },
        ],
      });
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final kas = <String, CashflowTransactionEntity>{};
    for (final d in daftar) {
      final ref = d.referensi?.trim() ?? '';
      final tgl = normalTanggal(d.tanggal);
      if (d.masuk && (d.invoiceId ?? '').trim().isNotEmpty) {
        await recordInvoicePaymentWithProof(
          invoiceId: d.invoiceId!.trim(),
          jumlah: d.nominal,
          tanggal: tgl,
          metode: rekBersih.toLowerCase().contains('tunai')
              ? 'Tunai'
              : 'Transfer Bank',
          sumberDana: rekBersih,
          buktiPath: d.buktiPath,
          catatan: d.keterangan.trim().isEmpty
              ? d.namaFile
              : d.keterangan.trim(),
          requestId: idKas(d),
        );
        return 1;
      }

      final id = idKas(d);
      kas[id] = CashflowTransactionEntity(
        id: id,
        tanggal: tgl,
        timestamp: now,
        nominal: d.nominal,
        kategori: d.kategori.trim(),
        tipe: d.masuk ? 'MASUK' : 'KELUAR',
        metodePembayaran: rekBersih.toLowerCase().contains('tunai')
            ? 'Cash'
            : 'Transfer Bank',
        sumberDana: rekBersih,
        keterangan: d.keterangan.trim().isEmpty
            ? d.namaFile
            : d.keterangan.trim(),
        buktiPath: d.buktiPath,
        referensiTransaksi: ref.isEmpty ? null : 'STRUK-$ref',
        createdAt: now,
      );
    }
    db.store.cashflowTransactions.addAll(kas);
    return kas.length;
  }
}
