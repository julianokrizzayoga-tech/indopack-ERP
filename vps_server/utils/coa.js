// Master Chart of Accounts (CoA) Terpusat — sinkron 1:1 dengan APK Flutter (lib/core/akuntansi.dart)

export const COA_SEED = [
  // ASET (1xxx)
  { code: '1100', name: 'Kas & Bank', accountType: 'ASET', normalBalance: 'DEBIT' },
  { code: '1200', name: 'Piutang Usaha', accountType: 'ASET', normalBalance: 'DEBIT' },
  { code: '1210', name: 'Piutang Lain-lain', accountType: 'ASET', normalBalance: 'DEBIT' },
  { code: '1300', name: 'Persediaan', accountType: 'ASET', normalBalance: 'DEBIT' },
  { code: '1400', name: 'Aset Tetap', accountType: 'ASET', normalBalance: 'DEBIT' },
  { code: '1410', name: 'Akumulasi Penyusutan', accountType: 'ASET', normalBalance: 'KREDIT' },
  { code: '1500', name: 'PPN Masukan', accountType: 'ASET', normalBalance: 'DEBIT' },

  // KEWAJIBAN (2xxx)
  { code: '2100', name: 'Utang Usaha', accountType: 'KEWAJIBAN', normalBalance: 'KREDIT' },
  { code: '2150', name: 'Pembelian Belum Ditagih (kliring)', accountType: 'KEWAJIBAN', normalBalance: 'KREDIT' },
  { code: '2200', name: 'Kredit / Titipan Customer', accountType: 'KEWAJIBAN', normalBalance: 'KREDIT' },
  { code: '2300', name: 'PPN Keluaran', accountType: 'KEWAJIBAN', normalBalance: 'KREDIT' },

  // EKUITAS (3xxx)
  { code: '3100', name: 'Modal Disetor', accountType: 'EKUITAS', normalBalance: 'KREDIT' },
  { code: '3200', name: 'Pengembalian Modal / Bagi Hasil', accountType: 'EKUITAS', normalBalance: 'DEBIT' },
  { code: '3300', name: 'Ekuitas Saldo Awal', accountType: 'EKUITAS', normalBalance: 'KREDIT' },
  { code: '3400', name: 'Laba Ditahan', accountType: 'EKUITAS', normalBalance: 'KREDIT' },

  // PENDAPATAN (4xxx)
  { code: '4100', name: 'Penjualan', accountType: 'PENDAPATAN', normalBalance: 'KREDIT' },
  { code: '4200', name: 'Pendapatan Lain-lain', accountType: 'PENDAPATAN', normalBalance: 'KREDIT' },

  // HPP / PRODUKSI (5xxx)
  { code: '5100', name: 'Harga Pokok Penjualan', accountType: 'HPP', normalBalance: 'DEBIT' },
  { code: '5200', name: 'Jasa Sablon', accountType: 'HPP', normalBalance: 'DEBIT' },
  { code: '5300', name: 'Kerugian Persediaan (scrap/reject/opname)', accountType: 'HPP', normalBalance: 'DEBIT' },

  // BEBAN (6xxx)
  { code: '6100', name: 'Ongkir Pengiriman', accountType: 'BEBAN', normalBalance: 'DEBIT' },
  { code: '6200', name: 'Fee Marketing', accountType: 'BEBAN', normalBalance: 'DEBIT' },
  { code: '6300', name: 'Biaya Operasional', accountType: 'BEBAN', normalBalance: 'DEBIT' },
  { code: '6400', name: 'Beban Penyusutan', accountType: 'BEBAN', normalBalance: 'DEBIT' },
  { code: '6500', name: 'Beban Produksi', accountType: 'BEBAN', normalBalance: 'DEBIT' },
  { code: '6600', name: 'Beban Penjualan', accountType: 'BEBAN', normalBalance: 'DEBIT' },
  { code: '6700', name: 'Beban Umum & Administrasi', accountType: 'BEBAN', normalBalance: 'DEBIT' },
  { code: '6900', name: 'Beban Lain-lain', accountType: 'BEBAN', normalBalance: 'DEBIT' },
];

export const COA_BY_CODE = new Map(COA_SEED.map((a) => [a.code, a]));

export function getCoaMeta(code) {
  return COA_BY_CODE.get(String(code || '').trim()) || null;
}

