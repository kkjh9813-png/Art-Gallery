// 사진 크게 보기. 한 번 누르면 확대, 다시 누르면 원래대로
import { photoUrl } from '../../core/api.js';
import { h, openDialog } from '../../core/dom.js';

export function openZoom(photo) {
  const dialog = openDialog('사진 크게 보기', (close) => h('div', { class: 'scroll' },
    h('button', { class: 'btn', type: 'button', onclick: close }, '닫기'),
    h('img', {
      src: photoUrl(photo, 'full'), alt: '크게 본 사진',
      onclick: (e) => {
        const box = e.currentTarget.getBoundingClientRect();
        const x = (e.clientX - box.left) / box.width;
        const y = (e.clientY - box.top) / box.height;
        dialog.classList.toggle('big');
        const scroll = dialog.querySelector('.scroll'); // 누른 곳이 가운데 오게 합니다.
        scroll.scrollTo(scroll.scrollWidth * x - scroll.clientWidth / 2, scroll.scrollHeight * y - scroll.clientHeight / 2);
      },
    })), { className: 'zoom', bare: true });
}
