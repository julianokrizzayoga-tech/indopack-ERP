import { ringkasHistoriInvoice } from './pembayaranAtomik.js';

export function rekonsiliasiInvoice(invoices, payments) {
  const ids = new Set(invoices.map((invoice) => invoice.id));
  const idTerbaca = new Set();
  const idPerNomor = new Map();
  const konflikInvoice = new Set();
  for (const { id, nomorInvoice } of invoices) {
    const nomor = String(nomorInvoice ?? '').trim().toUpperCase();
    if (idTerbaca.has(id)) konflikInvoice.add(id);
    idTerbaca.add(id);
    if (!nomor) continue;
    if (idPerNomor.has(nomor)) {
      konflikInvoice.add(id);
      konflikInvoice.add(idPerNomor.get(nomor));
    } else {
      idPerNomor.set(nomor, id);
    }
  }
  const pembayaranPerInvoice = new Map();
  const tanpaInvoice = [];
  const idPembayaran = new Set();
  const pembayaranGanda = [];
  for (const payment of payments) {
    if (idPembayaran.has(payment.id)) {
      pembayaranGanda.push(payment.id);
      continue;
    }
    idPembayaran.add(payment.id);
    if (!ids.has(payment.invoiceId)) {
      tanpaInvoice.push(payment.id);
      continue;
    }
    const histori = pembayaranPerInvoice.get(payment.invoiceId) ?? [];
    histori.push(payment);
    pembayaranPerInvoice.set(payment.invoiceId, histori);
  }
  const bermasalah = [];
  for (const invoice of invoices) {
    const { cocok, slot, tersimpan, dibayar } = ringkasHistoriInvoice(
      invoice, pembayaranPerInvoice.get(invoice.id) ?? [],
    );
    if (konflikInvoice.has(invoice.id) || !cocok || slot > 3) {
      bermasalah.push({
        id: invoice.id,
        nomor: invoice.nomorInvoice ?? invoice.id,
        sisaTersimpan: tersimpan === null ? null : tersimpan / 100,
        jumlahHistori: dibayar / 100,
        slot,
        alasan: konflikInvoice.has(invoice.id)
          ? 'identitas_invoice_ganda'
          : cocok ? 'slot_lebih_dari_tiga' : 'histori_atau_saldo_tidak_cocok',
      });
    }
  }
  return { diperiksa: invoices.length, cocok: invoices.length - bermasalah.length, bermasalah, tanpaInvoice, pembayaranGanda };
}
