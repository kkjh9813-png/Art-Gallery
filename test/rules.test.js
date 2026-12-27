// 화면에서 쓰는 분류 규칙
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { EMPTY_FILTER, filterArtworks } from '../public/js/features/library/filter.js';
import { nearest } from '../public/js/features/places/nearest.js';
import { bundlePhotos } from '../public/js/features/upload/bundle.js';
import { groupVisits } from '../public/js/features/visits/visits.js';
import { MUSEUMS } from '../public/js/data/museums.js';
import { formatDateTime } from '../public/js/core/format.js';

const kinds = (list) => bundlePhotos(list.map((kind) => ({ kind }))).map((b) => b.map((p) => p.kind).join('+'));

test('명판과 추가 컷은 앞 작품에, 맨 앞 명판은 다음 작품에 붙는다', () => {
  assert.deepEqual(kinds(['art', 'label', 'art', 'detail', 'label']), ['art+label', 'art+detail+label']);
  assert.deepEqual(kinds(['label', 'art', 'art']), ['label+art', 'art']);
  assert.deepEqual(kinds(['label']), ['label']);
});

test('국가·도시·전시·기간·검색으로 거른다', () => {
  const places = [{ id: 'p1', country: '프랑스', city: '파리', name: '오르세' }, { id: 'p2', country: '대한민국', city: '서울', name: '리움' }];
  const art = [
    { id: 1, placeId: 'p1', exhibitionId: null, takenAt: '2025-08-09T10:00:00', title: '수련', artist: '모네' },
    { id: 2, placeId: 'p2', exhibitionId: 'e1', takenAt: '2025-09-01T10:00:00', title: '달항아리', labelText: 'White Porcelain' },
    { id: 3, placeId: null, exhibitionId: null, takenAt: null, title: '' },
  ];
  const run = (f) => filterArtworks(art, places, { ...EMPTY_FILTER, ...f }).map((a) => a.id);
  assert.deepEqual(run({}), [1, 2, 3]);
  assert.deepEqual(run({ country: '프랑스' }), [1]);
  assert.deepEqual(run({ exhibitionId: 'e1' }), [2]);
  assert.deepEqual(run({ exhibitionId: 'permanent' }), [1, 3]);
  assert.deepEqual(run({ placeId: 'none' }), [3]);
  assert.deepEqual(run({ from: '2025-09-01', to: '2025-09-01' }), [2]);
  assert.deepEqual(run({ text: 'porcelain 서울' }), [2]);
});

test('같은 날 같은 곳은 한 번의 방문이다', () => {
  const visits = groupVisits([
    { takenAt: '2025-08-09T10:00:00', placeId: 'a', exhibitionId: null },
    { takenAt: '2025-08-09T15:00:00', placeId: 'a', exhibitionId: null },
    { takenAt: '2025-08-09T16:00:00', placeId: 'a', exhibitionId: 'x' },
    { takenAt: '2025-08-10T10:00:00', placeId: 'a', exhibitionId: null },
  ]);
  assert.deepEqual(visits.map((v) => v.artworks.length), [1, 2, 1]);
});

test('가까운 미술관만 제안하고 시간을 바르게 적는다', () => {
  assert.equal(nearest({ lat: 48.8602, lng: 2.3268 }, MUSEUMS).name, '오르세 미술관');
  assert.equal(nearest({ lat: 0, lng: 0 }, MUSEUMS), undefined);
  assert.equal(formatDateTime('2025-08-09T00:05:00'), '2025년 8월 9일 (토) 오전 12:05');
  assert.equal(formatDateTime('2025-08-09T14:32:00'), '2025년 8월 9일 (토) 오후 2:32');
});
