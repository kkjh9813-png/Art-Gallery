// 작품 상세: 사진, 기본 정보, 설명, 특징, 감상 포인트, 명판, 메모
import { api, photoUrl } from '../../core/api.js';
import { busy, confirmDialog, h, toast } from '../../core/dom.js';
import { cityLine, formatDateTime, formatPeriod } from '../../core/format.js';
import { go, render } from '../../core/router.js';
import { coverOf, findArtwork, findExhibition, findPlace, reload, store } from '../../core/store.js';
import { titleOf } from '../library/tile.js';
import { editArtwork } from './edit-dialog.js';
import { KIND_NAMES, addPhotoButton, managePhoto } from './photo-dialog.js';
import { openZoom } from './zoom.js';

const CONFIDENCE = {
  label: 'AI가 명판과 입력한 정보를 바탕으로 쓴 설명입니다.',
  likely: 'AI가 그림만 보고 알아본 결과입니다. 제목과 작가가 다를 수 있어요.',
  unknown: 'AI가 어떤 작품인지 알아보지 못했습니다. 명판 사진을 더하거나 제목을 적고 다시 만들어 보세요.',
};

export function artworkScreen(main, id) {
  const artwork = findArtwork(id);
  if (!artwork) { main.append(h('div', { class: 'empty' }, h('p', null, '찾을 수 없는 작품입니다.'), h('a', { class: 'btn', href: '#/library' }, '작품 목록으로'))); return; }
  main.append(h('div', { class: 'artwork' },
    photoSection(artwork),
    h('div', { class: 'stack' }, wallLabel(artwork), actions(artwork)),
    story(artwork)));
}

function photoSection(artwork) {
  let current = coverOf(artwork);
  if (!current) return h('div', { class: 'label-card stack' }, h('p', { class: 'soft' }, '사진이 없습니다.'), h('div', { class: 'row' }, addPhotoButton(artwork)));
  const image = h('img', { alt: titleOf(artwork) });
  const strip = h('div', { class: 'photos' }, artwork.photos.map((photo) => h('button', {
    type: 'button', 'data-id': photo.id, onclick: () => { current = photo; draw(); },
  }, h('img', { src: photoUrl(photo), alt: '' }), KIND_NAMES[photo.kind])));
  const when = h('p', { class: 'small soft' });
  function draw() {
    image.src = photoUrl(current, 'full');
    for (const b of strip.children) b.setAttribute('aria-pressed', String(b.dataset.id === current.id));
    when.textContent = `${KIND_NAMES[current.kind]} 사진 · ${formatDateTime(current.takenAt)}${current.timeSource === 'file' ? ' (파일 날짜)' : ''}`;
  }
  draw();
  return h('div', null,
    h('button', { class: 'hero', type: 'button', 'aria-label': '사진 크게 보기', onclick: () => openZoom(current) }, image),
    strip,
    h('div', { class: 'row between' }, when, h('div', { class: 'row' },
      h('button', { class: 'btn', type: 'button', onclick: () => managePhoto(current) }, '사진 관리'), addPhotoButton(artwork))));
}

function wallLabel(artwork) {
  const place = findPlace(artwork.placeId);
  const exhibition = findExhibition(artwork.exhibitionId);
  const facts = [
    ['연도', artwork.year], ['재료', artwork.medium], ['사조', artwork.period],
    ['찍은 때', formatDateTime(artwork.takenAt)],
    ['전시회', exhibition && h('a', { href: `#/exhibition/${exhibition.id}` }, exhibition.title, formatPeriod(exhibition) && h('span', { class: 'soft' }, ` ${formatPeriod(exhibition)}`))],
    ['장소', place ? h('a', { href: `#/place/${place.id}` }, [place.name, cityLine(place)].filter(Boolean).join(', ')) : '아직 정하지 않음'],
  ].filter(([, value]) => value);
  return h('div', { class: 'label-card stack' },
    h('div', null, h('h1', null, titleOf(artwork)), artwork.artist && h('p', null, artwork.artist)),
    h('dl', { class: 'facts' }, facts.map(([name, value]) => [h('dt', null, name), h('dd', null, value)])));
}

function actions(artwork) {
  const { aiAvailable, aiConsent } = store.user;
  const describe = h('button', {
    class: 'btn primary', type: 'button', disabled: !artwork.photos.length,
    onclick: () => {
      if (!aiConsent) { toast('설정에서 AI 작품 설명을 먼저 켜 주세요.'); return; }
      busy(describe, '설명을 쓰는 중 (최대 1분)', async () => {
        await api.post(`/artworks/${artwork.id}/describe`);
        await reload();
        if (location.hash === `#/artwork/${artwork.id}`) render();
      });
    },
  }, artwork.confidence ? 'AI 설명 다시 만들기' : 'AI로 작품 설명 만들기');
  const remove = h('button', {
    class: 'btn danger', type: 'button',
    onclick: async () => {
      if (!(await confirmDialog('작품 삭제', '사진, 설명, 메모가 모두 지워집니다. 되돌릴 수 없어요.', '삭제'))) return;
      await busy(remove, '삭제 중', async () => { await api.delete(`/artworks/${artwork.id}`); await reload(); go('/library'); });
    },
  }, '삭제');
  return h('div', { class: 'row' }, aiAvailable && describe,
    h('button', { class: 'btn', type: 'button', onclick: () => editArtwork(artwork) }, '정보 수정'), remove);
}

function story(artwork) {
  const section = (title, ...content) => h('section', null, h('h2', null, title), content);
  const points = (list) => h('ul', { class: 'points' }, list.map((item) => h('li', null, item)));
  const note = h('textarea', { value: artwork.note, maxlength: 5000, 'aria-label': '내 메모', placeholder: '그날의 느낌을 적어 보세요' });
  const save = h('button', {
    class: 'btn', type: 'button',
    onclick: () => busy(save, '저장 중', async () => {
      const saved = await api.patch(`/artworks/${artwork.id}`, { note: note.value });
      artwork.note = saved.note;
      toast('메모를 저장했어요.');
    }),
  }, '메모 저장');
  return h('div', { class: 'story' },
    CONFIDENCE[artwork.confidence] && h('p', { class: 'small soft' }, CONFIDENCE[artwork.confidence]),
    artwork.about && section('작품 설명', h('p', { class: 'pre' }, artwork.about)),
    artwork.lookFor.length > 0 && section('이렇게 보세요', points(artwork.lookFor)),
    artwork.features.length > 0 && section('특징', points(artwork.features)),
    artwork.background && section('배경 이야기', h('p', { class: 'pre' }, artwork.background)),
    artwork.labelText && section('명판에 적힌 글', h('p', { class: 'quote pre' }, artwork.labelText)),
    section('내 메모', note, h('div', null, save)));
}
