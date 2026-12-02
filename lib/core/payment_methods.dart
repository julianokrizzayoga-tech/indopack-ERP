// Daftar rekening/metode bayar Indopack (1:1 dengan PaymentMethodStore.kt): VPS app-settings/bank_accounts + cache Hive.
import 'dart:async' show unawaited;

import 'package:hive_ce/hive.dart';

import 'catat_galat.dart';
import 'vps_sync_client.dart';

class PaymentMethod {
  const PaymentMethod({
    required this.id,
    required this.nama,
    this.tipe = 'SEMUA',
    this.jenis = 'LAINNYA',
    this.nomorRekening = '',
    this.atasNama = '',
    this.aktif = true,
    this.utama = false,
    this.kodeAkun,
    this.alias = const [],
  });

  final String id, nama;

  /// MASUK, KELUAR, SEMUA
  final String tipe;

  /// TUNAI, BANK, EWALLET, QRIS, LAINNYA
  final String jenis;
  final String nomorRekening, atasNama;
  final bool aktif, utama;
  final String? kodeAkun;
  final List<String> alias;

  bool get tunai => jenis == 'TUNAI';

  static final _idSementaraRe = RegExp(r'^(PM-)?\d{10,}$', caseSensitive: false);

  static bool isIdSementara(String? id) {
    final s = id?.trim() ?? '';
    return s.isEmpty || _idSementaraRe.hasMatch(s);
  }

  static List<String> gabungAlias(Iterable<Iterable<String>> sumber) {
    final seen = <String>{};
    final hasil = <String>[];
    for (final daftar in sumber) {
      for (final item in daftar) {
        final bersih = item.trim();
        final kunci = bersih.toLowerCase();
        if (bersih.isEmpty || !seen.add(kunci)) continue;
        hasil.add(bersih);
      }
    }
    return hasil;
  }

  /// ID permanen deterministik: pertahankan ID lama yang bukan timestamp,
  /// dan cegah dua perangkat menghasilkan ID berbeda untuk rekening baru yang sama.
  static String idStabil({
    String? id,
    required String nama,
    String jenis = 'BANK',
    String nomorRekening = '',
  }) {
    final idAsli = id?.trim() ?? '';
    if (!isIdSementara(idAsli)) return idAsli;

    final namaBersih = nama.trim();
    final nomorBersih = nomorRekening.trim();
    if (nomorBersih.isEmpty && namaBersih.isNotEmpty) {
      final kunci = namaBersih.toLowerCase();
      for (final def in PaymentMethodStore.stagingDefaults) {
        if (def.cocok(kunci)) return def.id;
      }
    }

    final jenisBersih = jenis.trim().isEmpty ? 'BANK' : jenis.trim().toUpperCase();
    final basis = nomorBersih.isNotEmpty
        ? '${jenisBersih}_$nomorBersih'
        : '${jenisBersih}_$namaBersih';
    final slug = basis
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (slug.isEmpty) {
      throw ArgumentError('Nama atau nomor rekening wajib diisi.');
    }
    return 'rek_$slug';
  }

  bool cocok(String? namaAtauId) {
    final q = namaAtauId?.trim().toLowerCase() ?? '';
    if (q.isEmpty) return false;
    if (id.trim().toLowerCase() == q || nama.trim().toLowerCase() == q) {
      return true;
    }
    if (kodeAkun != null && kodeAkun!.trim().toLowerCase() == q) return true;
    if (nomorRekening.trim().isNotEmpty &&
        nomorRekening.trim().toLowerCase() == q) {
      return true;
    }
    return alias.any((a) => a.trim().toLowerCase() == q);
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'nama': nama,
        'tipe': tipe,
        'jenis': jenis,
        'nomorRekening': nomorRekening,
        'atasNama': atasNama,
        'aktif': aktif,
        'utama': utama,
        if (kodeAkun != null) 'kodeAkun': kodeAkun,
        if (alias.isNotEmpty) 'alias': alias,
      };

