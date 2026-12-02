import 'dart:async';

import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import 'catat_galat.dart';
import 'entities.dart';
import 'opname.dart';
import 'tindak_lanjut.dart';
import 'firestore_sync_manager.dart';
import 'indopack_repository.dart';
import 'vps_sync_client.dart';

typedef _Table = ({
  List<Object?> Function() dump,
  void Function(List<dynamic> rows) load,
});

/// Penyimpanan permanen di HP (Hive: file di Android/iOS, IndexedDB di web) + pengiriman perubahan ke Firestore.
/// Setiap perubahan tabel dicatat oleh [ChangeLog]; sesaat kemudian semua yang berubah disimpan dan dikirim.
class LocalDb {
  LocalDb._(this.db, this._box);

  final AppDatabase db;
  final Box<dynamic> _box;
  Timer? _timer;
  Future<void> _flushTerakhir = Future.value();

  static LocalDb? _aktif;
  static var _pendengarTerpasang = false;
  static const _kunciGalat = 'galat_tercatat';
  static const _kunciAntrean = 'antrean_kirim_ulang';

  /// Galat dan antrean kirim ulang bertahan walau app ditutup.
  void _pasangCatatanGalat() {
    _aktif = this;
    daftarGalat.value = [
      for (final m in (_box.get(_kunciGalat) as List?) ?? const [])
        GalatTercatat.fromJson(m as Map),
    ];
    antreanKirimUlang.value = [
      for (final m in (_box.get(_kunciAntrean) as List?) ?? const [])
        BarisGagal.fromJson(m as Map),
    ];
    saatBarisGagal = (b) => _aktif?._kembalikanSelisihStok(b);
    if (_pendengarTerpasang) return;
    _pendengarTerpasang = true;
    daftarGalat.addListener(
      () => _aktif?._simpanCatatan(
        _kunciGalat,
        daftarGalat.value.map((g) => g.toJson()).toList(),
      ),
    );
    antreanKirimUlang.addListener(
      () => _aktif?._simpanCatatan(
        _kunciAntrean,
        antreanKirimUlang.value.map((b) => b.toJson()).toList(),
      ),
    );
  }

  void _simpanCatatan(String kunci, List<Object?> isi) {
    if (_box.isOpen) unawaited(_box.put(kunci, isi));
  }

  void _kembalikanSelisihStok(BarisGagal b) {
    final p = db.store.products[b.key];
    if (b.table != 'products' || b.delta == 0 || p == null) return;
    _silent(
      'products',
      () => db.store.products[b.key] = p.copyWith(
        stokTersinkron: p.stokTersinkron - b.delta,
      ),
    );
    _schedule();
  }

  /// Kirim lagi semua baris yang pernah ditolak server. Yang masih ditolak kembali masuk antrean.
  Future<void> kirimUlang() async {
    final antrean = antreanKirimUlang.value;
    antreanKirimUlang.value = const [];
    bersihkanGalat();
    final log = db.log;
    for (final b in antrean) {
      (b.hapus ? log.removed : log.upsert)
          .putIfAbsent(b.table, () => {})
          .add(b.key);
    }
    await flush();
  }

  /// Kotak Hive yang sama, untuk pengaturan kecil (rekening, template) di luar tabel.
  Box<dynamic> get box => _box;

  /// Dipanggil setelah data berubah (lokal maupun dari Firestore), untuk menggambar ulang layar.
  void Function()? onChanged;

  /// [path] hanya untuk tes; di app, Hive memilih folder sendiri.
  static Future<LocalDb> open(
    AppDatabase db, {
    String boxName = 'gudangku',
    String? path,
  }) async {
    if (path != null) {
      Hive.init(path);
    } else {
      await Hive.initFlutter();
    }
    final local = LocalDb._(db, await Hive.openBox<dynamic>(boxName));
    VpsSyncClient.outboxBox = local._box;
    local._load();
    local._pasangCatatanGalat();
    db.log.fromRemote = () => FirestoreSyncManager.isApplyingRemoteChanges;
    db.log.onChange = local._schedule;
    return local;
  }

