// 고른 사진에서 촬영 시각·위치를 읽고 작은 미리보기를 만듭니다. 모두 기기 안에서 처리합니다.
import exifr from '/vendor/exifr.js';
import { toLocal } from '../../core/format.js';

export const ACCEPT = ['image/jpeg', 'image/png', 'image/webp'];

/** '2025:08:09 14:32:00' → '2025-08-09T14:32:00' */
export function exifDate(value) {
  const m = /^(\d{4}):(\d{2}):(\d{2}) (\d{2}:\d{2}:\d{2})/.exec(value ?? '');
  return m && m[1] !== '0000' ? `${m[1]}-${m[2]}-${m[3]}T${m[4]}` : null;
}

export async function readPhoto(file, previewSize = 512) {
  const bitmap = await createImageBitmap(file); // 읽을 수 없는 파일이면 여기서 실패합니다.
  const scale = Math.min(1, previewSize / Math.max(bitmap.width, bitmap.height));
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(1, Math.round(bitmap.width * scale));
  canvas.height = Math.max(1, Math.round(bitmap.height * scale));
  canvas.getContext('2d').drawImage(bitmap, 0, 0, canvas.width, canvas.height);
  bitmap.close();

  const exif = await exifr.parse(file, { tiff: true, exif: true, gps: true, reviveValues: false }).catch(() => null) ?? {};
  const taken = exifDate(exif.DateTimeOriginal ?? exif.CreateDate);
  const hasGps = Number.isFinite(exif.latitude) && Number.isFinite(exif.longitude);
  return {
    file,
    preview: canvas.toDataURL('image/jpeg', 0.75),
    takenAt: taken ?? toLocal(new Date(file.lastModified)),
    timeSource: taken ? 'exif' : 'file',
    point: hasGps ? { lat: exif.latitude, lng: exif.longitude } : null,
    kind: 'art',
  };
}
