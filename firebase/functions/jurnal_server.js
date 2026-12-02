// Logika pembuatan & posting jurnal otomatis di sisi server (I10 / P3-10).
// Menyamakan kode akun dan aturan double-entry dengan lib/core/akuntansi.dart.

const AKUN = Object.freeze({
  KAS: '1100',
  PIUTANG_USAHA: '1200',
  PIUTANG_LAIN: '1210',
  PERSEDIAAN: '1300',
  ASET_TETAP: '1400',
  UTANG_USAHA: '2100',
  PEMBELIAN_BELUM_DITAGIH: '2150',
  KREDIT_CUSTOMER: '2200',
  PPN_KELUARAN: '2300',
  MODAL_DISETOR: '3100',
  PRIVE: '3200',
  EKUITAS_SALDO_AWAL: '3300',
  PENJUALAN: '4100',
  PENDAPATAN_LAIN: '4200',
  HPP: '5100',
  ONGKIR_KIRIM: '6100',
  BIAYA_OPERASIONAL: '6300',
});

const STATUS_BELUM_SAH = new Set([
  'Menunggu Persetujuan',
  'Ditolak',
  'PENDING',
  'REJECTED',
  'Draft',
]);

const BATAS_ASET = 500000;

function bulatRupiah(nilai) {
  const n = Number(nilai || 0);
  return Number.isFinite(n) ? Math.round(n) : 0;
}

function normalTanggal(raw) {
  const s = String(raw || '').trim();
  const iso = s.match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (iso) return iso[0];
  const dmy = s.match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})/);
  if (dmy) {
    return `${dmy[3]}-${dmy[2].padStart(2, '0')}-${dmy[1].padStart(2, '0')}`;
  }
  return s;
}

function validasiJurnalSeimbang(baris) {
  if (!Array.isArray(baris) || baris.length === 0) {
    throw new Error('Jurnal tidak boleh kosong');
  }
  let totalDebit = 0;
  let totalKredit = 0;
  for (const b of baris) {
    totalDebit += Number(b.debit || 0);
    totalKredit += Number(b.kredit || 0);
  }
  if (Math.abs(totalDebit - totalKredit) > 0.01) {
    throw new Error(
      `Jurnal tidak seimbang: debit=${totalDebit}, kredit=${totalKredit}`,
    );
  }
  return true;
}

function buatJurnalDua(kunci, tanggal, referensi, keterangan, akunDebit, akunKredit, nominal, pesanan = null) {
  const nilai = bulatRupiah(nominal);
  if (nilai <= 0) return null;
  const baris = [
    { akun: akunDebit, debit: nilai, kredit: 0, pesanan },
    { akun: akunKredit, debit: 0, kredit: nilai, pesanan },
  ];
  validasiJurnalSeimbang(baris);
  return {
    id: `SRV-${kunci}`,
    kunci,
    tanggal: normalTanggal(tanggal),
    referensi: referensi || kunci,
    keterangan: String(keterangan || '').slice(0, 160),
    baris,
  };
}

function buatJurnalInvoiceServer(invoiceId, inv, items = []) {
  // Invoice impor diposting sebagai saldo pembukaan oleh ledger Indopack.
  if (invoiceId.startsWith('IMP-INV-')) return [];
  if (!inv || inv.statusApproval !== 'Disetujui') return [];
  if (String(inv.statusPesanan || '').toLowerCase() === 'batal') return [];
  if (!inv.tanggalKirim) return [];

  const tanggal = normalTanggal(inv.tanggalKirim);
  const nomor = inv.nomorInvoice || invoiceId;
  const totalAkhir = bulatRupiah(inv.totalAkhir);
  const ppnNominal = Math.min(totalAkhir, Math.max(0, bulatRupiah(inv.ppnNominal)));
  const out = [];

  if (totalAkhir > 0) {
    const dpp = totalAkhir - ppnNominal;
    const baris = [
      { akun: AKUN.PIUTANG_USAHA, debit: totalAkhir, kredit: 0, pesanan: invoiceId },
      { akun: AKUN.PENJUALAN, debit: 0, kredit: dpp, pesanan: invoiceId },
    ];
    if (ppnNominal > 0) {
      baris.push({ akun: AKUN.PPN_KELUARAN, debit: 0, kredit: ppnNominal, pesanan: invoiceId });
    }
    validasiJurnalSeimbang(baris);
    out.push({
      id: `SRV-INV-${invoiceId}`,
      kunci: `INV-${invoiceId}`,
      tanggal,
      referensi: nomor,
      keterangan: `Penjualan ${nomor}`,
      baris,
    });
  }

  let hppTotal = 0;
  for (const it of items) {
    const qty = Number(it.qty || 0);
    const unit = Number(it.hppFifoPerPcs || it.modalCup || it.totalModalPerPcs || 0);
    if (qty > 0 && unit > 0) hppTotal += qty * unit;
  }
  const jHpp = buatJurnalDua(
    `HPP-${invoiceId}`,
    tanggal,
    nomor,
    `HPP ${nomor}`,
    AKUN.HPP,
    AKUN.PERSEDIAAN,
    hppTotal,
    invoiceId,
  );
  if (jHpp) out.push(jHpp);

  return out;
}

