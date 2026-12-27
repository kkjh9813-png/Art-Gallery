// "같은 날 + 같은 장소(또는 전시회)"를 한 번의 방문으로 묶는 규칙
export function groupVisits(artworks) {
  const visits = new Map();
  for (const artwork of artworks) {
    const day = artwork.takenAt?.slice(0, 10) ?? '';
    const where = artwork.exhibitionId ?? artwork.placeId ?? '';
    const key = `${day}|${where}`;
    if (!visits.has(key)) visits.set(key, { day, placeId: artwork.placeId, exhibitionId: artwork.exhibitionId, artworks: [] });
    visits.get(key).artworks.push(artwork);
  }
  return [...visits.values()].sort((a, b) => b.day.localeCompare(a.day));
}
