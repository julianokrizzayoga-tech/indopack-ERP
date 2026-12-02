import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';

/// Penyimpanan persisten Hermes (draft, dedup pesan webhook, dan antrean jadwal pickup VPS).
/// Menggunakan SQLite WAL + transaksi atomik agar tahan restart proses dan persaingan dua worker.
export class HermesStore {
  constructor(dbPath) {
    this.dbPath = dbPath;
    if (dbPath !== ':memory:') {
      fs.mkdirSync(path.dirname(dbPath), { recursive: true });
    }
    this.db = new DatabaseSync(dbPath);
    // Set busy_timeout FIRST so concurrent PM2 cluster workers never fail on WAL/DDL lock at startup
    this.db.exec('PRAGMA busy_timeout = 10000;');
    try {
      this.db.exec('PRAGMA journal_mode = WAL;');
    } catch (_) {
      // Another worker may already be switching journal_mode; safe to proceed once busy_timeout is active
    }
    this.db.exec(`
      CREATE TABLE IF NOT EXISTS hermes_messages (
        message_id TEXT PRIMARY KEY,
        phone TEXT NOT NULL,
        processed_at INTEGER NOT NULL
      );
      CREATE TABLE IF NOT EXISTS hermes_drafts (
        draft_id TEXT PRIMARY KEY,
        kode_konfirmasi TEXT NOT NULL,
        jenis TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        dibuat_oleh TEXT NOT NULL,
        role TEXT NOT NULL,
        expired_at INTEGER NOT NULL,
        status TEXT NOT NULL,
        hasil_json TEXT
      );
      CREATE TABLE IF NOT EXISTS hermes_pickup_jobs (
        booking_key TEXT PRIMARY KEY,
        draft_id TEXT NOT NULL,
        surat_jalan_id TEXT NOT NULL,
        kurir TEXT NOT NULL,
        layanan TEXT NOT NULL,
        batas_ongkir REAL NOT NULL,
        ongkir_aktual REAL NOT NULL,
        jadwal_ms INTEGER NOT NULL,
        mode_jadwal TEXT NOT NULL,
        status TEXT NOT NULL,
        disetujui_oleh TEXT NOT NULL,
        order_id TEXT,
        resi TEXT,
        last_error TEXT,
        updated_at INTEGER NOT NULL
      );
      CREATE TABLE IF NOT EXISTS hermes_sj_state (
        id TEXT PRIMARY KEY,
        order_id TEXT,
        resi TEXT,
        status TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      );
      CREATE TABLE IF NOT EXISTS hermes_audit_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at INTEGER NOT NULL,
        chat_id TEXT NOT NULL,
        phone TEXT,
        nama TEXT,
        role TEXT,
        action TEXT NOT NULL,
        detail TEXT,
        status TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS hermes_jadwal_tagih (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_id TEXT NOT NULL,
        customer TEXT NOT NULL,
        phone TEXT,
        nominal REAL NOT NULL,
        tanggal_tagih TEXT NOT NULL,
        jam TEXT DEFAULT '09:00',
        status TEXT DEFAULT 'MENUNGGU',
        template_id TEXT DEFAULT 'ingat_lunas',
        catatan TEXT,
        created_at INTEGER NOT NULL
      );
    `);
  }

  close() {
    this.db.close();
  }

  /// Klaim message_id secara atomik lintas restart & worker. Return true jika baru, false jika duplikat.
  klaimPesan(messageId, phone, nowMs = Date.now()) {
    const res = this.db
      .prepare('INSERT OR IGNORE INTO hermes_messages (message_id, phone, processed_at) VALUES (?, ?, ?)')
      .run(String(messageId), String(phone || ''), nowMs);
    return res.changes > 0;
  }

  simpanDraft(draf) {
    this.db
      .prepare(`
        INSERT OR REPLACE INTO hermes_drafts
        (draft_id, kode_konfirmasi, jenis, payload_json, dibuat_oleh, role, expired_at, status, hasil_json)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      `)
      .run(
        draf.draftId,
        draf.kodeKonfirmasi,
        draf.jenis,
        JSON.stringify(draf.payload ?? {}),
        draf.dibuatOleh,
        draf.role,
        draf.expiredAt,
        draf.status,
        draf.hasil ? JSON.stringify(draf.hasil) : null,
      );
  }

