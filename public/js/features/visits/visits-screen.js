// 방문 화면: 날짜별 / 전시회별 / 미술관별로 모아 보기
import { photoUrl } from '../../core/api.js';
import { h, openDialog, segments } from '../../core/dom.js';
import { cityLine, formatDate, formatMonth, formatPeriod } from '../../core/format.js';
import { coverOf, findExhibition, findPlace, groupBy, store } from '../../core/store.js';
import { tileGrid } from '../library/tile.js';
import { groupVisits } from './visits.js';

let mode = 'date';

function card({ artworks, title, lines, href, onclick }) {
  const cover = artworks.map(coverOf).find(Boolean);
  return h(href ? 'a' : 'button', { class: 'visit', href, onclick, type: href ? undefined : 'button' },
    cover ? h('img', { src: photoUrl(cover), alt: '', loading: 'lazy' }) : h('div', { class: 'blank' }),
    h('div', null,
      h('h3', null, title),
      lines.filter(Boolean).map((line) => h('p', { class: 'small soft' }, line)),
      h('p', { class: 'small' }, `작품 ${artworks.length}점`)));
}

function byDate() {
  const months = Map.groupBy(groupVisits(store.artworks), (v) => v.day.slice(0, 7));
  return [...months].map(([month, visits]) => h('section', null,
    h('h2', { class: 'month' }, formatMonth(month && `${month}-01`)),
    h('div', { class: 'list' }, visits.map((v) => {
      const place = findPlace(v.placeId);
      const exhibition = findExhibition(v.exhibitionId);
      const title = exhibition?.title ?? place?.name ?? '장소 미정';
      return card({
        artworks: v.artworks, title,
        lines: [v.day && formatDate(v.day), exhibition && place?.name, cityLine(place)],
        onclick: (e) => {
          const dialog = openDialog(title, () => h('div', { class: 'stack' },
            h('p', { class: 'soft' }, formatDate(v.day)), tileGrid(v.artworks)));
          dialog.addEventListener('click', (event) => { if (event.target.closest('a')) dialog.close(); });
          e.currentTarget.blur();
        },
      });
    }))));
}

function byPlace() {
  const used = groupBy('place');
  const empty = store.places.filter((p) => !used.some((g) => g.place.id === p.id)).map((place) => ({ place, artworks: [] }));
  const cards = [...used, ...empty].map(({ place, artworks }) => {
    const shows = store.exhibitions.filter((e) => e.placeId === place.id).length;
    return card({ artworks, title: place.name, lines: [cityLine(place), shows && `전시회 ${shows}개`], href: `#/place/${place.id}` });
  });
  return cards.length ? h('div', { class: 'list' }, cards) : nothing('아직 등록한 미술관이 없어요.');
}

function byExhibition() {
  const cards = store.exhibitions.map((e) => {
    const place = findPlace(e.placeId);
    return card({
      artworks: store.artworks.filter((a) => a.exhibitionId === e.id), title: e.title,
      lines: [formatPeriod(e), [place?.name, place?.city].filter(Boolean).join(' · ')], href: `#/exhibition/${e.id}`,
    });
  });
  return cards.length ? h('div', { class: 'list' }, cards) : nothing('아직 등록한 전시회가 없어요. 사진을 추가할 때 전시회 이름과 기간을 적으면 여기에 모입니다.');
}

const nothing = (message) => h('div', { class: 'empty' }, h('p', null, message), h('a', { class: 'btn', href: '#/add' }, '사진 추가'));
const VIEWS = { date: byDate, exhibition: byExhibition, place: byPlace };

export function visitsScreen(main) {
  const body = h('div');
  const draw = () => {
    const content = VIEWS[mode]();
    body.replaceChildren(...(Array.isArray(content) ? (content.length ? content : [nothing('아직 방문 기록이 없어요.')]) : [content]));
  };
  draw();
  main.append(
    h('div', { class: 'page-head' }, h('h1', null, '방문 기록'),
      segments('모아 보는 기준', [['date', '날짜'], ['exhibition', '전시회'], ['place', '미술관']], mode, (next) => { mode = next; draw(); })),
    body);
}
