// I1 (P3-1): Pemecahan tanggung jawab akuntansi / jurnal dari IndopackRepository.
// Semua metode tetap dapat dipanggil lewat IndopackRepository karena diekspor ulang.
// ignore_for_file: constant_identifier_names

import 'dart:math' as math;

import 'akuntansi.dart';
import 'catat_galat.dart';
import 'entities.dart';
import 'helpers.dart';
import 'impor_indopack.dart' show ImporIndopack;
import 'indopack_repository.dart';
import 'tutup_buku.dart';

class _ArsipRencanaJurnal {
  _ArsipRencanaJurnal(this.hariIni, this.perSlot);
  final String hariIni;
  final Map<String, List<RencanaJurnal>> perSlot;
}

final Expando<int> _jumlahRencanaTerakhirExp = Expando<int>('jumlahRencanaTerakhir');
final Expando<_ArsipRencanaJurnal> _cacheRencanaExp =
    Expando<_ArsipRencanaJurnal>('cacheRencanaJurnal');

extension LedgerRepository on IndopackRepository {
  int get jumlahRencanaTerakhir => _jumlahRencanaTerakhirExp[this] ?? 0;

  Map<String, double> biayaTutupBundling(List<StockMovementEntity> mutasi) {
    final map = <String, double>{};
    for (final m in mutasi) {
      if (m.invoiceId != null && m.referensi.contains(REF_TUTUP_BUNDLING)) {
        map[m.invoiceId!] = (map[m.invoiceId!] ?? 0.0) + m.qty * m.hargaSatuan;
      }
    }
    return map;
  }

  List<RencanaJurnal> rencanaJurnalSemua(String hariIni) =>
      [for (final s in _hitungRencanaPerSlot(hariIni).values) ...s];

