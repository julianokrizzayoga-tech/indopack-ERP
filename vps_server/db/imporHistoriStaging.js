import { rekonsiliasiInvoice } from './rekonsiliasiInvoice.js';

function periksaBaris(rows, nama) {
  if (!Array.isArray(rows) || rows.some((row) => typeof row?.id !== 'string' || !row.id.trim())) {
    throw new Error(`Snapshot ${nama} harus berupa daftar record dengan ID.`);
  }
}

export function siapkanHistoriStaging({ invoices, payments, invoice_items = [] }) {
  periksaBaris(invoices, 'invoices');
  periksaBaris(payments, 'payments');
  periksaBaris(invoice_items, 'invoice_items');
  const laporan = rekonsiliasiInvoice(invoices, payments);
  if (laporan.bermasalah.length || laporan.tanpaInvoice.length || laporan.pembayaranGanda.length) {
    throw new Error('Histori berselisih. Jalankan rekonsiliasi sebelum impor.');
  }

  const ids = new Set(invoices.map(({ id }) => id));
  const idItem = new Set();
  const itemPerInvoice = new Map();
  for (const item of invoice_items) {
    if (!ids.has(item.invoiceId) || idItem.has(item.id) ||
        typeof item.kodeBarang !== 'string' || !item.kodeBarang.trim() ||
        !Number.isFinite(item.qty) || item.qty <= 0 ||
        !Number.isFinite(item.hargaSatuan) || item.hargaSatuan < 0) {
      throw new Error(`Item invoice tidak valid atau ganda: ${item.id}`);
    }
    idItem.add(item.id);
    const items = itemPerInvoice.get(item.invoiceId) ?? [];
    items.push({ ...item, kode: item.kodeBarang, keterangan: item.namaBarang, price: item.hargaSatuan });
    itemPerInvoice.set(item.invoiceId, items);
  }

  return {
    invoices: invoices.map((invoice) => {
      const items = itemPerInvoice.get(invoice.id);
      if (invoice.items != null && !Array.isArray(invoice.items)) {
        throw new Error(`Item tertanam bukan daftar: ${invoice.id}`);
      }
      if (items && invoice.items?.length) {
        throw new Error(`Invoice memiliki dua sumber item: ${invoice.id}`);
      }
      items?.sort((a, b) => (a.no ?? 0) - (b.no ?? 0) || a.id.localeCompare(b.id));
      return { ...invoice, status: invoice.status ?? invoice.statusPesanan ?? 'Draft', items: items ?? invoice.items ?? [] };
    }),
    payments,
  };
}

export async function imporHistoriStaging(transaksi, snapshot, mirror) {
  const data = siapkanHistoriStaging(snapshot);
  const records = Object.entries(data).flatMap(([collection, rows]) =>
    rows.map((row) => ({ collection, id: row.id, data: row })),
  );
  return transaksi(async (client) => {
    await client.query('LOCK TABLE erp_records IN SHARE ROW EXCLUSIVE MODE');
    const { rows: [target] } = await client.query(`SELECT
      count(*)::int AS jumlah,
      count(*) FILTER (WHERE existing.data = incoming.data)::int AS cocok
      FROM erp_records existing
      LEFT JOIN jsonb_to_recordset($1::jsonb) AS incoming(collection text, id text, data jsonb)
        USING (collection, id)
      WHERE existing.collection IN ('invoices', 'payments')`, [JSON.stringify(records)]);
    if (target.jumlah) {
      if (target.jumlah === records.length && target.cocok === records.length) {
        return { dibuat: 0, sudahAda: records.length };
      }
      throw new Error('Database staging sudah berisi histori invoice yang berbeda.');
    }

    for (const row of records) {
      await client.query('INSERT INTO erp_records (collection,id,data) VALUES ($1,$2,$3::jsonb)',
        [row.collection, row.id, JSON.stringify(row.data)]);
      await mirror(client, row.collection, row.id, row.data);
    }
    return { dibuat: records.length, sudahAda: 0 };
  });
}
