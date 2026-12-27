// 앱의 시작점. 새 화면을 만들면 SCREENS에 한 줄 추가하면 됩니다.
import { api } from './core/api.js';
import { h, toast } from './core/dom.js';
import { startRouter, stopRouter } from './core/router.js';
import { clearStore, reload, store } from './core/store.js';
import { showAuth } from './features/auth/auth-screen.js';
import { artworkScreen } from './features/artwork/artwork-screen.js';
import { libraryScreen } from './features/library/library-screen.js';
import { mapScreen } from './features/map/map-screen.js';
import { groupScreen } from './features/places/group-screen.js';
import { settingsScreen } from './features/settings/settings-screen.js';
import { uploadScreen } from './features/upload/upload-screen.js';
import { visitsScreen } from './features/visits/visits-screen.js';

const SCREENS = [
  { path: '/library', tab: 'library', view: libraryScreen },
  { path: '/visits', tab: 'visits', view: visitsScreen },
  { path: '/(place|exhibition)/:id', tab: 'visits', view: groupScreen },
  { path: '/add', tab: 'add', view: uploadScreen },
  { path: '/map', tab: 'map', view: mapScreen, full: true },
  { path: '/artwork/:id', tab: 'library', view: artworkScreen },
  { path: '/settings', tab: 'settings', view: settingsScreen },
];

const TABS = [
  ['library', '작품', 'M4 5h16v14H4zM4 15l5-4 4 3 3-2 4 3'],
  ['visits', '방문', 'M4 20h16M6 20V10M10 20V10M14 20V10M18 20V10M3 10h18L12 4z'],
  ['add', '추가', 'M12 5v14M5 12h14'],
  ['map', '지도', 'M12 21s7-6 7-12a7 7 0 0 0-14 0c0 6 7 12 7 12zM12 11a2 2 0 1 0 0-4 2 2 0 0 0 0 4z'],
  ['settings', '설정', 'M4 7h9M17 7h3M4 17h3M11 17h9M15 5v4M9 15v4'],
];

function icon(path) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('aria-hidden', 'true');
  const shape = document.createElementNS('http://www.w3.org/2000/svg', 'path');
  shape.setAttribute('d', path);
  svg.append(shape);
  return svg;
}

const tabs = document.getElementById('tabs');
tabs.append(...TABS.map(([key, name, path]) => h('a', { href: `#/${key}`, 'data-tab': key }, icon(path), name)));

async function enter(user) {
  store.user = user;
  await reload();
  tabs.hidden = false;
  startRouter(SCREENS);
}

function leave() {
  stopRouter();
  clearStore();
  tabs.hidden = true;
  document.querySelectorAll('dialog').forEach((d) => d.close());
  history.replaceState(null, '', '/');
  showAuth(enter);
}

window.addEventListener('signed-out', () => {
  if (!store.user) return;
  leave();
  toast('로그인이 만료되었습니다. 다시 로그인해 주세요.');
});
window.addEventListener('sign-out', leave);

try {
  await enter(await api.get('/auth/me'));
} catch (err) {
  leave();
  if (err.status !== 401) toast(err.message);
}
