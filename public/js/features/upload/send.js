// 묶음을 하나씩 서버에 저장합니다. 일부가 실패해도 나머지는 계속 진행합니다.
import { api } from '../../core/api.js';

export async function sendBundles(bundles, target, { describe, onStep }) {
  const total = bundles.reduce((n, b) => n + b.length, 0) + (describe ? bundles.length : 0);
  let done = 0;
  const step = (message) => onStep(message, done++, total);
  const result = { saved: [], failed: [], describeError: null };

  for (const bundle of bundles) {
    const main = bundle.find((p) => p.kind === 'art') ?? bundle[0];
    let artwork;
    try {
      artwork = await api.post('/artworks', { ...target, takenAt: main.takenAt });
    } catch (err) {
      result.failed.push(...bundle.map((photo) => ({ photo, message: err.message })));
      done += bundle.length;
      continue;
    }
    let ok = 0;
    for (const photo of bundle) {
      step('사진을 저장하고 있어요');
      try {
        const query = new URLSearchParams({ kind: photo.kind, takenAt: photo.takenAt, timeSource: photo.timeSource });
        await api.upload(`/artworks/${artwork.id}/photos?${query}`, photo.file);
        ok++;
      } catch (err) {
        result.failed.push({ photo, message: err.message });
      }
    }
    if (ok) result.saved.push(artwork.id);
    else await api.delete(`/artworks/${artwork.id}`).catch(() => {});
  }

  if (describe) {
    for (const id of result.saved) {
      step('작품 설명을 쓰고 있어요');
      try {
        await api.post(`/artworks/${id}/describe`);
      } catch (err) {
        result.describeError = err.message;
        if (['AI_LIMIT', 'AI_CONSENT', 'AI_UNAVAILABLE'].includes(err.code)) break;
      }
    }
  }
  return result;
}
