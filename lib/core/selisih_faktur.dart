// Selisih faktur supplier (Odoo: price difference). Keputusan owner 2026-11-08: biaya tambahan / potongan di
// faktur ikut mengubah modal per pcs barang dari barang masuk itu. Selisih dibagi rata per pcs; stok yang
// masih ada dinaikkan/diturunkan modal batch-nya, bagian yang sudah keluar dicatat ke HPP. Jurnal lewat
// mutasi SELISIH_HARGA (qty 0, jadi jumlah stok tidak berubah), lawannya Pembelian belum ditagih.
import 'dart:math' as math;

import 'entities.dart';
import 'firestore_sync_manager.dart';
import 'helpers.dart' show Formatters;
import 'indopack_repository.dart';

const tipeSelisihHarga = 'SELISIH_HARGA';

/// Penanda mutasi SELISIH_HARGA untuk bagian yang sudah keluar (jurnal ke HPP, bukan Persediaan).
const selisihSudahKeluar = 'SUDAH_KELUAR';

/// Satu baris faktur supplier (audit 2026-11 P4): harga per pcs di faktur dan diskon persen untuk satu barang.
class BarisFaktur {
  const BarisFaktur(this.kodeBarang, this.hargaFaktur, {this.diskonPersen = 0});
  final String kodeBarang;
  final double hargaFaktur, diskonPersen;

  double get hargaBersih => hargaFaktur * (1 - diskonPersen / 100);
}

/// Referensi barang masuk di keterangan hutang ("... (Ref: PO/IPL/...)").
String? refHutangPembelian(HutangPiutangEntity hutang) {
  final ref = RegExp(r'Ref: ([^)]+)\)').firstMatch(hutang.keterangan)?.group(1)?.trim();
  return ref == null || ref.isEmpty || ref == '-' ? null : ref;
}

/// Baca jumlah pcs dari [label] batch di teks [asalBatch] baris invoice.
/// Mengembalikan total pcs dan rincian per nomor kiriman sebagian (`Kirim k: ...`).
({int total, Map<int, int> perKiriman}) bacaAsalBatch(String? asalBatch, String label) {
  if (asalBatch == null || asalBatch.isEmpty || label.isEmpty) {
    return (total: 0, perKiriman: const {});
  }
  final awalan = '$label × ';
  var total = 0;
  final perKiriman = <int, int>{};
  for (final bagian in asalBatch.split(' | ')) {
    if (bagian.startsWith('Tutup ')) continue;
    int? ke;
    var isi = bagian;
    final m = RegExp(r'^Kirim (\d+): (.*)$').firstMatch(bagian);
    if (m != null) {
      ke = int.tryParse(m.group(1)!);
      isi = m.group(2)!;
    }
    for (final e in isi.split('; ')) {
      if (e.startsWith(awalan)) {
        final n = int.tryParse(e.substring(awalan.length).trim()) ?? 0;
        if (n > 0) {
          total += n;
          if (ke != null) perKiriman[ke] = (perKiriman[ke] ?? 0) + n;
        }
      }
    }
  }
  return (total: total, perKiriman: perKiriman);
}

