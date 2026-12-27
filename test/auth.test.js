import assert from 'node:assert/strict';
import { test } from 'node:test';
import { startServer } from './helpers.js';

test('쿠키는 스크립트가 읽을 수 없고 다른 사이트로 전송되지 않는다', async (t) => {
  const { client, db } = await startServer(t, { env: { NODE_ENV: 'production' } });
  const res = await client().post('/auth/signup', { email: 'A@Example.com', password: 'correct-horse-1' });
  assert.match(res.setCookie, /^__Host-session=/);
  for (const flag of [/HttpOnly/, /Secure/, /SameSite=Strict/]) assert.match(res.setCookie, flag);
  const token = res.setCookie.split(';')[0].split('=')[1];
  assert.notEqual(db.prepare('SELECT token_hash FROM sessions').get().token_hash, token);
  assert.equal(db.prepare('SELECT email FROM users').get().email, 'a@example.com');
});

test('로그아웃하거나 비밀번호를 바꾸면 이전 로그인은 끊긴다', async (t) => {
  const { client } = await startServer(t);
  const phone = await client().signup('a@example.com');
  const stolen = phone.cookie;
  const laptop = client();
  assert.equal((await laptop.post('/auth/login', { email: 'a@example.com', password: 'correct-horse-1' })).status, 200);
  assert.equal((await laptop.post('/auth/password', { current: 'correct-horse-1', next: 'another-horse-2' })).status, 204);
  assert.equal((await phone.get('/library')).status, 401);
  assert.equal((await laptop.get('/library')).status, 200);
  const old = laptop.cookie;
  await laptop.post('/auth/logout');
  for (const cookie of [stolen, old]) {
    const attacker = client();
    attacker.cookie = cookie;
    assert.equal((await attacker.get('/library')).status, 401);
  }
});

test('비밀번호를 계속 틀리면 잠시 막힌다', async (t) => {
  const { client } = await startServer(t);
  await client().signup('a@example.com');
  const statuses = [];
  for (let i = 0; i < 10; i++) statuses.push((await client().post('/auth/login', { email: 'a@example.com', password: `nope${i}` })).status);
  assert.equal(statuses[0], 401);
  assert.equal(statuses.at(-1), 429);
});

test('다른 사이트에서 온 요청과 가입 코드 없는 가입을 거부한다', async (t) => {
  const { base, client } = await startServer(t, { env: { SIGNUP_CODE: 'museum' } });
  const body = { email: 'a@example.com', password: 'correct-horse-1' };
  const forged = await fetch(`${base}/api/auth/signup`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ ...body, code: 'museum' }),
  });
  assert.equal(forged.status, 403);
  assert.equal((await client().post('/auth/signup', body)).status, 403);
  assert.equal((await client().post('/auth/signup', { ...body, code: 'museum' })).status, 201);
});

test('서버 파일은 웹으로 열리지 않는다', async (t) => {
  const { base } = await startServer(t);
  for (const url of ['/data/gallery.db', '/.env', '/server/app.js', '/vendor/..%2f..%2fpackage.json', '/%2e%2e/package.json']) {
    assert.equal((await fetch(base + url)).status, 404, url);
  }
});

test('IP를 바꿔 가며 한 계정을 노려도 막힌다', async (t) => {
  const { client } = await startServer(t, { env: { TRUST_PROXY: '1' } });
  let last;
  for (let i = 0; i < 31; i++) {
    last = await client().post('/auth/login', { email: 'a@example.com', password: 'x' }, { 'X-Forwarded-For': `10.0.0.${i}` });
  }
  assert.equal(last.status, 429);
});

test('상태 확인 주소는 로그인 없이 열리고 정보를 담지 않는다', async (t) => {
  const { base } = await startServer(t);
  const res = await fetch(`${base}/healthz`);
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { ok: true });
});
