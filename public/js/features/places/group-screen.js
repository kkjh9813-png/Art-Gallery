// 미술관 한 곳 또는 전시회 하나의 화면
import { api } from '../../core/api.js';
import { busy, confirmDialog, h } from '../../core/dom.js';
import { cityLine, formatPeriod } from '../../core/format.js';
import { go, render } from '../../core/router.js';
import { findExhibition, findPlace, reload, store } from '../../core/store.js';
import { tileGrid } from '../library/tile.js';
import { editDialog, exhibitionFields, placeFields } from './place-form.js';

export function groupScreen(main, kind, id) {
  const isPlace = kind === 'place';
  const item = isPlace ? findPlace(id) : findExhibition(id);
  if (!item) { main.append(h('div', { class: 'empty' }, h('p', null, '찾을 수 없습니다.'), h('a', { class: 'btn', href: '#/visits' }, '방문 기록으로'))); return; }

  const place = isPlace ? item : findPlace(item.placeId);
  const artworks = store.artworks.filter((a) => (isPlace ? a.placeId : a.exhibitionId) === id);
  const base = isPlace ? '/places' : '/exhibitions';

  const edit = () => {
    const fields = isPlace ? placeFields(item) : exhibitionFields(item);
    editDialog(isPlace ? '장소 수정' : '전시회 수정', fields.el, async () => {
      await api.put(`${base}/${id}`, { ...fields.value(), ...(!isPlace && { placeId: item.placeId }) });
      await reload();
      render();
    });
  };
  const remove = async (e) => {
    const button = e.currentTarget;
    const message = isPlace
      ? '이 장소와 여기에 속한 전시회 정보를 지웁니다. 작품과 사진은 남습니다.'
      : '전시회 정보만 지웁니다. 작품과 사진은 남습니다.';
    if (!(await confirmDialog(`'${isPlace ? item.name : item.title}' 삭제`, message, '삭제'))) return;
    await busy(button, '삭제 중', async () => { await api.delete(`${base}/${id}`); await reload(); go('/visits'); });
  };

  // 미술관 화면에서는 전시회별로 나눠서 보여 줍니다.
  const sections = [];
  if (isPlace) {
    const shows = store.exhibitions.filter((e) => e.placeId === id);
    for (const show of shows) {
      sections.push([h('a', { href: `#/exhibition/${show.id}` }, show.title), formatPeriod(show), artworks.filter((a) => a.exhibitionId === show.id)]);
    }
    const rest = artworks.filter((a) => !a.exhibitionId);
    if (rest.length) sections.push([shows.length ? '상설·그 밖의 작품' : '작품', '', rest]);
  } else {
    sections.push(['작품', '', artworks]);
  }

  main.append(
    h('div', { class: 'page-head' },
      h('div', null,
        h('h1', null, isPlace ? item.name : item.title),
        !isPlace && h('p', null, h('a', { href: `#/place/${place.id}` }, place.name)),
        h('p', { class: 'soft' }, [!isPlace && formatPeriod(item), cityLine(place)].filter(Boolean).join(' · '))),
      h('div', { class: 'row' },
        h('button', { class: 'btn', type: 'button', onclick: edit }, '수정'),
        h('button', { class: 'btn danger', type: 'button', onclick: remove }, '삭제'))),
    h('div', { class: 'stack' }, sections.map(([title, note, list]) => h('section', { class: 'stack' },
      h('div', null, h('h2', null, title), note && h('p', { class: 'small soft' }, note)),
      list.length ? tileGrid(list) : h('p', { class: 'soft' }, '아직 작품이 없어요.')))));
}
