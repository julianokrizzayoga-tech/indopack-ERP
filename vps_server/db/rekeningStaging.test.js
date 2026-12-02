import assert from 'node:assert/strict';
import test from 'node:test';
import {
  REKENING_STAGING_BAWAAN,
  cocokRekening,
  idRekeningStabil,
  normalisasiRekeningStaging,
  urutkanRekeningStaging,
} from './rekeningStaging.js';

test('idRekeningStabil mempertahankan ID permanen dan mencegah ID timestamp ganda lintas perangkat', () => {
  assert.equal(idRekeningStabil({ id: 'bca_default', nama: 'BCA Baru' }), 'bca_default');
  assert.equal(idRekeningStabil({ id: 'cimb-uji', nama: 'CIMB Uji' }), 'cimb-uji');
  assert.equal(idRekeningStabil({ id: 'PM-1700000001000', nama: 'BCA Andriansyah', jenis: 'BANK' }), 'bca_default');

  const perangkatA = idRekeningStabil({
    id: 'PM-1700000001000',
    nama: 'Bank Permata Staging',
    jenis: 'BANK',
    nomorRekening: '99887766',
  });
  const perangkatB = idRekeningStabil({
    id: 'PM-1700000999000',
    nama: 'Bank Permata Staging',
    jenis: 'BANK',
    nomorRekening: '99887766',
  });
  assert.equal(perangkatA, 'rek_bank_99887766');
  assert.equal(perangkatB, perangkatA);
});

test('ubah alias mempertahankan ID permanen, kodeAkun, dan menyimpan nama lama di alias', () => {
  const cimbLama = REKENING_STAGING_BAWAAN.find((r) => r.id === 'cimb_staging');
  const diperbarui = normalisasiRekeningStaging(
    { id: 'cimb_staging', nama: 'CIMB Niaga Baru', jenis: 'BANK' },
    cimbLama,
  );
  assert.equal(diperbarui.id, 'cimb_staging');
  assert.equal(diperbarui.nama, 'CIMB Niaga Baru');
  assert.equal(diperbarui.kodeAkun, 'Bank: CIMB Operasional');
  assert.ok(cocokRekening(diperbarui, 'CIMB Operasional'));
  assert.ok(cocokRekening(diperbarui, 'CIMB Niaga Baru'));
  assert.ok(cocokRekening(diperbarui, 'cimb_staging'));
});

test('urutkanRekeningStaging menjaga urutan deterministik untuk pembaca berbeda', () => {
  const acak = [...REKENING_STAGING_BAWAAN].reverse();
  assert.deepEqual(
    urutkanRekeningStaging(acak).map((r) => r.id),
    REKENING_STAGING_BAWAAN.map((r) => r.id),
  );
});
