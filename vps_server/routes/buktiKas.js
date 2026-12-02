import { createHash, randomUUID } from 'node:crypto';
import { link, mkdir, readFile, unlink, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { Router, raw } from 'express';
import { buatAiClientDariEnv } from '../utils/nineRouterClient.js';

const maks = 5 * 1024 * 1024;
const unggah = raw({ type: 'application/octet-stream', limit: maks, inflate: false });
const router = Router();

function formatBukti(b) {
  if (b.subarray(0, 5).toString() === '%PDF-') return 'application/pdf';
  if (b.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))) return 'image/png';
  if (b.length >= 4 && b[0] === 255 && b[1] === 216 && b[2] === 255) return 'image/jpeg';
  if (b.subarray(0, 4).toString() === 'RIFF' && b.subarray(8, 12).toString() === 'WEBP') return 'image/webp';
  return null;
}

function parseOcrTextFallback(rawText = '', docType = 'TRANSFER') {
  const txt = String(rawText || '').trim();
  const upper = txt.toUpperCase();

  // Nominal parser: match Rp / IDR numbers or large formatted numbers
  let nominal = 0;
  const rpMatches = [...txt.matchAll(/(?:RP|IDR)\.?\s*([0-9][0-9.,]{2,})/gi)];
  for (const m of rpMatches) {
    let clean = m[1].replace(/[.,](\d{2})$/, '');
    clean = clean.replace(/[^0-9]/g, '');
    const n = parseInt(clean, 10);
    if (Number.isFinite(n) && n > nominal && n < 100_000_000_000) nominal = n;
  }
  if (!nominal) {
    const numMatches = [...txt.matchAll(/\b([1-9][0-9]{0,2}(?:[.,][0-9]{3})+)\b/g)];
    for (const m of numMatches) {
      const n = parseInt(m[1].replace(/[^0-9]/g, ''), 10);
      if (Number.isFinite(n) && n >= 1000 && n > nominal) nominal = n;
    }
  }

  // Date parser: YYYY-MM-DD or DD/MM/YYYY
  let tanggal = new Date().toISOString().slice(0, 10);
  const isoM = txt.match(/\b(20\d{2})[-/](\d{1,2})[-/](\d{1,2})\b/);
  const dmyM = txt.match(/\b(\d{1,2})[-/](\d{1,2})[-/](20\d{2})\b/);
  if (isoM) {
    tanggal = `${isoM[1]}-${isoM[2].padStart(2, '0')}-${isoM[3].padStart(2, '0')}`;
  } else if (dmyM) {
    tanggal = `${dmyM[3]}-${dmyM[2].padStart(2, '0')}-${dmyM[1].padStart(2, '0')}`;
  }

  // Bank detector
  let bank = '';
  if (upper.includes('BCA')) bank = '1102 Bank BCA';
  else if (upper.includes('MANDIRI')) bank = '1103 Mandiri Saving';
  else if (upper.includes('BNI')) bank = '1104 BNI GMEI';
  else if (upper.includes('BRI')) bank = 'BRI';
  else if (upper.includes('QRIS')) bank = 'QRIS';
  else if (upper.includes('TUNAI') || upper.includes('CASH')) bank = '1101 Kas Tunai';

  // Invoice / Faktur number detector
  const fakM = txt.match(/(?:NO\.?\s*FAKTUR|FAKTUR|INVOICE|INV|FP|NO\.?)\s*[:#]?\s*([A-Z0-9/_-]{4,32})/i);
  const noFaktur = fakM ? fakM[1].trim() : '';

  // Supplier / Pihak detector
  const supM = txt.match(/\b((?:PT|CV|UD|TOKO)\.?\s+[A-Z0-9][A-Za-z0-9 &.,-]{2,40})/);
  const supplier = supM ? supM[1].trim() : '';

  // Biaya Admin Bank / BI-FAST detector (500 <= nominal <= 100.000)
  let biayaAdmin = 0;
  const adminMatches = [...txt.matchAll(/biaya\s*(?:admin|transaksi|transfer|bi-?fast)\s*[:=]?\s*(?:rp\.?\s*)?([0-9][0-9.,]*)/gi)];
  for (const m of adminMatches) {
    let clean = String(m[1] || '').replace(/[.,](\d{2})$/, '').replace(/[^0-9]/g, '');
    const n = parseInt(clean, 10);
    if (Number.isFinite(n) && n >= 500 && n <= 100_000) {
      biayaAdmin = n;
      break;
    }
  }

  return {
    docType,
    nominal,
    biayaAdmin,
    tanggal,
    bank,
    noFaktur,
    supplier,
    keterangan: txt.slice(0, 140) || (docType === 'FAKTUR_SUPPLIER' ? 'Scan Faktur Supplier' : 'Scan Bukti Transfer'),
    confidence: nominal > 0 ? 'SEDANG' : 'RENDAH',
    engine: 'REGEX_FALLBACK',
  };
}

router.use((req, res, next) => {
  res.set('Cache-Control', 'private, no-store');
  res.set('X-Content-Type-Options', 'nosniff');
  if (req.path === '/ocr' && !req.body?.buktiId) {
    return next();
  }
  const lokasi = process.env.BUKTI_KAS_DIR;
  if (!lokasi || !path.isAbsolute(lokasi)) {
    return res.status(503).json({ error: 'Penyimpanan bukti kas belum disiapkan.' });
  }
  req.folderBuktiKas = lokasi;
  next();
});

// POST /api/bukti-kas/ocr (OCR AI Vision + Regex Fallback untuk Transfer Kas & Faktur Supplier)
router.post('/ocr', async (req, res) => {
  const { buktiId, imageBase64, mimeType, docType = 'TRANSFER', hintText = '', fileName = '' } = req.body || {};
  let imageBuffer = null;
  let detectedMime = mimeType || '';

  try {
    if (buktiId && /^[a-f0-9]{64}$/.test(String(buktiId)) && req.folderBuktiKas) {
      const bytes = await readFile(path.join(req.folderBuktiKas, String(buktiId)));
      detectedMime = formatBukti(bytes) || detectedMime;
      if (detectedMime && detectedMime.startsWith('image/')) {
        imageBuffer = bytes;
      }
    } else if (typeof imageBase64 === 'string' && imageBase64.trim()) {
      const match = imageBase64.match(/^data:([^;]+);base64,(.+)$/);
      const b64 = match ? match[2] : imageBase64;
      if (match) detectedMime = match[1];
      const buf = Buffer.from(b64, 'base64');
      if (buf.length > 0 && buf.length <= maks) {
        detectedMime = formatBukti(buf) || detectedMime || 'image/jpeg';
        if (detectedMime.startsWith('image/')) {
          imageBuffer = buf;
        }
      }
    }
  } catch {
    // Abaikan error baca file sementara; lanjut ke fallback teks
  }

  const fallback = parseOcrTextFallback(`${hintText} ${fileName}`.trim(), docType);

  const aiClient = buatAiClientDariEnv(process.env);
  if (imageBuffer && aiClient?.analisisGambar) {
    try {
      const promptTambahan = docType === 'FAKTUR_SUPPLIER'
        ? 'Fokus ekstrak nomor faktur supplier, nama supplier (PT/CV), tanggal faktur, dan total tagihan faktur.'
        : 'Fokus ekstrak nominal transfer, biayaAdmin (jika ada biaya admin/BI-FAST mis. 2500 atau 6500, sertakan field numeric biayaAdmin atau 0), tanggal transfer, bank pengirim/tujuan (BCA/Mandiri/BNI/Tunai), dan keterangan.';
      const aiRes = await aiClient.analisisGambar({
        imageBuffer,
        mimeType: detectedMime || 'image/jpeg',
        promptTambahan,
      });
      if (aiRes && typeof aiRes === 'object') {
        const nom = Number(aiRes.nominal || 0) || fallback.nominal;
        const aiAdmin = Number(aiRes.biayaAdmin || 0);
        const biayaAdmin = Number.isFinite(aiAdmin) && aiAdmin >= 500 && aiAdmin <= 100_000
          ? aiAdmin
          : (fallback.biayaAdmin || 0);
        return res.json({
          success: true,
          data: {
            docType,
            nominal: nom,
            biayaAdmin,
            tanggal: /^\d{4}-\d{2}-\d{2}$/.test(String(aiRes.tanggal || '')) ? aiRes.tanggal : fallback.tanggal,
            bank: aiRes.rekening || fallback.bank,
            noFaktur: fallback.noFaktur,
            supplier: aiRes.pihakTerkait || fallback.supplier,
            keterangan: aiRes.keterangan || aiRes.ringkasan || fallback.keterangan,
            kategori: aiRes.kategori || '',
            confidence: aiRes.tingkatKeyakinan || (nom > 0 ? 'TINGGI' : 'SEDANG'),
            engine: `AI_${String(aiClient.provider || 'VISION').toUpperCase()}`,
          },
        });
      }
    } catch {
      // Fallback bersih ke regex jika API AI offline/rate-limit
    }
  }

  return res.json({ success: true, data: fallback });
});

router.post('/', unggah, async (req, res, next) => {
  const bytes = req.body;
  if (!Buffer.isBuffer(bytes) || !formatBukti(bytes)) {
    return res.status(415).json({ error: 'Gunakan JPG, PNG, WebP, atau PDF.' });
  }
  const id = createHash('sha256').update(bytes).digest('hex');
  const folder = req.folderBuktiKas;
  const sementara = path.join(folder, randomUUID() + '.tmp');
  try {
    await mkdir(folder, { recursive: true, mode: 0o700 });
    await writeFile(sementara, bytes, { flag: 'wx', mode: 0o600 });
    try {
      await link(sementara, path.join(folder, id));
    } catch (e) {
      if (e.code !== 'EEXIST') throw e;
    }
    await unlink(sementara).catch(() => {});
    return res.status(201).json({ id });
  } catch (e) {
    return next(e);
  } finally {
    await unlink(sementara).catch(() => {});
  }
});

router.get('/:id', async (req, res, next) => {
  const { id } = req.params;
  if (!/^[a-f0-9]{64}$/.test(id)) return res.status(404).end();
  try {
    const bytes = await readFile(path.join(req.folderBuktiKas, id));
    const mime = formatBukti(bytes);
    if (!mime || bytes.length > maks) return res.status(404).end();
    return res.type(mime).set('Content-Disposition', 'attachment').send(bytes);
  } catch (e) {
    if (e.code === 'ENOENT') return res.status(404).end();
    return next(e);
  }
});

export default router;
