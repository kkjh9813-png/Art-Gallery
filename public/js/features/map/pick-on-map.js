// 지도를 눌러 장소의 위치를 정하는 창
/* global L */
import { h, openDialog } from '../../core/dom.js';
import { createMap } from './base-map.js';

export function pickOnMap(start, onPick) {
  let point = start; let map; let marker;
  const box = h('div', { class: 'map-pick' });
  const done = h('button', { class: 'btn primary wide', type: 'button', disabled: !start }, '이 위치로 정하기');

  const dialog = openDialog('위치 고르기', (close) => {
    done.addEventListener('click', () => { onPick(point); close(); });
    return h('div', { class: 'stack' }, h('p', { class: 'small soft' }, '지도를 확대한 다음 장소를 눌러 주세요.'), box, done);
  });

  const mark = () => {
    marker?.remove();
    marker = L.circleMarker(point, { radius: 10, color: '#fff', weight: 3, fillColor: '#1f5a50', fillOpacity: 1 }).addTo(map);
  };
  map = createMap(box);
  if (point) { map.setView(point, 15); mark(); }
  map.on('click', (e) => {
    const { lat, lng } = e.latlng.wrap();
    point = { lat, lng };
    mark();
    done.disabled = false;
  });
  dialog.addEventListener('close', () => map.remove());
}
