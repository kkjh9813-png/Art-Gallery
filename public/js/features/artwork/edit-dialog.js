// 작품 정보 직접 고치기
import { api } from '../../core/api.js';
import { field, h } from '../../core/dom.js';
import { render } from '../../core/router.js';
import { reload } from '../../core/store.js';
import { editDialog, locationPicker } from '../places/place-form.js';

const input = (value, max) => h('input', { value, maxlength: max });
const area = (value, max) => h('textarea', { value, maxlength: max });
const toLines = (value) => value.split('\n').map((s) => s.trim()).filter(Boolean);

export function editArtwork(artwork) {
  const location = locationPicker(artwork);
  const taken = h('input', { type: 'datetime-local', step: 1, value: artwork.takenAt ?? '' });
  const f = {
    title: input(artwork.title, 300), artist: input(artwork.artist, 200), year: input(artwork.year, 100),
    medium: input(artwork.medium, 200), period: input(artwork.period, 200),
    about: area(artwork.about, 5000), background: area(artwork.background, 5000),
    features: area(artwork.features.join('\n')), lookFor: area(artwork.lookFor.join('\n')),
    labelText: area(artwork.labelText, 10000),
  };
  const fields = h('div', { class: 'stack' },
    field('제목', f.title), field('작가', f.artist),
    h('div', { class: 'cols' }, field('제작 연도', f.year), field('사조·시대', f.period)),
    field('재료·기법', f.medium),
    field('찍은 날짜와 시간', taken),
    location.el,
    field('작품 설명', f.about), field('배경 이야기', f.background),
    field('특징 (한 줄에 하나씩)', f.features), field('이렇게 보세요 (한 줄에 하나씩)', f.lookFor),
    field('명판에 적힌 글', f.labelText),
    h('p', { class: 'small soft' }, '직접 고친 내용은 AI 설명을 다시 만들어도 바뀌지 않습니다. 비워 두면 AI가 채웁니다.'));

  editDialog('작품 정보 수정', fields, async () => {
    const where = await location.save();
    // 일부 브라우저는 초가 0이면 'HH:MM'만 돌려줍니다.
    const takenAt = taken.value ? (taken.value.length === 16 ? `${taken.value}:00` : taken.value.slice(0, 19)) : null;
    await api.patch(`/artworks/${artwork.id}`, {
      ...where, takenAt,
      ...Object.fromEntries(Object.entries(f).map(([key, el]) => [key, ['features', 'lookFor'].includes(key) ? toLines(el.value) : el.value])),
    });
    await reload();
    render();
  });
}
