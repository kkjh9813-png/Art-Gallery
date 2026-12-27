// 로그인 상태 관리. 쿠키에는 무작위 토큰만, DB에는 그 해시만 둡니다.
import crypto from 'node:crypto';
import { HttpError } from '../lib/http.js';

const sha256 = (value) => crypto.createHash('sha256').update(value).digest('hex');

export function createSessions({ db, config }) {
  const cookieName = config.production ? '__Host-session' : 'session';
  const cookieOptions = { httpOnly: true, sameSite: 'strict', secure: config.production, path: '/' };

  const readToken = (req) => {
    for (const part of (req.headers.cookie || '').split(';')) {
      const [name, value] = part.trim().split('=');
      if (name === cookieName) return value;
    }
    return null;
  };

  return {
    start(res, userId) {
      const now = Date.now();
      const maxAge = config.sessionDays * 86_400_000;
      const token = crypto.randomBytes(32).toString('base64url');
      db.prepare('DELETE FROM sessions WHERE expires_at < ?').run(now);
      db.prepare('INSERT INTO sessions VALUES (?, ?, ?)').run(sha256(token), userId, now + maxAge);
      res.cookie(cookieName, token, { ...cookieOptions, maxAge });
    },
    end(req, res) {
      const token = readToken(req);
      if (token) db.prepare('DELETE FROM sessions WHERE token_hash = ?').run(sha256(token));
      res.clearCookie(cookieName, cookieOptions);
      res.set('Clear-Site-Data', '"cache"');
    },
    endAll(userId) {
      db.prepare('DELETE FROM sessions WHERE user_id = ?').run(userId);
    },
    /** 로그인한 사람만 통과시키고 req.user를 채웁니다. */
    requireUser(req, res, next) {
      const token = readToken(req);
      const user = token && db.prepare(
        'SELECT u.* FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token_hash = ? AND s.expires_at > ?',
      ).get(sha256(token), Date.now());
      if (!user) throw new HttpError(401, '로그인이 필요합니다.');
      req.user = user;
      next();
    },
  };
}
