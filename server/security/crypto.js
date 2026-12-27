// 사진 암호화(AES-256-GCM). 사용자마다 키가 다릅니다.
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

/** @param {string} context 파일이 바꿔치기되지 않았는지 확인하는 이름표(예: 사진 id) */
export function encrypt(key, plain, context) {
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  cipher.setAAD(Buffer.from(context));
  const body = Buffer.concat([cipher.update(plain), cipher.final()]);
  return Buffer.concat([iv, cipher.getAuthTag(), body]);
}

export function decrypt(key, sealed, context) {
  const data = Buffer.from(sealed);
  const decipher = crypto.createDecipheriv('aes-256-gcm', key, data.subarray(0, 12), { authTagLength: 16 });
  decipher.setAAD(Buffer.from(context));
  decipher.setAuthTag(data.subarray(12, 28));
  return Buffer.concat([decipher.update(data.subarray(28)), decipher.final()]);
}

export const createUserKey = (masterKey, userId) => encrypt(masterKey, crypto.randomBytes(32), `user:${userId}`);
export const openUserKey = (masterKey, user) => decrypt(masterKey, user.wrapped_key, `user:${user.id}`);

/**
 * 마스터 키가 처음 쓰던 것과 같은지 시작할 때 확인합니다.
 * 키가 바뀐 채로 운영하면 예전 사진이 열리지 않으므로 아예 시작하지 않습니다.
 */
export function assertSameMasterKey({ masterKey, dataDir }) {
  const file = path.join(dataDir, 'key-check');
  if (!fs.existsSync(file)) {
    fs.writeFileSync(file, encrypt(masterKey, Buffer.from('ok'), 'key-check'), { mode: 0o600 });
    return;
  }
  try {
    decrypt(masterKey, fs.readFileSync(file), 'key-check');
  } catch {
    throw new Error('MASTER_KEY가 이 데이터에 쓰던 키와 다릅니다. 처음에 보관한 키로 되돌려 주세요.');
  }
}
