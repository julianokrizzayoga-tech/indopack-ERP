import 'antrean_pembayaran_staging.dart';
import 'entities.dart';
import 'indopack_repository.dart';
import 'payment_methods.dart';
import 'status_pesanan.dart';
import 'vps_sync_client.dart';

class PembayaranVpsStaging {
  PembayaranVpsStaging(
    this.antrean,
    this.simpanLokal, {
    Iterable<PaymentMethod>? rekeningStaging,
    this.stagingDeliveryEnabled = true,
  }) : _rekeningStaging = List<PaymentMethod>.of(
          rekeningStaging ?? PaymentMethodStore.stagingDefaults,
        );

  final AntreanPembayaranStaging antrean;
  final Future<void> Function() simpanLokal;
  /// Route penerimaan surat jalan masih khusus staging; false untuk aplikasi produksi.
  final bool stagingDeliveryEnabled;
  final _aktif = <String>{};
  final List<PaymentMethod> _rekeningStaging;

  List<PaymentMethod> get rekeningStaging => List.unmodifiable(_rekeningStaging);

  void aturRekeningStaging(Iterable<PaymentMethod> daftar) {
    final baru = daftar.toList();
    if (baru.isEmpty) return;
    _rekeningStaging
      ..clear()
      ..addAll(baru);
  }

  PaymentMethod? cariRekening(String? namaAtauId) =>
      PaymentMethodStore.cariDalam(_rekeningStaging, namaAtauId);

  /// Tambah atau ubah alias tampilan rekening staging sambil mempertahankan ID permanen.
  PaymentMethod daftarAtauUbahRekening(PaymentMethod item) {
    final idx = _rekeningStaging.indexWhere((m) =>
        (!PaymentMethod.isIdSementara(item.id) && m.id == item.id) ||
        (item.nomorRekening.trim().isNotEmpty &&
            m.nomorRekening.trim().isNotEmpty &&
            m.nomorRekening.trim().toLowerCase() ==
                item.nomorRekening.trim().toLowerCase()));
    final idxCocok = idx >= 0
        ? idx
        : () {
            final kandidat = _rekeningStaging.where((m) => m.cocok(item.nama)).toList();
            return kandidat.length == 1 ? _rekeningStaging.indexOf(kandidat.single) : -1;
          }();
    if (idxCocok >= 0) {
      final lama = _rekeningStaging[idxCocok];
      final diperbarui = lama.copyWith(
        nama: item.nama,
        tipe: item.tipe,
        jenis: item.jenis,
        nomorRekening: item.nomorRekening.isNotEmpty ? item.nomorRekening : lama.nomorRekening,
        atasNama: item.atasNama.isNotEmpty ? item.atasNama : lama.atasNama,
        aktif: item.aktif,
        utama: item.utama,
        kodeAkun: lama.kodeAkun ?? item.kodeAkun,
        alias: PaymentMethod.gabungAlias([lama.alias, [lama.nama], item.alias, [item.nama]]),
      );
      _rekeningStaging[idxCocok] = diperbarui;
      return diperbarui;
    }
    final id = PaymentMethod.idStabil(
      id: item.id,
      nama: item.nama,
      jenis: item.jenis,
      nomorRekening: item.nomorRekening,
    );
    final baru = PaymentMethod(
      id: id,
      nama: item.nama.trim(),
      tipe: item.tipe,
      jenis: item.jenis,
      nomorRekening: item.nomorRekening.trim(),
      atasNama: item.atasNama.trim(),
      aktif: item.aktif,
      utama: item.utama,
      kodeAkun: item.kodeAkun ?? 'Bank: ${item.nama.trim()}',
      alias: PaymentMethod.gabungAlias([item.alias, [item.nama]]),
    );
    _rekeningStaging.add(baru);
    return baru;
  }

  bool codTertunda(String invoiceId) => antrean.codTertunda(invoiceId);

  bool suratJalanTertunda(String suratJalanId) =>
      antrean.suratJalanTertunda(suratJalanId);

