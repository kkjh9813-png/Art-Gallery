// 내 자료를 메모리에만 들고 있는 곳. 로그아웃하면 바로 비웁니다.
import { api } from './api.js';

export const store = { user: null, places: [], exhibitions: [], artworks: [] };

export async function reload() {
  Object.assign(store, await api.get('/library'));
}

export function clearStore() {
  Object.assign(store, { user: null, places: [], exhibitions: [], artworks: [] });
}

export const findPlace = (id) => store.places.find((p) => p.id === id);
export const findExhibition = (id) => store.exhibitions.find((e) => e.id === id);
export const findArtwork = (id) => store.artworks.find((a) => a.id === id);

/** 대표 사진: 작품 사진이 있으면 그것, 없으면 아무 사진 */
export const coverOf = (artwork) => artwork.photos.find((p) => p.kind === 'art') ?? artwork.photos[0];

/** 'place' 또는 'exhibition' 기준으로 작품을 묶습니다. 지도와 목록이 함께 씁니다. */
export function groupBy(mode, artworks = store.artworks) {
  const groups = new Map();
  for (const artwork of artworks) {
    const place = findPlace(artwork.placeId);
    if (!place) continue;
    const exhibition = mode === 'exhibition' ? findExhibition(artwork.exhibitionId) : undefined;
    const key = exhibition ? `exhibition/${exhibition.id}` : `place/${place.id}`;
    if (!groups.has(key)) groups.set(key, { key, place, exhibition, artworks: [] });
    groups.get(key).artworks.push(artwork);
  }
  return [...groups.values()];
}
