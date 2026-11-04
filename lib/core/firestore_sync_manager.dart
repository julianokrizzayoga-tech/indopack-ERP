// FirestoreSyncManager (Flutter) — 1:1 dengan com.gudangku.admin.sync.FirestoreSyncManager di Kotlin.
// Menggunakan nama koleksi dan nama field yang SAMA PERSIS agar Kotlin & Flutter
// bisa berjalan berbarengan di database `indopack-lestari` tanpa merusak data.
import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_manager.dart';
import 'entities.dart';
import 'opname.dart';
import 'tindak_lanjut.dart';

/// Stok gabungan: nilai cloud + perubahan lokal yang belum terkirim
/// (`stok lokal - stok terakhir yang sama dengan cloud`).
int gabungStok({
  required int remote,
  int? lokal,
  int? lokalTersinkron,
}) {
  return remote + ((lokal ?? 0) - (lokalTersinkron ?? lokal ?? 0));
}

class SyncSummary {
  final int products;
  final int customers;
  final int invoices;
  final int payments;
  final int suratJalan;
  final int cashflow;
  final int debts;
  final int suppliers;
  final int productionTasks;
  final int returBarang;

  const SyncSummary({
    this.products = 0,
    this.customers = 0,
    this.invoices = 0,
    this.payments = 0,
    this.suratJalan = 0,
    this.cashflow = 0,
    this.debts = 0,
    this.suppliers = 0,
    this.productionTasks = 0,
    this.returBarang = 0,
  });

  int get totalDocuments =>
      products +
      customers +
      invoices +
      payments +
      suratJalan +
      cashflow +
      debts +
      suppliers +
      productionTasks +
      returBarang;
}

/// Kontrak penyimpanan lokal (AppDatabase) yang disinkronkan oleh FirestoreSyncManager.
abstract class LocalSyncStore {
  ProductEntity? getProductByKode(String kodeBarang);
  void upsertProduct(ProductEntity product);
  void deleteProduct(String kodeBarang);

  InvoiceEntity? getInvoiceById(String id);
  void upsertInvoice(InvoiceEntity invoice);
  void deleteInvoice(String id);

  InvoiceItemEntity? getInvoiceItemById(String id);
  void upsertInvoiceItems(List<InvoiceItemEntity> items);
  void deleteItemsByInvoice(String invoiceId);

  void upsertPayment(PaymentEntity payment);
  void upsertSuratJalan(SuratJalanEntity sj);
  void upsertCashflowTransaction(CashflowTransactionEntity tx);
  void upsertCustomer(CustomerEntity customer);
  void deleteCustomer(String id);

  void upsertHutangPiutang(HutangPiutangEntity hp);
  void deleteHutangPiutangById(String id);

  SupplierEntity? getSupplierById(String id);
  void upsertSupplier(SupplierEntity supplier);
  void deleteSupplier(String id);

  ProductionTaskEntity? getProductionTaskById(String id);
  void upsertProductionTask(ProductionTaskEntity task);
  void deleteProductionTask(String id);

  ReturBarangEntity? getReturById(String id);
  void upsertRetur(ReturBarangEntity retur);
  void deleteRetur(String id);

  void upsertJurnal(JurnalEntity jurnal, List<JurnalBarisEntity> baris);

  void upsertProspek(ProspekEntity prospek);
  void deleteProspekById(String id);

  void upsertKaryawan(KaryawanEntity k);
  void deleteKaryawanById(String id);

  void upsertPenawaranSupplier(PenawaranSupplierEntity p);
  void deletePenawaranSupplierById(String id);

  void upsertAktivitas(AktivitasEntity a);
  void deleteAktivitasById(String id);

  void upsertPermintaanOpname(PermintaanOpname p);
  void deletePermintaanOpnameById(String id);

  void upsertHppCustomer(HppCustomerEntity hpp);
  void deleteHppCustomerById(String id);

  void upsertProductBom(ProductBomEntity bom);
  void deleteProductBomByKode(String kodeBarang);

  List<PurchaseOrderEntity> getAllPurchaseOrders();
  List<PurchaseOrderItemEntity> getPoItems(String poId);
  void upsertPurchaseOrder(PurchaseOrderEntity po, List<PurchaseOrderItemEntity> items);

  void saveCompanyProfile(CompanyProfileEntity profile);
  void purgeOperationalTables();
}

/// Field profil berupa daftar baris "kunci|..." (kunci = kolom pertama) yang digabung per baris saat sinkron.
const daftarBarisProfil = {'daftarMesin', 'daftarKendaraan', 'daftarKemasan', 'aturanEkspedisi', 'aturanMutasi', 'riwayatBerhenti', 'provinsiGratis'};

