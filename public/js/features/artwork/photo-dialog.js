// 이미 저장한 사진의 종류 바꾸기 · 다른 작품으로 옮기기 · 삭제, 그리고 사진 더하기
import { api } from '../../core/api.js';
import { busy, confirmDialog, field, h, openDialog, segments, toast } from '../../core/dom.js';
import { render } from '../../core/router.js';
import { reload, store } from '../../core/store.js';
import { titleOf } from '../library/tile.js';
import { ACCEPT, readPhoto } from '../upload/read-photo.js';

export const KIND_NAMES = { art: '작품', label: '명판', detail: '추가 컷' };

async function refresh() { await reload(); render(); }

export function managePhoto(photo) {
  openDialog('사진 관리', (close) => {
    let kind = photo.kind;
    // 같은 날 찍은 작품이 먼저 나오게 합니다.
    const others = store.artworks.filter((a) => a.id !== photo.artworkId)
      .sort((a, b) => Number(b.takenAt?.slice(0, 10) === photo.takenAt?.slice(0, 10)) - Number(a.takenAt?.slice(0, 10) === photo.takenAt?.slice(0, 10)));
    const target = h('select', null, h('option', { value: '' }, '옮기지 않음'),
      others.map((a) => h('option', { value: a.id }, `${titleOf(a)} (${a.takenAt?.slice(0, 16).replace('T', ' ') ?? '날짜 모름'})`)));
    const save = h('button', {
      class: 'btn primary', type: 'button',
      onclick: () => busy(save, '저장 중', async () => {
        await api.patch(`/photos/${photo.id}`, { kind, ...(target.value && { artworkId: target.value }) });
        close();
        await refresh();
      }),
    }, '저장');
    const remove = h('button', {
      class: 'btn danger', type: 'button',
      onclick: async () => {
        if (!(await confirmDialog('사진 삭제', '이 사진을 완전히 지웁니다. 되돌릴 수 없어요.', '삭제'))) return;
        await busy(remove, '삭제 중', async () => { await api.delete(`/photos/${photo.id}`); close(); await refresh(); });
      },
    }, '사진 삭제');
    return h('div', { class: 'stack' },
      segments('사진 종류', Object.entries(KIND_NAMES), kind, (next) => { kind = next; }),
      others.length > 0 && field('다른 작품으로 옮기기', target),
      h('div', { class: 'row' }, save, remove));
  });
}

export function addPhotoButton(artwork) {
  const input = h('input', {
    type: 'file', accept: ACCEPT.join(','), multiple: true, hidden: true,
    onchange: () => busy(button, '올리는 중', async () => {
      try {
        for (const file of input.files) {
          const photo = await readPhoto(file).catch(() => { throw new Error(`${file.name}: 읽을 수 없는 사진입니다.`); });
          const query = new URLSearchParams({ kind: 'label', takenAt: photo.takenAt, timeSource: photo.timeSource });
          await api.upload(`/artworks/${artwork.id}/photos?${query}`, file);
        }
        toast('명판 사진으로 추가했어요. 작품 사진이면 ‘사진 관리’에서 바꿔 주세요.');
      } finally {
        await refresh();
      }
    }),
  });
  const button = h('button', { class: 'btn', type: 'button', onclick: () => input.click() }, '사진 더하기');
  return [input, button];
}
