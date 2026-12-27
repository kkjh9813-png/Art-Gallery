# 전시물 사진 구분 기준 만들기

자동으로 찾을 때 "그림·전시물인가?"를 가리는 숫자(`ios/ArtGallery/Resources/ExhibitModel.json`)를 만드는 곳입니다.

1. `photos.json`, `photos2.json`: 위키미디어 공용 공개 사진의 파일 이름(종류, 전시물이면 1, 파일 이름). 사진 자체는 저장소에 없습니다.
2. `measure.swift`: 맥에서 사진을 받아 Apple Vision의 그림 특징을 잽니다. 이 폴더를 고쳐 올리면 `.github/workflows/art-filter.yml`이 대신 돌립니다.
3. `train.py`: 측정 기록으로 숫자를 배우고 정확도를 보여 줍니다.

잘못 고르는 사진 종류가 있으면 그 종류를 목록에 더해 다시 배우면 됩니다. 사용자의 사진은 쓰지 않습니다.
