// 장소(미술관·전시장)와 전시회
import crypto from 'node:crypto';
import { Router } from 'express';
import { z } from 'zod';
import { getOwned, updateOwned } from '../db.js';
import { HttpError, dateOnly, id, parse, text } from '../lib/http.js';

const placeSchema = z.object({
  name: text(200).min(1),
  country: text(100).default(''),
  city: text(100).default(''),
  lat: z.number().min(-90).max(90).nullable().default(null),
  lng: z.number().min(-180).max(180).nullable().default(null),
}).refine((p) => (p.lat === null) === (p.lng === null), { path: ['위치'] });

const exhibitionSchema = z.object({
  placeId: id,
  title: text(300).min(1),
  startDate: dateOnly.nullable().default(null),
  endDate: dateOnly.nullable().default(null),
}).refine((e) => !e.startDate || !e.endDate || e.startDate <= e.endDate, { path: ['기간'] });

export const placeView = (row) => ({
  id: row.id, name: row.name, country: row.country, city: row.city, lat: row.lat, lng: row.lng,
});
export const exhibitionView = (row) => ({
  id: row.id, placeId: row.place_id, title: row.title, startDate: row.start_date, endDate: row.end_date,
});

export function placeRoutes({ db }) {
  const router = Router();

  router.post('/places', (req, res) => {
    const p = parse(placeSchema, req.body);
    // 같은 장소를 또 만들면 새로 만들지 않고 기존 것을 씁니다.
    const same = db.prepare('SELECT * FROM places WHERE user_id = ? AND name = ? AND city = ?')
      .get(req.user.id, p.name, p.city);
    if (same) return res.json(placeView(same));
    const newId = crypto.randomUUID();
    db.prepare('INSERT INTO places (id, user_id, name, country, city, lat, lng) VALUES (?, ?, ?, ?, ?, ?, ?)')
      .run(newId, req.user.id, p.name, p.country, p.city, p.lat, p.lng);
    res.status(201).json(placeView(getOwned(db, 'places', newId, req.user.id)));
  });

  router.put('/places/:id', (req, res) => {
    const row = getOwned(db, 'places', req.params.id, req.user.id);
    updateOwned(db, 'places', row.id, req.user.id, parse(placeSchema, req.body));
    res.json(placeView(getOwned(db, 'places', row.id, req.user.id)));
  });

  router.delete('/places/:id', (req, res) => {
    const row = getOwned(db, 'places', req.params.id, req.user.id);
    db.prepare('DELETE FROM places WHERE id = ? AND user_id = ?').run(row.id, req.user.id);
    res.status(204).end();
  });

  router.post('/exhibitions', (req, res) => {
    const e = parse(exhibitionSchema, req.body);
    getOwned(db, 'places', e.placeId, req.user.id);
    const same = db.prepare(
      'SELECT * FROM exhibitions WHERE user_id = ? AND place_id = ? AND title = ? AND start_date IS ? AND end_date IS ?',
    ).get(req.user.id, e.placeId, e.title, e.startDate, e.endDate);
    if (same) return res.json(exhibitionView(same));
    const newId = crypto.randomUUID();
    db.prepare('INSERT INTO exhibitions (id, user_id, place_id, title, start_date, end_date) VALUES (?, ?, ?, ?, ?, ?)')
      .run(newId, req.user.id, e.placeId, e.title, e.startDate, e.endDate);
    res.status(201).json(exhibitionView(getOwned(db, 'exhibitions', newId, req.user.id)));
  });

  router.put('/exhibitions/:id', (req, res) => {
    const row = getOwned(db, 'exhibitions', req.params.id, req.user.id);
    const e = parse(exhibitionSchema, req.body);
    if (e.placeId !== row.place_id) throw new HttpError(400, '전시회의 장소는 바꿀 수 없습니다.');
    updateOwned(db, 'exhibitions', row.id, req.user.id, { title: e.title, start_date: e.startDate, end_date: e.endDate });
    res.json(exhibitionView(getOwned(db, 'exhibitions', row.id, req.user.id)));
  });

  router.delete('/exhibitions/:id', (req, res) => {
    const row = getOwned(db, 'exhibitions', req.params.id, req.user.id);
    db.prepare('DELETE FROM exhibitions WHERE id = ? AND user_id = ?').run(row.id, req.user.id);
    res.status(204).end();
  });

  return router;
}
