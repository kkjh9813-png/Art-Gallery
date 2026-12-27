// 작품 화면: 전체 작품 + 검색 + 국가·도시·장소·전시·기간 필터
import { field, h } from '../../core/dom.js';
import { store } from '../../core/store.js';
import { EMPTY_FILTER, filterArtworks } from './filter.js';
import { tileGrid } from './tile.js';

let filter = { ...EMPTY_FILTER }; // 다른 화면에 다녀와도 조건이 남아 있게 합니다.
let panelOpen = false;

export function libraryScreen(main) {
  if (!store.artworks.length) {
    main.append(h('div', { class: 'empty' },
      h('h1', null, '아직 작품이 없어요'),
      h('p', null, '전시장에서 찍은 사진 중 정리하고 싶은 것만 골라 추가해 보세요.'),
      h('a', { class: 'btn primary', href: '#/add' }, '사진 추가')));
    return;
  }

  const count = h('p', { class: 'soft', role: 'status' });
  const results = h('div');
  const panel = h('div', { class: 'cols' });
  panel.hidden = !panelOpen;
  const toggle = h('button', {
    class: 'btn', type: 'button', 'aria-expanded': String(panelOpen),
    onclick: () => { panelOpen = !panelOpen; panel.hidden = !panelOpen; toggle.setAttribute('aria-expanded', String(panelOpen)); },
  });
  const search = h('input', {
    type: 'search', placeholder: '제목, 작가, 명판 내용', 'aria-label': '작품 검색', value: filter.text,
    oninput: (e) => { filter.text = e.target.value; update(); },
  });

  const unique = (values) => [...new Set(values.filter(Boolean))].sort((a, b) => a.localeCompare(b, 'ko'));
  const select = (key, all, options, resets = []) => h('select', {
    value: filter[key],
    onchange: (e) => {
      filter[key] = e.target.value;
      for (const other of resets) filter[other] = ''; // 국가를 바꾸면 도시·장소 선택은 풀립니다.
      drawPanel(); update();
    },
  }, h('option', { value: '' }, all), options.map(([value, name]) => h('option', { value }, name)));
  const date = (key) => h('input', { type: 'date', value: filter[key], onchange: (e) => { filter[key] = e.target.value; update(); } });

  function drawPanel() {
    const inCountry = store.places.filter((p) => !filter.country || p.country === filter.country);
    const inCity = inCountry.filter((p) => !filter.city || p.city === filter.city);
    const placeIds = new Set(filter.placeId ? [filter.placeId] : inCity.map((p) => p.id));
    const exhibitions = store.exhibitions.filter((e) => placeIds.has(e.placeId));
    panel.replaceChildren(
      field('국가', select('country', '전체', unique(store.places.map((p) => p.country)).map((v) => [v, v]), ['city', 'placeId', 'exhibitionId'])),
      field('도시', select('city', '전체', unique(inCountry.map((p) => p.city)).map((v) => [v, v]), ['placeId', 'exhibitionId'])),
      field('장소', select('placeId', '전체', [...inCity.map((p) => [p.id, p.name]), ['none', '장소 미정']], ['exhibitionId'])),
      field('전시회', select('exhibitionId', '전체', [['permanent', '상설·전시 미정'], ...exhibitions.map((e) => [e.id, e.title])])),
      field('찍은 날 (부터)', date('from')),
      field('찍은 날 (까지)', date('to')));
  }

  function update() {
    const found = filterArtworks(store.artworks, store.places, filter);
    const active = Object.entries(filter).filter(([key, value]) => key !== 'text' && value).length;
    toggle.textContent = active ? `필터 ${active}` : '필터';
    count.textContent = found.length === store.artworks.length ? `${found.length}점` : `${store.artworks.length}점 중 ${found.length}점`;
    results.replaceChildren(found.length ? tileGrid(found) : h('div', { class: 'empty' },
      h('p', null, '조건에 맞는 작품이 없어요.'),
      h('button', {
        class: 'btn', type: 'button',
        onclick: () => { filter = { ...EMPTY_FILTER }; search.value = ''; drawPanel(); update(); },
      }, '조건 모두 지우기')));
  }

  drawPanel();
  update();
  main.append(
    h('div', { class: 'page-head' }, h('h1', null, '내 작품'), count),
    h('div', { class: 'filters stack' }, h('div', { class: 'search' }, search, toggle), panel),
    results);
}