/// Gabung 3 arah per baris: perubahan HP ini (lokal dibanding dasar) diterapkan ke versi awan terbaru,
/// jadi dua admin yang mengubah item berbeda tidak saling menghapus. Urutan mengikuti lokal, lalu baris baru dari awan.
String gabungBaris(String dasar, String lokal, String awan) {
  Map<String, String> peta(String t) => {for (final b in t.split('\n')) if (b.trim().isNotEmpty) b.split('|').first: b};
  final d = peta(dasar), l = peta(lokal), hasil = peta(awan);
  for (final e in l.entries) {
    if (d[e.key] != e.value) hasil[e.key] = e.value;
  }
  for (final k in d.keys) {
    if (!l.containsKey(k)) hasil.remove(k);
  }
  final urut = [...l.keys.where(hasil.containsKey), ...hasil.keys.where((k) => !l.containsKey(k))];
  return urut.map((k) => hasil[k]!).join('\n');
}

class FirestoreSyncManager {
  static final List<StreamSubscription<dynamic>> _listeners = [];

  /// Versi profil terakhir yang diketahui di awan; dasar untuk kirim field yang berubah saja.
  static Map<String, dynamic>? _profilAwan;
  static bool isListening = false;
  static bool isApplyingRemoteChanges = false;

  /// Nonaktifkan panggilan jaringan saat unit test murni berjalan.
  static bool disableCloudForTesting = false;

  static FirebaseFirestore? _tryFirestore() {
    if (disableCloudForTesting) return null;
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  /// Ambil urutan nomor dokumen berikutnya dari server (transaksi Firestore di `system/nomor_<kunci>`).
  /// [minimal] = urutan terbesar di perangkat ini, supaya penghitung baru tidak mulai dari 1.
  /// Mengembalikan `null` kalau offline / gagal: pemanggil memakai nomor lokal.
  static Future<int?> ambilUrutanNomor(String kunci, int minimal) async {
    final fs = _tryFirestore();
    if (fs == null) return null;
    try {
      final ref = fs.collection('system').doc('nomor_$kunci');
      return await fs
          .runTransaction<int>((tx) async {
            final snap = await tx.get(ref);
            final current = (snap.data()?['seq'] as num?)?.toInt() ?? 0;
            final berikut = math.max(current, minimal) + 1;
            tx.set(ref, {'seq': berikut});
            return berikut;
          })
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      return null;
    }
  }

  static ProductEntity mergeRemoteProduct(
    ProductEntity remote,
    Map<String, dynamic> rawData,
    ProductEntity? lokal,
  ) {
    final mergedStock = gabungStok(
      remote: remote.stockQty,
      lokal: lokal?.stockQty,
      lokalTersinkron: lokal?.stokTersinkron,
    );
    final archived = rawData.containsKey('isArchived')
        ? remote.isArchived
        : (lokal?.isArchived ?? false);
    return remote.copyWith(
      stockQty: mergedStock,
      stokTersinkron: remote.stockQty,
      isArchived: archived,
    );
  }

  /// Memulai pemantauan real-time untuk seluruh koleksi di Cloud Firestore `indopack-lestari`.
  static Future<void> startRealtimeSync(LocalSyncStore store) async {
    if (isListening) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    isListening = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey('first_sync_timestamp')) {
        await prefs.setInt('first_sync_timestamp', DateTime.now().millisecondsSinceEpoch);
      }
    } catch (_) {}

    // Reset data uji dari owner diterapkan dulu, sebelum app mengunggah ulang data lokal ke cloud.
    try {
      await _terapkanReset((await fs.collection('system').doc('meta').get().timeout(const Duration(seconds: 5))).data(), store);
    } catch (_) {}

