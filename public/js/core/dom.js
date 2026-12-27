// 화면 요소를 만드는 도구. 글은 항상 글자로만 넣기 때문에 악성 코드가 끼어들 수 없습니다.
export function h(tag, props, ...children) {
  const el = document.createElement(tag);
  for (const [key, value] of Object.entries(props ?? {})) {
    if (value === undefined || value === null || value === false) continue;
    if (key.startsWith('on')) el.addEventListener(key.slice(2), value);
    else if (key === 'class') el.className = value;
    else if (key === 'value') el.value = value;
    else el.setAttribute(key, value === true ? '' : value);
  }
  // <select>는 선택지를 넣은 다음에 값을 정해야 합니다.
  el.append(...children.flat(Infinity).filter((c) => c !== null && c !== undefined && c !== false && c !== ''));
  if (tag === 'select' && props?.value !== undefined) el.value = props.value;
  return el;
}

export const field = (label, input) => h('label', { class: 'field' }, h('span', null, label), input);

/** 여러 개 중 하나를 고르는 단추 묶음. options: [[값, 이름], ...] */
export function segments(label, options, value, onChange) {
  const box = h('div', { class: 'segments', role: 'group', 'aria-label': label }, options.map(([key, name]) => h('button', {
    type: 'button', 'aria-pressed': String(key === value), 'data-key': key,
    onclick: () => {
      for (const b of box.children) b.setAttribute('aria-pressed', String(b.dataset.key === key));
      onChange(key);
    },
  }, name)));
  return box;
}

let toastTimer;
export function toast(message) {
  const el = document.getElementById('toast');
  // 열린 창이 있으면 그 안으로 옮겨야 창에 가려지지 않습니다.
  ([...document.querySelectorAll('dialog[open]')].at(-1) ?? document.body).append(el);
  el.textContent = message;
  el.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove('show'), 4000);
}

/** 아래에서 올라오는 창. build(close)가 내용을 돌려줍니다. */
export function openDialog(title, build, { className, bare } = {}) {
  const dialog = h('dialog', { class: className, 'aria-label': title });
  const close = () => dialog.close();
  dialog.addEventListener('close', () => {
    if (dialog.contains(document.getElementById('toast'))) document.body.append(document.getElementById('toast'));
    dialog.remove();
  });
  dialog.addEventListener('click', (e) => { if (e.target === dialog) close(); });
  if (!bare) dialog.append(h('div', { class: 'dialog-head' }, h('h2', null, title), h('button', { class: 'btn plain', type: 'button', onclick: close }, '닫기')));
  dialog.append(build(close));
  document.body.append(dialog);
  dialog.showModal();
  return dialog;
}

/** 되돌릴 수 없는 일을 하기 전에 한 번 더 묻습니다. */
export function confirmDialog(title, message, action) {
  return new Promise((resolve) => {
    let answer = false;
    const dialog = openDialog(title, (close) => h('div', { class: 'stack' },
      h('p', null, message),
      h('div', { class: 'row' },
        h('button', { class: 'btn danger', type: 'button', onclick: () => { answer = true; close(); } }, action),
        h('button', { class: 'btn', type: 'button', onclick: close }, '취소'))));
    dialog.addEventListener('close', () => resolve(answer));
  });
}

/** 처리하는 동안 단추를 잠그고, 실패하면 이유를 보여 줍니다. */
export async function busy(button, label, work) {
  const before = [...button.childNodes];
  button.disabled = true;
  button.replaceChildren(label);
  try {
    return await work();
  } catch (err) {
    if (!err.status && err.status !== 0) console.error(err);
    toast(err.message || '문제가 생겼습니다.');
    return undefined;
  } finally {
    button.disabled = false;
    button.replaceChildren(...before);
  }
}
