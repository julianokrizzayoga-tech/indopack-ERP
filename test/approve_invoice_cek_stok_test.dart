import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  test('approveInvoice: cek ulang ketersediaan stok sebelum menyetujui; ditolak jika stok berkurang', () async {
    final r = IndopackRepository(AppDatabase());

    // 1. Stok awal 5.000 pcs
    await r.saveProduct(
      const ProductEntity(kodeBarang: 'CUP-H1', namaBarang: 'Cup H1', stockQty: 5000, hargaBeli: 200),
      isNew: true,
    );

    // 2. Invoice 1 diajukan butuh 4.000 pcs (Menunggu Persetujuan)
    const inv1 = InvoiceEntity(
      id: 'INV-H1-1',
      nomorInvoice: 'INV/H1/001',
      customerId: 'CUST-1',
      tanggal: '2026-11-14',
      subtotal: 4000000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 0,
      totalAkhir: 4000000,
      statusApproval: 'Menunggu Persetujuan',
      statusPesanan: 'Diproses',
    );
    r.db.store.invoices[inv1.id] = inv1;
    r.db.store.invoiceItems['IT1'] = const InvoiceItemEntity(
      id: 'IT1',
      invoiceId: 'INV-H1-1',
      no: 1,
      kodeBarang: 'CUP-H1',
      namaBarang: 'Cup H1',
      qty: 4000,
      hargaSatuan: 1000,
      subtotal: 4000000,
    );

    // 3. Sebelum Invoice 1 disetujui, Invoice 2 terbit memakan 3.000 pcs (status Disetujui)
    const inv2 = InvoiceEntity(
      id: 'INV-H1-2',
      nomorInvoice: 'INV/H1/002',
      customerId: 'CUST-2',
      tanggal: '2026-11-14',
      subtotal: 3000000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 0,
      totalAkhir: 3000000,
      statusApproval: 'Disetujui',
      statusPesanan: 'Diproses',
    );
    r.db.store.invoices[inv2.id] = inv2;
    r.db.store.invoiceItems['IT2'] = const InvoiceItemEntity(
      id: 'IT2',
      invoiceId: 'INV-H1-2',
      no: 1,
      kodeBarang: 'CUP-H1',
      namaBarang: 'Cup H1',
      qty: 3000,
      hargaSatuan: 1000,
      subtotal: 3000000,
    );

    // Sisa fisik 5.000, dikurangi pesanan lain 3.000 = hanya 2.000 tersedia.
    // Invoice 1 minta 4.000 -> harus gagal saat di-approve.
    await expectLater(
      r.approveInvoice(inv1.id),
      throwsArgumentError,
    );

    // Status invoice 1 harus tetap 'Menunggu Persetujuan', tidak berubah ke 'Disetujui'
    final invoiceSetelah = r.db.store.invoices[inv1.id]!;
    expect(invoiceSetelah.statusApproval, 'Menunggu Persetujuan',
        reason: 'persetujuan dibatalkan karena stok fisik tidak mencukupi');
    expect(invoiceSetelah.accOwner, isFalse);
  });
}
