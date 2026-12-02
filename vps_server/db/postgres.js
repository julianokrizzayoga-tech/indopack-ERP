import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { Pool } from 'pg';
import { drizzle } from 'drizzle-orm/node-postgres';
import { createClient } from 'redis';
import { DatabaseSync } from 'node:sqlite';
import * as schema from './schema.js';
import { KUNCI_PERIODE_AKUNTANSI, catatPembayaranAtomik } from './pembayaranAtomik.js';
import { imporHistoriStaging } from './imporHistoriStaging.js';
import { COA_SEED, getCoaMeta, resolveAccountCode } from '../utils/coa.js';
import {
  REKENING_STAGING_BAWAAN,
  cocokRekening,
  idRekeningStabil,
  isIdSementara,
  normalisasiRekeningStaging,
  urutkanRekeningStaging,
} from './rekeningStaging.js';
import { konfirmasiTerimaSuratJalanAtomik } from './suratJalanStaging.js';
import {
  catatBatchStrukKasAtomik,
  catatPengeluaranSupplierAtomik,
  catatTransferAntarRekeningAtomik,
} from './jalurKasStaging.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const sqlitePath = path.join(__dirname, '../data/indopack.db');

let pool = null;
let orm = null;
let pgReady = false;
const memoryCache = new Map();
let pubClient = null;
let subClient = null;
const WORKER_ID = `${process.pid}-${Math.random().toString(36).slice(2, 7)}`;

const RELATIONAL_DDL = `
CREATE TABLE IF NOT EXISTS erp_records (
  collection TEXT NOT NULL,
  id TEXT NOT NULL,
  data JSONB NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (collection, id)
);
CREATE INDEX IF NOT EXISTS idx_erp_records_col ON erp_records(collection);

CREATE TABLE IF NOT EXISTS erp_products (
  id TEXT PRIMARY KEY,
  sku TEXT NOT NULL,
  nama TEXT NOT NULL,
  kategori TEXT DEFAULT 'CUP PP',
  stok INTEGER NOT NULL DEFAULT 0,
  min_stok INTEGER NOT NULL DEFAULT 1000,
  harga_jual NUMERIC(14,2) DEFAULT 0,
  hpp NUMERIC(14,2) DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS erp_invoices (
  id TEXT PRIMARY KEY,
  nomor_invoice TEXT NOT NULL,
  tanggal TEXT NOT NULL,
  customer_name TEXT NOT NULL,
  sub_total NUMERIC(14,2) DEFAULT 0,
  ppn_nominal NUMERIC(14,2) DEFAULT 0,
  total_tagihan NUMERIC(14,2) DEFAULT 0,
  sisa_tagihan NUMERIC(14,2) DEFAULT 0,
  status TEXT DEFAULT 'Draft',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS erp_work_orders (
  id TEXT PRIMARY KEY,
  invoice_id TEXT DEFAULT '',
  sku_bahan TEXT DEFAULT '',
  sku_hasil TEXT DEFAULT '',
  qty_rencana INTEGER NOT NULL DEFAULT 0,
  qty_jadi INTEGER NOT NULL DEFAULT 0,
  qty_scrap INTEGER NOT NULL DEFAULT 0,
  hpp_efektif NUMERIC(14,2) DEFAULT 0,
  status TEXT DEFAULT 'PROSES',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS erp_jurnal (
  id TEXT PRIMARY KEY,
  tanggal TEXT NOT NULL,
  keterangan TEXT NOT NULL,
  debit_akun TEXT NOT NULL,
  kredit_akun TEXT NOT NULL,
  nominal NUMERIC(14,2) NOT NULL,
  ref_id TEXT DEFAULT '',
  user_email TEXT DEFAULT 'System',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS erp_gaji (
  id TEXT PRIMARY KEY,
  nama TEXT NOT NULL,
  jabatan TEXT DEFAULT 'Operator Sablon',
  periode TEXT NOT NULL,
  total_bersih NUMERIC(14,2) DEFAULT 0,
  status TEXT DEFAULT 'Belum Dibayar',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS coa_accounts (
  code TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  account_type TEXT NOT NULL CHECK (account_type IN ('ASET','KEWAJIBAN','EKUITAS','PENDAPATAN','HPP','BEBAN')),
  normal_balance TEXT NOT NULL CHECK (normal_balance IN ('DEBIT','KREDIT')),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS journal_entries (
  id TEXT PRIMARY KEY,
  entry_number TEXT UNIQUE NOT NULL,
  tanggal TEXT NOT NULL,
  keterangan TEXT NOT NULL,
  ref_type TEXT DEFAULT 'MANUAL',
  ref_id TEXT DEFAULT '',
  status TEXT NOT NULL DEFAULT 'POSTED' CHECK (status IN ('POSTED','REVERSED')),
  reversal_of TEXT DEFAULT '',
  reversed_by TEXT DEFAULT '',
  created_by TEXT DEFAULT 'System',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS journal_lines (
  id TEXT PRIMARY KEY,
  entry_id TEXT NOT NULL REFERENCES journal_entries(id) ON DELETE CASCADE,
  line_no INTEGER NOT NULL,
  account_code TEXT NOT NULL REFERENCES coa_accounts(code),
  account_name TEXT NOT NULL,
  debit NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (debit >= 0),
  kredit NUMERIC(14,2) NOT NULL DEFAULT 0 CHECK (kredit >= 0),
  pesanan TEXT DEFAULT '',
  memo TEXT DEFAULT ''
);
CREATE INDEX IF NOT EXISTS idx_journal_lines_entry_id ON journal_lines(entry_id);
CREATE INDEX IF NOT EXISTS idx_journal_lines_account_code ON journal_lines(account_code);
CREATE INDEX IF NOT EXISTS idx_journal_entries_tanggal ON journal_entries(tanggal);
CREATE INDEX IF NOT EXISTS idx_journal_entries_ref_id ON journal_entries(ref_id);

CREATE TABLE IF NOT EXISTS agent_audit_logs (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL DEFAULT 'system',
  role TEXT NOT NULL DEFAULT 'admin',
  zone TEXT NOT NULL DEFAULT 'zona_b',
  channel TEXT NOT NULL DEFAULT 'web_admin',
  tools_called JSONB NOT NULL DEFAULT '[]'::jsonb,
  latency_ms INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'SUCCESS',
  dlp_triggered BOOLEAN NOT NULL DEFAULT FALSE,
  injection_blocked BOOLEAN NOT NULL DEFAULT FALSE,
  detail TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_agent_audit_logs_created ON agent_audit_logs(created_at DESC);
`;