  Future<void> terimaSuratJalan(
    AppDatabase db, {
    required String suratJalanId,
    required String namaPenerima,
    required String buktiFotoPath,
    required String tanggal,
    bool isCodPaid = false,
  }) async {
    final kunciAktif = 'sj:$suratJalanId';
    if (!_aktif.add(kunciAktif)) {
      throw StateError('Konfirmasi surat jalan sedang diproses.');
    }
    try {
      await antrean.konfirmasiSuratJalan(
        suratJalanId: suratJalanId,
        namaPenerima: namaPenerima,
        buktiFotoPath: buktiFotoPath,
        tanggal: tanggal,
        isCodPaid: isCodPaid,
      );
      final snapshot = await antrean.snapshotSuratJalan(suratJalanId);
      final sjMap = (snapshot['suratJalan'] as Map).cast<String, dynamic>();
      final invMap = (snapshot['invoice'] as Map?)?.cast<String, dynamic>();
      final pembayaran = [
        for (final raw in snapshot['barisBayar'] as List? ?? const [])
          PaymentEntity.fromFirestore(
            (raw as Map)['id'] as String,
            raw.cast<String, dynamic>(),
          ),
      ];
      final kas = [
        for (final raw in snapshot['barisKas'] as List? ?? const [])
          CashflowTransactionEntity.fromFirestore(
            (raw as Map)['id'] as String,
            raw.cast<String, dynamic>(),
          ),
      ];
      final perubahanSebelumnya = db.log.fromRemote;
      db.log.fromRemote = () => true;
      try {
        db.store.suratJalans[suratJalanId] = SuratJalanEntity.fromFirestore(
          suratJalanId,
          sjMap,
        );
        if (invMap != null) {
          final invId = invMap['id'] as String;
          final lokal = db.store.invoices[invId];
          final sisa =
              ((invMap['remainingAmount'] ?? invMap['sisaTagihan']) as num?)
                  ?.toDouble() ??
              lokal?.remainingAmount ??
              0.0;
          if (lokal != null) {
            db.store.invoices[invId] = lokal.copyWith(
              remainingAmount: sisa,
              deliveryReceivedDate:
                  (invMap['deliveryReceivedDate'] as num?)?.toInt() ??
                  lokal.deliveryReceivedDate,
              dueDate: (invMap['dueDate'] as num?)?.toInt() ?? lokal.dueDate,
              statusPesanan:
                  (invMap['statusPesanan'] as String?) ??
                  statusSetelahBayar(
                    lokal.statusPesanan,
                    sisa: sisa,
                    dibayar: lokal.totalAkhir - sisa,
                  ),
            );
          } else {
            db.store.invoices[invId] = InvoiceEntity.fromFirestore(invId, {
              ...invMap,
              'totalAkhir': invMap['totalAkhir'] ?? invMap['total'],
              'remainingAmount': sisa,
            });
          }
        }
        for (final baris in pembayaran) {
          db.store.payments[baris.id] = baris;
        }
        for (final baris in kas) {
          db.store.cashflowTransactions[baris.id] = baris;
        }
      } finally {
        db.log.fromRemote = perubahanSebelumnya;
      }
      await simpanLokal();
      await antrean.akuiSuratJalan(suratJalanId: suratJalanId);
    } finally {
      _aktif.remove(kunciAktif);
    }
  }

