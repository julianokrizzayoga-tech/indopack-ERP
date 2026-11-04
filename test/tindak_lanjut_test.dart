import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/pesan_wa.dart';
import 'package:gudangku/core/tindak_lanjut.dart';
import 'package:gudangku/main.dart';

void main() {
  late AppDatabase db;
  late IndopackRepository repo;

  /// Invoice sudah dikirim, jatuh tempo 2026-11-10, total Rp 1 juta.
  void invoiceTerkirim(String id, {double total = 1000000}) {
    db.store.invoices[id] = InvoiceEntity(
      id: id,
      nomorInvoice: 'INV/$id',
      customerId: 'C1',
      tanggal: '2026-10-01',
      subtotal: total,
      totalAkhir: total,
      remainingAmount: total,
      statusApproval: 'Disetujui',
      statusPesanan: 'Dikirim',
      tanggalKirim: '2026-10-05',
      dueDate: DateTime(2026, 11, 10).millisecondsSinceEpoch,
    );
  }

  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    db = AppDatabase();
    repo = IndopackRepository(db);
  });

  test('tingkatUntuk: tertinggi yang sudah waktunya', () {
    expect(tingkatUntuk(-2), isNull);
    expect(tingkatUntuk(-1), 0);
    expect(tingkatUntuk(2), 0);
    expect(tingkatUntuk(3), 1);
    expect(tingkatUntuk(7), 2);
    expect(tingkatUntuk(14), 3);
    expect(tingkatUntuk(90), 3);
  });

  test('antrean mengikuti tanggal: H-1, H+3, H+7, H+14, tiap tingkat sekali', () async {
    invoiceTerkirim('A');
    expect(repo.antreanTagih('2026-11-08'), isEmpty, reason: 'belum H-1');

    var a = repo.antreanTagih('2026-11-09').single;
    expect((a.tingkat, a.telatHari, a.jatuhTempo, a.sisa), (0, -1, '2026-11-10', 1000000.0));
    await repo.catatTagih(a, oleh: 'admin', owner: false, hariIni: '2026-11-09');
    expect(repo.antreanTagih('2026-11-09'), isEmpty, reason: 'sudah dicatat');
    expect(repo.antreanTagih('2026-11-12'), isEmpty, reason: 'belum waktunya tingkat berikut');

    a = repo.antreanTagih('2026-11-13').single;
    expect(a.tingkat, 1);
    await repo.catatTagih(a, oleh: 'admin', owner: false, hariIni: '2026-11-13');
    expect(repo.antreanTagih('2026-11-17').single.tingkat, 2);
  });

  test('tingkat terlewat langsung ke yang tertinggi; eskalasi hanya Owner', () async {
    invoiceTerkirim('A');
    final a = repo.antreanTagih('2026-12-01').single;
    expect((a.tingkat, a.info.eskalasi, a.telatHari), (3, true, 21));
    await expectLater(repo.catatTagih(a, oleh: 'admin', owner: false), throwsStateError);
    await repo.catatTagih(a, oleh: 'owner', owner: true);
    expect(repo.antreanTagih('2026-12-01'), isEmpty);
  });

  test('lunas, batal, belum disetujui, dan belum dikirim tidak ditagih', () async {
    invoiceTerkirim('LUNAS');
    db.store.payments['P1'] = const PaymentEntity(id: 'P1', invoiceId: 'LUNAS', jumlah: 1000000, tanggal: '2026-11-01', metode: 'Kas Tunai');
    invoiceTerkirim('BATAL');
    db.store.invoices['BATAL'] = db.store.invoices['BATAL']!.copyWith(statusPesanan: 'Batal');
    invoiceTerkirim('ACC');
    db.store.invoices['ACC'] = db.store.invoices['ACC']!.copyWith(statusApproval: 'Menunggu Persetujuan');
    invoiceTerkirim('SEBAGIAN');
    db.store.payments['P2'] = const PaymentEntity(id: 'P2', invoiceId: 'SEBAGIAN', jumlah: 400000, tanggal: '2026-11-01', metode: 'Kas Tunai');
    final l = repo.antreanTagih('2026-11-13');
    expect(l.map((x) => x.invoice.id), ['SEBAGIAN']);
    expect(l.single.sisa, 600000.0);
  });

  test('tugas: peran, tenggat, selesai, dan masuk Perlu Tindakan', () async {
    await repo.simpanTugas(const AktivitasEntity(id: 'T1', judul: 'Hubungi soal desain', tenggat: '2026-11-04', refTipe: refInvoice, refId: 'A'));
    await repo.simpanTugas(const AktivitasEntity(id: 'T2', judul: 'Cek mesin', tenggat: '2026-11-20', peran: peranOperator));
    await expectLater(repo.simpanTugas(const AktivitasEntity(id: 'X', judul: ' ', tenggat: '2026-11-04')), throwsArgumentError);

    expect(repo.tugasTerbuka(peranAdmin).map((a) => a.id), ['T1']);
    expect(repo.tugasTerbuka(peranOperator).map((a) => a.id), ['T2']);
    expect(repo.tugasTerbuka(peranOwner).map((a) => a.id), ['T1', 'T2']);
    expect(repo.tugasJatuhTempo('2026-11-05'), 1);
    expect((await repo.perluTindakan('2026-11-05')).map((t) => t.judul), contains('Tugas tindak lanjut'));

    await repo.selesaikanTugas('T1', oleh: 'admin', hariIni: '2026-11-05');
    expect(repo.tugasJatuhTempo('2026-11-05'), 0);
    final s = repo.aktivitasDari(refInvoice, 'A').single;
    expect((s.selesai, s.selesaiPada, s.selesaiOleh), (true, '2026-11-05', 'admin'));
  });

  test('entitas tahan simpan-baca', () {
    const a = AktivitasEntity(id: 'T', judul: 'J', tenggat: '2026-11-04', jenis: jenisTagih, tingkat: 2, refTipe: refCustomer, refId: 'C1', selesai: true);
    final b = aktivitasFromJson(a.toJson());
    expect((b.id, b.jenis, b.tingkat, b.refId, b.selesai), ('T', jenisTagih, 2, 'C1', true));
  });

  test('teks WA makin tegas per tingkat', () {
    String t(int n) => PengingatTagihan.pesanTingkat(n, 'Toko A', 'pesanan INV/1', 500000, '2026-11-10', 8, '2026-11-18', null);
    expect(t(2), contains('lewat 8 hari'));
    expect(t(2), contains('segera diselesaikan'));
    expect(t(3), contains('hari ini'));
    expect(t(1), isNot(contains('segera')));
  });
}
