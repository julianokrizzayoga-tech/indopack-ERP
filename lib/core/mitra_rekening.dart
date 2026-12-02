import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

import 'catat_galat.dart';
import 'vps_sync_client.dart';

class MitraRekening {
  const MitraRekening({
    required this.id,
    required this.namaMitra,
    this.bank = 'BCA',
    this.nomorRekening = '',
    this.atasNama = '',
    this.kategoriDefault = '',
    this.tagLabel = '',
    this.defaultKeterangan = '',
    this.aktif = true,
  });

  final String id;
  final String namaMitra;
  final String bank;
  final String nomorRekening;
  final String atasNama;
  final String kategoriDefault;
  final String tagLabel;
  final String defaultKeterangan;
  final bool aktif;

  Map<String, dynamic> toJson() => {
        'id': id,
        'namaMitra': namaMitra,
        'bank': bank,
        'nomorRekening': nomorRekening,
        'atasNama': atasNama,
        'kategoriDefault': kategoriDefault,
        'tagLabel': tagLabel,
        'defaultKeterangan': defaultKeterangan,
        'aktif': aktif,
      };

  factory MitraRekening.fromJson(Map<dynamic, dynamic> m) => MitraRekening(
        id: (m['id'] as String?) ?? '',
        namaMitra: (m['namaMitra'] as String?) ?? '',
        bank: (m['bank'] as String?) ?? 'BCA',
        nomorRekening: (m['nomorRekening'] as String?) ?? '',
        atasNama: (m['atasNama'] as String?) ?? '',
        kategoriDefault: (m['kategoriDefault'] as String?) ?? '',
        tagLabel: (m['tagLabel'] as String?) ?? '',
        defaultKeterangan: (m['defaultKeterangan'] as String?) ?? '',
        aktif: (m['aktif'] as bool?) ?? true,
      );
}

class MitraRekeningStore extends ChangeNotifier {
  MitraRekeningStore(this._box);

  final Box<dynamic> _box;
  static const _boxKey = 'mitra_rekening_list';

  VoidCallback? onChanged;

  static const List<MitraRekening> defaultMitraList = [
    MitraRekening(
      id: 'mitra_iqbal',
      namaMitra: 'Iqbal',
      bank: 'BCA',
      atasNama: 'Iqbal (Operator Sablon)',
      kategoriDefault: 'Biaya Produksi (Jasa)',
      tagLabel: 'Iqbal',
      defaultKeterangan: '[Iqbal] Upah Sablon / Ongkir',
    ),
    MitraRekening(
      id: 'mitra_engkus',
      namaMitra: 'Pak Engkus',
      bank: 'BRI',
      atasNama: 'Pak Engkus (Sablon)',
      kategoriDefault: 'Biaya Produksi (Jasa)',
      tagLabel: 'Pak Engkus',
      defaultKeterangan: '[Pak Engkus] Jasa Sablon Cup / Kasbon',
    ),
    MitraRekening(
      id: 'mitra_triguna',
      namaMitra: 'Triguna Jaya Sentosa',
      bank: 'BCA',
      atasNama: 'PT Triguna Jaya Sentosa',
      kategoriDefault: 'Beli Bahan Baku',
      tagLabel: 'Triguna',
      defaultKeterangan: '[Triguna] Pembelian Stok Cup / Papercup',
    ),
    MitraRekening(
      id: 'mitra_asaba',
      namaMitra: 'Pabrik Asaba',
      bank: 'BCA',
      atasNama: 'Asaba',
      kategoriDefault: 'Beli Bahan Baku',
      tagLabel: 'Asaba',
      defaultKeterangan: '[Asaba] Stok Cup Datar 12/14/16oz',
    ),
    MitraRekening(
      id: 'mitra_horeca',
      namaMitra: 'Horeca',
      bank: 'Mandiri',
      atasNama: 'Horeca',
      kategoriDefault: 'Beli Bahan Baku',
      tagLabel: 'Horeca',
      defaultKeterangan: '[Horeca] Pembelian Bahan Cup & Tutup',
    ),
    MitraRekening(
      id: 'mitra_arthamas',
      namaMitra: 'Arthamas Putra Makmur',
      bank: 'BCA',
      atasNama: 'Arthamas Putra Makmur',
      kategoriDefault: 'Beli Bahan Baku',
      tagLabel: 'Arthamas',
      defaultKeterangan: '[Arthamas] Stok Dus & Cup',
    ),
    MitraRekening(
      id: 'mitra_diar',
      namaMitra: 'Diar',
      bank: 'BCA',
      atasNama: 'Diar',
      kategoriDefault: 'Marketing & Komisi',
      tagLabel: 'Diar',
      defaultKeterangan: '[Diar] Fee Marketing Pesanan',
    ),
    MitraRekening(
      id: 'mitra_rafka',
      namaMitra: 'Rafka',
      bank: 'BCA',
      atasNama: 'Rafka Azrul',
      kategoriDefault: 'Marketing & Komisi',
      tagLabel: 'Rafka',
      defaultKeterangan: '[Rafka] Fee Marketing & Ongkir',
    ),
    MitraRekening(
      id: 'mitra_ryan',
      namaMitra: 'Ryan',
      bank: 'BCA',
      atasNama: 'Ryan Nicholas',
      kategoriDefault: 'Marketing & Komisi',
      tagLabel: 'Ryan',
      defaultKeterangan: '[Ryan] Fee Marketing Pesanan',
    ),
    MitraRekening(
      id: 'mitra_chudit',
      namaMitra: 'Om Chudit',
      bank: 'BCA',
      atasNama: 'Om Chudit',
      kategoriDefault: 'Pengembalian Modal / Dividen',
      tagLabel: 'Om Chudit',
      defaultKeterangan: '[Om Chudit] Bagi Hasil / Pembalikan Modal',
    ),
    MitraRekening(
      id: 'mitra_andre',
      namaMitra: 'Andre',
      bank: 'BCA',
      atasNama: 'Andre',
      kategoriDefault: 'Biaya Operasional',
      tagLabel: 'Andre',
      defaultKeterangan: '[Andre] Gaji / Reimburse Operasional',
    ),
    MitraRekening(
      id: 'mitra_muslim',
      namaMitra: 'Muslim',
      bank: 'BCA',
      atasNama: 'Muslim',
      kategoriDefault: 'Pengembalian Modal / Dividen',
      tagLabel: 'Muslim',
      defaultKeterangan: '[Muslim] Pembalikan Modal / Reimburse',
    ),
  ];