  Map<String, List<RencanaJurnal>> _hitungRencanaPerSlot(
    String hariIni, {
    Set<String>? filterSlot,
  }) {
    final seluruh = filterSlot == null;
    final hargaBeli = {
      for (final p in db.store.products.values) p.kodeBarang: p.hargaBeli
    };
    final itemsPerInvoice = <String, List<InvoiceItemEntity>>{};
    for (final it in db.store.invoiceItems.values) {
      if (seluruh || filterSlot.contains('INV:${it.invoiceId}')) {
        itemsPerInvoice.putIfAbsent(it.invoiceId, () => []).add(it);
      }
    }
    final hpPerId =
        Map<String, HutangPiutangEntity>.from(db.store.hutangPiutangs);
    final mutasi = db.stockMovements;
    final tutupBundling = biayaTutupBundling(mutasi);
    final invoices = db.store.invoices.values.toList();

    final invoicePerNomor = {
      for (final inv in invoices) inv.nomorInvoice: inv.id
    };
    final tasks = db.store.productionTasks.values.toList();
    // H8 (P2-8): Pre-indeks taskInvoiceRefs satu kali O(N) menghindari pencarian O(NxM)
    final taskRefMap = <String, String>{};
    for (final r in db.taskInvoiceRefs) {
      taskRefMap.putIfAbsent(r.taskId, () => r.invoiceId);
    }
    final invoicePerTask = <String, String?>{
      for (final t in tasks) t.id: taskRefMap[t.id]
    };
    final invoicePerNomorTask = <String, String?>{
      for (final t in tasks) t.nomorTask: taskRefMap[t.id]
    };
    final invoicePerRetur = <String, String?>{
      for (final r in db.store.returBarangs.values) r.id: r.invoiceIdAsal
    };
    final invoicePerPayment = <String, String>{
      for (final p in db.store.payments.values) p.id: p.invoiceId
    };

    String? pesananHp(HutangPiutangEntity hp) {
      // H7 (P2-7): Prioritaskan field terstruktur sebelum fallback parsing string ID
      if (hp.invoiceId != null && hp.invoiceId!.isNotEmpty) return hp.invoiceId;
      if (hp.sumberTipe == 'INVOICE' && hp.sumberId != null) return hp.sumberId;
      if (hp.sumberTipe == 'PRODUKSI' && hp.sumberId != null) {
        return invoicePerTask[hp.sumberId];
      }
      if (hp.sumberTipe == 'RETUR' && hp.sumberId != null) {
        return invoicePerRetur[hp.sumberId];
      }
      if (hp.sumberTipe == 'SURAT_JALAN' && hp.sumberId != null) {
        return db.store.suratJalans[hp.sumberId]?.invoiceId;
      }
      if (hp.sumberTipe == 'PAYMENT' && hp.sumberId != null) {
        return invoicePerPayment[hp.sumberId];
      }

      if (hp.id.startsWith('HTG-SABLON-')) {
        return invoicePerTask[hp.id.substring('HTG-SABLON-'.length)];
      }
      if (hp.id.startsWith('HTG-FEE-')) {
        return hp.id.substring('HTG-FEE-'.length);
      }
      if (hp.id.startsWith('HTG-REFUND-')) {
        return hp.id.substring('HTG-REFUND-'.length);
      }
      if (hp.id.startsWith('HTG-RETUR-')) {
        return invoicePerRetur[hp.id.substring('HTG-RETUR-'.length)];
      }
      if (hp.id.startsWith('PTG-FEE-BATAL-')) {
        return hp.id.substring('PTG-FEE-BATAL-'.length);
      }
      if (hp.id.startsWith('PTG-FEE-')) {
        return invoicePerRetur[hp.id.substring('PTG-FEE-'.length)];
      }
      if (hp.id.startsWith('PTG-ONGKIR-')) {
        return db
            .store.suratJalans[hp.id.substring('PTG-ONGKIR-'.length)]?.invoiceId;
      }
      if (hp.id.startsWith('HTG-LEBIH-')) {
        return invoicePerPayment[hp.id.substring('HTG-LEBIH-'.length)];
      }
      return null;
    }

    String? pesananMutasi(StockMovementEntity m) {
      // H7 (P2-7): Prioritaskan field terstruktur sebelum fallback parsing string
      if (m.invoiceId != null && m.invoiceId!.isNotEmpty) return m.invoiceId;
      if (m.sumberTipe == 'INVOICE' && m.sumberId != null) return m.sumberId;
      if (m.sumberTipe == 'PRODUKSI' && m.sumberId != null) {
        return invoicePerNomorTask[m.sumberId] ?? invoicePerTask[m.sumberId];
      }
      if (m.referensi.startsWith('Reject Produksi ')) {
        return invoicePerNomorTask[
            m.referensi.substring('Reject Produksi '.length)];
      }
      final clean = m.referensi.startsWith('Batal ')
          ? m.referensi.substring('Batal '.length)
          : m.referensi;
      if (clean.startsWith('Pemakaian produksi ')) {
        return invoicePerNomorTask[
            clean.substring('Pemakaian produksi '.length)];
      }
      return null;
    }

    final slots = <String, List<RencanaJurnal>>{};
    final targetInv = seluruh
        ? invoices
        : [
            for (final k in filterSlot.where((k) => k.startsWith('INV:')))
              ?db.store.invoices[k.substring(4)],
          ];
    for (final inv in targetInv) {
      slots['INV:${inv.id}'] = jurnalInvoiceAtauPembukaan(
        inv,
        jurnalInvoice(
          inv,
          kiriman: kirimanSebagian(inv.id),
          itemsPerInvoice[inv.id] ?? const [],
          biayaTutupBundling: tutupBundling[inv.id] ?? 0.0,
          hargaBeli: (kode) => hargaBeli[kode] ?? 0.0,
        ),
      );
    }

    final kelompokBeban =
        bacaKategoriBeban(db.store.companyProfile?.kategoriBeban);
    final targetKas = seluruh
        ? db.store.cashflowTransactions.values
        : [
            for (final k in filterSlot.where((k) => k.startsWith('KAS:')))
              ?db.store.cashflowTransactions[k.substring(4)],
          ];
    for (final tx in targetKas) {
      final list = <RencanaJurnal>[...jurnalPenyusutan(tx, hariIni)];
      final hp =
          tx.hutangPiutangId != null ? hpPerId[tx.hutangPiutangId!] : null;
      final pId = tx.invoiceId ??
          (tx.referensiTransaksi != null
              ? invoicePerNomor[tx.referensiTransaksi!]
              : null) ??
          (hp != null ? pesananHp(hp) : null);
      final jk = jurnalKas(tx, hp, pId, kelompokBeban);
      if (jk != null) list.add(jk);
      slots['KAS:${tx.id}'] = list;
    }

    final targetHp = seluruh
        ? hpPerId.values
        : [
            for (final k in filterSlot.where((k) => k.startsWith('HP:')))
              ?hpPerId[k.substring(3)],
          ];
    for (final hp in targetHp) {
      final jh = jurnalHutangPiutang(hp, pesananHp(hp));
      slots['HP:${hp.id}'] = jh != null ? [jh] : const [];
    }

    final targetPay = seluruh
        ? db.store.payments.values
        : [
            for (final k in filterSlot.where((k) => k.startsWith('PAY:')))
              ?db.store.payments[k.substring(4)],
          ];
    for (final p in targetPay) {
      if (p.metode == METODE_KREDIT_RETUR && p.jumlah > 0) {
        final inv = db.store.invoices[p.invoiceId];
        final j = jurnalDua(
          'PAY-KREDIT-${p.id}',
          p.tanggal,
          inv?.nomorInvoice ?? p.invoiceId,
          'Pelunasan kredit retur ${inv?.nomorInvoice ?? p.invoiceId}',
          Akun.KREDIT_CUSTOMER,
          Akun.PIUTANG_USAHA,
          p.jumlah,
          p.invoiceId,
        );
        slots['PAY:${p.id}'] = j != null ? [j] : const [];
      } else {
        slots['PAY:${p.id}'] = const [];
      }
    }

    if (seluruh || filterSlot.contains('STK')) {
      // H8 (P2-8): Pre-indeks kredit retur supplier per ID mutasi O(N)
      final kreditReturPerMutasi = <int, double>{};
      for (final hp in hpPerId.values) {
        if (hp.id.startsWith(prefixHutangReturSupplier)) {
          final lastDash = hp.id.lastIndexOf('-');
          if (lastDash >= 0) {
            final mId = int.tryParse(hp.id.substring(lastDash + 1));
            if (mId != null) {
              kreditReturPerMutasi[mId] =
                  (kreditReturPerMutasi[mId] ?? 0.0) - hp.nominal;
            }
          }
        } else if (hp.id.startsWith(prefixPiutangReturSupplier)) {
          final mId =
              int.tryParse(hp.id.substring(prefixPiutangReturSupplier.length));
          if (mId != null) {
            kreditReturPerMutasi[mId] =
                (kreditReturPerMutasi[mId] ?? 0.0) + hp.nominal;
          }
        }
      }

      final stkList = <RencanaJurnal>[];
      for (final m in mutasi) {
        final jm = jurnalMutasiStok(
            m, pesananMutasi(m), IndopackRepository.kodePerangkat);
        if (jm != null) stkList.add(jm);
        if (m.tipe == 'RETUR_KELUAR' ||
            (m.tipe == 'KELUAR' &&
                m.kategoriKeluarManual == 'RETUR_KE_SUPPLIER')) {
          final totalKredit = kreditReturPerMutasi[m.id] ?? 0.0;
          if (totalKredit > 0.005) {
            final modalFifo = (m.qty * m.hargaSatuan).roundToDouble();
            final selisih = modalFifo - totalKredit;
            final js = jurnalSelisihReturSupplier(
                m, selisih, pesananMutasi(m), IndopackRepository.kodePerangkat);
            if (js != null) stkList.add(js);
          }
        }
      }
      slots['STK'] = stkList;
    }

    // Pastikan slot yang entitasnya dihapus tetap tercatat kosong agar cache bersih
    if (!seluruh) {
      for (final k in filterSlot) {
        slots.putIfAbsent(k, () => const []);
      }
    }
    return slots;
  }

