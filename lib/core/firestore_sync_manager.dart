// FirestoreSyncManager (Flutter) — 1:1 dengan com.gudangku.admin.sync.FirestoreSyncManager di Kotlin.
// Menggunakan nama koleksi dan nama field yang SAMA PERSIS agar Kotlin & Flutter
// bisa berjalan berbarengan di database `indopack-lestari` tanpa merusak data.
import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

import 'akuntansi.dart' show normalTanggal;
import 'auth_manager.dart';
import 'catat_galat.dart';
import 'entities.dart';
import 'indopack_repository.dart' show InMemorySyncStore;
import 'jadwal_produksi.dart' show Mesin;
import 'opname.dart';
import 'sync_service.dart';
export 'sync_service.dart';
import 'tindak_lanjut.dart';
import 'vps_sync_client.dart';
import 'vps_invoice_payload.dart';
import 'vps_cashflow_payload.dart';

/// Stok gabungan: nilai cloud + perubahan lokal yang belum terkirim
/// (`stok lokal - stok terakhir yang sama dengan cloud`).
int gabungStok({required int remote, int? lokal, int? lokalTersinkron}) {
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
  final List<String> failedDomains;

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
    this.failedDomains = const [],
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
  void upsertPurchaseOrder(
    PurchaseOrderEntity po,
    List<PurchaseOrderItemEntity> items,
  );

  void saveCompanyProfile(CompanyProfileEntity profile);
  void purgeOperationalTables();
}

/// Field profil berupa daftar baris "kunci|..." (kunci = kolom pertama) yang digabung per baris saat sinkron.
const daftarBarisProfil = {
  'daftarMesin',
  'daftarKendaraan',
  'daftarKemasan',
  'aturanEkspedisi',
  'aturanMutasi',
  'riwayatBerhenti',
  'provinsiGratis',
};

/// Gabung 3 arah per baris: perubahan HP ini (lokal dibanding dasar) diterapkan ke versi awan terbaru,
/// jadi dua admin yang mengubah item berbeda tidak saling menghapus. Urutan mengikuti lokal, lalu baris baru dari awan.
String gabungBaris(String dasar, String lokal, String awan) {
  Map<String, String> peta(String t) => {
    for (final b in t.split('\n'))
      if (b.trim().isNotEmpty) b.split('|').first: b,
  };
  final d = peta(dasar), l = peta(lokal), hasil = peta(awan);
  for (final e in l.entries) {
    if (d[e.key] != e.value) hasil[e.key] = e.value;
  }
  for (final k in d.keys) {
    if (!l.containsKey(k)) hasil.remove(k);
  }
  final urut = [
    ...l.keys.where(hasil.containsKey),
    ...hasil.keys.where((k) => !l.containsKey(k)),
  ];
  return urut.map((k) => hasil[k]!).join('\n');
}

class FirestoreSyncManager {
  static final List<StreamSubscription<dynamic>> _listeners = [];

  /// Versi profil terakhir yang diketahui di awan; dasar untuk kirim field yang berubah saja.
  static Map<String, dynamic>? _profilAwan;
  static bool isListening = false;
  static bool vpsSnapshotReady = false;
  static bool isApplyingRemoteChanges = false;

  /// Nonaktifkan panggilan jaringan saat unit test murni berjalan.
  static bool disableCloudForTesting = false;

  /// Hook pengujian: mencatat penulisan yang dikirim ke server Firestore.
  static void Function(
    String collection,
    String docId,
    Map<String, dynamic> data,
  )?
  onSyncWrite;

  /// Sinkronisasi URL gambar SKU dari backend VPS ke cache lokal.
  static void Function(String kodeBarang, String imageUrl)?
  onProductImageSynced;

  /// Hook pengujian: override penomoran transaksi.
  static Future<int?> Function(String kunci, int minimal)? penomoranOverride;

  /// Hook pengujian / DI (I3): arahkan operasi sinkronisasi ke implementasi SyncService lain.
  static SyncService? serviceOverride;

  /// Hook pengujian (I6): override fetch dokumen arsip on-demand.
  static Future<Map<String, dynamic>?> Function(
    String collection,
    String docId,
  )?
  ambilDokumenOverride;

  /// I6 (P3-6): Batas jendela sinkronisasi real-time untuk koleksi transaksi volume besar (bulan).
  static int bulanJendelaSinkron = 12;

  static String batasTanggalSinkron([DateTime? acuan]) {
    final now = acuan ?? DateTime.now();
    final cutoff = DateTime(now.year, now.month - bulanJendelaSinkron, now.day);
    final y = cutoff.year.toString().padLeft(4, '0');
    final m = cutoff.month.toString().padLeft(2, '0');
    final d = cutoff.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static bool masukJendelaSinkron(
    Map<String, dynamic> d, {
    String fieldTanggal = 'tanggal',
    DateTime? acuan,
    Set<String> statusAktif = const {},
  }) {
    if (statusAktif.isNotEmpty) {
      final sp = '${d['statusPesanan'] ?? ''}'.trim();
      final sa = '${d['statusApproval'] ?? ''}'.trim();
      final st = '${d['status'] ?? ''}'.trim();
      if (statusAktif.contains(sp) ||
          statusAktif.contains(sa) ||
          statusAktif.contains(st)) {
        return true;
      }
    }
    final raw = d[fieldTanggal]?.toString() ?? '';
    if (raw.trim().isEmpty) return true;
    final tgl = normalTanggal(raw);
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(tgl)) return true;
    return tgl.compareTo(batasTanggalSinkron(acuan)) >= 0;
  }

  /// I6: Ambil satu dokumen arsip di luar jendela 12 bulan secara on-demand via `get()`.
  static Future<Map<String, dynamic>?> ambilDokumen(
    String collection,
    String id,
  ) async {
    if (ambilDokumenOverride != null) {
      return ambilDokumenOverride!(collection, id);
    }
    final fs = _tryFirestore();
    if (fs == null) return null;
    try {
      final snap = await fs.collection(collection).doc(id).get();
      if (!snap.exists) return null;
      return snap.data();
    } catch (e) {
      catatGalat('ambilDokumen($collection/$id)', e);
      return null;
    }
  }

  /// I6: Ambil satu invoice arsip (di luar jendela real-time) secara on-demand via `get()`.
  static Future<InvoiceEntity?> ambilInvoiceLama(String invoiceId) async {
    final data = await ambilDokumen('invoices', invoiceId);
    if (data == null) return null;
    return InvoiceEntity.fromFirestore(invoiceId, data);
  }

  static SyncService? get _override {
    final s = serviceOverride;
    return (s != null && s is! FirestoreSyncService) ? s : null;
  }

  static FirebaseFirestore? _tryFirestore() {
    if (disableCloudForTesting || VpsSyncClient.enabled) return null;
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  /// Ambil urutan nomor dokumen berikutnya dari server (transaksi Firestore di `system/nomor_<kunci>`).
  /// [minimal] = urutan terbesar di perangkat ini, supaya penghitung baru tidak mulai dari 1.
  /// Mengembalikan `null` kalau offline / gagal: pemanggil memakai nomor lokal.
  /// Melempar galat bila ditolak rules (permission-denied), bukan diam-diam memakai nomor lokal.
  static Future<int?> ambilUrutanNomor(String kunci, int minimal) async {
    if (penomoranOverride != null) {
      try {
        return await penomoranOverride!(kunci, minimal);
      } catch (e) {
        if (e is FirebaseException && e.code == 'permission-denied' ||
            e.toString().contains('permission-denied')) {
          catatGalat('ambilUrutanNomor: nomor_$kunci', e);
          rethrow;
        }
        return null;
      }
    }
    if (_override case final s?) return s.ambilUrutanNomor(kunci, minimal);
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
    } catch (e) {
      if (e is FirebaseException && e.code == 'permission-denied' ||
          e.toString().contains('permission-denied')) {
        catatGalat('ambilUrutanNomor: nomor_$kunci', e);
        rethrow;
      }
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
    if (!disableCloudForTesting && VpsSyncClient.enabled) {
      // Jadikan snapshot server awal selesai sebelum perubahan lokal/outbox diproses.
      // Tanpa menunggu, data cache lama dapat tampil atau terkirim mendahului data VPS.
      final snapshot = await pullFromVps(store);
      if (snapshot.failedDomains.isNotEmpty) return;
      isListening = true;
      Timer? sseDebounce;
      VpsSyncClient.startRealtimeEvents((_, _, _) {
        sseDebounce?.cancel();
        sseDebounce = Timer(const Duration(milliseconds: 500), () {
          unawaited(pullFromVps(store));
        });
      });
      return;
    }
    final fs = _tryFirestore();
    if (fs == null) return;
    isListening = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey('first_sync_timestamp')) {
        await prefs.setInt(
          'first_sync_timestamp',
          DateTime.now().millisecondsSinceEpoch,
        );
      }
    } catch (e) {
      catatGalat('startRealtimeSync', e);
    }