async function syncRelationalMirror(client, collection, itemId, item) {
  if (!item || typeof item !== 'object') return;
  if (collection === 'products') {
    await client.query(
      `INSERT INTO erp_products (id, sku, nama, kategori, stok, min_stok, harga_jual, hpp, updated_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,NOW())
       ON CONFLICT (id) DO UPDATE SET sku=excluded.sku, nama=excluded.nama, kategori=excluded.kategori, stok=excluded.stok, min_stok=excluded.min_stok, harga_jual=excluded.harga_jual, hpp=excluded.hpp, updated_at=NOW()`,
      [itemId, String(item.sku || item.kodeBarang || itemId), String(item.name || item.namaBarang || '-'), String(item.category || item.kategori || 'CUP PP'), Number(item.stock ?? item.stockQty ?? 0), Number(item.minStock ?? item.reorderPoint ?? 1000), Number(item.price ?? 0), Number(item.costPrice ?? item.hargaBeli ?? 0)]
    );
  } else if (collection === 'invoices') {
    await client.query(
      `INSERT INTO erp_invoices (id, nomor_invoice, tanggal, customer_name, sub_total, ppn_nominal, total_tagihan, sisa_tagihan, status, updated_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,NOW())
       ON CONFLICT (id) DO UPDATE SET nomor_invoice=excluded.nomor_invoice, tanggal=excluded.tanggal, customer_name=excluded.customer_name, sub_total=excluded.sub_total, ppn_nominal=excluded.ppn_nominal, total_tagihan=excluded.total_tagihan, sisa_tagihan=excluded.sisa_tagihan, status=excluded.status, updated_at=NOW()`,
      [itemId, String(item.nomorInvoice || itemId), String(item.tanggal || '').slice(0, 10), String(item.customerName || item.customer?.name || '-'), Number(item.subTotal ?? item.subtotal ?? 0), Number(item.ppnNominal ?? 0), Number(item.totalAkhir ?? item.totalTagihan ?? item.totalAmount ?? item.total ?? 0), Number(item.remainingAmount ?? item.sisaTagihan ?? 0), String(item.status || 'Draft')]
    );
  } else if (collection === 'workOrders') {
    await client.query(
      `INSERT INTO erp_work_orders (id, invoice_id, sku_bahan, sku_hasil, qty_rencana, qty_jadi, qty_scrap, hpp_efektif, status, updated_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,NOW())
       ON CONFLICT (id) DO UPDATE SET qty_jadi=excluded.qty_jadi, qty_scrap=excluded.qty_scrap, hpp_efektif=excluded.hpp_efektif, status=excluded.status, updated_at=NOW()`,
      [itemId, String(item.invoiceId || ''), String(item.skuBahan || ''), String(item.skuHasil || ''), Number(item.qtyRencana || 0), Number(item.qtyJadi || 0), Number(item.qtyScrap || 0), Number(item.hppEfektifPerPcs || 0), String(item.status || 'PROSES')]
    );
  } else if (collection === 'jurnal') {
    await client.query(
      `INSERT INTO erp_jurnal (id, tanggal, keterangan, debit_akun, kredit_akun, nominal, ref_id, user_email)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
       ON CONFLICT (id) DO NOTHING`,
      [itemId, String(item.tanggal || ''), String(item.keterangan || ''), String(item.debitAkun || ''), String(item.kreditAkun || ''), Number(item.nominal || 0), String(item.refId || ''), String(item.user || 'System')]
    );
    const nom = Number(item.nominal || 0);
    if (!item.journalEntryId && nom > 0) {
      const dCode = resolveAccountCode(item.debitAkun);
      const kCode = resolveAccountCode(item.kreditAkun);
      if (dCode && kCode) {
        const jeId = `JRN-E-${itemId}`;
        const tgl = String(item.tanggal || new Date().toISOString().slice(0, 10)).slice(0, 10);
        const jeNum = `JE-${tgl.slice(0, 7).replace('-', '')}-${String(itemId).replace(/[^A-Za-z0-9]/g, '').slice(-8).toUpperCase()}`;
        const dMeta = getCoaMeta(dCode);
        const kMeta = getCoaMeta(kCode);
        for (const [c, m] of [[dCode, dMeta], [kCode, kMeta]]) {
          await client.query(
            `INSERT INTO coa_accounts (code, name, account_type, normal_balance, is_active)
             VALUES ($1,$2,$3,$4,TRUE) ON CONFLICT (code) DO NOTHING`,
            [c, m?.name || c, m?.accountType || 'ASET', m?.normalBalance || 'DEBIT']
          );
        }
        const jeRec = {
          id: jeId,
          entryNumber: jeNum,
          tanggal: tgl,
          keterangan: String(item.keterangan || '-'),
          refType: 'AUTO_SYNC',
          refId: String(item.refId || itemId),
          status: 'POSTED',
          reversalOf: '',
          reversedBy: '',
          createdBy: String(item.user || 'System'),
          createdAt: item.createdAt || new Date().toISOString(),
        };
        await client.query(
          `INSERT INTO journal_entries (id, entry_number, tanggal, keterangan, ref_type, ref_id, status, reversal_of, reversed_by, created_by)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10) ON CONFLICT (id) DO NOTHING`,
          [jeRec.id, jeRec.entryNumber, jeRec.tanggal, jeRec.keterangan, jeRec.refType, jeRec.refId, jeRec.status, '', '', jeRec.createdBy]
        );
        await client.query(
          `INSERT INTO erp_records (collection, id, data, updated_at)
           VALUES ('journalEntries', $1, $2::jsonb, NOW()) ON CONFLICT (collection, id) DO NOTHING`,
          [jeRec.id, JSON.stringify(jeRec)]
        );
        const lns = [
          { id: `${jeId}-L1`, entryId: jeId, lineNo: 1, accountCode: dCode, accountName: dMeta?.name || dCode, debit: nom, kredit: 0, pesanan: String(item.refId || ''), memo: String(item.debitAkun || ''), tanggal: tgl },
          { id: `${jeId}-L2`, entryId: jeId, lineNo: 2, accountCode: kCode, accountName: kMeta?.name || kCode, debit: 0, kredit: nom, pesanan: String(item.refId || ''), memo: String(item.kreditAkun || ''), tanggal: tgl },
        ];
        for (const ln of lns) {
          await client.query(
            `INSERT INTO journal_lines (id, entry_id, line_no, account_code, account_name, debit, kredit, pesanan, memo)
             VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9) ON CONFLICT (id) DO NOTHING`,
            [ln.id, ln.entryId, ln.lineNo, ln.accountCode, ln.accountName, ln.debit, ln.kredit, ln.pesanan, ln.memo]
          );
          await client.query(
            `INSERT INTO erp_records (collection, id, data, updated_at)
             VALUES ('journalLines', $1, $2::jsonb, NOW()) ON CONFLICT (collection, id) DO NOTHING`,
            [ln.id, JSON.stringify(ln)]
          );
        }
      }
    }
  } else if (collection === 'gaji') {
    await client.query(
      `INSERT INTO erp_gaji (id, nama, jabatan, periode, total_bersih, status, updated_at)
       VALUES ($1,$2,$3,$4,$5,$6,NOW())
       ON CONFLICT (id) DO UPDATE SET total_bersih=excluded.total_bersih, status=excluded.status, updated_at=NOW()`,
      [itemId, String(item.nama || ''), String(item.jabatan || 'Operator Sablon'), String(item.periode || ''), Number(item.totalBersih || 0), String(item.status || 'Belum Dibayar')]
    );
  }
}

