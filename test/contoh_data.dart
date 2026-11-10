// Data contoh realistis untuk render tampilan (tampilan_test.dart). Bukan data asli.
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/main.dart';

String _tgl(int mundur) {
  final d = DateTime.now().subtract(Duration(days: mundur));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

Future<void> isiContohData(IndopackRepository r) async {
  await r.saveCompanyProfile(const CompanyProfileEntity(
    id: 1,
    namaPerusahaan: 'Indopack Lestari',
    nomorRekening: '1234567890',
    namaBank: 'BCA',
    atasNama: 'Indopack Lestari',
    thresholdApprovalNominal: 50000000,
    thresholdApprovalDiskonPersen: 15,
  ));
  const produk = [
    ProductEntity(kodeBarang: 'PP-PPI12-F-BNG', namaBarang: 'PP Inject 12 oz', ukuran: '12 oz', stockQty: 18000, harga: 1300, hargaBeli: 1050, hargaJual: 1300, reorderPoint: 3000),
    ProductEntity(kodeBarang: 'PP-PPI12-O-BNG', namaBarang: 'PP Inject 12 oz Oval', ukuran: '12 oz', stockQty: 900, harga: 1350, hargaBeli: 1080, hargaJual: 1350, reorderPoint: 2000),
    ProductEntity(kodeBarang: 'PET-12-DT-BNG', namaBarang: 'PET 12 oz Datar', material: 'PET', ukuran: '12 oz', stockQty: 0, harga: 900, hargaBeli: 700, hargaJual: 900, reorderPoint: 1000),
    ProductEntity(kodeBarang: 'PP-PPI16-F-BNG', namaBarang: 'PP Inject 16 oz', ukuran: '16 oz', stockQty: 12500, harga: 1500, hargaBeli: 1190, hargaJual: 1500, reorderPoint: 3000),
    ProductEntity(kodeBarang: 'PB-500-WHT', namaBarang: 'Paper Bowl 500ml', material: 'Paper', ukuran: '500 ml', warna: 'WHITE', stockQty: 6000, harga: 1200, hargaBeli: 950, hargaJual: 1200, reorderPoint: 2000),
    ProductEntity(kodeBarang: 'CAP-FLIP-PPI-WHT', namaBarang: 'Cap Flip 95mm White', kategori: 'TUTUP', stockQty: 9000, harga: 150, hargaBeli: 100, hargaJual: 150, reorderPoint: 2000),
  ];
  for (final p in produk) {
    await r.saveProduct(p, isNew: true);
  }
  const cust = [
    CustomerEntity(id: 'C-JOW', namaCustomer: 'Toni Akbar', namaBisnis: 'Toko Kopi Jowkowee', alamat: 'Tangerang', lokasi: 'Tangerang'),
    CustomerEntity(id: 'C-KUM', namaCustomer: 'Rudi', namaBisnis: 'Kumintang Coffee', alamat: 'Pamulang', lokasi: 'Tangerang Selatan'),
    CustomerEntity(id: 'C-SEN', namaCustomer: 'Sinta', namaBisnis: 'Kedai Teh Senja', alamat: 'BSD', lokasi: 'Tangerang Selatan'),
    CustomerEntity(id: 'C-BAK', namaCustomer: 'Bu Ani', namaBisnis: 'Bakmi Rumahan', alamat: 'Ciputat', lokasi: 'Tangerang Selatan'),
  ];
  for (final c in cust) {
    await r.saveCustomer(c);
  }

  Future<void> invoice(String id, String nomor, String c, int mundur, String kode, String nama, int qty, double harga, {double dp = 0}) async {
    final total = qty * harga;
    await r.createInvoiceAtomic(
      InvoiceEntity(
        id: id,
        nomorInvoice: nomor,
        customerId: c,
        tanggal: _tgl(mundur),
        subtotal: total,
        totalAkhir: total,
        downPayment: dp,
        remainingAmount: total - dp,
        paymentTerms: 'DP_COD',
        deadlineTanggal: _tgl(mundur - 4),
      ),
      [
        InvoiceItemEntity(
          id: '$id-1',
          invoiceId: id,
          no: 1,
          kodeBarang: kode,
          namaBarang: nama,
          qty: qty,
          hargaSatuan: harga,
          subtotal: total,
          printSablon: 'Sablon 1 sisi',
          warnaSablon: 'Hitam',
        ),
      ],
      buktiDpPath: dp > 0 ? 'bukti.jpg' : null,
      catatKeCashflow: dp > 0,
    );
  }

  await invoice('I-9', 'INV/IPL/10/26/0009', 'C-BAK', 6, 'PP-PPI16-F-BNG', 'PP Inject 16 oz', 2000, 1300, dp: 1300000);
  await invoice('I-10', 'INV/IPL/10/26/0010', 'C-KUM', 3, 'PP-PPI12-F-BNG', 'PP Inject 12 oz', 5000, 1300, dp: 3250000);
  await invoice('I-11', 'INV/IPL/10/26/0011', 'C-JOW', 1, 'PP-PPI12-F-BNG', 'PP Inject 12 oz', 5000, 1450);
  await invoice('I-12', 'INV/IPL/10/26/0012', 'C-SEN', 0, 'PB-500-WHT', 'Paper Bowl 500ml', 1000, 1500, dp: 750000);

  await r.saveSupplier(const SupplierEntity(id: 'S-PJ', nama: 'CV Plastik Jaya', alamat: 'Tangerang', terminHari: 30));
  await r.saveSupplier(const SupplierEntity(id: 'S-MKT', nama: 'Dimas', alamat: '', isMarketing: true));
  final po1 = PurchaseOrderEntity(id: 'PO-1', nomorPO: 'PO/IPL/2610/001', supplierId: 'S-PJ', tanggalPesan: _tgl(2), status: 'Dikirim Supplier', totalHarga: 5250000, createdAt: DateTime.now().millisecondsSinceEpoch);
  const po1Item = PurchaseOrderItemEntity(id: 'PO-1-0', poId: 'PO-1', kodeBarang: 'PP-PPI12-F-BNG', namaBarang: 'PP Inject 12 oz', qty: 5000, hargaSatuan: 1050, subtotal: 5250000);
  await r.createPurchaseOrder(po1, const [po1Item]);
  await terimaPo(r, po: po1, supplier: 'CV Plastik Jaya', baris: const [BarisTerima(po1Item, 5000)], tanggal: _tgl(1));
  await r.saveHutangPiutang(HutangPiutangEntity(
    id: 'HTG-1',
    tipe: 'HUTANG',
    pihak: 'CV Plastik Jaya',
    keterangan: 'Faktur INV-PJ/2609/087',
    nominal: 1425000,
    tanggal: _tgl(34),
    jatuhTempo: _tgl(4),
    status: 'Belum Lunas',
  ));
  await r.simpanProspek(ProspekEntity(id: 'PRS-1', nama: 'Kopi Senandika', wa: '081200001111', lokasi: 'Pamulang', produkMinat: 'PP 16 oz · ±3.000/bulan', sumber: 'Instagram', tahap: 'Dihubungi', followUp: _tgl(0), createdAt: DateTime.now().millisecondsSinceEpoch));
  await r.simpanProspek(ProspekEntity(id: 'PRS-2', nama: 'Mie Ciputat', wa: '081200002222', produkMinat: 'Paper bowl 500 ml', sumber: 'Referensi', tahap: 'Penawaran', createdAt: DateTime.now().millisecondsSinceEpoch));
  await r.imporMutasiBank([
    BarisMutasiBank(tanggal: _tgl(1), nominal: 750000, masuk: true, keterangan: 'TRSF E-BANKING CR KEDAI TEH SENJA'),
    BarisMutasiBank(tanggal: _tgl(1), nominal: 15000, masuk: false, keterangan: 'BIAYA ADM'),
  ]);
  await r.runPersistentBankReconciliation();
  final tugas = r.getActiveProductionTasks();
  if (tugas.length > 1) await r.updateProductionTaskStatus(tugas.last.id, 'Selesai', qtyReject: 12, alasanReject: 'Salah cetak');
}
