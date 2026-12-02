import { pgTable, text, integer, numeric, boolean, timestamp, jsonb, primaryKey, index } from 'drizzle-orm/pg-core';

export const erpRecords = pgTable(
  'erp_records',
  {
    collection: text('collection').notNull(),
    id: text('id').notNull(),
    data: jsonb('data').notNull(),
    updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull()
  },
  (t) => [
    primaryKey({ columns: [t.collection, t.id] }),
    index('idx_erp_records_col').on(t.collection)
  ]
);

export const erpProducts = pgTable('erp_products', {
  id: text('id').primaryKey(),
  sku: text('sku').notNull(),
  nama: text('nama').notNull(),
  kategori: text('kategori').default('CUP PP'),
  stok: integer('stok').default(0).notNull(),
  minStok: integer('min_stok').default(1000).notNull(),
  hargaJual: numeric('harga_jual', { precision: 14, scale: 2 }).default('0'),
  hpp: numeric('hpp', { precision: 14, scale: 2 }).default('0'),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull()
});

export const erpInvoices = pgTable('erp_invoices', {
  id: text('id').primaryKey(),
  nomorInvoice: text('nomor_invoice').notNull(),
  tanggal: text('tanggal').notNull(),
  customerName: text('customer_name').notNull(),
  subTotal: numeric('sub_total', { precision: 14, scale: 2 }).default('0'),
  ppnNominal: numeric('ppn_nominal', { precision: 14, scale: 2 }).default('0'),
  totalTagihan: numeric('total_tagihan', { precision: 14, scale: 2 }).default('0'),
  sisaTagihan: numeric('sisa_tagihan', { precision: 14, scale: 2 }).default('0'),
  status: text('status').default('Draft'),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull()
});

export const erpWorkOrders = pgTable('erp_work_orders', {
  id: text('id').primaryKey(),
  invoiceId: text('invoice_id').default(''),
  skuBahan: text('sku_bahan').default(''),
  skuHasil: text('sku_hasil').default(''),
  qtyRencana: integer('qty_rencana').default(0).notNull(),
  qtyJadi: integer('qty_jadi').default(0).notNull(),
  qtyScrap: integer('qty_scrap').default(0).notNull(),
  hppEfektif: numeric('hpp_efektif', { precision: 14, scale: 2 }).default('0'),
  status: text('status').default('PROSES'),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull()
});

export const erpJurnal = pgTable('erp_jurnal', {
  id: text('id').primaryKey(),
  tanggal: text('tanggal').notNull(),
  keterangan: text('keterangan').notNull(),
  debitAkun: text('debit_akun').notNull(),
  kreditAkun: text('kredit_akun').notNull(),
  nominal: numeric('nominal', { precision: 14, scale: 2 }).notNull(),
  refId: text('ref_id').default(''),
  userEmail: text('user_email').default('System'),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull()
});

export const erpGaji = pgTable('erp_gaji', {
  id: text('id').primaryKey(),
  nama: text('nama').notNull(),
  jabatan: text('jabatan').default('Operator Sablon'),
  periode: text('periode').notNull(),
  totalBersih: numeric('total_bersih', { precision: 14, scale: 2 }).default('0'),
  status: text('status').default('Belum Dibayar'),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull()
});