    // Reset data uji dari owner diterapkan dulu, sebelum app mengunggah ulang data lokal ke cloud.
    try {
      await _terapkanReset(
        (await fs
                .collection('system')
                .doc('meta')
                .get()
                .timeout(const Duration(seconds: 5)))
            .data(),
        store,
      );
    } catch (e) {
      catatGalat('startRealtimeSync', e);
    }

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
        }, onError: (Object e) => catatGalat('dengar products', e)),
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
              if (!masukJendelaSinkron(
                data,
                statusAktif: const {
                  'Draft',
                  'Menunggu Persetujuan',
                  'Menunggu DP',
                  'Proses Produksi',
                  'Siap Kirim',
                  'Diproses',
                  'Belum Lunas',
                },
              )) {
                continue;
              }
              final local = store.getInvoiceById(change.doc.id);
              store.upsertInvoice(
                InvoiceEntity.fromFirestore(change.doc.id, data, local: local),
              );
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (Object e) => catatGalat('dengar invoices', e)),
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
                InvoiceItemEntity.fromFirestore(
                  change.doc.id,
                  data,
                  local: local,
                ),
              );
            }
            if (items.isNotEmpty) store.upsertInvoiceItems(items);
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (Object e) => catatGalat('dengar invoice_items', e)),
      );

      // 4. Listen Payments
      _listeners.add(
        fs.collection('payments').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              final data = change.doc.data();
              if (data == null) continue;
              store.upsertPayment(
                PaymentEntity.fromFirestore(change.doc.id, data),
              );
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (Object e) => catatGalat('dengar payments', e)),
      );

      // 5. Listen Surat Jalan
      _listeners.add(
        fs.collection('surat_jalan').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              final data = change.doc.data();
              if (data == null || !masukJendelaSinkron(data)) continue;
              store.upsertSuratJalan(
                SuratJalanEntity.fromFirestore(change.doc.id, data),
              );
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (Object e) => catatGalat('dengar surat_jalan', e)),
      );

      // 6. Listen Cashflow Transactions
      _listeners.add(
        fs.collection('cashflow_transactions').snapshots().listen(
          (snapshot) {
            isApplyingRemoteChanges = true;
            try {
              for (final change in snapshot.docChanges) {
                final data = change.doc.data();
                if (data == null || !masukJendelaSinkron(data)) continue;
                store.upsertCashflowTransaction(
                  CashflowTransactionEntity.fromFirestore(change.doc.id, data),
                );
              }
            } finally {
              isApplyingRemoteChanges = false;
            }
          },
          onError: (Object e) => catatGalat('dengar cashflow_transactions', e),
        ),
      );

      // 7. Listen Customers
      _listeners.add(
        fs.collection('customers').snapshots().listen((snapshot) {
          isApplyingRemoteChanges = true;
          try {
            for (final change in snapshot.docChanges) {
              final data = change.doc.data();
              if (data == null) continue;
              store.upsertCustomer(
                CustomerEntity.fromFirestore(change.doc.id, data),
              );
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (Object e) => catatGalat('dengar customers', e)),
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
        }, onError: (Object e) => catatGalat('dengar debts', e)),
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
                store.upsertSupplier(
                  SupplierEntity.fromFirestore(change.doc.id, data),
                );
              }
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (Object e) => catatGalat('dengar suppliers', e)),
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
        }, onError: (Object e) => catatGalat('dengar production_tasks', e)),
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
                store.upsertRetur(
                  ReturBarangEntity.fromFirestore(change.doc.id, data),
                );
              }
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (Object e) => catatGalat('dengar retur_barang', e)),
      );

      // 11. Listen log aktivitas (300 terbaru) dari semua HP
      _listeners.add(
        fs
            .collection('activity_logs')
            .orderBy('timestamp', descending: true)
            .limit(300)
            .snapshots()
            .listen((snapshot) {
              final target = logAktivitas;
              if (target == null) return;
              final ada = {for (final l in target) l.id};
              for (final change in snapshot.docChanges) {
                final data = change.doc.data();
                if (change.type == DocumentChangeType.removed ||
                    data == null ||
                    ada.contains(change.doc.id)) {
                  continue;
                }
                target.add(
                  ActivityLogEntity.fromFirestore(change.doc.id, data),
                );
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
              if (change.type == DocumentChangeType.removed || data == null) {
                continue;
              }
              final remote = StockBatchEntity.fromFirestore(
                change.doc.id,
                data,
              );
              final i = target.indexWhere((b) => b.id == remote.id);
              final lokal = i < 0 ? null : target[i];
              final gabung = remote.copyWith(
                qtyTersisa: gabungStok(
                  remote: remote.qtyTersisa,
                  lokal: lokal?.qtyTersisa,
                  lokalTersinkron: lokal?.tersisaTersinkron,
                ),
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
        }, onError: (Object e) => catatGalat('dengar stock_batches', e)),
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
                if (c.type != DocumentChangeType.removed && d != null) {
                  terima(c.doc.id, d);
                }
              }
            } finally {
              isApplyingRemoteChanges = false;
            }
          }, onError: (Object e) => catatGalat('dengar $koleksi', e)),
        );
      }

      // 11a. Listen Jurnal (create-only; tidak pernah diubah/dihapus)
      _listeners.add(
        fs.collection('jurnal').snapshots().listen((snapshot) {
          for (final change in snapshot.docChanges) {
            if (change.type == DocumentChangeType.removed) continue;
            final data = change.doc.data();
            if (data == null) continue;
            if (data['kunci'] != 'TUTUP-BUKU' && !masukJendelaSinkron(data)) {
              continue;
            }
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
              createdAt:
                  (data['createdAt'] as num?)?.toInt() ??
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
        }, onError: (Object e) => catatGalat('dengar jurnal', e)),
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
        }, onError: (Object e) => catatGalat('dengar purchase_orders', e)),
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
              store.upsertProspek(
                ProspekEntity.fromFirestore(change.doc.id, d),
              );
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (Object e) => catatGalat('dengar prospek', e)),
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
              if (d != null) {
                store.upsertPermintaanOpname(
                  PermintaanOpname.fromFirestore(change.doc.id, d),
                );
              }
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (Object e) => catatGalat('dengar opname_permintaan', e)),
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
              if (d != null) {
                store.upsertAktivitas(
                  AktivitasEntity.fromFirestore(change.doc.id, d),
                );
              }
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (Object e) => catatGalat('dengar aktivitas', e)),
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
              if (d != null) {
                store.upsertPenawaranSupplier(
                  PenawaranSupplierEntity.fromFirestore(change.doc.id, d),
                );
              }
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (Object e) => catatGalat('dengar penawaran_supplier', e)),
      );

      // 11d. Karyawan (payroll). Aturan Firestore menolak akun operator, jadi di HP operator listener ini kosong.
      _listeners.add(
        fs.collection('karyawan').snapshots().listen(
          (snapshot) {
            isApplyingRemoteChanges = true;
            try {
              for (final change in snapshot.docChanges) {
                if (change.type == DocumentChangeType.removed) {
                  store.deleteKaryawanById(change.doc.id);
                  continue;
                }
                final d = change.doc.data();
                if (d != null) {
                  store.upsertKaryawan(
                    KaryawanEntity.fromFirestore(change.doc.id, d),
                  );
                }
              }
            } finally {
              isApplyingRemoteChanges = false;
            }
          }, // Operator memang ditolak membaca gaji, jadi bukan kegagalan yang perlu ditampilkan.
          onError: (Object e) => debugPrint('Galat dengar karyawan: $e'),
        ),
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
        }, onError: (Object e) => catatGalat('dengar hpp_customer', e)),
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
              store.upsertProductBom(
                ProductBomEntity.fromFirestore(change.doc.id, d),
              );
            }
          } finally {
            isApplyingRemoteChanges = false;
          }
        }, onError: (Object e) => catatGalat('dengar hpp_standar', e)),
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
        }, onError: (Object e) => catatGalat('dengar company_profile', e)),
      );

      // 12. Listen Global System Reset (system/meta)
      _listeners.add(
        fs.collection('system').doc('meta').snapshots().listen((
          snapshot,
        ) async {
          if (snapshot.exists) await _terapkanReset(snapshot.data(), store);
        }, onError: (Object e) => catatGalat('dengar system', e)),
      );

      unawaited(uploadLocalOnlyPurchaseOrders(store));
    } catch (e) {
      catatGalat('startRealtimeSync', e);
    }
  }

  static Future<void> stopRealtimeSync() async {
    await VpsSyncClient.stopRealtimeEvents();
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
    if (store.getAllPurchaseOrders().any(
      (p) => p.nomorPO == nomor && p.id != id,
    )) {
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
    onSyncWrite?.call('products', product.kodeBarang, product.toFirestoreMap());
    if (_override case final s?) return s.syncProduct(product, deltaStok);
    if (isApplyingRemoteChanges) return;
    unawaited(VpsSyncClient.pushSafe('products', product.toFirestoreMap()));
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      final map = product.toFirestoreMap();
      map['stockQty'] = FieldValue.increment(deltaStok);
      await fs
          .collection('products')
          .doc(product.kodeBarang)
          .set(map, SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncProduct', e);
    }
  }

  static Future<void> syncInvoice(
    InvoiceEntity invoice, {
    CustomerEntity? customer,
    List<InvoiceItemEntity> items = const [],
  }) async {
    if (_override case final s?) return s.syncInvoice(invoice);
    if (isApplyingRemoteChanges) return;
    unawaited(
      VpsSyncClient.pushInvoiceSafe(
        buatPayloadInvoiceVps(
          invoice: invoice,
          customer: customer,
          items: items,
        ),
      ),
    );
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('invoices')
          .doc(invoice.id)
          .set(invoice.toFirestoreMap(), SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncInvoice', e);
    }
  }

  static Future<void> syncInvoiceItem(InvoiceItemEntity item) async {
    if (_override case final s?) return s.syncInvoiceItem(item);
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('invoice_items')
          .doc(item.id)
          .set(item.toFirestoreMap(), SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncInvoiceItem', e);
    }
  }

  static Future<void> syncPayment(PaymentEntity payment) async {
    if (_override case final s?) return s.syncPayment(payment);
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('payments')
          .doc(payment.id)
          .set(payment.toFirestoreMap(), SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncPayment', e);
    }
  }

  static Future<void> syncSuratJalan(SuratJalanEntity sj) async {
    if (_override case final s?) return s.syncSuratJalan(sj);
    if (isApplyingRemoteChanges) return;
    unawaited(VpsSyncClient.pushSafe('surat-jalan', sj.toFirestoreMap()));
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('surat_jalan')
          .doc(sj.id)
          .set(sj.toFirestoreMap(), SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncSuratJalan', e);
    }
  }

  static Future<void> syncCashflowTransaction(
    CashflowTransactionEntity tx,
  ) async {
    if (_override case final s?) return s.syncCashflowTransaction(tx);
    if (isApplyingRemoteChanges) return;
    // Transaksi yang belum disetujui tidak boleh menjadi saldo/jurnal VPS.
    // Perubahan status menjadi Disetujui memicu ChangeLog dan akan dikirim ulang.
    if (tx.statusApproval == 'Disetujui' || tx.statusApproval == 'APPROVED') {
      unawaited(
        VpsSyncClient.pushSafe('transactions', buatPayloadCashflowVps(tx)),
      );
    }
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('cashflow_transactions')
          .doc(tx.id)
          .set(tx.toFirestoreMap(), SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncCashflowTransaction', e);
    }
  }

  /// Tulis kumpulan entitas sekaligus dalam satu WriteBatch ke Firestore.
  static Future<void> commitBatch({
    List<ProductEntity> products = const [],
    List<StockBatchEntity> batches = const [],
    HutangPiutangEntity? hutang,
    CashflowTransactionEntity? cashflowBeli,
    CashflowTransactionEntity? cashflowOngkir,
    PurchaseOrderEntity? po,
    List<PurchaseOrderItemEntity> poItems = const [],
  }) async {
    for (final p in products) {
      onSyncWrite?.call('products', p.kodeBarang, p.toFirestoreMap());
    }
    for (final b in batches) {
      onSyncWrite?.call('stock_batches', b.id, b.toFirestoreMap());
    }
    if (hutang != null) {
      onSyncWrite?.call('debts', hutang.id, hutang.toFirestoreMap());
    }
    if (cashflowBeli != null) {
      onSyncWrite?.call(
        'cashflow_transactions',
        cashflowBeli.id,
        cashflowBeli.toFirestoreMap(),
      );
    }
    if (cashflowOngkir != null) {
      onSyncWrite?.call(
        'cashflow_transactions',
        cashflowOngkir.id,
        cashflowOngkir.toFirestoreMap(),
      );
    }
    if (po != null) {
      onSyncWrite?.call('purchase_orders', po.id, po.toFirestoreMap(poItems));
    }

    if (_override case final s?) {
      return s.commitBatch(
        products: products,
        batches: batches,
        hutang: hutang,
        cashflowBeli: cashflowBeli,
        cashflowOngkir: cashflowOngkir,
        po: po,
        poItems: poItems,
      );
    }
    if (isApplyingRemoteChanges) return;
    for (final p in products) {
      unawaited(VpsSyncClient.pushSafe('products', p.toFirestoreMap()));
    }
    if (hutang != null) {
      unawaited(
        VpsSyncClient.pushSafe(
          'hutang-piutang/terima-barang',
          hutang.toFirestoreMap(),
        ),
      );
    }
    if (cashflowBeli != null) {
      unawaited(
        VpsSyncClient.pushSafe('transactions', cashflowBeli.toFirestoreMap()),
      );
    }
    if (cashflowOngkir != null) {
      unawaited(
        VpsSyncClient.pushSafe('transactions', cashflowOngkir.toFirestoreMap()),
      );
    }
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      final b = fs.batch();
      for (final p in products) {
        b.set(
          fs.collection('products').doc(p.kodeBarang),
          p.toFirestoreMap(),
          SetOptions(merge: true),
        );
      }
      for (final item in batches) {
        b.set(
          fs.collection('stock_batches').doc(item.id),
          item.toFirestoreMap(),
          SetOptions(merge: true),
        );
      }
      if (hutang != null) {
        b.set(
          fs.collection('debts').doc(hutang.id),
          hutang.toFirestoreMap(),
          SetOptions(merge: true),
        );
      }
      if (cashflowBeli != null) {
        b.set(
          fs.collection('cashflow_transactions').doc(cashflowBeli.id),
          cashflowBeli.toFirestoreMap(),
          SetOptions(merge: true),
        );
      }
      if (cashflowOngkir != null) {
        b.set(
          fs.collection('cashflow_transactions').doc(cashflowOngkir.id),
          cashflowOngkir.toFirestoreMap(),
          SetOptions(merge: true),
        );
      }
      if (po != null) {
        b.set(
          fs.collection('purchase_orders').doc(po.id),
          po.toFirestoreMap(poItems),
          SetOptions(merge: true),
        );
      }
      await b.commit();
    } catch (e) {
      catatGalat('commitBatch', e);
      rethrow;
    }
  }

  /// H13 (P2-13): Tulis pembayaran (payment, cashflow, invoice, dan/atau hutangPiutang) secara atomik dalam satu WriteBatch.
  /// Mengembalikan `true` jika batch benar-benar dikirim ke server Firestore.
  static Future<bool> commitPaymentBatch({
    PaymentEntity? payment,
    required CashflowTransactionEntity cashflow,
    InvoiceEntity? invoice,
    HutangPiutangEntity? hutangPiutang,
    HutangPiutangEntity? hutangLebihBayar,
  }) async {
    if (payment != null) {
      onSyncWrite?.call('payments', payment.id, payment.toFirestoreMap());
    }
    if (hutangLebihBayar != null) {
      onSyncWrite?.call(
        'debts',
        hutangLebihBayar.id,
        hutangLebihBayar.toFirestoreMap(),
      );
    }
    onSyncWrite?.call(
      'cashflow_transactions',
      cashflow.id,
      cashflow.toFirestoreMap(),
    );
    if (invoice != null) {
      onSyncWrite?.call('invoices', invoice.id, invoice.toFirestoreMap());
    }
    if (hutangPiutang != null) {
      onSyncWrite?.call(
        'debts',
        hutangPiutang.id,
        hutangPiutang.toFirestoreMap(),
      );
    }

    if (_override case final s?) {
      return s.commitPaymentBatch(
        payment: payment,
        cashflow: cashflow,
        invoice: invoice,
        hutangPiutang: hutangPiutang,
        hutangLebihBayar: hutangLebihBayar,
      );
    }
    if (isApplyingRemoteChanges) return false;
    if (cashflow.statusApproval == 'Disetujui' ||
        cashflow.statusApproval == 'APPROVED') {
      unawaited(
        VpsSyncClient.pushSafe(
          'transactions',
          buatPayloadCashflowVps(cashflow),
        ),
      );
    }
    // Perubahan invoice akan dikirim setelah mutasi lokal masuk ChangeLog,
    // dengan payload VPS terpetakan dan items terlampir. Jangan POST ulang entity mentah di sini.
    if (hutangPiutang != null) {
      unawaited(
        VpsSyncClient.pushSafe(
          'hutang-piutang/terima-barang',
          hutangPiutang.toFirestoreMap(),
        ),
      );
    }
    if (hutangLebihBayar != null) {
      unawaited(
        VpsSyncClient.pushSafe(
          'hutang-piutang/terima-barang',
          hutangLebihBayar.toFirestoreMap(),
        ),
      );
    }
    final fs = _tryFirestore();
    if (fs == null) return false;
    try {
      final b = fs.batch();
      if (payment != null) {
        b.set(
          fs.collection('payments').doc(payment.id),
          payment.toFirestoreMap(),
          SetOptions(merge: true),
        );
      }
      if (hutangLebihBayar != null) {
        b.set(
          fs.collection('debts').doc(hutangLebihBayar.id),
          hutangLebihBayar.toFirestoreMap(),
          SetOptions(merge: true),
        );
      }
      b.set(
        fs.collection('cashflow_transactions').doc(cashflow.id),
        cashflow.toFirestoreMap(),
        SetOptions(merge: true),
      );
      if (invoice != null) {
        b.set(
          fs.collection('invoices').doc(invoice.id),
          invoice.toFirestoreMap(),
          SetOptions(merge: true),
        );
      }
      if (hutangPiutang != null) {
        b.set(
          fs.collection('debts').doc(hutangPiutang.id),
          hutangPiutang.toFirestoreMap(),
          SetOptions(merge: true),
        );
      }
      await b.commit();
      return true;
    } catch (e) {
      catatGalat('commitPaymentBatch', e);
      rethrow;
    }
  }

  static Future<void> syncCustomer(CustomerEntity customer) async {
    if (_override case final s?) return s.syncCustomer(customer);
    if (isApplyingRemoteChanges) return;
    unawaited(VpsSyncClient.pushSafe('customers', customer.toFirestoreMap()));
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('customers')
          .doc(customer.id)
          .set(customer.toFirestoreMap(), SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncCustomer', e);
    }
  }

  static Future<void> deleteProductFromCloud(String kodeBarang) async {
    if (_override case final s?) return s.deleteProductFromCloud(kodeBarang);
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('products').doc(kodeBarang).delete();
    } catch (e) {
      catatGalat('deleteProductFromCloud', e);
    }
  }

  static Future<void> deleteInvoiceFromCloud(String invoiceId) async {
    if (_override case final s?) return s.deleteInvoiceFromCloud(invoiceId);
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
    } catch (e) {
      catatGalat('deleteInvoiceFromCloud', e);
    }
  }

  static Future<void> deleteDocFromCloud(String collection, String id) async {
    if (_override case final s?) return s.deleteDocFromCloud(collection, id);
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection(collection).doc(id).delete();
    } catch (e) {
      catatGalat('deleteDocFromCloud', e);
    }
  }

  static Future<void> deleteCustomerFromCloud(String customerId) async {
    if (_override case final s?) return s.deleteCustomerFromCloud(customerId);
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('customers').doc(customerId).delete();
    } catch (e) {
      catatGalat('deleteCustomerFromCloud', e);
    }
  }

  static Future<void> syncHutangPiutang(HutangPiutangEntity item) async {
    onSyncWrite?.call('debts', item.id, item.toFirestoreMap());
    if (_override case final s?) return s.syncHutangPiutang(item);
    if (isApplyingRemoteChanges) return;
    unawaited(
      VpsSyncClient.pushSafe(
        'hutang-piutang/terima-barang',
        item.toFirestoreMap(),
      ),
    );
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('debts')
          .doc(item.id)
          .set(item.toFirestoreMap(), SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncHutangPiutang', e);
    }
  }

  static Future<void> deleteHutangPiutangFromCloud(String id) async {
    if (_override case final s?) return s.deleteHutangPiutangFromCloud(id);
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('debts').doc(id).delete();
    } catch (e) {
      catatGalat('deleteHutangPiutangFromCloud', e);
    }
  }

  static Future<void> syncSupplier(SupplierEntity supplier) async {
    if (_override case final s?) return s.syncSupplier(supplier);
    if (isApplyingRemoteChanges) return;
    unawaited(VpsSyncClient.upsertSupplierSetting(supplier.toFirestoreMap()));
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('suppliers')
          .doc(supplier.id)
          .set(supplier.toFirestoreMap(), SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncSupplier', e);
    }
  }

  static Future<void> deleteSupplierFromCloud(String id) async {
    if (_override case final s?) return s.deleteSupplierFromCloud(id);
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('suppliers').doc(id).delete();
    } catch (e) {
      catatGalat('deleteSupplierFromCloud', e);
    }
  }

  static Future<void> syncProductionTask(ProductionTaskEntity task) async {
    if (_override case final s?) return s.syncProductionTask(task);
    if (isApplyingRemoteChanges) return;
    unawaited(VpsSyncClient.pushSafe('work-orders', task.toFirestoreMap()));
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('production_tasks')
          .doc(task.id)
          .set(task.toFirestoreMap(), SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncProductionTask', e);
    }
  }

  static Future<void> deleteProductionTaskFromCloud(String id) async {
    if (_override case final s?) return s.deleteProductionTaskFromCloud(id);
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('production_tasks').doc(id).delete();
    } catch (e) {
      catatGalat('deleteProductionTaskFromCloud', e);
    }
  }

  /// Jurnal hanya dibuat (create-only), tidak pernah ditimpa atau dihapus (sesuai `firestore.rules`).
  /// Log aktivitas: hanya ditambah (aturan Firestore menolak ubah/hapus).
  static Future<void> syncActivityLog(ActivityLogEntity log) async {
    if (_override case final s?) return s.syncActivityLog(log);
    if (!isApplyingRemoteChanges) {
      unawaited(VpsSyncClient.pushSafe('logs', log.toFirestoreMap()));
    }
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('activity_logs')
          .doc(log.id)
          .set(log.toFirestoreMap());
    } catch (e) {
      catatGalat('syncActivityLog', e);
    }
  }

  /// Daftar log di HP; diisi app supaya log dari HP lain ikut tampil.
  static List<ActivityLogEntity>? logAktivitas;

  /// Penerima data dari HP lain (diisi app sebelum sinkron dimulai).
  static void Function(String id, Map<String, dynamic> data)? terimaMutasi,
      terimaTautanTugas,
      terimaHargaKhusus;

  /// Tulis satu dokumen apa adanya (data yang hanya ditambah atau ditimpa utuh).
  static Future<void> syncDoc(
    String koleksi,
    String id,
    Map<String, dynamic> data,
  ) async {
    if (_override case final s?) return s.syncDoc(koleksi, id, data);
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection(koleksi).doc(id).set(data);
    } catch (e) {
      catatGalat('syncDoc', e);
    }
  }

  /// Daftar batch FIFO di HP; diisi app supaya batch dari HP lain ikut masuk.
  static List<StockBatchEntity>? batchStok;

  /// Batch baru dikirim utuh ([delta] null); sesudahnya sisa dikirim sebagai selisih lewat
  /// `FieldValue.increment`, supaya pemakaian dari beberapa HP tidak saling menimpa.
  static Future<void> syncBatch(StockBatchEntity b, int? delta) async {
    onSyncWrite?.call('stock_batches', b.id, b.toFirestoreMap());
    if (_override case final s?) return s.syncBatch(b, delta);
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      final map = b.toFirestoreMap();
      if (delta != null) map['qtyTersisa'] = FieldValue.increment(delta);
      await fs
          .collection('stock_batches')
          .doc(b.id)
          .set(map, SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncBatch', e);
    }
  }

  static Future<void> syncJurnal(
    JurnalEntity jurnal,
    List<JurnalBarisEntity> baris,
  ) async {
    if (_override case final s?) return s.syncJurnal(jurnal, baris);
    if (!isApplyingRemoteChanges) {
      unawaited(VpsSyncClient.pushSafe('jurnal', jurnal.toFirestoreMap(baris)));
    }
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      final ref = fs.collection('jurnal').doc(jurnal.id);
      final existing = await ref.get();
      if (!existing.exists) {
        await ref.set(jurnal.toFirestoreMap(baris));
      }
    } catch (e) {
      catatGalat('syncJurnal', e);
    }
  }

  /// H12 (P2-12): Sinkronkan tanggal kunci tutup buku ke `system/tutup_buku` untuk penguncian di server rules.
  static Future<void> syncTutupBuku(String tanggalKunci) async {
    final data = <String, dynamic>{
      'tanggalKunci': tanggalKunci,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
      'oleh': FirebaseAuthManager.getCurrentUserEmail(),
    };
    onSyncWrite?.call('system', 'tutup_buku', data);
    if (_override case final s?) return s.syncTutupBuku(tanggalKunci);
    if (isApplyingRemoteChanges) return;
    unawaited(
      VpsSyncClient.pushSafe('kunci-periode', {
        'sampai': tanggalKunci,
        'label': 'Tutup Buku APK',
      }),
    );
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('system')
          .doc('tutup_buku')
          .set(data, SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncTutupBuku', e);
    }
  }

  static Future<void> syncProspek(ProspekEntity p) async {
    if (_override case final s?) return s.syncProspek(p);
    if (isApplyingRemoteChanges) return;
    unawaited(VpsSyncClient.pushSafe('orders', p.toFirestoreMap()));
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('prospek').doc(p.id).set(p.toFirestoreMap());
    } catch (e) {
      catatGalat('syncProspek', e);
    }
  }

  static Future<void> deleteProspekFromCloud(String id) async {
    if (_override case final s?) return s.deleteProspekFromCloud(id);
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('prospek').doc(id).delete();
    } catch (e) {
      catatGalat('deleteProspekFromCloud', e);
    }
  }

  static Future<void> syncKaryawan(KaryawanEntity k) async {
    if (_override case final s?) return s.syncKaryawan(k);
    if (isApplyingRemoteChanges) return;
    unawaited(VpsSyncClient.pushSafe('gaji', k.toFirestoreMap()));
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('karyawan').doc(k.id).set(k.toFirestoreMap());
    } catch (e) {
      catatGalat('syncKaryawan', e);
    }
  }

  static Future<void> syncHppCustomer(HppCustomerEntity h) async {
    if (_override case final s?) return s.syncHppCustomer(h);
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('hpp_customer').doc(h.id).set(h.toFirestoreMap());
    } catch (e) {
      catatGalat('syncHppCustomer', e);
    }
  }

  static Future<void> deleteHppCustomerFromCloud(String id) async {
    if (_override case final s?) return s.deleteHppCustomerFromCloud(id);
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('hpp_customer').doc(id).delete();
    } catch (e) {
      catatGalat('deleteHppCustomerFromCloud', e);
    }
  }

  static Future<void> syncHppStandar(ProductBomEntity b) async {
    if (_override case final s?) return s.syncHppStandar(b);
    if (isApplyingRemoteChanges) return;
    unawaited(VpsSyncClient.pushSafe('resep-hpp', b.toFirestoreMap()));
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('hpp_standar')
          .doc(b.kodeBarang)
          .set(b.toFirestoreMap());
    } catch (e) {
      catatGalat('syncHppStandar', e);
    }
  }

  static Future<void> deleteHppStandarFromCloud(String kodeBarang) async {
    if (_override case final s?) return s.deleteHppStandarFromCloud(kodeBarang);
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('hpp_standar').doc(kodeBarang).delete();
    } catch (e) {
      catatGalat('deleteHppStandarFromCloud', e);
    }
  }

  static Future<void> syncReturBarang(ReturBarangEntity retur) async {
    if (_override case final s?) return s.syncReturBarang(retur);
    if (isApplyingRemoteChanges) return;
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('retur_barang')
          .doc(retur.id)
          .set(retur.toFirestoreMap(), SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncReturBarang', e);
    }
  }

  static Future<void> deleteReturBarangFromCloud(String id) async {
    if (_override case final s?) return s.deleteReturBarangFromCloud(id);
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs.collection('retur_barang').doc(id).delete();
    } catch (e) {
      catatGalat('deleteReturBarangFromCloud', e);
    }
  }

  static Future<void> syncPurchaseOrder(
    PurchaseOrderEntity po,
    List<PurchaseOrderItemEntity> items,
  ) async {
    if (_override case final s?) return s.syncPurchaseOrder(po, items);
    if (isApplyingRemoteChanges) return;
    if (VpsSyncClient.enabled) {
      unawaited(
        VpsSyncClient.pushSafe('purchase-orders', {
          ...po.toFirestoreMap(items),
          'noPo': po.nomorPO,
          'supplier': po.supplierId,
          'tanggal': po.tanggalPesan,
          'ongkirTotal': po.ongkir,
          'items': items
              .map(
                (it) => {
                  'id': it.id,
                  'sku': it.kodeBarang,
                  'kodeBarang': it.kodeBarang,
                  'nama': it.namaBarang,
                  'namaBarang': it.namaBarang,
                  'qtyPesan': it.qty,
                  'qty': it.qty,
                  'hargaPo': it.hargaSatuan,
                  'hargaSatuan': it.hargaSatuan,
                  'subtotal': it.subtotal,
                },
              )
              .toList(),
        }),
      );
    }
    final fs = _tryFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('purchase_orders')
          .doc(po.id)
          .set(po.toFirestoreMap(items), SetOptions(merge: true));
    } catch (e) {
      catatGalat('syncPurchaseOrder', e);
    }
  }

  static Future<void> uploadLocalOnlyPurchaseOrders(
    LocalSyncStore store,
  ) async {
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
    } catch (e) {
      catatGalat('uploadLocalOnlyPurchaseOrders', e);
    }
  }

  /// Kirim hanya field profil yang berubah (HP dengan data basi tidak menimpa field lain), dan gabung per baris
  /// untuk daftar (mesin, kendaraan, kemasan, aturan ekspedisi, riwayat berhenti) di dalam transaksi.
  static Future<void> syncCompanyProfile(CompanyProfileEntity profile) async {
    if (_override case final s?) return s.syncCompanyProfile(profile);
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
      String teks(Object? v) =>
          v is String || v is num || v is bool || v == null
          ? '$v'
          : jsonEncode(v);
      final ubah = {
        for (final e in baru.entries)
          if (teks(e.value) != teks(dasar[e.key])) e.key: e.value,
      };
      if (ubah.isEmpty) return;
      final tulis = <String, dynamic>{};
      await fs.runTransaction((tx) async {
        final awan = (await tx.get(ref)).data() ?? const <String, dynamic>{};
        tulis
          ..clear()
          ..addAll(ubah);
        for (final k in ubah.keys.where(daftarBarisProfil.contains)) {
          tulis[k] = gabungBaris(
            '${dasar![k] ?? ''}',
            '${ubah[k] ?? ''}',
            '${awan[k] ?? ''}',
          );
        }
        tx.set(ref, tulis, SetOptions(merge: true));
      });
      _profilAwan = {...dasar, ...tulis};
    } catch (e) {
      catatGalat('syncCompanyProfile', e);
    }
  }

  /// Menarik seluruh data utama langsung dari PostgreSQL VPS (`indopacklestari.com/api`).
  static Future<SyncSummary> pullFromVps(LocalSyncStore store) async {
    if (disableCloudForTesting || !VpsSyncClient.enabled) {
      return const SyncSummary();
    }
    isApplyingRemoteChanges = true;
    var pCount = 0;
    var cCount = 0;
    var iCount = 0;
    var payCount = 0;
    var sjCount = 0;
    var cfCount = 0;
    var prodCount = 0;
    final failedDomains = <String>[];
    vpsSnapshotReady = false;
    try {
      try {
        for (final raw in await VpsSyncClient.fetchCollection('products')) {
          final id = (raw['id'] ?? raw['kodeBarang'] ?? '').toString();
          if (id.isEmpty) continue;
          final img =
              (raw['product_image_url'] ??
                      raw['image_url'] ??
                      raw['imageUrl'] ??
                      raw['img'] ??
                      raw['image'] ??
                      raw['fotoUrl'] ??
                      '')
                  .toString()
                  .trim();
          if (img.isNotEmpty) {
            onProductImageSynced?.call(id, img);
            final skuKey = (raw['kodeBarang'] ?? raw['sku'] ?? '')
                .toString()
                .trim();
            if (skuKey.isNotEmpty && skuKey != id) {
              onProductImageSynced?.call(skuKey, img);
            }
          }
          final remote = ProductEntity.fromFirestore(id, raw);
          final lokal = store.getProductByKode(remote.kodeBarang);
          store.upsertProduct(mergeRemoteProduct(remote, raw, lokal));
          pCount++;
        }
      } catch (e) {
        failedDomains.add('products');
        catatGalat('pullFromVps: products', e);
      }
      try {
        for (final raw in await VpsSyncClient.fetchCollection('customers')) {
          final id = (raw['id'] ?? '').toString();
          if (id.isEmpty) continue;
          store.upsertCustomer(CustomerEntity.fromFirestore(id, raw));
          cCount++;
        }
      } catch (e) {
        failedDomains.add('customers');
        catatGalat('pullFromVps: customers', e);
      }
      try {
        for (final raw in await VpsSyncClient.fetchCollection('invoices')) {
          final id = (raw['id'] ?? '').toString();
          if (id.isEmpty) continue;
          final local = store.getInvoiceById(id);
          store.upsertInvoice(
            InvoiceEntity.fromFirestore(id, raw, local: local),
          );
          final rawItems = raw['items'];
          if (rawItems is List) {
            final items = <InvoiceItemEntity>[];
            for (var index = 0; index < rawItems.length; index++) {
              final value = rawItems[index];
              if (value is! Map) continue;
              final item = Map<String, dynamic>.from(value);
              final no = (item['no'] as num?)?.toInt() ?? index + 1;
              final itemId = (item['id'] ?? '$id-ITEM-$no').toString();
              final localItem = store.getInvoiceItemById(itemId);
              items.add(
                InvoiceItemEntity.fromFirestore(itemId, {
                  ...item,
                  'invoiceId': id,
                  'no': no,
                  'kodeBarang':
                      item['kodeBarang'] ?? item['kode'] ?? item['sku'] ?? '',
                  'namaBarang':
                      item['namaBarang'] ??
                      item['keterangan'] ??
                      item['name'] ??
                      '',
                  'hargaSatuan': item['hargaSatuan'] ?? item['price'] ?? 0,
                  'subtotal': item['subtotal'] ?? item['total'] ?? 0,
                  'pairedKodeBarang':
                      item['pairedKodeBarang'] ?? item['relatedBodyItemId'],
                }, local: localItem),
              );
            }
            store.upsertInvoiceItems(items);
          }
          iCount++;
        }
      } catch (e) {
        failedDomains.add('invoices');
        catatGalat('pullFromVps: invoices', e);
      }
      try {
        for (final raw in await VpsSyncClient.fetchCollection(
          'invoices/payments',
        )) {
          final id = (raw['id'] ?? '').toString();
          if (id.isEmpty) continue;
          store.upsertPayment(PaymentEntity.fromFirestore(id, raw));
          payCount++;
        }
      } catch (e) {
        failedDomains.add('payments');
        catatGalat('pullFromVps: payments', e);
      }
      try {
        for (final raw in await VpsSyncClient.fetchCollection('surat-jalan')) {
          final id = (raw['id'] ?? '').toString();
          if (id.isEmpty) continue;
          store.upsertSuratJalan(SuratJalanEntity.fromFirestore(id, raw));
          sjCount++;
        }
      } catch (e) {
        failedDomains.add('surat-jalan');
        catatGalat('pullFromVps: surat-jalan', e);
      }
      try {
        for (final raw in await VpsSyncClient.fetchCollection('transactions')) {
          final id = (raw['id'] ?? '').toString();
          if (id.isEmpty) continue;
          store.upsertCashflowTransaction(
            CashflowTransactionEntity.fromFirestore(id, raw),
          );
          cfCount++;
        }
      } catch (e) {
        failedDomains.add('transactions');
        catatGalat('pullFromVps: transactions', e);
      }
      try {
        for (final raw in await VpsSyncClient.fetchCollection('work-orders')) {
          final id = (raw['id'] ?? '').toString();
          if (id.isEmpty) continue;
          store.upsertProductionTask(
            ProductionTaskEntity.fromFirestore(id, raw),
          );
          prodCount++;
        }
      } catch (e) {
        failedDomains.add('work-orders');
        catatGalat('pullFromVps: work-orders', e);
      }
      try {
        for (final raw in await VpsSyncClient.fetchCollection(
          'purchase-orders',
        )) {
          final id = (raw['id'] ?? raw['noPo'] ?? '').toString();
          if (id.isEmpty) continue;
          final rawStatus = (raw['status'] ?? 'DIKIRIM')
              .toString()
              .toUpperCase();
          final mappedStatus =
              (rawStatus == 'SELESAI' || rawStatus == 'DITERIMA')
              ? 'Diterima'
              : (rawStatus == 'BATAL' ? 'Batal' : 'Dipesan');
          final po = PurchaseOrderEntity(
            id: id,
            nomorPO: (raw['nomorPO'] ?? raw['noPo'] ?? id).toString(),
            supplierId: (raw['supplierId'] ?? raw['supplier'] ?? '').toString(),
            tanggalPesan: (raw['tanggalPesan'] ?? raw['tanggal'] ?? '')
                .toString(),
            estimasiTerima: raw['estimasiTerima']?.toString(),
            status:
                raw['status'] is String &&
                    [
                      'Dipesan',
                      'Dikirim Supplier',
                      'Diterima',
                      'Batal',
                    ].contains(raw['status'])
                ? raw['status'] as String
                : mappedStatus,
            totalHarga:
                ((raw['totalHarga'] ?? raw['totalEstimasi']) as num?)
                    ?.toDouble() ??
                0.0,
            catatan: raw['catatan']?.toString(),
            diterimaTanggal: raw['diterimaTanggal']?.toString(),
            ongkir:
                ((raw['ongkir'] ?? raw['ongkirTotal']) as num?)?.toDouble() ??
                0.0,
            createdAt: (raw['createdAt'] is num)
                ? (raw['createdAt'] as num).toInt()
                : DateTime.tryParse((raw['createdAt'] ?? '').toString())
                          ?.millisecondsSinceEpoch ??
                      DateTime.now().millisecondsSinceEpoch,
            versi: (raw['versi'] as num?)?.toInt() ?? 1,
          );
          final rawItems = raw['items'];
          final items = <PurchaseOrderItemEntity>[
            if (rawItems is List)
              for (var idx = 0; idx < rawItems.length; idx++)
                if (rawItems[idx] is Map) ...[
                  () {
                    final it = Map<String, dynamic>.from(rawItems[idx] as Map);
                    final qty =
                        ((it['qty'] ?? it['qtyPesan']) as num?)?.toInt() ?? 0;
                    final harga =
                        ((it['hargaSatuan'] ?? it['hargaPo']) as num?)
                            ?.toDouble() ??
                        0.0;
                    return PurchaseOrderItemEntity(
                      id: (it['id'] ?? '${id}_$idx').toString(),
                      poId: id,
                      kodeBarang:
                          (it['kodeBarang'] ??
                                  it['sku'] ??
                                  it['productId'] ??
                                  '')
                              .toString(),
                      namaBarang: (it['namaBarang'] ?? it['nama'] ?? '')
                          .toString(),
                      qty: qty,
                      hargaSatuan: harga,
                      subtotal:
                          (it['subtotal'] as num?)?.toDouble() ?? (qty * harga),
                    );
                  }(),
                ],
          ];
          store.upsertPurchaseOrder(po, items);
        }
      } catch (e) {
        failedDomains.add('purchase-orders');
        catatGalat('pullFromVps: purchase-orders', e);
      }
      try {
        final machineList = await VpsSyncClient.fetchMachines();
        if (machineList.isNotEmpty) {
          final parsedMachines = <Mesin>[];
          var totalJam = 0.0;
          for (final m in machineList) {
            if (m['archived'] == true) continue;
            final mid = (m['id'] ?? '').toString().trim();
            final nama = (m['nama'] ?? 'Rotary #1').toString().trim();
            if (mid.isEmpty || nama.isEmpty) continue;
            final jam = ((m['kapasitasJamPerHari'] as num?)?.toDouble() ?? 10.0)
                .clamp(1.0, 24.0);
            final pcsHari = (m['kapasitasPcsPerHari'] as num?)?.toInt() ?? 6000;
            final pcsJam = math.max(1, (pcsHari / jam).round());
            final aktif =
                m['isActive'] == true ||
                m['status']?.toString().toLowerCase() == 'aktif';
            if (aktif) totalJam += jam;
            parsedMachines.add(
              Mesin(
                mid,
                nama,
                warna: (m['warna'] as num?)?.toInt() ?? 1,
                pcsPerJam: pcsJam,
                aktif: aktif,
              ),
            );
          }
          if (parsedMachines.isNotEmpty) {
            final curProfile = store is InMemorySyncStore
                ? store.companyProfile
                : null;
            final baseProfile = curProfile ?? const CompanyProfileEntity();
            store.saveCompanyProfile(
              baseProfile.copyWith(
                daftarMesin: Mesin.tulis(parsedMachines),
                kapasitasProduksiPerHari: totalJam > 0
                    ? totalJam.round()
                    : baseProfile.kapasitasProduksiPerHari,
                updatedAt: DateTime.now().millisecondsSinceEpoch,
              ),
            );
          }
        }
      } catch (e) {
        failedDomains.add('work-orders/machines');
        catatGalat('pullFromVps: work-orders/machines', e);
      }
      try {
        await VpsSyncClient.fetchSchedules();
      } catch (e) {
        failedDomains.add('work-orders/schedules');
        catatGalat('pullFromVps: work-orders/schedules', e);
      }
      try {
        for (final raw in await VpsSyncClient.fetchSuppliersSettings()) {
          final id = (raw['id'] ?? raw['nama'] ?? raw['name'] ?? '')
              .toString()
              .trim();
          if (id.isEmpty) continue;
          store.upsertSupplier(SupplierEntity.fromFirestore(id, raw));
        }
      } catch (e) {
        failedDomains.add('app-settings/suppliers');
        catatGalat('pullFromVps: app-settings/suppliers', e);
      }
      try {
        final hpObj = await VpsSyncClient.fetchHutangPiutang();
        final listAll = <dynamic>[
          ...(hpObj['hutang'] as List<dynamic>? ?? const []),
          ...(hpObj['piutang'] as List<dynamic>? ?? const []),
        ];
        for (final raw in listAll) {
          if (raw is! Map) continue;
          final map = Map<String, dynamic>.from(raw);
          final id = (map['id'] ?? '').toString().trim();
          if (id.isEmpty) continue;
          store.upsertHutangPiutang(HutangPiutangEntity.fromFirestore(id, map));
        }
      } catch (e) {
        failedDomains.add('hutang-piutang');
        catatGalat('pullFromVps: hutang-piutang', e);
      }
      try {
        await VpsSyncClient.fetchWaTemplatesSettings();
        await VpsSyncClient.fetchResepHpp();
        await VpsSyncClient.fetchKunciPeriode();
      } catch (e) {
        failedDomains.add('app-settings');
        catatGalat(
          'pullFromVps: app-settings/wa_templates+resep-hpp+kunci-periode',
          e,
        );
      }
      vpsSnapshotReady = failedDomains.isEmpty;
      return SyncSummary(
        products: pCount,
        customers: cCount,
        invoices: iCount,
        payments: payCount,
        suratJalan: sjCount,
        cashflow: cfCount,
        productionTasks: prodCount,
        failedDomains: failedDomains,
      );
    } finally {
      isApplyingRemoteChanges = false;
    }
  }

  /// Dorong seluruh data awal lokal (Hive/InMemorySyncStore) ke backend PostgreSQL VPS secara massal.
  static Future<SyncSummary> pushAllLocalToVps(LocalSyncStore store) async {
    if (disableCloudForTesting ||
        !VpsSyncClient.enabled ||
        store is! InMemorySyncStore) {
      return const SyncSummary();
    }
    Future<int> pushBatch<T>(
      String endpoint,
      Iterable<T> items,
      Map<String, dynamic> Function(T) toMap,
    ) async {
      var count = 0;
      for (final item in items) {
        await VpsSyncClient.pushSafe(endpoint, toMap(item));
        count++;
      }
      return count;
    }

    final local = store;
    var invoiceCount = 0;
    for (final invoice in local.invoices.values) {
      final items = local.invoiceItems.values
          .where((item) => item.invoiceId == invoice.id)
          .toList();
      await VpsSyncClient.pushInvoiceSafe(
        buatPayloadInvoiceVps(
          invoice: invoice,
          customer: local.customers[invoice.customerId],
          items: items,
        ),
      );
      invoiceCount++;
    }

    return SyncSummary(
      products: await pushBatch(
        'products',
        store.products.values,
        (e) => e.toFirestoreMap(),
      ),
      customers: await pushBatch(
        'customers',
        store.customers.values,
        (e) => e.toFirestoreMap(),
      ),
      invoices: invoiceCount,
      suratJalan: await pushBatch(
        'surat-jalan',
        store.suratJalans.values,
        (e) => e.toFirestoreMap(),
      ),
      cashflow: await pushBatch(
        'transactions',
        store.cashflowTransactions.values,
        (e) => e.toFirestoreMap(),
      ),
      productionTasks: await pushBatch(
        'work-orders',
        store.productionTasks.values,
        (e) => e.toFirestoreMap(),
      ),
    );
  }

  /// Menarik seluruh data lengkap dari Cloud Firestore atau PostgreSQL VPS ke penyimpanan lokal.
  static Future<SyncSummary> pullAllDataFromCloud(
    LocalSyncStore store, {
    GetOptions? opsi,
  }) async {
    if (!disableCloudForTesting && VpsSyncClient.enabled) {
      return await pullFromVps(store);
    }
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
        final cpDoc = await fs
            .collection('company_profile')
            .doc('main')
            .get(opsi);
        if (cpDoc.exists && cpDoc.data() != null) {
          _profilAwan = Map.of(cpDoc.data()!);
          store.saveCompanyProfile(
            CompanyProfileEntity.fromFirestore(cpDoc.data()!),
          );
        }
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Company Profile', e);
      }

      // 1. Products
      try {
        final snap = await fs.collection('products').get(opsi);
        for (final doc in snap.docs) {
          final data = doc.data();
          final remote = ProductEntity.fromFirestore(doc.id, data);
          final lokal = store.getProductByKode(remote.kodeBarang);
          store.upsertProduct(mergeRemoteProduct(remote, data, lokal));
          pCount++;
        }
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Products', e);
      }

      // 2. Customers
      try {
        final snap = await fs.collection('customers').get(opsi);
        for (final doc in snap.docs) {
          store.upsertCustomer(
            CustomerEntity.fromFirestore(doc.id, doc.data()),
          );
          cCount++;
        }
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Customers', e);
      }

      // 3. Invoices
      try {
        final snap = await fs.collection('invoices').get(opsi);
        for (final doc in snap.docs) {
          final local = store.getInvoiceById(doc.id);
          store.upsertInvoice(
            InvoiceEntity.fromFirestore(doc.id, doc.data(), local: local),
          );
          iCount++;
        }
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Invoices', e);
      }

      // 4. Invoice Items
      try {
        final snap = await fs.collection('invoice_items').get(opsi);
        final items = <InvoiceItemEntity>[];
        for (final doc in snap.docs) {
          final local = store.getInvoiceItemById(doc.id);
          items.add(
            InvoiceItemEntity.fromFirestore(doc.id, doc.data(), local: local),
          );
        }
        if (items.isNotEmpty) store.upsertInvoiceItems(items);
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Invoice Items', e);
      }

      // 5. Payments
      try {
        final snap = await fs.collection('payments').get(opsi);
        for (final doc in snap.docs) {
          store.upsertPayment(PaymentEntity.fromFirestore(doc.id, doc.data()));
          payCount++;
        }
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Payments', e);
      }

      // 6. Surat Jalan
      try {
        final snap = await fs.collection('surat_jalan').get(opsi);
        for (final doc in snap.docs) {
          store.upsertSuratJalan(
            SuratJalanEntity.fromFirestore(doc.id, doc.data()),
          );
          sjCount++;
        }
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Surat Jalan', e);
      }

      // 7. Cashflow Transactions
      try {
        final snap = await fs.collection('cashflow_transactions').get(opsi);
        for (final doc in snap.docs) {
          store.upsertCashflowTransaction(
            CashflowTransactionEntity.fromFirestore(doc.id, doc.data()),
          );
          cfCount++;
        }
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Cashflow Transactions', e);
      }

      // 8. Debts
      try {
        final snap = await fs.collection('debts').get(opsi);
        for (final doc in snap.docs) {
          store.upsertHutangPiutang(
            HutangPiutangEntity.fromFirestore(doc.id, doc.data()),
          );
          dCount++;
        }
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Debts', e);
      }

      // 9. Suppliers
      try {
        final snap = await fs.collection('suppliers').get(opsi);
        for (final doc in snap.docs) {
          store.upsertSupplier(
            SupplierEntity.fromFirestore(doc.id, doc.data()),
          );
          sCount++;
        }
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Suppliers', e);
      }

      // 10. Production Tasks
      try {
        final snap = await fs.collection('production_tasks').get(opsi);
        for (final doc in snap.docs) {
          store.upsertProductionTask(
            ProductionTaskEntity.fromFirestore(doc.id, doc.data()),
          );
          prodCount++;
        }
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Production Tasks', e);
      }

      // 11. Retur Barang
      try {
        final snap = await fs.collection('retur_barang').get(opsi);
        for (final doc in snap.docs) {
          store.upsertRetur(
            ReturBarangEntity.fromFirestore(doc.id, doc.data()),
          );
          rCount++;
        }
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Retur Barang', e);
      }

      // 12. Purchase Orders
      try {
        final snap = await fs.collection('purchase_orders').get(opsi);
        for (final doc in snap.docs) {
          _savePoFromCloud(store, doc.id, doc.data());
        }
      } catch (e) {
        catatGalat('pullAllDataFromCloud: Purchase Orders', e);
      }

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
  @visibleForTesting
  static Future<void> terapkanResetUntukTes(
    Map<String, dynamic>? meta,
    LocalSyncStore store,
  ) => _terapkanReset(meta, store);

  static Future<void> _terapkanReset(
    Map<String, dynamic>? meta,
    LocalSyncStore store,
  ) async {
    final remoteResetTime = (meta?['lastResetTimestamp'] as num?)?.toInt() ?? 0;
    if (remoteResetTime == 0) return;
    final resetBy = meta?['resetBy'];
    if (resetBy is! String ||
        !FirebaseAuthManager.ownerEmails.contains(
          resetBy.trim().toLowerCase(),
        )) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final localResetTime = prefs.getInt('last_local_reset_timestamp') ?? 0;
      final firstSyncTime =
          prefs.getInt('first_sync_timestamp') ?? 0x1fffffffffffff;
      if (remoteResetTime > math.max(localResetTime, firstSyncTime)) {
        // Tanda dulu, baru kosongkan: bila tanda gagal disimpan, reset tidak diulang tiap app dibuka
        // (dulu data HP terhapus lagi setiap kali, termasuk yang baru dicatat).
        await prefs.setInt('last_local_reset_timestamp', remoteResetTime);
        if (saatReset != null) {
          saatReset!();
        } else {
          store.purgeOperationalTables();
        }
      }
    } catch (e) {
      catatGalat('_terapkanReset', e);
    }
  }

  /// Koleksi transaksi yang dihapus saat mulai pemakaian. Profil, rekening (settings), karyawan, etalase,
  /// HPP standar, akun login, dan token notifikasi tetap.
  static const koleksiDataUji = [
    'invoices',
    'invoice_items',
    'payments',
    'surat_jalan',
    'cashflow_transactions',
    'debts',
    'production_tasks',
    'retur_barang',
    'purchase_orders',
    'stock_movements',
    'stock_batches',
    'task_invoice_refs',
    'jurnal',
    'activity_logs',
    'hpp_customer',
    'prospek',
    'penawaran_supplier',
    'aktivitas',
    'opname_permintaan',
    'opname_bersama',
  ];

  /// Owner: hapus data uji di cloud. Semua HP ikut mengosongkan datanya lewat sinyal `system/meta`.
  /// Nomor dokumen kembali ke 1. Stok barang jadi 0 (atau barang ikut dihapus bila [barang]).
  /// Galat dilempar (bukan ditelan) supaya owner tahu bila ada yang gagal dihapus.
  static Future<int> hapusDataUji({
    bool kontak = false,
    bool barang = false,
  }) async {
    final fs = _tryFirestore();
    if (fs == null) {
      throw StateError(
        'Tidak terhubung ke server. Sambungkan internet lalu coba lagi.',
      );
    }
    final meta = fs.collection('system').doc('meta');
    // Aturan Firestore: jurnal & log aktivitas hanya boleh dihapus owner selama jendela ini terbuka.
    await meta.set({
      'resetSampai': DateTime.now()
          .add(const Duration(minutes: 15))
          .millisecondsSinceEpoch,
    }, SetOptions(merge: true));
    var n = 0;
    Future<void> hapus(
      Iterable<DocumentReference<Map<String, dynamic>>> refs,
    ) async {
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
      for (final k in [
        ...koleksiDataUji,
        if (kontak) ...['customers', 'suppliers', 'harga_khusus'],
        if (barang) 'products',
      ]) {
        await hapus(
          (await fs.collection(k).get()).docs.map((d) => d.reference),
        );
      }
      await hapus(
        (await fs.collection('system').get()).docs
            .where((d) => d.id.startsWith('nomor_'))
            .map((d) => d.reference),
      );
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
      // Baca ulang dari server: jangan melapor berhasil kalau masih ada data yang tertinggal.
      final sisa = <String>[
        for (final k in [
          ...koleksiDataUji,
          if (kontak) ...['customers', 'suppliers', 'harga_khusus'],
          if (barang) 'products',
        ])
          if ((await fs
                  .collection(k)
                  .limit(1)
                  .get(const GetOptions(source: Source.server)))
              .docs
              .isNotEmpty)
            k,
      ];
      if (sisa.isNotEmpty) {
        throw StateError(
          'Belum terhapus di cloud: ${sisa.join(', ')}. Pastikan HP lain tidak sedang dipakai, lalu ulangi.',
        );
      }
      final waktu = DateTime.now().millisecondsSinceEpoch;
      await meta.set({
        'lastResetTimestamp': waktu,
        'resetBy': FirebaseAuthManager.getCurrentUserEmail(),
        'resetSampai': 0,
      }, SetOptions(merge: true));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('last_local_reset_timestamp', waktu);
    } finally {
      isApplyingRemoteChanges = false;
    }
    return n;
  }
}

