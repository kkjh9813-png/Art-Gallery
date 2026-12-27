// 사진 올리기 · 보기 · 분류(작품/명판/추가 컷)
import crypto from 'node:crypto';
import express, { Router } from 'express';
import { z } from 'zod';
import { getOwned, updateOwned } from '../db.js';
import { HttpError, id, localDateTime, parse } from '../lib/http.js';
import { SIZES } from './photo-store.js';

const kind = z.enum(['art', 'label', 'detail']);
const uploadSchema = z.object({
  kind,
  takenAt: localDateTime.optional(),
  timeSource: z.enum(['exif', 'file', 'none']).default('none'),
});

export const photoView = (row) => ({
  id: row.id, artworkId: row.artwork_id, kind: row.kind, takenAt: row.taken_at, timeSource: row.time_source,
  width: row.width, height: row.height,
});

export function photoRoutes({ db, config, photoStore }) {
  const router = Router();

  router.post('/artworks/:id/photos',
    express.raw({ type: ['image/jpeg', 'image/png', 'image/webp'], limit: config.maxUploadBytes }),
    async (req, res) => {
      const artwork = getOwned(db, 'artworks', req.params.id, req.user.id);
      const info = parse(uploadSchema, req.query);
      if (!Buffer.isBuffer(req.body) || !req.body.length) {
        throw new HttpError(415, 'JPG, PNG, WebP 사진만 올릴 수 있습니다.');
      }
      const photoId = crypto.randomUUID();
      try {
        const size = await photoStore.save(req.user, photoId, req.body);
        db.prepare(`INSERT INTO photos (id, user_id, artwork_id, kind, taken_at, time_source, width, height, created_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`)
          .run(photoId, req.user.id, artwork.id, info.kind, info.takenAt ?? null, info.timeSource, size.width, size.height, Date.now());
      } catch (err) {
        await photoStore.remove(req.user.id, photoId);
        throw err;
      }
      res.status(201).json(photoView(getOwned(db, 'photos', photoId, req.user.id)));
    });

  // 사진 주소를 알아내도 주인이 로그인한 상태가 아니면 볼 수 없습니다.
  router.get('/photos/:id/:size', async (req, res) => {
    if (!SIZES.includes(req.params.size)) throw new HttpError(404, '찾을 수 없습니다.');
    const photo = getOwned(db, 'photos', req.params.id, req.user.id);
    res.type('image/jpeg').send(await photoStore.read(req.user, photo.id, req.params.size));
  });

  router.patch('/photos/:id', (req, res) => {
    const photo = getOwned(db, 'photos', req.params.id, req.user.id);
    const body = parse(z.object({ kind, artworkId: id }).partial(), req.body);
    const columns = {};
    if (body.kind) columns.kind = body.kind;
    if (body.artworkId) columns.artwork_id = getOwned(db, 'artworks', body.artworkId, req.user.id).id;
    updateOwned(db, 'photos', photo.id, req.user.id, columns);
    res.json(photoView(getOwned(db, 'photos', photo.id, req.user.id)));
  });

  router.delete('/photos/:id', async (req, res) => {
    const photo = getOwned(db, 'photos', req.params.id, req.user.id);
    db.prepare('DELETE FROM photos WHERE id = ? AND user_id = ?').run(photo.id, req.user.id);
    await photoStore.remove(req.user.id, photo.id);
    res.status(204).end();
  });

  return router;
}
