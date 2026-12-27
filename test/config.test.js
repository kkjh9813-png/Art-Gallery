import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { loadConfig } from '../server/config.js';
import { assertSameMasterKey } from '../server/security/crypto.js';

test('마스터 키는 두 형식을 받고, 없거나 바뀌면 시작하지 않는다', (t) => {
  const DATA_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'gallery-'));
  t.after(() => fs.rmSync(DATA_DIR, { recursive: true, force: true }));
  const load = (MASTER_KEY) => loadConfig({ DATA_DIR, MASTER_KEY, NODE_ENV: 'production' });
  const key = crypto.randomBytes(32);
  assert.deepEqual(load(key.toString('hex')).masterKey, key);
  assert.deepEqual(load(key.toString('base64')).masterKey, key);
  for (const bad of [undefined, 'short', key.toString('base64').slice(2)]) assert.throws(() => load(bad));

  assertSameMasterKey(load(key.toString('hex')));
  assertSameMasterKey(load(key.toString('base64')));
  assert.throws(() => assertSameMasterKey(load(crypto.randomBytes(32).toString('hex'))), /다릅니다/);
});