/// Implementasi produksi [SyncService] yang meneruskan operasi sinkronisasi ke Cloud Firestore.
class FirestoreSyncService implements SyncService {
  const FirestoreSyncService();

  @override
  Future<int?> ambilUrutanNomor(String kunci, int minimal) =>
      FirestoreSyncManager.ambilUrutanNomor(kunci, minimal);

  @override
  Future<void> syncProduct(ProductEntity product, int deltaStok) =>
      FirestoreSyncManager.syncProduct(product, deltaStok);

  @override
  Future<void> syncInvoice(InvoiceEntity invoice) =>
      FirestoreSyncManager.syncInvoice(invoice);

  @override
  Future<void> syncInvoiceItem(InvoiceItemEntity item) =>
      FirestoreSyncManager.syncInvoiceItem(item);

  @override
  Future<void> syncPayment(PaymentEntity payment) =>
      FirestoreSyncManager.syncPayment(payment);

  @override
  Future<void> syncSuratJalan(SuratJalanEntity sj) =>
      FirestoreSyncManager.syncSuratJalan(sj);

  @override
  Future<void> syncCashflowTransaction(CashflowTransactionEntity tx) =>
      FirestoreSyncManager.syncCashflowTransaction(tx);

  @override
  Future<void> syncCustomer(CustomerEntity customer) =>
      FirestoreSyncManager.syncCustomer(customer);

