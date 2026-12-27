// 장소·전시회 입력칸. 사진 추가, 작품 수정, 장소 수정에서 함께 씁니다.
import { api } from '../../core/api.js';
import { field, h, openDialog } from '../../core/dom.js';
import { cityLine, formatPeriod } from '../../core/format.js';
import { findExhibition, store } from '../../core/store.js';
import { MUSEUMS } from '../../data/museums.js';
import { pickOnMap } from '../map/pick-on-map.js';

/** 장소 한 곳의 이름·국가·도시·위치 입력칸 */
export function placeFields(initial = {}) {
  let point = initial.lat != null ? { lat: initial.lat, lng: initial.lng } : null;
  const listId = `museums-${Math.random().toString(36).slice(2)}`;
  const name = h('input', { required: true, maxlength: 200, value: initial.name ?? '', list: listId, placeholder: '예: 오르세 미술관' });
  const country = h('input', { maxlength: 100, value: initial.country ?? '', placeholder: '예: 프랑스' });
  const city = h('input', { maxlength: 100, value: initial.city ?? '', placeholder: '예: 파리' });
  const status = h('span', { class: 'small soft' });
  const showPoint = () => { status.textContent = point ? '지도에 표시됩니다' : '위치를 정하면 지도에 나타나요'; };
  const locate = h('button', {
    class: 'btn', type: 'button',
    onclick: () => pickOnMap(point, (next) => { point = next; showPoint(); }),
  }, '지도에서 위치 고르기');

  name.addEventListener('input', () => {
    const known = MUSEUMS.find((m) => m.name === name.value.trim());
    if (!known) return;
    country.value = known.country;
    city.value = known.city;
    point = { lat: known.lat, lng: known.lng };
    showPoint();
  });
  showPoint();

  return {
    el: h('div', { class: 'stack' },
      field('장소 이름', name),
      h('datalist', { id: listId }, MUSEUMS.map((m) => h('option', { value: m.name }, `${m.city}, ${m.country}`))),
      h('div', { class: 'cols' }, field('국가', country), field('도시', city)),
      h('div', { class: 'row' }, locate, status)),
    value: () => ({ name: name.value.trim(), country: country.value.trim(), city: city.value.trim(), lat: point?.lat ?? null, lng: point?.lng ?? null }),
  };
}

/** 전시회 한 개의 제목·기간 입력칸 */
export function exhibitionFields(initial = {}) {
  const title = h('input', { required: true, maxlength: 300, value: initial.title ?? '', placeholder: '예: 인상주의, 빛을 그리다' });
  const start = h('input', { type: 'date', value: initial.startDate ?? '' });
  const end = h('input', { type: 'date', value: initial.endDate ?? '' });
  return {
    el: h('div', { class: 'stack' },
      field('전시회 제목', title),
      h('div', { class: 'cols' }, field('시작일 (선택)', start), field('종료일 (선택)', end))),
    value: () => ({ title: title.value.trim(), startDate: start.value || null, endDate: end.value || null }),
  };
}

/**
 * "어디서 보았나요?" 고르기. 있는 곳을 고르거나 새로 만들 수 있습니다.
 * save()를 부르면 필요한 장소·전시회를 만들고 { placeId, exhibitionId }를 돌려줍니다.
 */
export function locationPicker({ placeId, exhibitionId, suggestion } = {}) {
  const extra = h('div', { class: 'stack' });
  const showBox = h('div', { class: 'stack' });
  let newPlace; let newShow;

  const place = h('select', { value: placeId ?? (suggestion ? 'new' : ''), onchange: () => drawPlace() },
    h('option', { value: '' }, '나중에 정하기'),
    h('option', { value: 'new' }, '+ 새 장소 추가'),
    store.places.map((p) => h('option', { value: p.id }, [p.name, cityLine(p)].filter(Boolean).join(' · '))));
  const show = h('select', { onchange: () => drawShow() });

  function drawPlace(selected = '') {
    newPlace = place.value === 'new' ? placeFields(suggestion) : null;
    extra.replaceChildren(...(newPlace ? [newPlace.el] : []));
    show.replaceChildren(
      h('option', { value: '' }, '상설 전시·해당 없음'),
      h('option', { value: 'new' }, '+ 새 전시회 추가'),
      ...store.exhibitions.filter((e) => e.placeId === place.value)
        .map((e) => h('option', { value: e.id }, [e.title, formatPeriod(e)].filter(Boolean).join(' · '))));
    show.value = selected;
    drawShow();
  }
  function drawShow() {
    newShow = place.value && show.value === 'new' ? exhibitionFields() : null;
    showBox.replaceChildren(...(place.value ? [field('어떤 전시였나요?', show)] : []), ...(newShow ? [newShow.el] : []));
  }
  drawPlace(findExhibition(exhibitionId)?.id);

  return {
    el: h('div', { class: 'stack' }, field('어디서 보았나요?', place), extra, showBox),
    async save() {
      const target = { placeId: place.value || null, exhibitionId: null };
      if (newPlace) target.placeId = (await api.post('/places', newPlace.value())).id;
      if (newShow) target.exhibitionId = (await api.post('/exhibitions', { ...newShow.value(), placeId: target.placeId })).id;
      else if (target.placeId) target.exhibitionId = show.value || null;
      return target;
    },
  };
}

/** 저장 단추가 달린 창에 입력칸을 띄웁니다. */
export function editDialog(title, fields, onSave) {
  openDialog(title, (close) => {
    const error = h('p', { class: 'error', role: 'alert' });
    const submit = h('button', { class: 'btn primary wide' }, '저장');
    return h('form', {
      class: 'stack',
      onsubmit: async (e) => {
        e.preventDefault();
        error.textContent = '';
        submit.disabled = true;
        try { await onSave(); close(); } catch (err) { error.textContent = err.message; } finally { submit.disabled = false; }
      },
    }, fields, error, submit);
  });
}