  Future<Map<String, BiayaPerPcs>> biayaNyataPerBaris(
    Iterable<String> invoiceIds,
  ) async {
    final idSet = invoiceIds.toSet();
    final jurnalPesanan = <String, Map<String, double>>{};
    for (final b in db.store.jurnalBaris) {
      if (b.pesanan != null && idSet.contains(b.pesanan)) {
        final m = jurnalPesanan.putIfAbsent(b.pesanan!, () => {});
        m[b.akun] = (m[b.akun] ?? 0.0) + (b.debit - b.kredit);
      }
    }
    final tutupBundling = biayaTutupBundling(db.stockMovements);
    final out = <String, BiayaPerPcs>{};
    for (final id in idSet) {
      final items =
          db.store.invoiceItems.values.where((i) => i.invoiceId == id).toList();
      out.addAll(biayaPerBaris(
        items,
        jurnalPesanan[id] ?? const {},
        biayaTutupBundling: tutupBundling[id] ?? 0.0,
      ));
    }
    return out;
  }

  Future<int> postingJurnal([
    String? hariIni,
    List<RencanaJurnal>? rencanaOverride,
  ]) async {
    final tgl = hariIni ?? Formatters.getCurrentDateStr();
    final List<RencanaJurnal> rencana;
    if (rencanaOverride != null) {
      rencana = rencanaOverride;
    } else {
      final slotMap = _hitungRencanaPerSlot(tgl);
      _cacheRencanaExp[this] = _ArsipRencanaJurnal(tgl, slotMap);
      rencana = [for (final s in slotMap.values) ...s];
      _jumlahRencanaTerakhirExp[this] = rencana.length;
    }
    final kunciRencana = rencana.map((r) => r.kunci).toSet();
    final tandaTutup = db.store.jurnals.values
        .where((j) => j.kunci == KUNCI_TUTUP_BUKU)
        .toList();
    final ada = db.store.jurnals.values
        .where((j) => j.kunci != KUNCI_TUTUP_BUKU)
        .toList();
    final barisPerJurnal = <String, List<JurnalBarisEntity>>{};
    for (final b in db.store.jurnalBaris) {
      barisPerJurnal.putIfAbsent(b.jurnalId, () => []).add(b);
    }
    String? maxTutup;
    for (final t in tandaTutup) {
      if (maxTutup == null || t.tanggal.compareTo(maxTutup) > 0) {
        maxTutup = t.tanggal;
      }
    }
    final baru = rencanaPosting(
      rencana,
      ada,
      barisPerJurnal,
      tgl,
      janganBalikKalauHilang: (k) =>
          k.startsWith('STK-') || k.startsWith('RETUR-SELISIH-'),
      kunciSampai: maxTutup,
    );
    final balikKarenaHilang = baru
        .where((j) =>
            j.jurnal.dibalikDari != null &&
            !kunciRencana.contains(j.jurnal.kunci))
        .length;
    if (balikKarenaHilang > 25) {
      throw StateError(
          'Posting jurnal dibatalkan: $balikKarenaHilang sumber hilang sekaligus, cek sinkron data dulu');
    }
    if (rencanaOverride == null) {
      db.log.bersihkanJurnalDirty();
    }
    if (baru.isEmpty) return 0;
    for (final j in baru) {
      // P1-4 (temuan LP-5): Assert total debit = total kredit per JurnalBaru sebelum disimpan
      final totalDebit =
          bulatAkun(j.baris.fold<double>(0.0, (s, b) => s + b.debit));
      final totalKredit =
          bulatAkun(j.baris.fold<double>(0.0, (s, b) => s + b.kredit));
      if ((totalDebit - totalKredit).abs() > 0.01) {
        throw StateError(
          'Jurnal ${j.jurnal.kunci} (${j.jurnal.id}) tidak seimbang: debit=$totalDebit, kredit=$totalKredit',
        );
      }
      assert((totalDebit - totalKredit).abs() <= 0.01,
          'Jurnal ${j.jurnal.kunci} (${j.jurnal.id}) tidak seimbang: debit=$totalDebit, kredit=$totalKredit');

      db.store.jurnals[j.jurnal.id] = j.jurnal;
      db.store.jurnalBaris.addAll(j.baris);
      try {
        await syncClient.syncJurnal(j.jurnal, j.baris);
      } catch (e) {
        catatGalat('repo.syncJurnal', e);
      }
    }
    return baru.length;
  }

