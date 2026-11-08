// Selisih faktur supplier (Odoo: price difference). Keputusan owner 2026-11-08: biaya tambahan / potongan di
// faktur ikut mengubah modal per pcs barang dari barang masuk itu. Selisih dibagi rata per pcs; stok yang
// masih ada dinaikkan/diturunkan modal batch-nya, bagian yang sudah keluar dicatat ke HPP. Jurnal lewat
// mutasi SELISIH_HARGA (qty 0, jadi jumlah stok tidak berubah), lawannya Pembelian belum ditagih.
import 'entities.dart';
import 'firestore_sync_manager.dart';
import 'helpers.dart' show Formatters;
import 'indopack_repository.dart';

const tipeSelisihHarga = 'SELISIH_HARGA';

/// Penanda mutasi SELISIH_HARGA untuk bagian yang sudah keluar (jurnal ke HPP, bukan Persediaan).
const selisihSudahKeluar = 'SUDAH_KELUAR';

extension SelisihFaktur on IndopackRepository {
  /// Terapkan [selisih] (Rp, + tambahan / − potongan) ke batch barang masuk yang ber-referensi sama
  /// dengan [hutang]. Mengembalikan jumlah batch yang disesuaikan (0 = barang masuknya tidak ditemukan).
  Future<int> terapkanSelisihFaktur(HutangPiutangEntity hutang, double selisih, {String? nomorFaktur}) async {
    if (selisih.abs() < 0.5) return 0;
    final ref = RegExp(r'Ref: ([^)]+)\)').firstMatch(hutang.keterangan)?.group(1)?.trim();
    if (ref == null || ref.isEmpty || ref == '-') return 0;
    final batches = db.stockBatches.where((b) => b.noPoPabrik == ref).toList();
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
      final nilaiAda = b.qtyTersisa * perPcs;
      masihAda[b.kodeBarang] = (masihAda[b.kodeBarang] ?? 0) + nilaiAda;
      keluarPcs[b.kodeBarang] = (keluarPcs[b.kodeBarang] ?? 0) + (b.qtyMasuk - b.qtyTersisa);
      sisaSelisih -= nilaiAda;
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
}
