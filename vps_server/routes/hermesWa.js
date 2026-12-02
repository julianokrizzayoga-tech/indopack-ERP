import { createHmac, timingSafeEqual, randomBytes } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { Router } from 'express';
import { bacaKonfigurasiHermes, verifikasiStafDariNomor } from '../utils/hermesConfig.js';
import { HermesStore } from '../db/hermesStore.js';
import { prosesAntreanPickup } from '../utils/pickupWorker.js';
import { buatNineRouterClient } from '../utils/nineRouterClient.js';
import { analisisRfmCustomer } from '../utils/analisisBisnis.js';
import { stageErpExcelImport, commitErpExcelImport } from '../utils/erpExcelImporter.js';

let _lazyDbAll = null;

const __dirname = path.dirname(fileURLToPath(import.meta.url));

/// Verifikasi tanda tangan X-Hub-Signature-256 dari Meta Webhook (HMAC-SHA256 atas raw body).
export function verifikasiSignatureMeta(rawBody, signatureHeader, appSecret) {
  if (!appSecret || !signatureHeader || !String(signatureHeader).startsWith('sha256=')) {
    return false;
  }
  const expected = 'sha256=' + createHmac('sha256', appSecret).update(rawBody).digest('hex');
  const a = Buffer.from(expected);
  const b = Buffer.from(String(signatureHeader));
  return a.length === b.length && timingSafeEqual(a, b);
}