  /// I4 (P3-4): Posting jurnal inkremental berdasarkan kunci dirty di [ChangeLog].
  /// Melewati kalkulasi jika tidak ada data relevan yang berubah, atau hanya menghitung ulang
  /// entitas yang berubah dengan paritas hasil 100% terhadap [postingJurnal] penuh.
  Future<int> postingJurnalInkremental([String? hariIni]) async {
    final tgl = hariIni ?? Formatters.getCurrentDateStr();
    final dirty = db.log.jurnalDirty;
    final mutasiDirty = db.log.mutasiStokDirty;
    final cache = _cacheRencanaExp[this];

    if (dirty.isEmpty &&
        !mutasiDirty &&
        cache != null &&
        cache.hariIni == tgl &&
        db.store.jurnals.isNotEmpty) {
      _jumlahRencanaTerakhirExp[this] = 0;
      return 0;
    }

    const tabelInkremental = <String>{
      'invoices',
      'invoiceItems',
      'cashflowTransactions',
      'hutangPiutangs',
      'payments',
    };
    final bisaInkremental = cache != null &&
        !mutasiDirty &&
        cache.hariIni == tgl &&
        dirty.keys.every(tabelInkremental.contains);

    if (bisaInkremental) {
      final filterSlot = <String>{};
      var lengkap = true;
      for (final id in dirty['invoices'] ?? const <String>{}) {
        filterSlot.add('INV:$id');
        for (final p in db.store.payments.values) {
          if (p.invoiceId == id) filterSlot.add('PAY:${p.id}');
        }
        for (final tx in db.store.cashflowTransactions.values) {
          if (tx.invoiceId == id) filterSlot.add('KAS:${tx.id}');
        }
      }
      for (final itemId in dirty['invoiceItems'] ?? const <String>{}) {
        final it = db.store.invoiceItems[itemId];
        if (it == null) {
          lengkap = false;
          break;
        }
        filterSlot.add('INV:${it.invoiceId}');
      }
      if (lengkap) {
        for (final id in dirty['cashflowTransactions'] ?? const <String>{}) {
          filterSlot.add('KAS:$id');
        }
        for (final id in dirty['hutangPiutangs'] ?? const <String>{}) {
          filterSlot.add('HP:$id');
          for (final tx in db.store.cashflowTransactions.values) {
            if (tx.hutangPiutangId == id) filterSlot.add('KAS:${tx.id}');
          }
        }
        for (final id in dirty['payments'] ?? const <String>{}) {
          filterSlot.add('PAY:$id');
        }

        final delta = _hitungRencanaPerSlot(tgl, filterSlot: filterSlot);
        for (final entry in delta.entries) {
          if (entry.value.isEmpty) {
            cache.perSlot.remove(entry.key);
          } else {
            cache.perSlot[entry.key] = entry.value;
          }
        }
        _jumlahRencanaTerakhirExp[this] = delta.length;
        final gabungan = [for (final s in cache.perSlot.values) ...s];
        final posted = await postingJurnal(tgl, gabungan);
        db.log.bersihkanJurnalDirty();
        return posted;
      }
    }

    final penuhSlot = _hitungRencanaPerSlot(tgl);
    _cacheRencanaExp[this] = _ArsipRencanaJurnal(tgl, penuhSlot);
    final rencana = [for (final s in penuhSlot.values) ...s];
    _jumlahRencanaTerakhirExp[this] = rencana.length;
    final posted = await postingJurnal(tgl, rencana);
    db.log.bersihkanJurnalDirty();
    return posted;
  }

