import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const HERMES_DIR = path.join(__dirname, '..', 'hermes_erp');

const STOPWORDS = new Set([
  'yang', 'dan', 'atau', 'di', 'ke', 'dari', 'untuk', 'pada', 'dengan', 'ini', 'itu',
  'apa', 'bagaimana', 'kenapa', 'mengapa', 'siapa', 'berapa', 'kapan', 'dimana',
  'apakah', 'bisa', 'dapat', 'ada', 'tidak', 'bukan', 'jika', 'kalau', 'bila',
  'akan', 'sudah', 'telah', 'sedang', 'lagi', 'juga', 'serta', 'karena', 'oleh',
  'the', 'is', 'are', 'of', 'to', 'in', 'for', 'with', 'on', 'and', 'or', 'how',
]);

function scrubSensitiveOrLegacyText(text) {
  return String(text || '')
    .replace(/\b(?:6041697223|1370014605963|1989091888|1190-281-990|133-00-2415981-2)\b/g, '(lihat Pengaturan -> Rekening Resmi)')
    .replace(/\ba\.?\s*n\.?\s*(?:Andriansyah|Yudha|PT Graha Multi Eksekutif Indonesia)\b/gi, 'a.n. Rekening Resmi Terdaftar');
}

function tokenize(text) {
  return String(text || '')
    .toLowerCase()
    .replace(/[^a-z0-9\s/-]+/g, ' ')
    .split(/\s+/)
    .map((t) => t.replace(/^[-/]+|[-/]+$/g, ''))
    .filter((t) => t.length >= 2 && !STOPWORDS.has(t));
}

export function classifyAccessLevel(sourceLabel = '', rawContent = '') {
  const src = String(sourceLabel || '').toLowerCase();
  const body = String(rawContent || '');
  const fmMatch = body.match(/(?:access_level|accesslevel|access)\s*:\s*(public|operator|admin_owner|admin|owner)/i);
  if (fmMatch) {
    const lvl = fmMatch[1].toLowerCase();
    return lvl === 'admin' || lvl === 'owner' ? 'admin_owner' : lvl;
  }

  const sensitivityMatch = /\b(hpp|harga pokok|margin kotor|laba bersih|gaji|payroll|saldo bank|mutasi rekening|neraca|hutang supplier)\b/i.test(body);
  if (src.startsWith('public/') || src.includes('public_catalog') || src.includes('faq_customer')) {
    return sensitivityMatch ? 'admin_owner' : 'public';
  }
  if (
    src.includes('runbook') ||
    src.includes('readme_setup') ||
    src.includes('keuangan') ||
    src.includes('finance') ||
    src.includes('ceo') ||
    src.includes('owner') ||
    src.includes('impor') ||
    src.includes('admin/') ||
    sensitivityMatch
  ) {
    return 'admin_owner';
  }
  if (
    src.startsWith('operator/') ||
    src.includes('operator') ||
    src.includes('produksi') ||
    src.includes('gudang') ||
    src.includes('qc') ||
    src.includes('sablon') ||
    src.includes('opname')
  ) {
    return 'operator';
  }
  return 'admin_owner';
}

export function allowedLevelsForRole(role = 'admin') {
  const r = String(role || 'admin').trim().toLowerCase();
  if (['public', 'customer', 'buyer', 'guest', 'zona_c'].includes(r)) {
    return new Set(['public']);
  }
  if (['operator', 'staff', 'gudang', 'produksi', 'zona_a'].includes(r)) {
    return new Set(['public', 'operator']);
  }
  return new Set(['public', 'operator', 'admin_owner']);
}