  @override
  Future<void> syncHutangPiutang(HutangPiutangEntity item) =>
      FirestoreSyncManager.syncHutangPiutang(item);

  @override
  Future<void> syncSupplier(SupplierEntity supplier) =>
      FirestoreSyncManager.syncSupplier(supplier);

  @override
  Future<void> syncProductionTask(ProductionTaskEntity task) =>
      FirestoreSyncManager.syncProductionTask(task);

  @override
  Future<void> syncActivityLog(ActivityLogEntity log) =>
      FirestoreSyncManager.syncActivityLog(log);

  @override
  Future<void> syncDoc(String koleksi, String id, Map<String, dynamic> data) =>
      FirestoreSyncManager.syncDoc(koleksi, id, data);

  @override
  Future<void> syncBatch(StockBatchEntity b, int? delta) =>
      FirestoreSyncManager.syncBatch(b, delta);

  @override
  Future<void> syncJurnal(JurnalEntity jurnal, List<JurnalBarisEntity> baris) =>
      FirestoreSyncManager.syncJurnal(jurnal, baris);

  @override
  Future<void> syncTutupBuku(String tanggalKunci) =>
      FirestoreSyncManager.syncTutupBuku(tanggalKunci);

  @override
  Future<void> syncProspek(ProspekEntity p) =>
      FirestoreSyncManager.syncProspek(p);

