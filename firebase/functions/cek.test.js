const test = require('node:test');
const assert = require('node:assert');
const { iso, mundurHariKerja, susunPesan, pesanUntuk, ringkas } = require('./cek');

test('tanggal dd/MM/yyyy dan ISO', () => {
  assert.equal(iso('5/11/2026'), '2026-11-05');
  assert.equal(iso('2026-11-05 10:00'), '2026-11-05');
  assert.equal(iso(''), '');
});

test('mundurHariKerja melewati akhir pekan', () => {
  // 2026-11-02 adalah hari Senin. Mundur 1 hari kerja = Jumat 2026-10-30
  assert.equal(mundurHariKerja('2026-11-02', 1), '2026-10-30');
  // 2026-10-29 adalah hari Kamis. Mundur 1 hari kerja = Rabu 2026-10-28
  assert.equal(mundurHariKerja('2026-10-29', 1), '2026-10-28');
  // Mundur 0 hari = tanggal sama
  assert.equal(mundurHariKerja('2026-10-29', 0), '2026-10-29');
});

test('pesan dipilah per peran', () => {
  const d = {
    tasks: [{ status: 'Antri', deadlineTanggal: '29/10/2026' }, { status: 'Selesai', deadlineTanggal: '01/10/2026' }],
    products: [{ stockQty: 10, reorderPoint: 1000 }, { stockQty: 5, reorderPoint: 1000, isArchived: true }],
    debts: [{ tipe: 'HUTANG', status: 'Belum Lunas', jatuhTempo: '2026-11-01' }],
    invoices: [
      { id: 'I1', statusApproval: 'Disetujui', statusPesanan: 'Diproses', customerId: 'C1' }, // menunggu DP
      { id: 'I2', statusApproval: 'Disetujui', statusPesanan: 'Diproses', customerId: 'C2' }, // customer bebas DP
      { id: 'I3', statusApproval: 'Menunggu Persetujuan' },
    ],
    payments: [], taskRefs: [], customers: [{ id: 'C2', bolehTanpaDp: true }], kas: [],
  };
  const p = susunPesan(d, '2026-10-30');
  assert.deepEqual(p.map((x) => [x.judul, x.n]), [
    ['Produksi lewat deadline', 1], ['Stok tipis', 1], ['Hutang jatuh tempo', 1], ['Menunggu DP', 1], ['Menunggu ACC', 1],
  ]);
  assert.deepEqual(pesanUntuk('indopacklestari56@gmail.com', p).map((x) => x.rute), ['production']);
  assert.equal(pesanUntuk('admin@gmail.com', p).length, 4); // admin: tanpa ACC
  assert.equal(pesanUntuk('rafkazrul@gmail.com', p).length, 5); // owner: termasuk ACC
  assert.equal(pesanUntuk('andrisyah484@gmail.com', p).length, 5);
  assert.deepEqual(pesanUntuk('baru@gmail.com', p, { 'baru@gmail.com': 'OPERATOR' }).map((x) => x.rute), ['production']);
  assert.equal(ringkas(p).judul, '5 hal perlu ditindak hari ini');
  assert.equal(ringkas([]), null);
});
