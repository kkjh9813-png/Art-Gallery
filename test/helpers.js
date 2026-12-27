import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import sharp from 'sharp';
import { createApp } from '../server/app.js';
import { loadConfig } from '../server/config.js';

export async function startServer(t, { env = {}, ai } = {}) {
  const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'gallery-'));
  const config = loadConfig({ DATA_DIR: dataDir, MASTER_KEY: crypto.randomBytes(32).toString('hex'), ...env });
  const app = createApp(config, { ai });
  const server = await new Promise((resolve) => { const s = app.listen(0, '127.0.0.1', () => resolve(s)); });
  const base = `http://127.0.0.1:${server.address().port}`;
  t.after(() => {
    server.closeAllConnections();
    server.close();
    app.locals.context.db.close();
    fs.rmSync(dataDir, { recursive: true, force: true });
  });
  return { base, dataDir, db: app.locals.context.db, client: () => new Client(base) };
}

/** 쿠키를 기억하는 작은 브라우저 흉내 */
class Client {
  constructor(base) { this.base = base; this.cookie = ''; }
  async request(method, url, body, headers = {}) {
    const raw = Buffer.isBuffer(body);
    const res = await fetch(`${this.base}/api${url}`, {
      method,
      headers: {
        'X-Art-Gallery': '1',
        ...(this.cookie && { Cookie: this.cookie }),
        ...(body && { 'Content-Type': raw ? 'image/jpeg' : 'application/json' }),
        ...headers,
      },
      body: raw || !body ? body : JSON.stringify(body),
    });
    const cookie = res.headers.getSetCookie()[0];
    if (cookie) this.cookie = cookie.split(';')[0];
    const type = res.headers.get('content-type') || '';
    const data = type.includes('json') ? await res.json() : Buffer.from(await res.arrayBuffer());
    return { status: res.status, headers: res.headers, data, setCookie: cookie };
  }
  get(url) { return this.request('GET', url); }
  post(url, body, headers) { return this.request('POST', url, body, headers); }
  patch(url, body) { return this.request('PATCH', url, body); }
  put(url, body) { return this.request('PUT', url, body); }
  delete(url) { return this.request('DELETE', url); }
  async signup(email, password = 'correct-horse-1') {
    const res = await this.post('/auth/signup', { email, password });
    if (res.status !== 201) throw new Error(`가입 실패 ${res.status}`);
    return this;
  }
}

export const jpegWithGps = () => sharp({ create: { width: 800, height: 600, channels: 3, background: '#b04a2f' } })
  .withExif({ IFD0: { Make: 'SecretCamera' }, IFD3: { GPSLatitudeRef: 'N', GPSLatitude: '48/1 51/1 0/1' } })
  .jpeg().toBuffer();