  @override
  Future<void> syncKaryawan(KaryawanEntity k) =>
      FirestoreSyncManager.syncKaryawan(k);

  @override
  Future<void> syncHppCustomer(HppCustomerEntity h) =>
      FirestoreSyncManager.syncHppCustomer(h);

  @override
  Future<void> syncHppStandar(ProductBomEntity b) =>
      FirestoreSyncManager.syncHppStandar(b);

  @override
  Future<void> syncReturBarang(ReturBarangEntity retur) =>
      FirestoreSyncManager.syncReturBarang(retur);

  @override
  Future<void> syncPurchaseOrder(
    PurchaseOrderEntity po,
    List<PurchaseOrderItemEntity> items,
  ) => FirestoreSyncManager.syncPurchaseOrder(po, items);

  @override
  Future<void> syncCompanyProfile(CompanyProfileEntity profile) =>
      FirestoreSyncManager.syncCompanyProfile(profile);

  @override
  Future<void> commitBatch({
    List<ProductEntity> products = const [],
    List<StockBatchEntity> batches = const [],
    HutangPiutangEntity? hutang,
    CashflowTransactionEntity? cashflowBeli,
    CashflowTransactionEntity? cashflowOngkir,
    PurchaseOrderEntity? po,
    List<PurchaseOrderItemEntity> poItems = const [],
  }) => FirestoreSyncManager.commitBatch(
    products: products,
    batches: batches,
    hutang: hutang,
    cashflowBeli: cashflowBeli,
    cashflowOngkir: cashflowOngkir,
    po: po,
    poItems: poItems,
  );