  bacaDraft(draftId) {
    const row = this.db.prepare('SELECT * FROM hermes_drafts WHERE draft_id = ?').get(String(draftId));
    if (!row) return null;
    return {
      draftId: row.draft_id,
      kodeKonfirmasi: row.kode_konfirmasi,
      jenis: row.jenis,
      payload: JSON.parse(row.payload_json),
      dibuatOleh: row.dibuat_oleh,
      role: row.role,
      expiredAt: row.expired_at,
      status: row.status,
      hasil: row.hasil_json ? JSON.parse(row.hasil_json) : null,
    };
  }

  /// Buat job pickup terjadwal secara idempoten (booking_key unik). Return { created, job }.
  buatJobPickup(job) {
    const res = this.db
      .prepare(`
        INSERT OR IGNORE INTO hermes_pickup_jobs
        (booking_key, draft_id, surat_jalan_id, kurir, layanan, batas_ongkir, ongkir_aktual, jadwal_ms, mode_jadwal, status, disetujui_oleh, order_id, resi, last_error, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      `)
      .run(
        job.bookingKey,
        job.draftId,
        job.suratJalanId,
        job.kurir,
        job.layanan,
        job.batasOngkir,
        job.ongkirAktual,
        job.jadwalMs,
        job.modeJadwal,
        job.status,
        job.disetujuiOleh,
        job.orderId ?? null,
        job.resi ?? null,
        job.lastError ?? null,
        job.updatedAt,
      );
    return { created: res.changes > 0, job: this.bacaJobPickup(job.bookingKey) };
  }

  bacaJobPickup(bookingKey) {
    const row = this.db.prepare('SELECT * FROM hermes_pickup_jobs WHERE booking_key = ?').get(String(bookingKey));
    return row ? this._mapJob(row) : null;
  }

  /// Ambil job yang sudah jatuh tempo (jadwal_ms <= nowMs) atau sedang BOOKING_IN_PROGRESS (pemulihan).
  ambilJobJatuhTempo(nowMs = Date.now()) {
    const rows = this.db
      .prepare(`
        SELECT * FROM hermes_pickup_jobs
        WHERE (status = 'SCHEDULED' AND jadwal_ms <= ?)
           OR status = 'BOOKING_IN_PROGRESS'
        ORDER BY jadwal_ms ASC, booking_key ASC
      `)
      .all(nowMs);
    return rows.map((r) => this._mapJob(r));
  }

  /// Klaim atomik SCHEDULED -> BOOKING_IN_PROGRESS agar dua worker tidak memesan ganda.
  klaimJobPickup(bookingKey, nowMs = Date.now()) {
    const res = this.db
      .prepare(`
        UPDATE hermes_pickup_jobs
        SET status = 'BOOKING_IN_PROGRESS', updated_at = ?
        WHERE booking_key = ? AND status = 'SCHEDULED'
      `)
      .run(nowMs, String(bookingKey));
    return res.changes > 0;
  }

  tandaiJobBooked(bookingKey, { orderId, resi, nowMs = Date.now() }) {
    this.db
      .prepare(`
        UPDATE hermes_pickup_jobs
        SET status = 'BOOKED', order_id = ?, resi = ?, last_error = NULL, updated_at = ?
        WHERE booking_key = ?
      `)
      .run(String(orderId), String(resi), nowMs, String(bookingKey));
    const job = this.bacaJobPickup(bookingKey);
    if (job) {
      this.db
        .prepare(`
          INSERT OR REPLACE INTO hermes_sj_state (id, order_id, resi, status, updated_at)
          VALUES (?, ?, ?, 'DIJADWALKAN', ?)
        `)
        .run(job.suratJalanId, String(orderId), String(resi), nowMs);
    }
    return job;
  }

  tandaiJobGagalSementara(bookingKey, errorMsg, nowMs = Date.now()) {
    this.db
      .prepare(`
        UPDATE hermes_pickup_jobs
        SET last_error = ?, updated_at = ?
        WHERE booking_key = ?
      `)
      .run(String(errorMsg || 'unknown'), nowMs, String(bookingKey));
  }

