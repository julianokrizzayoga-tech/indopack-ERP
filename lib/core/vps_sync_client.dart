// Sinkronisasi langsung ke Backend VPS Tunggal (https://indopacklestari.com/api)
// Menggunakan Firebase ID Token staf untuk autentikasi & PostgreSQL Multi-Worker di VPS.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;

class VpsSyncClient {
  static const String baseUrl = 'https://indopacklestari.com/api';
  static bool enabled = true;

  static bool get ready =>
      enabled &&
      Firebase.apps.isNotEmpty &&
      FirebaseAuth.instance.currentUser != null;

  static Future<Map<String, String>> _headers() async {
    String? token;
    if (Firebase.apps.isNotEmpty) {
      token = await FirebaseAuth.instance.currentUser?.getIdToken();
    }
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static const _baseBukti = String.fromEnvironment(
    'INDOPACK_BUKTI_VPS_URL',
    defaultValue: baseUrl,
  );
  static const stagingRoutesEnabled = bool.fromEnvironment(
    'INDOPACK_ATOMIC_PAYMENT_STAGING',
    defaultValue: false,
  );
  static const requirePostgres = bool.fromEnvironment(
    'INDOPACK_REQUIRE_POSTGRES',
    defaultValue: true,
  );
  static const _prefixBukti = 'bukti-vps:';

  /// Hook uji untuk mensimulasikan POST `/transactions/batch-struk-staging` dua worker / retry.
  static Future<Map<String, dynamic>> Function(Map<String, dynamic> payload)?
  batchStrukRunner;
  static Future<List<Map<String, dynamic>>> Function(
    List<Map<String, dynamic>> items,
  )?
  rekeningStagingRunner;
  static Future<Map<String, dynamic>> Function(Map<String, dynamic> payload)?
  transferStagingRunner;
  static Future<Map<String, dynamic>> Function(Map<String, dynamic> payload)?
  pengeluaranSupplierRunner;

  static bool get _vpsSiap =>
      enabled &&
      Firebase.apps.isNotEmpty &&
      FirebaseAuth.instance.currentUser != null;

  static bool get _stagingSiap => _vpsSiap && stagingRoutesEnabled;

  static bool get atomicPaymentAktif => _vpsSiap;
  static bool get batchStrukAktif => batchStrukRunner != null || _stagingSiap;
  static bool get rekeningStagingAktif =>
      rekeningStagingRunner != null || _vpsSiap;
  static bool get transferStagingAktif =>
      transferStagingRunner != null || _stagingSiap;
  static bool get pengeluaranSupplierAktif =>
      pengeluaranSupplierRunner != null || _stagingSiap;

  static Future<Map<String, dynamic>> kirimBatchStrukKas(
    Map<String, dynamic> payload,
  ) async {
    final runner = batchStrukRunner;
    if (runner != null) return runner(payload);
    final res = await http
        .post(
          Uri.parse('$_baseBukti/transactions/batch-struk-staging'),
          headers: await _headers(),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 30));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError(
        'Batch struk ditolak VPS (HTTP ${res.statusCode}): ${res.body}',
      );
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<List<Map<String, dynamic>>> simpanRekeningStaging(
    List<Map<String, dynamic>> items,
  ) async {
    final runner = rekeningStagingRunner;
    if (runner != null) return runner(items);
    final mapped = [
      for (final m in items)
        if ((m['jenis']?.toString().toUpperCase() ?? '') != 'TUNAI' &&
            (m['id']?.toString() ?? '') != 'tunai_default')
          <String, dynamic>{
            'id': m['id']?.toString() ?? '',
            if (m['kodeAkun'] != null) 'kodeAkun': m['kodeAkun'],
            'nama': m['nama']?.toString() ?? '',
            'bank': m['bank']?.toString() ?? m['nama']?.toString() ?? 'Bank',
            'nomorRekening': m['nomorRekening']?.toString() ?? '',
            'atasNama': (m['atasNama']?.toString().trim().isNotEmpty ?? false)
                ? m['atasNama'].toString().trim()
                : 'PT IndoPack Lestari',
            'alias': (m['alias'] as List?) ?? const <String>[],
            'isPrimary': (m['utama'] == true) || (m['isPrimary'] == true),
            'utama': (m['utama'] == true) || (m['isPrimary'] == true),
            'aktif': m['aktif'] != false,
            if (m['jenis'] != null) 'jenis': m['jenis'],
            if (m['tipe'] != null) 'tipe': m['tipe'],
          },
    ];
    final res = await http
        .put(
          Uri.parse('$baseUrl/app-settings/bank_accounts'),
          headers: await _headers(),
          body: jsonEncode({'value': mapped}),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError(
        'Simpan rekening ditolak VPS (HTTP ${res.statusCode}): ${res.body}',
      );
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (body['data'] ?? body['items']) as List<dynamic>? ?? const [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  static Future<dynamic> fetchAppSetting(String key) async {
    final res = await http
        .get(Uri.parse('$baseUrl/app-settings/$key'), headers: await _headers())
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('VPS app-settings/$key HTTP ${res.statusCode}');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return body['data'];
  }

  static Future<void> saveAppSetting(String key, dynamic value) async {
    final res = await http
        .put(
          Uri.parse('$baseUrl/app-settings/$key'),
          headers: await _headers(),
          body: jsonEncode({'value': value}),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
        'Simpan app-settings/$key gagal (HTTP ${res.statusCode}): ${res.body}',
      );
    }
  }

  static Future<List<Map<String, dynamic>>> fetchMachines() =>
      fetchCollection('work-orders/machines');

  static Future<void> saveMachine(
    Map<String, dynamic> payload, {
    String? id,
  }) async {
    final headers = await _headers();
    final hasRemoteId = id != null && id.startsWith('MESIN-');
    final uri = Uri.parse(
      hasRemoteId
          ? '$baseUrl/work-orders/machines/$id'
          : '$baseUrl/work-orders/machines',
    );
    final res =
        await (hasRemoteId
                ? http.put(uri, headers: headers, body: jsonEncode(payload))
                : http.post(uri, headers: headers, body: jsonEncode(payload)))
            .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
        'Simpan mesin ditolak VPS (HTTP ${res.statusCode}): ${res.body}',
      );
    }
  }

  static Future<List<Map<String, dynamic>>> fetchSchedules() =>
      fetchCollection('work-orders/schedules');

  static Future<List<Map<String, dynamic>>> getCustomerScreens({
    String? customerId,
    String? customerName,
  }) async {
    if (!ready) return const [];
    try {
      final params = <String, String>{
        if ((customerId ?? '').trim().isNotEmpty)
          'customerId': customerId!.trim(),
        if ((customerName ?? '').trim().isNotEmpty)
          'customerName': customerName!.trim(),
      };
      final uri = Uri.parse('$baseUrl/screens')
          .replace(queryParameters: params.isEmpty ? null : params);
      final res = await http
          .get(uri, headers: await _headers())
          .timeout(const Duration(seconds: 6));
      if (res.statusCode < 200 || res.statusCode >= 300) return const [];
      final decoded = jsonDecode(res.body);
      final raw = decoded is Map ? decoded['data'] : null;
      if (raw is! List) return const [];
      return [
        for (final item in raw)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<Map<String, dynamic>> postAgentChat(String message) =>
      postRecord('agent/chat', {'message': message});

  static Future<Map<String, dynamic>> catatTransferRekeningStaging(
    Map<String, dynamic> payload,
  ) async {
    final runner = transferStagingRunner;
    if (runner != null) return runner(payload);
    final res = await http
        .post(
          Uri.parse('$_baseBukti/transactions/transfer-rekening-staging'),
          headers: await _headers(),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError(
        'Transfer rekening ditolak VPS (HTTP ${res.statusCode}): ${res.body}',
      );
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> catatPengeluaranSupplierStaging(
    Map<String, dynamic> payload,
  ) async {
    final runner = pengeluaranSupplierRunner;
    if (runner != null) return runner(payload);
    final res = await http
        .post(
          Uri.parse('$_baseBukti/transactions/pengeluaran-supplier-staging'),
          headers: await _headers(),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError(
        'Bayar supplier ditolak VPS (HTTP ${res.statusCode}): ${res.body}',
      );
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static bool buktiKasVps(String path) =>
      path.startsWith(_prefixBukti) &&
      _idBukti.hasMatch(path.substring(_prefixBukti.length));

  static final _idBukti = RegExp(r'^[a-f0-9]{64}$');

  static Future<Map<String, String>> _headersBukti() async {
    final headers = await _headers();
    if (!headers.containsKey('Authorization')) {
      throw StateError(
        'Masuk kembali sebagai Owner atau Admin untuk mengakses bukti.',
      );
    }
    return {'Authorization': headers['Authorization']!};
  }

  static Future<String> unggahBuktiKas(Uint8List bytes) async {
    final client = http.Client();
    try {
      final response = await client
          .post(
            Uri.parse('$_baseBukti/bukti-kas'),
            headers: {
              ...await _headersBukti(),
              'Content-Type': 'application/octet-stream',
            },
            body: bytes,
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 201) {
        throw StateError(
          'Bukti kas gagal diunggah (HTTP ${response.statusCode}).',
        );
      }
      final id = (jsonDecode(response.body) as Map<String, dynamic>)['id'];
      if (id is! String || !_idBukti.hasMatch(id)) {
        throw StateError('ID bukti dari VPS tidak valid.');
      }
      return '$_prefixBukti$id';
    } finally {
      client.close();
    }
  }

  static Future<({Uint8List bytes, bool pdf})> bacaBuktiKas(
    String referensi,
  ) async {
    if (!buktiKasVps(referensi)) {
      throw ArgumentError('Referensi bukti tidak valid.');
    }
    final id = referensi.substring(_prefixBukti.length);
    final response = await http
        .get(
          Uri.parse('$_baseBukti/bukti-kas/$id'),
          headers: await _headersBukti(),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw StateError(
        'Bukti tidak dapat dibuka (HTTP ${response.statusCode}).',
      );
    }
    return (
      bytes: response.bodyBytes,
      pdf:
          response.headers['content-type']?.startsWith('application/pdf') ??
          false,
    );
  }

  static Box<dynamic>? outboxBox;
  static const _outboxKey = 'vps_push_outbox';
  static Future<Map<String, dynamic>> Function(
    String endpoint,
    Map<String, dynamic> payload,
  )?
  pushRunner;
  @visibleForTesting
  static Future<List<Map<String, dynamic>>> Function(String endpoint)?
  fetchCollectionRunner;
  static Future<void> Function()? connectionProbeRunner;
  @visibleForTesting
  static Future<Map<String, dynamic>> Function(String endpoint)?
  fetchObjectRunner;
  @visibleForTesting
  static Future<Map<String, dynamic>> Function(Map<String, dynamic> payload)?
  invoiceSyncRunner;
  static final Map<String, Completer<void>> _invoiceSyncLocks = {};

  static List<Map<String, dynamic>> readOutbox() {
    final box = outboxBox;
    if (box == null || !box.isOpen) return const [];
    final raw = box.get(_outboxKey);
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  static Future<void> enqueueOutbox(
    String endpoint,
    Map<String, dynamic> payload,
  ) async {
    final box = outboxBox;
    if (box == null || !box.isOpen) return;
    final recId =
        (payload['id'] ?? payload['kodeBarang'] ?? payload['sku'] ?? '')
            .toString();
    final queue = [
      for (final item in readOutbox())
        if (!(item['endpoint'] == endpoint &&
            recId.isNotEmpty &&
            item['recordId'] == recId))
          item,
    ];
    queue.add({
      'endpoint': endpoint,
      'recordId': recId,
      'payload': Map<String, dynamic>.from(payload),
      'queuedAt': DateTime.now().millisecondsSinceEpoch,
    });
    if (queue.length > 200) {
      queue.removeRange(0, queue.length - 200);
    }
    await box.put(_outboxKey, queue);
  }

  static Future<int> flushOutbox({
    Future<Map<String, dynamic>> Function(
      String endpoint,
      Map<String, dynamic> payload,
    )?
    sender,
  }) async {
    final box = outboxBox;
    if (box == null || !box.isOpen || !enabled) return 0;
    final exec = sender ?? pushRunner ?? postRecord;
    if (sender == null &&
        pushRunner == null &&
        invoiceSyncRunner == null &&
        (Firebase.apps.isEmpty || FirebaseAuth.instance.currentUser == null)) {
      return 0;
    }
    final queue = readOutbox();
    if (queue.isEmpty) return 0;

    final remaining = <Map<String, dynamic>>[];
    var flushed = 0;
    for (final entry in queue) {
      final endpoint = (entry['endpoint'] ?? '').toString();
      final rawPayload = entry['payload'];
      if (endpoint.isEmpty || rawPayload is! Map) continue;
      final payload = Map<String, dynamic>.from(rawPayload);
      try {
        if (endpoint == 'invoice-upsert' &&
            sender == null &&
            pushRunner == null) {
          await upsertInvoice(payload);
        } else {
          await exec(endpoint, payload);
        }
        flushed++;
      } catch (e) {
        debugPrint('VpsSyncClient.flushOutbox($endpoint) gagal ulang: $e');
        remaining.add(entry);
      }
    }
    if (remaining.isEmpty) {
      await box.delete(_outboxKey);
    } else {
      await box.put(_outboxKey, remaining);
    }
    return flushed;
  }

  /// Upsert invoice dengan ID yang ditetapkan APK. PUT memperbarui invoice yang ada;
  /// POST hanya dipakai jika ID belum ada. ID yang sama aman untuk retry setelah timeout.
  static Future<Map<String, dynamic>> upsertInvoice(
    Map<String, dynamic> payload,
  ) async {
    final id = (payload['id'] ?? '').toString().trim();
    if (!RegExp(r'^[A-Za-z0-9_.:-]{1,120}$').hasMatch(id)) {
      throw ArgumentError('ID invoice untuk sinkronisasi VPS tidak valid.');
    }
    while (_invoiceSyncLocks.containsKey(id)) {
      await _invoiceSyncLocks[id]!.future;
    }
    final lock = Completer<void>();
    _invoiceSyncLocks[id] = lock;
    try {
      return await _upsertInvoiceTerurut(payload, id);
    } finally {
      if (identical(_invoiceSyncLocks[id], lock)) {
        _invoiceSyncLocks.remove(id);
      }
      lock.complete();
    }
  }

  static Future<Map<String, dynamic>> _upsertInvoiceTerurut(
    Map<String, dynamic> payload,
    String id,
  ) async {
    final runner = invoiceSyncRunner;
    if (runner != null) return runner(Map<String, dynamic>.from(payload));

    final client = http.Client();
    final headers = await _headers();
    if (!headers.containsKey('Authorization')) {
      client.close();
      throw StateError('Masuk kembali untuk menyinkronkan invoice ke VPS.');
    }
    try {
      final body = jsonEncode(payload);
      var response = await client
          .put(
            Uri.parse('$baseUrl/invoices/${Uri.encodeComponent(id)}'),
            headers: headers,
            body: body,
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 404) {
        response = await client
            .post(
              Uri.parse('$baseUrl/invoices'),
              headers: {...headers, 'X-Idempotency-Key': id},
              body: body,
            )
            .timeout(const Duration(seconds: 20));
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          'Sinkron invoice ditolak VPS (HTTP ${response.statusCode}): ${response.body}',
        );
      }
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      final remote = result['data'];
      if (result['success'] != true || remote is! Map || remote['id'] != id) {
        throw StateError(
          'Respons VPS tidak mengonfirmasi ID invoice yang sama.',
        );
      }
      return Map<String, dynamic>.from(remote);
    } finally {
      client.close();
    }
  }

  /// Kegagalan simpan invoice masuk outbox persisten dan akan diproses ulang saat koneksi pulih.
  static Future<void> pushInvoiceSafe(Map<String, dynamic> payload) async {
    if (!enabled) return;
    if (invoiceSyncRunner == null &&
        (Firebase.apps.isEmpty || FirebaseAuth.instance.currentUser == null)) {
      return;
    }
    try {
      await upsertInvoice(payload);
    } catch (e) {
      await enqueueOutbox('invoice-upsert', payload);
      debugPrint('VpsSyncClient invoice ${payload['id']} masuk outbox: $e');
    }
  }

  /// Kirim mutasi lokal (Hive) ke PostgreSQL VPS; jika offline, simpan ke outbox Hive untuk dikirim ulang.
  static Future<void> pushSafe(
    String endpoint,
    Map<String, dynamic> payload,
  ) async {
    if (!enabled) return;
    final runner = pushRunner;
    if (runner == null &&
        (Firebase.apps.isEmpty || FirebaseAuth.instance.currentUser == null)) {
      return;
    }
    try {
      await (runner ?? postRecord)(endpoint, payload);
    } catch (e) {
      await enqueueOutbox(endpoint, payload);
      debugPrint(
        'VpsSyncClient.pushSafe($endpoint) masuk antrean outbox persisten: $e',
      );
    }
  }

  static Future<List<Map<String, dynamic>>> fetchCollection(
    String endpoint,
  ) async {
    final runner = fetchCollectionRunner;
    if (runner != null) return runner(endpoint);
    final res = await http.get(
      Uri.parse('$baseUrl/$endpoint'),
      headers: await _headers(),
    );
    if (res.statusCode != 200) throw Exception('VPS HTTP ${res.statusCode}');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final list = body['data'] as List<dynamic>? ?? [];
    return list.cast<Map<String, dynamic>>();
  }

  static Future<Map<String, dynamic>> updateProfilSaya({
    required String name,
    String phone = '',
    String telegramId = '',
  }) async {
    final res = await http.put(
      Uri.parse('$baseUrl/users/me/profile'),
      headers: await _headers(),
      body: jsonEncode({
        'name': name.trim(),
        'phone': phone.trim(),
        'telegramId': telegramId.trim(),
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        body['success'] != true) {
      throw Exception(
        body['error'] ?? 'Gagal memperbarui profil (HTTP ${res.statusCode})',
      );
    }
    return (body['data'] as Map<String, dynamic>?) ?? body;
  }

  static Future<Map<String, dynamic>> uploadAgentAttachment({
    required String fileName,
    required String base64Data,
    String mimeType = '',
    String caption = '',
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/agent/upload'),
      headers: await _headers(),
      body: jsonEncode({
        'fileName': fileName,
        'mimeType': mimeType,
        'base64': base64Data,
        'caption': caption,
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        body['success'] != true) {
      throw Exception(
        body['error'] ?? 'Gagal mengunggah lampiran (HTTP ${res.statusCode})',
      );
    }
    return body;
  }

  static Future<Map<String, dynamic>> confirmAgentAction(
    String confirmToken,
  ) async {
    final res = await http.post(
      Uri.parse('$baseUrl/agent/confirm-action'),
      headers: await _headers(),
      body: jsonEncode({'confirmToken': confirmToken}),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        body['success'] != true) {
      throw Exception(
        body['error'] ??
            'Gagal mengonfirmasi tindakan (HTTP ${res.statusCode})',
      );
    }
    return body;
  }

  static Future<Map<String, dynamic>> fetchObject(String endpoint) async {
    final runner = fetchObjectRunner;
    if (runner != null) return runner(endpoint);
    final res = await http
        .get(Uri.parse('$baseUrl/$endpoint'), headers: await _headers())
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('VPS HTTP ${res.statusCode}');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['data'] as Map<String, dynamic>?) ?? body;
  }

  static Future<void> probeConnection() async {
    final runner = connectionProbeRunner;
    if (runner != null) return runner();
    if (requirePostgres) {
      final health = await fetchObject('health');
      if (health['storage'] != 'postgresql-drizzle-multiworker') {
        throw StateError(
          'VPS belum memakai PostgreSQL sebagai database utama.',
        );
      }
    }
    await fetchUserRole();
  }

  static Future<Map<String, dynamic>> postRecord(
    String endpoint,
    Map<String, dynamic> payload,
  ) async {
    final requestId = (payload['requestId'] ?? '').toString().trim();
    final res = await http.post(
      Uri.parse('$baseUrl/$endpoint'),
      headers: {
        ...await _headers(),
        if (requestId.isNotEmpty) 'X-Idempotency-Key': requestId,
      },
      body: jsonEncode(payload),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('VPS HTTP ${res.statusCode}: ${res.body}');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> patchRecord(
    String endpoint,
    Map<String, dynamic> payload,
  ) async {
    final res = await http.patch(
      Uri.parse('$baseUrl/$endpoint'),
      headers: await _headers(),
      body: jsonEncode(payload),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('VPS HTTP ${res.statusCode}: ${res.body}');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> deleteRecord(String endpoint) async {
    final res = await http.delete(
      Uri.parse('$baseUrl/$endpoint'),
      headers: await _headers(),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('VPS HTTP ${res.statusCode}: ${res.body}');
    }
    return res.body.isEmpty
        ? const <String, dynamic>{'success': true}
        : jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<String> fetchUserRole() async {
    final me = await fetchObject('me');
    return (me['role'] as String?) ?? 'operator';
  }

  static Future<Map<String, dynamic>> fetchHutangPiutang() =>
      fetchObject('hutang-piutang');

  static Future<Map<String, dynamic>> attachNotaHutang(
    String hutangId, {
    String? buktiKasId,
    String? docId,
    String? fileName,
    String? mimeType,
    String? label,
    String? noFakturSupplier,
  }) async {
    return postRecord(
      'hutang-piutang/${Uri.encodeComponent(hutangId)}/attach-nota',
      {
        if ((buktiKasId ?? '').isNotEmpty) 'buktiKasId': buktiKasId,
        if ((docId ?? '').isNotEmpty) 'docId': docId,
        if ((fileName ?? '').isNotEmpty) 'fileName': fileName,
        if ((mimeType ?? '').isNotEmpty) 'mimeType': mimeType,
        if ((label ?? '').isNotEmpty) 'label': label,
        if ((noFakturSupplier ?? '').isNotEmpty)
          'noFakturSupplier': noFakturSupplier,
      },
    );
  }

  static Future<({Uint8List bytes, bool pdf})> unduhDokumenApi(
    String relativePath,
  ) async {
    final clean = relativePath.startsWith('/')
        ? relativePath
        : '/$relativePath';
    final url = clean.startsWith('/api/')
        ? 'https://indopacklestari.com$clean'
        : '$_baseBukti$clean';
    final response = await http
        .get(Uri.parse(url), headers: await _headersBukti())
        .timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw StateError(
        'Lampiran tidak dapat dibuka (HTTP ${response.statusCode}).',
      );
    }
    return (
      bytes: response.bodyBytes,
      pdf:
          response.headers['content-type']?.toLowerCase().contains('pdf') ??
          false,
    );
  }

  static Future<List<Map<String, dynamic>>> fetchGaji() =>
      fetchCollection('gaji');
  static Future<List<Map<String, dynamic>>> fetchResepHpp() =>
      fetchCollection('resep-hpp');
  static Future<List<Map<String, dynamic>>> fetchKunciPeriode() =>
      fetchCollection('kunci-periode');
  static Future<List<Map<String, dynamic>>> fetchJurnal() =>
      fetchCollection('jurnal');

  /// Ambil daftar supplier dari `/api/app-settings/suppliers` (sinkronisasi Web Admin ↔ APK).
  static Future<List<Map<String, dynamic>>> fetchSuppliersSettings() async {
    try {
      final raw = await fetchAppSetting('suppliers');
      if (raw is List) {
        return raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Simpan/sinkronkan satu atau seluruh supplier ke `/api/app-settings/suppliers`.
  static Future<void> upsertSupplierSetting(
    Map<String, dynamic> supplierMap,
  ) async {
    try {
      final current = await fetchSuppliersSettings();
      final id = (supplierMap['id'] ?? '').toString().trim();
      final next = <Map<String, dynamic>>[
        for (final item in current)
          if ((item['id'] ?? '').toString().trim() != id) item,
        supplierMap,
      ];
      final res = await http.put(
        Uri.parse('$baseUrl/app-settings/suppliers'),
        headers: await _headers(),
        body: jsonEncode({'value': next}),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('VPS HTTP ${res.statusCode}');
      }
    } catch (e) {
      await enqueueOutbox('app-settings/suppliers', supplierMap);
    }
  }

  /// Ambil template WhatsApp dari `/api/app-settings/wa_templates` (sinkronisasi Web Admin ↔ APK).
  static Future<Map<String, dynamic>> fetchWaTemplatesSettings() async {
    try {
      final raw = await fetchAppSetting('wa_templates');
      if (raw is Map) {
        return Map<String, dynamic>.from(raw);
      }
      return const {};
    } catch (_) {
      return const {};
    }
  }

  /// Simpan template WhatsApp ke `/api/app-settings/wa_templates`.
  static Future<void> saveWaTemplatesSettings(
    Map<String, dynamic> templates,
  ) async {
    try {
      final res = await http.put(
        Uri.parse('$baseUrl/app-settings/wa_templates'),
        headers: await _headers(),
        body: jsonEncode({'value': templates}),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('VPS HTTP ${res.statusCode}');
      }
    } catch (_) {
      await enqueueOutbox('app-settings/wa_templates', {'value': templates});
    }
  }

  /// Verifikasi token Cloudflare Turnstile ke server backend VPS.
  /// Menghasilkan server ticket yang terikat ke percobaan login web.
  static Future<
    ({bool success, String? ticket, String? error, List<dynamic>? codes})
  >
  verifikasiTurnstileServer(String token, [String? email]) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/verify-turnstile'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'token': token, 'email': ?email}),
          )
          .timeout(const Duration(seconds: 15));
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          json['success'] == true) {
        return (
          success: true,
          ticket: json['ticket'] as String?,
          error: null,
          codes: null,
        );
      }
      return (
        success: false,
        ticket: null,
        error:
            json['error'] as String? ??
            json['message'] as String? ??
            'Verifikasi ditolak server',
        codes: json['codes'] as List<dynamic>?,
      );
    } catch (e) {
      return (
        success: false,
        ticket: null,
        error: 'Gagal menghubungi server verifikasi: $e',
        codes: null,
      );
    }
  }

  /// Validasi tiket login server yang terikat ke akun pengguna.
  static Future<bool> validasiTiketServer(String ticket, String email) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/verify-ticket'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'ticket': ticket, 'email': email}),
          )
          .timeout(const Duration(seconds: 10));
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      return res.statusCode == 200 && json['success'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Minta tautan pengaturan ulang kata sandi melalui endpoint backend 4-lapis `/api/auth/forgot-password`
  /// (menggantikan panggilan langsung Firebase Client SDK `sendPasswordResetEmail`).
  static Future<String> requestPasswordReset(
    String email, {
    String? turnstileToken,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final res = await http
        .post(
          Uri.parse('$baseUrl/auth/forgot-password'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': cleanEmail,
            if (turnstileToken != null && turnstileToken.isNotEmpty)
              'turnstileToken': turnstileToken,
          }),
        )
        .timeout(const Duration(seconds: 15));
    final body = jsonDecode(res.body) as Map<String, dynamic>? ?? const {};
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        body['success'] != true) {
      throw StateError(
        (body['error'] ??
                body['message'] ??
                'Permintaan reset password ditolak (${res.statusCode}).')
            .toString(),
      );
    }
    return (body['message'] ??
            'Jika email terdaftar sebagai staf aktif, tautan pengaturan ulang kata sandi telah dikirim.')
        .toString();
  }

  /// Cabut seluruh refresh token/sesi perangkat lain melalui backend VPS.
  static Future<void> revokeActiveSessions() async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/auth/revoke-sessions'),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError('Gagal mencabut sesi lama (HTTP ${res.statusCode})');
    }
  }

  static bool _sseActive = false;
  static http.Client? _sseClient;
  static StreamSubscription<String>? _sseSub;
  static Timer? _sseReconnectTimer;

  /// Berlangganan aliran Server-Sent Events (`/api/events`) dari VPS Tunggal untuk sinkronisasi real-time.
  static void startRealtimeEvents(
    void Function(String collection, String action, String id) onEvent,
  ) {
    if (!enabled || _sseActive) return;
    _sseActive = true;
    var backoffSec = 2;

    Future<void> connectLoop() async {
      while (_sseActive && enabled) {
        if (Firebase.apps.isEmpty ||
            FirebaseAuth.instance.currentUser == null) {
          await Future<void>.delayed(const Duration(seconds: 3));
          continue;
        }
        final client = http.Client();
        _sseClient = client;
        try {
          final headers = await _headers();
          final req = http.Request('GET', Uri.parse('$baseUrl/events'));
          req.headers.addAll({
            ...headers,
            'Accept': 'text/event-stream',
            'Cache-Control': 'no-cache',
          });
          final response = await client
              .send(req)
              .timeout(const Duration(seconds: 25));
          if (response.statusCode != 200) {
            throw StateError('SSE HTTP ${response.statusCode}');
          }
          backoffSec = 2;
          final completer = Completer<void>();
          _sseSub = response.stream
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .listen(
                (line) {
                  final trimmed = line.trim();
                  if (!trimmed.startsWith('data:')) return;
                  final jsonPart = trimmed.substring(5).trim();
                  if (jsonPart.isEmpty) return;
                  try {
                    final parsed = jsonDecode(jsonPart);
                    if (parsed is Map) {
                      final col = (parsed['collection'] ?? '').toString();
                      if (col.isNotEmpty) {
                        onEvent(
                          col,
                          (parsed['action'] ?? 'upsert').toString(),
                          (parsed['id'] ?? '').toString(),
                        );
                      }
                    }
                  } catch (_) {
                    // Abaikan frame non-JSON / heartbeat
                  }
                },
                onError: (_) {
                  if (!completer.isCompleted) completer.complete();
                },
                onDone: () {
                  if (!completer.isCompleted) completer.complete();
                },
                cancelOnError: true,
              );
          await completer.future;
        } catch (e) {
          debugPrint('VpsSyncClient SSE reconnect dalam ${backoffSec}s: $e');
        } finally {
          await _sseSub?.cancel();
          _sseSub = null;
          client.close();
          if (identical(_sseClient, client)) _sseClient = null;
        }
        if (!_sseActive) break;
        await Future<void>.delayed(Duration(seconds: backoffSec));
        backoffSec = (backoffSec * 2).clamp(2, 30);
      }
    }

    unawaited(connectLoop());
  }

  static Future<void> stopRealtimeEvents() async {
    _sseActive = false;
    _sseReconnectTimer?.cancel();
    _sseReconnectTimer = null;
    await _sseSub?.cancel();
    _sseSub = null;
    _sseClient?.close();
    _sseClient = null;
  }

  /// Analisa foto Delivery Order / Invoice Supplier lewat endpoint AI Vision VPS untuk auto-fill form.
  static Future<Map<String, dynamic>> parsePurchaseDocument(
    Uint8List bytes, {
    String mimeType = 'image/jpeg',
    String fileName = 'dokumen.jpg',
  }) async {
    final res = await http
        .post(
          Uri.parse('$_baseBukti/purchase-orders/parse-document'),
          headers: await _headers(),
          body: jsonEncode({
            'imageBase64': 'data:$mimeType;base64,${base64Encode(bytes)}',
            'mimeType': mimeType,
            'fileName': fileName,
          }),
        )
        .timeout(const Duration(seconds: 35));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        body['success'] != true) {
      throw StateError(
        body['error']?.toString() ??
            'Gagal memindai dokumen (HTTP ${res.statusCode}).',
      );
    }
    return (body['data'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  }

  /// Upload dokumen PO (Surat Jalan, PI Invoice, Bukti Transfer, Faktur) ke penyimpanan VPS.
  static Future<Map<String, dynamic>> uploadPoDocument(
    Uint8List bytes, {
    required String category,
    required String fileName,
  }) async {
    final headers = await _headers();
    final auth = headers['Authorization'];
    final uri = Uri.parse('$_baseBukti/purchase-orders/documents')
        .replace(queryParameters: {'category': category, 'fileName': fileName});
    final res = await http
        .post(
          uri,
          headers: {
            'Authorization': ?auth,
            'Content-Type': 'application/octet-stream',
          },
          body: bytes,
        )
        .timeout(const Duration(seconds: 30));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        body['success'] != true) {
      throw StateError(
        body['error']?.toString() ??
            'Dokumen PO gagal diunggah (HTTP ${res.statusCode}).',
      );
    }
    return Map<String, dynamic>.from((body['data'] as Map?) ?? const {});
  }

  /// Unduh dokumen PO terproteksi berdasarkan poDocId (sha256).
  static Future<({Uint8List bytes, bool pdf})> bacaPoDocument(
    String poDocId,
  ) async {
    final headers = await _headers();
    final auth = headers['Authorization'];
    final res = await http
        .get(
          Uri.parse(
            '$_baseBukti/purchase-orders/documents/${Uri.encodeComponent(poDocId)}',
          ),
          headers: {'Authorization': ?auth},
        )
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) {
      throw StateError(
        'Dokumen PO tidak dapat dibuka (HTTP ${res.statusCode}).',
      );
    }
    return (
      bytes: res.bodyBytes,
      pdf: res.headers['content-type']?.startsWith('application/pdf') ?? false,
    );
  }

  /// Ambil daftar multi-lampiran untuk Transaksi Cashflow atau PO.
  static Future<List<Map<String, dynamic>>> listAttachments({
    required bool isPo,
    required String id,
  }) async {
    final pathSeg = isPo ? 'purchase-orders' : 'transactions';
    final res = await http
        .get(
          Uri.parse(
            '$_baseBukti/$pathSeg/${Uri.encodeComponent(id)}/attachments',
          ),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 15));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        body['success'] != true) {
      throw StateError(
        body['error']?.toString() ??
            'Gagal memuat lampiran (HTTP ${res.statusCode}).',
      );
    }
    final raw = body['data'];
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  /// Tambah lampiran baru pada Transaksi Cashflow atau PO.
  static Future<List<Map<String, dynamic>>> addAttachment({
    required bool isPo,
    required String id,
    required Map<String, dynamic> payload,
  }) async {
    final pathSeg = isPo ? 'purchase-orders' : 'transactions';
    final res = await http
        .post(
          Uri.parse(
            '$_baseBukti/$pathSeg/${Uri.encodeComponent(id)}/attachments',
          ),
          headers: await _headers(),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 20));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        body['success'] != true) {
      throw StateError(
        body['error']?.toString() ??
            'Gagal menambah lampiran (HTTP ${res.statusCode}).',
      );
    }
    final raw = body['data'];
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  /// Hapus lampiran dari Transaksi Cashflow atau PO.
  static Future<List<Map<String, dynamic>>> deleteAttachment({
    required bool isPo,
    required String id,
    required String attId,
  }) async {
    final pathSeg = isPo ? 'purchase-orders' : 'transactions';
    final res = await http
        .delete(
          Uri.parse(
            '$_baseBukti/$pathSeg/${Uri.encodeComponent(id)}/attachments/${Uri.encodeComponent(attId)}',
          ),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 15));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        body['success'] != true) {
      throw StateError(
        body['error']?.toString() ??
            'Gagal menghapus lampiran (HTTP ${res.statusCode}).',
      );
    }
    final raw = body['data'];
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  /// Analisa Surat Jalan (DO) dengan AI & cari PO terbuka yang paling cocok (read-only preview).
  static Future<Map<String, dynamic>> matchPurchaseDocument(
    Uint8List bytes, {
    String mimeType = 'image/jpeg',
    String fileName = 'surat_jalan.jpg',
  }) async {
    final res = await http
        .post(
          Uri.parse('$_baseBukti/purchase-orders/match-document'),
          headers: await _headers(),
          body: jsonEncode({
            'imageBase64': 'data:$mimeType;base64,${base64Encode(bytes)}',
            'mimeType': mimeType,
            'fileName': fileName,
          }),
        )
        .timeout(const Duration(seconds: 35));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        body['success'] != true) {
      throw StateError(
        body['error']?.toString() ??
            'Gagal mencocokkan Surat Jalan (HTTP ${res.statusCode}).',
      );
    }
    return Map<String, dynamic>.from((body['data'] as Map?) ?? const {});
  }

  /// Terbitkan PO (Tempo / Prepaid CBD + lampiran) ke endpoint VPS `/api/purchase-orders`.
  static Future<Map<String, dynamic>> createPurchaseOrderVps(
    Map<String, dynamic> payload,
  ) async {
    final res = await http
        .post(
          Uri.parse('$_baseBukti/purchase-orders'),
          headers: await _headers(),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 25));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        body['success'] != true) {
      throw StateError(
        body['error']?.toString() ??
            'Gagal mengirim PO ke VPS (HTTP ${res.statusCode}).',
      );
    }
    return Map<String, dynamic>.from((body['data'] as Map?) ?? const {});
  }
}
