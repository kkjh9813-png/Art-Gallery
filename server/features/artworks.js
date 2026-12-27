// 작품 정보(제목·작가·설명·메모·장소 연결)
import crypto from 'node:crypto';
import { Router } from 'express';
import { z } from 'zod';
import { getOwned, updateOwned } from '../db.js';
import { HttpError, id, localDateTime, parse, text } from '../lib/http.js';
import { exhibitionView, placeView } from './places.js';
import { photoView } from './photos.js';

const lines = z.array(text(500).min(1)).max(20);

// 앱에서 쓰는 이름 → DB 열 이름. 여기에 있는 것만 고칠 수 있습니다.
export const TEXT_FIELDS = {
  title: 'title', artist: 'artist', year: 'year', medium: 'medium', period: 'period',
  about: 'about', background: 'background', features: 'features', lookFor: 'look_for', labelText: 'label_text',
};

const editSchema = z.object({
  placeId: id.nullable(),
  exhibitionId: id.nullable(),
  takenAt: localDateTime.nullable(),
  title: text(300), artist: text(200), year: text(100), medium: text(200), period: text(200),
  about: text(5000), background: text(5000), features: lines, lookFor: lines,
  labelText: text(10000), note: text(5000),
}).partial();

export function artworkView(row, photos) {
  return {
    id: row.id, placeId: row.place_id, exhibitionId: row.exhibition_id, takenAt: row.taken_at,
    title: row.title, artist: row.artist, year: row.year, medium: row.medium, period: row.period,
    about: row.about, background: row.background,
    features: JSON.parse(row.features), lookFor: JSON.parse(row.look_for),
    labelText: row.label_text, note: row.note, confidence: row.confidence,
    photos: photos.map(photoView),
  };
}

export function loadArtwork(db, artworkId, userId) {
  const row = getOwned(db, 'artworks', artworkId, userId);
  const photos = db.prepare('SELECT * FROM photos WHERE artwork_id = ? AND user_id = ? ORDER BY created_at, rowid')
    .all(row.id, userId);
  return artworkView(row, photos);
}

/** 장소·전시가 모두 내 것이고 서로 맞는지 확인합니다. */
function resolveLocation(db, userId, placeId, exhibitionId) {
  if (exhibitionId) {
    const exhibition = getOwned(db, 'exhibitions', exhibitionId, userId);
    if (placeId && placeId !== exhibition.place_id) throw new HttpError(400, '전시회와 장소가 서로 다릅니다.');
    return { place_id: exhibition.place_id, exhibition_id: exhibition.id };
  }
  if (placeId) getOwned(db, 'places', placeId, userId);
  return { place_id: placeId || null, exhibition_id: null };
}

export function artworkRoutes({ db, photoStore }) {
  const router = Router();

  // 앱을 열 때 내 목록 전체를 한 번에 가져옵니다(사진 파일은 빼고 정보만).
  router.get('/library', (req, res) => {
    const mine = (table, order) => db.prepare(`SELECT * FROM ${table} WHERE user_id = ? ORDER BY ${order}`).all(req.user.id);
    const photos = Map.groupBy(mine('photos', 'created_at, rowid'), (p) => p.artwork_id);
    res.json({
      places: mine('places', 'name').map(placeView),
      exhibitions: mine('exhibitions', 'start_date DESC, title').map(exhibitionView),
      artworks: mine('artworks', 'taken_at DESC, rowid DESC').map((row) => artworkView(row, photos.get(row.id) ?? [])),
    });
  });

  router.post('/artworks', (req, res) => {
    const body = parse(editSchema.pick({ placeId: true, exhibitionId: true, takenAt: true }), req.body);
    const place = resolveLocation(db, req.user.id, body.placeId, body.exhibitionId);
    const newId = crypto.randomUUID();
    db.prepare('INSERT INTO artworks (id, user_id, place_id, exhibition_id, taken_at) VALUES (?, ?, ?, ?, ?)')
      .run(newId, req.user.id, place.place_id, place.exhibition_id, body.takenAt ?? null);
    res.status(201).json(loadArtwork(db, newId, req.user.id));
  });

  router.patch('/artworks/:id', (req, res) => {
    const row = getOwned(db, 'artworks', req.params.id, req.user.id);
    const body = parse(editSchema, req.body);
    const columns = {};
    if ('placeId' in body || 'exhibitionId' in body) {
      Object.assign(columns, resolveLocation(db, req.user.id, body.placeId, body.exhibitionId));
    }
    if ('takenAt' in body) columns.taken_at = body.takenAt;
    if ('note' in body) columns.note = body.note;

    const edited = new Set(JSON.parse(row.edited_fields));
    for (const [field, column] of Object.entries(TEXT_FIELDS)) {
      if (!(field in body)) continue;
      const value = Array.isArray(body[field]) ? JSON.stringify(body[field]) : body[field];
      if (value === row[column]) continue;
      columns[column] = value;
      // 직접 쓴 내용은 AI가 덮어쓰지 않고, 비우면 다시 AI에게 맡깁니다.
      if (value === '' || value === '[]') edited.delete(field); else edited.add(field);
    }
    columns.edited_fields = JSON.stringify([...edited]);
    updateOwned(db, 'artworks', row.id, req.user.id, columns);
    res.json(loadArtwork(db, row.id, req.user.id));
  });

  router.delete('/artworks/:id', async (req, res) => {
    const artwork = loadArtwork(db, req.params.id, req.user.id);
    db.prepare('DELETE FROM artworks WHERE id = ? AND user_id = ?').run(artwork.id, req.user.id);
    await Promise.all(artwork.photos.map((p) => photoStore.remove(req.user.id, p.id)));
    res.status(204).end();
  });

  return router;
}