  bacaStateSuratJalan(suratJalanId) {
    const row = this.db.prepare('SELECT * FROM hermes_sj_state WHERE id = ?').get(String(suratJalanId));
    if (!row) return null;
    return {
      id: row.id,
      orderId: row.order_id,
      resi: row.resi,
      status: row.status,
      updatedAt: row.updated_at,
    };
  }

  _mapJob(row) {
    return {
      bookingKey: row.booking_key,
      draftId: row.draft_id,
      suratJalanId: row.surat_jalan_id,
      kurir: row.kurir,
      layanan: row.layanan,
      batasOngkir: row.batas_ongkir,
      ongkirAktual: row.ongkir_aktual,
      jadwalMs: row.jadwal_ms,
      modeJadwal: row.mode_jadwal,
      status: row.status,
      disetujuiOleh: row.disetujui_oleh,
      orderId: row.order_id,
      resi: row.resi,
      lastError: row.last_error,
      updatedAt: row.updated_at,
    };
  }

  catatAudit({ chatId, phone = '', nama = '', role = '', action, detail = '', status = 'ALLOWED' }) {
    try {
      this.db
        .prepare(`
          INSERT INTO hermes_audit_logs (created_at, chat_id, phone, nama, role, action, detail, status)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        `)
        .run(Date.now(), String(chatId), String(phone), String(nama), String(role), String(action), String(detail), String(status));
    } catch (e) {
      console.error('[HermesStore catatAudit Error]', e.message);
    }
  }

  ambilAuditTerakhir(limit = 10) {
    try {
      return this.db
        .prepare(`
          SELECT * FROM hermes_audit_logs
          ORDER BY id DESC
          LIMIT ?
        `)
        .all(limit);
    } catch (e) {
      console.error('[HermesStore ambilAuditTerakhir Error]', e.message);
      return [];
    }
  }

  simpanJadwalTagih({ invoiceId, customer, phone = '', nominal = 0, tanggalTagih, jam = '09:00', templateId = 'ingat_lunas', catatan = '' }) {
    try {
      const res = this.db
        .prepare(`
          INSERT INTO hermes_jadwal_tagih (invoice_id, customer, phone, nominal, tanggal_tagih, jam, status, template_id, catatan, created_at)
          VALUES (?, ?, ?, ?, ?, ?, 'MENUNGGU', ?, ?, ?)
        `)
        .run(String(invoiceId), String(customer), String(phone), Number(nominal), String(tanggalTagih), String(jam), String(templateId), String(catatan), Date.now());
      return res.lastInsertRowid;
    } catch (e) {
      console.error('[HermesStore simpanJadwalTagih Error]', e.message);
      return null;
    }
  }

  ambilSemuaJadwalTagih(status = 'MENUNGGU') {
    try {
      return this.db
        .prepare(`
          SELECT * FROM hermes_jadwal_tagih
          WHERE status = ?
          ORDER BY tanggal_tagih ASC, jam ASC
        `)
        .all(String(status));
    } catch (e) {
      console.error('[HermesStore ambilSemuaJadwalTagih Error]', e.message);
      return [];
    }
  }

  ambilJadwalTagihHariIni(tglStr) {
    try {
      return this.db
        .prepare(`
          SELECT * FROM hermes_jadwal_tagih
          WHERE tanggal_tagih <= ? AND status = 'MENUNGGU'
          ORDER BY tanggal_tagih ASC
        `)
        .all(String(tglStr));
    } catch (e) {
      console.error('[HermesStore ambilJadwalTagihHariIni Error]', e.message);
      return [];
    }
  }

  tandaiJadwalSelesai(id, status = 'TERKIRIM') {
    try {
      this.db
        .prepare(`
          UPDATE hermes_jadwal_tagih
          SET status = ?
          WHERE id = ?
        `)
        .run(String(status), Number(id));
      return true;
    } catch (e) {
      console.error('[HermesStore tandaiJadwalSelesai Error]', e.message);
      return false;
    }
  }
}