  factory PaymentMethod.fromMap(Map<dynamic, dynamic> m) {
    final namaRaw = (m['nama'] as String?) ?? '';
    final bankRaw = (m['bank'] as String?) ?? '';
    final nama = namaRaw.trim().isNotEmpty ? namaRaw.trim() : bankRaw.trim();
    final jenisRaw = (m['jenis'] as String?)?.trim();
    final jenis = (jenisRaw != null && jenisRaw.isNotEmpty)
        ? jenisRaw
        : ((m['id'] == 'tunai_default' || nama.toLowerCase().contains('tunai'))
            ? 'TUNAI'
            : (bankRaw.isNotEmpty ? 'BANK' : 'LAINNYA'));
    final nomorRekening = (m['nomorRekening'] as String?) ?? '';
    final rawId = m['id'] as String?;
    final id = (rawId != null && !isIdSementara(rawId))
        ? rawId.trim()
        : (nama.trim().isNotEmpty || nomorRekening.trim().isNotEmpty)
            ? idStabil(
                id: rawId,
                nama: nama,
                jenis: jenis,
                nomorRekening: nomorRekening,
              )
            : DateTime.now().millisecondsSinceEpoch.toString();
    final rawAlias = m['alias'];
    final aliasList = rawAlias is List
        ? rawAlias.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList()
        : const <String>[];
    return PaymentMethod(
      id: id,
      nama: nama,
      tipe: (m['tipe'] as String?) ?? 'SEMUA',
      jenis: jenis,
      nomorRekening: nomorRekening,
      atasNama: (m['atasNama'] as String?) ?? '',
      aktif: (m['aktif'] as bool?) ?? true,
      utama: (m['utama'] as bool?) ?? (m['isPrimary'] as bool?) ?? false,
      kodeAkun: m['kodeAkun'] as String?,
      alias: aliasList,
    );
  }

  PaymentMethod copyWith({
    String? nama,
    String? tipe,
    String? jenis,
    String? nomorRekening,
    String? atasNama,
    bool? aktif,
    bool? utama,
    String? kodeAkun,
    List<String>? alias,
  }) {
    final namaBaru = nama ?? this.nama;
    final berubahNama = namaBaru.trim().isNotEmpty &&
        namaBaru.trim().toLowerCase() != this.nama.trim().toLowerCase();
    final aliasBaru = alias ??
        (berubahNama
            ? gabungAlias([this.alias, [this.nama, namaBaru]])
            : this.alias);
    return PaymentMethod(
      id: id,
      nama: namaBaru,
      tipe: tipe ?? this.tipe,
      jenis: jenis ?? this.jenis,
      nomorRekening: nomorRekening ?? this.nomorRekening,
      atasNama: atasNama ?? this.atasNama,
      aktif: aktif ?? this.aktif,
      utama: utama ?? this.utama,
      kodeAkun: kodeAkun ?? this.kodeAkun,
      alias: aliasBaru,
    );
  }
}

class PaymentMethodStore {
  PaymentMethodStore(this._box);

  final Box<dynamic> _box;
  void Function()? onChanged;

  static const _defaults = <PaymentMethod>[];

  /// Daftar rekening default kosong (0 rekening dummy) pada instalasi bersih.
  static const stagingDefaults = <PaymentMethod>[];

  static const _legacyDummyIds = {
    'bca_default',
    'mandiri_default',
    'gmei_default',
    'cimb_staging',
    'qris_default',
  };

  static const _legacyDummyNumbers = {
    '0450940534',
    '6041697223',
    '1190-281-990',
    '133-00-2415981-2',
    '084-219-5501',
    '000-001-0001',
    '000-002-0002',
    '000-003-0003',
    '000-004-0004',
  };

  static bool _isLegacyDummy(PaymentMethod m) {
    final no = m.nomorRekening.trim();
    final nm = m.nama.trim().toLowerCase();
    if (_legacyDummyNumbers.contains(no)) return true;
    if (nm == 'bca andriansyah' || nm == 'mandiri yudha' || nm == 'bni gmei') return true;
    if (_legacyDummyIds.contains(m.id) && no.isEmpty) return true;
    return false;
  }

  List<PaymentMethod> get all {
    final raw = _box.get('payment_methods');
    if (raw is List && raw.isNotEmpty) {
      return raw
          .map((m) => PaymentMethod.fromMap(m as Map))
          .where((m) => !_isLegacyDummy(m))
          .toList();
    }
    return _defaults;
  }

  /// Cari satu rekening secara tidak ambigu berdasarkan ID, nama, kode akun, atau alias.
  static PaymentMethod? cariDalam(Iterable<PaymentMethod> daftar, String? namaAtauId) {
    final q = namaAtauId?.trim() ?? '';
    if (q.isEmpty) return null;
    final cocokId = daftar.where((m) => m.id.trim().toLowerCase() == q.toLowerCase()).toList();
    if (cocokId.length == 1) return cocokId.single;
    final cocok = daftar.where((m) => m.cocok(q)).toList();
    final ids = cocok.map((m) => m.id).toSet();
    return ids.length == 1 ? cocok.first : null;
  }