  late final Map<String, _Table> _tables = {
    'products': _map(
      db.store.products,
      (e) => e.toJson(),
      productEntityFromJson,
      (e) => e.kodeBarang,
    ),
    'customers': _map(
      db.store.customers,
      (e) => e.toJson(),
      customerEntityFromJson,
      (e) => e.id,
    ),
    'invoices': _map(
      db.store.invoices,
      (e) => e.toJson(),
      invoiceEntityFromJson,
      (e) => e.id,
    ),
    'invoiceItems': _map(
      db.store.invoiceItems,
      (e) => e.toJson(),
      invoiceItemEntityFromJson,
      (e) => e.id,
    ),
    'payments': _map(
      db.store.payments,
      (e) => e.toJson(),
      paymentEntityFromJson,
      (e) => e.id,
    ),
    'suratJalans': _map(
      db.store.suratJalans,
      (e) => e.toJson(),
      suratJalanEntityFromJson,
      (e) => e.id,
    ),
    'cashflowTransactions': _map(
      db.store.cashflowTransactions,
      (e) => e.toJson(),
      cashflowTransactionEntityFromJson,
      (e) => e.id,
    ),
    'hutangPiutangs': _map(
      db.store.hutangPiutangs,
      (e) => e.toJson(),
      hutangPiutangEntityFromJson,
      (e) => e.id,
    ),
    'productionTasks': _map(
      db.store.productionTasks,
      (e) => e.toJson(),
      productionTaskEntityFromJson,
      (e) => e.id,
    ),
    'suppliers': _map(
      db.store.suppliers,
      (e) => e.toJson(),
      supplierEntityFromJson,
      (e) => e.id,
    ),
    'purchaseOrders': _map(
      db.store.purchaseOrders,
      (e) => e.toJson(),
      purchaseOrderEntityFromJson,
      (e) => e.id,
    ),
    'purchaseOrderItems': _map(
      db.store.purchaseOrderItems,
      (e) => e.toJson(),
      purchaseOrderItemEntityFromJson,
      (e) => e.id,
    ),
    'returBarangs': _map(
      db.store.returBarangs,
      (e) => e.toJson(),
      returBarangEntityFromJson,
      (e) => e.id,
    ),
    'jurnals': _map(
      db.store.jurnals,
      (e) => e.toJson(),
      jurnalEntityFromJson,
      (e) => e.id,
    ),
    'jurnalBaris': _list(
      db.store.jurnalBaris,
      (e) => e.toJson(),
      jurnalBarisEntityFromJson,
    ),
    'prospeks': _map(
      db.store.prospeks,
      (e) => e.toJson(),
      prospekEntityFromJson,
      (e) => e.id,
    ),
    'karyawans': _map(
      db.store.karyawans,
      (e) => e.toJson(),
      karyawanEntityFromJson,
      (e) => e.id,
    ),
    'penawaranSuppliers': _map(
      db.store.penawaranSuppliers,
      (e) => e.toJson(),
      penawaranSupplierEntityFromJson,
      (e) => e.id,
    ),
    'aktivitas': _map(
      db.store.aktivitas,
      (e) => e.toJson(),
      aktivitasFromJson,
      (e) => e.id,
    ),
    'permintaanOpname': _map(
      db.store.permintaanOpname,
      (e) => e.toJson(),
      permintaanOpnameFromJson,
      (e) => e.id,
    ),
    'hppCustomers': _map(
      db.store.hppCustomers,
      (e) => e.toJson(),
      hppCustomerEntityFromJson,
      (e) => e.id,
    ),
    'productBoms': _map(
      db.store.productBoms,
      (e) => e.toJson(),
      productBomEntityFromJson,
      (e) => e.kodeBarang,
    ),
    'companyProfile': (
      dump: () => [
        if (db.store.companyProfile != null) db.store.companyProfile!.toJson(),
      ],
      load: (rows) {
        if (rows.isNotEmpty) {
          db.store.companyProfile = companyProfileEntityFromJson(
            _row(rows.first),
          );
        }
      },
    ),
    'stockMovements': _list(
      db.stockMovements,
      (e) => e.toJson(),
      stockMovementEntityFromJson,
    ),
    'stockBatches': _list(
      db.stockBatches,
      (e) => e.toJson(),
      stockBatchEntityFromJson,
    ),
    'priceHistories': _list(
      db.priceHistories,
      (e) => e.toJson(),
      priceHistoryEntityFromJson,
    ),
    'activityLogs': _list(
      db.activityLogs,
      (e) => e.toJson(),
      activityLogEntityFromJson,
    ),
    'bankMutations': _list(
      db.bankMutations,
      (e) => e.toJson(),
      bankMutationEntityFromJson,
    ),
    'specialPrices': _map(
      db.specialPrices,
      (e) => e.toJson(),
      customerSpecialPriceEntityFromJson,
      (e) => e.id,
    ),
    'taskInvoiceRefs': _list(
      db.taskInvoiceRefs,
      (e) => e.toJson(),
      productionTaskInvoiceCrossRefFromJson,
    ),
    'masterLookups': _list(
      db.masterLookups,
      (e) => e.toJson(),
      masterLookupEntityFromJson,
    ),
    // Tiga tabel ini hanya di HP, sama dengan app Kotlin (tidak ada koleksi Firestore-nya).
    'initialBalances': _map(
      db.initialBalances,
      (e) => e.toJson(),
      initialBalanceEntityFromJson,
      (e) => e.id.toString(),
    ),
    'expenses': _map(
      db.expenses,
      (e) => e.toJson(),
      expenseEntityFromJson,
      (e) => e.id,
    ),
    'cashflowCategories': _map(
      db.cashflowCategories,
      (e) => e.toJson(),
      cashflowCategoryEntityFromJson,
      (e) => e.id,
    ),
  };

