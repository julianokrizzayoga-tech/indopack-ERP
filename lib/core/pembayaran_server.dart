import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;

import 'antrean_pembayaran_staging.dart';
import 'indopack_repository.dart';
import 'payment_methods.dart';
import 'pembayaran_vps_staging.dart';

final http.Client _pembayaranHttpClient = http.Client();

/// Pasang jalur atomik VPS setelah identitas staf terautentikasi.
void pasangPembayaranServer(
  IndopackRepository repo, {
  required Box<dynamic> box,
  required String uid,
  required Future<String> Function() token,
  required Future<void> Function() simpanLokal,
  required Iterable<PaymentMethod> rekening,
  Uri? api,
  http.Client? client,
}) {
  if (uid.trim().isEmpty) {
    throw ArgumentError('Identitas staf diperlukan untuk pembayaran VPS.');
  }

  repo.pembayaranStaging = PembayaranVpsStaging(
    AntreanPembayaranStaging(
      box: box,
      api: api ?? Uri.parse('https://indopacklestari.com/api'),
      uid: uid.trim(),
      token: token,
      client: client ?? _pembayaranHttpClient,
    ),
    simpanLokal,
    rekeningStaging: rekening,
    stagingDeliveryEnabled: false,
  );
}