function akunLawanKasServer(tx) {
  const kat = String(tx.kategori || '');
  const masuk = tx.tipe === 'MASUK';
  if (tx.invoiceId) return AKUN.PIUTANG_USAHA;
  if (kat === 'Saldo Awal') return AKUN.EKUITAS_SALDO_AWAL;
  if (kat === 'Setoran Modal') return AKUN.MODAL_DISETOR;
  if (kat === 'Kasbon karyawan') return AKUN.PIUTANG_LAIN;
  if (kat === 'Setor PPN') return AKUN.PPN_KELUARAN;
  if (kat === 'Pengembalian Modal / Dividen' || kat === 'Pemakaian Owner') return AKUN.PRIVE;
  if (kat === 'Ongkir Pembelian' || kat === 'Pembelian Stok / Kulakan') {
    return AKUN.PEMBELIAN_BELUM_DITAGIH;
  }
  if (kat === 'Ongkir Pengiriman') return AKUN.ONGKIR_KIRIM;
  if (kat.toLowerCase().includes('aset')) {
    return Number(tx.nominal || 0) >= BATAS_ASET ? AKUN.ASET_TETAP : AKUN.BIAYA_OPERASIONAL;
  }
  if (kat.startsWith('Penjualan') || kat === 'Refund Penjualan') return AKUN.PENJUALAN;
  return masuk ? AKUN.PENDAPATAN_LAIN : AKUN.BIAYA_OPERASIONAL;
}

function buatJurnalKasServer(txId, tx) {
  if (!tx) return [];
  if (STATUS_BELUM_SAH.has(tx.statusApproval) || tx.kategori === 'Transfer Internal') {
    return [];
  }
  const nominal = bulatRupiah(tx.nominal);
  const potongKasbon = bulatRupiah(tx.potongKasbon);
  if (nominal <= 0 && potongKasbon <= 0) return [];

  const tanggal = normalTanggal(tx.tanggal);
  const ref = tx.referensiTransaksi || txId;
  const ket = `${tx.kategori || 'Kas'}: ${tx.keterangan || ''}`.slice(0, 160);
  const pesanan = tx.invoiceId || null;
  const masuk = tx.tipe === 'MASUK';

  if (tx.kategori === 'Gaji' && !masuk && potongKasbon > 0) {
    const totalBeban = nominal + potongKasbon;
    const baris = [
      { akun: AKUN.BIAYA_OPERASIONAL, debit: totalBeban, kredit: 0, pesanan },
      { akun: AKUN.PIUTANG_LAIN, debit: 0, kredit: potongKasbon, pesanan },
    ];
    if (nominal > 0) {
      baris.push({ akun: AKUN.KAS, debit: 0, kredit: nominal, pesanan });
    }
    validasiJurnalSeimbang(baris);
    return [{
      id: `SRV-KAS-${txId}`,
      kunci: `KAS-${txId}`,
      tanggal,
      referensi: ref,
      keterangan: ket,
      baris,
    }];
  }

  const lawan = akunLawanKasServer(tx);
  const j = masuk
    ? buatJurnalDua(`KAS-${txId}`, tanggal, ref, ket, AKUN.KAS, lawan, nominal, pesanan)
    : buatJurnalDua(`KAS-${txId}`, tanggal, ref, ket, lawan, AKUN.KAS, nominal, pesanan);
  return j ? [j] : [];
}

async function prosesJurnalDokumen(
  db,
  { rencana, tanggalKunci = null, pembuat = 'server:postingJurnalOtomatis' },
) {
  let created = 0;
  let skippedExisting = 0;
  let skippedClosedPeriod = 0;

  for (const r of rencana) {
    const tgl = normalTanggal(r.tanggal);
    if (tanggalKunci && tgl && tgl <= tanggalKunci) {
      skippedClosedPeriod++;
      continue;
    }
    validasiJurnalSeimbang(r.baris);

    const ref = db.collection('jurnal').doc(r.id);
    const snap = await ref.get();
    if (snap.exists) {
      skippedExisting++;
      continue;
    }

    await ref.create({
      id: r.id,
      kunci: r.kunci,
      versi: 1,
      tanggal: tgl,
      referensi: r.referensi,
      keterangan: r.keterangan,
      dibalikDari: null,
      sidikJari: `SRV:${r.baris.map((b) => `${b.akun}:${b.debit}:${b.kredit}`).join('|')}`,
      baris: r.baris,
      sumberServer: true,
      oleh: pembuat,
      createdAt: Date.now(),
    });
    created++;
  }

  return { created, skippedExisting, skippedClosedPeriod };
}

module.exports = {
  AKUN,
  bulatRupiah,
  normalTanggal,
  validasiJurnalSeimbang,
  buatJurnalInvoiceServer,
  buatJurnalKasServer,
  prosesJurnalDokumen,
};
