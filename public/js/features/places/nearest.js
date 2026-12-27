// 사진의 위치에서 가장 가까운 장소 찾기(기기 안에서만 계산합니다)
export function distanceMeters(a, b) {
  const rad = Math.PI / 180;
  const x = (b.lng - a.lng) * rad * Math.cos(((a.lat + b.lat) / 2) * rad);
  const y = (b.lat - a.lat) * rad;
  return Math.hypot(x, y) * 6_371_000;
}

export function nearest(point, places, maxMeters = 400) {
  let best; let bestDistance = maxMeters;
  for (const place of places) {
    if (place.lat === null) continue;
    const distance = distanceMeters(point, place);
    if (distance <= bestDistance) { best = place; bestDistance = distance; }
  }
  return best;
}
