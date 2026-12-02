import test from 'node:test';
import assert from 'node:assert/strict';

import { assertPrimaryDatabase } from './primaryStore.js';

test('production requires PostgreSQL as the primary store', () => {
  assert.equal(
    assertPrimaryDatabase({ nodeEnv: 'production', postgresActive: true }),
    'postgresql',
  );
  assert.throws(
    () => assertPrimaryDatabase({ nodeEnv: 'production', postgresActive: false }),
    /PostgreSQL wajib aktif/,
  );
});

test('non-production can use the local SQLite fallback', () => {
  assert.equal(
    assertPrimaryDatabase({ nodeEnv: 'development', postgresActive: false }),
    'sqlite',
  );
});
