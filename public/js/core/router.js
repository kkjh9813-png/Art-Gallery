// 주소(#/map 등)에 맞는 화면을 띄웁니다. 화면 목록은 main.js에 있습니다.
let routes = [];
let cleanup;

export function startRouter(list) {
  routes = list;
  window.addEventListener('hashchange', render);
  render();
}

export function stopRouter() {
  window.removeEventListener('hashchange', render);
  cleanup?.();
  cleanup = undefined;
}

export function go(path) {
  if (location.hash === `#${path}`) render(); else location.hash = path;
}

export function render() {
  const path = location.hash.slice(1) || routes[0].path;
  const main = document.getElementById('main');
  cleanup?.();
  cleanup = undefined;
  for (const route of routes) {
    const match = path.match(new RegExp(`^${route.path.replace(/:\w+/g, '([\\w-]+)')}$`));
    if (!match) continue;
    main.className = route.full ? 'full' : '';
    main.replaceChildren();
    for (const link of document.querySelectorAll('#tabs a')) {
      if (link.dataset.tab === route.tab) link.setAttribute('aria-current', 'page'); else link.removeAttribute('aria-current');
    }
    window.scrollTo(0, 0);
    cleanup = route.view(main, ...match.slice(1));
    return;
  }
  location.replace(`#${routes[0].path}`);
}
