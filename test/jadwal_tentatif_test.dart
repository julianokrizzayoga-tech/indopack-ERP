import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/jadwal_tentatif.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository repo;

  setUp(() {
    repo = IndopackRepository(AppDatabase());
  });

  test('tentatif.tugas_virtual: hanya invoice disetujui belum DP yang menghasilkan tugas tentatif', () async {
    // 1. Invoice draft -> bukan tentatif
    repo.db.store.invoices['I-DRAFT'] = const InvoiceEntity(
      id: 'I-DRAFT',
      nomorInvoice: 'INV-DRAFT',
      tanggal: '2026-10-21',
      customerId: 'CUST-DRAFT',
      statusApproval: 'Draft',
      statusPesanan: 'Draft',
    );
    repo.db.store.invoiceItems['IT-DRAFT'] = const InvoiceItemEntity(
      id: 'IT-DRAFT',
      invoiceId: 'I-DRAFT',
      kodeBarang: 'CUP-1',
      namaBarang: 'Cup 12oz',
      qty: 1000,
      printSablon: '1 Warna',
    );
    expect(repo.tugasTentatif(), isEmpty);

    // 2. Invoice disetujui menunggu DP -> jadi tugas tentatif
    const invMenunggu = InvoiceEntity(
      id: 'I-MENUNGGU',
      nomorInvoice: 'INV-001',
      tanggal: '2026-10-21',
      statusApproval: 'Disetujui',
      statusPesanan: 'Diproses',
      customerId: 'CUST-1',
      deadlineTanggal: '2026-10-25',
    );
    repo.db.store.invoices[invMenunggu.id] = invMenunggu;
    repo.db.store.invoiceItems['IT-1'] = const InvoiceItemEntity(
      id: 'IT-1',
      invoiceId: 'I-MENUNGGU',
      kodeBarang: 'CUP-1',
      namaBarang: 'Cup 12oz',
      qty: 2000,
      printSablon: '1 Warna',
    );
    final tentatif = repo.tugasTentatif();
    expect(tentatif.length, 1);
    expect(tentatif.first.id, 'TENTATIF-I-MENUNGGU-0');
    expect(tentatif.first.qtyTarget, 2000);
    expect(tentatif.first.deadlineTanggal, '2026-10-25');

    // 3. Customer boleh tanpa DP -> bukan menunggu DP
    repo.db.store.customers['CUST-1'] = const CustomerEntity(
      id: 'CUST-1',
      namaCustomer: 'Toko Kopi',
      bolehTanpaDp: true,
    );
    expect(repo.tugasTentatif(), isEmpty);
  });

  test('tentatif.antrean: tugas tentatif tidak mendorong tugas pasti', () async {
    await repo.saveCompanyProfile((repo.db.store.companyProfile ?? const CompanyProfileEntity()).copyWith(hariKirim: 0));
    final rabu = LocalDate.parse('2026-10-21');

    // Tugas pasti T1: 3.000 pcs (5 jam)
    const t1 = ProductionTaskEntity(
      id: 'T1',
      nomorTask: 'PRD-001',
      kodeBarang: 'CUP-1',
      namaBarang: 'Cup 12oz',
      qtyTarget: 3000,
      deadlineTanggal: '2026-10-21',
      logoBaru: true, // 2 jam setup + 3 jam cetak = 5 jam
    );
    repo.db.store.productionTasks[t1.id] = t1;

    // Jadwal T1 saja
    final j1 = repo.susunJadwal([t1], repo.db.store.companyProfile, rabu);
    final segmenT1Awal = j1.untuk(t1.id)!.rencana.segmen.single;
    expect(segmenT1Awal.jam, closeTo(5.0, 1e-9));
    expect(segmenT1Awal.mulai.hour, 9);
    expect(segmenT1Awal.selesai.hour, 15); // 09:00 - 15:00 (terpotong istirahat 12:00-13:00)

    // Invoice menunggu DP dengan deadline sama atau lebih awal
    const inv = InvoiceEntity(
      id: 'I-MENUNGGU',
      nomorInvoice: 'INV-001',
      tanggal: '2026-10-21',
      statusApproval: 'Disetujui',
      statusPesanan: 'Diproses',
      customerId: 'CUST-BARU',
      deadlineTanggal: '2026-10-21',
    );
    repo.db.store.invoices[inv.id] = inv;
    repo.db.store.invoiceItems['IT-M'] = const InvoiceItemEntity(
      id: 'IT-M',
      invoiceId: 'I-MENUNGGU',
      kodeBarang: 'CUP-1',
      namaBarang: 'Cup 12oz',
      qty: 2000,
      printSablon: '1 Warna',
    );

    final tugasSemua = [...repo.getActiveProductionTasks(), ...repo.tugasTentatif()];
    final jSemua = repo.susunJadwal(tugasSemua, repo.db.store.companyProfile, rabu);

    // T1 pasti: waktu mulai dan selesai TIDAK BERUBAH sama sekali
    final segmenT1Sesudah = jSemua.untuk(t1.id)!.rencana.segmen.single;
    expect(segmenT1Sesudah.mulai.hour, segmenT1Awal.mulai.hour);
    expect(segmenT1Sesudah.mulai.minute, segmenT1Awal.mulai.minute);
    expect(segmenT1Sesudah.selesai.hour, segmenT1Awal.selesai.hour);
    expect(segmenT1Sesudah.selesai.minute, segmenT1Awal.selesai.minute);

    // Tugas tentatif ditempatkan setelah T1
    final tentatifId = 'TENTATIF-I-MENUNGGU-0';
    final segmenTentatif = jSemua.untuk(tentatifId)!.rencana.segmen.first;
    expect(segmenTentatif.mulai.hour, 15); // Mulai persis setelah T1 selesai
  });

  test('tentatif.kapasitas: cekJadwalPesanan menghitung pesanan menunggu DP', () async {
    await repo.saveCompanyProfile((repo.db.store.companyProfile ?? const CompanyProfileEntity()).copyWith(hariKirim: 0));
    final rabu = LocalDate.parse('2026-10-21');

    // Tugas pasti T1: 3.000 pcs (logoBaru: false -> 3 jam, sisa hari Rabu = 4 jam)
    const t1 = ProductionTaskEntity(
      id: 'T1',
      nomorTask: 'PRD-001',
      kodeBarang: 'CUP-1',
      namaBarang: 'Cup 12oz',
      qtyTarget: 3000,
      deadlineTanggal: '2026-10-21',
      logoBaru: false,
    );
    repo.db.store.productionTasks[t1.id] = t1;

    // Pastikan customer lama logoBaru = false
    repo.db.store.productionTasks['OLD'] = const ProductionTaskEntity(
      id: 'OLD',
      nomorTask: 'OLD',
      kodeBarang: 'CUP-1',
      namaBarang: 'Cup 12oz',
      qtyTarget: 1000,
      deadlineTanggal: '2026-10-20',
      status: 'Selesai',
      sumber: 'STOK_CUSTOMER',
      customerId: 'CUST-LAMA',
    );
    final cekTanpaTentatif = await repo.cekJadwalPesanan([('Cup 12oz', 2000)], 'CUST-LAMA', '2026-10-21', dari: rabu);
    expect(cekTanpaTentatif.selesai, rabu);
    expect(cekTanpaTentatif.telat, isFalse);

    // Tambah invoice disetujui yang menunggu DP (3.000 pcs = 3 jam, total terpakai = 3 + 3 = 6 jam dari 7 jam)
    const inv = InvoiceEntity(
      id: 'I-MENUNGGU',
      nomorInvoice: 'INV-001',
      tanggal: '2026-10-21',
      statusApproval: 'Disetujui',
      statusPesanan: 'Diproses',
      customerId: 'CUST-DP',
      deadlineTanggal: '2026-10-21',
    );
    repo.db.store.invoices[inv.id] = inv;
    repo.db.store.invoiceItems['IT-M'] = const InvoiceItemEntity(
      id: 'IT-M',
      invoiceId: 'I-MENUNGGU',
      kodeBarang: 'CUP-1',
      namaBarang: 'Cup 12oz',
      qty: 3000,
      printSablon: '1 Warna',
    );

    // Dengan invoice menunggu DP dihitung: sisa Rabu tinggal 1 jam, order baru butuh 2 jam -> selesai Kamis
    final cekDenganTentatif = await repo.cekJadwalPesanan([('Cup 12oz', 2000)], 'CUST-LAMA', '2026-10-21', dari: rabu);
    expect(cekDenganTentatif.selesai, LocalDate.parse('2026-10-22')); // Kamis
    expect(cekDenganTentatif.telat, isTrue); // Deadline Rabu tapi selesai Kamis
  });
}
