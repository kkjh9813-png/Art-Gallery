// 날짜와 이름을 보기 좋게 바꾸는 도구. 촬영 시각은 찍은 곳의 현지 시각 그대로 보여 줍니다.
const WEEK = '일월화수목금토';

export function formatDate(value) {
  if (!value) return '날짜 모름';
  const [y, m, d] = value.slice(0, 10).split('-').map(Number);
  return `${y}년 ${m}월 ${d}일 (${WEEK[new Date(y, m - 1, d).getDay()]})`;
}

export function formatTime(value) {
  if (!value) return '';
  const [hour, minute] = value.slice(11, 16).split(':');
  return `${hour < 12 ? '오전' : '오후'} ${hour % 12 || 12}:${minute}`;
}

export const formatDateTime = (value) => (value ? `${formatDate(value)} ${formatTime(value)}` : '날짜 모름');
export const formatMonth = (value) => (value ? `${+value.slice(0, 4)}년 ${+value.slice(5, 7)}월` : '날짜 모름');

export function formatPeriod({ startDate, endDate }) {
  if (!startDate && !endDate) return '';
  const dot = (d) => (d ? d.replaceAll('-', '.') : '');
  return `${dot(startDate)} – ${dot(endDate)}`.trim();
}

/** Date → 'YYYY-MM-DDTHH:MM:SS' (기기의 현지 시각) */
export function toLocal(date) {
  const p = (n) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${p(date.getMonth() + 1)}-${p(date.getDate())}T${p(date.getHours())}:${p(date.getMinutes())}:${p(date.getSeconds())}`;
}

export const cityLine = (place) => [place?.city, place?.country].filter(Boolean).join(', ');
