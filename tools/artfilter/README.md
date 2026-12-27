# 전시물 사진 구분 기준 만들기

자동으로 찾을 때 "그림·전시물인가?"를 가리는 숫자(`ios/ArtGallery/Resources/ExhibitModel.json`)를 만드는 곳입니다.

1. `photos.json`, `photos2.json`, `photos3.json`(인물 사진과 초상화. `posing`은 `measure.swift`가 사람을 오려 전시장 사진 앞에 세운 것입니다), `photos4.json`(배우는 데 쓰지 않고 채점만 하는 인물·가족 사진과 초상화): 위키미디어 공용 공개 사진의 파일 이름(종류, 전시물이면 1, 파일 이름). 사진 자체는 저장소에 없습니다.
2. `measure.swift`: 맥에서 사진을 받아 Apple Vision의 그림 특징을 잽니다. GitHub의 Actions → 전시물 구분 → Run workflow로 돌립니다.
3. `train.py`: 측정 기록으로 숫자를 배우고 정확도를 보여 줍니다.

잘못 고르는 사진 종류가 있으면 그 종류를 목록에 더해 다시 배우면 됩니다. 사용자의 사진은 쓰지 않습니다.
