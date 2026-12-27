// 지도 화면: 다녀온 곳을 미술관별 또는 전시회별로 묶어서 보여 줍니다.
/* global L */
import { photoUrl } from '../../core/api.js';
import { h, openDialog, segments } from '../../core/dom.js';
import { cityLine, formatPeriod } from '../../core/format.js';
import { coverOf, groupBy } from '../../core/store.js';
import { tileGrid } from '../library/tile.js';
import { createMap } from './base-map.js';

let mode = 'place';

function pin(artworks, stacked) {
  const cover = artworks.map(coverOf).find(Boolean);
  return L.divIcon({
    className: '', iconSize: [52, 52], iconAnchor: [26, 26],
    html: h('div', { class: stacked ? 'pin many' : 'pin' },
      cover ? h('img', { src: photoUrl(cover), alt: '' }) : h('div', { class: 'blank' }),
      h('b', null, String(artworks.length))),
  });
}

function showGroup({ key, place, exhibition, artworks }) {
  const dialog = openDialog(exhibition?.title ?? place.name, () => h('div', { class: 'stack' },
    h('p', { class: 'soft' }, [exhibition && place.name, cityLine(place), exhibition && formatPeriod(exhibition)].filter(Boolean).join(' · ')),
    tileGrid(artworks),
    h('a', { class: 'btn wide', href: `#/${key}` }, exhibition ? '전시회 자세히 보기' : '미술관 자세히 보기')));
  dialog.addEventListener('click', (e) => { if (e.target.closest('a')) dialog.close(); });
}

export function mapScreen(main) {
  const box = h('div', { class: 'map' });
  const note = h('p', { class: 'map-note label-card' });
  const tools = h('div', { class: 'map-tools' },
    segments('묶는 기준', [['place', '미술관별'], ['exhibition', '전시회별']], mode, (next) => { mode = next; draw(); }));
  main.append(h('div', { class: 'map-screen' }, box, tools, note));

  const map = createMap(box);
  let layer;
  function draw() {
    layer?.remove();
    const all = groupBy(mode);
    const groups = all.filter((g) => g.place.lat !== null);
    // 가까이 있는 곳은 하나로 겹쳐 보이다가, 누르면 펼쳐집니다.
    layer = L.markerClusterGroup({
      showCoverageOnHover: false, maxClusterRadius: 50,
      iconCreateFunction: (cluster) => pin(cluster.getAllChildMarkers().flatMap((m) => m.options.artworks), true),
    });
    for (const group of groups) {
      const title = group.exhibition?.title ?? group.place.name;
      layer.addLayer(L.marker([group.place.lat, group.place.lng], { icon: pin(group.artworks), artworks: group.artworks, title, alt: title })
        .on('click', () => showGroup(group)));
    }
    map.addLayer(layer);
    if (groups.length) {
      map.fitBounds(groups.map((g) => [g.place.lat, g.place.lng]), { padding: [70, 70], maxZoom: map.getMaxZoom() > 9 ? 13 : 6, animate: false });
    }
    const missing = new Set(all.filter((g) => g.place.lat === null).map((g) => g.place.name));
    note.hidden = groups.length > 0 && !missing.size;
    note.textContent = missing.size ? `위치가 없는 곳: ${[...missing].join(', ')}. 방문 › 미술관에서 위치를 정해 주세요.`
      : '작품에 장소를 정하면 여기에 나타나요.';
  }
  draw();
  return () => map.remove();
}