  Future<void> bayar(
    AppDatabase db, {
    required String invoiceId,
    required double nominal,
    required String tanggal,
    required String metode,
    String? sumberDana,
    String? buktiPath,
    String? catatan,
    bool cod = false,
    bool refund = false,
    String? mutasiBankId,
    bool otorisasiOwner = false,
    String? alasanOtorisasi,
  }) async {
    if (!_aktif.add(invoiceId)) throw StateError('Pembayaran sedang diproses.');
    try {
      final bukti = buktiPath?.trim();
      if (bukti != null && bukti.isNotEmpty && !_buktiBisaDiaksesLintasPerangkat(bukti)) {
        throw ArgumentError(
          'Bukti pembayaran belum tersimpan di VPS atau URL HTTPS yang dapat dibuka lintas perangkat.',
        );
      }
      final rekening = switch (mutasiBankId) {
        final String id when id.startsWith('BM-BCA-') => '1102 Bank BCA',
        final String id when id.startsWith('BM-REK-') =>
          cariRekening(sumberDana)?.kodeAkun ?? 'Bank: ${sumberDana!.trim()}',
        _ => _rekening(sumberDana ?? metode, cod),
      };
      final hasil = cod && codTertunda(invoiceId)
          ? await antrean.lanjutkan(invoiceId)
          : await antrean.kirim(
              invoiceId: invoiceId,
              nominal: nominal,
              tanggal: tanggal,
              rekening: rekening,
              cod: cod,
              refund: refund,
              mutasiBankId: mutasiBankId,
              otorisasiOwner: otorisasiOwner,
              alasanOtorisasi: alasanOtorisasi,
              buktiTransferUrl: _urlBukti(bukti),
              buktiTransferName: _urlBukti(bukti) == null ? null : 'bukti-pembayaran',
            );
      final paymentId = hasil['id'] as String;
      final snapshot = await antrean.snapshot(invoiceId);
      final header = snapshot['invoice'] as Map;
      final sisa = ((header['remainingAmount'] ?? header['sisaTagihan']) as num)
          .toDouble();
      final inv = db.store.invoices[invoiceId]!;
      final pembayaran = [
        for (final raw in snapshot['barisBayar'] as List)
          PaymentEntity.fromFirestore(
            (raw as Map)['id'] as String,
            raw.cast<String, dynamic>(),
          ),
      ];
      if (!pembayaran.any((baris) => baris.id == paymentId)) {
        throw StateError('Pembayaran belum terlihat di snapshot server.');
      }
      final kas = [
        for (final raw in snapshot['barisKas'] as List)
          CashflowTransactionEntity.fromFirestore(
            (raw as Map)['id'] as String,
            raw.cast<String, dynamic>(),
          ),
      ];
      final perubahanSebelumnya = db.log.fromRemote;
      db.log.fromRemote = () => true;
      try {
        for (final baris in pembayaran) {
          final lokal = db.store.payments[baris.id];
          db.store.payments[baris.id] = baris.copyWith(
            buktiPath: baris.id == paymentId ? buktiPath : lokal?.buktiPath,
            catatan: baris.id == paymentId ? catatan : lokal?.catatan,
          );
        }
        for (final baris in kas) {
          db.store.cashflowTransactions[baris.id] = baris;
        }
        db.store.invoices[invoiceId] = inv.copyWith(
          remainingAmount: sisa,
          statusPesanan: statusSetelahBayar(
            inv.statusPesanan,
            sisa: sisa,
            dibayar: inv.totalAkhir - sisa,
          ),
        );
      } finally {
        db.log.fromRemote = perubahanSebelumnya;
      }
      await simpanLokal();
      await antrean.akui(invoiceId: invoiceId, paymentId: paymentId);
    } finally {
      _aktif.remove(invoiceId);
    }
  }

  static const _kodeKasStandar = {
    '1101 Kas Tunai',
    '1102 Bank BCA',
    '1103 Mandiri Saving',
    '1104 Bank BNI',
  };

  String _rekening(String sumber, bool cod) {
    if (cod) return '1101 Kas Tunai';
    final cocok = cariRekening(sumber);
    if (cocok?.kodeAkun != null && (_kodeKasStandar.contains(cocok!.kodeAkun) || cocok.kodeAkun == '1104 BNI GMEI')) {
      return cocok.kodeAkun == '1104 BNI GMEI' ? '1104 Bank BNI' : cocok.kodeAkun!;
    }
    final nama = sumber.toLowerCase();
    if (nama.contains('bca')) return '1102 Bank BCA';
    if (nama.contains('mandiri')) return '1103 Mandiri Saving';
    if (nama.contains('bni') || nama.contains('gmei')) return '1104 Bank BNI';
    if (nama.contains('tunai') || nama == 'cash') return '1101 Kas Tunai';
    throw ArgumentError(
      'Rekening pembayaran belum dipetakan ke akun kas VPS.',
    );
  }

  bool _buktiBisaDiaksesLintasPerangkat(String path) {
    if (path.startsWith('MUTASI-')) return true;
    if (VpsSyncClient.buktiKasVps(path)) return true;
    final uri = Uri.tryParse(path);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  String? _urlBukti(String? path) {
    if (path == null || path.startsWith('MUTASI-')) return null;
    if (VpsSyncClient.buktiKasVps(path)) return path;
    final uri = Uri.tryParse(path);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty ? path : null;
  }
}
