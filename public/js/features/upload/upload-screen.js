// 사진 추가: ① 사진 고르기 → ② 작품·명판 구분하고 장소 정하기 → ③ 저장
import { api } from '../../core/api.js';
import { busy, h, segments, toast } from '../../core/dom.js';
import { formatDateTime } from '../../core/format.js';
import { go } from '../../core/router.js';
import { reload, store } from '../../core/store.js';
import { MUSEUMS } from '../../data/museums.js';
import { nearest } from '../places/nearest.js';
import { locationPicker } from '../places/place-form.js';
import { bundlePhotos } from './bundle.js';
import { ACCEPT, readPhoto } from './read-photo.js';
import { sendBundles } from './send.js';

const KINDS = [['art', '작품'], ['label', '명판'], ['detail', '추가 컷']];
const CLASSIFY_BATCH = 20;

export function uploadScreen(main) {
  let photos = [];
  let alive = true;
  const warn = (e) => { if (photos.length) e.preventDefault(); };
  window.addEventListener('beforeunload', warn);

  function drawPick() {
    const input = h('input', {
      type: 'file', accept: ACCEPT.join(','), multiple: true, hidden: true,
      onchange: () => { if (input.files.length) read([...input.files]); },
    });
    main.replaceChildren(
      h('div', { class: 'page-head' }, h('h1', null, '사진 추가')),
      h('div', { class: 'label-card pick' },
        h('h2', null, '정리할 사진만 골라 주세요'),
        h('p', { class: 'soft' }, '고른 사진만 앱에 전달됩니다. 갤러리의 나머지 사진은 볼 수도, 가져올 수도 없어요.'),
        h('p', { class: 'soft' }, '작품과 명판을 찍은 순서대로 함께 고르면 자동으로 한 묶음이 됩니다.'),
        input,
        h('button', { class: 'btn primary', type: 'button', onclick: () => input.click() }, '사진 고르기')));
  }

  async function read(files) {
    const status = h('p', { class: 'soft', role: 'status' });
    main.replaceChildren(h('div', { class: 'empty' }, h('h1', null, '사진을 읽고 있어요'), status));
    const bad = [];
    const loaded = [];
    for (const [i, file] of files.entries()) {
      status.textContent = `${i + 1} / ${files.length}`;
      try { loaded.push(await readPhoto(file)); } catch { bad.push(file.name); }
      if (!alive) return;
    }
    photos = loaded.sort((a, b) => a.takenAt.localeCompare(b.takenAt) || a.file.name.localeCompare(b.file.name));
    if (bad.length) toast(`읽을 수 없어 뺐어요: ${bad.join(', ')} (JPG, PNG, WebP만 됩니다)`);
    if (photos.length) drawReview(); else drawPick();
  }

  function drawReview() {
    const list = h('div', { class: 'sorted' });
    const picker = locationPicker(guessPlace());
    const { aiAvailable, aiConsent } = store.user;
    const describe = h('input', { type: 'checkbox' });
    describe.checked = aiAvailable && aiConsent;

    function drawList() {
      if (!photos.length) return drawPick();
      list.replaceChildren(...bundlePhotos(photos).map((bundle, i) => h('section', { class: 'label-card bundle' },
        h('h3', null, `작품 ${i + 1}`),
        bundle.map((photo) => h('div', { class: 'shot' },
          h('img', { src: photo.preview, alt: photo.file.name }),
          h('div', { class: 'stack' },
            h('p', { class: 'small soft' }, formatDateTime(photo.takenAt), photo.timeSource === 'file' && ' · 파일 날짜라 다를 수 있어요'),
            h('div', { class: 'row between' },
              segments('사진 종류', KINDS, photo.kind, (kind) => { photo.kind = kind; drawList(); }),
              h('button', { class: 'btn plain small', type: 'button', onclick: () => { photos = photos.filter((p) => p !== photo); drawList(); } }, '빼기'))))))));
      return undefined;
    }

    const auto = h('button', {
      class: 'btn', type: 'button',
      onclick: () => busy(auto, '구분하는 중', async () => {
        const target = photos;
        const kinds = [];
        for (let i = 0; i < target.length; i += CLASSIFY_BATCH) {
          const images = target.slice(i, i + CLASSIFY_BATCH).map((p) => p.preview.split(',')[1]);
          kinds.push(...(await api.post('/ai/classify', { images })).kinds);
        }
        target.forEach((p, i) => { p.kind = kinds[i]; });
        drawList();
        toast('구분했어요. 틀린 것이 있으면 바꿔 주세요.');
      }),
    }, 'AI로 명판 자동 구분');

    const form = h('form', {
      class: 'stack',
      onsubmit: (e) => {
        e.preventDefault();
        busy(submit, '저장 중', async () => {
          const target = await picker.save();
          await save(target, describe.checked);
        });
      },
    });
    const submit = h('button', { class: 'btn primary wide' }, '갤러리에 저장');
    form.append(
      h('section', { class: 'label-card stack' }, h('h2', null, '장소와 전시회'), picker.el),
      ...(aiAvailable ? [h('section', { class: 'label-card stack' },
        h('h2', null, '작품 설명'),
        aiConsent
          ? h('label', { class: 'check' }, describe, h('span', null, '저장하면서 AI로 작품 설명 만들기',
            h('span', { class: 'small soft' }, h('br'), '사진을 위치 정보 없이 Anthropic의 AI로 보냅니다.')))
          : h('p', { class: 'soft' }, 'AI 설명을 쓰려면 ', h('b', null, '설정'), '에서 먼저 켜 주세요. 지금 저장하고 나중에 만들어도 됩니다.'))] : []),
      submit);

    main.replaceChildren(
      h('div', { class: 'page-head' }, h('h1', null, `사진 ${photos.length}장`), aiAvailable && aiConsent && auto),
      h('div', { class: 'stack' },
        h('p', { class: 'soft' }, '명판이나 설명글을 찍은 사진은 ‘명판’으로 바꿔 주세요. 바로 앞 작품과 한 묶음이 됩니다.'),
        list, form));
    drawList();
  }

  /** 사진에 위치가 있으면 가까운 미술관을 제안합니다. */
  function guessPlace() {
    const point = photos.find((p) => p.point)?.point;
    if (!point) return {};
    const mine = nearest(point, store.places);
    if (mine) return { placeId: mine.id };
    return { suggestion: nearest(point, MUSEUMS) ?? point };
  }

  async function save(target, withDescribe) {
    const status = h('p', { role: 'status' });
    const bar = h('progress', { max: 1, value: 0, 'aria-label': '진행 상황' });
    main.replaceChildren(h('div', { class: 'empty' }, h('h1', null, '저장하고 있어요'), status, bar, h('p', null, '이 화면을 닫지 말아 주세요.')));
    const result = await sendBundles(bundlePhotos(photos), target, {
      describe: withDescribe,
      onStep: (message, done, total) => { status.textContent = `${message} (${done + 1}/${total})`; bar.max = total; bar.value = done; },
    });
    photos = result.failed.map((f) => f.photo);
    await reload().catch(() => {});
    if (!alive) return;
    if (photos.length) {
      toast(`${photos.length}장을 저장하지 못했어요: ${result.failed[0].message}`);
      drawReview();
      return;
    }
    toast(result.describeError ? `저장했지만 일부 설명을 만들지 못했어요: ${result.describeError}` : `작품 ${result.saved.length}점을 저장했어요.`);
    go(result.saved.length === 1 ? `/artwork/${result.saved[0]}` : '/library');
  }

  drawPick();
  return () => { alive = false; photos = []; window.removeEventListener('beforeunload', warn); };
}
