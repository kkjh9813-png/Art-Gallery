// 찍은 순서대로 "작품 + 그 작품의 명판·추가 컷"을 한 묶음으로 만드는 규칙
export function bundlePhotos(photos) {
  const bundles = [];
  let waiting = []; // 첫 작품보다 먼저 찍은 명판은 그 작품에 붙입니다.
  for (const photo of photos) {
    if (photo.kind === 'art') {
      bundles.push([...waiting, photo]);
      waiting = [];
    } else if (bundles.length) bundles.at(-1).push(photo);
    else waiting.push(photo);
  }
  if (waiting.length) bundles.push(waiting);
  return bundles;
}
