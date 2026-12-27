import assert from 'node:assert/strict';
import { test } from 'node:test';
import sharp from 'sharp';
import { jpegWithGps, startServer } from './helpers.js';

const answer = {
  confidence: 'label', title: '별이 빛나는 밤', artist: '빈센트 반 고흐', year: '1889', medium: '캔버스에 유채', period: null,
  about: '설명', background: null, features: ['소용돌이'], lookFor: ['가까이서 붓질 보기'], labelText: 'The Starry Night',
};

test('AI 설명은 동의해야 동작하고, 위치 정보 없는 사진만 보내며, 직접 고친 내용을 지킨다', async (t) => {
  const calls = [];
  const ai = { describe: async (input) => { calls.push(input); return answer; }, classify: async (b) => b.map(() => 'label') };
  const { client } = await startServer(t, { ai, env: { AI_DAILY_LIMIT: '2' } });
  const me = await client().signup('a@example.com');
  const art = (await me.post('/artworks', {})).data;
  await me.post(`/artworks/${art.id}/photos?kind=label`, await jpegWithGps());
  await me.post(`/artworks/${art.id}/photos?kind=art`, await jpegWithGps());

  const refused = await me.post(`/artworks/${art.id}/describe`);
  assert.equal(refused.status, 403);
  assert.equal(refused.data.code, 'AI_CONSENT');
  assert.equal(calls.length, 0);

  await me.patch('/auth/me', { aiConsent: true });
  await me.patch(`/artworks/${art.id}`, { title: '내가 쓴 제목' });
  const done = (await me.post(`/artworks/${art.id}/describe`)).data;
  assert.equal(done.title, '내가 쓴 제목');
  assert.equal(done.artist, '빈센트 반 고흐');
  assert.equal(done.period, '');
  assert.deepEqual(done.lookFor, ['가까이서 붓질 보기']);
  assert.deepEqual(calls[0].known, { title: '내가 쓴 제목' });
  assert.deepEqual(calls[0].photos.map((p) => p.kind), ['art', 'label']);
  for (const p of calls[0].photos) assert.equal((await sharp(p.data).metadata()).exif, undefined);

  const images = [(await jpegWithGps()).toString('base64')];
  assert.deepEqual((await me.post('/ai/classify', { images })).data.kinds, ['label']);
  assert.equal((await me.post(`/artworks/${art.id}/describe`)).status, 429, '하루 한도');
});

test('AI 키가 없으면 그 사실을 알려 준다', async (t) => {
  const { client } = await startServer(t);
  const me = await client().signup('a@example.com');
  const art = (await me.post('/artworks', {})).data;
  assert.equal((await me.get('/auth/me')).data.aiAvailable, false);
  assert.equal((await me.post(`/artworks/${art.id}/describe`)).data.code, 'AI_UNAVAILABLE');
});

test('장소와 전시회로 분류하고, 전시회를 지워도 작품은 남는다', async (t) => {
  const { client } = await startServer(t);
  const me = await client().signup('a@example.com');
  const place = (await me.post('/places', { name: '리움미술관', city: '서울' })).data;
  assert.equal((await me.post('/places', { name: '리움미술관', city: '서울' })).data.id, place.id);
  const ex = (await me.post('/exhibitions', { placeId: place.id, title: '기획전', startDate: '2025-05-01', endDate: '2025-08-01' })).data;
  const art = (await me.post('/artworks', { exhibitionId: ex.id })).data;
  assert.equal(art.placeId, place.id);
  await me.delete(`/exhibitions/${ex.id}`);
  const left = (await me.get('/library')).data.artworks[0];
  assert.deepEqual([left.placeId, left.exhibitionId], [place.id, null]);
});

test('잘못된 입력을 거부한다', async (t) => {
  const { client } = await startServer(t);
  const me = await client().signup('a@example.com');
  const place = (await me.post('/places', { name: 'A' })).data;
  assert.equal((await me.post('/exhibitions', { placeId: place.id, title: 'x', startDate: '2025-05-02', endDate: '2025-05-01' })).status, 400);
  assert.equal((await me.post('/artworks', { takenAt: '2025-02-31T10:00:00' })).status, 400);
  assert.equal((await me.post('/artworks', { takenAt: '2025-13-01T10:00:00' })).status, 400);
  const art = (await me.post('/artworks', {})).data;
  assert.equal((await me.post(`/artworks/${art.id}/photos?kind=art`, Buffer.from('<script>'))).status, 415);
  const svg = Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="9" height="9"/>');
  assert.equal((await me.post(`/artworks/${art.id}/photos?kind=art`, svg)).status, 415);
  assert.equal((await me.get('/library')).data.artworks[0].photos.length, 0);
});