async function reloadCollectionFromPg(collection) {
  if (!pgReady || !pool) return;
  const { rows } = await pool.query('SELECT id, data FROM erp_records WHERE collection = $1 ORDER BY updated_at DESC', [collection]);
  const map = new Map();
  for (const r of rows) map.set(r.id, r.data);
  memoryCache.set(collection, map);
}

export async function initPostgresDb() {
  const url = process.env.DATABASE_URL;
  if (!url) return false;
  pool = new Pool({ connectionString: url, max: 10 });
  orm = drizzle(pool, { schema });
  await pool.query(RELATIONAL_DDL);

  // Idempotent CoA seeding into coa_accounts + erp_records mirror
  await pgSeedCoaAccountsInternal(pool, COA_SEED);

  // One-time auto-migration from SQLite indopack.db if PostgreSQL erp_records is empty
  const cntRes = await pool.query('SELECT COUNT(*)::int AS cnt FROM erp_records');
  if (cntRes.rows[0].cnt === 0 && fs.existsSync(sqlitePath)) {
    const sq = new DatabaseSync(sqlitePath);
    const sqRows = sq.prepare('SELECT collection, id, data FROM records').all();
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      for (const r of sqRows) {
        const parsed = JSON.parse(r.data);
        await client.query(
          'INSERT INTO erp_records (collection, id, data, updated_at) VALUES ($1, $2, $3::jsonb, NOW()) ON CONFLICT DO NOTHING',
          [r.collection, r.id, r.data]
        );
        await syncRelationalMirror(client, r.collection, r.id, parsed);
      }
      await client.query('COMMIT');
      console.log(`[PostgreSQL] Migrated ${sqRows.length} records from SQLite to PostgreSQL relational + JSONB tables.`);
    } catch (err) {
      await client.query('ROLLBACK');
      console.error('[PostgreSQL] SQLite migration error:', err.message);
    } finally {
      client.release();
      sq.close();
    }
  }

  // Hydrate worker cache
  const allRows = await pool.query('SELECT collection, id, data FROM erp_records ORDER BY updated_at DESC');
  memoryCache.clear();
  for (const r of allRows.rows) {
    if (!memoryCache.has(r.collection)) memoryCache.set(r.collection, new Map());
    memoryCache.get(r.collection).set(r.id, r.data);
  }
  pgReady = true;

  // Redis Pub/Sub for multi-worker PM2 cache coherency
  if (process.env.REDIS_URL) {
    try {
      pubClient = createClient({ url: process.env.REDIS_URL });
      subClient = pubClient.duplicate();
      await pubClient.connect();
      await subClient.connect();
      await subClient.subscribe('indopack:sync', async (msg) => {
        try {
          const ev = JSON.parse(msg);
          if (ev.worker !== WORKER_ID && ev.collection) {
            await reloadCollectionFromPg(ev.collection);
          }
        } catch {}
      });
    } catch (err) {
      console.warn('[PostgreSQL/Redis] PubSub skipped:', err.message);
    }
  }

  console.log(`[PostgreSQL + Drizzle ORM] Worker ${WORKER_ID} ready (${allRows.rows.length} rows hydrated).`);
  return true;
}

