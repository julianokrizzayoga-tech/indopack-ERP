// I2 (P3-2): Pemecahan tanggung jawab manajemen stok, batch FIFO & opname dari IndopackRepository.
// Semua metode tetap dapat dipanggil lewat IndopackRepository karena diekspor ulang.
// ignore_for_file: constant_identifier_names

import 'dart:math' as math;

import 'entities.dart';
import 'firestore_sync_manager.dart';
import 'helpers.dart';
import 'indopack_repository.dart';

extension StockRepository on IndopackRepository {
  /// Kirim satu batch ke cloud: belum pernah terkirim → utuh, sesudahnya hanya selisih sisa.
  Future<void> syncBatch(String id) async {
    final i = db.stockBatches.indexWhere((b) => b.id == id);
    if (i < 0) return;
    final b = db.stockBatches[i];
    final lama = b.tersisaTersinkron;
    if (lama == b.qtyTersisa) return;
    db.stockBatches[i] = b.copyWith(tersisaTersinkron: b.qtyTersisa);
    await FirestoreSyncManager.syncBatch(
        db.stockBatches[i], lama == null ? null : b.qtyTersisa - lama);
  }

  /// Unggah batch yang belum pernah terkirim (batch lama sebelum sinkron batch ada). Dipanggil saat login.
  Future<void> unggahBatchTertunda() async {
    for (final b
        in db.stockBatches.where((b) => b.tersisaTersinkron == null).toList()) {
      await syncBatch(b.id);
    }
  }

  /// Samakan sisa batch dengan stok barang (Odoo: quant = on hand). Kelebihan batch dipakai FIFO,
  /// kekurangan jadi batch "Penyesuaian stok" dengan harga beli master. Hasil: jumlah barang yang disesuaikan.
  Future<int> selaraskanBatch([String? kodeBarang]) async {
    var n = 0;
    for (final p in db.store.products.values
        .where((p) => kodeBarang == null || p.kodeBarang == kodeBarang)
        .toList()) {
      final sisa = db.stockBatches
          .where((b) => b.kodeBarang == p.kodeBarang)
          .fold(0, (s, b) => s + b.qtyTersisa);
      final stok = math.max(0, p.stockQty);
      if (sisa == stok) continue;
      if (sisa > stok) {
        await ambilStokFifo(p.kodeBarang, sisa - stok);
      } else {
        await recordIncomingStockBatch(
          kodeBarang: p.kodeBarang,
          qty: stok - sisa,
          hppSatuan: p.hargaBeli,
          noPoOrRef: 'Penyesuaian stok',
        );
      }
      n++;
    }
    return n;
  }

  Future<double> consumeStockFifo(String kodeBarang, int qtyNeeded) async =>
      (await ambilStokFifo(kodeBarang, qtyNeeded)).hpp;

