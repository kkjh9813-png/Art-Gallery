// 설정: AI 동의, 지도, 비밀번호, 로그아웃, 탈퇴
import { api } from '../../core/api.js';
import { busy, field, h, openDialog, toast } from '../../core/dom.js';
import { store } from '../../core/store.js';
import { detailedMap, setDetailedMap } from '../map/base-map.js';

const signOut = () => window.dispatchEvent(new Event('sign-out'));

function passwordDialog() {
  openDialog('비밀번호 바꾸기', (close) => {
    const current = h('input', { type: 'password', required: true, autocomplete: 'current-password' });
    const next = h('input', { type: 'password', required: true, minlength: 10, maxlength: 200, autocomplete: 'new-password' });
    const submit = h('button', { class: 'btn primary wide' }, '바꾸기');
    return h('form', {
      class: 'stack',
      onsubmit: (e) => {
        e.preventDefault();
        busy(submit, '바꾸는 중', async () => {
          await api.post('/auth/password', { current: current.value, next: next.value });
          close();
          toast('비밀번호를 바꿨어요. 다른 기기는 모두 로그아웃됩니다.');
        });
      },
    }, field('지금 비밀번호', current), field('새 비밀번호 (10자 이상)', next), submit);
  });
}

function deleteDialog() {
  openDialog('계정과 모든 사진 삭제', () => {
    const password = h('input', { type: 'password', required: true, autocomplete: 'current-password' });
    const submit = h('button', { class: 'btn danger wide' }, '모두 삭제하고 탈퇴');
    return h('form', {
      class: 'stack',
      onsubmit: (e) => {
        e.preventDefault();
        busy(submit, '삭제 중', async () => { await api.post('/auth/delete-account', { password: password.value }); signOut(); });
      },
    }, h('p', null, `작품 ${store.artworks.length}점과 사진, 메모, 방문 기록이 서버에서 완전히 지워집니다. 되돌릴 수 없어요.`), field('비밀번호 확인', password), submit);
  });
}

export function settingsScreen(main) {
  const ai = h('input', {
    type: 'checkbox',
    onchange: async () => {
      try { store.user = await api.patch('/auth/me', { aiConsent: ai.checked }); } catch (err) { ai.checked = !ai.checked; toast(err.message); }
    },
  });
  ai.checked = store.user.aiConsent;
  ai.disabled = !store.user.aiAvailable;
  const map = h('input', { type: 'checkbox', onchange: () => setDetailedMap(map.checked) });
  map.checked = detailedMap();
  const logout = h('button', {
    class: 'btn', type: 'button', onclick: () => busy(logout, '로그아웃 중', async () => { await api.post('/auth/logout'); signOut(); }),
  }, '로그아웃');

  main.append(h('div', { class: 'settings stack' },
    h('div', { class: 'page-head' }, h('h1', null, '설정')),
    h('section', { class: 'label-card stack' },
      h('h2', null, '사진이 밖으로 나가는 경우'),
      h('label', { class: 'check' }, ai, h('span', null, h('b', null, 'AI 작품 설명'),
        h('br'), store.user.aiAvailable
          ? '설명을 만들거나 명판을 자동 구분할 때만 해당 사진을 Anthropic(미국)의 AI로 보냅니다. 위치와 기기 정보는 지우고 보내며, 장소·전시회 이름과 직접 적은 작품 정보가 함께 갑니다. 메모는 보내지 않습니다.'
          : '서버에 AI 키가 없어 지금은 쓸 수 없습니다.')),
      h('label', { class: 'check' }, map, h('span', null, h('b', null, '상세 지도'),
        h('br'), '지도 그림을 OpenStreetMap에서 받아옵니다. 사진은 보내지 않지만 어느 지역을 보는지는 전달됩니다. 끄면 앱에 든 간단한 지도만 씁니다. (이 기기에만 적용)'))),
    h('section', { class: 'label-card stack' },
      h('h2', null, '계정'),
      h('p', null, store.user.email),
      h('div', { class: 'row' }, h('button', { class: 'btn', type: 'button', onclick: passwordDialog }, '비밀번호 바꾸기'), logout)),
    h('div', null, h('button', { class: 'btn plain danger', type: 'button', onclick: deleteDialog }, '계정과 모든 사진 삭제'))));
}
