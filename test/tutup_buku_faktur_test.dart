import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/core/selisih_faktur.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository r;
  const po = PurchaseOrderEntity(id: 'PO-1', nomorPO: 'PO/IPL/2610/001', supplierId: 'S-1', tanggalPesan: '2026-10-20', status: 'Dikirim Supplier', totalHarga: 1000000);
  const item = PurchaseOrderItemEntity(id: 'PO-1-0', poId: 'PO-1', kodeBarang: 'PET12', namaBarang: 'PET 12 oz', qty: 1000, hargaSatuan: 1000, subtotal: 1000000);

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'PET12', namaBarang: 'PET 12 oz', hargaBeli: 1000), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'S-1', nama: 'CV Plastik Jaya', alamat: '-', terminHari: 30));
    await r.createPurchaseOrder(po, [item]);
    await terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 1000)], tanggal: '2026-10-20');
  });

  Map<String, double> saldoSampai(String batas) {
    final id = {for (final j in r.db.store.jurnals.values.where((j) => j.tanggal.compareTo(batas) <= 0)) j.id};
    final m = <String, double>{};
    for (final b in r.db.store.jurnalBaris.where((b) => id.contains(b.jurnalId))) {
      m[b.akun] = (m[b.akun] ?? 0) + b.debit - b.kredit;
    }
    m.removeWhere((_, v) => v.abs() < 0.5);
    return m;
  }

  test('tutupBuku.faktur: faktur supplier yang dilengkapi sesudah tutup buku tidak mengubah saldo periode yang sudah ditutup', () async {
    await r.postingJurnal('2026-11-05');
    await r.tutupBuku('2026-10-31', '2026-11-05');
    final sebelum = saldoSampai('2026-10-31');
    expect(sebelum, isNotEmpty);

    final h = r.db.store.hutangPiutangs.values.single;
    await r.completeSupplierInvoice(h.id, 'FK-9', '2026-11-06', baris: const [BarisFaktur('PET12', 1000, diskonPersen: 5)]);
    await r.postingJurnal('2026-11-07');

    expect(saldoSampai('2026-10-31'), sebelum, reason: 'koreksi faktur dijurnal sesudah tanggal kunci, periode lama tetap');
  });
}
