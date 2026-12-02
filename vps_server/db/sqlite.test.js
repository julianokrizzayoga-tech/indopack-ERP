import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, statSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const dbModuleDir = path.dirname(fileURLToPath(import.meta.url));
const defaultDbPath = path.join(dbModuleDir, '../data/indopack.db');

test('INDOPACK_SQLITE_PATH isolates tests from the default business database', (t) => {
  const tempDir = mkdtempSync(path.join(os.tmpdir(), 'indopack-sqlite-test-'));
  t.after(() => rmSync(tempDir, { recursive: true, force: true }));

  const testDbPath = path.join(tempDir, 'isolated', 'test.db');
  const defaultMtime = statSync(defaultDbPath, { throwIfNoEntry: false })?.mtimeMs;
  const result = spawnSync(
    process.execPath,
    [
      '--input-type=module',
      '-e',
      "import { initSqliteDb } from './sqlite.js'; initSqliteDb().close();",
    ],
    {
      cwd: dbModuleDir,
      encoding: 'utf8',
      env: { ...process.env, INDOPACK_SQLITE_PATH: testDbPath },
    },
  );

  assert.equal(result.status, 0, result.stderr);
  assert.ok(result.stdout.includes(testDbPath));
  assert.ok(statSync(testDbPath).isFile());
  assert.equal(
    statSync(defaultDbPath, { throwIfNoEntry: false })?.mtimeMs,
    defaultMtime,
    'default database must not be opened or changed by an isolated test',
  );
});
