export const REKENING_STAGING_BAWAAN = Object.freeze([
  Object.freeze({
    id: 'tunai_default',
    nama: 'Kas Tunai',
    tipe: 'SEMUA',
    jenis: 'TUNAI',
    nomorRekening: '',
    atasNama: 'PT IndoPack Lestari (Staging)',
    aktif: true,
    utama: false,
    kodeAkun: '1101 Kas Tunai',
    alias: ['Kas Tunai', 'Tunai', 'Cash', '1101 Kas Tunai'],
  }),
  Object.freeze({
    id: 'bca_default',
    nama: 'BCA Operasional',
    tipe: 'SEMUA',
    jenis: 'BANK',
    nomorRekening: '000-001-0001',
    atasNama: 'PT IndoPack Lestari (Staging)',
    aktif: true,
    utama: true,
    kodeAkun: '1102 Bank BCA',
    alias: ['BCA', 'BCA Operasional', 'BCA Andriansyah', '1102 Bank BCA'],
  }),
  Object.freeze({
    id: 'mandiri_default',
    nama: 'Mandiri Bisnis',
    tipe: 'SEMUA',
    jenis: 'BANK',
    nomorRekening: '000-002-0002',
    atasNama: 'PT IndoPack Lestari (Staging)',
    aktif: true,
    utama: false,
    kodeAkun: '1103 Mandiri Saving',
    alias: ['Mandiri', 'Mandiri Bisnis', 'Mandiri Saving', 'Mandiri Yudha', '1103 Mandiri Saving'],
  }),
  Object.freeze({
    id: 'gmei_default',
    nama: 'BNI GMEI',
    tipe: 'SEMUA',
    jenis: 'BANK',
    nomorRekening: '000-003-0003',
    atasNama: 'PT IndoPack Lestari (Staging)',
    aktif: true,
    utama: false,
    kodeAkun: '1104 BNI GMEI',
    alias: ['BNI', 'BNI GMEI', 'GMEI', '1104 BNI GMEI'],
  }),
  Object.freeze({
    id: 'cimb_staging',
    nama: 'CIMB Operasional',
    tipe: 'SEMUA',
    jenis: 'BANK',
    nomorRekening: '000-004-0004',
    atasNama: 'PT IndoPack Lestari (Staging)',
    aktif: true,
    utama: false,
    kodeAkun: 'Bank: CIMB Operasional',
    alias: ['CIMB', 'CIMB Operasional', 'CIMB Niaga'],
  }),
  Object.freeze({
    id: 'qris_default',
    nama: 'QRIS',
    tipe: 'MASUK',
    jenis: 'QRIS',
    nomorRekening: '',
    atasNama: 'PT IndoPack Lestari (Staging)',
    aktif: true,
    utama: false,
    kodeAkun: '1102 Bank BCA',
    alias: ['QRIS'],
  }),
]);

const ID_TIMESTAMP_RE = /^(PM-)?\d{10,}$/i;

function norm(v) {
  return String(v ?? '').trim().toLowerCase();
}

function slug(v) {
  return String(v ?? '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '');
}

function gabungAlias(...sumber) {
  const seen = new Set();
  const hasil = [];
  for (const daftar of sumber) {
    for (const item of daftar ?? []) {
      const bersih = String(item ?? '').trim();
      const kunci = bersih.toLowerCase();
      if (!bersih || seen.has(kunci)) continue;
      seen.add(kunci);
      hasil.push(bersih);
    }
  }
  return hasil;
}

export function isIdSementara(id) {
  const s = String(id ?? '').trim();
  return !s || ID_TIMESTAMP_RE.test(s);
}

export function idRekeningStabil(raw = {}) {
  const idAsli = String(raw.id ?? '').trim();
  if (!isIdSementara(idAsli)) return idAsli;

  const nama = String(raw.nama ?? '').trim();
  const jenis = String(raw.jenis ?? 'BANK').trim().toUpperCase() || 'BANK';
  const nomorRekening = String(raw.nomorRekening ?? '').trim();

  if (!nomorRekening && nama) {
    const kunciNama = norm(nama);
    for (const def of REKENING_STAGING_BAWAAN) {
      if (norm(def.id) === kunciNama || norm(def.nama) === kunciNama || def.alias.some((a) => norm(a) === kunciNama)) {
        return def.id;
      }
    }
  }

  const basis = nomorRekening ? `${jenis}_${nomorRekening}` : `${jenis}_${nama}`;
  const s = slug(basis);
  if (!s) throw Object.assign(new Error('Nama atau nomor rekening wajib diisi.'), { status: 400 });
  return `rek_${s}`;
}

export function cocokRekening(record, namaAtauId) {
  const q = norm(namaAtauId);
  if (!q || !record) return false;
  if (norm(record.id) === q || norm(record.nama) === q || norm(record.kodeAkun) === q) return true;
  if (record.nomorRekening && norm(record.nomorRekening) === q) return true;
  return Array.isArray(record.alias) && record.alias.some((a) => norm(a) === q);
}

export function normalisasiRekeningStaging(input = {}, lama = null) {
  const nama = String(input.nama ?? lama?.nama ?? '').trim();
  if (!nama) throw Object.assign(new Error('Nama rekening wajib diisi.'), { status: 400 });
  const jenis = String(input.jenis ?? lama?.jenis ?? 'BANK').trim().toUpperCase() || 'BANK';
  const tipe = String(input.tipe ?? lama?.tipe ?? 'SEMUA').trim().toUpperCase() || 'SEMUA';
  const nomorRekening = String(input.nomorRekening ?? lama?.nomorRekening ?? '').trim();
  const atasNama = String(input.atasNama ?? lama?.atasNama ?? '').trim();
  const aktif = typeof input.aktif === 'boolean' ? input.aktif : (lama?.aktif ?? true);
  const utama = typeof input.utama === 'boolean' ? input.utama : (lama?.utama ?? false);

  const id = lama?.id ?? idRekeningStabil({ id: input.id, nama, jenis, nomorRekening });
  const kodeAkun = String(
    lama?.kodeAkun ??
    input.kodeAkun ??
    (id === 'bca_default'
      ? '1102 Bank BCA'
      : id === 'tunai_default'
        ? '1101 Kas Tunai'
        : id === 'mandiri_default'
          ? '1103 Mandiri Saving'
          : id === 'gmei_default'
            ? '1104 BNI GMEI'
            : `Bank: ${nama}`),
  ).trim();

  const alias = gabungAlias(
    lama?.alias,
    lama?.nama ? [lama.nama] : [],
    Array.isArray(input.alias) ? input.alias : [],
    [nama],
  );

  return {
    id,
    nama,
    tipe,
    jenis,
    nomorRekening,
    atasNama,
    aktif,
    utama,
    kodeAkun,
    alias,
  };
}

export function urutkanRekeningStaging(daftar) {
  const urutanBawaan = new Map(REKENING_STAGING_BAWAAN.map((item, idx) => [item.id, idx]));
  return [...daftar].sort((a, b) => {
    const ia = urutanBawaan.has(a.id) ? urutanBawaan.get(a.id) : 999;
    const ib = urutanBawaan.has(b.id) ? urutanBawaan.get(b.id) : 999;
    if (ia !== ib) return ia - ib;
    return String(a.id).localeCompare(String(b.id));
  });
}
