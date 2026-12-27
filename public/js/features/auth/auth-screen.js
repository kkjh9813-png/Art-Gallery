// 로그인 · 가입 화면
import { api } from '../../core/api.js';
import { field, h } from '../../core/dom.js';

export function showAuth(onEnter, mode = 'login') {
  const signup = mode === 'signup';
  const main = document.getElementById('main');
  main.className = '';

  const email = h('input', { type: 'email', required: true, autocomplete: 'username', maxlength: 254 });
  const password = h('input', {
    type: 'password', required: true, minlength: signup ? 10 : 1, maxlength: 200, autocomplete: signup ? 'new-password' : 'current-password',
  });
  const code = h('input', { type: 'text', autocomplete: 'off', maxlength: 200 });
  const codeField = field('가입 코드', code);
  codeField.hidden = true;
  const error = h('p', { class: 'error', role: 'alert' });
  const submit = h('button', { class: 'btn primary wide' }, signup ? '가입하기' : '로그인');

  if (signup) {
    api.get('/auth/signup-info').then((info) => { codeField.hidden = !info.codeRequired; code.required = info.codeRequired; }, () => {});
  }

  const form = h('form', {
    class: 'stack label-card',
    onsubmit: async (e) => {
      e.preventDefault();
      error.textContent = '';
      submit.disabled = true;
      try {
        const user = await api.post(signup ? '/auth/signup' : '/auth/login', {
          email: email.value, password: password.value, ...(signup && { code: code.value }),
        });
        await onEnter(user);
      } catch (err) {
        error.textContent = err.message;
      } finally {
        submit.disabled = false;
      }
    },
  },
  field('이메일', email),
  field(signup ? '비밀번호 (10자 이상)' : '비밀번호', password),
  codeField, error, submit);

  main.replaceChildren(h('div', { class: 'auth stack' },
    h('img', { src: '/icons/icon-192.png', alt: '' }),
    h('h1', null, signup ? '내 갤러리 만들기' : '아트 갤러리'),
    h('p', { class: 'soft' }, '미술관과 전시회에서 찍은 사진을 정리합니다. 올린 사진은 내 계정으로 로그인했을 때만 보입니다.'),
    form,
    h('button', { class: 'btn plain', type: 'button', onclick: () => showAuth(onEnter, signup ? 'login' : 'signup') },
      signup ? '이미 계정이 있어요' : '처음이라면 가입하기')));
}
