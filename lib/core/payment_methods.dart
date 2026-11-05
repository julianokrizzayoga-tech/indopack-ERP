// Daftar rekening/metode bayar Indopack (1:1 dengan PaymentMethodStore.kt): Firestore settings/payment_methods.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hive_ce/hive.dart';

import 'catat_galat.dart';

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
  });

  final String id, nama;

  /// MASUK, KELUAR, SEMUA
  final String tipe;

  /// TUNAI, BANK, EWALLET, QRIS, LAINNYA
  final String jenis;
  final String nomorRekening, atasNama;
  final bool aktif, utama;

  bool get tunai => jenis == 'TUNAI';

  Map<String, Object?> toMap() => {
        'id': id,
        'nama': nama,
        'tipe': tipe,
        'jenis': jenis,
        'nomorRekening': nomorRekening,
        'atasNama': atasNama,
        'aktif': aktif,
        'utama': utama,
      };

  factory PaymentMethod.fromMap(Map<dynamic, dynamic> m) => PaymentMethod(
        id: (m['id'] as String?) ?? DateTime.now().millisecondsSinceEpoch.toString(),
        nama: (m['nama'] as String?) ?? '',
        tipe: (m['tipe'] as String?) ?? 'SEMUA',
        jenis: (m['jenis'] as String?) ?? 'LAINNYA',
        nomorRekening: (m['nomorRekening'] as String?) ?? '',
        atasNama: (m['atasNama'] as String?) ?? '',
        aktif: (m['aktif'] as bool?) ?? true,
        utama: (m['utama'] as bool?) ?? false,
      );

  PaymentMethod copyWith({String? nama, String? tipe, String? jenis, String? nomorRekening, String? atasNama, bool? aktif, bool? utama}) =>
      PaymentMethod(
        id: id,
        nama: nama ?? this.nama,
        tipe: tipe ?? this.tipe,
        jenis: jenis ?? this.jenis,
        nomorRekening: nomorRekening ?? this.nomorRekening,
        atasNama: atasNama ?? this.atasNama,
        aktif: aktif ?? this.aktif,
        utama: utama ?? this.utama,
      );
}

class PaymentMethodStore {
  PaymentMethodStore(this._box);

  final Box<dynamic> _box;
  StreamSubscription<dynamic>? _sub;
  void Function()? onChanged;

  static const _defaults = [
    PaymentMethod(id: 'tunai_default', nama: 'Kas Tunai', jenis: 'TUNAI'),
    PaymentMethod(id: 'bca_default', nama: 'BCA Operasional', jenis: 'BANK', atasNama: 'PT IndoPack Lestari'),
    PaymentMethod(id: 'mandiri_default', nama: 'Mandiri Bisnis', jenis: 'BANK', atasNama: 'PT IndoPack Lestari'),
    PaymentMethod(id: 'qris_default', nama: 'QRIS', tipe: 'MASUK', jenis: 'QRIS'),
  ];

  List<PaymentMethod> get all {
    final raw = _box.get('payment_methods');
    if (raw is List && raw.isNotEmpty) return raw.map((m) => PaymentMethod.fromMap(m as Map)).toList();
    return _defaults;
  }

  int get _updatedAt => (_box.get('payment_methods_updated') as int?) ?? 0;

  /// Rekening Utama yang aktif (satu untuk semua HP), null bila belum ditandai.
  PaymentMethod? get utama => all.where((m) => m.utama && m.aktif).firstOrNull;

  List<PaymentMethod> untuk(String tipe) =>
      all.where((m) => m.aktif && (m.tipe == 'SEMUA' || m.tipe.toUpperCase() == tipe.toUpperCase())).toList();

  Future<void> save(List<PaymentMethod> methods) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _simpanLokal(methods, now);
    try {
      await FirebaseFirestore.instance.collection('settings').doc('payment_methods').set({
        'updatedAt': now,
        'items': methods.map((m) => m.toMap()).toList(),
      });
    } catch (e) {
      catatGalat('simpan rekening', e);
    }
  }

  Future<void> _simpanLokal(List<PaymentMethod> methods, int updatedAt) async {
    await _box.put('payment_methods', methods.map((m) => m.toMap()).toList());
    await _box.put('payment_methods_updated', updatedAt);
    onChanged?.call();
  }

  void startSync() {
    _sub?.cancel();
    try {
      _sub = FirebaseFirestore.instance.collection('settings').doc('payment_methods').snapshots().listen((s) {
        if (!s.exists) return;
        final remote = (s.data()?['updatedAt'] as num?)?.toInt() ?? 0;
        final items = s.data()?['items'];
        if (remote > _updatedAt && items is List && items.isNotEmpty) {
          _simpanLokal(items.map((m) => PaymentMethod.fromMap(m as Map)).toList(), remote);
        }
      }, onError: (Object e) => catatGalat('dengar rekening', e));
    } catch (e) {
      catatGalat('dengar rekening', e);
    }
  }

  void stop() => _sub?.cancel();
}