extension SelisihFaktur on IndopackRepository {
  /// Terapkan [selisih] (Rp, + tambahan / − potongan) ke batch barang masuk yang ber-referensi sama
  /// dengan [hutang]. Mengembalikan jumlah batch yang disesuaikan (0 = barang masuknya tidak ditemukan).
  /// Dengan [kodeBarang], selisih hanya untuk batch barang itu (faktur per barang).
  Future<int> terapkanSelisihFaktur(HutangPiutangEntity hutang, double selisih, {String? nomorFaktur, String? kodeBarang}) async {
    if (selisih.abs() < 0.5) return 0;
    final ref = refHutangPembelian(hutang);
    if (ref == null) return 0;
    final batches = db.stockBatches.where((b) => b.noPoPabrik == ref && (kodeBarang == null || b.kodeBarang == kodeBarang)).toList();
    final totalPcs = batches.fold<int>(0, (s, b) => s + b.qtyMasuk);
    if (totalPcs <= 0) return 0;
    final perPcs = selisih / totalPcs;

    final masihAda = <String, double>{};
    final keluarPcs = <String, int>{};
    var sisaSelisih = selisih;
    for (final b in batches) {
      final i = db.stockBatches.indexWhere((x) => x.id == b.id);
      final baru = b.copyWith(hargaBeliPabrik: b.hargaBeliPabrik + perPcs, tersisaTersinkron: b.tersisaTersinkron ?? b.qtyTersisa);
      db.stockBatches[i] = baru;
      await FirestoreSyncManager.syncBatch(baru, b.tersisaTersinkron == null ? null : 0);

      final label = labelBatch(b);
      var pcsKeInvoice = 0;
      for (final it in db.store.invoiceItems.values.where((x) => x.kodeBarang == b.kodeBarang).toList()) {
        final inv = db.store.invoices[it.invoiceId];
        if (inv != null && inv.statusPesanan.toLowerCase() == 'batal') continue;
        final pakai = bacaAsalBatch(it.asalBatch, label);
        if (pakai.total <= 0 || it.qty <= 0) continue;
        pcsKeInvoice += pakai.total;
        final dasarHpp = it.hppFifoPerPcs > 0
            ? it.hppFifoPerPcs
            : (it.modalCup > 0 ? it.modalCup : b.hargaBeliPabrik);
        db.store.invoiceItems[it.id] = it.copyWith(
          hppFifoPerPcs: math.max(0.0, dasarHpp + perPcs * pakai.total / it.qty),
        );
        for (final k in pakai.perKiriman.entries) {
          final sjId = 'SJ-${it.invoiceId}-K${k.key}';
          final sj = db.store.suratJalans[sjId];
          if (sj != null) {
            db.store.suratJalans[sjId] = sj.copyWith(hppKirim: (sj.hppKirim ?? 0.0) + perPcs * k.value);
          }
        }
      }

      final keluarTakTerpetakan = math.max(0, b.qtyMasuk - b.qtyTersisa - pcsKeInvoice);
      final nilaiAdaDanInvoice = (b.qtyTersisa + pcsKeInvoice) * perPcs;
      masihAda[b.kodeBarang] = (masihAda[b.kodeBarang] ?? 0) + nilaiAdaDanInvoice;
      keluarPcs[b.kodeBarang] = (keluarPcs[b.kodeBarang] ?? 0) + keluarTakTerpetakan;
      sisaSelisih -= nilaiAdaDanInvoice;
    }
    // Sisa selisih = bagian yang sudah keluar, dibagi per barang menurut pcs yang keluar (pembulatan ke barang terakhir).
    final sudahKeluar = <String, double>{};
    final kode = keluarPcs.keys.where((k) => keluarPcs[k]! > 0).toList();
    final totalKeluar = kode.fold<int>(0, (s, k) => s + keluarPcs[k]!);
    var terbagi = 0.0;
    for (var i = 0; i < kode.length; i++) {
      final v = i == kode.length - 1 ? sisaSelisih - terbagi : sisaSelisih * keluarPcs[kode[i]]! / totalKeluar;
      sudahKeluar[kode[i]] = v;
      terbagi += v;
    }

    final tgl = Formatters.getCurrentDateTimeStr();
    final ket = 'Selisih faktur${nomorFaktur == null ? '' : ' $nomorFaktur'} (Ref: $ref)';
    void catat(String kodeBarang, double nilai, String? penanda) {
      if (nilai.abs() < 0.01) return;
      db.stockMovements.add(StockMovementEntity(
        id: db.nextMovementId(),
        tanggal: tgl,
        kodeBarang: kodeBarang,
        tipe: tipeSelisihHarga,
        qty: 0,
        referensi: ket,
        saldoSetelah: db.store.products[kodeBarang]?.stockQty ?? 0,
        catatan: '${nilai > 0 ? 'Tambah' : 'Kurang'} modal ${Formatters.formatRupiah(nilai.abs())}'
            '${penanda == null ? ' (stok yang masih ada)' : ' (sudah keluar, ke HPP)'}',
        kategoriKeluarManual: penanda,
        hargaSatuan: nilai,
      ));
    }

    masihAda.forEach((k, v) => catat(k, v, null));
    sudahKeluar.forEach((k, v) => catat(k, v, selisihSudahKeluar));
    return batches.length;
  }

