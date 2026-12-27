// 비밀번호 무작위 대입을 막는 횟수 제한(서버 메모리에 보관)
import { HttpError } from '../lib/http.js';

export function createRateLimiter({ max, windowMs }) {
  const hits = new Map();
  return {
    check(key) {
      const now = Date.now();
      if (hits.size > 10_000) for (const [k, v] of hits) if (v.reset < now) hits.delete(k);
      const entry = hits.get(key);
      if (!entry || entry.reset < now) {
        hits.set(key, { count: 1, reset: now + windowMs });
      } else if (++entry.count > max) {
        throw new HttpError(429, '시도가 너무 많습니다. 잠시 후 다시 시도해 주세요.');
      }
    },
    clear: (key) => hits.delete(key),
  };
}
