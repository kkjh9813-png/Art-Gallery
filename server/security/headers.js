// 브라우저에게 알려 주는 보안 규칙
import { HttpError } from '../lib/http.js';

const CSP = [
  "default-src 'none'",
  "script-src 'self'",
  "style-src 'self'",
  "connect-src 'self'",
  "manifest-src 'self'",
  // 지도 그림 조각만 외부(OpenStreetMap)에서 받아옵니다.
  "img-src 'self' blob: data: https://tile.openstreetmap.org",
  "base-uri 'none'",
  "form-action 'self'",
  "frame-ancestors 'none'",
].join('; ');

export function securityHeaders(config) {
  return (req, res, next) => {
    res.set({
      'Content-Security-Policy': CSP,
      'X-Content-Type-Options': 'nosniff',
      'X-Frame-Options': 'DENY',
      'Referrer-Policy': 'strict-origin-when-cross-origin',
      'Cross-Origin-Resource-Policy': 'same-origin',
      'Cross-Origin-Opener-Policy': 'same-origin',
      'Permissions-Policy': 'geolocation=(), microphone=(), camera=()',
      'X-Robots-Tag': 'noindex, nofollow',
    });
    if (config.production) res.set('Strict-Transport-Security', 'max-age=31536000');
    next();
  };
}

/** 개인 자료이므로 브라우저·프록시 어디에도 저장하지 않게 합니다. */
export function noStore(req, res, next) {
  res.set('Cache-Control', 'private, no-store');
  next();
}

/** 다른 사이트가 내 로그인 상태를 이용해 요청을 보내는 것(CSRF)을 막습니다. */
export function sameOriginOnly(req, res, next) {
  if (['GET', 'HEAD'].includes(req.method)) return next();
  // 우리 앱만 붙이는 헤더. 다른 사이트의 폼이나 스크립트는 이 헤더를 붙일 수 없습니다.
  if (req.get('X-Art-Gallery') !== '1') throw new HttpError(403, '허용되지 않은 요청입니다.');
  next();
}
