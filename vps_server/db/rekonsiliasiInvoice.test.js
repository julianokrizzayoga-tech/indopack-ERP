import assert from 'node:assert/strict';
import test from 'node:test';
import { rekonsiliasiInvoice } from './rekonsiliasiInvoice.js';

test('laporan membedakan histori cocok, saldo selisih, dan pembayaran tanpa invoice', () => {
  const invoices = [
    { id: 'flutter', totalAkhir: 100000, sisaTagihan: 70000 },
    { id: 'lama', total: 100000, remainingAmount: 20000 },
  ];
  const pembayaran = [
    { id: 'kas', invoiceId: 'flutter', jumlah: 30000 },
    { id: 'kredit', invoiceId: 'flutter', jumlah: 5000, metode: 'Kredit Retur' },
    { id: 'refund', invoiceId: 'flutter', jumlah: '-5000' },
    { id: 'yatim', invoiceId: 'hilang', jumlah: 35000 },
  ];
  const laporan = rekonsiliasiInvoice(invoices, pembayaran);
  assert.deepEqual(laporan, {
    diperiksa: 2,
    cocok: 1,
    bermasalah: [{
      id: 'lama', nomor: 'lama', sisaTersimpan: 20000,
      jumlahHistori: 0, slot: 0, alasan: 'histori_atau_saldo_tidak_cocok',
    }],
    tanpaInvoice: ['yatim'],
    pembayaranGanda: [],
  });
  assert.deepEqual(rekonsiliasiInvoice(invoices, pembayaran), laporan);
});

test('nomor invoice konflik dan pembayaran ganda masuk laporan tanpa menggandakan nominal', () => {
  const invoices = [
    { id: 'flutter', nomorInvoice: 'IPL-01', totalAkhir: 100, remainingAmount: 70 },
    { id: 'vps', nomorInvoice: ' ipl-01 ', total: 100, sisaTagihan: 100 },
  ];
  const bayar = { id: 'PAY-1', invoiceId: 'flutter', jumlah: 30 };
  const hasil = rekonsiliasiInvoice(invoices, [bayar, bayar]);
  assert.equal(hasil.cocok, 0);
  assert.equal(hasil.bermasalah[0].jumlahHistori, 30);
  assert.equal(hasil.bermasalah[0].alasan, 'identitas_invoice_ganda');
  assert.deepEqual(hasil.pembayaranGanda, ['PAY-1']);
});
