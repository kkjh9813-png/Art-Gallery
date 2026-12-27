// 사진 암호화(AES-256-GCM). 사용자마다 키가 다릅니다.
import crypto from 'node:crypto';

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
