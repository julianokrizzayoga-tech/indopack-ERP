import { readFile } from 'node:fs/promises';
import { pgImporHistoriStaging } from './db/postgres.js';

try {
  const [file] = process.argv.slice(2);
  if (!file) throw new Error('Pemakaian: node vps_server/impor_histori_staging.mjs snapshot.json');
  const snapshot = JSON.parse(await readFile(file, 'utf8'));
  console.log(JSON.stringify(await pgImporHistoriStaging(snapshot)));
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
