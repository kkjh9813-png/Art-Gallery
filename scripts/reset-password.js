// 비밀번호를 잊었을 때 서버 관리자가 새로 정해 주는 도구
// 사용법: npm run reset-password -- 이메일
import crypto from 'node:crypto';
import { loadConfig } from '../server/config.js';
import { openDb } from '../server/db.js';
import { hashPassword } from '../server/security/passwords.js';

const email = process.argv[2]?.trim().toLowerCase();
if (!email) {
  console.error('사용법: npm run reset-password -- 이메일');
  process.exit(1);
}
const db = openDb(loadConfig().dbFile);
const user = db.prepare('SELECT id FROM users WHERE email = ?').get(email);
if (!user) {
  console.error('가입되지 않은 이메일입니다.');
  process.exit(1);
}
const password = crypto.randomBytes(12).toString('base64url');
db.prepare('UPDATE users SET password_hash = ? WHERE id = ?').run(await hashPassword(password), user.id);
db.prepare('DELETE FROM sessions WHERE user_id = ?').run(user.id);
console.log(`임시 비밀번호: ${password}\n로그인한 뒤 설정에서 바로 바꿔 주세요.`);
