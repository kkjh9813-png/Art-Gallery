// 기능들을 하나로 연결하는 곳. 새 기능을 만들면 여기에 한 줄만 추가하면 됩니다.
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import express from 'express';
import { openDb } from './db.js';
import { HttpError, errorHandler } from './lib/http.js';
import { assertSameMasterKey } from './security/crypto.js';
import { noStore, sameOriginOnly, securityHeaders } from './security/headers.js';
import { createSessions } from './security/sessions.js';
import { createPhotoStore } from './features/photo-store.js';
import { authRoutes } from './features/auth.js';
import { artworkRoutes } from './features/artworks.js';
import { photoRoutes } from './features/photos.js';
import { placeRoutes } from './features/places.js';
import { aiRoutes } from './features/ai/routes.js';
import { createAiClient } from './features/ai/client.js';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');

// 브라우저에서 쓰는 외부 라이브러리. 외부 CDN 대신 우리 서버에서 직접 제공합니다.
const VENDOR = {
  'leaflet.js': 'leaflet/dist/leaflet.js',
  'leaflet.css': 'leaflet/dist/leaflet.css',
  'markercluster.js': 'leaflet.markercluster/dist/leaflet.markercluster-global.js',
  'topojson.js': 'topojson-client/dist/topojson-client.min.js',
  'exifr.js': 'exifr/dist/lite.esm.js',
  'world.json': 'world-atlas/countries-50m.json',
};

/** @param {{ai?: object}} overrides 테스트에서 가짜 AI를 넣을 때 사용 */
export function createApp(config, overrides = {}) {
  assertSameMasterKey(config);
  const ai = overrides.ai ?? (config.anthropicKey ? createAiClient(config) : null);
  const context = {
    config: { ...config, aiAvailable: Boolean(ai) },
    db: openDb(config.dbFile),
    photoStore: createPhotoStore(config),
    ai,
  };
  context.sessions = createSessions(context);

  const app = express();
  app.disable('x-powered-by');
  app.set('trust proxy', config.trustProxy);
  app.use(securityHeaders(config));

  // 호스팅 서비스가 서버가 살아 있는지 확인하는 주소. 개인 정보는 담지 않습니다.
  app.get('/healthz', noStore, (req, res) => {
    context.db.prepare('SELECT 1').get();
    res.json({ ok: true });
  });

  const api = express.Router();
  api.use(noStore, sameOriginOnly);
  const json = express.json({ limit: '200kb' });
  // 큰 요청을 받는 자동 분류만 자체 한도를 씁니다.
  api.use((req, res, next) => (req.path === '/ai/classify' ? next() : json(req, res, next)));
  api.use('/auth', authRoutes(context));
  api.use(context.sessions.requireUser); // 이 아래는 모두 로그인 필수
  api.use(artworkRoutes(context));
  api.use(photoRoutes(context));
  api.use(placeRoutes(context));
  api.use(aiRoutes(context));
  api.use(() => { throw new HttpError(404, '찾을 수 없습니다.'); });
  app.use('/api', api);

  app.get('/vendor/:file', (req, res) => {
    if (!Object.hasOwn(VENDOR, req.params.file)) throw new HttpError(404, '찾을 수 없습니다.');
    res.sendFile(path.join(root, 'node_modules', VENDOR[req.params.file]), { maxAge: '1d' });
  });
  app.use(express.static(path.join(root, 'public'), { cacheControl: false, setHeaders: (res) => res.set('Cache-Control', 'no-cache') }));
  app.use(() => { throw new HttpError(404, '찾을 수 없습니다.'); });
  app.use(errorHandler);

  app.locals.context = context;
  return app;
}