    try {
      // 1. Listen Products
      _listeners.add(
        fs.collection('products').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              final data = change.doc.data();
              if (data == null) continue;
              final remote = ProductEntity.fromFirestore(change.doc.id, data);
              final lokal = store.getProductByKode(remote.kodeBarang);
              store.upsertProduct(mergeRemoteProduct(remote, data, lokal));
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 2. Listen Invoices
      _listeners.add(
        fs.collection('invoices').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type == DocumentChangeType.removed) {
                final existing = store.getInvoiceById(change.doc.id);
                if (existing != null && existing.statusApproval == 'Draft') {
                  store.deleteItemsByInvoice(existing.id);
                  store.deleteInvoice(existing.id);
                }
                continue;
              }
              final data = change.doc.data();
              if (data == null) continue;
              final local = store.getInvoiceById(change.doc.id);
              store.upsertInvoice(
                InvoiceEntity.fromFirestore(change.doc.id, data, local: local),
              );
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 3. Listen Invoice Items
      _listeners.add(
        fs.collection('invoice_items').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            final items = <InvoiceItemEntity>[];
            for (final change in snapshot.docChanges) {
              final data = change.doc.data();
              if (data == null) continue;
              final local = store.getInvoiceItemById(change.doc.id);
              items.add(
                InvoiceItemEntity.fromFirestore(change.doc.id, data, local: local),
              );
            }
            if (items.isNotEmpty) store.upsertInvoiceItems(items);
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 4. Listen Payments
      _listeners.add(
        fs.collection('payments').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              final data = change.doc.data();
              if (data == null) continue;
              store.upsertPayment(PaymentEntity.fromFirestore(change.doc.id, data));
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 5. Listen Surat Jalan
      _listeners.add(
        fs.collection('surat_jalan').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              final data = change.doc.data();
              if (data == null) continue;
              store.upsertSuratJalan(SuratJalanEntity.fromFirestore(change.doc.id, data));
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 6. Listen Cashflow Transactions
      _listeners.add(
        fs.collection('cashflow_transactions').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              final data = change.doc.data();
              if (data == null) continue;
              store.upsertCashflowTransaction(
                CashflowTransactionEntity.fromFirestore(change.doc.id, data),
              );
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 7. Listen Customers
      _listeners.add(
        fs.collection('customers').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              final data = change.doc.data();
              if (data == null) continue;
              store.upsertCustomer(CustomerEntity.fromFirestore(change.doc.id, data));
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 8. Listen Debts
      _listeners.add(
        fs.collection('debts').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type == DocumentChangeType.removed) {
                store.deleteHutangPiutangById(change.doc.id);
              } else {
                final data = change.doc.data();
                if (data == null) continue;
                store.upsertHutangPiutang(
                  HutangPiutangEntity.fromFirestore(change.doc.id, data),
                );
              }
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 9. Listen Suppliers
      _listeners.add(
        fs.collection('suppliers').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type == DocumentChangeType.removed) {
                store.deleteSupplier(change.doc.id);
              } else {
                final data = change.doc.data();
                if (data == null) continue;
                store.upsertSupplier(SupplierEntity.fromFirestore(change.doc.id, data));
              }
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 10. Listen Production Tasks
      _listeners.add(
        fs.collection('production_tasks').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type == DocumentChangeType.removed) {
                store.deleteProductionTask(change.doc.id);
              } else {
                final data = change.doc.data();
                if (data == null) continue;
                store.upsertProductionTask(
                  ProductionTaskEntity.fromFirestore(change.doc.id, data),
                );
              }
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 11. Listen Retur Barang
      _listeners.add(
        fs.collection('retur_barang').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type == DocumentChangeType.removed) {
                store.deleteRetur(change.doc.id);
              } else {
                final data = change.doc.data();
                if (data == null) continue;
                store.upsertRetur(ReturBarangEntity.fromFirestore(change.doc.id, data));
              }
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 11. Listen log aktivitas (300 terbaru) dari semua HP
      _listeners.add(
        fs.collection('activity_logs').orderBy('timestamp', descending: true).limit(300).snapshots().listen((snapshot) {
          final target = logAktivitas;
          if (target == null) return;
          final ada = {for (final l in target) l.id};
          for (final change in snapshot.docChanges) {
            final data = change.doc.data();
            if (change.type == DocumentChangeType.removed || data == null || ada.contains(change.doc.id)) continue;
            target.add(ActivityLogEntity.fromFirestore(change.doc.id, data));
          }
        }),
      );

      // 11b. Batch FIFO dari semua HP (Odoo: quant per lot). Sisa digabung seperti stok produk:
      // angka cloud + pemakaian di HP ini yang belum terkirim.
      _listeners.add(
        fs.collection('stock_batches').snapshots().listen((snapshot) {
          final target = batchStok;
          if (target == null) return;
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              final data = change.doc.data();
              if (change.type == DocumentChangeType.removed || data == null) continue;
              final remote = StockBatchEntity.fromFirestore(change.doc.id, data);
              final i = target.indexWhere((b) => b.id == remote.id);
              final lokal = i < 0 ? null : target[i];
              final gabung = remote.copyWith(
                qtyTersisa: gabungStok(remote: remote.qtyTersisa, lokal: lokal?.qtyTersisa, lokalTersinkron: lokal?.tersisaTersinkron),
                tersisaTersinkron: remote.qtyTersisa,
              );
              if (i < 0) {
                target.add(gabung);
              } else {
                target[i] = gabung;
              }
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 11e. Data yang hanya ditambah dari HP lain: mutasi stok, tautan tugas↔invoice, harga khusus customer.
      for (final (koleksi, terima) in [
        ('stock_movements', terimaMutasi),
        ('task_invoice_refs', terimaTautanTugas),
        ('harga_khusus', terimaHargaKhusus),
      ]) {
        _listeners.add(
          fs.collection(koleksi).snapshots().listen((snapshot) {
            if (terima == null) return;
            isApplyingRemoteChanges = true;
            try {
              for (final c in snapshot.docChanges) {
                final d = c.doc.data();
                if (c.type != DocumentChangeType.removed && d != null) terima(c.doc.id, d);
              }
            } finally {
              isApplyingRemoteChanges = false;
            }
          }, onError: (_) {}),
        );
      }

      // 11a. Listen Jurnal (create-only; tidak pernah diubah/dihapus)
      _listeners.add(
        fs.collection('jurnal').snapshots().listen((snapshot) {
          for (final change in snapshot.docChanges) {
            if (change.type == DocumentChangeType.removed) continue;
            final data = change.doc.data();
            if (data == null) continue;
            final id = change.doc.id;
            final jurnal = JurnalEntity(
              id: id,
              kunci: data['kunci'] as String? ?? '',
              versi: (data['versi'] as num?)?.toInt() ?? 1,
              tanggal: data['tanggal'] as String? ?? '',
              referensi: data['referensi'] as String? ?? '',
              keterangan: data['keterangan'] as String? ?? '',
              dibalikDari: data['dibalikDari'] as String?,
              sidikJari: data['sidikJari'] as String? ?? '',
              createdAt: (data['createdAt'] as num?)?.toInt() ??
                  DateTime.now().millisecondsSinceEpoch,
            );
            final rawBaris = (data['baris'] as List<dynamic>?) ?? const [];
            final baris = <JurnalBarisEntity>[];
            for (var i = 0; i < rawBaris.length; i++) {
              final m = rawBaris[i];
              if (m is Map) {
                baris.add(
                  JurnalBarisEntity(
                    id: '$id-$i',
                    jurnalId: id,
                    akun: m['akun'] as String? ?? '',
                    debit: (m['debit'] as num?)?.toDouble() ?? 0.0,
                    kredit: (m['kredit'] as num?)?.toDouble() ?? 0.0,
                    pesanan: m['pesanan'] as String?,
                  ),
                );
              }
            }
            store.upsertJurnal(jurnal, baris);
          }
        }, onError: (_) {}),
      );

      // 11b. Listen Purchase Orders
      _listeners.add(
        fs.collection('purchase_orders').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type != DocumentChangeType.removed) {
                final data = change.doc.data();
                if (data != null) {
                  _savePoFromCloud(store, change.doc.id, data);
                }
              }
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 11c. Listen Prospek (CRM)
      _listeners.add(
        fs.collection('prospek').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type == DocumentChangeType.removed) {
                store.deleteProspekById(change.doc.id);
                continue;
              }
              final d = change.doc.data();
              if (d == null) continue;
              store.upsertProspek(ProspekEntity.fromFirestore(change.doc.id, d));
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // Selisih opname yang menunggu ACC Owner.
      _listeners.add(
        fs.collection('opname_permintaan').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type == DocumentChangeType.removed) {
                store.deletePermintaanOpnameById(change.doc.id);
                continue;
              }
              final d = change.doc.data();
              if (d != null) store.upsertPermintaanOpname(PermintaanOpname.fromFirestore(change.doc.id, d));
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // Tugas tindak lanjut dan riwayat penagihan.
      _listeners.add(
        fs.collection('aktivitas').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type == DocumentChangeType.removed) {
                store.deleteAktivitasById(change.doc.id);
                continue;
              }
              final d = change.doc.data();
              if (d != null) store.upsertAktivitas(AktivitasEntity.fromFirestore(change.doc.id, d));
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 11f. Penawaran harga supplier (vendor pricelist).
      _listeners.add(
        fs.collection('penawaran_supplier').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type == DocumentChangeType.removed) {
                store.deletePenawaranSupplierById(change.doc.id);
                continue;
              }
              final d = change.doc.data();
              if (d != null) store.upsertPenawaranSupplier(PenawaranSupplierEntity.fromFirestore(change.doc.id, d));
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 11d. Karyawan (payroll). Aturan Firestore menolak akun operator, jadi di HP operator listener ini kosong.
      _listeners.add(
        fs.collection('karyawan').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type == DocumentChangeType.removed) {
                store.deleteKaryawanById(change.doc.id);
                continue;
              }
              final d = change.doc.data();
              if (d != null) store.upsertKaryawan(KaryawanEntity.fromFirestore(change.doc.id, d));
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 11d. Listen HPP per customer
      _listeners.add(
        fs.collection('hpp_customer').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type == DocumentChangeType.removed) {
                store.deleteHppCustomerById(change.doc.id);
                continue;
              }
              final d = change.doc.data();
              if (d == null) continue;
              final hpp = HppCustomerEntity.fromFirestore(change.doc.id, d);
              if (hpp != null) store.upsertHppCustomer(hpp);
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 11e. Listen HPP standar (product_bom)
      _listeners.add(
        fs.collection('hpp_standar').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              if (change.type == DocumentChangeType.removed) {
                store.deleteProductBomByKode(change.doc.id);
                continue;
              }
              final d = change.doc.data();
              if (d == null) continue;
              store.upsertProductBom(ProductBomEntity.fromFirestore(change.doc.id, d));
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 11g. Profil perusahaan (setelan, mesin, kendaraan, kemasan, aturan ekspedisi) dari HP lain langsung masuk.
      _listeners.add(
        fs.collection('company_profile').doc('main').snapshots().listen((snap) {
          final d = snap.data();
          if (d == null) return;
          _profilAwan = Map.of(d);
          isApplyingRemoteChanges = true;
          try {
            store.saveCompanyProfile(CompanyProfileEntity.fromFirestore(d));
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (_) {}),
      );

      // 12. Listen Global System Reset (system/meta)
      _listeners.add(
        fs.collection('system').doc('meta').snapshots().listen((snapshot) async {
          if (snapshot.exists) await _terapkanReset(snapshot.data(), store);
        }, onError: (_) {}),
      );

      unawaited(uploadLocalOnlyPurchaseOrders(store));
    } catch (_) {}
  }

  static Future<void> stopRealtimeSync() async {
    for (final sub in _listeners) {
      await sub.cancel();
    }
    _listeners.clear();
    isListening = false;
  }

  static void _savePoFromCloud(
    LocalSyncStore store,
    String id,
    Map<String, dynamic> data,
  ) {
    final nomor = data['nomorPO'] as String? ?? '';
    if (store.getAllPurchaseOrders().any((p) => p.nomorPO == nomor && p.id != id)) {
      return;
    }
    final po = PurchaseOrderEntity.fromFirestore(id, data);
    final rawItems = (data['items'] as List<dynamic>?) ?? const [];
    final items = <PurchaseOrderItemEntity>[];
    for (final raw in rawItems) {
      if (raw is Map) {
        final itemId = raw['id'] as String?;
        if (itemId == null) continue;
        items.add(
          PurchaseOrderItemEntity(
            id: itemId,
            poId: id,
            kodeBarang: raw['kodeBarang'] as String? ?? '',
            namaBarang: raw['namaBarang'] as String? ?? '',
            qty: (raw['qty'] as num?)?.toInt() ?? 0,
            hargaSatuan: (raw['hargaSatuan'] as num?)?.toDouble() ?? 0.0,
            subtotal: (raw['subtotal'] as num?)?.toDouble() ?? 0.0,
          ),
        );
      }
    }
    store.upsertPurchaseOrder(po, items);
  }

  // ═════════════════════════ PUSH KE FIRESTORE ═════════════════════════

  /// Stok dikirim sebagai selisih sejak sync terakhir lewat `FieldValue.increment` atomik, bukan angka akhir.
  static Future<void> syncProduct(ProductEntity product, int deltaStok) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      final map = product.toFirestoreMap();
      map['stockQty'] = FieldValue.increment(deltaStok);
      await fs.collection('products').doc(product.kodeBarang).set(map, SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> syncInvoice(InvoiceEntity invoice) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('invoices')
          .doc(invoice.id)
          .set(invoice.toFirestoreMap(), SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> syncInvoiceItem(InvoiceItemEntity item) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('invoice_items')
          .doc(item.id)
          .set(item.toFirestoreMap(), SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> syncPayment(PaymentEntity payment) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('payments')
          .doc(payment.id)
          .set(payment.toFirestoreMap(), SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> syncSuratJalan(SuratJalanEntity sj) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('surat_jalan')
          .doc(sj.id)
          .set(sj.toFirestoreMap(), SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> syncCashflowTransaction(CashflowTransactionEntity tx) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('cashflow_transactions')
          .doc(tx.id)
          .set(tx.toFirestoreMap(), SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> syncCustomer(CustomerEntity customer) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('customers')
          .doc(customer.id)
          .set(customer.toFirestoreMap(), SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> deleteProductFromCloud(String kodeBarang) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('products').doc(kodeBarang).delete();
    } catch (_) {}
  }

  static Future<void> deleteInvoiceFromCloud(String invoiceId) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      final items = await fs
          .collection('invoice_items')
          .where('invoiceId', isEqualTo: invoiceId)
          .get();
      for (final doc in items.docs) {
        await doc.reference.delete();
      }
      await fs.collection('invoices').doc(invoiceId).delete();
    } catch (_) {}
  }

  static Future<void> deleteDocFromCloud(String collection, String id) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection(collection).doc(id).delete();
    } catch (_) {}
  }

  static Future<void> deleteCustomerFromCloud(String customerId) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('customers').doc(customerId).delete();
    } catch (_) {}
  }

  static Future<void> syncHutangPiutang(HutangPiutangEntity item) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('debts')
          .doc(item.id)
          .set(item.toFirestoreMap(), SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> deleteHutangPiutangFromCloud(String id) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('debts').doc(id).delete();
    } catch (_) {}
  }

  static Future<void> syncSupplier(SupplierEntity supplier) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('suppliers')
          .doc(supplier.id)
          .set(supplier.toFirestoreMap(), SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> deleteSupplierFromCloud(String id) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('suppliers').doc(id).delete();
    } catch (_) {}
  }

  static Future<void> syncProductionTask(ProductionTaskEntity task) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('production_tasks')
          .doc(task.id)
          .set(task.toFirestoreMap(), SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> deleteProductionTaskFromCloud(String id) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('production_tasks').doc(id).delete();
    } catch (_) {}
  }

  /// Jurnal hanya dibuat (create-only), tidak pernah ditimpa atau dihapus (sesuai `firestore.rules`).
  /// Log aktivitas: hanya ditambah (aturan Firestore menolak ubah/hapus).
  static Future<void> syncActivityLog(ActivityLogEntity log) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('activity_logs').doc(log.id).set(log.toFirestoreMap());
    } catch (_) {}
  }

  /// Daftar log di HP; diisi app supaya log dari HP lain ikut tampil.
  static List<ActivityLogEntity>? logAktivitas;

  /// Penerima data dari HP lain (diisi app sebelum sinkron dimulai).
  static void Function(String id, Map<String, dynamic> data)? terimaMutasi, terimaTautanTugas, terimaHargaKhusus;

  /// Tulis satu dokumen apa adanya (data yang hanya ditambah atau ditimpa utuh).
  static Future<void> syncDoc(String koleksi, String id, Map<String, dynamic> data) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection(koleksi).doc(id).set(data);
    } catch (_) {}
  }

  /// Daftar batch FIFO di HP; diisi app supaya batch dari HP lain ikut masuk.
  static List<StockBatchEntity>? batchStok;

  /// Batch baru dikirim utuh ([delta] null); sesudahnya sisa dikirim sebagai selisih lewat
  /// `FieldValue.increment`, supaya pemakaian dari beberapa HP tidak saling menimpa.
  static Future<void> syncBatch(StockBatchEntity b, int? delta) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      final map = b.toFirestoreMap();
      if (delta != null) map['qtyTersisa'] = FieldValue.increment(delta);
      await fs.collection('stock_batches').doc(b.id).set(map, SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> syncJurnal(JurnalEntity jurnal, List<JurnalBarisEntity> baris) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      final ref = fs.collection('jurnal').doc(jurnal.id);
      final existing = await ref.get();
      if (!existing.exists) {
        await ref.set(jurnal.toFirestoreMap(baris));
      }
    } catch (_) {}
  }

  static Future<void> syncProspek(ProspekEntity p) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('prospek').doc(p.id).set(p.toFirestoreMap());
    } catch (_) {}
  }

