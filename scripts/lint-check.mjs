import fs from 'node:fs';
import path from 'node:path';
import { transformWithEsbuild } from 'vite';

const rootDir = path.resolve(import.meta.dirname, '..');
const srcDir = path.join(rootDir, 'src');

function collectFiles(dir, out = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) collectFiles(full, out);
    else if (/\.(js|jsx)$/.test(entry.name)) out.push(full);
  }
  return out;
}

const files = collectFiles(srcDir);
const bannedBankRegex = /\b(6041697223|1370014605963|1989091888|1190-281-990|133-00-2415981-2|PT GUDANGKU)\b/;
const errors = [];

for (const file of files) {
  const rel = path.relative(rootDir, file);
  const code = fs.readFileSync(file, 'utf8');

  const codeWithoutMigrationFilter = code.replace(/const legacyNumbers = new Set\(\[[^\]]+\]\);/g, '');
  if (bannedBankRegex.test(codeWithoutMigrationFilter)) {
    errors.push(`${rel}: contains banned hardcoded legacy bank account / company string`);
  }

  try {
    await transformWithEsbuild(code, file, {
      loader: file.endsWith('.jsx') ? 'jsx' : 'js',
      jsx: 'automatic',
      target: 'es2022',
    });
  } catch (err) {
    errors.push(`${rel}: syntax/transform error: ${err.message}`);
  }
}

if (errors.length > 0) {
  console.error('LINT / TYPECHECK FAILED:\n' + errors.join('\n'));
  process.exit(1);
}

console.log(`LINT & TYPECHECK OK (${files.length} files verified, 0 errors)`);
