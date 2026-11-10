// Logika tanda tangan upload Cloudinary & rate limiting (Fase Keamanan 2026-11).
const crypto = require('crypto');

const FORMAT_DIIZINKAN = new Set(['jpg', 'jpeg', 'png', 'pdf']);
const MAKS_UKURAN_BYTES = 5 * 1024 * 1024; // 5 MB
const MAKS_UPLOAD_PER_JAM = 60;
const SATU_JAM_MS = 60 * 60 * 1000;

/**
 * Validasi ekstensi dan batas ukuran file.
 */
function validasiFile({ filename, format, sizeBytes }) {
  let fmt = (format || '').toLowerCase().trim();
  if (!fmt && filename) {
    const parts = String(filename).split('.');
    if (parts.length > 1) fmt = parts.pop().toLowerCase().trim();
  }
  if (!FORMAT_DIIZINKAN.has(fmt)) {
    return {
      valid: false,
      pesan: `Format .${fmt || 'tidak dikenal'} tidak diizinkan. Hanya jpg, jpeg, png, pdf.`,
    };
  }
  if (typeof sizeBytes === 'number' && sizeBytes > MAKS_UKURAN_BYTES) {
    return {
      valid: false,
      pesan: `Ukuran file ${(sizeBytes / (1024 * 1024)).toFixed(1)} MB melebihi batas 5 MB.`,
    };
  }
  return { valid: true, format: fmt };
}

/**
 * Hitung jendela batas 60 upload/jam per user.
 * Mengembalikan state berikutnya atau penolakan.
 */
function cekBatasUpload(docData, nowMs = Date.now(), maxUpload = MAKS_UPLOAD_PER_JAM) {
  const windowStart = Number(docData?.windowStart || 0);
  const count = Number(docData?.count || 0);

  if (nowMs - windowStart > SATU_JAM_MS) {
    return {
      boleh: true,
      nextCount: 1,
      nextWindowStart: nowMs,
      sisa: maxUpload - 1,
    };
  }

  if (count >= maxUpload) {
    const sisaDetik = Math.max(0, Math.ceil((windowStart + SATU_JAM_MS - nowMs) / 1000));
    return {
      boleh: false,
      pesan: `Batas upload ${maxUpload} file per jam tercapai. Coba lagi dalam ${Math.ceil(sisaDetik / 60)} menit.`,
      sisaDetik,
    };
  }

  return {
    boleh: true,
    nextCount: count + 1,
    nextWindowStart: windowStart,
    sisa: maxUpload - (count + 1),
  };
}

/**
 * Buat signature SHA-1 untuk Cloudinary.
 * Parameter diurutkan alfabet: folder (jika ada) dan timestamp.
 */
function buatSignature({ timestamp, folder, apiSecret }) {
  if (!apiSecret) {
    throw new Error('CLOUDINARY_API_SECRET belum diatur di environment');
  }
  const params = [];
  if (folder) params.push(`folder=${folder}`);
  params.push(`timestamp=${timestamp}`);
  params.sort();
  const toSign = `${params.join('&')}${apiSecret}`;
  return crypto.createHash('sha1').update(toSign).digest('hex');
}

module.exports = {
  FORMAT_DIIZINKAN,
  MAKS_UKURAN_BYTES,
  MAKS_UPLOAD_PER_JAM,
  validasiFile,
  cekBatasUpload,
  buatSignature,
};
