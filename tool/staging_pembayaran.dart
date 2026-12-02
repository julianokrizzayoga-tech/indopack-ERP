import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:gudangku/core/antrean_pembayaran_staging.dart';
import 'package:gudangku/core/auth_manager.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/pembayaran_vps_staging.dart';
import 'package:gudangku/ui/app.dart';
import 'package:http/http.dart' as http;

const portPembayaranStaging = int.fromEnvironment(
  'INDOPACK_STAGING_PAYMENT_PORT',
);

Future<void> hubungkanPembayaranStaging(Gk app) async {
  const email = String.fromEnvironment('INDOPACK_STAGING_DEMO_EMAIL');
  const password = String.fromEnvironment('INDOPACK_STAGING_DEMO_PASSWORD');
  if (!email.endsWith('@staging.invalid') || password.isEmpty) {
    throw StateError(
      'Gunakan akun sintetis Auth Emulator dengan domain staging.invalid.',
    );
  }
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final host = android ? '10.0.2.2' : '127.0.0.1';
  final firebase = await Firebase.initializeApp(
    name: 'indopack-staging-payment',
    options: FirebaseOptions(
      projectId: 'demo-indopack-staging',
      apiKey: 'demo-indopack-staging-api-key',
      appId: '1:1234567890:${android ? 'android' : 'web'}:abcdef1234567890',
      messagingSenderId: '1234567890',
    ),
  );
  final auth = FirebaseAuth.instanceFor(app: firebase);
  await auth.useAuthEmulator(host, 19099);
  final user = (await auth.signInWithEmailAndPassword(
    email: email,
    password: password,
  )).user!;
  final api = Uri.http('$host:$portPembayaranStaging', '/api');
  final client = http.Client();
  Future<String> token() async {
    if (auth.currentUser?.uid != user.uid) {
      throw StateError('Sesi staging telah berubah.');
    }
    return (await user.getIdToken())!;
  }

  Future<dynamic> muat(String endpoint) async {
    final request = http.Request('GET', api.replace(path: '/api/$endpoint'))
      ..followRedirects = false
      ..headers['authorization'] = 'Bearer ${await token()}';
    final response = await client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw StateError(
        'Staging $endpoint gagal (HTTP ${response.statusCode}).',
      );
    }
    return (jsonDecode(response.body) as Map)['data'];
  }

  final me = await muat('me') as Map;
  final role = me['role'];
  await app.initUntukTes(
    'indopack-staging-${portPembayaranStaging}_${user.uid}',
  );
  app.role = role == 'operator' ? UserRole.OPERATOR : UserRole.SUPER_ADMIN;
  FirebaseAuthManager.testEmailOverride = role == 'owner'
      ? FirebaseAuthManager.ownerEmails.first
      : email;
  final antrean = AntreanPembayaranStaging(
    box: app.local.box,
    api: api,
    uid: user.uid,
    token: token,
    client: client,
  );
  app.repo.pembayaranStaging = PembayaranVpsStaging(antrean, () async {
    await app.local.flush();
    await app.local.box.flush();
  });
  if (role == 'operator') return;

  final rekeningStaging = [
    for (final raw in await muat('transactions/rekening-staging') as List)
      (raw as Map).cast<String, dynamic>(),
  ];
  await app.rekening.terapkanStaging(rekeningStaging);
  app.repo.pembayaranStaging?.aturRekeningStaging(app.rekening.all);

  for (final raw in await muat('invoices') as List) {
    final id = (raw as Map)['id'] as String;
    final paymentId = antrean.paymentIdTerkonfirmasi(id);
    if (paymentId != null &&
        app.db.store.payments.containsKey(paymentId) &&
        app.db.store.cashflowTransactions.containsKey('TRX-$paymentId')) {
      await antrean.akui(invoiceId: id, paymentId: paymentId);
    }
    if (antrean.adaTertunda(id) && app.db.store.invoices.containsKey(id)) {
      continue;
    }
    final snapshot = await antrean.snapshot(id);
    final header = (snapshot['invoice'] as Map).cast<String, dynamic>();
    app.db.store.invoices[id] = InvoiceEntity.fromFirestore(id, {
      ...header,
      'totalAkhir': header['totalAkhir'] ?? header['total'],
      'remainingAmount': header['remainingAmount'] ?? header['sisaTagihan'],
    });
    for (final raw in header['items'] as List? ?? const []) {
      final item = (raw as Map).cast<String, dynamic>();
      if (item['id'] case final String itemId) {
        app.db.store.invoiceItems[itemId] = InvoiceItemEntity.fromFirestore(
          itemId,
          {...item, 'invoiceId': id},
        );
      }
    }
    for (final raw in snapshot['barisBayar'] as List) {
      final record = (raw as Map).cast<String, dynamic>();
      final paymentId = record['id'] as String;
      app.db.store.payments[paymentId] = PaymentEntity.fromFirestore(
        paymentId,
        record,
      );
    }
    for (final raw in snapshot['barisKas'] as List) {
      final record = (raw as Map).cast<String, dynamic>();
      final idKas = record['id'] as String;
      app.db.store.cashflowTransactions[idKas] =
          CashflowTransactionEntity.fromFirestore(idKas, record);
    }
  }
  for (final raw in await muat('surat-jalan') as List) {
    final record = (raw as Map).cast<String, dynamic>();
    final id = record['id'] as String;
    if (record['status'] == 'DITERIMA' ||
        app.db.store.suratJalans[id]?.status != 'DITERIMA') {
      app.db.store.suratJalans[id] = SuratJalanEntity.fromFirestore(id, record);
    }
  }
  await app.local.flush();
}
