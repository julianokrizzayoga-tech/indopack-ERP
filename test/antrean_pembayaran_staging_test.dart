import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/antrean_pembayaran_staging.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/indopack_repository.dart';
import 'package:gudangku/core/helpers.dart';
import 'package:gudangku/core/mutasi_bayar.dart';
import 'package:gudangku/core/payment_methods.dart';
import 'package:gudangku/core/pembayaran_vps_staging.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final env = kIsWeb ? const <String, String>{} : Platform.environment;
  test(
    'dua worker staging memakai satu commit setelah respons hilang',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'indopack-live-payment-',
      );
      Hive.init(dir.path);
      var box = await Hive.openBox<dynamic>('antrean-live');
      final network = http.Client();
      addTearDown(() async {
        network.close();
        await Hive.close();
        await dir.delete(recursive: true);
      });
      final a = Uri.parse(env['INDOPACK_STAGING_API_A']!);
      final b = Uri.parse(env['INDOPACK_STAGING_API_B']!);
      final token = env['INDOPACK_STAGING_AUTH_TOKEN']!;
      var panggilan = 0;
      final requestIds = <String>[];
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          return network.get(
            request.url.replace(host: b.host, port: b.port),
            headers: request.headers,
          );
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        requestIds.add(body['requestId'] as String);
        final host = panggilan == 0 ? a : b;
        final target = request.url.replace(host: host.host, port: host.port);
        final result = await network.post(
          target,
          headers: request.headers,
          body: request.body,
        );
        expect(result.statusCode, 200, reason: result.body);
        if (++panggilan == 1) {
          throw http.ClientException('respons commit sengaja dibuang');
        }
        return result;
      });

      AntreanPembayaranStaging antrean() => AntreanPembayaranStaging(
        box: box,
        api: a,
        uid: 'admin-uji',
        token: () async => token,
        client: client,
      );
      final db = AppDatabase();
      final repo = IndopackRepository(db);
      db.store.invoices['INV-LAMA'] = const InvoiceEntity(
        id: 'INV-LAMA',
        nomorInvoice: 'INV-LAMA',
        tanggal: '2026-11-18',
        customerId: 'C-UJI',
        statusPesanan: 'Dikirim',
        totalAkhir: 50000,
        remainingAmount: 30000,
      );
      db.store.invoices['INV-COD'] = const InvoiceEntity(
        id: 'INV-COD',
        nomorInvoice: 'INV-COD',
        tanggal: '2026-11-18',
        customerId: 'C-UJI',
        statusPesanan: 'Dikirim',
        totalAkhir: 40000,
        remainingAmount: 40000,
      );
      db.store.suratJalans['SJ-COD'] = const SuratJalanEntity(
        id: 'SJ-COD',
        nomorSuratJalan: 'SJ-COD',
        invoiceId: 'INV-COD',
        tanggal: '2026-11-18',
      );
      Future<void> bayarManual() => repo.recordInvoicePaymentWithProof(
        invoiceId: 'INV-LAMA',
        jumlah: 30000,
        tanggal: '2026-11-19',
        metode: 'Transfer Bank BCA',
        sumberDana: 'BCA',
        buktiPath: 'bukti-vps:${'a' * 64}',
      );
      repo.pembayaranStaging = PembayaranVpsStaging(antrean(), () async {});
      await expectLater(bayarManual(), throwsA(isA<http.ClientException>()));
      expect(db.store.cashflowTransactions, isEmpty);
      await box.close();
      box = await Hive.openBox<dynamic>('antrean-live');
      repo.pembayaranStaging = PembayaranVpsStaging(antrean(), () async {});
      await bayarManual();
      expect(db.store.invoices['INV-LAMA']!.remainingAmount, 0);
      expect(
        db.store.payments.values.where((p) => p.invoiceId == 'INV-LAMA'),
        hasLength(2),
      );
      expect(db.store.cashflowTransactions, hasLength(1));
      expect(db.log.upsert['cashflowTransactions'], isNull);
      expect(requestIds, hasLength(2));
      expect(requestIds.toSet(), hasLength(1));
      Future<void> bayarCod() => repo.confirmDeliveryReceipt(
        suratJalanId: 'SJ-COD',
        namaPenerima: 'Penerima Demo',
        buktiFotoPath: 'bukti-cod-uji',
        isCodPaid: true,
      );
      await bayarCod();
      await bayarCod();
      expect(db.store.invoices['INV-COD']!.remainingAmount, 0);
      expect(db.store.suratJalans['SJ-COD']!.status, 'DITERIMA');
      expect(db.store.cashflowTransactions, hasLength(2));
      expect(requestIds, hasLength(3));
      await repo.recordInvoiceRefund(
        invoiceId: 'INV-COD',
        jumlah: 5000,
        tanggal: '2026-11-19',
        metode: 'Tunai',
      );
      expect(db.store.invoices['INV-COD']!.remainingAmount, 5000);
      expect(
        db.store.cashflowTransactions.values.where(
          (kas) => kas.tipe == 'KELUAR',
        ),
        hasLength(1),
      );
      final statement = ImporMutasiBank.parseCsv(
        'Tanggal;Keterangan;Jumlah;Nomor Referensi\n2026-11-19;Pelunasan demo;5000 CR;BCA-TEST-5000',
      );
      expect(statement.single.referensiBank, 'BCA-TEST-5000');
      expect(await repo.imporMutasiBank(statement, rekening: 'BCA'), 1);
      expect(
        await repo.imporMutasiBank(statement, rekening: 'BCA Operasional'),
        0,
      );
      final perangkatKedua = IndopackRepository()
        ..pembayaranStaging = PembayaranVpsStaging(antrean(), () async {});
      await perangkatKedua.imporMutasiBank(
        statement,
        rekening: 'BCA Andriansyah',
      );
      expect(
        perangkatKedua.db.bankMutations.single.id,
        db.bankMutations.single.id,
      );
      await repo.lunasiDariMutasi(
        db.bankMutations.single.id,
        invoiceId: 'INV-COD',
      );
      expect(db.bankMutations.single.isMatched, isTrue);
      expect(db.store.invoices['INV-COD']!.remainingAmount, 0);
      db.store.invoices['INV-REK'] = const InvoiceEntity(
        id: 'INV-REK',
        nomorInvoice: 'INV-REK',
        tanggal: '2026-11-18',
        customerId: 'C-UJI',
        statusPesanan: 'Dikirim',
        totalAkhir: 5000,
        remainingAmount: 5000,
      );
      expect(
        await repo.imporMutasiBank(
          statement,
          rekening: 'CIMB Operasional',
          rekeningId: 'cimb-uji',
        ),
        1,
      );
      expect(
        await repo.imporMutasiBank(
          statement,
          rekening: 'CIMB Baru',
          rekeningId: 'cimb-uji',
        ),
        0,
      );
      final mutasiCimb = db.bankMutations.singleWhere(
        (m) => m.id.startsWith('BM-REK-'),
      );
      await repo.lunasiDariMutasi(mutasiCimb.id, invoiceId: 'INV-REK');
      expect(db.store.invoices['INV-REK']!.remainingAmount, 0);
      expect(
        db.store.cashflowTransactions.values
            .singleWhere((t) => t.invoiceId == 'INV-REK')
            .sumberDana,
        'CIMB Operasional',
      );
      expect(box.isEmpty, isTrue);
    },
    skip: !env.containsKey('INDOPACK_STAGING_API_A'),
  );

  test(
    'respons hilang setelah commit, restart memakai requestId yang sama',
    () async {
      final dir = kIsWeb
          ? null
          : await Directory.systemTemp.createTemp('indopack-payment-');
      if (dir != null) Hive.init(dir.path);
      final boxName =
          'antrean-pembayaran-${DateTime.now().microsecondsSinceEpoch}';
      var box = await Hive.openBox<dynamic>(boxName);
      addTearDown(() async {
        await Hive.close();
        if (dir == null) {
          await Hive.deleteBoxFromDisk(boxName);
        } else {
          await dir.delete(recursive: true);
        }
      });

      final commitServer = <String>{};
      final invoiceId = 'INV/${List.filled(140, 'x').join()}';
      var panggilan = 0;
      final client = MockClient((request) async {
        expect(
          request.url.path,
          '/api/invoices/${Uri.encodeComponent(invoiceId)}/pembayaran-atomik',
        );
        expect(request.headers['authorization'], 'Bearer token-uji');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final id = body['requestId'] as String;
        expect(box.values.single['requestId'], id);
        commitServer.add(id);
        if (++panggilan == 1) throw http.ClientException('respons terputus');
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'id': 'PAY-1',
              'invoiceId': invoiceId,
              'sisa': 0,
              'slot': 2,
            },
          }),
          200,
        );
      });

      AntreanPembayaranStaging antrean() => AntreanPembayaranStaging(
        box: box,
        api: Uri.parse('http://127.0.0.1:3001/api'),
        uid: List.filled(128, 'a').join(),
        token: () async => 'token-uji',
        client: client,
      );

      Future<Map<String, dynamic>> bayar(
        AntreanPembayaranStaging a, [
        double nominal = 30000,
      ]) => a.kirim(
        invoiceId: invoiceId,
        nominal: nominal,
        tanggal: '2026-11-19',
        rekening: '1102 Bank BCA',
      );

      await expectLater(bayar(antrean()), throwsA(isA<http.ClientException>()));
      await box.close();
      box = await Hive.openBox<dynamic>(boxName);
      final mulaiUlang = antrean();
      await expectLater(bayar(mulaiUlang, 20000), throwsStateError);
      final hasil = await mulaiUlang.lanjutkan(invoiceId);
      expect(hasil['slot'], 2);
      expect(commitServer, hasLength(1));
      expect(await bayar(mulaiUlang), hasil);
      expect(panggilan, 2);
      await mulaiUlang.akui(invoiceId: invoiceId, paymentId: 'PAY-1');
      expect(box.isEmpty, isTrue);
    },
  );

  test(
    'identitas rekening staging: dua perangkat memakai ID permanen sama, alias berubah tetap 1 mutasi/pembayaran, referensi sama lintas rekening terpisah, mutasi historis ambigu tidak diubah',
    () async {
      final dir = kIsWeb
          ? null
          : await Directory.systemTemp.createTemp('indopack-rekening-staging-');
      if (dir != null) Hive.init(dir.path);
      final boxApk = await Hive.openBox<dynamic>(
        'rek-apk-${DateTime.now().microsecondsSinceEpoch}',
      );
      final boxWeb = await Hive.openBox<dynamic>(
        'rek-web-${DateTime.now().microsecondsSinceEpoch}',
      );
      final boxAntrean = await Hive.openBox<dynamic>(
        'antrean-rek-${DateTime.now().microsecondsSinceEpoch}',
      );
      addTearDown(() async {
        await Hive.close();
        if (dir != null) await dir.delete(recursive: true);
      });

      final fixtureStaging = const [
        PaymentMethod(
          id: 'bca_default',
          nama: 'BCA Operasional',
          jenis: 'BANK',
          nomorRekening: '1234567890',
          alias: ['BCA Andriansyah', 'BCA Operasional'],
        ),
        PaymentMethod(
          id: 'cimb_staging',
          nama: 'CIMB Operasional',
          jenis: 'BANK',
          nomorRekening: '55667788',
          alias: ['CIMB Operasional'],
        ),
      ]
          .map((m) => m.toMap())
          .toList();
      final storeApk = PaymentMethodStore(boxApk);
      final storeWeb = PaymentMethodStore(boxWeb);
      await storeApk.terapkanStaging(fixtureStaging);
      await storeWeb.terapkanStaging(fixtureStaging);

      expect(
        storeApk.all.map((m) => m.id).toList(),
        storeWeb.all.map((m) => m.id).toList(),
      );
      expect(storeApk.cari('BCA Andriansyah')?.id, 'bca_default');
      expect(storeWeb.cari('BCA Operasional')?.id, 'bca_default');

      // Dua perangkat membuat rekening baru yang sama dengan timestamp berbeda -> ID permanen identik.
      final dariApk = await storeApk.simpanRekening(
        const PaymentMethod(
          id: 'PM-1700000001000',
          nama: 'Bank Permata Staging',
          jenis: 'BANK',
          nomorRekening: '99887766',
        ),
      );
      final dariWeb = await storeWeb.simpanRekening(
        const PaymentMethod(
          id: 'PM-1700000999000',
          nama: 'Bank Permata Staging',
          jenis: 'BANK',
          nomorRekening: '99887766',
        ),
      );
      expect(dariApk.id, 'rek_bank_99887766');
      expect(dariWeb.id, dariApk.id);

      // Siapkan mock staging server idempoten untuk membuktikan mutasi lintas rekening & alias berubah.
      final pembayaranServer = <String, Map<String, dynamic>>{};
      final kasServer = <String, Map<String, dynamic>>{};
      final sisaInvoice = <String, double>{
        'INV-BCA-1': 5000,
        'INV-CIMB-1': 5000,
      };
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final invId = Uri.decodeComponent(request.url.pathSegments[2]);
          final mutId = body['mutasiBankId'] as String;
          final rek = body['rekening'] as String;
          final payId = 'PAY-MOCK-$mutId';
          if (!pembayaranServer.containsKey(payId)) {
            final nominal = (body['nominal'] as num).toDouble();
            sisaInvoice[invId] = (sisaInvoice[invId]! - nominal).clamp(0, 1e12);
            pembayaranServer[payId] = {
              'id': payId,
              'invoiceId': invId,
              'tanggal': body['tanggal'],
              'jumlah': nominal,
              'metode': rek,
              'mutasiBankId': mutId,
            };
            kasServer['TRX-$payId'] = {
              'id': 'TRX-$payId',
              'invoiceId': invId,
              'tanggal': body['tanggal'],
              'nominal': nominal,
              'tipe': 'MASUK',
              'kategori': 'Pembayaran Invoice',
              'rekening': rek,
              'sumberDana': rek.startsWith('Bank: ') ? rek.substring(6) : rek,
              'referensiTransaksi': 'MUTASI-$mutId',
            };
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'id': payId,
                'invoiceId': invId,
                'sisa': sisaInvoice[invId],
                'slot': 1,
              },
            }),
            200,
          );
        }
        final invId = Uri.decodeComponent(request.url.pathSegments[2]);
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'invoice': {
                'id': invId,
                'remainingAmount': sisaInvoice[invId],
              },
              'barisBayar': pembayaranServer.values
                  .where((p) => p['invoiceId'] == invId)
                  .toList(),
              'barisKas': kasServer.values
                  .where((k) => k['invoiceId'] == invId)
                  .toList(),
            },
          }),
          200,
        );
      });

      final db = AppDatabase();
      final repo = IndopackRepository(db);
      final antrean = AntreanPembayaranStaging(
        box: boxAntrean,
        api: Uri.parse('http://127.0.0.1:3001/api'),
        uid: 'admin-uji',
        token: () async => 'token-uji',
        client: client,
      );
      final staging = PembayaranVpsStaging(
        antrean,
        () async {},
        rekeningStaging: storeApk.all,
      );
      repo.pembayaranStaging = staging;

      db.store.invoices['INV-BCA-1'] = const InvoiceEntity(
        id: 'INV-BCA-1',
        nomorInvoice: 'INV-BCA-1',
        tanggal: '2026-11-19',
        customerId: 'C-1',
        statusPesanan: 'Dikirim',
        totalAkhir: 5000,
        remainingAmount: 5000,
      );
      db.store.invoices['INV-CIMB-1'] = const InvoiceEntity(
        id: 'INV-CIMB-1',
        nomorInvoice: 'INV-CIMB-1',
        tanggal: '2026-11-19',
        customerId: 'C-1',
        statusPesanan: 'Dikirim',
        totalAkhir: 5000,
        remainingAmount: 5000,
      );

      // Mutasi historis ambigu tanpa referensi tidak boleh diganti ID-nya secara otomatis.
      const mutasiHistoris = BankMutationEntity(
        id: 'BM-1700000000-0',
        tanggal: '2026-11-10',
        nominal: 5000,
        keterangan: '[MASUK] Transfer tanpa referensi',
        rekening: 'CIMB Lama',
      );
      db.bankMutations.add(mutasiHistoris);

      final statement = ImporMutasiBank.parseCsv(
        'Tanggal;Keterangan;Jumlah;Nomor Referensi\n2026-11-19;Pelunasan demo;5000 CR;REF-SAMA-01',
      );

      // 1) Impor pertama di CIMB Operasional -> dapat ID BM-REK berbasis ID permanen cimb_staging.
      expect(
        await repo.imporMutasiBank(statement, rekening: 'CIMB Operasional'),
        1,
      );
      final mutasiCimb = db.bankMutations.singleWhere(
        (m) => m.id.startsWith('BM-REK-'),
      );
      await repo.lunasiDariMutasi(mutasiCimb.id, invoiceId: 'INV-CIMB-1');
      expect(db.store.invoices['INV-CIMB-1']!.remainingAmount, 0);

      // 2) Ubah alias tampilan CIMB Operasional -> CIMB Niaga Baru: ID permanen cimb_staging tetap sama.
      final cimbBaru = staging.daftarAtauUbahRekening(
        staging.cariRekening('cimb_staging')!.copyWith(nama: 'CIMB Niaga Baru'),
      );
      expect(cimbBaru.id, 'cimb_staging');
      expect(cimbBaru.alias, contains('CIMB Operasional'));
      expect(cimbBaru.alias, contains('CIMB Niaga Baru'));

      // 3) Impor ulang file yang sama memakai nama alias baru (tanpa mengirim rekeningId) -> tetap 0 baru & 1 pembayaran.
      expect(
        await repo.imporMutasiBank(statement, rekening: 'CIMB Niaga Baru'),
        0,
      );
      expect(
        db.bankMutations.where((m) => m.id.startsWith('BM-REK-')),
        hasLength(1),
      );
      expect(
        pembayaranServer.values.where((p) => p['invoiceId'] == 'INV-CIMB-1'),
        hasLength(1),
      );

      // 4) Referensi yang sama (REF-SAMA-01) tetap bisa diposting ke rekening berbeda (BCA lama).
      expect(
        await repo.imporMutasiBank(statement, rekening: 'BCA Andriansyah'),
        1,
      );
      final mutasiBca = db.bankMutations.singleWhere(
        (m) => m.id.startsWith('BM-BCA-'),
      );
      await repo.lunasiDariMutasi(mutasiBca.id, invoiceId: 'INV-BCA-1');
      expect(db.store.invoices['INV-BCA-1']!.remainingAmount, 0);
      expect(
        db.store.cashflowTransactions.values
            .singleWhere((t) => t.invoiceId == 'INV-BCA-1')
            .sumberDana,
        '1102 Bank BCA',
      );
      expect(
        db.store.cashflowTransactions.values
            .singleWhere((t) => t.invoiceId == 'INV-CIMB-1')
            .sumberDana,
        'CIMB Operasional',
      );

      // 5) Mutasi historis ambigu tetap tidak tersentuh.
      expect(
        db.bankMutations.any((m) => m.id == 'BM-1700000000-0'),
        isTrue,
      );
    },
  );

  test(
    'tanda terima surat jalan COD: respons hilang setelah commit, restart klien tetap pulih tanpa kas ganda',
    () async {
      final dir = kIsWeb
          ? null
          : await Directory.systemTemp.createTemp('indopack-sj-staging-');
      if (dir != null) Hive.init(dir.path);
      final boxName =
          'antrean-sj-${DateTime.now().microsecondsSinceEpoch}';
      var box = await Hive.openBox<dynamic>(boxName);
      addTearDown(() async {
        await Hive.close();
        if (dir == null) {
          await Hive.deleteBoxFromDisk(boxName);
        } else {
          await dir.delete(recursive: true);
        }
      });

      var postCount = 0;
      var committed = false;
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          expect(request.url.path, '/api/surat-jalan/SJ-RETRY/terima-staging');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['requestId'], 'SJ-TERIMA-SJ-RETRY');
          committed = true;
          if (++postCount == 1) {
            throw http.ClientException('respons konfirmasi SJ hilang');
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'actionId': 'SJ-TERIMA-SJ-RETRY',
                'paymentId': 'PAY-VPS-SJ-RETRY',
                'idempotent': true,
              },
            }),
            200,
          );
        }
        expect(request.url.path, '/api/surat-jalan/SJ-RETRY/terima-staging');
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'suratJalan': {
                'id': 'SJ-RETRY',
                'nomorSuratJalan': 'SJ-RETRY',
                'invoiceId': 'INV-SJ-RETRY',
                'tanggal': '2026-11-19',
                'status': committed ? 'DITERIMA' : 'TERKIRIM',
                'namaPenerima': 'Penerima Retry',
                'buktiFotoPath': 'dummy/bukti-retry.jpg',
              },
              'invoice': {
                'id': 'INV-SJ-RETRY',
                'remainingAmount': 0,
                'statusPesanan': 'Lunas',
              },
              'barisBayar': [
                {
                  'id': 'PAY-VPS-SJ-RETRY',
                  'invoiceId': 'INV-SJ-RETRY',
                  'tanggal': '2026-11-19',
                  'jumlah': 45000,
                  'metode': 'Cash on Delivery (COD)',
                },
              ],
              'barisKas': [
                {
                  'id': 'TRX-PAY-VPS-SJ-RETRY',
                  'invoiceId': 'INV-SJ-RETRY',
                  'tanggal': '2026-11-19',
                  'nominal': 45000,
                  'tipe': 'MASUK',
                  'kategori': 'Pembayaran Invoice',
                  'sumberDana': '1101 Kas Tunai',
                },
              ],
            },
          }),
          200,
        );
      });

      AntreanPembayaranStaging buatAntrean() => AntreanPembayaranStaging(
        box: box,
        api: Uri.parse('http://127.0.0.1:3001/api'),
        uid: 'admin-sj',
        token: () async => 'token-uji',
        client: client,
      );

      final db = AppDatabase();
      final repo = IndopackRepository(db);
      db.store.invoices['INV-SJ-RETRY'] = const InvoiceEntity(
        id: 'INV-SJ-RETRY',
        nomorInvoice: 'INV-SJ-RETRY',
        tanggal: '2026-11-19',
        customerId: 'C-1',
        statusPesanan: 'Dikirim',
        totalAkhir: 45000,
        remainingAmount: 45000,
      );
      db.store.suratJalans['SJ-RETRY'] = const SuratJalanEntity(
        id: 'SJ-RETRY',
        nomorSuratJalan: 'SJ-RETRY',
        invoiceId: 'INV-SJ-RETRY',
        tanggal: '2026-11-19',
      );
      repo.pembayaranStaging = PembayaranVpsStaging(buatAntrean(), () async {});

      // Panggilan pertama: server commit, respons hilang -> belum diterapkan ke db lokal, antrean masih ada.
      await expectLater(
        repo.confirmDeliveryReceipt(
          suratJalanId: 'SJ-RETRY',
          namaPenerima: 'Penerima Retry',
          buktiFotoPath: 'dummy/bukti-retry.jpg',
          isCodPaid: true,
        ),
        throwsA(isA<http.ClientException>()),
      );
      expect(db.store.suratJalans['SJ-RETRY']!.status, isNot('DITERIMA'));
      expect(box.isNotEmpty, isTrue);

      // Restart Hive, kirim ulang dengan rincian sama -> pulih idempoten, 1 kas, antrean bersih.
      await box.close();
      box = await Hive.openBox<dynamic>(boxName);
      repo.pembayaranStaging = PembayaranVpsStaging(buatAntrean(), () async {});
      await repo.confirmDeliveryReceipt(
        suratJalanId: 'SJ-RETRY',
        namaPenerima: 'Penerima Retry',
        buktiFotoPath: 'dummy/bukti-retry.jpg',
        isCodPaid: true,
      );
      expect(postCount, 2);
      expect(db.store.suratJalans['SJ-RETRY']!.status, 'DITERIMA');
      expect(db.store.invoices['INV-SJ-RETRY']!.remainingAmount, 0);
      expect(db.store.payments, hasLength(1));
      expect(db.store.cashflowTransactions, hasLength(1));
      expect(box.isEmpty, isTrue);
    },
  );
}
