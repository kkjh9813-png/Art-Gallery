// 지도 바탕. 상세 지도를 끄면 앱에 들어 있는 국경선만 그려서 외부와 통신하지 않습니다.
/* global L, topojson */
const SETTING = 'detailed-map';
let world;

export const detailedMap = () => localStorage.getItem(SETTING) !== 'off';
export const setDetailedMap = (on) => localStorage.setItem(SETTING, on ? 'on' : 'off');

export function createMap(el) {
  const detailed = detailedMap();
  const map = L.map(el, { worldCopyJump: true, minZoom: 2, maxZoom: detailed ? 19 : 9, zoomControl: false });
  L.control.zoom({ position: 'bottomright', zoomInTitle: '확대', zoomOutTitle: '축소' }).addTo(map);
  map.attributionControl.setPrefix(false);
  map.setView([30, 20], 2);

  map.createPane('outline').style.zIndex = 100; // 상세 지도 그림보다 아래
  world ??= fetch('/vendor/world.json').then((r) => r.json()).then((w) => topojson.feature(w, w.objects.countries));
  world.then((countries) => {
    if (!map.getPane('outline')?.isConnected) return; // 그 사이에 화면을 떠난 경우
    L.geoJSON(countries, {
      pane: 'outline', renderer: L.canvas({ pane: 'outline' }), interactive: false,
      style: { color: '#9fb0a8', weight: 1, fillColor: '#eef1ea', fillOpacity: 1 },
    }).addTo(map);
  }).catch(() => { world = undefined; });

  if (detailed) {
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
      maxZoom: 19, attribution: '© <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener">OpenStreetMap</a>',
    }).addTo(map);
  }
  return map;
}