function splitMarkdownIntoChunks(sourceLabel, rawMd) {
  const cleaned = scrubSensitiveOrLegacyText(rawMd).replace(/\r\n/g, '\n');
  const docAccessLevel = classifyAccessLevel(sourceLabel, cleaned);
  const lines = cleaned.split('\n');
  const chunks = [];
  let heading = sourceLabel;
  let buf = [];

  const flush = () => {
    const body = buf.join('\n').trim();
    if (body.length < 40) {
      buf = [];
      return;
    }
    const chunkAccessLevel = classifyAccessLevel(sourceLabel, body) === 'admin_owner' && docAccessLevel !== 'public'
      ? 'admin_owner'
      : (body.match(/(?:access_level|accesslevel|access)\s*:\s*(public|operator|admin_owner|admin|owner)/i)
          ? classifyAccessLevel(sourceLabel, body)
          : docAccessLevel);
    const maxLen = 650;
    if (body.length <= maxLen) {
      chunks.push({
        source: sourceLabel,
        heading,
        content: body,
        accessLevel: chunkAccessLevel,
        tokens: tokenize(`${heading} ${body}`),
      });
    } else {
      for (let i = 0; i < body.length; i += maxLen) {
        const part = body.slice(i, i + maxLen).trim();
        if (part.length >= 40) {
          chunks.push({
            source: sourceLabel,
            heading,
            content: part,
            accessLevel: chunkAccessLevel,
            tokens: tokenize(`${heading} ${part}`),
          });
        }
      }
    }
    buf = [];
  };

  for (const line of lines) {
    if (/^#{1,3}\s+/.test(line)) {
      flush();
      heading = line.replace(/^#{1,3}\s+/, '').trim() || sourceLabel;
    } else {
      buf.push(line);
    }
  }
  flush();
  return chunks;
}

const _indexCacheByDir = new Map();

function collectMarkdownFiles(baseDir) {
  const files = [];
  if (!baseDir || !fs.existsSync(baseDir)) return files;

  const rootDocs = ['RUNBOOK_INDOPACK.md', 'PUBLIC_CATALOG_FAQ.md', 'README_SETUP.md'];
  for (const file of rootDocs) {
    const full = path.join(baseDir, file);
    if (fs.existsSync(full)) files.push({ rel: file, full });
  }

  for (const entry of fs.readdirSync(baseDir, { withFileTypes: true })) {
    if (entry.isFile() && /\.md$/i.test(entry.name) && !rootDocs.includes(entry.name)) {
      files.push({ rel: entry.name, full: path.join(baseDir, entry.name) });
    }
  }

  for (const subDir of ['public', 'operator', 'admin']) {
    const subPath = path.join(baseDir, subDir);
    if (fs.existsSync(subPath)) {
      for (const entry of fs.readdirSync(subPath, { withFileTypes: true })) {
        if (entry.isFile() && /\.md$/i.test(entry.name)) {
          files.push({ rel: `${subDir}/${entry.name}`, full: path.join(subPath, entry.name) });
        }
      }
    }
  }

  const skillsDir = path.join(baseDir, 'skills');
  if (fs.existsSync(skillsDir)) {
    for (const entry of fs.readdirSync(skillsDir, { withFileTypes: true })) {
      if (!entry.isDirectory()) continue;
      const skillFile = path.join(skillsDir, entry.name, 'SKILL.md');
      if (fs.existsSync(skillFile)) {
        files.push({ rel: `skills/${entry.name}/SKILL.md`, full: skillFile });
      }
    }
  }

  return files.sort((a, b) => a.rel.localeCompare(b.rel));
}

function buildDirSignature(files) {
  return files
    .map((f) => {
      try {
        const st = fs.statSync(f.full);
        return `${f.rel}:${st.mtimeMs}:${st.size}`;
      } catch {
        return `${f.rel}:0:0`;
      }
    })
    .join('|');
}

export function buildKnowledgeIndex({ baseDir = HERMES_DIR, force = false } = {}) {
  const files = collectMarkdownFiles(baseDir);
  const signature = buildDirSignature(files);
  const cached = _indexCacheByDir.get(baseDir);
  if (cached && !force && cached.signature === signature) {
    return cached.index;
  }

  const chunks = [];
  for (const f of files) {
    try {
      chunks.push(...splitMarkdownIntoChunks(f.rel, fs.readFileSync(f.full, 'utf8')));
    } catch {
      // Abaikan file yang gagal dibaca sementara
    }
  }

  const df = new Map();
  for (const ch of chunks) {
    for (const tok of new Set(ch.tokens)) {
      df.set(tok, (df.get(tok) || 0) + 1);
    }
  }

  const index = { chunks, df, totalDocs: chunks.length, indexedAt: Date.now(), signature };
  _indexCacheByDir.set(baseDir, { signature, index });
  return index;
}

export function searchKnowledge(query, { role = 'admin', topK = 3, minScore = 1.6, baseDir = HERMES_DIR } = {}) {
  const qTokens = tokenize(query);
  const uniqueQ = [...new Set(qTokens)];
  if (uniqueQ.length === 0) return [];
  const { chunks } = buildKnowledgeIndex({ baseDir });
  const allowedLevels = allowedLevelsForRole(role);
  const eligibleChunks = chunks.filter((ch) => allowedLevels.has(ch.accessLevel || 'admin_owner'));
  if (eligibleChunks.length === 0) return [];

  const eligibleDf = new Map();
  for (const ch of eligibleChunks) {
    for (const tok of new Set(ch.tokens)) {
      eligibleDf.set(tok, (eligibleDf.get(tok) || 0) + 1);
    }
  }
  const totalDocs = eligibleChunks.length;

  const scored = [];
  for (const ch of eligibleChunks) {
    if (ch.tokens.length === 0) continue;
    const tfMap = new Map();
    for (const t of ch.tokens) tfMap.set(t, (tfMap.get(t) || 0) + 1);
    const headingLower = ch.heading.toLowerCase();

    let score = 0;
    let matchedTerms = 0;
    for (const qt of uniqueQ) {
      const tf = tfMap.get(qt) || 0;
      const prefixHit =
        tf > 0 || qt.length < 4
          ? 0
          : ch.tokens.some((t) => t.length >= 4 && (t.startsWith(qt) || qt.startsWith(t)))
              ? 0.45
              : 0;
      const hitWeight = tf > 0 ? (1 + Math.log(tf)) : prefixHit;
      if (hitWeight <= 0) continue;
      matchedTerms += 1;
      const docFreq = eligibleDf.get(qt) || 1;
      const idf = Math.log(1 + (totalDocs + 0.5) / (docFreq + 0.5));
      const headingBoost = headingLower.includes(qt) ? 1.5 : 1.0;
      score += hitWeight * idf * headingBoost;
    }

    const coverage = matchedTerms / uniqueQ.length;
    if (uniqueQ.length >= 3 && coverage < 0.34) continue;
    const finalScore = score * (0.65 + 0.35 * coverage);
    if (finalScore >= minScore && matchedTerms >= 1) {
      scored.push({
        source: ch.source,
        heading: ch.heading,
        accessLevel: ch.accessLevel || 'admin_owner',
        content: ch.content,
        score: Number(finalScore.toFixed(3)),
      });
    }
  }

  scored.sort((a, b) => b.score - a.score);
  return scored.slice(0, topK);
}

export function findOperationalDelayNotes(workOrders = []) {
  return (Array.isArray(workOrders) ? workOrders : [])
    .filter((w) => w && (w.alasanTelat || w.halangan || w.catatanScrap || String(w.statusKetepatan || '').toLowerCase() === 'telat'))
    .slice(0, 5)
    .map((w) => ({
      woId: w.id || '-',
      customer: w.customer || w.namaHasil || '-',
      alasan: [w.alasanTelat, w.halangan, w.catatanScrap].filter(Boolean).join(' · ') || 'Terlambat tanpa catatan rinci',
      tanggal: String(w.updatedAt || w.tanggal || '').slice(0, 10) || '-',
    }));
}