  /// H7 (P2-7): Migrasi data lama ke field terstruktur sumberTipe, sumberId, invoiceId
  Future<int> migrasiSumberTransaksiJurnal() async {
    int count = 0;
    final tasks = db.store.productionTasks.values.toList();
    final taskRefMap = <String, String>{};
    for (final r in db.taskInvoiceRefs) {
      taskRefMap.putIfAbsent(r.taskId, () => r.invoiceId);
    }
    final invoicePerTask = <String, String?>{
      for (final t in tasks) t.id: taskRefMap[t.id]
    };
    final invoicePerNomorTask = <String, String?>{
      for (final t in tasks) t.nomorTask: taskRefMap[t.id]
    };
    final invoicePerRetur = <String, String?>{
      for (final r in db.store.returBarangs.values) r.id: r.invoiceIdAsal
    };
    final invoicePerPayment = <String, String>{
      for (final p in db.store.payments.values) p.id: p.invoiceId
    };

    for (final hp in db.store.hutangPiutangs.values.toList()) {
      if (hp.sumberTipe != null && hp.invoiceId != null) continue;
      String? tipe;
      String? sId;
      String? invId = hp.invoiceId;
      if (hp.id.startsWith('HTG-SABLON-')) {
        tipe = 'PRODUKSI';
        sId = hp.id.substring('HTG-SABLON-'.length);
        invId ??= invoicePerTask[sId];
      } else if (hp.id.startsWith('HTG-FEE-')) {
        tipe = 'INVOICE';
        sId = hp.id.substring('HTG-FEE-'.length);
        invId ??= sId;
      } else if (hp.id.startsWith('HTG-REFUND-')) {
        tipe = 'INVOICE';
        sId = hp.id.substring('HTG-REFUND-'.length);
        invId ??= sId;
      } else if (hp.id.startsWith('HTG-RETUR-')) {
        tipe = 'RETUR';
        sId = hp.id.substring('HTG-RETUR-'.length);
        invId ??= invoicePerRetur[sId];
      } else if (hp.id.startsWith('PTG-FEE-BATAL-')) {
        tipe = 'INVOICE';
        sId = hp.id.substring('PTG-FEE-BATAL-'.length);
        invId ??= sId;
      } else if (hp.id.startsWith('PTG-FEE-')) {
        tipe = 'RETUR';
        sId = hp.id.substring('PTG-FEE-'.length);
        invId ??= invoicePerRetur[sId];
      } else if (hp.id.startsWith('PTG-ONGKIR-')) {
        tipe = 'SURAT_JALAN';
        sId = hp.id.substring('PTG-ONGKIR-'.length);
        invId ??= db.store.suratJalans[sId]?.invoiceId;
      } else if (hp.id.startsWith('HTG-LEBIH-')) {
        tipe = 'PAYMENT';
        sId = hp.id.substring('HTG-LEBIH-'.length);
        invId ??= invoicePerPayment[sId];
      } else if (hp.poId != null) {
        tipe = 'PO';
        sId = hp.poId;
      }
      if (tipe != null || invId != null) {
        db.store.hutangPiutangs[hp.id] = hp.copyWith(
          sumberTipe: tipe ?? hp.sumberTipe,
          sumberId: sId ?? hp.sumberId,
          invoiceId: invId ?? hp.invoiceId,
        );
        count++;
      }
    }

    for (var i = 0; i < db.stockMovements.length; i++) {
      final m = db.stockMovements[i];
      if (m.sumberTipe != null && m.invoiceId != null) continue;
      String? tipe;
      String? sId;
      String? invId = m.invoiceId;
      if (m.referensi.startsWith('Reject Produksi ')) {
        tipe = 'PRODUKSI';
        sId = m.referensi.substring('Reject Produksi '.length);
        invId ??= invoicePerNomorTask[sId];
      } else {
        final clean = m.referensi.startsWith('Batal ')
            ? m.referensi.substring('Batal '.length)
            : m.referensi;
        if (clean.startsWith('Pemakaian produksi ')) {
          tipe = 'PRODUKSI';
          sId = clean.substring('Pemakaian produksi '.length);
          invId ??= invoicePerNomorTask[sId];
        }
      }
      if (tipe != null || invId != null) {
        db.stockMovements[i] = StockMovementEntity(
          id: m.id,
          tanggal: m.tanggal,
          timestamp: m.timestamp,
          kodeBarang: m.kodeBarang,
          tipe: m.tipe,
          qty: m.qty,
          referensi: m.referensi,
          saldoSetelah: m.saldoSetelah,
          catatan: m.catatan,
          supplierId: m.supplierId,
          invoiceId: invId ?? m.invoiceId,
          kategoriKeluarManual: m.kategoriKeluarManual,
          tujuanManual: m.tujuanManual,
          hargaSatuan: m.hargaSatuan,
          fotoLampiranPath: m.fotoLampiranPath,
          uid: m.uid,
          oleh: m.oleh,
          sumberTipe: tipe ?? m.sumberTipe,
          sumberId: sId ?? m.sumberId,
        );
        count++;
      }
    }
    return count;
  }

