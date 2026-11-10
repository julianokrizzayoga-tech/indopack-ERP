// Pemeriksaan pengingat harian (Fase 11.10). Fungsi murni: data Firestore masuk, daftar pesan keluar.
// Samakan daftar email dengan isStaff()/isOwner() di firestore.rules dan operatorEmails di app Flutter.
const OWNER = ['andrisyah484@gmail.com', 'julianokrizzayoga@gmail.com', 'rafkazrul@gmail.com'];
const OPERATOR = ['indopacklestari56@gmail.com'];

/** "dd/MM/yyyy" atau "yyyy-MM-dd..." menjadi "yyyy-MM-dd"; selain itu "". */
function iso(t) {
  const s = String(t || '').trim();
  let m = s.match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (m) return `${m[1]}-${m[2]}-${m[3]}`;
  m = s.match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})/);
  if (m) return `${m[3]}-${m[2].padStart(2, '0')}-${m[1].padStart(2, '0')}`;
  return '';
}

function tambahHari(hari, n) {
  const d = new Date(`${hari}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}

function mundurHariKerja(hari, n = 1) {
  if (n <= 0) return hari;
  const d = new Date(`${hari}T00:00:00Z`);
  let sisa = n;
  for (let aman = 0; sisa > 0 && aman < 366; aman++) {
    d.setUTCDate(d.getUTCDate() - 1);
    const w = d.getUTCDay(); // 0 = Minggu, 6 = Sabtu
    if (w !== 0 && w !== 6) sisa--;
  }
  return d.toISOString().slice(0, 10);
}

/**
 * untuk: 'semua' (termasuk operator), 'kantor' (admin & owner), 'owner'.
 * d = { tasks, products, debts, invoices, payments, taskRefs, customers, kas } berupa array data dokumen.
 */
function susunPesan(d, hari) {
  const pesan = [];
  const tambah = (n, untuk, judul, isi, rute) => {
    if (n > 0) pesan.push({ n, untuk, judul, isi, rute });
  };

  const hariKirim = Number(d.hariKirim ?? d.profile?.hariKirim ?? 1);
  const batasTanggal = (t) => {
    const tgl = iso(t.deadlineTanggal);
    if (!tgl) return '';
    return mundurHariKerja(tgl, hariKirim);
  };

  const aktif = d.tasks.filter((t) => !['selesai', 'batal'].includes(String(t.status || '').toLowerCase()));
  tambah(aktif.filter((t) => batasTanggal(t) && batasTanggal(t) < hari).length, 'semua',
    'Produksi lewat deadline', 'tugas produksi lewat tanggal target', 'production');
  tambah(aktif.filter((t) => batasTanggal(t) === hari).length, 'semua',
    'Produksi hari ini', 'tugas produksi harus selesai hari ini', 'production');

  tambah(d.products.filter((p) => !p.isArchived && Number(p.stockQty || 0) < Number(p.reorderPoint ?? 1000)).length, 'kantor',
    'Stok tipis', 'barang di bawah batas reorder', 'stock');

  const belum = d.debts.filter((h) => h.status === 'Belum Lunas' && iso(h.jatuhTempo));
  // shortcut: nominal penuh, cicilan hutang tidak dikurangi; HP tetap menghitung sisa yang tepat.
  tambah(belum.filter((h) => h.tipe === 'HUTANG' && iso(h.jatuhTempo) <= tambahHari(hari, 2)).length, 'kantor',
    'Hutang jatuh tempo', 'hutang supplier jatuh tempo dalam 2 hari', 'hutang_piutang');
  const tglWib = (ms) => new Date(Number(ms) + 7 * 3600 * 1000).toISOString().slice(0, 10);
  const piutang = belum.filter((h) => h.tipe === 'PIUTANG' && iso(h.jatuhTempo) <= hari).length +
    d.invoices.filter((i) => i.dueDate && Number(i.remainingAmount || 0) > 0.5 &&
      String(i.statusPesanan || '').toLowerCase() !== 'batal' && tglWib(i.dueDate) <= hari).length;
  tambah(piutang, 'kantor', 'Piutang jatuh tempo', 'tagihan customer sudah jatuh tempo', 'umur_piutang');

  // Sama dengan Tahap.menungguDp di app: disetujui, belum dikirim, tanpa tugas produksi, tanpa pembayaran, bukan customer bebas DP.
  const adaBayar = new Set(d.payments.map((p) => p.invoiceId));
  const adaTugas = new Set(d.taskRefs.map((r) => r.invoiceId));
  const bebasDp = new Set(d.customers.filter((c) => c.bolehTanpaDp === true).map((c) => c.id));
  tambah(d.invoices.filter((i) => i.statusApproval === 'Disetujui' && !i.tanggalKirim &&
    !['batal', 'dikirim', 'selesai', 'lunas', 'siap kirim'].includes(String(i.statusPesanan || '').toLowerCase()) &&
    !adaBayar.has(i.id) && !adaTugas.has(i.id) && !bebasDp.has(i.customerId)).length, 'kantor',
  'Menunggu DP', 'pesanan disetujui, DP belum masuk', 'invoices');

  tambah(d.invoices.filter((i) => i.statusApproval === 'Menunggu Persetujuan').length +
    d.kas.filter((k) => k.statusApproval === 'Menunggu Persetujuan').length, 'owner',
  'Menunggu ACC', 'invoice/kas menunggu persetujuan Owner', 'approvals');
  return pesan;
}

/** Pesan yang boleh diterima email ini: operator hanya produksi, owner semua, admin selain ACC. staf = isi staf/daftar.emails. */
function pesanUntuk(email, pesan, staf = {}) {
  const e = String(email || '').toLowerCase();
  if (OPERATOR.includes(e) || staf[e] === 'OPERATOR') return pesan.filter((p) => p.untuk === 'semua');
  if (OWNER.includes(e)) return pesan;
  return pesan.filter((p) => p.untuk !== 'owner');
}

/** Satu notifikasi per HP: judul ringkas, isi satu baris per hal. */
function ringkas(pesan) {
  if (pesan.length === 0) return null;
  return {
    judul: pesan.length === 1 ? pesan[0].judul : `${pesan.length} hal perlu ditindak hari ini`,
    isi: pesan.map((p) => `${p.n} ${p.isi}`).join('\n'),
    rute: pesan[0].rute,
  };
}

module.exports = { iso, tambahHari, mundurHariKerja, susunPesan, pesanUntuk, ringkas, OWNER, OPERATOR };