export function isPostgresActive() {
  return pgReady;
}

async function dalamTransaksi(koneksi, aksi) {
  const client = await koneksi.connect();
  try {
    await client.query('BEGIN');
    const hasil = await aksi(client);
    await client.query('COMMIT');
    return hasil;
  } catch (error) {
    try {
      await client.query('ROLLBACK');
    } catch (rollback) {
      console.error('[PostgreSQL] Rollback gagal:', rollback.message);
    }
    throw error;
  } finally {
    client.release();
  }
}

function transaksiPg(aksi) {
  if (!pgReady || !pool) throw Object.assign(new Error('PostgreSQL belum siap.'), { status: 503 });
  return dalamTransaksi(pool, aksi);
}

export async function pgImporHistoriStaging(snapshot) {
  const db = new URL(process.env.DATABASE_URL ?? 'postgresql://invalid');
  if (process.env.NODE_ENV !== 'test' || !['postgres:', 'postgresql:'].includes(db.protocol) ||
      db.hostname !== '127.0.0.1' || db.pathname !== '/indopack_histori_staging' || db.search || db.hash) {
    throw new Error('Impor hanya tersedia pada PostgreSQL lokal indopack_histori_staging.');
  }
  const koneksi = new Pool({ connectionString: db.href, connectionTimeoutMillis: 5000 });
  try {
    return await imporHistoriStaging(
      (aksi) => dalamTransaksi(koneksi, async (client) => {
        await client.query(RELATIONAL_DDL);
        return aksi(client);
      }),
      snapshot,
      syncRelationalMirror,
    );
  } finally {
    await koneksi.end();
  }
}

export async function pgSimpanKunciPeriode(record) {
  await transaksiPg(async (client) => {
    await client.query('SELECT pg_advisory_xact_lock($1::bigint)', [KUNCI_PERIODE_AKUNTANSI]);
    await client.query(`INSERT INTO erp_records (collection, id, data, updated_at)
      VALUES ('kunciPeriode', $1, $2::jsonb, NOW()) ON CONFLICT (collection, id)
      DO UPDATE SET data = excluded.data, updated_at = NOW()`, [record.id, JSON.stringify(record)]);
  });
  try {
    await reloadCollectionFromPg('kunciPeriode');
  } catch (error) {
    console.error('[Periode] Cache belum diperbarui:', error.message);
  }
  notifyWorkers('kunciPeriode');
}

export async function pgCatatPembayaran(input) {
  const hasil = await catatPembayaranAtomik(transaksiPg, input, syncRelationalMirror);

  for (const collection of ['payments', 'transactions', 'invoices', 'jurnal', 'journalEntries', 'journalLines', ...(input?.otorisasiOwner ? ['logs'] : [])]) {
    try {
      await reloadCollectionFromPg(collection);
    } catch (error) {
      console.error(`[Pembayaran] Cache ${collection} belum diperbarui:`, error.message);
    }
    notifyWorkers(collection);
  }
  return hasil;
}