  static Map<String, dynamic> _row(Object? r) =>
      Map<String, dynamic>.from(r! as Map);

  static _Table _map<V>(
    Map<String, V> map,
    Map<String, Object?> Function(V) to,
    V Function(Map<String, dynamic>) from,
    String Function(V) key,
  ) => (
    dump: () => map.values.map(to).toList(),
    load: (rows) {
      for (final r in rows) {
        final v = from(_row(r));
        map[key(v)] = v;
      }
    },
  );

  static _Table _list<V>(
    List<V> list,
    Map<String, Object?> Function(V) to,
    V Function(Map<String, dynamic>) from,
  ) => (
    dump: () => list.map(to).toList(),
    load: (rows) => list.addAll(rows.map((r) => from(_row(r)))),
  );

  void _load() {
    db.log.loading = true;
    try {
      for (final e in _tables.entries) {
        final rows = _box.get(e.key);
        if (rows is List) e.value.load(rows);
      }
    } finally {
      db.log.loading = false;
    }
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 300), flush);
  }

  /// Kirim perubahan ke Firestore lalu simpan tabel yang berubah ke HP.
  Future<void> flush() {
    _timer?.cancel();
    final berikutnya = _flushTerakhir.then(
      (_) => _flushTabel(),
      onError: (Object _, StackTrace _) => _flushTabel(),
    );
    _flushTerakhir = berikutnya;
    return berikutnya;
  }

  Future<void> _flushTabel() async {
    if (!_box.isOpen) {
      return; // jadwal simpan yang tersisa sesudah database ditutup
    }
    _push();
    final log = db.log;
    final tables = log.tablesToSave.toList();
    log.tablesToSave.clear();
    try {
      for (final t in tables) {
        final table = _tables[t];
        if (table != null) await _box.put(t, table.dump());
      }
    } catch (_) {
      log.tablesToSave.addAll(tables);
      rethrow;
    }
    onChanged?.call();
  }

  /// Muat ulang seluruh isi database lokal dari box Hive ke memori (dipakai saat restore backup).
  Future<void> reload() async {
    _timer?.cancel();
    db.store.clear();
    db.stockMovements.clear();
    db.stockBatches.clear();
    db.priceHistories.clear();
    db.activityLogs.clear();
    db.bankMutations.clear();
    db.specialPrices.clear();
    db.taskInvoiceRefs.clear();
    db.masterLookups.clear();
    db.initialBalances.clear();
    db.expenses.clear();
    db.cashflowCategories.clear();
    _load();
    onChanged?.call();
  }

  /// Ubah data tanpa dianggap perubahan baru untuk dikirim (tetap disimpan ke HP).
  void _silent(String table, void Function() change) {
    final prev = db.log.fromRemote;
    db.log.fromRemote = () => true;
    try {
      change();
    } finally {
      db.log.fromRemote = prev;
    }
    db.log.tablesToSave.add(table);
  }

  void _push() {
    final log = db.log;
    final up = {for (final e in log.upsert.entries) e.key: e.value.toList()};
    final rm = {for (final e in log.removed.entries) e.key: e.value.toList()};
    log.upsert.clear();
    log.removed.clear();
    final s = db.store;
    final poIds = <String>{};

    for (final MapEntry(key: table, value: keys) in up.entries) {
      for (final k in keys) {
        kirimBaris(table, k, () {
          switch (table) {
            case 'products':
              final p = s.products[k];
              if (p == null) break;
              // Stok dikirim sebagai selisih sejak sinkron terakhir (FieldValue.increment), sama dengan app Kotlin.
              final selisih = p.stockQty - p.stokTersinkron;
              kirimBaris(
                table,
                k,
                delta: selisih,
                () => FirestoreSyncManager.syncProduct(p, selisih),
              );
              _silent(
                'products',
                () => s.products[k] = p.copyWith(stokTersinkron: p.stockQty),
              );
            case 'customers':
              final v = s.customers[k];
              if (v != null) FirestoreSyncManager.syncCustomer(v);
            case 'invoices':
              final v = s.invoices[k];
              if (v != null) {
                FirestoreSyncManager.syncInvoice(
                  v,
                  customer: s.customers[v.customerId],
                  items: s.invoiceItems.values
                      .where((item) => item.invoiceId == v.id)
                      .toList(),
                );
              }
            case 'invoiceItems':
              final v = s.invoiceItems[k];
              if (v != null) {
                FirestoreSyncManager.syncInvoiceItem(v);
                final invoice = s.invoices[v.invoiceId];
                if (invoice != null) {
                  FirestoreSyncManager.syncInvoice(
                    invoice,
                    customer: s.customers[invoice.customerId],
                    items: s.invoiceItems.values
                        .where((item) => item.invoiceId == invoice.id)
                        .toList(),
                  );
                }
              }
            case 'payments':
              final v = s.payments[k];
              if (v != null) FirestoreSyncManager.syncPayment(v);
            case 'suratJalans':
              final v = s.suratJalans[k];
              if (v != null) FirestoreSyncManager.syncSuratJalan(v);
            case 'cashflowTransactions':
              final v = s.cashflowTransactions[k];
              if (v != null) FirestoreSyncManager.syncCashflowTransaction(v);
            case 'hutangPiutangs':
              final v = s.hutangPiutangs[k];
              if (v != null) FirestoreSyncManager.syncHutangPiutang(v);
            case 'productionTasks':
              final v = s.productionTasks[k];
              if (v != null) FirestoreSyncManager.syncProductionTask(v);
            case 'suppliers':
              final v = s.suppliers[k];
              if (v != null) FirestoreSyncManager.syncSupplier(v);
            case 'purchaseOrders':
              poIds.add(k);
            case 'purchaseOrderItems':
              final v = s.purchaseOrderItems[k];
              if (v != null) poIds.add(v.poId);
            case 'returBarangs':
              final v = s.returBarangs[k];
              if (v != null) FirestoreSyncManager.syncReturBarang(v);
            case 'jurnals':
              final v = s.jurnals[k];
              if (v != null) {
                FirestoreSyncManager.syncJurnal(
                  v,
                  s.jurnalBaris.where((b) => b.jurnalId == v.id).toList(),
                );
              }
            case 'prospeks':
              final v = s.prospeks[k];
              if (v != null) FirestoreSyncManager.syncProspek(v);
            case 'karyawans':
              final v = s.karyawans[k];
              if (v != null) FirestoreSyncManager.syncKaryawan(v);
            case 'penawaranSuppliers':
              final v = s.penawaranSuppliers[k];
              if (v != null) {
                FirestoreSyncManager.syncDoc(
                  'penawaran_supplier',
                  v.id,
                  v.toFirestoreMap(),
                );
              }
            case 'permintaanOpname':
              final v = s.permintaanOpname[k];
              if (v != null) {
                FirestoreSyncManager.syncDoc(
                  'opname_permintaan',
                  v.id,
                  v.toFirestoreMap(),
                );
              }
            case 'aktivitas':
              final v = s.aktivitas[k];
              if (v != null) {
                FirestoreSyncManager.syncDoc(
                  'aktivitas',
                  v.id,
                  v.toFirestoreMap(),
                );
              }
            case 'hppCustomers':
              final v = s.hppCustomers[k];
              if (v != null) FirestoreSyncManager.syncHppCustomer(v);
            case 'productBoms':
              final v = s.productBoms[k];
              if (v != null) FirestoreSyncManager.syncHppStandar(v);
            case 'companyProfile':
              final v = s.companyProfile;
              if (v != null) FirestoreSyncManager.syncCompanyProfile(v);
          }
        });
      }
    }
    for (final id in poIds) {
      final po = s.purchaseOrders[id];
      if (po != null) {
        kirimBaris(
          'purchaseOrders',
          id,
          () => FirestoreSyncManager.syncPurchaseOrder(po, s.getPoItems(id)),
        );
      }
    }

    for (final MapEntry(key: table, value: keys) in rm.entries) {
      for (final k in keys) {
        kirimBaris(table, k, hapus: true, () {
          switch (table) {
            case 'products':
              FirestoreSyncManager.deleteProductFromCloud(k);
            case 'invoices':
              FirestoreSyncManager.deleteInvoiceFromCloud(k);
            case 'invoiceItems':
              FirestoreSyncManager.deleteDocFromCloud('invoice_items', k);
            case 'customers':
              FirestoreSyncManager.deleteCustomerFromCloud(k);
            case 'hutangPiutangs':
              FirestoreSyncManager.deleteHutangPiutangFromCloud(k);
            case 'suppliers':
              FirestoreSyncManager.deleteSupplierFromCloud(k);
            case 'purchaseOrders':
              FirestoreSyncManager.deleteDocFromCloud('purchase_orders', k);
            case 'productionTasks':
              FirestoreSyncManager.deleteProductionTaskFromCloud(k);
            case 'returBarangs':
              FirestoreSyncManager.deleteReturBarangFromCloud(k);
            case 'prospeks':
              FirestoreSyncManager.deleteProspekFromCloud(k);
            case 'hppCustomers':
              FirestoreSyncManager.deleteHppCustomerFromCloud(k);
            case 'productBoms':
              FirestoreSyncManager.deleteHppStandarFromCloud(k);
            // Pembayaran, kas, surat jalan dan jurnal tidak pernah dihapus dari cloud (koreksi lewat transaksi balik).
          }
        });
      }
    }
  }
}