  @override
  Future<bool> commitPaymentBatch({
    PaymentEntity? payment,
    required CashflowTransactionEntity cashflow,
    InvoiceEntity? invoice,
    HutangPiutangEntity? hutangPiutang,
    HutangPiutangEntity? hutangLebihBayar,
  }) => FirestoreSyncManager.commitPaymentBatch(
    payment: payment,
    cashflow: cashflow,
    invoice: invoice,
    hutangPiutang: hutangPiutang,
    hutangLebihBayar: hutangLebihBayar,
  );

  @override
  Future<void> deleteDocFromCloud(String collection, String id) =>
      FirestoreSyncManager.deleteDocFromCloud(collection, id);

  @override
  Future<void> deleteProductFromCloud(String kodeBarang) =>
      FirestoreSyncManager.deleteProductFromCloud(kodeBarang);

  @override
  Future<void> deleteInvoiceFromCloud(String invoiceId) =>
      FirestoreSyncManager.deleteInvoiceFromCloud(invoiceId);

  @override
  Future<void> deleteCustomerFromCloud(String customerId) =>
      FirestoreSyncManager.deleteCustomerFromCloud(customerId);

  @override
  Future<void> deleteHutangPiutangFromCloud(String id) =>
      FirestoreSyncManager.deleteHutangPiutangFromCloud(id);

  @override
  Future<void> deleteSupplierFromCloud(String id) =>
      FirestoreSyncManager.deleteSupplierFromCloud(id);

  @override
  Future<void> deleteProductionTaskFromCloud(String id) =>
      FirestoreSyncManager.deleteProductionTaskFromCloud(id);

  @override
  Future<void> deleteProspekFromCloud(String id) =>
      FirestoreSyncManager.deleteProspekFromCloud(id);

  @override
  Future<void> deleteHppCustomerFromCloud(String id) =>
      FirestoreSyncManager.deleteHppCustomerFromCloud(id);

  @override
  Future<void> deleteHppStandarFromCloud(String kodeBarang) =>
      FirestoreSyncManager.deleteHppStandarFromCloud(kodeBarang);

  @override
  Future<void> deleteReturBarangFromCloud(String id) =>
      FirestoreSyncManager.deleteReturBarangFromCloud(id);
}