  /// Asal satu batch: "PO-0012 · Sumber Plastik · 2026-10-12".
  String labelBatch(StockBatchEntity b) => [
        b.noPoPabrik,
        if (b.supplierId != null)
          db.store.suppliers[b.supplierId]?.nama ?? b.supplierId,
        DateTime.fromMillisecondsSinceEpoch(b.tanggalMasuk)
            .toIso8601String()
            .substring(0, 10),
      ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');

  /// Pesanan yang memakai batch [b] (lacak batch ke customer untuk klaim/recall): (invoice, qty).
  /// Dibaca dari `asalBatch` baris invoice: "label × qty; ..." lalu " | Tutup KODE: ..." untuk tutup.
  List<(InvoiceEntity, int)> pemakaianBatch(StockBatchEntity b) {
    final awalan = '${labelBatch(b)} × ';
    final out = <(InvoiceEntity, int)>[];
    for (final it in db.store.invoiceItems.values) {
      final asal = it.asalBatch ?? '';
      if (asal.isEmpty) continue;
      var qty = 0;
      for (final (i, bagian) in asal.split(' | ').indexed) {
        var kode = it.kodeBarang, isi = bagian;
        if (i > 0) {
          final m = RegExp(r'^Tutup (\S+): (.*)$').firstMatch(bagian);
          if (m == null) continue;
          kode = m.group(1)!;
          isi = m.group(2)!;
        }
        if (kode != b.kodeBarang) continue;
        for (final e in isi.split('; ')) {
          if (e.startsWith(awalan)) {
            qty += int.tryParse(e.substring(awalan.length)) ?? 0;
          }
        }
      }
      final inv = db.store.invoices[it.invoiceId];
      if (qty > 0 && inv != null) out.add((inv, qty));
    }
    return out;
  }

  /// Ambil stok FIFO: modal rata-rata per pcs + batch yang terpakai (lacak batch ala Odoo).
  /// [defisit] mencatat sisa kebutuhan yang tidak tercukupi oleh batch fisik yang tersedia.
  Future<
      ({
        double hpp,
        String asal,
        List<({StockBatchEntity batch, int qty})> rincian,
        int defisit
      })> ambilStokFifo(
    String kodeBarang,
    int qtyNeeded, {
    bool izinkanTanpaBatch = false,
  }) async {
    if (qtyNeeded <= 0) {
      return (
        hpp: 0.0,
        asal: '',
        rincian: const <({StockBatchEntity batch, int qty})>[],
        defisit: 0,
      );
    }
    final asal = <String>[];
    final rincian = <({StockBatchEntity batch, int qty})>[];
    final batches = db.stockBatches
        .where((b) => b.kodeBarang == kodeBarang && b.qtyTersisa > 0)
        .toList()
      ..sort((a, b) => a.tanggalMasuk.compareTo(b.tanggalMasuk));
    int remainingToConsume = qtyNeeded;
    double totalCost = 0.0;
    int consumedCount = 0;

    for (final batch in batches) {
      if (remainingToConsume <= 0) break;
      final take = math.min(batch.qtyTersisa, remainingToConsume);
      final idx = db.stockBatches.indexWhere((x) => x.id == batch.id);
      if (idx >= 0) {
        db.stockBatches[idx] =
            batch.copyWith(qtyTersisa: batch.qtyTersisa - take);
        await syncBatch(batch.id);
      }
      totalCost += take * batch.hargaBeliPabrik;
      consumedCount += take;
      remainingToConsume -= take;
      if (take > 0) {
        asal.add('${labelBatch(batch)} × $take');
        rincian.add((batch: batch, qty: take));
      }
    }

    final defisit = remainingToConsume;
    if (remainingToConsume > 0) {
      final prod = db.store.products[kodeBarang];
      final fallbackHpp = prod?.hargaBeli ?? 0.0;
      totalCost += remainingToConsume * fallbackHpp;
      consumedCount += remainingToConsume;
      asal.add('DEFISIT: tanpa batch × $remainingToConsume');
    }
    return (
      hpp: consumedCount > 0 ? totalCost / consumedCount : 0.0,
      asal: asal.join('; '),
      rincian: rincian,
      defisit: defisit,
    );
  }

  List<StockBatchEntity> getBatchesForProduct(String kodeBarang) {
    final list =
        db.stockBatches.where((b) => b.kodeBarang == kodeBarang).toList();
    list.sort((a, b) => a.tanggalMasuk.compareTo(b.tanggalMasuk));
    return list;
  }

  Future<void> deductStockForInvoice(
    InvoiceEntity invoice,
    List<InvoiceItemEntity> items,
  ) async {
    final nowStr = Formatters.getCurrentDateTimeStr();
    for (final it in items) {
      final prod = db.store.products[it.kodeBarang];
      if (prod == null) {
        throw ArgumentError(
            'Barang dengan kode ${it.kodeBarang} tidak ditemukan di master!');
      }
      final newStock = prod.stockQty - it.qty;
      db.store.products[it.kodeBarang] = prod.copyWith(stockQty: newStock);
      final fifo = await ambilStokFifo(it.kodeBarang, it.qty);
      db.store.invoiceItems[it.id] =
          it.copyWith(hppFifoPerPcs: fifo.hpp, asalBatch: fifo.asal);

      db.stockMovements.add(StockMovementEntity(
        id: db.nextMovementId(),
        tanggal: nowStr,
        kodeBarang: it.kodeBarang,
        tipe: 'KELUAR',
        qty: it.qty,
        referensi: 'Invoice ${invoice.nomorInvoice}',
        saldoSetelah: newStock,
        catatan: newStock < 0
            ? 'MINUS! Make-to-Order dipicu untuk menutupi defisit'
            : 'Penjualan Invoice (FIFO)',
        invoiceId: invoice.id,
        hargaSatuan: it.hargaSatuan,
      ));

      final lidColor = it.warnaTutup?.trim() ?? '-';
      if (lidColor.isEmpty || lidColor == '-' || it.qtyTutup <= 0) continue;
      final lidProduct = (it.pairedKodeBarang == null
              ? null
              : db.store.products[it.pairedKodeBarang!]) ??
          await resolveMatchingLid(prod, lidColor);
      if (lidProduct == null) continue;
      final curLid = db.store.products[lidProduct.kodeBarang]!;
      final newLidStock = curLid.stockQty - it.qtyTutup;
      db.store.products[lidProduct.kodeBarang] =
          curLid.copyWith(stockQty: newLidStock);
      final fifoTutup = await ambilStokFifo(lidProduct.kodeBarang, it.qtyTutup);
      final baris = db.store.invoiceItems[it.id]!;
      db.store.invoiceItems[it.id] = baris.copyWith(
          asalBatch:
              '${baris.asalBatch} | Tutup ${lidProduct.kodeBarang}: ${fifoTutup.asal}');

      db.stockMovements.add(StockMovementEntity(
        id: db.nextMovementId(),
        tanggal: nowStr,
        kodeBarang: lidProduct.kodeBarang,
        tipe: 'KELUAR',
        qty: it.qtyTutup,
        referensi: 'Invoice ${invoice.nomorInvoice} $REF_TUTUP_BUNDLING',
        saldoSetelah: newLidStock,
        catatan: 'Penjualan Bundling Tutup (${it.qtyTutup} pcs)',
        invoiceId: invoice.id,
        hargaSatuan: curLid.hargaBeli,
      ));
    }
  }

  /// Invoice tidak boleh terbit melebihi stok tersedia (stok fisik − dipesan pesanan lain).
  Future<void> pastikanStokCukup(
    Map<String, int> diminta, {
    String? kecuali,
  }) async {
    final dipesan = await stokDipesan(kecuali: kecuali);
    final kurang = <String>[];
    for (final e in diminta.entries) {
      final p = db.store.products[e.key];
      final tersedia = (p?.stockQty ?? 0) - (dipesan[e.key] ?? 0);
      if (e.value > tersedia) {
        kurang.add(
            '${p?.namaBarang ?? e.key}: tersedia ${Formatters.formatNumber(math.max(0, tersedia))}, diminta ${Formatters.formatNumber(e.value)}');
      }
    }
    if (kurang.isNotEmpty) {
      throw ArgumentError(
          'Stok kurang, invoice tidak bisa diterbitkan. ${kurang.join('; ')}');
    }
  }

  /// Sama dengan [pastikanStokCukup] untuk draft yang akan dikonfirmasi: cup dan tutup bundelnya.
  Future<void> pastikanStokInvoice(String invoiceId) async {
    final diminta = <String, int>{};
    for (final it in db.store.invoiceItems.values
        .where((i) => i.invoiceId == invoiceId)) {
      diminta[it.kodeBarang] = (diminta[it.kodeBarang] ?? 0) + it.qty;
      final tutup = it.pairedKodeBarang;
      if (tutup != null && it.qtyTutup > 0) {
        diminta[tutup] = (diminta[tutup] ?? 0) + it.qtyTutup;
      }
    }
    await pastikanStokCukup(diminta, kecuali: invoiceId);
  }
}