/// Snapshot konsisten dari database, termasuk saat cache worker belum menerima sinkronisasi.
export async function pgRingkasPembayaran(invoiceId) {
  if (!pgReady || !pool) throw Object.assign(new Error('PostgreSQL belum siap.'), { status: 503 });
  const { rows: [row] } = await pool.query(`SELECT
    invoice.data AS invoice,
    (SELECT COALESCE(jsonb_agg(data ORDER BY id), '[]'::jsonb) FROM erp_records
      WHERE collection = 'payments' AND data->>'invoiceId' = $1) AS "barisBayar",
    (SELECT COALESCE(jsonb_agg(data ORDER BY id), '[]'::jsonb) FROM erp_records
      WHERE collection = 'transactions' AND data->>'invoiceId' = $1) AS "barisKas",
    (SELECT COUNT(*)::int FROM erp_records WHERE collection = 'payments' AND data->>'invoiceId' = $1) AS pembayaran,
    (SELECT COUNT(*)::int FROM erp_records WHERE collection = 'transactions' AND data->>'invoiceId' = $1) AS kas,
    (SELECT COUNT(*)::int FROM erp_records jurnal JOIN erp_records kas
      ON kas.id = jurnal.data->>'refId' AND kas.collection = 'transactions'
      WHERE jurnal.collection = 'jurnal' AND kas.data->>'invoiceId' = $1) AS jurnal
    FROM erp_records invoice WHERE invoice.collection = 'invoices' AND invoice.id = $1`, [invoiceId]);
  return row ?? null;
}

/// Pastikan daftar rekening sintetis staging bawaan tersedia di PostgreSQL dan kembalikan daftar bersama.
export async function pgDaftarRekeningStaging() {
  if (!pgReady || !pool) throw Object.assign(new Error('PostgreSQL belum siap.'), { status: 503 });
  const daftar = await transaksiPg(async (client) => {
    for (const def of REKENING_STAGING_BAWAAN) {
      await client.query(
        `INSERT INTO erp_records (collection, id, data, updated_at)
         VALUES ('rekeningStaging', $1, $2::jsonb, NOW())
         ON CONFLICT (collection, id) DO NOTHING`,
        [def.id, JSON.stringify(def)],
      );
    }
    const { rows } = await client.query(
      "SELECT data FROM erp_records WHERE collection = 'rekeningStaging'",
    );
    return urutkanRekeningStaging(rows.map((r) => r.data));
  });
  await reloadCollectionFromPg('rekeningStaging').catch(() => {});
  return daftar;
}

/// Simpan atau ubah alias rekening staging secara deterministik agar dua perangkat tidak membuat ID ganda.
export async function pgSimpanRekeningStaging(masukan) {
  if (!pgReady || !pool) throw Object.assign(new Error('PostgreSQL belum siap.'), { status: 503 });
  const daftarMasukan = Array.isArray(masukan) ? masukan : [masukan];
  if (daftarMasukan.length === 0) {
    throw Object.assign(new Error('Minimal satu rekening diperlukan.'), { status: 400 });
  }
  const tersimpan = await transaksiPg(async (client) => {
    await client.query('SELECT pg_advisory_xact_lock($1::bigint)', [KUNCI_PERIODE_AKUNTANSI + 1]);
    for (const def of REKENING_STAGING_BAWAAN) {
      await client.query(
        `INSERT INTO erp_records (collection, id, data, updated_at)
         VALUES ('rekeningStaging', $1, $2::jsonb, NOW())
         ON CONFLICT (collection, id) DO NOTHING`,
        [def.id, JSON.stringify(def)],
      );
    }
    const { rows } = await client.query(
      "SELECT id, data FROM erp_records WHERE collection = 'rekeningStaging'",
    );
    const peta = new Map(rows.map((r) => [r.id, r.data]));
    const hasil = [];
    for (const item of daftarMasukan) {
      if (!item || typeof item !== 'object') {
        throw Object.assign(new Error('Format rekening tidak valid.'), { status: 400 });
      }
      let lama = null;
      const idAsli = String(item.id ?? '').trim();
      if (!isIdSementara(idAsli) && peta.has(idAsli)) {
        lama = peta.get(idAsli);
      }
      if (!lama) {
        const nomor = String(item.nomorRekening ?? '').trim();
        if (nomor) {
          for (const rec of peta.values()) {
            if (rec.nomorRekening && String(rec.nomorRekening).trim().toLowerCase() === nomor.toLowerCase()) {
              lama = rec;
              break;
            }
          }
        }
      }
      if (!lama && item.nama) {
        const cocok = [...peta.values()].filter((rec) => cocokRekening(rec, item.nama));
        if (cocok.length === 1) lama = cocok[0];
      }
      if (!lama) {
        const kandidatId = idRekeningStabil(item);
        if (peta.has(kandidatId)) lama = peta.get(kandidatId);
      }
      const record = normalisasiRekeningStaging(item, lama);
      await client.query(
        `INSERT INTO erp_records (collection, id, data, updated_at)
         VALUES ('rekeningStaging', $1, $2::jsonb, NOW())
         ON CONFLICT (collection, id) DO UPDATE SET data = excluded.data, updated_at = NOW()`,
        [record.id, JSON.stringify(record)],
      );
      peta.set(record.id, record);
      hasil.push(record);
    }
    return {
      hasil,
      semua: urutkanRekeningStaging([...peta.values()]),
    };
  });
  await reloadCollectionFromPg('rekeningStaging').catch(() => {});
  notifyWorkers('rekeningStaging');
  return tersimpan;
}

