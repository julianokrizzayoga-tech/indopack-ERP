import 'dart:convert';
import 'dart:math';

import 'package:cryptography/dart.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:http/http.dart' as http;

/// Satu permintaan aktif per invoice dan akun pada perangkat ini.
/// Hapus antrean setelah hasil server diterapkan secara idempoten oleh pemanggil.
class AntreanPembayaranStaging {
  AntreanPembayaranStaging({
    required this.box,
    required this.api,
    required this.uid,
    required this.token,
    required this.client,
  }) {
    final isLocalStaging = api.scheme == 'http' &&
        ['127.0.0.1', 'localhost', '10.0.2.2'].contains(api.host);
    final isProdVps = api.scheme == 'https' &&
        ['indopacklestari.com', 'www.indopacklestari.com'].contains(api.host);
    if ((!isLocalStaging && !isProdVps) ||
        api.path != '/api' ||
        api.userInfo.isNotEmpty ||
        api.hasQuery ||
        api.hasFragment ||
        uid.isEmpty) {
      throw ArgumentError(
        'Antrean pembayaran memerlukan endpoint API IndoPack yang valid dan akun staf aktif.',
      );
    }
  }

  final Box<dynamic> box;
  final Uri api;
  final String uid;
  final Future<String> Function() token;
  final http.Client client;
  static final _aktif = <String>{};

  Uri _endpoint(String invoiceId) => api.replace(
    pathSegments: [
      ...api.pathSegments,
      'invoices',
      invoiceId,
      'pembayaran-atomik',
    ],
  );

  Uri _endpointSuratJalan(String suratJalanId) => api.replace(
    pathSegments: [
      ...api.pathSegments,
      'surat-jalan',
      suratJalanId,
      'terima-staging',
    ],
  );