  Future<String?> tanggalTutupBuku() async => tutupSampai;

  String? get tutupSampai {
    String? maxTgl;
    for (final j in db.store.jurnals.values) {
      if (j.kunci == KUNCI_TUTUP_BUKU) {
        if (maxTgl == null || j.tanggal.compareTo(maxTgl) > 0) {
          maxTgl = j.tanggal;
        }
      }
    }
    return maxTgl;
  }

  void cekPeriode(String tanggal) =>
      pastikanPeriodeTerbuka(tanggal, tutupSampai);

  Future<void> tutupBuku(String sampai, [String? hariIni]) async {
    final tgl = hariIni ?? Formatters.getCurrentDateStr();
    if (sampai.compareTo(tgl) >= 0) {
      throw ArgumentError('Tutup buku hanya untuk tanggal yang sudah lewat');
    }
    final lama = await tanggalTutupBuku();
    if (lama != null && sampai.compareTo(lama) <= 0) {
      throw ArgumentError('Buku sudah ditutup sampai $lama');
    }
    // I9 (P3-9): Tolak tutup buku jika masih ada mutasi bank periode tersebut yang belum dicocokkan.
    final batasNorm = normalTanggal(sampai);
    final belumCocok = db.bankMutations.where((m) {
      if (m.isMatched) return false;
      final mt = normalTanggal(m.tanggal);
      return mt.isNotEmpty && mt.compareTo(batasNorm) <= 0;
    }).toList();
    if (belumCocok.isNotEmpty) {
      throw StateError(
        'Masih ada ${belumCocok.length} mutasi bank periode s/d $sampai yang belum dicocokkan.',
      );
    }
    await postingJurnal(tgl);
    final tanda = JurnalEntity(
      id: 'TUTUP-$sampai',
      kunci: KUNCI_TUTUP_BUKU,
      versi: 1,
      tanggal: sampai,
      referensi: 'Tutup Buku',
      keterangan: 'Periode sampai $sampai dikunci',
      dibalikDari: null,
      sidikJari: '',
    );
    db.store.jurnals[tanda.id] = tanda;
    await syncClient.syncTutupBuku(sampai);
  }

