// 작품을 걸러 내는 규칙. 새 조건을 추가하려면 여기를 고칩니다.
export const EMPTY_FILTER = { text: '', country: '', city: '', placeId: '', exhibitionId: '', from: '', to: '' };

/** exhibitionId의 'permanent'는 "전시회에 속하지 않은 작품"을 뜻합니다. */
export function filterArtworks(artworks, places, filter) {
  const placeById = new Map(places.map((p) => [p.id, p]));
  const words = filter.text.toLowerCase().split(/\s+/).filter(Boolean);
  return artworks.filter((a) => {
    const place = placeById.get(a.placeId);
    const day = a.takenAt?.slice(0, 10);
    if (filter.country && place?.country !== filter.country) return false;
    if (filter.city && place?.city !== filter.city) return false;
    if (filter.placeId === 'none' ? place : filter.placeId && a.placeId !== filter.placeId) return false;
    if (filter.exhibitionId === 'permanent' ? a.exhibitionId : filter.exhibitionId && a.exhibitionId !== filter.exhibitionId) return false;
    if (filter.from && !(day >= filter.from)) return false;
    if (filter.to && !(day <= filter.to)) return false;
    if (!words.length) return true;
    const haystack = [a.title, a.artist, a.year, a.medium, a.period, a.labelText, a.note, place?.name, place?.city]
      .join(' ').toLowerCase();
    return words.every((w) => haystack.includes(w));
  });
}