  /// Selisih per barang dari [baris] faktur: (harga bersih faktur − harga saat diterima) × qty diterima.
  /// Harga saat diterima = harga di PO (tanpa ongkir), atau harga barang masuk tanpa PO.
  Map<String, double> selisihPerBarang(HutangPiutangEntity hutang, List<BarisFaktur> baris) {
    final ref = refHutangPembelian(hutang);
    if (ref == null) return const {};
    final hasil = <String, double>{};
    for (final f in baris) {
      final qty = db.stockBatches.where((b) => b.noPoPabrik == ref && b.kodeBarang == f.kodeBarang).fold<int>(0, (s, b) => s + b.qtyMasuk);
      if (qty <= 0) continue;
      final po = hutang.poId == null ? null : db.store.purchaseOrderItems.values.where((i) => i.poId == hutang.poId && i.kodeBarang == f.kodeBarang).firstOrNull;
      final masuk = db.stockMovements.where((m) => m.tipe == 'MASUK' && m.kodeBarang == f.kodeBarang && (m.catatan ?? '').contains('Ref: $ref')).firstOrNull;
      final terima = po?.hargaSatuan ?? masuk?.hargaSatuan;
      if (terima == null) continue;
      final selisih = ((f.hargaBersih - terima) * qty).roundToDouble();
      if (selisih.abs() >= 0.5) hasil[f.kodeBarang] = selisih;
    }
    return hasil;
  }

  /// Sesudah faktur dilengkapi dengan [baris] faktur, perbarui [hargaBeli] master barang =
  /// harga bersih faktur + ongkir per pcs penerimaan itu, HANYA jika penerimaan ini yang terbaru
  /// untuk barang tersebut. Riwayat harga dicatat dengan sumber `Faktur <nomor>`.
  Future<void> perbaruiHargaBeliDariFaktur(
    HutangPiutangEntity hutang,
    String nomorFaktur,
    List<BarisFaktur> baris,
  ) async {
    final ref = refHutangPembelian(hutang);
    for (final f in baris) {
      final p = db.store.products[f.kodeBarang];
      if (p == null) continue;

      final batchesBarang = db.stockBatches.where((b) => b.kodeBarang == f.kodeBarang).toList();
      bool penerimaanTerbaru = false;
      if (batchesBarang.isNotEmpty) {
        final batchTerbaru = batchesBarang.reduce((a, b) {
          if (a.tanggalMasuk != b.tanggalMasuk) {
            return a.tanggalMasuk > b.tanggalMasuk ? a : b;
          }
          return db.stockBatches.indexOf(a) > db.stockBatches.indexOf(b) ? a : b;
        });
        penerimaanTerbaru = ref != null && batchTerbaru.noPoPabrik == ref;
      } else {
        final mutasiBarang = db.stockMovements.where((m) => m.tipe == 'MASUK' && m.kodeBarang == f.kodeBarang).toList();
        if (mutasiBarang.isNotEmpty) {
          final mutasiTerbaru = mutasiBarang.last;
          penerimaanTerbaru = ref != null && (mutasiTerbaru.catatan ?? '').contains('Ref: $ref');
        }
      }

      if (!penerimaanTerbaru) continue;

      final po = hutang.poId == null
          ? null
          : db.store.purchaseOrderItems.values
              .where((i) => i.poId == hutang.poId && i.kodeBarang == f.kodeBarang)
              .firstOrNull;
      final masuk = ref == null
          ? null
          : db.stockMovements
              .where((m) =>
                  m.tipe == 'MASUK' &&
                  m.kodeBarang == f.kodeBarang &&
                  (m.catatan ?? '').contains('Ref: $ref'))
              .firstOrNull;
      final ongkirPerPcs = (masuk != null && po != null)
          ? math.max(0.0, masuk.hargaSatuan - po.hargaSatuan)
          : 0.0;
      final hargaBaru = f.hargaBersih + ongkirPerPcs;

      if (hargaBaru > 0 && (p.hargaBeli - hargaBaru).abs() >= 0.01) {
        await saveProduct(
          p.copyWith(hargaBeli: hargaBaru),
          isNew: false,
          sumberHarga: 'Faktur $nomorFaktur',
        );
      }
    }
  }
}