const LEGACY_PHRASE_MAP = [
  [/^\s*(1101|1102|1103|1104)\b/i, '1100'],
  [/^\s*bank\s*:/i, '1100'],
  [/\bkas\b.*\bbank\b|\bbank bca\b|\bmandiri\b|\bbni\b|\bbri\b|\bqris\b|\bkas tunai\b|\bkas kecil\b/i, '1100'],
  [/beban\s+gaji.*sablon|jasa\s+sablon/i, '5200'],
  [/beban\s+gaji.*lembur|\bgaji karyawan\b/i, '6500'],
  [/beban\s+pengiriman.*kargo|\bongkir\b|\barmada\b/i, '6100'],
  [/\bfee\s+marketing\b|\bkomisi\b/i, '6200'],
  [/\bpiutang\s+usaha\b/i, '1200'],
  [/\bpiutang\s+lain/i, '1210'],
  [/\bpersediaan\b|\bstok\b|\bstock\b/i, '1300'],
  [/\baset\s+tetap\b/i, '1400'],
  [/\bakumulasi\s+penyusutan\b/i, '1410'],
  [/\bppn\s+masukan\b/i, '1500'],
  [/\bbelum\s+ditagih\b|\bgrni\b|\bkliring\b/i, '2150'],
  [/\b(hutang|utang)\s+usaha\b/i, '2100'],
  [/\bkredit\s*\/?\s*titipan\s+customer\b|\btitipan\b/i, '2200'],
  [/\bppn\s+keluaran\b/i, '2300'],
  [/\bmodal\s+disetor\b/i, '3100'],
  [/\bprive\b|\bpengembalian\s+modal\b|\bbagi\s+hasil\b|\bdeviden\b|\bdividen\b/i, '3200'],
  [/\bekuitas\s+saldo\s+awal\b|\bsaldo\s+awal\b/i, '3300'],
  [/\blaba\s+ditahan\b|\bretained\s+earnings\b/i, '3400'],
  [/\bpenjualan\b|\bpelunasan\b|\bomset\b/i, '4100'],
  [/\bpendapatan\s+lain/i, '4200'],
  [/\bhpp\b|\bharga\s+pokok\b/i, '5100'],
  [/\bkerugian\s+persediaan\b|\bscrap\b|\breject\b|\bopname\b/i, '5300'],
  [/\bbeban\s+penyusutan\b/i, '6400'],
  [/\bbeban\s+produksi\b/i, '6500'],
  [/\bbeban\s+penjualan\b/i, '6600'],
  [/\bbeban\s+umum\b|\badministrasi\b/i, '6700'],
  [/\bbiaya\s+operasional\b|\boperasional\b/i, '6300'],
  [/\bbeban\s+lain/i, '6900'],
];

/**
 * Resolve free-text or coded account reference into a canonical CoA code.
 * Returns null if unknown/invalid.
 */
export function resolveAccountCode(input, validCodesSet = null) {
  const raw = String(input || '').trim();
  if (!raw) return null;
  const known = validCodesSet || COA_BY_CODE;

  // 1. Exact CoA code match
  if (known instanceof Map ? known.has(raw) : known.has(raw)) {
    return raw;
  }

  // 2. Legacy mislabeled phrase check (e.g. '6100 Beban Gaji & Lembur' -> '6500', '1102 Bank BCA' -> '1100')
  if (/^\s*(110[1-9]|bank\s*:)/i.test(raw)) return '1100';
  if (/^\s*6100\s+beban\s+gaji/i.test(raw)) return '6500';
  if (/^\s*6200\s+beban\s+pengiriman/i.test(raw)) return '6100';

  // 3. Prefixed CoA code match (e.g. '1200 Piutang Usaha', '2150 Pembelian Belum Ditagih (kliring)')
  const codePrefix = raw.match(/^(\d{4})\b/);
  if (codePrefix) {
    const code = codePrefix[1];
    if (known instanceof Map ? known.has(code) : known.has(code)) {
      return code;
    }
    // Reject unknown numeric code explicitly (e.g. '9999 Akun Fiktif')
    return null;
  }

  // 4. Legacy free-text phrase mapping
  for (const [regex, code] of LEGACY_PHRASE_MAP) {
    if (regex.test(raw)) {
      if (known instanceof Map ? known.has(code) : known.has(code)) {
        return code;
      }
    }
  }

  return null;
}

export function formatCoaLabel(code) {
  const meta = getCoaMeta(code);
  return meta ? `${meta.code} ${meta.name}` : String(code || '');
}