  Future<LaporanJurnal?> laporanJurnal(String dari, String sampai) async {
    final jurnal = db.store.jurnals.values
        .where((j) => j.kunci != KUNCI_TUTUP_BUKU)
        .toList();
    if (jurnal.isEmpty) return null;
    final baris = db.store.jurnalBaris;
    final perJurnal = <String, List<JurnalBarisEntity>>{};
    for (final b in baris) {
      perJurnal.putIfAbsent(b.jurnalId, () => []).add(b);
    }
    final semua = {
      for (final s in saldoPerAkun(jurnal, baris, '9999-12-31')) s.akun: s
    };
    double saldo(String akun) => semua[akun]?.saldo ?? 0.0;

    final kasData = db.store.cashflowTransactions.values
        .where((tx) => jurnalKas(tx, null) != null)
        .fold<double>(
            0.0,
            (s, tx) =>
                s + (tx.tipe == 'MASUK' ? tx.nominal : -tx.nominal));
    double utangData = 0.0;
    for (final hp in db.store.hutangPiutangs.values) {
      if (hp.tipe == 'HUTANG' &&
          !PREFIX_KREDIT_CUSTOMER.any((p) => hp.id.startsWith(p))) {
        utangData += hp.nominal - getPaidForHutangPiutang(hp.id);
      }
    }
    final persediaanFifo = db.stockBatches.fold<double>(
        0.0, (s, b) => s + b.qtyTersisa * b.hargaBeliPabrik);
    double piutangData = 0.0;
    final piutangOperasionalPerInv = <String, double>{};
    for (final inv in db.store.invoices.values) {
      if (inv.statusApproval != 'Disetujui' ||
          inv.statusPesanan.toLowerCase() == 'batal') {
        continue;
      }
      double sisaInv = 0.0;
      if (inv.tanggalKirim != null) {
        sisaInv = sisaPiutang(inv);
      } else {
        final bertahap = kirimanSebagian(inv.id);
        if (bertahap.isNotEmpty) {
          final nilaiTerkirim =
              bertahap.fold<double>(0.0, (s, sj) => s + (sj.nilaiKirim ?? 0.0));
          final bayar = db.store.payments.values
              .where((p) => p.invoiceId == inv.id)
              .fold<double>(0.0, (s, p) => s + p.jumlah);
          sisaInv = math.max(0.0, nilaiTerkirim - bayar);
        }
      }
      piutangData += sisaInv;
      if (sisaInv.abs() > 0.01) {
        piutangOperasionalPerInv[inv.id] = sisaInv;
      }
    }
    final jurnalAktifIds = {for (final j in jurnal) j.id};
    final piutangJurnalPerInv = <String, double>{};
    var piutangTanpaInvoice = 0.0;
    for (final b in baris) {
      if (!jurnalAktifIds.contains(b.jurnalId) ||
          b.akun != Akun.PIUTANG_USAHA) {
        continue;
      }
      final net = b.debit - b.kredit;
      final pes = b.pesanan;
      if (pes == null || pes.isEmpty) {
        piutangTanpaInvoice += net;
      } else {
        piutangJurnalPerInv[pes] = (piutangJurnalPerInv[pes] ?? 0.0) + net;
      }
    }
    final piutangIds = <String>{
      ...piutangOperasionalPerInv.keys,
      ...piutangJurnalPerInv.keys,
    }.toList()
      ..sort();
    final piutangBeda = <String>[
      for (final id in piutangIds)
        if (((piutangJurnalPerInv[id] ?? 0.0) -
                    (piutangOperasionalPerInv[id] ?? 0.0))
                .abs() >=
            1.0)
          '${db.store.invoices[id]?.nomorInvoice ?? id} jurnal ${(piutangJurnalPerInv[id] ?? 0.0).round()} vs sisa ${(piutangOperasionalPerInv[id] ?? 0.0).round()}',
      if (piutangTanpaInvoice.abs() >= 1.0)
        'tanpa invoice ${piutangTanpaInvoice.round()}',
    ];
    // Penyebab selisih persediaan (audit I1/A4, ide ERPNext Stock and Account Value Comparison): barang yang stoknya
    // tidak sama dengan sisa batch FIFO (stok tanpa batch keluar memakai harga master).
    final sisaBatch = <String, int>{};
    for (final b in db.stockBatches) {
      sisaBatch[b.kodeBarang] = (sisaBatch[b.kodeBarang] ?? 0) + b.qtyTersisa;
    }
    final stokBeda = [
      for (final p in db.store.products.values)
        if (!p.isArchived && p.stockQty != (sisaBatch[p.kodeBarang] ?? 0))
          '${p.kodeBarang} stok ${p.stockQty} vs batch ${sisaBatch[p.kodeBarang] ?? 0}',
    ];

    final cek = [
      CekKonsistensi(
        'Jurnal seimbang (debit = kredit)',
        semua.values.fold<double>(0.0, (s, a) => s + a.debit),
        semua.values.fold<double>(0.0, (s, a) => s + a.kredit),
        'Harus sama persis',
      ),
      CekKonsistensi(
        'Kas & Bank vs Cashflow',
        saldo(Akun.KAS),
        kasData,
        'Transaksi kas yang sah, tanpa pindah dana antar rekening',
      ),
      CekKonsistensi(
        'Utang Usaha vs sisa utang',
        -saldo(Akun.UTANG_USAHA),
        utangData,
        'Utang supplier, jasa sablon, fee & utang manual',
      ),
      CekKonsistensi(
        'Persediaan vs nilai FIFO',
        saldo(Akun.PERSEDIAAN),
        persediaanFifo,
        'Akurat di HP yang menjalankan ERP${stokBeda.isEmpty ? '' : ' · stok ≠ batch: ${stokBeda.take(3).join('; ')}${stokBeda.length > 3 ? ' (+${stokBeda.length - 3})' : ''}'}',
      ),
      CekKonsistensi(
        'Kliring pembelian',
        -saldo(Akun.PEMBELIAN_BELUM_DITAGIH),
        0.0,
        'Barang masuk yang belum ditagih/dibayar supplier',
      ),
      CekKonsistensi(
        'Piutang Usaha vs sisa invoice',
        saldo(Akun.PIUTANG_USAHA),
        piutangData,
        'Piutang invoice terkirim yang belum lunas${(saldo(Akun.PIUTANG_USAHA) - piutangData).abs() < 1.0 || piutangBeda.isEmpty ? '' : ' · selisih: ${piutangBeda.take(5).join('; ')}${piutangBeda.length > 5 ? ' (+${piutangBeda.length - 5})' : ''}'}',
      ),
    ];

    return LaporanJurnal(
      laporan: LaporanKeuangan(
        dari: dari,
        sampai: sampai,
        neracaSaldo: saldoPerAkun(jurnal, baris, sampai),
        labaRugi: saldoPerAkun(jurnal, baris, sampai, dari),
      ),
      saldoAwal: {
        for (final s in saldoPerAkun(
          jurnal.where((j) => j.tanggal.compareTo(dari) < 0).toList(),
          baris,
          '9999-12-31',
        ))
          s.akun: s.saldo
      },
      jurnal: jurnal
          .where((j) =>
              j.tanggal.compareTo(dari) >= 0 &&
              j.tanggal.compareTo(sampai) <= 0)
          .map((j) => JurnalBaru(j, perJurnal[j.id] ?? const []))
          .toList(),
      cek: cek,
    );
  }
}