/// Service inti Hermes internal Indopack dengan penyimpanan persisten (HermesStore) & worker pickup independen.
export function buatLayananHermes({
  env = process.env,
  store = new HermesStore(':memory:'),
  sumberData = { products: [], repeatEstimates: [], purchaseOrders: [], suratJalan: [] },
  pemesanKurir = null,
  cekStatusProvider = async () => null,
  nineRouterClient = null,
  importDeps = {},
  unduhDokumenWa = null,
} = {}) {
  const cfg = bacaKonfigurasiHermes(env);

  function bacaLiveStaffMap() {
    if (env === process.env) {
      try {
        const envPath = process.env.ENV_FILE_PATH || '/var/www/indopack/admin/server/.env';
        if (fs.existsSync(envPath)) {
          const fc = fs.readFileSync(envPath, 'utf8');
          const m = fc.match(/^HERMES_STAFF_MAP_JSON=(.+)$/m);
          if (m) {
            const clean = m[1].trim().replace(/^['"](.*)['"]$/, '$1');
            process.env.HERMES_STAFF_MAP_JSON = clean;
            return JSON.parse(clean);
          }
        }
      } catch {}
      return bacaKonfigurasiHermes(process.env).staffMap;
    }
    return cfg.staffMap;
  }

  function cekStaf(nomorWa) {
    const staf = verifikasiStafDariNomor(nomorWa, bacaLiveStaffMap());
    if (!staf) {
      const err = new Error('Nomor WhatsApp tidak terdaftar pada allowlist staf Indopack.');
      err.status = 403;
      throw err;
    }
    return staf;
  }

  function jalankanToolBaca(nomorWa, tool, params = {}) {
    const staf = cekStaf(nomorWa);
    switch (tool) {
      case 'stok': {
        const tokens = String(params.query || '').toLowerCase().split(/\s+/).filter(Boolean);
        const items = (sumberData.products || [])
          .filter((p) => {
            if (tokens.length === 0) return true;
            const nama = p.nama || p.name || p.namaBarang || '';
            const sku = p.sku || p.kodeBarang || '';
            const extra = `${p.size || p.ukuran || ''} ${p.material || ''} ${p.category || p.kategori || ''}`;
            const hay = `${nama} ${sku} ${extra}`.toLowerCase();
            const hayCompact = hay.replace(/\s+/g, '');
            return tokens.every((tk) => hay.includes(tk) || hayCompact.includes(tk.replace(/\s+/g, '')));
          })
          .map((p) => {
            const fisik = Number(p.stokFisik ?? p.stock ?? p.stockQty ?? 0);
            const resv = Number(p.stokReservasi || 0);
            return {
              sku: p.sku || p.kodeBarang || p.id,
              nama: p.nama || p.name || p.namaBarang || '-',
              fisik,
              reservasi: resv,
              tersedia: fisik - resv,
            };
          });
        return { tool, role: staf.role, items };
      }
      case 'restock': {
        const items = (sumberData.products || [])
          .filter((p) => (p.stokFisik - (p.stokReservasi || 0)) < (p.minStok || 0))
          .map((p) => {
            const tersedia = p.stokFisik - (p.stokReservasi || 0);
            const kurang = Math.max(0, (p.minStok || 0) - tersedia);
            const isiDus = Number(p.isiPerDus || 1000);
            return {
              sku: p.sku,
              nama: p.nama,
              tersedia,
              minStok: p.minStok,
              kurangPcs: kurang,
              saranBeliDus: Math.ceil(kurang / isiDus),
              batasPesanHariIni: Boolean(p.batasPesanHariIni),
            };
          });
        return { tool, role: staf.role, items };
      }
      case 'ringkasan_pagi': {
        const nowIso = String(params.tanggal || new Date().toISOString().slice(0, 10));
        const kurangStok = (sumberData.products || [])
          .filter((p) => (p.stokFisik - (p.stokReservasi || 0)) < (p.minStok || 0))
          .map((p) => {
            const tersedia = p.stokFisik - (p.stokReservasi || 0);
            const kurangPcs = Math.max(0, (p.minStok || 0) - tersedia);
            const isiDus = Number(p.isiPerDus || 1000);
            const pesananTerkait = (sumberData.approvedOrders || []).filter((o) => o.sku === p.sku);
            const poTerkait = (sumberData.purchaseOrders || []).filter((po) => po.sku === p.sku);
            return {
              sku: p.sku,
              nama: p.nama,
              tersedia,
              minStok: p.minStok,
              kurangPcs,
              saranBeliDus: Math.ceil(kurangPcs / isiDus),
              batasPesanSupplier: p.batasPesanSupplier || nowIso,
              pesananTerkait,
              poTerkait,
            };
          });
        const poTerlambat = (sumberData.purchaseOrders || []).filter(
          (po) => po.estimasiTiba && po.estimasiTiba < nowIso && po.status !== 'Diterima',
        );
        const poTibaHariIni = (sumberData.purchaseOrders || []).filter(
          (po) => po.estimasiTiba === nowIso && po.status !== 'Diterima',
        );
        const pickupSiap = (sumberData.suratJalan || []).filter((sj) => sj.status === 'SIAP_KIRIM');
        return { tool, role: staf.role, tanggal: nowIso, kurangStok, poTerlambat, poTibaHariIni, pickupSiap };
      }
      case 'jelaskan_restock': {
        const q = String(params.query || '').toLowerCase();
        const produk = (sumberData.products || []).find(
          (p) => `${p.nama || ''} ${p.sku || ''}`.toLowerCase().includes(q),
        );
        if (!produk) return { tool, role: staf.role, found: false };
        const tersedia = produk.stokFisik - (produk.stokReservasi || 0);
        const kurangPcs = Math.max(0, (produk.minStok || 0) - tersedia);
        const isiDus = Number(produk.isiPerDus || 1000);
        return {
          tool,
          role: staf.role,
          found: true,
          sku: produk.sku,
          nama: produk.nama,
          tersedia,
          minStok: produk.minStok,
          kurangPcs,
          saranBeliDus: Math.ceil(kurangPcs / isiDus),
          pesananMendasari: (sumberData.approvedOrders || []).filter((o) => o.sku === produk.sku),
          poMendasari: (sumberData.purchaseOrders || []).filter((po) => po.sku === produk.sku),
        };
      }
      case 'repeat_order': {
        const cust = String(params.customer || '').toLowerCase();
        const items = (sumberData.repeatEstimates || [])
          .filter((r) => !cust || String(r.customer || '').toLowerCase().includes(cust))
          .map((r) => {
            const jeda = Array.isArray(r.riwayatJedaHari) ? [...r.riwayatJedaHari].sort((a, b) => a - b) : [];
            const medianJeda = jeda.length
              ? jeda[Math.floor(jeda.length / 2)]
              : Number(r.intervalHari || 0);
            const jumlahRiwayat = jeda.length || Number(r.jumlahRiwayat || 1);
            const rentang = jeda.length ? `${jeda[0]}–${jeda[jeda.length - 1]} hari` : `${medianJeda} hari`;
            const konsisten = jumlahRiwayat >= 3 && (!jeda.length || (jeda[jeda.length - 1] - jeda[0]) <= 14);
            return {
              ...r,
              label: 'perkiraan',
              medianJedaHari: medianJeda,
              rentangJeda: rentang,
              jumlahRiwayat,
              kategoriPola: konsisten ? 'KONSISTEN' : 'DATA_TIPIS',
              drafPesanAdmin: `Halo ${r.customer}, stok ${r.produk || 'kemasan'} biasanya repeat sekitar ${rentang}. Apakah minggu ini mau dijadwalkan cetak ulang?`,
            };
          });
        return {
          tool,
          role: staf.role,
          items,
          konsisten: items.filter((i) => i.kategoriPola === 'KONSISTEN'),
          dataTipis: items.filter((i) => i.kategoriPola === 'DATA_TIPIS'),
        };
      }
      case 'piutang_jatuh_tempo': {
        const nowIso = String(params.tanggal || new Date().toISOString().slice(0, 10));
        const batasHari = Number(params.dalamHari ?? 3);
        const nowMs = Date.parse(nowIso);
        const items = (sumberData.invoices || [])
          .filter((inv) => Number(inv.sisaTagihan || 0) > 0 && inv.jatuhTempo)
          .map((inv) => {
            const diffHari = Math.round((Date.parse(inv.jatuhTempo) - nowMs) / 86400000);
            const waClean = String(inv.telepon || '').replace(/[^0-9]/g, '');
            const drafTeks = `Halo ${inv.customer}, mengingatkan invoice ${inv.nomorInvoice} sisa Rp ${Number(inv.sisaTagihan).toLocaleString('id-ID')} jatuh tempo ${inv.jatuhTempo}.`;
            return {
              nomorInvoice: inv.nomorInvoice,
              customer: inv.customer,
              sisaTagihan: inv.sisaTagihan,
              jatuhTempo: inv.jatuhTempo,
              hariTersisa: diffHari,
              statusTempo: diffHari < 0 ? 'LEWAT_JATUH_TEMPO' : diffHari === 0 ? 'HARI_INI' : 'SEGERA_JATUH_TEMPO',
              pdfLampiran: `TAGIHAN-${String(inv.nomorInvoice).replace(/[^A-Za-z0-9_-]/g, '-')}.pdf`,
              drafPesanPengingat: drafTeks,
              waLinkSiapKirim: waClean ? `https://wa.me/${waClean}?text=${encodeURIComponent(drafTeks)}` : null,
            };
          })
          .filter((x) => x.hariTersisa <= batasHari);
        return { tool, role: staf.role, tanggal: nowIso, items };
      }
      case 'hutang_jatuh_tempo': {
        const nowIso = String(params.tanggal || new Date().toISOString().slice(0, 10));
        const batasHari = Number(params.dalamHari ?? 3);
        const nowMs = Date.parse(nowIso);
        const items = (sumberData.hutangSupplier || [])
          .filter((h) => Number(h.sisa || 0) > 0 && h.jatuhTempo)
          .map((h) => {
            const diffHari = Math.round((Date.parse(h.jatuhTempo) - nowMs) / 86400000);
            return {
              id: h.id,
              supplier: h.supplier,
              nomorFaktur: h.nomorFaktur || h.nomorPo || '-',
              sisa: h.sisa,
              jatuhTempo: h.jatuhTempo,
              rekeningSupplier: h.rekeningSupplier || '-',
              hariTersisa: diffHari,
              statusTempo: diffHari < 0 ? 'LEWAT_JATUH_TEMPO' : diffHari === 0 ? 'HARI_INI' : 'SEGERA_JATUH_TEMPO',
            };
          })
          .filter((x) => x.hariTersisa <= batasHari);
        return { tool, role: staf.role, tanggal: nowIso, items };
      }
      case 'tracking_order': {
        const q = String(params.nomorInvoice || params.query || '').toLowerCase().trim();
        const sj = (sumberData.suratJalan || []).find(
          (s) =>
            String(s.nomorInvoice || '').toLowerCase().includes(q) ||
            String(s.nomorSuratJalan || '').toLowerCase().includes(q) ||
            String(s.customer || '').toLowerCase().includes(q),
        );
        if (!sj) return { tool, role: staf.role, found: false };
        const st = store.bacaStateSuratJalan(sj.id);
        const resi = st?.resi || sj.resi || null;
        const tracking = resi && sumberData.trackingByResi ? sumberData.trackingByResi[resi] || null : null;
        return {
          tool,
          role: staf.role,
          found: true,
          nomorInvoice: sj.nomorInvoice || '-',
          nomorSuratJalan: sj.nomorSuratJalan,
          customer: sj.customer,
          statusPengiriman: tracking?.status || st?.status || sj.status,
          resi,
          posisiTerakhir: tracking?.posisiTerakhir || 'Belum ada update kurir',
          eta: tracking?.eta || null,
        };
      }
      case 'daftar_dalam_perjalanan': {
        const items = (sumberData.suratJalan || [])
          .map((sj) => {
            const st = store.bacaStateSuratJalan(sj.id);
            const status = st?.status || sj.status;
            const resi = st?.resi || sj.resi || null;
            const tracking = resi && sumberData.trackingByResi ? sumberData.trackingByResi[resi] || null : null;
            return {
              nomorInvoice: sj.nomorInvoice || '-',
              nomorSuratJalan: sj.nomorSuratJalan,
              customer: sj.customer,
              status,
              resi,
              posisiTerakhir: tracking?.posisiTerakhir || '-',
            };
          })
          .filter((x) => ['DIKIRIM', 'DALAM_PERJALANAN', 'DIJADWALKAN'].includes(String(x.status || '').toUpperCase()));
        return { tool, role: staf.role, items };
      }
      case 'triage_mutasi_bank': {
        const rows = Array.isArray(params.rows) ? params.rows : [];
        const invoices = sumberData.invoices || [];
        const items = rows.map((r, idx) => {
          const nom = Number(r.nominal || 0);
          const masuk = String(r.arah || '').toUpperCase() === 'MASUK';
          const ket = String(r.keterangan || '').trim();
          const ketUpper = ket.toUpperCase();
          let saranKategori = masuk ? 'Pemasukan Usaha' : 'Biaya Operasional';
          let cocokInvoice = null;
          if (masuk) {
            const inv = invoices.find((i) => Number(i.sisaTagihan) === nom);
            if (inv) {
              saranKategori = 'Pelunasan Invoice';
              cocokInvoice = inv.nomorInvoice;
            }
          } else if (ketUpper.includes('LALAMOVE') || ketUpper.includes('ONGKIR') || ketUpper.includes('BENSIN')) {
            saranKategori = 'Ongkir & Kurir';
          } else if (ketUpper.includes('GAJI') || ketUpper.includes('SABLON')) {
            saranKategori = 'Gaji & Jasa Sablon';
          } else if (ketUpper.includes('PLASTIK') || ketUpper.includes('BAHAN')) {
            saranKategori = 'Pembelian Bahan / Supplier';
          }
          return {
            nomor: idx + 1,
            tanggal: r.tanggal,
            arah: masuk ? 'MASUK' : 'KELUAR',
            nominal: nom,
            keterangan: ket,
            saranKategori,
            cocokInvoice,
            pertanyaanAdmin: `#${idx + 1} (${masuk ? '+' : '-'}Rp ${nom.toLocaleString('id-ID')} · ${ket}) -> saran: ${saranKategori}${cocokInvoice ? ` [${cocokInvoice}]` : ''}. Benar atau ganti kategori?`,
          };
        });
        return { tool, role: staf.role, butuhKonfirmasiAdmin: true, items };
      }
      case 'po':
        return { tool, role: staf.role, items: sumberData.purchaseOrders || [] };
      case 'surat_jalan':
        return {
          tool,
          role: staf.role,
          items: (sumberData.suratJalan || []).map((sj) => {
            const st = store.bacaStateSuratJalan(sj.id);
            return st ? { ...sj, orderId: st.orderId, resi: st.resi, status: st.status } : sj;
          }),
        };
      case 'cari_invoice': {
        const q = String(params.query || '').toLowerCase().trim();
        const nom = Number(params.nominal || 0);
        const statusReq = String(params.status || '').toUpperCase().trim();
        const invoices = (sumberData.invoices || []).filter((inv) => {
          if (q) {
            const hay = `${inv.nomorInvoice || ''} ${inv.customer || ''} ${inv.telepon || ''}`.toLowerCase();
            if (!hay.includes(q)) return false;
          }
          if (nom > 0) {
            const sisa = Number(inv.sisaTagihan || 0);
            const total = Number(inv.total || 0);
            if (sisa !== nom && total !== nom && Math.abs(sisa - nom) > 1000) return false;
          }
          if (statusReq) {
            if (statusReq === 'DP' && Number(inv.sisaTagihan) === 0) return false;
            if (statusReq === 'LUNAS' && Number(inv.sisaTagihan) > 0) return false;
          }
          return true;
        });
        return {
          tool,
          role: staf.role,
          totalDitemukan: invoices.length,
          items: invoices.map((inv) => ({
            nomorInvoice: inv.nomorInvoice,
            customer: inv.customer,
            telepon: inv.telepon,
            total: Number(inv.total || inv.sisaTagihan || 0),
            sisaTagihan: Number(inv.sisaTagihan || 0),
            jatuhTempo: inv.jatuhTempo || '-',
            status: Number(inv.sisaTagihan || 0) === 0 ? 'LUNAS' : (Number(inv.total || 0) > Number(inv.sisaTagihan || 0) ? 'DP_DITERIMA' : 'BELUM_BAYAR'),
            statusProduksi: inv.statusProduksi || 'SIAP_KIRIM',
          })),
        };
      }
      case 'verifikasi_transfer_bank': {
        const nom = Number(params.nominal || 0);
        const pengirim = String(params.pengirim || '').toLowerCase().trim();
        const ket = String(params.catatan || '').toLowerCase().trim();
        const invoices = sumberData.invoices || [];

        // 1. Cari exact match sisa tagihan (Pelunasan)
        const matchPelunasan = invoices.filter((i) => Number(i.sisaTagihan) === nom);
        // 2. Cari exact match DP 50%
        const matchDp = invoices.filter((i) => Math.abs(Math.round(Number(i.total || i.sisaTagihan * 2) * 0.5) - nom) <= 1000);
        // 3. Cari berdasarkan nama customer / pengirim
        const matchNama = pengirim || ket ? invoices.filter((i) => {
          const cName = String(i.customer || '').toLowerCase();
          return (pengirim && cName.includes(pengirim)) || (ket && cName.includes(ket));
        }) : [];

        const kandidat = [...new Set([...matchPelunasan, ...matchDp, ...matchNama])];
        return {
          tool,
          role: staf.role,
          nominalTransfer: nom,
          pengirim: params.pengirim || '-',
          catatan: params.catatan || '-',
          ditemukan: kandidat.length > 0,
          kandidatCocok: kandidat.map((inv) => {
            const sisa = Number(inv.sisaTagihan || 0);
            const total = Number(inv.total || sisa * 2 || 0);
            const isPelunasan = sisa === nom;
            const isDp = Math.abs(Math.round(total * 0.5) - nom) <= 1000;
            const cName = String(inv.customer || '').toLowerCase();
            const brandKeyword = cName.replace(/kopi|kedai|pt|cv|toko/gi, '').trim();
            const nameMatch = Boolean(
              (pengirim && (cName.includes(pengirim) || pengirim.includes(cName) || (brandKeyword && pengirim.includes(brandKeyword)))) ||
              (ket && (cName.includes(ket) || ket.includes(cName) || (brandKeyword && ket.includes(brandKeyword))))
            );
            return {
              nomorInvoice: inv.nomorInvoice,
              customer: inv.customer,
              totalOrder: total,
              sisaTagihan: sisa,
              tipeKecocokan: isPelunasan ? 'PELUNASAN_PAS' : (isDp ? 'DP_50_PERSEN' : 'NAMA_COCOK'),
              keyakinan: (isPelunasan || isDp) && nameMatch ? 'TINGGI' : (isPelunasan || isDp ? 'SEDANG' : 'RENDAH'),
              saranAksi: isPelunasan ? 'LUNASI_DAN_BUAT_SURAT_JALAN' : 'CATAT_DP_MULAI_SABLON',
            };
          }),
        };
      }
      case 'jadwal_kapasitas_sablon': {
        const qty = Number(params.qtyCup || 10000);
        const warna = Number(params.warna || 1);
        const kapasitasHarian = Math.round(6000 / Math.max(1, warna));
        const antreanPcs = (sumberData.approvedOrders || []).reduce((acc, o) => acc + Number(o.qty || 0), 0);
        const hariAntrean = Math.ceil(antreanPcs / kapasitasHarian);
        const hariOrderIni = Math.ceil(qty / kapasitasHarian);
        const totalHariKerja = hariAntrean + hariOrderIni;

        const targetSelesai = new Date();
        let tambahHari = 0;
        let hariDihitung = 0;
        while (hariDihitung < totalHariKerja) {
          tambahHari++;
          const d = new Date(targetSelesai.getTime() + tambahHari * 86400000);
          if (d.getDay() !== 0) hariDihitung++; // Minggu libur
        }
        targetSelesai.setTime(targetSelesai.getTime() + tambahHari * 86400000);

        return {
          tool,
          role: staf.role,
          pesananQty: qty,
          jumlahWarna: warna,
          kapasitasMesinHarian: kapasitasHarian,
          antreanSaatIniPcs: antreanPcs,
          estimasiHariAntrean: hariAntrean,
          estimasiHariProduksi: hariOrderIni,
          totalHariKerja,
          perkiraanSelesai: targetSelesai.toISOString().slice(0, 10),
          rekomendasi: `Kapasitas sablon ${kapasitasHarian.toLocaleString('id-ID')} cup/hari (${warna} warna). Dengan antrean saat ini, pesanan ${qty.toLocaleString('id-ID')} cup diperkirakan selesai tanggal ${targetSelesai.toLocaleDateString('id-ID', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' })}.`,
        };
      }
      case 'estimasi_kubikasi_kargo': {
        const qtyDus = Number(params.qtyDus || (params.qtyPcs ? Math.ceil(params.qtyPcs / 1000) : 10));
        const tujuan = String(params.tujuan || 'Pulau Jawa').trim();
        // 1 dus cup standard: 45 x 35 x 45 cm = 70.875 cm3
        // Pembagi kargo darat/laut standard = 4000
        const beratVolPerDus = Math.round((45 * 35 * 45) / 4000 * 10) / 10; // ~17.7 kg
        const totalBeratVolume = Math.round(qtyDus * beratVolPerDus);

        let tarifPerKg = 2500;
        const tujLower = tujuan.toLowerCase();
        if (tujLower.includes('sumatera') || tujLower.includes('lampung') || tujLower.includes('palembang') || tujLower.includes('medan')) {
          tarifPerKg = 4500;
        } else if (tujLower.includes('kalimantan') || tujLower.includes('sulawesi') || tujLower.includes('bali')) {
          tarifPerKg = 6500;
        } else if (tujLower.includes('papua') || tujLower.includes('maluku')) {
          tarifPerKg = 12000;
        }

        const estimasiOngkirTotal = totalBeratVolume * tarifPerKg;
        return {
          tool,
          role: staf.role,
          jumlahDus: qtyDus,
          dimensiDusCm: '45 x 35 x 45',
          beratVolumePerDusKg: beratVolPerDus,
          totalBeratVolumeKg: totalBeratVolume,
          tujuan,
          estimasiTarifPerKg: tarifPerKg,
          estimasiOngkirTotal,
          estimasiPerDus: Math.round(estimasiOngkirTotal / qtyDus),
          sifatOngkir: 'FREIGHT_COLLECT (Ditanggung customer, dibayar ke kurir kargo saat barang tiba)',
        };
      }
      case 'cek_margin_order': {
        const jual = Number(params.hargaJualPerPcs || 0);
        const jenis = String(params.jenisCup || '16oz PP').trim();
        const biayaCetak = Number(params.biayaCetakPcs || 60); // cetak + tinta + kalkir
        const hppCupPolos = 195; // harga beli standard cup polos 16oz PP
        const totalHpp = hppCupPolos + biayaCetak;
        const marginRp = jual - totalHpp;
        const marginPersen = jual > 0 ? Math.round((marginRp / jual) * 1000) / 10 : 0;
        return {
          tool,
          role: staf.role,
          hargaJualPerPcs: jual,
          jenisCup: jenis,
          hppCupPolos,
          biayaCetakDanTinta: biayaCetak,
          totalHppPerPcs: totalHpp,
          labaKotorPerPcsRp: marginRp,
          marginKotorPersen: marginPersen,
          statusMargin: marginPersen >= 20 ? 'SEHAT' : (marginPersen >= 12 ? 'TIPIS_WASPADA' : 'BAHAYA_TERLALU_RENDAH'),
          rekomendasi: marginPersen < 15 ? 'Harga jual terlalu dekat dengan HPP bahan + cetak. Sebaiknya naikkan minimal Rp 20-30/pcs.' : 'Margin keuntungan sehat dan aman.',
        };
      }
      case 'three_way_matching': {
        if (!['owner', 'admin', 'finance'].includes(staf.role)) {
          const err = new Error('3-Way Matching hanya diizinkan untuk Owner, Admin, atau Finance.');
          err.status = 403;
          throw err;
        }
        const q = String(params.query || params.nomorPo || '').toLowerCase().trim();
        const pos = (sumberData.purchaseOrders || []).filter((po) => !q || `${po.nomorPo || po.id || ''} ${po.supplier || ''}`.toLowerCase().includes(q));
        const receipts = sumberData.goodsReceipts || [];
        const bills = sumberData.vendorBills || sumberData.hutangSupplier || [];

        const hasilMatch = pos.map((po) => {
          const idPo = po.nomorPo || po.id;
          const gr = receipts.find((r) => r.nomorPo === idPo || r.poId === po.id);
          const bill = bills.find((b) => b.nomorPo === idPo || b.poId === po.id || b.supplier === po.supplier);
          const qtyPo = Number(po.qty || po.qtyPesan || 0);
          const qtyTerima = gr ? Number(gr.qtyBaik ?? gr.qtyTerima ?? qtyPo) : Number(po.qtyDiterima ?? qtyPo);
          const hargaPo = Number(po.totalHarga || po.total || 0);
          const hargaFaktur = bill ? Number(bill.totalFaktur ?? bill.total ?? bill.sisa ?? hargaPo) : hargaPo;
          const selisihQty = qtyTerima - qtyPo;
          const selisihHarga = hargaFaktur - hargaPo;
          const cocok = selisihQty === 0 && Math.abs(selisihHarga) <= 1000;
          return {
            nomorPo: idPo,
            supplier: po.supplier || '-',
            qtyPo,
            qtyDiterimaFisik: qtyTerima,
            totalPo: hargaPo,
            totalFakturSupplier: hargaFaktur,
            selisihQty,
            selisihNominal: selisihHarga,
            statusMatch: cocok ? 'COCOK_3_ARAH' : 'SELISIH_KUNCI_PEMBAYARAN',
            tindakan: cocok ? 'Aman dibayar sesuai jadwal tempo' : `Pembayaran DITAHAN! Selisih ${selisihQty !== 0 ? `${selisihQty} pcs` : ''} ${selisihHarga !== 0 ? `Rp ${selisihHarga.toLocaleString('id-ID')}` : ''}`.trim(),
          };
        });
        return {
          tool,
          role: staf.role,
          totalDiperiksa: hasilMatch.length,
          selisihDitemukan: hasilMatch.filter((h) => h.statusMatch !== 'COCOK_3_ARAH').length,
          items: hasilMatch,
        };
      }
      case 'customer_statement': {
        const custQ = String(params.customer || params.query || '').toLowerCase().trim();
        const invoices = (sumberData.invoices || []).filter((inv) => {
          if (!custQ) return true;
          return String(inv.customer || inv.customerName || inv.namaCustomer || '').toLowerCase().includes(custQ);
        });
        const namaCust = invoices[0]?.customer || invoices[0]?.customerName || params.customer || 'Semua Customer';
        const totalOrder = invoices.reduce((s, inv) => s + Number(inv.total || inv.totalTagihan || inv.totalAkhir || inv.sisaTagihan || 0), 0);
        const sisaTagihan = invoices.reduce((s, inv) => s + Number(inv.sisaTagihan ?? inv.sisaPiutang ?? inv.remainingAmount ?? 0), 0);
        const totalDibayar = Math.max(0, totalOrder - sisaTagihan);
        return {
          tool,
          role: staf.role,
          customer: namaCust,
          jumlahInvoice: invoices.length,
          totalOrder,
          totalDibayar,
          sisaPiutang: sisaTagihan,
          rincian: invoices.map((inv) => ({
            nomorInvoice: inv.nomorInvoice || inv.id,
            tanggal: String(inv.tanggal || '').slice(0, 10) || '-',
            total: Number(inv.total || inv.totalTagihan || inv.sisaTagihan || 0),
            sisa: Number(inv.sisaTagihan ?? inv.sisaPiutang ?? inv.remainingAmount ?? 0),
            jatuhTempo: inv.jatuhTempo || '-',
          })),
        };
      }
      case 'cek_umur_screen': {
        const q = String(params.query || params.customer || '').toLowerCase().trim();
        const limitScreen = 45000;
        const semuaScreen = Array.isArray(sumberData.screenUsage) && sumberData.screenUsage.length > 0
          ? sumberData.screenUsage
          : (() => {
              // Hitung akumulasi dari workOrders / productionTasks / invoices
              const perDesain = new Map();
              for (const wo of (sumberData.workOrders || sumberData.productionTasks || sumberData.rekapSablon || [])) {
                const key = wo.desain || wo.customer || wo.namaCustomer || wo.skuHasil || 'Master Screen Umum';
                const prev = perDesain.get(key) || { desain: key, customer: wo.customer || key, totalCetakPcs: 0, orderCount: 0 };
                prev.totalCetakPcs += Number(wo.qtyJadi || wo.qtyRencana || wo.qty || 0);
                prev.orderCount += 1;
                perDesain.set(key, prev);
              }
              return [...perDesain.values()];
            })();

        const filtered = semuaScreen.filter((s) => !q || `${s.desain || ''} ${s.customer || ''}`.toLowerCase().includes(q));
        const items = filtered.map((s) => {
          const tot = Number(s.totalCetakPcs || 0);
          const pct = Math.round((tot / limitScreen) * 100);
          const perluAfdruk = tot >= limitScreen;
          return {
            desain: s.desain || s.customer,
            customer: s.customer || '-',
            totalCetakPcs: tot,
            batasUmurPcs: limitScreen,
            persentasePakai: pct,
            statusScreen: perluAfdruk ? 'PERLU_AFDRUK_ULANG' : (pct >= 80 ? 'MENDekati_BATAS' : 'AMAN').replace('MENDekati', 'MENDEKATI'),
            rekomendasi: perluAfdruk
              ? `Master screen sudah mencetak ${tot.toLocaleString('id-ID')} cup (≥45.000). Afdruk ulang film sebelum naik produksi berikutnya agar tidak berbayang/afkir.`
              : `Kondisi screen masih baik (${pct}% umur pakai).`,
          };
        });
        return { tool, role: staf.role, batasMaksPcs: limitScreen, items };
      }
      case 'cek_limit_kredit': {
        const q = String(params.customer || params.query || '').toLowerCase().trim();
        const orderBaru = Number(params.nominalOrderBaru || 0);
        const acuanMs = Date.parse(params.tanggal || new Date().toISOString().slice(0, 10));
        const custList = (sumberData.customers || []).filter((c) => !q || `${c.namaCustomer || c.nama || c.namaBisnis || ''}`.toLowerCase().includes(q));
        const invoices = sumberData.invoices || [];

        const items = (custList.length ? custList : (q ? [{ id: q, namaCustomer: params.customer || q, batasKredit: 10000000 }] : [])).map((c) => {
          const nama = c.namaBisnis || c.namaCustomer || c.nama || '-';
          const invCust = invoices.filter((i) => String(i.customer || i.customerName || '').toLowerCase().includes(nama.toLowerCase()));
          const piutangAktif = invCust.reduce((s, i) => s + Number(i.sisaTagihan ?? i.sisaPiutang ?? 0), 0);
          const overdue30 = invCust.filter((i) => Number(i.sisaTagihan ?? i.sisaPiutang ?? 0) > 0 && i.jatuhTempo && Math.floor((acuanMs - Date.parse(i.jatuhTempo)) / 86400000) > 30);
          const batas = Number(c.batasKredit ?? c.limitKredit ?? 15000000);
          const overLimit = (piutangAktif + orderBaru) > batas;
          const hold = overLimit || overdue30.length > 0;
          return {
            customer: nama,
            piutangAktif,
            orderBaruDiajukan: orderBaru,
            batasKredit: batas,
            jumlahOverdueLebih30Hari: overdue30.length,
            statusKredit: hold ? 'HOLD_BUTUH_OVERRIDE_OWNER' : 'IZINKAN_ORDER',
            alasan: overdue30.length > 0
              ? `Memiliki ${overdue30.length} invoice overdue > 30 hari.`
              : (overLimit ? `Total piutang (${(piutangAktif + orderBaru).toLocaleString('id-ID')}) melebihi limit (${batas.toLocaleString('id-ID')}).` : 'Piutang dalam batas aman.'),
          };
        });
        return { tool, role: staf.role, items };
      }
      case 'audit_prapenutupan': {
        if (!['owner', 'admin', 'finance'].includes(staf.role)) {
          const err = new Error('Pre-Close Period Audit hanya untuk Owner, Admin, atau Finance.');
          err.status = 403;
          throw err;
        }
        const suratJalan = sumberData.suratJalan || [];
        const invoices = sumberData.invoices || [];
        const products = sumberData.products || [];
        const kasbon = sumberData.kasbon || [];

        const sjBelumDitagih = suratJalan.filter((s) => ['DITERIMA', 'TERKIRIM'].includes(String(s.status || '').toUpperCase()) && !invoices.some((i) => i.nomorInvoice === s.nomorInvoice || i.id === s.invoiceId));
        const stokNegatif = products.filter((p) => Number(p.stokFisik ?? p.stock ?? p.stockQty ?? 0) < 0);
        const kasbonBelumLunas = kasbon.filter((k) => String(k.status || '').toLowerCase() !== 'lunas');
        const piutangMenggantung = invoices.filter((i) => Number(i.sisaTagihan ?? i.sisaPiutang ?? 0) > 0);
        const mutasiPending = store.ambilDaftarDraftMenunggu ? store.ambilDaftarDraftMenunggu().length : 0;

        const checklist = [
          { poin: 'Surat Jalan Diterima Belum Ditagih', jumlah: sjBelumDitagih.length, status: sjBelumDitagih.length === 0 ? 'OK' : 'PERLU_CEK' },
          { poin: 'SKU Bersaldo Stok Negatif', jumlah: stokNegatif.length, status: stokNegatif.length === 0 ? 'OK' : 'PERLU_OPNAME' },
          { poin: 'Kasbon Karyawan Belum Potong Gaji', jumlah: kasbonBelumLunas.length, status: kasbonBelumLunas.length === 0 ? 'OK' : 'PERHATIAN' },
          { poin: 'Draf AI Menunggu Persetujuan', jumlah: mutasiPending, status: mutasiPending === 0 ? 'OK' : 'PENDING_APPROVAL' },
          { poin: 'Invoice Piutang Berjalan', jumlah: piutangMenggantung.length, status: 'INFO' },
        ];
        const siapTutupBuku = sjBelumDitagih.length === 0 && stokNegatif.length === 0 && mutasiPending === 0;
        return {
          tool,
          role: staf.role,
          siapTutupBuku,
          statusKeseluruhan: siapTutupBuku ? 'SIAP_KUNCI_PERIODE' : 'ADA_TEMUAN_SEBELUM_TUTUP_BUKU',
          checklist,
        };
      }
      case 'analisis_rfm_customer': {
        if (!['owner', 'admin', 'finance'].includes(staf.role)) {
          const err = new Error('Analisa RFM Customer hanya untuk Owner, Admin, atau Finance.');
          err.status = 403;
          throw err;
        }
        const rfm = analisisRfmCustomer(sumberData.invoices || [], params.tanggal);
        const filterSeg = String(params.filterSegmen || '').trim().toUpperCase();
        const items = filterSeg
          ? rfm.customers.filter((c) => c.segmen === filterSeg)
          : rfm.customers;
        return {
          tool,
          role: staf.role,
          tanggalAcuan: rfm.tanggalAcuan,
          totalCustomer: rfm.totalCustomer,
          ringkasanSegmen: rfm.ringkasanSegmen,
          items,
        };
      }
      default: {
        const err = new Error(`Tool baca tidak dikenal: ${tool}`);
        err.status = 400;
        throw err;
      }
    }
  }

  const lastExcelDraftByPhone = new Map();

  function buatDrafAksi(nomorWa, jenis, payload, { ttlMs = 15 * 60 * 1000, nowMs = Date.now() } = {}) {
    const staf = cekStaf(nomorWa);
    if (jenis === 'draft_invoice' && payload?.tanpaDp && !['owner', 'admin'].includes(staf.role)) {
      const err = new Error('Persetujuan tanpa DP hanya diizinkan untuk Owner atau Admin.');
      err.status = 403;
      throw err;
    }
    if (jenis === 'draft_excel_impor_erp' && !['owner', 'admin'].includes(staf.role)) {
      const err = new Error('Impor Excel ERP hanya diizinkan untuk Owner atau Admin.');
      err.status = 403;
      throw err;
    }
    if (['booking_pickup', 'draft_po', 'draft_invoice', 'draft_struk', 'draft_excel_impor_erp'].includes(jenis) && staf.role === 'operator') {
      const err = new Error('Peran Operator tidak diizinkan membuat draf tindakan tulis.');
      err.status = 403;
      throw err;
    }
    const draftId = `DRF-${randomBytes(6).toString('hex').toUpperCase()}`;
    const kodeKonfirmasi = randomBytes(3).toString('hex').toUpperCase();
    const draf = {
      draftId,
      kodeKonfirmasi,
      jenis,
      payload,
      dibuatOleh: staf.staffId,
      role: staf.role,
      expiredAt: nowMs + ttlMs,
      status: 'MENUNGGU_KONFIRMASI',
      hasil: null,
    };
    store.simpanDraft(draf);
    return draf;
  }

  /// Revisi isi draf sebelum disetujui user (tidak mengeksekusi PDF / booking sampai dikonfirmasi final).
  function revisiDrafAksi(nomorWa, { draftId, patchPayload, nowMs = Date.now() }) {
    const staf = cekStaf(nomorWa);
    const draf = store.bacaDraft(draftId);
    if (!draf) {
      const err = new Error('Draf tindakan tidak ditemukan.');
      err.status = 404;
      throw err;
    }
    if (draf.status !== 'MENUNGGU_KONFIRMASI') {
      const err = new Error('Draf yang sudah dieksekusi tidak dapat direvisi.');
      err.status = 409;
      throw err;
    }
    if (nowMs > draf.expiredAt) {
      const err = new Error('Draf sudah kedaluwarsa. Buat draf baru.');
      err.status = 409;
      throw err;
    }
    const baru = {
      ...draf,
      payload: { ...draf.payload, ...(patchPayload || {}) },
      direvisiOleh: staf.staffId,
    };
    store.simpanDraft(baru);
    return baru;
  }

  async function jalankanWorkerPickup(nowMs = Date.now()) {
    return prosesAntreanPickup({
      store,
      nowMs,
      pesanKurir: pemesanKurir || (async ({ bookingKey, suratJalanId, kurir, layanan }) => ({
        orderId: `ORD-STG-${bookingKey}`,
        waybill: `RESI-STG-${suratJalanId}`,
        kurir,
        layanan,
      })),
      cekStatusProvider,
      onSuratJalanUpdated: (updated) => {
        const sj = (sumberData.suratJalan || []).find((s) => s.id === updated.suratJalanId);
        if (sj) {
          sj.orderId = updated.orderId;
          sj.resi = updated.resi;
          sj.status = 'DIJADWALKAN';
        }
      },
    });
  }

  async function stageExcelImport(nomorWa, { buffer, filename = 'dokumen.xlsx', ttlMs = 15 * 60 * 1000, nowMs = Date.now(), deps = {} } = {}) {
    const staf = cekStaf(nomorWa);
    let resolvedDeps = { ...importDeps, ...deps };
    if (!resolvedDeps.dbGetFn) {
      const m = await import('../db/sqlite.js').catch(() => null);
      if (m?.dbGet) resolvedDeps.dbGetFn = m.dbGet;
    }
    const staged = await stageErpExcelImport({ buffer, filename, role: staf.role, deps: resolvedDeps });
    if (staged.kind === 'UNKNOWN') return { kind: 'UNKNOWN' };
    const draf = buatDrafAksi(staf.phone, 'draft_excel_impor_erp', { staged }, { ttlMs, nowMs });
    lastExcelDraftByPhone.set(String(staf.phone), draf.draftId);
    return {
      ...draf,
      kind: staged.kind,
      filename: staged.filename,
      fileHash: staged.fileHash,
      summary: staged.summary,
      previewText: staged.previewText,
    };
  }

  async function konfirmasiDrafAksi(nomorWa, { draftId, kodeKonfirmasi, messageId, nowMs = Date.now(), deps = {} }) {
    const staf = cekStaf(nomorWa);
    const draf = store.bacaDraft(draftId);
    if (!draf) {
      const err = new Error('Draf tindakan tidak ditemukan.');
      err.status = 404;
      throw err;
    }
    if (messageId && !store.klaimPesan(messageId, staf.phone, nowMs)) {
      const err = new Error('ID pesan konfirmasi sudah pernah diproses.');
      err.status = 409;
      throw err;
    }
    if (nowMs > draf.expiredAt) {
      const err = new Error('Draf tindakan sudah kedaluwarsa. Buat draf baru.');
      err.status = 409;
      throw err;
    }
    if (draf.kodeKonfirmasi !== kodeKonfirmasi) {
      const err = new Error('Kode konfirmasi tidak cocok.');
      err.status = 403;
      throw err;
    }
    if (draf.status === 'SELESAI' && draf.hasil) {
      return { ...draf.hasil, idempotent: true };
    }

    let hasil;
    if (draf.jenis === 'booking_pickup') {
      const {
        suratJalanId,
        kurir,
        layanan,
        batasOngkir,
        jadwalIso,
        modeJadwal = 'target_penjemputan',
        supportsScheduled = false,
        ongkirAktual,
      } = draf.payload;
      const sj = (sumberData.suratJalan || []).find((s) => s.id === suratJalanId);
      if (!sj || sj.status !== 'SIAP_KIRIM') {
        const err = new Error('Surat Jalan belum siap dijemput.');
        err.status = 409;
        throw err;
      }
      if (Number(ongkirAktual) > Number(batasOngkir)) {
        const err = new Error(`Ongkir aktual (${ongkirAktual}) melebihi batas persetujuan (${batasOngkir}).`);
        err.status = 409;
        throw err;
      }
      const jadwalMs = Date.parse(jadwalIso);
      if (!Number.isFinite(jadwalMs)) {
        const err = new Error('Jadwal pickup tidak valid (gunakan ISO-8601 +07:00).');
        err.status = 400;
        throw err;
      }
      const bookingKey = `BK-${suratJalanId}-${draf.draftId}`;
      const { job } = store.buatJobPickup({
        bookingKey,
        draftId: draf.draftId,
        suratJalanId,
        kurir,
        layanan,
        batasOngkir: Number(batasOngkir),
        ongkirAktual: Number(ongkirAktual),
        // Jika layanan mendukung pickup terjadwal (scheduled), VPS boleh booking sekarang untuk jadwal tsb.
        // Jika hanya on-demand, VPS baru memesan tepat pada jadwalMs.
        jadwalMs: supportsScheduled ? Math.min(jadwalMs, nowMs) : jadwalMs,
        modeJadwal,
        status: 'SCHEDULED',
        disetujuiOleh: staf.staffId,
        updatedAt: nowMs,
      });

      let finalJob = job;
      if (supportsScheduled || jadwalMs <= nowMs) {
        await jalankanWorkerPickup(nowMs);
        finalJob = store.bacaJobPickup(bookingKey) || job;
      }

      hasil = {
        bookingKey,
        suratJalanId,
        status: finalJob.status,
        orderId: finalJob.orderId,
        resi: finalJob.resi,
        disetujuiOleh: staf.staffId,
        waktuSetuju: new Date(nowMs).toISOString(),
        modeJadwal,
        jadwalIso,
      };
    } else if (draf.jenis === 'draft_po') {
      hasil = { nomorPo: `PO/STG/${draf.draftId}`, ...draf.payload, disetujuiOleh: staf.staffId };
    } else if (draf.jenis === 'draft_invoice') {
      hasil = {
        nomorInvoice: `INV/STG/${draf.draftId}`,
        pdfGenerated: true,
        pdfFilename: `INV-STG-${draf.draftId}.pdf`,
        ...draf.payload,
        disetujuiOleh: staf.staffId,
      };
    } else if (draf.jenis === 'draft_struk') {
      hasil = { buktiRef: draf.payload.buktiPath, ...draf.payload, disetujuiOleh: staf.staffId };
    } else if (draf.jenis === 'draft_excel_impor_erp') {
      if (!['owner', 'admin'].includes(staf.role)) {
        const err = new Error('Akses ditolak: Commit impor Excel hanya untuk Owner atau Admin.');
        err.status = 403;
        throw err;
      }
      let resolvedDeps = { ...importDeps, ...deps };
      if (!resolvedDeps.dbAllFn || !resolvedDeps.dbGetFn || !resolvedDeps.dbUpsertFn) {
        const m = await import('../db/sqlite.js').catch(() => null);
        if (m) {
          if (!resolvedDeps.dbAllFn) resolvedDeps.dbAllFn = m.dbAll;
          if (!resolvedDeps.dbGetFn) resolvedDeps.dbGetFn = m.dbGet;
          if (!resolvedDeps.dbUpsertFn) resolvedDeps.dbUpsertFn = m.dbUpsert;
        }
      }
      const commitRes = await commitErpExcelImport(draf.payload?.staged, {
        user: staf.staffId || staf.nama || staf.role,
        deps: resolvedDeps,
      });
      hasil = { ...commitRes, disetujuiOleh: staf.staffId };
    } else {
      hasil = { draftId, disetujuiOleh: staf.staffId };
    }

    draf.status = 'SELESAI';
    draf.hasil = hasil;
    store.simpanDraft(draf);
    return { ...hasil, idempotent: false };
  }

  async function prosesWebhookMeta(payload, { nowMs = Date.now() } = {}) {
    const msg = payload?.entry?.[0]?.changes?.[0]?.value?.messages?.[0];
    if (!msg) return { ignored: true };
    const from = msg.from;
    const messageId = msg.id;
    const text = String(msg.text?.body || '').trim();
    const staf = cekStaf(from);

    if (messageId && !store.klaimPesan(messageId, staf.phone, nowMs)) {
      return { duplicate: true, messageId };
    }

    // Penanganan file Excel multi-sheet via WhatsApp Bridge (2-langkah: Stage -> KONFIRMASI IMPOR)
    if (msg.document && /\.(xlsx|xls)$/i.test(String(msg.document.filename || msg.document.file_name || ''))) {
      const filename = String(msg.document.filename || msg.document.file_name || 'dokumen.xlsx');
      let docBuf = null;
      if (Buffer.isBuffer(msg.document.buffer)) {
        docBuf = msg.document.buffer;
      } else if (typeof msg.document.base64 === 'string' && msg.document.base64) {
        docBuf = Buffer.from(msg.document.base64, 'base64');
      } else if (typeof unduhDokumenWa === 'function' && msg.document.id) {
        docBuf = await unduhDokumenWa(msg.document.id, filename);
      }
      if (docBuf) {
        const stagedDraft = await stageExcelImport(staf.phone, { buffer: docBuf, filename, nowMs });
        if (stagedDraft.kind !== 'UNKNOWN') {
          return {
            ok: true,
            messageId,
            staffId: staf.staffId,
            role: staf.role,
            excelImportDraft: stagedDraft,
            reply: stagedDraft.previewText,
          };
        }
      }
    }

    if (/^(?:konfirmasi\s+impor|ya\s+impor|setuju\s+impor)$/i.test(text)) {
      const pendingDraftId = lastExcelDraftByPhone.get(String(staf.phone));
      const drafPending = pendingDraftId ? store.bacaDraft(pendingDraftId) : null;
      if (!drafPending || drafPending.jenis !== 'draft_excel_impor_erp') {
        return { ok: false, messageId, error: 'Tidak ada pratinjau impor Excel yang menunggu konfirmasi.' };
      }
      const committed = await konfirmasiDrafAksi(staf.phone, {
        draftId: drafPending.draftId,
        kodeKonfirmasi: drafPending.kodeKonfirmasi,
        messageId: messageId ? `WA-CONF-${messageId}` : undefined,
        nowMs,
      });
      lastExcelDraftByPhone.delete(String(staf.phone));
      return {
        ok: true,
        messageId,
        staffId: staf.staffId,
        role: staf.role,
        excelCommitted: committed,
        reply: committed.summaryText,
      };
    }

    // Jika 9Router client tersedia, minta pemetaan intent/tool ke model cloud (tanpa Ollama)
    let toolCall = null;
    if (nineRouterClient) {
      toolCall = await nineRouterClient({ text, role: staf.role, model: cfg.nineRouter.model });
    } else if (/stok/i.test(text)) {
      toolCall = { tool: 'stok', params: { query: text.replace(/.*stok\s*/i, '').trim() } };
    } else if (/restock/i.test(text)) {
      toolCall = { tool: 'restock', params: {} };
    } else if (/repeat/i.test(text)) {
      toolCall = { tool: 'repeat_order', params: {} };
    } else if (/surat jalan|jemput/i.test(text)) {
      toolCall = { tool: 'surat_jalan', params: {} };
    } else if (/\bpo\b/i.test(text)) {
      toolCall = { tool: 'po', params: {} };
    }

    if (toolCall?.tool) {
      const data = jalankanToolBaca(staf.phone, toolCall.tool, toolCall.params || {});
      return { ok: true, messageId, staffId: staf.staffId, role: staf.role, toolResult: data };
    }
    return { ok: true, messageId, staffId: staf.staffId, role: staf.role, reply: 'Perintah diterima di staging.' };
  }

  return {
    cfg,
    store,
    sumberData,
    cekStaf,
    jalankanToolBaca,
    buatDrafAksi,
    revisiDrafAksi,
    stageExcelImport,
    konfirmasiDrafAksi,
    jalankanWorkerPickup,
    prosesWebhookMeta,
  };
}

export function buatRouterHermesWa(layanan) {
  const router = Router();

  router.get('/webhook', (req, res) => {
    const mode = req.query['hub.mode'];
    const token = req.query['hub.verify_token'];
    const challenge = req.query['hub.challenge'];
    if (mode === 'subscribe' && token && token === layanan.cfg.meta.verifyToken) {
      return res.status(200).send(String(challenge || ''));
    }
    return res.sendStatus(403);
  });

  router.post('/webhook', async (req, res) => {
    const rawBody = req.rawBody ?? Buffer.from(JSON.stringify(req.body ?? {}));
    const sig = req.header('x-hub-signature-256');
    if (!verifikasiSignatureMeta(rawBody, sig, layanan.cfg.meta.appSecret)) {
      return res.status(403).json({ success: false, error: 'Tanda tangan Meta Webhook tidak valid.' });
    }
    try {
      const data = await layanan.prosesWebhookMeta(req.body);
      return res.status(200).json({ success: true, data });
    } catch (err) {
      return res.status(err.status || 500).json({ success: false, error: err.message });
    }
  });

  // Webhook Meta has its own signature. The remaining endpoints are server-to-server.
  router.use((req, res, next) => {
    const expected = Buffer.from(layanan.cfg.internalToken);
    const actual = Buffer.from(req.header('authorization')?.match(/^Bearer (.+)$/i)?.[1] ?? '');
    if (!expected.length || expected.length !== actual.length || !timingSafeEqual(expected, actual)) {
      return res.status(401).json({ success: false, error: 'Token layanan Hermes diperlukan.' });
    }
    next();
  });

  router.post('/tool', (req, res) => {
    const { phone, tool, params } = req.body ?? {};
    try {
      const data = layanan.jalankanToolBaca(phone, tool, params);
      return res.json({ success: true, data });
    } catch (err) {
      return res.status(err.status || 500).json({ success: false, error: err.message });
    }
  });

  router.post('/draft', (req, res) => {
    const { phone, jenis, payload, nowMs } = req.body ?? {};
    try {
      const data = layanan.buatDrafAksi(phone, jenis, payload, { nowMs });
      return res.status(201).json({ success: true, data });
    } catch (err) {
      return res.status(err.status || 500).json({ success: false, error: err.message });
    }
  });

  router.post('/stage-excel', async (req, res) => {
    const { phone, fileBase64, filename, nowMs } = req.body ?? {};
    try {
      const buffer = Buffer.from(String(fileBase64 || ''), 'base64');
      const data = await layanan.stageExcelImport(phone, { buffer, filename, nowMs });
      return res.status(data.kind === 'UNKNOWN' ? 400 : 201).json({ success: data.kind !== 'UNKNOWN', data });
    } catch (err) {
      return res.status(err.status || 500).json({ success: false, code: err.code, error: err.message });
    }
  });

  router.post('/confirm', async (req, res) => {
    const { phone, draftId, kodeKonfirmasi, messageId, nowMs } = req.body ?? {};
    try {
      const data = await layanan.konfirmasiDrafAksi(phone, { draftId, kodeKonfirmasi, messageId, nowMs });
      return res.json({ success: true, data });
    } catch (err) {
      return res.status(err.status || 500).json({ success: false, error: err.message });
    }
  });

  router.post('/pickup-jobs/tick', async (req, res) => {
    const { nowMs } = req.body ?? {};
    try {
      const data = await layanan.jalankanWorkerPickup(nowMs ?? Date.now());
      return res.json({ success: true, data });
    } catch (err) {
      return res.status(err.status || 500).json({ success: false, error: err.message });
    }
  });

  return router;
}

export function buatDefaultRouterHermesStaging() {
  const dbPath = process.env.HERMES_DB_PATH || path.join(__dirname, '../data/hermes_staging.db');
  const store = new HermesStore(dbPath);
  const nineRouterClient =
    process.env.NINE_ROUTER_URL && process.env.NINE_ROUTER_API_KEY
      ? buatNineRouterClient({
          url: process.env.NINE_ROUTER_URL,
          apiKey: process.env.NINE_ROUTER_API_KEY,
          model: process.env.NINE_ROUTER_MODEL || 'gemini/gemini-3.8-flash',
          timeoutMs: 8000,
        })
      : null;

  if (!_lazyDbAll) {
    import('../db/sqlite.js')
      .then((m) => {
        _lazyDbAll = m.dbAll;
      })
      .catch(() => {});
  }

  const amanDb = (col) => {
    try {
      return (_lazyDbAll ? _lazyDbAll(col) : null) || [];
    } catch {
      return [];
    }
  };

  // Sumber data dinamis yang membaca langsung dari PostgreSQL / SQLite setiap kali diakses
  const liveSumberData = {
    get products() {
      return amanDb('products').map((p) => ({
        ...p,
        sku: p.sku || p.kodeBarang || p.id,
        nama: p.nama || p.name || p.namaBarang || '-',
        stokFisik: Number(p.stokFisik ?? p.stock ?? p.stockQty ?? 0),
        stokReservasi: Number(p.stokReservasi ?? 0),
        minStok: Number(p.minStok ?? p.minStock ?? p.reorderPoint ?? 500),
        hargaBeli: Number(p.hargaBeli ?? p.costPrice ?? p.hpp ?? 0),
        isiPerDus: Number(p.isiPerDus ?? p.uomDusToPcs ?? 1000),
      }));
    },
    get invoices() {
      return amanDb('invoices').map((inv) => ({
        ...inv,
        nomorInvoice: inv.nomorInvoice || inv.id,
        customer: inv.customer || inv.customerName || inv.namaCustomer || 'Customer',
        total: Number(inv.total ?? inv.totalAkhir ?? inv.totalTagihan ?? inv.totalAmount ?? inv.grandTotal ?? 0),
        sisaTagihan: Number(inv.sisaTagihan ?? inv.remainingAmount ?? inv.sisaPiutang ?? 0),
        sisaPiutang: Number(inv.sisaPiutang ?? inv.remainingAmount ?? inv.sisaTagihan ?? 0),
      }));
    },
    get suratJalan() {
      return amanDb('suratJalan');
    },
    get purchaseOrders() {
      return amanDb('purchaseOrders');
    },
    get hutangSupplier() {
      return amanDb('debts').length > 0 ? amanDb('debts') : amanDb('hutangSupplier');
    },
    get approvedOrders() {
      return amanDb('orders');
    },
    get customers() {
      return amanDb('customers');
    },
    get transactions() {
      return amanDb('transactions');
    },
    get kasbon() {
      return amanDb('kasbon');
    },
    get gaji() {
      return amanDb('gaji');
    },
    get workOrders() {
      return amanDb('workOrders');
    },
    get repeatEstimates() {
      return amanDb('repeatEstimates');
    },
    get rekening() {
      return amanDb('rekening');
    },
  };

  const layanan = buatLayananHermes({ env: process.env, store, sumberData: liveSumberData, nineRouterClient });
  return { router: buatRouterHermesWa(layanan), layanan, store };
}