  PaymentMethod? cari(String? namaAtauId) =>
      cariDalam(all, namaAtauId) ?? cariDalam(stagingDefaults, namaAtauId);

  /// Tambah atau ubah alias rekening sambil mempertahankan ID permanen.
  Future<PaymentMethod> simpanRekening(PaymentMethod item) async {
    final daftar = List<PaymentMethod>.of(all);
    final idx = daftar.indexWhere((m) =>
        (!PaymentMethod.isIdSementara(item.id) && m.id == item.id) ||
        (item.nomorRekening.trim().isNotEmpty &&
            m.nomorRekening.trim().isNotEmpty &&
            m.nomorRekening.trim().toLowerCase() ==
                item.nomorRekening.trim().toLowerCase()));
    final idxCocok = idx >= 0
        ? idx
        : () {
            final kandidat = daftar.where((m) => m.cocok(item.nama)).toList();
            return kandidat.length == 1 ? daftar.indexOf(kandidat.single) : -1;
          }();
    final PaymentMethod hasil;
    if (idxCocok >= 0) {
      final lama = daftar[idxCocok];
      hasil = lama.copyWith(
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
      daftar[idxCocok] = hasil;
    } else {
      final id = PaymentMethod.idStabil(
        id: item.id,
        nama: item.nama,
        jenis: item.jenis,
        nomorRekening: item.nomorRekening,
      );
      hasil = PaymentMethod(
        id: id,
        nama: item.nama.trim(),
        tipe: item.tipe,
        jenis: item.jenis,
        nomorRekening: item.nomorRekening.trim(),
        atasNama: item.atasNama.trim(),
        aktif: item.aktif,
        utama: item.utama,
        kodeAkun: item.kodeAkun ??
            (id == 'bca_default'
                ? '1102 Bank BCA'
                : id == 'tunai_default'
                    ? '1101 Kas Tunai'
                    : id == 'mandiri_default'
                        ? '1103 Mandiri Saving'
                        : id == 'gmei_default'
                            ? '1104 Bank BNI'
                            : 'Bank: ${item.nama.trim()}'),
        alias: PaymentMethod.gabungAlias([item.alias, [item.nama]]),
      );
      daftar.add(hasil);
    }
    await save(daftar);
    return hasil;
  }

  /// Terapkan konfigurasi rekening sintetis bersama dari server staging (terisolasi dari Firestore).
  Future<void> terapkanStaging(Iterable<Map<dynamic, dynamic>> raw) async {
    final parsed = raw.map(PaymentMethod.fromMap).toList();
    if (parsed.isEmpty) return;
    await _simpanLokal(parsed, DateTime.now().millisecondsSinceEpoch);
  }

  /// Rekening Utama yang aktif (satu untuk semua HP), null bila belum ditandai.
  PaymentMethod? get utama => all.where((m) => m.utama && m.aktif).firstOrNull;

  List<PaymentMethod> untuk(String tipe) =>
      all.where((m) => m.aktif && (m.tipe == 'SEMUA' || m.tipe.toUpperCase() == tipe.toUpperCase())).toList();

  Future<void> save(List<PaymentMethod> methods) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    var toStore = methods;
    if (VpsSyncClient.rekeningStagingAktif) {
      final synced = await VpsSyncClient.simpanRekeningStaging(
        methods.map((m) => m.toMap()).toList(),
      );
      if (synced.isNotEmpty) {
        toStore = synced.map(PaymentMethod.fromMap).toList();
      }
    }
    await _simpanLokal(toStore, now);
  }

  Future<void> _simpanLokal(List<PaymentMethod> methods, int updatedAt) async {
    await _box.put('payment_methods', methods.map((m) => m.toMap()).toList());
    await _box.put('payment_methods_updated', updatedAt);
    onChanged?.call();
  }

  Future<void> syncFromVps({Future<dynamic> Function(String key)? fetcher}) async {
    try {
      final raw = await (fetcher ?? VpsSyncClient.fetchAppSetting)('bank_accounts');
      final list = raw is List ? raw : const <dynamic>[];
      final mapped = <PaymentMethod>[
        for (final item in list)
          if (item is Map) PaymentMethod.fromMap(item),
      ].where((m) => !_isLegacyDummy(m)).toList();
      await _simpanLokal(mapped, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      catatGalat('sinkron rekening vps', e);
    }
  }

  void startSync() {
    if (VpsSyncClient.ready) {
      unawaited(syncFromVps());
    }
  }

  void stop() {}
}