  Future<http.Response> _kirimHttp(http.Request request) async {
    request
      ..followRedirects = false
      ..headers['authorization'] = 'Bearer ${await token()}';
    return client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 15));
  }

  Future<Map<String, dynamic>> snapshot(String invoiceId) async {
    final respons = await _kirimHttp(http.Request('GET', _endpoint(invoiceId)));
    if (respons.statusCode != 200) {
      throw StateError(
        'Snapshot pembayaran gagal (HTTP ${respons.statusCode}).',
      );
    }
    final body = jsonDecode(respons.body) as Map;
    return (body['data'] as Map).cast<String, dynamic>();
  }

  String _kunci(String invoiceId) {
    final identitas = utf8.encode(jsonEncode([api.toString(), uid, invoiceId]));
    return base64UrlEncode(const DartSha256().hashSync(identitas).bytes);
  }

  String _kunciSuratJalan(String suratJalanId) {
    final identitas = utf8.encode(
      jsonEncode(['sj-terima', api.toString(), uid, suratJalanId]),
    );
    return base64UrlEncode(const DartSha256().hashSync(identitas).bytes);
  }

  bool suratJalanTertunda(String suratJalanId) =>
      box.containsKey(_kunciSuratJalan(suratJalanId));

  Future<Map<String, dynamic>> snapshotSuratJalan(String suratJalanId) async {
    final respons = await _kirimHttp(
      http.Request('GET', _endpointSuratJalan(suratJalanId)),
    );
    if (respons.statusCode != 200) {
      throw StateError(
        'Snapshot surat jalan gagal (HTTP ${respons.statusCode}).',
      );
    }
    final body = jsonDecode(respons.body) as Map;
    return (body['data'] as Map).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> konfirmasiSuratJalan({
    required String suratJalanId,
    required String namaPenerima,
    required String buktiFotoPath,
    required String tanggal,
    bool isCodPaid = false,
  }) async {
    if (suratJalanId.trim().isEmpty ||
        namaPenerima.trim().isEmpty ||
        buktiFotoPath.trim().isEmpty) {
      throw ArgumentError(
        'ID surat jalan, nama penerima, dan bukti foto wajib diisi.',
      );
    }
    final kunci = _kunciSuratJalan(suratJalanId);
    if (!_aktif.add(kunci)) {
      throw StateError('Konfirmasi surat jalan sedang diproses.');
    }
    try {
      final actionId = 'SJ-TERIMA-$suratJalanId';
      final isi = {
        'requestId': actionId,
        'namaPenerima': namaPenerima.trim(),
        'buktiFotoPath': buktiFotoPath.trim(),
        'tanggal': tanggal,
        'isCodPaid': isCodPaid,
      };
      var tertunda = (box.get(kunci) as Map?)?.cast<String, dynamic>();
      if (tertunda == null) {
        tertunda = {...isi, 'actionId': actionId};
        await box.put(kunci, tertunda);
      } else if (tertunda['namaPenerima'] != isi['namaPenerima'] ||
          tertunda['isCodPaid'] != isi['isCodPaid']) {
        throw StateError(
          'Selesaikan konfirmasi surat jalan tertunda dengan rincian awal.',
        );
      }
      final sudahDiterima = tertunda['hasil'] as Map?;
      if (sudahDiterima != null) return sudahDiterima.cast<String, dynamic>();
      await box.flush();

      final request = http.Request('POST', _endpointSuratJalan(suratJalanId))
        ..headers['content-type'] = 'application/json'
        ..body = jsonEncode(isi);
      final response = await _kirimHttp(request);
      final body = jsonDecode(response.body) as Map;
      if (response.statusCode != 200) {
        if ([400, 403, 404, 409].contains(response.statusCode) &&
            body['success'] == false &&
            body['error'] is String) {
          await box.delete(kunci);
        }
        throw StateError(
          'Konfirmasi surat jalan staging ditolak (HTTP ${response.statusCode}).',
        );
      }
      final hasil = (body['data'] as Map).cast<String, dynamic>();
      if (body['success'] != true || hasil['actionId'] != actionId) {
        throw const FormatException(
          'Respons konfirmasi surat jalan staging tidak valid.',
        );
      }
      await box.put(kunci, {...tertunda, 'hasil': hasil});
      await box.flush();
      return hasil;
    } finally {
      _aktif.remove(kunci);
    }
  }

  Future<void> akuiSuratJalan({required String suratJalanId}) async {
    final kunci = _kunciSuratJalan(suratJalanId);
    if (!_aktif.add(kunci)) {
      throw StateError('Konfirmasi surat jalan sedang diproses.');
    }
    try {
      await box.delete(kunci);
      await box.flush();
    } finally {
      _aktif.remove(kunci);
    }
  }

  bool codTertunda(String invoiceId) =>
      (box.get(_kunci(invoiceId)) as Map?)?['cod'] == true;

  bool adaTertunda(String invoiceId) => box.containsKey(_kunci(invoiceId));

  String? paymentIdTerkonfirmasi(String invoiceId) {
    final row = box.get(_kunci(invoiceId)) as Map?;
    return (row?['hasil'] as Map?)?['id'] as String?;
  }

  Future<Map<String, dynamic>> lanjutkan(String invoiceId) async {
    final tertunda = box.get(_kunci(invoiceId)) as Map?;
    if (tertunda == null) throw StateError('Tidak ada pembayaran tertunda.');
    return kirim(
      invoiceId: invoiceId,
      nominal: (tertunda['nominal'] as num).toDouble(),
      tanggal: tertunda['tanggal'] as String,
      rekening: tertunda['rekening'] as String,
      cod: tertunda['cod'] == true,
      refund: tertunda['refund'] == true,
      mutasiBankId: tertunda['mutasiBankId'] as String?,
      otorisasiOwner: tertunda['otorisasiOwner'] == true,
      alasanOtorisasi: tertunda['alasanOtorisasi'] as String?,
      buktiTransferUrl: tertunda['buktiTransferUrl'] as String?,
      buktiTransferName: tertunda['buktiTransferName'] as String?,
    );
  }

  Future<Map<String, dynamic>> kirim({
    required String invoiceId,
    required double nominal,
    required String tanggal,
    required String rekening,
    bool cod = false,
    bool refund = false,
    String? mutasiBankId,
    bool otorisasiOwner = false,
    String? alasanOtorisasi,
    String? buktiTransferUrl,
    String? buktiTransferName,
  }) async {
    if (invoiceId.trim().isEmpty || !nominal.isFinite || nominal <= 0) {
      throw ArgumentError('Invoice dan nominal pembayaran wajib valid.');
    }
    final kunci = _kunci(invoiceId);
    if (!_aktif.add(kunci)) throw StateError('Pembayaran sedang diproses.');
    try {
      final isi = {
        'nominal': nominal,
        'tanggal': tanggal,
        'rekening': rekening,
        if (cod) 'cod': true,
        if (refund) 'refund': true,
        'mutasiBankId': ?mutasiBankId,
        if (otorisasiOwner) 'otorisasiOwner': true,
        if (alasanOtorisasi != null && alasanOtorisasi.trim().isNotEmpty)
          'alasanOtorisasi': alasanOtorisasi.trim(),
        if (buktiTransferUrl != null && buktiTransferUrl.trim().isNotEmpty)
          'buktiTransferUrl': buktiTransferUrl.trim(),
        if (buktiTransferName != null && buktiTransferName.trim().isNotEmpty)
          'buktiTransferName': buktiTransferName.trim(),
      };
      var tertunda = (box.get(kunci) as Map?)?.cast<String, dynamic>();
      if (tertunda == null) {
        final acak = Random.secure();
        final requestId = base64UrlEncode(
          List.generate(18, (_) => acak.nextInt(256)),
        );
        tertunda = {...isi, 'requestId': requestId};
        await box.put(kunci, tertunda);
      } else if ((tertunda['cod'] == true) != cod ||
          (tertunda['refund'] == true) != refund ||
          (tertunda['otorisasiOwner'] == true) != otorisasiOwner ||
          tertunda['alasanOtorisasi'] != isi['alasanOtorisasi'] ||
          tertunda['mutasiBankId'] != mutasiBankId ||
          isi.entries.any((entri) => tertunda![entri.key] != entri.value)) {
        throw StateError(
          'Selesaikan pembayaran yang tertunda dengan rincian awal.',
        );
      }
      final sudahDiterima = tertunda['hasil'] as Map?;
      if (sudahDiterima != null) return sudahDiterima.cast<String, dynamic>();
      await box.flush();

      final request = http.Request('POST', _endpoint(invoiceId))
        ..headers['content-type'] = 'application/json'
        ..body = jsonEncode({...isi, 'requestId': tertunda['requestId']});
      final response = await _kirimHttp(request);
      final body = jsonDecode(response.body) as Map;
      if (response.statusCode != 200) {
        if ([400, 403, 404, 409].contains(response.statusCode) &&
            body['success'] == false &&
            body['error'] is String) {
          await box.delete(kunci);
        }
        throw StateError(
          'Pembayaran VPS ditolak (HTTP ${response.statusCode}).',
        );
      }
      final hasil = (body['data'] as Map).cast<String, dynamic>();
      if (body['success'] != true ||
          hasil['invoiceId'] != invoiceId ||
          hasil['id'] is! String ||
          hasil['sisa'] is! num ||
          hasil['slot'] is! int) {
        throw const FormatException('Respons pembayaran staging tidak valid.');
      }
      await box.put(kunci, {...tertunda, 'hasil': hasil});
      await box.flush();
      return hasil;
    } finally {
      _aktif.remove(kunci);
    }
  }

  Future<void> akui({
    required String invoiceId,
    required String paymentId,
  }) async {
    final kunci = _kunci(invoiceId);
    if (!_aktif.add(kunci)) throw StateError('Pembayaran sedang diproses.');
    try {
      final tersimpan = box.get(kunci) as Map?;
      final hasil = tersimpan?['hasil'] as Map?;
      if (hasil?['id'] != paymentId) {
        throw StateError('ID pembayaran belum dikonfirmasi.');
      }
      await box.delete(kunci);
    } finally {
      _aktif.remove(kunci);
    }
  }
}