  List<MitraRekening> getAll() {
    final raw = _box.get(_boxKey);
    if (raw is List && raw.isNotEmpty) {
      return raw.map((e) => MitraRekening.fromJson(e as Map)).toList();
    }
    return defaultMitraList;
  }

  List<MitraRekening> getForCategory(String categoryName) {
    final all = getAll().where((m) => m.aktif).toList();
    final matched = all.where((m) => m.kategoriDefault.toLowerCase() == categoryName.trim().toLowerCase()).toList();
    return matched.isNotEmpty ? matched : all;
  }

  MitraRekening? findByNameOrTag(String query) {
    final q = query.trim().toLowerCase();
    for (final m in getAll()) {
      if (m.tagLabel.toLowerCase() == q ||
          m.namaMitra.toLowerCase() == q ||
          q.contains(m.tagLabel.toLowerCase()) ||
          q.contains(m.namaMitra.toLowerCase())) {
        return m;
      }
    }
    return null;
  }

  Future<void> saveOrUpdateMitra(MitraRekening mitra) async {
    final current = getAll().toList();
    final idx = current.indexWhere((m) => m.id == mitra.id || (m.tagLabel.isNotEmpty && m.tagLabel.toLowerCase() == mitra.tagLabel.toLowerCase()));
    if (idx >= 0) {
      current[idx] = mitra;
    } else {
      current.add(mitra);
    }
    await _box.put(_boxKey, current.map((m) => m.toJson()).toList());
    notifyListeners();
    onChanged?.call();

    try {
      if (VpsSyncClient.ready) {
        await VpsSyncClient.saveAppSetting('mitra_rekening', {
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
          'items': current.map((m) => m.toJson()).toList(),
        });
      }
    } catch (e) {
      catatGalat('simpan rekening mitra', e);
    }
  }

  Future<void> syncFromVps({Future<dynamic> Function(String key)? fetcher}) async {
    try {
      final raw = await (fetcher ?? VpsSyncClient.fetchAppSetting)('mitra_rekening');
      final itemsRaw = raw is List
          ? raw
          : (raw is Map && raw['items'] is List ? raw['items'] as List : null);
      if (itemsRaw != null && itemsRaw.isNotEmpty) {
        final loaded = itemsRaw
            .whereType<Map>()
            .map((e) => MitraRekening.fromJson(e))
            .where((m) => m.namaMitra.isNotEmpty || m.id.isNotEmpty)
            .toList();
        if (loaded.isNotEmpty) {
          await _box.put(_boxKey, loaded.map((m) => m.toJson()).toList());
          notifyListeners();
          onChanged?.call();
        }
      }
    } catch (e) {
      catatGalat('dengar rekening mitra', e);
    }
  }

  void startSync() {
    if (!VpsSyncClient.ready) return;
    unawaited(syncFromVps());
  }
}
