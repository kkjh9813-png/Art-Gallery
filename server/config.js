// 환경 변수로 정하는 설정을 한곳에 모아 둔 파일입니다.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

export function loadConfig(env = process.env) {
  const production = env.NODE_ENV === 'production';
  const dataDir = path.resolve(env.DATA_DIR || './data');
  fs.mkdirSync(dataDir, { recursive: true, mode: 0o700 });

  return {
    production,
    dataDir,
    photoDir: path.join(dataDir, 'photos'),
    dbFile: path.join(dataDir, 'gallery.db'),
    port: Number(env.PORT) || 3000,
    trustProxy: Number(env.TRUST_PROXY) || 0,
    masterKey: loadMasterKey(env.MASTER_KEY, dataDir, production),
    signupCode: env.SIGNUP_CODE || '',
    anthropicKey: env.ANTHROPIC_API_KEY || '',
    aiModel: env.AI_MODEL || 'claude-opus-5-6',
    aiDailyLimit: Number(env.AI_DAILY_LIMIT) || 50,
    sessionDays: 30,
    maxUploadBytes: 30 * 1024 * 1024,
  };
}

function loadMasterKey(value, dataDir, production) {
  if (value) {
    // 16진수(npm run make-key) 또는 base64(호스팅 서비스가 자동으로 만든 값) 모두 32바이트여야 합니다.
    if (/^[0-9a-f]{64}$/i.test(value)) return Buffer.from(value, 'hex');
    if (/^[A-Za-z0-9+/]{43}=$/.test(value)) return Buffer.from(value, 'base64');
    throw new Error('MASTER_KEY 형식이 맞지 않습니다. `npm run make-key`로 만드세요.');
  }
  if (production) {
    throw new Error('운영 환경에서는 MASTER_KEY가 꼭 필요합니다. `npm run make-key`로 만드세요.');
  }
  const file = path.join(dataDir, 'master.key');
  if (!fs.existsSync(file)) {
    fs.writeFileSync(file, crypto.randomBytes(32).toString('hex'), { mode: 0o600 });
  }
  return Buffer.from(fs.readFileSync(file, 'utf8').trim(), 'hex');
}
