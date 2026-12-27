// 다른 사용자에게 자료가 절대 보이지 않는지 확인합니다.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { test } from 'node:test';
import sharp from 'sharp';
import { jpegWithGps, startServer } from './helpers.js';

async function setup(t) {
  const server = await startServer(t);
  const alice = await server.client().signup('alice@example.com');
  const bob = await server.client().signup('bob@example.com');
  const place = (await alice.post('/places', { name: '오르세 미술관', city: '파리', country: '프랑스', lat: 48.86, lng: 2.3266 })).data;
  const exhibition = (await alice.post('/exhibitions', { placeId: place.id, title: '특별전', startDate: '2025-01-01', endDate: '2025-03-01' })).data;
  const artwork = (await alice.post('/artworks', { exhibitionId: exhibition.id, takenAt: '2025-02-01T14:30:00' })).data;
  const upload = await alice.post(`/artworks/${artwork.id}/photos?kind=art&takenAt=2025-02-01T14:30:00&timeSource=exif`, await jpegWithGps());
  assert.equal(upload.status, 201);
  return { ...server, alice, bob, place, exhibition, artwork, photo: upload.data };
}

test('다른 사용자는 어떤 방법으로도 내 자료를 보거나 바꿀 수 없다', async (t) => {
  const { alice, bob, place, exhibition, artwork, photo } = await setup(t);
  const bobArt = (await bob.post('/artworks', {})).data;
  const bobPhoto = (await bob.post(`/artworks/${bobArt.id}/photos?kind=art`, await jpegWithGps())).data;

  const attempts = [
    bob.get(`/photos/${photo.id}/full`),
    bob.get(`/photos/${photo.id}/thumb`),
    bob.patch(`/photos/${photo.id}`, { kind: 'label' }),
    bob.patch(`/photos/${bobPhoto.id}`, { artworkId: artwork.id }),
    bob.delete(`/photos/${photo.id}`),
    bob.patch(`/artworks/${artwork.id}`, { title: '훔침' }),
    bob.patch(`/artworks/${bobArt.id}`, { placeId: place.id }),
    bob.patch(`/artworks/${bobArt.id}`, { exhibitionId: exhibition.id }),
    bob.post('/artworks', { placeId: place.id }),
    bob.post(`/artworks/${artwork.id}/photos?kind=art`, await jpegWithGps()),
    bob.delete(`/artworks/${artwork.id}`),
    bob.put(`/places/${place.id}`, { name: 'x' }),
    bob.delete(`/places/${place.id}`),
    bob.post('/exhibitions', { placeId: place.id, title: 'x' }),
    bob.put(`/exhibitions/${exhibition.id}`, { placeId: place.id, title: 'x' }),
    bob.delete(`/exhibitions/${exhibition.id}`),
  ];
  for (const [i, res] of (await Promise.all(attempts)).entries()) assert.equal(res.status, 404, `시도 ${i}`);

  const bobLibrary = (await bob.get('/library')).data;
  assert.deepEqual([bobLibrary.places, bobLibrary.exhibitions, bobLibrary.artworks.map((a) => a.id)], [[], [], [bobArt.id]]);
  const mine = (await alice.get('/library')).data.artworks;
  assert.equal(mine.length, 1);
  assert.equal(mine[0].placeId, place.id);
  assert.equal(mine[0].photos.length, 1);
});

test('로그인하지 않으면 모든 자료가 막힌다', async (t) => {
  const { client, artwork, photo } = await setup(t);
  const anyone = client();
  for (const url of ['/library', `/photos/${photo.id}/full`, `/photos/${photo.id}/thumb`]) {
    assert.equal((await anyone.get(url)).status, 401);
  }
  assert.equal((await anyone.delete(`/artworks/${artwork.id}`)).status, 401);
  assert.equal((await anyone.post(`/artworks/${artwork.id}/describe`)).status, 401);
});

test('사진은 암호화되어 저장되고, 위치·기기 정보가 지워지며, 캐시되지 않는다', async (t) => {
  const { alice, dataDir, photo } = await setup(t);
  const original = await jpegWithGps();
  assert.ok((await sharp(original).metadata()).exif, '원본에는 EXIF가 있어야 의미 있는 테스트');

  const dir = path.join(dataDir, 'photos');
  const files = fs.readdirSync(dir, { recursive: true, withFileTypes: true }).filter((f) => f.isFile());
  assert.equal(files.length, 2);
  for (const f of files) {
    await assert.rejects(sharp(path.join(f.parentPath, f.name)).metadata(), '디스크의 파일은 사진으로 열리면 안 된다');
  }
  const res = await alice.get(`/photos/${photo.id}/full`);
  assert.equal(res.status, 200);
  assert.match(res.headers.get('cache-control'), /no-store/);
  const meta = await sharp(res.data).metadata();
  assert.equal(meta.width, 800);
  assert.equal(meta.exif, undefined);
});

test('암호화된 파일이 바꿔치기되면 열리지 않는다', async (t) => {
  const { alice, dataDir, artwork, photo } = await setup(t);
  const other = (await alice.post(`/artworks/${artwork.id}/photos?kind=label`, await jpegWithGps())).data;
  const dir = path.join(dataDir, 'photos', fs.readdirSync(path.join(dataDir, 'photos'))[0]);
  fs.copyFileSync(path.join(dir, `${other.id}.full`), path.join(dir, `${photo.id}.full`));
  assert.equal((await alice.get(`/photos/${photo.id}/full`)).status, 500);
});

test('작품을 지우거나 탈퇴하면 파일까지 사라진다', async (t) => {
  const { alice, bob, dataDir, artwork, photo, db } = await setup(t);
  const files = () => fs.readdirSync(path.join(dataDir, 'photos'), { recursive: true }).filter((f) => /full|thumb/.test(f));
  await alice.delete(`/artworks/${artwork.id}`);
  assert.equal(files().length, 0);
  assert.equal((await alice.get(`/photos/${photo.id}/full`)).status, 404);

  const again = (await alice.post('/artworks', {})).data;
  await alice.post(`/artworks/${again.id}/photos?kind=art`, await jpegWithGps());
  assert.equal((await alice.post('/auth/delete-account', { password: 'wrong' })).status, 403);
  assert.equal((await alice.post('/auth/delete-account', { password: 'correct-horse-1' })).status, 204);
  assert.equal(files().length, 0);
  for (const table of ['places', 'exhibitions', 'artworks', 'photos']) {
    assert.equal(db.prepare(`SELECT COUNT(*) AS n FROM ${table}`).get().n, 0, table);
  }
  assert.equal((await bob.get('/library')).status, 200);
});