/// Konfirmasi tanda terima surat jalan staging (+ COD atomik bila dipilih) di PostgreSQL.
export async function pgKonfirmasiTerimaSuratJalan(input) {
  const hasil = await konfirmasiTerimaSuratJalanAtomik(transaksiPg, input, syncRelationalMirror);
  for (const collection of ['suratJalan', 'invoices', 'payments', 'transactions', 'jurnal', 'journalEntries', 'journalLines']) {
    try {
      await reloadCollectionFromPg(collection);
    } catch (error) {
      console.error(`[SuratJalan] Cache ${collection} belum diperbarui:`, error.message);
    }
    notifyWorkers(collection);
  }
  return hasil;
}

/// Baca satu surat jalan beserta ringkasan pembayaran terkait langsung dari PostgreSQL.
export async function pgBacaSuratJalanStaging(suratJalanId) {
  if (!pgReady || !pool) throw Object.assign(new Error('PostgreSQL belum siap.'), { status: 503 });
  const { rows: [row] } = await pool.query(
    "SELECT data FROM erp_records WHERE collection = 'suratJalan' AND id = $1",
    [suratJalanId],
  );
  if (!row) return null;
  const sj = row.data;
  const invoiceSummary = sj.invoiceId ? await pgRingkasPembayaran(sj.invoiceId) : null;
  return {
    suratJalan: sj,
    invoice: invoiceSummary?.invoice ?? null,
    barisBayar: invoiceSummary?.barisBayar ?? [],
    barisKas: invoiceSummary?.barisKas ?? [],
  };
}

/// Daftar semua surat jalan langsung dari PostgreSQL (untuk pull setelah restart staging).
export async function pgDaftarSuratJalanStaging() {
  if (!pgReady || !pool) throw Object.assign(new Error('PostgreSQL belum siap.'), { status: 503 });
  const { rows } = await pool.query(
    "SELECT data FROM erp_records WHERE collection = 'suratJalan' ORDER BY updated_at DESC, id",
  );
  return rows.map((r) => r.data);
}

export async function pgCatatPengeluaranSupplier(input) {
  const hasil = await catatPengeluaranSupplierAtomik(transaksiPg, input, syncRelationalMirror);
  for (const collection of ['transactions', 'hutangPiutang', 'jurnal', 'journalEntries', 'journalLines']) {
    await reloadCollectionFromPg(collection).catch(() => {});
    notifyWorkers(collection);
  }
  return hasil;
}

export async function pgCatatTransferAntarRekening(input) {
  const hasil = await catatTransferAntarRekeningAtomik(transaksiPg, input, syncRelationalMirror);
  for (const collection of ['transactions', 'jurnal', 'journalEntries', 'journalLines']) {
    await reloadCollectionFromPg(collection).catch(() => {});
    notifyWorkers(collection);
  }
  return hasil;
}

export async function pgCatatBatchStrukKas(input) {
  const hasil = await catatBatchStrukKasAtomik(transaksiPg, input, syncRelationalMirror);
  for (const collection of ['transactions', 'jurnal', 'journalEntries', 'journalLines']) {
    await reloadCollectionFromPg(collection).catch(() => {});
    notifyWorkers(collection);
  }
  return hasil;
}

export function getOrm() {
  return orm;
}

function notifyWorkers(collection) {
  if (pubClient?.isReady) {
    pubClient.publish('indopack:sync', JSON.stringify({ worker: WORKER_ID, collection })).catch(() => {});
  }
}

export async function pgCariRoleEmail(email) {
  const { rows } = await pool.query(
    "SELECT data->>'role' AS role FROM erp_records WHERE collection = 'users' AND lower(trim(data->>'email')) = $1 ORDER BY updated_at DESC, id LIMIT 1",
    [email],
  );
  return rows[0]?.role;
}

export function pgAll(collection) {
  const map = memoryCache.get(collection);
  return map ? Array.from(map.values()) : [];
}

export function pgGet(collection, id) {
  return memoryCache.get(collection)?.get(String(id)) ?? null;
}

export function pgUpsert(collection, id, item) {
  if (!memoryCache.has(collection)) memoryCache.set(collection, new Map());
  memoryCache.get(collection).set(String(id), item);
  pool.connect().then(async (client) => {
    try {
      await client.query('BEGIN');
      await client.query(
        'INSERT INTO erp_records (collection, id, data, updated_at) VALUES ($1,$2,$3::jsonb,NOW()) ON CONFLICT (collection, id) DO UPDATE SET data=excluded.data, updated_at=NOW()',
        [collection, String(id), JSON.stringify(item)]
      );
      await syncRelationalMirror(client, collection, String(id), item);
      await client.query('COMMIT');
      notifyWorkers(collection);
    } catch (err) {
      await client.query('ROLLBACK').catch(() => {});
      console.error('[PostgreSQL] Upsert error:', err.message);
    } finally {
      client.release();
    }
  });
  return item;
}

const MIRROR_TABLE_BY_COL = {
  products: 'erp_products',
  invoices: 'erp_invoices',
  workOrders: 'erp_work_orders',
  jurnal: 'erp_jurnal',
  gaji: 'erp_gaji',
};

