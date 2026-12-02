import { readFile } from 'node:fs/promises';
import { rekonsiliasiInvoice } from '../vps_server/db/rekonsiliasiInvoice.js';

const [file] = process.argv.slice(2);
if (!file) {
  console.error('Pemakaian: node tool/rekonsiliasi_invoice_staging.mjs snapshot.json');
  process.exitCode = 2;
} else {
  try {
    const { invoices, payments } = JSON.parse(await readFile(file, 'utf8'));
    if (!Array.isArray(invoices) || !Array.isArray(payments)) {
      throw new Error('Snapshot wajib memiliki array invoices dan payments.');
    }
    const laporan = rekonsiliasiInvoice(invoices, payments);
    console.log(JSON.stringify(laporan, null, 2));
    if (laporan.bermasalah.length || laporan.tanpaInvoice.length || laporan.pembayaranGanda.length) {
      process.exitCode = 1;
    }
  } catch (error) {
    console.error(error.message);
    process.exitCode = 2;
  }
}
