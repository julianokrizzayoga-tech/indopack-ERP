// I2 (P3-2): Pemecahan tanggung jawab manajemen stok, batch FIFO & opname dari IndopackRepository.
// Semua metode tetap dapat dipanggil lewat IndopackRepository karena diekspor ulang.
// ignore_for_file: constant_identifier_names

import 'dart:math' as math;

import 'akuntansi.dart' show normalTanggal;
import 'entities.dart';
import 'helpers.dart';
import 'indopack_repository.dart';
import 'jadwal_produksi.dart' show LocalDate;

extension StockRepository on IndopackRepository {
  Future<void> recordManualStockMovement({
    required String kodeBarang,
    required int qty,
    required String tipe,
    required String referensi,
    String? catatan,
    String? supplierId,
    String? kategoriKeluarManual,
    String? tujuanManual,
    double? hargaSatuan,
    String? fotoLampiranPath,
    String? tanggal,
  }) async {
    final prod = db.store.products[kodeBarang];
    if (prod == null) {
      throw ArgumentError('Barang dengan kode $kodeBarang tidak ditemukan!');
    }
    // Tanggal barang benar-benar datang (audit P3): dulu selalu hari input, sehingga laporan stok dan FIFO bergeser.
    final now = DateTime.now();
    final tgl = tanggal == null ? null : DateTime.tryParse(normalTanggal(tanggal));
    final waktu = tgl == null
        ? now
        : DateTime(tgl.year, tgl.month, tgl.day, now.hour, now.minute, now.second);
    final waktuStr = tgl == null
        ? Formatters.getCurrentDateTimeStr()
        : '${normalTanggal(tanggal!)} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final newStock = switch (tipe) {
      'MASUK' || 'RETUR' => prod.stockQty + qty,
      'KELUAR' => prod.stockQty - qty,
      _ => prod.stockQty,
    };
    db.store.products[kodeBarang] = prod.copyWith(stockQty: newStock);
    final finalHarga = hargaSatuan ?? prod.hargaBeli;
    db.stockMovements.add(StockMovementEntity(
      id: db.nextMovementId(),
      tanggal: waktuStr,
      kodeBarang: kodeBarang,
      tipe: tipe,
      qty: qty,
      referensi: referensi,
      saldoSetelah: newStock,
      catatan: catatan,
      supplierId: supplierId,
      kategoriKeluarManual: kategoriKeluarManual,
      tujuanManual: tujuanManual,
      hargaSatuan: finalHarga,
      fotoLampiranPath: fotoLampiranPath,
    ));
    if (tipe == 'MASUK' && qty > 0) {
      await recordIncomingStockBatch(
        kodeBarang: kodeBarang,
        qty: qty,
        hppSatuan: finalHarga,
        // Batch menyimpan no PO ("Ref: PO-..." di catatan) dan supplier, untuk lacak asal stok.
        noPoOrRef: RegExp(r'Ref: ([^|]+)').firstMatch(catatan ?? '')?.group(1)?.trim() ??
            referensi,
        supplierId: supplierId,
        tanggalMillis: waktu.millisecondsSinceEpoch,
      );
    }
    logActivity(
      tipe: 'STOCK',
      judul: 'Pergerakan Stok ($tipe)',
      deskripsi:
          '$kodeBarang (${prod.namaBarang}) sejumlah $qty PCS. Saldo: $newStock PCS. Ref: $referensi',
      refId: kodeBarang,
    );
    await syncProductByKodeSafely(kodeBarang);
  }

  /// Barang masuk dari supplier / stok manual (port restockManual Kotlin). [catatan] berisi "Ref: nomorPO" untuk cocok pembelian.
  Future<void> restockManual({
    required String kodeBarang,
    required int qty,
    required String tanggal,
    String? catatan,
    double? hargaSatuan,
    String? fotoLampiranPath,
    String? supplierId,
  }) =>
      recordManualStockMovement(
        kodeBarang: kodeBarang,
        qty: qty,
        tipe: 'MASUK',
        referensi: 'Restock Manual',
        catatan: catatan,
        supplierId: supplierId,
        hargaSatuan: hargaSatuan,
        fotoLampiranPath: fotoLampiranPath,
        tanggal: tanggal,
      );

  /// Restock / pembelian dari file Excel (processExcelRestockRows di Kotlin). Dengan [supplier], totalnya jadi hutang.
  Future<RestockResult> processExcelRestockRows(
    String fileName,
    List<ProductEntity> rows,
    List<String> errorRows, {
    String? supplier,
  }) async {
    final pembelian =
        supplier?.trim().isNotEmpty == true ? supplier!.trim() : null;
    final referensi = pembelian != null
        ? 'Pembelian Excel ($pembelian): $fileName'
        : 'Import Excel: $fileName';
    var totalBeli = 0.0, updated = 0, created = 0;
    final errors = [...errorRows];
    for (final item in rows) {
      try {
        final existing = db.store.products[item.kodeBarang];
        // Harga beli hasil tebakan (75% harga jual) tidak dipakai sebagai modal: pembelian memakai harga di file,
        // restock biasa memakai harga beli master. Dulu hutang & modal FIFO jadi 25% terlalu kecil.
        final cost = !item.isHargaBeliEstimasi && item.hargaBeli > 0
            ? item.hargaBeli
            : (pembelian != null && item.harga > 0
                ? item.harga
                : (existing?.hargaBeli ?? item.hargaBeli));
        final saldo = (existing?.stockQty ?? 0) + item.stockQty;
        db.store.products[item.kodeBarang] =
            existing != null ? existing.copyWith(stockQty: saldo) : item;
        final supId = pembelian != null ? idSupplierDari(pembelian) : null;
        db.stockMovements.add(StockMovementEntity(
          id: db.nextMovementId(),
          tanggal: Formatters.getCurrentDateTimeStr(),
          kodeBarang: item.kodeBarang,
          tipe: 'MASUK',
          qty: item.stockQty,
          referensi: referensi,
          saldoSetelah: saldo,
          catatan: existing != null
              ? 'Restock otomatis via import excel'
              : 'Barang baru otomatis dibuat via import excel',
          hargaSatuan: cost,
          supplierId: supId,
        ));
        // Pembelian: ref batch = ref hutang (nama file), supaya selisih faktur bisa menemukan barangnya.
        await recordIncomingStockBatch(
          kodeBarang: item.kodeBarang,
          qty: item.stockQty,
          hppSatuan: cost,
          noPoOrRef: pembelian != null ? fileName : 'Import $fileName',
          supplierId: supId,
        );
        totalBeli += item.stockQty * cost;
        existing != null ? updated++ : created++;
      } catch (e) {
        errors.add('Gagal memproses ${item.kodeBarang}: $e');
      }
    }
    if (pembelian != null && totalBeli > 0) {
      await recordSupplierDebtOnReceipt(
        pembelian,
        totalBeli,
        Formatters.getCurrentDateStr(),
        fileName,
      );
    }
    return RestockResult(
      totalProcessed: rows.length,
      updatedCount: updated,
      createdCount: created,
      errorList: errors,
    );
  }

  /// Impor Master Barang dari Excel
  /// Menyimpan produk baru atau memperbarui produk yang sudah ada, serta mencatat batch FIFO jika stok awal > 0.
  Future<({int created, int updated})> importMasterBarang(
    List<ProductEntity> products, {
    bool recordStockMovements = true,
  }) async {
    var created = 0;
    var updated = 0;
    final nowStr = Formatters.getCurrentDateTimeStr();

    for (final p in products) {
      final existing = db.store.products[p.kodeBarang];
      if (existing != null) {
        // Stok & penanda sinkron tetap milik barang lama: dulu penanda ikut 0, jadi seluruh stok Excel
        // terkirim sebagai tambahan ke awan (stok di HP lain jadi dobel). Selisih stok lewat opname (naik & turun,
        // dengan FIFO & jurnal); dulu stok yang turun diganti diam-diam tanpa catatan.
        db.store.products[p.kodeBarang] = p.copyWith(
          stockQty: existing.stockQty,
          stokTersinkron: existing.stokTersinkron,
        );
        updated++;
        if (p.stockQty != existing.stockQty) {
          if (recordStockMovements) {
            await performStockOpname(
              p.kodeBarang,
              p.stockQty,
              'Stok dari impor master barang',
            );
          } else {
            db.store.products[p.kodeBarang] =
                db.store.products[p.kodeBarang]!.copyWith(stockQty: p.stockQty);
          }
        }
        continue;
      }
      db.store.products[p.kodeBarang] = p;
      created++;
      if (recordStockMovements && p.stockQty > 0) {
        db.stockMovements.add(StockMovementEntity(
          id: db.nextMovementId(),
          tanggal: nowStr,
          kodeBarang: p.kodeBarang,
          tipe: 'MASUK',
          qty: p.stockQty,
          // Awalan "Import Excel" = stok awal (jurnal ke ekuitas saldo awal, bukan pembelian tanpa hutang).
          referensi: 'Import Excel: master barang',
          saldoSetelah: p.stockQty,
          catatan: 'Stok awal master barang via impor Excel',
          hargaSatuan: p.hargaBeli,
        ));
        await recordIncomingStockBatch(
          kodeBarang: p.kodeBarang,
          qty: p.stockQty,
          hppSatuan: p.hargaBeli,
          noPoOrRef: 'Impor Master Barang',
        );
      }
    }
    return (created: created, updated: updated);
  }

  Future<void> recordIncomingStockBatch({
    required String kodeBarang,
    required int qty,
    required double hppSatuan,
    required String noPoOrRef,
    int? tanggalMillis,
    String? supplierId,
  }) async {
    if (qty <= 0) return;
    final idSup = supplierId != null && supplierId.isNotEmpty
        ? idSupplierDari(supplierId)
        : null;
    final batch = StockBatchEntity(
      id: 'BATCH-${DateTime.now().millisecondsSinceEpoch}-${IndopackRepository.nextSeq()}',
      kodeBarang: kodeBarang,
      noPoPabrik: noPoOrRef,
      supplierId: idSup,
      tanggalMasuk: tanggalMillis ?? DateTime.now().millisecondsSinceEpoch,
      qtyMasuk: qty,
      qtyTersisa: qty,
      hargaBeliPabrik: hppSatuan,
    );
    db.stockBatches.add(batch);
    await syncBatch(batch.id);
  }
  /// Kirim satu batch ke cloud: belum pernah terkirim → utuh, sesudahnya hanya selisih sisa.
  Future<void> syncBatch(String id) async {
    final i = db.stockBatches.indexWhere((b) => b.id == id);
    if (i < 0) return;
    final b = db.stockBatches[i];
    final lama = b.tersisaTersinkron;
    if (lama == b.qtyTersisa) return;
    db.stockBatches[i] = b.copyWith(tersisaTersinkron: b.qtyTersisa);
    await syncClient.syncBatch(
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
      final sudahKeluar = db.stockMovements
          .where((m) =>
              m.invoiceId == invoice.id &&
              m.kodeBarang == it.kodeBarang &&
              m.tipe == 'KELUAR')
          .fold<int>(0, (s, m) => s + m.qty);
      final sisaPerluKeluar = it.qty - sudahKeluar;

      if (sisaPerluKeluar > 0) {
        final newStock = prod.stockQty - sisaPerluKeluar;
        db.store.products[it.kodeBarang] = prod.copyWith(stockQty: newStock);
        final fifo = await ambilStokFifo(it.kodeBarang, sisaPerluKeluar);
        db.store.invoiceItems[it.id] =
            it.copyWith(hppFifoPerPcs: fifo.hpp, asalBatch: fifo.asal);

        db.stockMovements.add(StockMovementEntity(
          id: db.nextMovementId(),
          tanggal: nowStr,
          kodeBarang: it.kodeBarang,
          tipe: 'KELUAR',
          qty: sisaPerluKeluar,
          referensi: 'Invoice ${invoice.nomorInvoice}',
          saldoSetelah: newStock,
          catatan: newStock < 0
              ? 'MINUS! Make-to-Order dipicu untuk menutupi defisit'
              : 'Penjualan Invoice (FIFO)',
          invoiceId: invoice.id,
          hargaSatuan: it.hargaSatuan,
        ));
      }

      final lidColor = it.warnaTutup?.trim() ?? '-';
      if (lidColor.isEmpty || lidColor == '-' || it.qtyTutup <= 0) continue;
      final lidProduct = (it.pairedKodeBarang == null
              ? null
              : db.store.products[it.pairedKodeBarang!]) ??
          await resolveMatchingLid(prod, lidColor);
      if (lidProduct == null) continue;
      final curLid = db.store.products[lidProduct.kodeBarang]!;
      final sudahLidKeluar = db.stockMovements
          .where((m) =>
              m.invoiceId == invoice.id &&
              m.kodeBarang == lidProduct.kodeBarang &&
              m.tipe == 'KELUAR')
          .fold<int>(0, (s, m) => s + m.qty);
      final sisaLidKeluar = it.qtyTutup - sudahLidKeluar;

      if (sisaLidKeluar > 0) {
        final newLidStock = curLid.stockQty - sisaLidKeluar;
        db.store.products[lidProduct.kodeBarang] =
            curLid.copyWith(stockQty: newLidStock);
        final fifoTutup = await ambilStokFifo(lidProduct.kodeBarang, sisaLidKeluar);
        final baris = db.store.invoiceItems[it.id]!;
        db.store.invoiceItems[it.id] = baris.copyWith(
            asalBatch:
                '${baris.asalBatch} | Tutup ${lidProduct.kodeBarang}: ${fifoTutup.asal}');

        db.stockMovements.add(StockMovementEntity(
          id: db.nextMovementId(),
          tanggal: nowStr,
          kodeBarang: lidProduct.kodeBarang,
          tipe: 'KELUAR',
          qty: sisaLidKeluar,
          referensi: 'Invoice ${invoice.nomorInvoice} $REF_TUTUP_BUNDLING',
          saldoSetelah: newLidStock,
          catatan: 'Penjualan Bundling Tutup ($sisaLidKeluar pcs)',
          invoiceId: invoice.id,
          hargaSatuan: curLid.hargaBeli,
        ));
      }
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

  Future<void> performStockOpname(
    String kodeBarang,
    int stokFisik, [
    String? catatan,
  ]) async {
    final prod = db.store.products[kodeBarang];
    if (prod == null) throw ArgumentError('Barang tidak ditemukan!');
    final selisih = stokFisik - prod.stockQty;
    if (selisih == 0) return;

    db.store.products[kodeBarang] = prod.copyWith(stockQty: stokFisik);
    final double nilaiPerPcs;
    if (selisih < 0) {
      nilaiPerPcs = await consumeStockFifo(kodeBarang, -selisih);
    } else {
      await recordIncomingStockBatch(
        kodeBarang: kodeBarang,
        qty: selisih,
        hppSatuan: prod.hargaBeli,
        noPoOrRef: 'OPNAME',
      );
      nilaiPerPcs = prod.hargaBeli;
    }

    final pemakaian = prod.kategori.toLowerCase().contains('bahan') && selisih < 0;
    db.stockMovements.add(StockMovementEntity(
      id: db.nextMovementId(),
      tanggal: Formatters.getCurrentDateTimeStr(),
      kodeBarang: kodeBarang,
      tipe: pemakaian ? 'KELUAR' : 'OPNAME',
      qty: selisih.abs(),
      referensi: pemakaian
          ? 'Pemakaian produksi (opname)'
          : 'Stok Opname Gudang (Selisih: $selisih)',
      saldoSetelah: stokFisik,
      catatan: catatan ?? 'Penyesuaian stok sistem ke fisik',
      kategoriKeluarManual: pemakaian ? KELUAR_PEMAKAIAN_PRODUKSI : null,
      hargaSatuan: nilaiPerPcs,
    ));
    logActivity(
      tipe: 'OPNAME',
      judul: 'Stok Opname: $kodeBarang',
      deskripsi:
          'Sistem: ${prod.stockQty} -> Fisik: $stokFisik (Selisih: $selisih)',
      refId: kodeBarang,
    );
    await syncProductByKodeSafely(kodeBarang);
  }

  Future<void> catatPemakaianBahan(
    String kodeBarang,
    int qty,
    String? catatan,
  ) async {
    if (qty <= 0) throw ArgumentError('Jumlah pemakaian harus lebih dari 0');
    final prod = db.store.products[kodeBarang];
    if (prod == null) throw ArgumentError('Barang tidak ditemukan');
    if (!prod.kategori.toLowerCase().contains('bahan')) {
      throw ArgumentError('${prod.namaBarang} bukan bahan produksi');
    }
    final sisa = prod.stockQty - qty;
    db.store.products[kodeBarang] = prod.copyWith(stockQty: sisa);
    final fifo = await consumeStockFifo(kodeBarang, qty);
    final modal = fifo > 0.0 ? fifo : prod.hargaBeli;
    db.stockMovements.add(StockMovementEntity(
      id: db.nextMovementId(),
      tanggal: Formatters.getCurrentDateTimeStr(),
      kodeBarang: kodeBarang,
      tipe: 'KELUAR',
      qty: qty,
      referensi: 'Pemakaian produksi',
      saldoSetelah: sisa,
      catatan: (catatan != null && catatan.trim().isNotEmpty) ? catatan : null,
      kategoriKeluarManual: KELUAR_PEMAKAIAN_PRODUKSI,
      hargaSatuan: modal,
    ));
    await syncProductByKodeSafely(kodeBarang);
  }

  Future<List<SelisihPembelian>> cocokPembelian() async {
    final batas =
        DateTime.now().millisecondsSinceEpoch - 90 * 24 * 60 * 60 * 1000;
    final masuk = db.stockMovements.where((m) => m.tipe == 'MASUK').toList();
    final utangPerPo = <String, List<HutangPiutangEntity>>{};
    for (final hp in db.store.hutangPiutangs.values) {
      if (hp.poId != null) {
        utangPerPo.putIfAbsent(hp.poId!, () => []).add(hp);
      }
    }
    final out = <SelisihPembelian>[];
    for (final po in db.store.purchaseOrders.values) {
      if (po.status != 'Diterima' || po.createdAt < batas) continue;
      final items = db.store.purchaseOrderItems.values
          .where((i) => i.poId == po.id)
          .toList();
      final terima = masuk
          .where((m) => m.catatan?.contains('Ref: ${po.nomorPO}') == true)
          .toList();
      final qtyTerima = items.fold<int>(
        0,
        (acc, i) =>
            acc +
            terima
                .where((m) => m.kodeBarang == i.kodeBarang)
                .fold<int>(0, (s, m) => s + m.qty),
      );
      final ongkirPerPcs = qtyTerima > 0 ? po.ongkir / qtyTerima : 0.0;
      final masalah = <String>[];
      for (final i in items) {
        final t = terima.where((m) => m.kodeBarang == i.kodeBarang).toList();
        final q = t.fold<int>(0, (s, m) => s + m.qty);
        if (q != i.qty) {
          masalah.add(
              '${i.namaBarang}: dipesan ${Formatters.formatNumber(i.qty)}, diterima ${Formatters.formatNumber(q)}');
        }
        if (q > 0 && i.hargaSatuan > 0.0) {
          final hargaTerima =
              t.fold<double>(0.0, (s, m) => s + m.qty * m.hargaSatuan) / q -
                  ongkirPerPcs;
          if ((hargaTerima - i.hargaSatuan).abs() >
              math.max(0.5, i.hargaSatuan * 0.01)) {
            masalah.add(
                '${i.namaBarang}: harga PO ${Formatters.formatRupiah(i.hargaSatuan)}, dicatat ${Formatters.formatRupiah(hargaTerima)}');
          }
        }
      }
      final nilaiTerima = items.fold<double>(
        0.0,
        (acc, i) =>
            acc +
            terima
                    .where((m) => m.kodeBarang == i.kodeBarang)
                    .fold<int>(0, (s, m) => s + m.qty) *
                i.hargaSatuan,
      );
      final faktur = (utangPerPo[po.id] ?? const [])
          .where((h) => h.statusFaktur == 'TERBIT')
          .fold<double>(0.0, (s, h) => s + h.nominal);
      if (faktur > 0.0 &&
          (faktur - nilaiTerima).abs() > math.max(1000.0, nilaiTerima * 0.01)) {
        masalah.add(
            'Faktur ${Formatters.formatRupiah(faktur)}, nilai barang diterima ${Formatters.formatRupiah(nilaiTerima)} (selisih ${Formatters.formatRupiah(faktur - nilaiTerima)})');
      }
      if (masalah.isNotEmpty) {
        out.add(SelisihPembelian(
          poId: po.id,
          nomorPO: po.nomorPO,
          supplier: db.store.suppliers[po.supplierId]?.nama ?? po.supplierId,
          masalah: masalah,
        ));
      }
    }
    return out;
  }

  Future<List<StokLambat>> stokLambatLaku(
    int hari, [
    String? hariIni,
  ]) async {
    final acuan =
        LocalDate.parse(normalTanggal(hariIni ?? Formatters.getCurrentDateStr()));
    final terakhirKeluar = <String, String>{};
    for (final m in db.stockMovements.where((m) => m.tipe == 'KELUAR')) {
      final tgl = normalTanggal(m.tanggal);
      final cur = terakhirKeluar[m.kodeBarang];
      if (cur == null || tgl.compareTo(cur) > 0) {
        terakhirKeluar[m.kodeBarang] = tgl;
      }
    }
    final out = <StokLambat>[];
    for (final p in db.store.products.values) {
      if (p.isArchived || p.stockQty <= 0) continue;
      int? diam;
      final lastStr = terakhirKeluar[p.kodeBarang];
      if (lastStr != null) {
        try {
          final lastDt = LocalDate.parse(lastStr).toDateTime();
          diam = acuan.toDateTime().difference(lastDt).inDays;
        } catch (_) {
          // Tanggal rusak dilewati: hanya memengaruhi statistik, bukan data.
        }
      }
      if (diam != null && diam < hari) continue;
      out.add(StokLambat(
        kodeBarang: p.kodeBarang,
        namaBarang: p.namaBarang,
        stok: p.stockQty,
        nilai: p.stockQty * p.hargaBeli,
        hariDiam: diam,
      ));
    }
    out.sort((a, b) => b.nilai.compareTo(a.nilai));
    return out;
  }

  Future<int> terapkanSesiOpname(
    Map<String, int> hitungan,
    String catatan,
  ) async {
    int berubah = 0;
    for (final entry in hitungan.entries) {
      final p = db.store.products[entry.key];
      if (p == null || p.stockQty == entry.value) continue;
      await performStockOpname(entry.key, entry.value, catatan);
      berubah++;
    }
    logActivity(
      tipe: 'OPNAME_SESI',
      judul: 'Sesi Stok Opname',
      deskripsi: '${hitungan.length} barang dihitung, $berubah disesuaikan',
    );
    return berubah;
  }
}
