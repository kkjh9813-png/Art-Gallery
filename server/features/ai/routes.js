// AI 작품 설명과 명판 자동 구분. 사용자가 설정에서 동의했을 때만 동작합니다.
import express, { Router } from 'express';
import sharp from 'sharp';
import { z } from 'zod';
import { getOwned, updateOwned } from '../../db.js';
import { HttpError, parse } from '../../lib/http.js';
import { TEXT_FIELDS, loadArtwork } from '../artworks.js';

const MAX_PHOTOS = 6;

export function aiRoutes({ db, config, photoStore, ai }) {
  const router = Router();

  function requireAi(req, res, next) {
    if (!ai) throw new HttpError(503, 'AI 기능이 설정되지 않았습니다.', 'AI_UNAVAILABLE');
    if (!req.user.ai_consent) throw new HttpError(403, '설정에서 AI 사용에 먼저 동의해 주세요.', 'AI_CONSENT');
    next();
  }

  function useQuota(userId) {
    const day = new Date().toISOString().slice(0, 10);
    const result = db.prepare(`INSERT INTO ai_usage VALUES (?, ?, 1)
      ON CONFLICT (user_id, day) DO UPDATE SET count = count + 1 WHERE count < ?`).run(userId, day, config.aiDailyLimit);
    if (!result.changes) throw new HttpError(429, '오늘 쓸 수 있는 AI 횟수를 모두 썼습니다.', 'AI_LIMIT');
  }

  router.post('/artworks/:id/describe', requireAi, async (req, res) => {
    const userId = req.user.id;
    const artwork = loadArtwork(db, req.params.id, userId);
    if (!artwork.photos.length) throw new HttpError(400, '사진이 없는 작품입니다.');
    useQuota(userId);

    // 작품 → 명판 → 추가 컷 순서로 골라 보냅니다.
    const order = ['art', 'label', 'detail'];
    const chosen = artwork.photos.toSorted((a, b) => order.indexOf(a.kind) - order.indexOf(b.kind)).slice(0, MAX_PHOTOS);
    const photos = await Promise.all(chosen.map(async (p) => ({
      kind: p.kind,
      data: await sharp(await photoStore.read(req.user, p.id, 'full'))
        .resize(1568, 1568, { fit: 'inside', withoutEnlargement: true }).jpeg({ quality: 85 }).toBuffer(),
    })));

    const editedBefore = JSON.parse(getOwned(db, 'artworks', artwork.id, userId).edited_fields);
    const known = Object.fromEntries(editedBefore.map((field) => [field, artwork[field]]));
    const place = artwork.placeId ? getOwned(db, 'places', artwork.placeId, userId) : null;
    const exhibition = artwork.exhibitionId ? getOwned(db, 'exhibitions', artwork.exhibitionId, userId) : null;
    const result = await ai.describe({
      photos, known, place: [place?.city, place?.name, exhibition?.title].filter(Boolean).join(' · '),
    });

    // AI가 답하는 사이에 직접 고친 내용도 지켜 줍니다.
    const edited = JSON.parse(getOwned(db, 'artworks', artwork.id, userId).edited_fields);
    const columns = { confidence: result.confidence };
    for (const [field, column] of Object.entries(TEXT_FIELDS)) {
      if (edited.includes(field)) continue;
      const value = result[field];
      columns[column] = Array.isArray(value) ? JSON.stringify(value) : value ?? '';
    }
    updateOwned(db, 'artworks', artwork.id, userId, columns);
    res.json(loadArtwork(db, artwork.id, userId));
  });

  router.post('/ai/classify', requireAi, express.json({ limit: '10mb' }), async (req, res) => {
    const { images } = parse(z.object({ images: z.array(z.base64().max(700_000)).min(1).max(20) }), req.body);
    let buffers;
    try {
      buffers = await Promise.all(images.map((data) => sharp(Buffer.from(data, 'base64'))
        .resize(512, 512, { fit: 'inside', withoutEnlargement: true }).jpeg({ quality: 80 }).toBuffer()));
    } catch {
      throw new HttpError(415, '읽을 수 없는 사진입니다.');
    }
    useQuota(req.user.id);
    res.json({ kinds: await ai.classify(buffers) });
  });

  return router;
}