export function pgDelete(collection, id) {
  memoryCache.get(collection)?.delete(String(id));
  const mirrorTable = MIRROR_TABLE_BY_COL[collection];
  pool.connect().then(async (client) => {
    try {
      await client.query('BEGIN');
      await client.query('DELETE FROM erp_records WHERE collection = $1 AND id = $2', [collection, String(id)]);
      if (mirrorTable) {
        await client.query(`DELETE FROM ${mirrorTable} WHERE id = $1`, [String(id)]);
      }
      await client.query('COMMIT');
      notifyWorkers(collection);
    } catch (err) {
      await client.query('ROLLBACK').catch(() => {});
      console.error('[PostgreSQL] Delete error:', err.message);
    } finally {
      client.release();
    }
  });
}

export function pgReplaceCollection(collection, items) {
  const list = Array.isArray(items) ? items : [];
  const nextMap = new Map();
  for (let i = 0; i < list.length; i++) {
    const item = list[i];
    const itemId = String(item.id || item.kodeBarang || `${collection}-${i + 1}`);
    nextMap.set(itemId, item);
  }
  memoryCache.set(collection, nextMap);

  const mirrorTable = MIRROR_TABLE_BY_COL[collection];
  pool.connect().then(async (client) => {
    try {
      await client.query('BEGIN');
      await client.query('DELETE FROM erp_records WHERE collection = $1', [collection]);
      if (mirrorTable) {
        await client.query(`DELETE FROM ${mirrorTable}`);
      }
      for (const [itemId, item] of nextMap.entries()) {
        await client.query(
          'INSERT INTO erp_records (collection, id, data, updated_at) VALUES ($1,$2,$3::jsonb,NOW())',
          [collection, itemId, JSON.stringify(item)]
        );
        await syncRelationalMirror(client, collection, itemId, item);
      }
      await client.query('COMMIT');
      notifyWorkers(collection);
    } catch (err) {
      await client.query('ROLLBACK').catch(() => {});
      console.error('[PostgreSQL] Replace error:', err.message);
    } finally {
      client.release();
    }
  });
  return list;
}

const JURNAL_LEDGER_LOCK = 24051927;

async function pgSeedCoaAccountsInternal(targetPool, accounts = COA_SEED) {
  if (!targetPool || !Array.isArray(accounts) || accounts.length === 0) return;
  const client = await targetPool.connect();
  try {
    await client.query('BEGIN');
    for (const acc of accounts) {
      await client.query(
        `INSERT INTO coa_accounts (code, name, account_type, normal_balance, is_active)
         VALUES ($1,$2,$3,$4,TRUE)
         ON CONFLICT (code) DO UPDATE SET name=excluded.name, account_type=excluded.account_type, normal_balance=excluded.normal_balance`,
        [acc.code, acc.name, acc.accountType, acc.normalBalance]
      );
      await client.query(
        `INSERT INTO erp_records (collection, id, data, updated_at)
         VALUES ('coaAccounts', $1, $2::jsonb, NOW())
         ON CONFLICT (collection, id) DO UPDATE SET data=excluded.data, updated_at=NOW()`,
        [acc.code, JSON.stringify({ id: acc.code, ...acc, isActive: true })]
      );
    }
    await client.query('COMMIT');
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {});
    console.warn('[PostgreSQL] Seed CoA warning:', err.message);
  } finally {
    client.release();
  }
}

export async function pgSeedCoaAccounts(accounts = COA_SEED) {
  if (!pgReady || !pool) return false;
  await pgSeedCoaAccountsInternal(pool, accounts);
  await reloadCollectionFromPg('coaAccounts').catch(() => {});
  notifyWorkers('coaAccounts');
  return true;
}

