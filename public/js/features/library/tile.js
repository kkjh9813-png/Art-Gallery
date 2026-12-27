// 작품 하나를 나타내는 작은 카드. 여러 화면에서 함께 씁니다.
import { photoUrl } from '../../core/api.js';
import { h } from '../../core/dom.js';
import { formatDate, formatTime } from '../../core/format.js';
import { coverOf } from '../../core/store.js';

export const titleOf = (artwork) => artwork.title || '제목 없는 작품';

export function tile(artwork) {
  const cover = coverOf(artwork);
  const hasLabel = artwork.photos.some((p) => p.kind === 'label');
  return h('a', { class: 'tile', href: `#/artwork/${artwork.id}` },
    h('div', { class: 'pic' },
      cover && h('img', { src: photoUrl(cover), alt: '', loading: 'lazy' }),
      hasLabel && h('span', { class: 'tag' }, '명판')),
    h('div', null,
      h('h3', null, titleOf(artwork)),
      artwork.artist && h('p', null, artwork.artist),
      h('p', null, artwork.takenAt ? `${formatDate(artwork.takenAt)} ${formatTime(artwork.takenAt)}` : '날짜 모름')));
}

export const tileGrid = (artworks) => h('div', { class: 'grid' }, artworks.map(tile));