  static Future<void> deleteProspekFromCloud(String id) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('prospek').doc(id).delete();
    } catch (_) {}
  }

  static Future<void> syncKaryawan(KaryawanEntity k) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('karyawan').doc(k.id).set(k.toFirestoreMap());
    } catch (_) {}
  }

  static Future<void> syncHppCustomer(HppCustomerEntity h) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('hpp_customer').doc(h.id).set(h.toFirestoreMap());
    } catch (_) {}
  }

  static Future<void> deleteHppCustomerFromCloud(String id) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('hpp_customer').doc(id).delete();
    } catch (_) {}
  }

  static Future<void> syncHppStandar(ProductBomEntity b) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('hpp_standar').doc(b.kodeBarang).set(b.toFirestoreMap());
    } catch (_) {}
  }

  static Future<void> deleteHppStandarFromCloud(String kodeBarang) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('hpp_standar').doc(kodeBarang).delete();
    } catch (_) {}
  }

  static Future<void> syncReturBarang(ReturBarangEntity retur) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('retur_barang')
          .doc(retur.id)
          .set(retur.toFirestoreMap(), SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> deleteReturBarangFromCloud(String id) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('retur_barang').doc(id).delete();
    } catch (_) {}
  }

  static Future<void> syncPurchaseOrder(
    PurchaseOrderEntity po,
    List<PurchaseOrderItemEntity> items,
  ) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('purchase_orders')
          .doc(po.id)
          .set(po.toFirestoreMap(items), SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> uploadLocalOnlyPurchaseOrders(LocalSyncStore store) async {
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      for (final po in store.getAllPurchaseOrders()) {
        final ref = fs.collection('purchase_orders').doc(po.id);
        final snap = await ref.get();
        if (!snap.exists) {
          await ref.set(po.toFirestoreMap(store.getPoItems(po.id)));
        }
      }
    } catch (_) {}
  }

  /// Kirim hanya field profil yang berubah (HP dengan data basi tidak menimpa field lain), dan gabung per baris
  /// untuk daftar (mesin, kendaraan, kemasan, aturan ekspedisi, riwayat berhenti) di dalam transaksi.
  static Future<void> syncCompanyProfile(CompanyProfileEntity profile) async {
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    final ref = fs.collection('company_profile').doc('main');
    final baru = profile.toFirestoreMap();
    try {
      var dasar = _profilAwan;
      if (dasar == null) {
        final snap = await ref.get();
        dasar = snap.data();
        if (dasar == null) {
          await ref.set(baru, SetOptions(merge: true));
          _profilAwan = {...baru};
          return;
        }
      }
      String teks(Object? v) => v is String || v is num || v is bool || v == null ? '$v' : jsonEncode(v);
      final ubah = {for (final e in baru.entries) if (teks(e.value) != teks(dasar[e.key])) e.key: e.value};
      if (ubah.isEmpty) return;
      final tulis = <String, dynamic>{};
      await fs.runTransaction((tx) async {
        final awan = (await tx.get(ref)).data() ?? const <String, dynamic>{};
        tulis
          ..clear()
          ..addAll(ubah);
        for (final k in ubah.keys.where(daftarBarisProfil.contains)) {
          tulis[k] = gabungBaris('${dasar![k] ?? ''}', '${ubah[k] ?? ''}', '${awan[k] ?? ''}');
        }
        tx.set(ref, tulis, SetOptions(merge: true));
      });
      _profilAwan = {...dasar, ...tulis};
    } catch (_) {}
  }

  /// Menarik seluruh data lengkap dari Cloud Firestore ke penyimpanan lokal.
  static Future<SyncSummary> pullAllDataFromCloud(LocalSyncStore store) async {
    final fs = _tryFirestore();
    if (fs == null) return const SyncSummary();

    isApplyingRemoteChanges = true;
    var pCount = 0;
    var cCount = 0;
    var iCount = 0;
    var payCount = 0;
    var sjCount = 0;
    var cfCount = 0;
    var dCount = 0;
    var sCount = 0;
    var prodCount = 0;
    var rCount = 0;

    try {
      // 0. Company Profile
      try {
        final cpDoc = await fs.collection('company_profile').doc('main').get();
        if (cpDoc.exists && cpDoc.data() != null) {
          _profilAwan = Map.of(cpDoc.data()!);
          store.saveCompanyProfile(CompanyProfileEntity.fromFirestore(cpDoc.data()!));
        }
      } catch (_) {}

      // 1. Products
      try {
        final snap = await fs.collection('products').get();
        for (final doc in snap.docs) {
          final data = doc.data();
          final remote = ProductEntity.fromFirestore(doc.id, data);
          final lokal = store.getProductByKode(remote.kodeBarang);
          store.upsertProduct(mergeRemoteProduct(remote, data, lokal));
          pCount++;
        }
      } catch (_) {}

      // 2. Customers
      try {
        final snap = await fs.collection('customers').get();
        for (final doc in snap.docs) {
          store.upsertCustomer(CustomerEntity.fromFirestore(doc.id, doc.data()));
          cCount++;
        }
      } catch (_) {}

      // 3. Invoices
      try {
        final snap = await fs.collection('invoices').get();
        for (final doc in snap.docs) {
          final local = store.getInvoiceById(doc.id);
          store.upsertInvoice(InvoiceEntity.fromFirestore(doc.id, doc.data(), local: local));
          iCount++;
        }
      } catch (_) {}

      // 4. Invoice Items
      try {
        final snap = await fs.collection('invoice_items').get();
        final items = <InvoiceItemEntity>[];
        for (final doc in snap.docs) {
          final local = store.getInvoiceItemById(doc.id);
          items.add(InvoiceItemEntity.fromFirestore(doc.id, doc.data(), local: local));
        }
        if (items.isNotEmpty) store.upsertInvoiceItems(items);
      } catch (_) {}

      // 5. Payments
      try {
        final snap = await fs.collection('payments').get();
        for (final doc in snap.docs) {
          store.upsertPayment(PaymentEntity.fromFirestore(doc.id, doc.data()));
          payCount++;
        }
      } catch (_) {}

      // 6. Surat Jalan
      try {
        final snap = await fs.collection('surat_jalan').get();
        for (final doc in snap.docs) {
          store.upsertSuratJalan(SuratJalanEntity.fromFirestore(doc.id, doc.data()));
          sjCount++;
        }
      } catch (_) {}

      // 7. Cashflow Transactions
      try {
        final snap = await fs.collection('cashflow_transactions').get();
        for (final doc in snap.docs) {
          store.upsertCashflowTransaction(
            CashflowTransactionEntity.fromFirestore(doc.id, doc.data()),
          );
          cfCount++;
        }
      } catch (_) {}

      // 8. Debts
      try {
        final snap = await fs.collection('debts').get();
        for (final doc in snap.docs) {
          store.upsertHutangPiutang(HutangPiutangEntity.fromFirestore(doc.id, doc.data()));
          dCount++;
        }
      } catch (_) {}

      // 9. Suppliers
      try {
        final snap = await fs.collection('suppliers').get();
        for (final doc in snap.docs) {
          store.upsertSupplier(SupplierEntity.fromFirestore(doc.id, doc.data()));
          sCount++;
        }
      } catch (_) {}

      // 10. Production Tasks
      try {
        final snap = await fs.collection('production_tasks').get();
        for (final doc in snap.docs) {
          store.upsertProductionTask(ProductionTaskEntity.fromFirestore(doc.id, doc.data()));
          prodCount++;
        }
      } catch (_) {}

      // 11. Retur Barang
      try {
        final snap = await fs.collection('retur_barang').get();
        for (final doc in snap.docs) {
          store.upsertRetur(ReturBarangEntity.fromFirestore(doc.id, doc.data()));
          rCount++;
        }
      } catch (_) {}

      // 12. Purchase Orders
      try {
        final snap = await fs.collection('purchase_orders').get();
        for (final doc in snap.docs) {
          _savePoFromCloud(store, doc.id, doc.data());
        }
      } catch (_) {}

      return SyncSummary(
        products: pCount,
        customers: cCount,
        invoices: iCount,
        payments: payCount,
        suratJalan: sjCount,
        cashflow: cfCount,
        debts: dCount,
        suppliers: sCount,
        productionTasks: prodCount,
        returBarang: rCount,
      );
    } finally {
      isApplyingRemoteChanges = false;
    }
  }

  /// Dipanggil saat owner menghapus data uji dari HP lain: kosongkan juga tabel lokal (mutasi, batch, log).
  static void Function()? saatReset;

  /// Terapkan sinyal reset `system/meta` bila lebih baru dari reset terakhir HP ini dan dari sinkron pertamanya.
  static Future<void> _terapkanReset(Map<String, dynamic>? meta, LocalSyncStore store) async {
    final remoteResetTime = (meta?['lastResetTimestamp'] as num?)?.toInt() ?? 0;
    if (remoteResetTime == 0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final localResetTime = prefs.getInt('last_local_reset_timestamp') ?? 0;
      final firstSyncTime = prefs.getInt('first_sync_timestamp') ?? 0x1fffffffffffff;
      if (remoteResetTime > math.max(localResetTime, firstSyncTime)) {
        if (saatReset != null) {
          saatReset!();
        } else {
          store.purgeOperationalTables();
        }
        await prefs.setInt('last_local_reset_timestamp', remoteResetTime);
      }
    } catch (_) {}
  }

  /// Koleksi transaksi yang dihapus saat mulai pemakaian. Profil, rekening (settings), karyawan, etalase,
  /// HPP standar, akun login, dan token notifikasi tetap.
  static const koleksiDataUji = [
    'invoices', 'invoice_items', 'payments', 'surat_jalan', 'cashflow_transactions', 'debts', 'production_tasks',
    'retur_barang', 'purchase_orders', 'stock_movements', 'stock_batches', 'task_invoice_refs', 'jurnal',
    'activity_logs', 'hpp_customer', 'prospek', 'penawaran_supplier', 'aktivitas', 'opname_permintaan',
  ];

  /// Owner: hapus data uji di cloud. Semua HP ikut mengosongkan datanya lewat sinyal `system/meta`.
  /// Nomor dokumen kembali ke 1. Stok barang jadi 0 (atau barang ikut dihapus bila [barang]).
  /// Galat dilempar (bukan ditelan) supaya owner tahu bila ada yang gagal dihapus.
  static Future<int> hapusDataUji({bool kontak = false, bool barang = false}) async {
    final fs = _tryFirestore();
    if (fs == null) throw StateError('Tidak terhubung ke server. Sambungkan internet lalu coba lagi.');
    final meta = fs.collection('system').doc('meta');
    // Aturan Firestore: jurnal & log aktivitas hanya boleh dihapus owner selama jendela ini terbuka.
    await meta.set({'resetSampai': DateTime.now().add(const Duration(minutes: 15)).millisecondsSinceEpoch}, SetOptions(merge: true));
    var n = 0;
    Future<void> hapus(Iterable<DocumentReference<Map<String, dynamic>>> refs) async {
      final l = refs.toList();
      for (var i = 0; i < l.length; i += 400) {
        final b = fs.batch();
        for (final r in l.skip(i).take(400)) {
          b.delete(r);
        }
        await b.commit();
        n += l.skip(i).take(400).length;
      }
    }

    isApplyingRemoteChanges = true;
    try {
      for (final k in [...koleksiDataUji, if (kontak) ...['customers', 'suppliers', 'harga_khusus'], if (barang) 'products']) {
        await hapus((await fs.collection(k).get()).docs.map((d) => d.reference));
      }
      await hapus((await fs.collection('system').get()).docs.where((d) => d.id.startsWith('nomor_')).map((d) => d.reference));
      if (!barang) {
        final produk = (await fs.collection('products').get()).docs;
        for (var i = 0; i < produk.length; i += 400) {
          final b = fs.batch();
          for (final d in produk.skip(i).take(400)) {
            b.update(d.reference, {'stockQty': 0});
          }
          await b.commit();
        }
      }
      final waktu = DateTime.now().millisecondsSinceEpoch;
      await meta.set({'lastResetTimestamp': waktu, 'resetBy': FirebaseAuthManager.getCurrentUserEmail(), 'resetSampai': 0}, SetOptions(merge: true));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('last_local_reset_timestamp', waktu);
    } finally {
      isApplyingRemoteChanges = false;
    }
    return n;
  }
}