export async function pgPostJournalEntry(entry, lines, legacySummary = null) {
  if (!pgReady || !pool) return null;
  const ym = String(entry.tanggal || new Date().toISOString().slice(0, 10)).slice(0, 7).replace('-', '');
  const saved = await transaksiPg(async (client) => {
    await client.query('SELECT pg_advisory_xact_lock($1::bigint)', [JURNAL_LEDGER_LOCK]);
    let entryNumber = entry.entryNumber;
    if (!entryNumber) {
      const { rows: [cnt] } = await client.query(
        "SELECT COUNT(*)::int AS c FROM journal_entries WHERE entry_number LIKE $1",
        [`JE-${ym}-%`]
      );
      entryNumber = `JE-${ym}-${String((cnt?.c || 0) + 1).padStart(4, '0')}`;
    }
    const persistedEntry = { ...entry, entryNumber };

    await client.query(
      `INSERT INTO journal_entries (id, entry_number, tanggal, keterangan, ref_type, ref_id, status, reversal_of, reversed_by, created_by)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)`,
      [
        persistedEntry.id,
        persistedEntry.entryNumber,
        persistedEntry.tanggal,
        persistedEntry.keterangan,
        persistedEntry.refType || 'MANUAL',
        persistedEntry.refId || '',
        persistedEntry.status || 'POSTED',
        persistedEntry.reversalOf || '',
        persistedEntry.reversedBy || '',
        persistedEntry.createdBy || 'System',
      ]
    );
    await client.query(
      `INSERT INTO erp_records (collection, id, data, updated_at)
       VALUES ('journalEntries', $1, $2::jsonb, NOW())
       ON CONFLICT (collection, id) DO UPDATE SET data=excluded.data, updated_at=NOW()`,
      [persistedEntry.id, JSON.stringify(persistedEntry)]
    );

    for (const ln of lines) {
      await client.query(
        `INSERT INTO journal_lines (id, entry_id, line_no, account_code, account_name, debit, kredit, pesanan, memo)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)`,
        [
          ln.id,
          persistedEntry.id,
          ln.lineNo,
          ln.accountCode,
          ln.accountName,
          Number(ln.debit || 0),
          Number(ln.kredit || 0),
          ln.pesanan || '',
          ln.memo || '',
        ]
      );
      const lnRecord = { ...ln, entryId: persistedEntry.id, tanggal: persistedEntry.tanggal };
      await client.query(
        `INSERT INTO erp_records (collection, id, data, updated_at)
         VALUES ('journalLines', $1, $2::jsonb, NOW())
         ON CONFLICT (collection, id) DO UPDATE SET data=excluded.data, updated_at=NOW()`,
        [ln.id, JSON.stringify(lnRecord)]
      );
    }

    if (legacySummary) {
      await client.query(
        `INSERT INTO erp_records (collection, id, data, updated_at)
         VALUES ('jurnal', $1, $2::jsonb, NOW())
         ON CONFLICT (collection, id) DO UPDATE SET data=excluded.data, updated_at=NOW()`,
        [legacySummary.id, JSON.stringify(legacySummary)]
      );
      await syncRelationalMirror(client, 'jurnal', legacySummary.id, legacySummary);
    }

    return persistedEntry;
  });

  for (const col of ['journalEntries', 'journalLines', ...(legacySummary ? ['jurnal'] : [])]) {
    await reloadCollectionFromPg(col).catch(() => {});
    notifyWorkers(col);
  }
  return saved;
}

export async function pgMarkJournalReversed(originalEntryId, reversedById) {
  if (!pgReady || !pool) return null;
  await transaksiPg(async (client) => {
    await client.query(
      `UPDATE journal_entries SET status = 'REVERSED', reversed_by = $2 WHERE id = $1`,
      [originalEntryId, reversedById]
    );
    const { rows: [rec] } = await client.query(
      `SELECT data FROM erp_records WHERE collection = 'journalEntries' AND id = $1`,
      [originalEntryId]
    );
    if (rec?.data) {
      const updated = { ...rec.data, status: 'REVERSED', reversedBy: reversedById };
      await client.query(
        `UPDATE erp_records SET data = $2::jsonb, updated_at = NOW() WHERE collection = 'journalEntries' AND id = $1`,
        [originalEntryId, JSON.stringify(updated)]
      );
    }
  });
  await reloadCollectionFromPg('journalEntries').catch(() => {});
  notifyWorkers('journalEntries');
  return true;
}

const localLocks = new Map();
export async function pgWithAdvisoryLock(lockKey, asyncFn) {
  const numKey = typeof lockKey === 'number'
    ? Math.trunc(lockKey)
    : Array.from(String(lockKey || 'lock')).reduce((h, c) => ((h * 31 + c.charCodeAt(0)) | 0), 17) >>> 0;

  if (pgReady && pool) {
    return transaksiPg(async (client) => {
      await client.query('SELECT pg_advisory_xact_lock($1::bigint)', [numKey]);
      return await asyncFn(client);
    });
  }

  const prev = localLocks.get(numKey) || Promise.resolve();
  let release;
  const next = new Promise((r) => { release = r; });
  localLocks.set(numKey, prev.then(() => next));
  await prev;
  try {
    return await asyncFn(null);
  } finally {
    release();
    if (localLocks.get(numKey) === next) localLocks.delete(numKey);
  }
}

export async function pgInsertAgentAuditLog(entry = {}) {
  if (!pgReady || !pool) return false;
  const id = String(entry.id || `AGL-${Date.now()}`);
  const tools = Array.isArray(entry.toolsCalled) ? entry.toolsCalled : [];
  await pool.query(
    `INSERT INTO agent_audit_logs
       (id, user_id, role, zone, channel, tools_called, latency_ms, status, dlp_triggered, injection_blocked, detail, created_at)
     VALUES ($1,$2,$3,$4,$5,$6::jsonb,$7,$8,$9,$10,$11, COALESCE($12::timestamptz, NOW()))
     ON CONFLICT (id) DO NOTHING`,
    [
      id,
      String(entry.userId || 'system'),
      String(entry.role || 'admin'),
      String(entry.zone || 'zona_b'),
      String(entry.channel || 'web_admin'),
      JSON.stringify(tools),
      Math.max(0, Math.round(Number(entry.latencyMs) || 0)),
      String(entry.status || 'SUCCESS'),
      Boolean(entry.dlpTriggered),
      Boolean(entry.injectionBlocked),
      String(entry.detail || '').slice(0, 500),
      entry.createdAt || null,
    ]
  );
  return true;
}
