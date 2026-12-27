// 비밀번호는 원문을 저장하지 않고 scrypt 해시만 저장합니다.
import crypto from 'node:crypto';
import { promisify } from 'node:util';

const scrypt = promisify(crypto.scrypt);
const OPTIONS = { N: 2 ** 16, r: 8, p: 1, maxmem: 128 * 1024 * 1024 };

export async function hashPassword(password) {
  const salt = crypto.randomBytes(16);
  const hash = await scrypt(password.normalize('NFKC'), salt, 32, OPTIONS);
  return `${salt.toString('hex')}:${hash.toString('hex')}`;
}

export async function verifyPassword(password, stored) {
  const [salt, hash] = stored.split(':').map((part) => Buffer.from(part, 'hex'));
  const actual = await scrypt(password.normalize('NFKC'), salt, 32, OPTIONS);
  return crypto.timingSafeEqual(actual, hash);
}

// 없는 이메일로 로그인해도 걸리는 시간이 같도록 비교에 쓰는 가짜 해시
export const DUMMY_HASH = await hashPassword(crypto.randomBytes(16).toString('hex'));
