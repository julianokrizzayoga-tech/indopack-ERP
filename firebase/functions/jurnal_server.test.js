const test = require('node:test');
const assert = require('node:assert/strict');
const {
  AKUN,
  bulatRupiah,
  validasiJurnalSeimbang,
  buatJurnalInvoiceServer,
  buatJurnalKasServer,
  prosesJurnalDokumen,
} = require('./jurnal_server');

test('invoice pembukaan tidak menghasilkan jurnal penjualan historis', () => {
  const rencana = buatJurnalInvoiceServer('IMP-INV-SINTETIS', {
    statusApproval: 'Disetujui',
    statusPesanan: 'Dikirim',
    tanggalKirim: '2026-10-31',
    totalAkhir: 100000,
    remainingAmount: 60000,
  });
  assert.deepEqual(rencana, []);
});

test('I10: bulatRupiah & validasiJurnalSeimbang memvalidasi keseimbangan debit=kredit', () => {
  assert.equal(bulatRupiah(1234.6), 1235);
  assert.equal(
    validasiJurnalSeimbang([
      { akun: AKUN.PIUTANG_USAHA, debit: 111000, kredit: 0 },
      { akun: AKUN.PENJUALAN, debit: 0, kredit: 100000 },
      { akun: AKUN.PPN_KELUARAN, debit: 0, kredit: 11000 },
    ]),
    true,
  );
  assert.throws(
    () =>
      validasiJurnalSeimbang([
        { akun: AKUN.KAS, debit: 10000, kredit: 0 },
        { akun: AKUN.PENJUALAN, debit: 0, kredit: 9000 },
      ]),
    /tidak seimbang/i,
  );
});

test('I10: buatJurnalInvoiceServer menghasilkan jurnal penjualan + PPN + HPP yang seimbang', () => {
  const jurnals = buatJurnalInvoiceServer(
    'INV-1',
    {
      nomorInvoice: 'INV/2026/001',
      statusApproval: 'Disetujui',
      statusPesanan: 'Dikirim',
      tanggal: '2026-11-10',
      tanggalKirim: '2026-11-12',
      totalAkhir: 1110000,
      ppnNominal: 110000,
    },
    [
      { kodeBarang: 'CUP14', qty: 1000, hppFifoPerPcs: 450 },
    ],
  );

  assert.equal(jurnals.length, 2);
  const invJ = jurnals.find((j) => j.kunci === 'INV-INV-1');
  const hppJ = jurnals.find((j) => j.kunci === 'HPP-INV-1');
  assert.ok(invJ);
  assert.ok(hppJ);
  assert.equal(invJ.tanggal, '2026-11-12');
  assert.equal(invJ.baris[0].akun, AKUN.PIUTANG_USAHA);
  assert.equal(invJ.baris[0].debit, 1110000);
  assert.equal(invJ.baris[1].kredit, 1000000);
  assert.equal(invJ.baris[2].akun, AKUN.PPN_KELUARAN);
  assert.equal(invJ.baris[2].kredit, 110000);
  assert.equal(hppJ.baris[0].debit, 450000);

  // Invoice belum disetujui atau belum dikirim -> tidak membuat jurnal
  assert.deepEqual(
    buatJurnalInvoiceServer('INV-2', {
      statusApproval: 'Menunggu Persetujuan',
      tanggalKirim: '2026-11-12',
      totalAkhir: 500000,
    }),
    [],
  );
  assert.deepEqual(
    buatJurnalInvoiceServer('INV-3', {
      statusApproval: 'Disetujui',
      tanggalKirim: null,
      totalAkhir: 500000,
    }),
    [],
  );
});

test('I10: buatJurnalKasServer mendukung kas masuk/keluar dan gaji potong kasbon', () => {
  const kasGaji = buatJurnalKasServer('KAS-1', {
    tipe: 'KELUAR',
    kategori: 'Gaji',
    statusApproval: 'Disetujui',
    tanggal: '14/11/2026',
    nominal: 2000000,
    potongKasbon: 250000,
    keterangan: 'Gaji staf A',
  });
  assert.equal(kasGaji.length, 1);
  assert.equal(kasGaji[0].tanggal, '2026-11-14');
  assert.equal(kasGaji[0].baris[0].debit, 2250000);
  assert.equal(kasGaji[0].baris[1].akun, AKUN.PIUTANG_LAIN);
  assert.equal(kasGaji[0].baris[1].kredit, 250000);
  assert.equal(kasGaji[0].baris[2].akun, AKUN.KAS);
  assert.equal(kasGaji[0].baris[2].kredit, 2000000);

  // Draft/Pending dilewati
  assert.deepEqual(
    buatJurnalKasServer('KAS-2', {
      tipe: 'KELUAR',
      statusApproval: 'Menunggu Persetujuan',
      nominal: 50000,
    }),
    [],
  );
});

test('I10: prosesJurnalDokumen idempoten dan menghormati tanggal tutup buku', async () => {
  const store = new Map();
  const fakeDb = {
    collection(name) {
      return {
        doc(id) {
          const key = `${name}/${id}`;
          return {
            async get() {
              return store.has(key)
                ? { exists: true, data: () => store.get(key) }
                : { exists: false, data: () => undefined };
            },
            async create(data) {
              if (store.has(key)) throw new Error('already exists');
              store.set(key, data);
            },
          };
        },
      };
    },
  };

  const rencana = buatJurnalInvoiceServer('INV-9', {
    nomorInvoice: 'INV/2026/009',
    statusApproval: 'Disetujui',
    statusPesanan: 'Dikirim',
    tanggalKirim: '2026-11-05',
    totalAkhir: 200000,
  });

  // Tanggal tutup buku 2026-10-31 -> jurnal 2026-11-05 diposting sekali
  const res1 = await prosesJurnalDokumen(fakeDb, {
    rencana,
    tanggalKunci: '2026-10-31',
  });
  assert.equal(res1.created, 1);
  assert.equal(store.size, 1);

  // Pemanggilan kedua idempoten (0 created lagi)
  const res2 = await prosesJurnalDokumen(fakeDb, {
    rencana,
    tanggalKunci: '2026-10-31',
  });
  assert.equal(res2.created, 0);
  assert.equal(res2.skippedExisting, 1);

  // Periode tertutup 2026-11-10 -> rencana baru 2026-11-05 ditolak/dilewati
  const res3 = await prosesJurnalDokumen(fakeDb, {
    rencana: buatJurnalKasServer('KAS-OLD', {
      tipe: 'KELUAR',
      kategori: 'Listrik',
      statusApproval: 'Disetujui',
      tanggal: '2026-11-05',
      nominal: 100000,
    }),
    tanggalKunci: '2026-11-10',
  });
  assert.equal(res3.created, 0);
  assert.equal(res3.skippedClosedPeriod, 1);
});
