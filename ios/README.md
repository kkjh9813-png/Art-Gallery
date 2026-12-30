# Art Gallery 아이폰 앱

서버 없이 아이폰 안에서만 동작하는 SwiftUI 앱입니다. iOS 17 이상에서 돌아갑니다.

## 내 아이폰에 설치하기

- **맥이 없으면** [`INSTALL.md`](INSTALL.md)를 따라 하세요.
- 맥이 있으면 Xcode 26 이상에서 `ios/ArtGallery.xcodeproj`를 열고, **Signing & Capabilities**에서 Team을 고르고 Bundle Identifier를 나만의 이름으로 바꾼 뒤, 아이폰을 연결해 실행(▶)합니다.

## 어디를 고치면 되나요?

| 고치고 싶은 것 | 파일 |
| --- | --- |
| 작품·명판·추가 컷 구분 기준 | `GalleryCore/Sources/GalleryCore/PhotoKind.swift` |
| 날짜·GPS로 방문 묶기 | `GalleryCore/…/VisitPlanner.swift` |
| 앱에 든 미술관 목록 | `GalleryCore/…/Museums.swift` |
| 명판 글에서 제목·작가 뽑기 | `GalleryCore/…/LabelParser.swift` |
| "이렇게 보세요" 문구 | `GalleryCore/…/ViewingGuide.swift` |
| 새 사진·바뀐 사진만 분석 | `GalleryCore/…/LibraryDiff.swift`, `ArtGallery/Analysis/LibraryScanner.swift` |
| 사진 내용 분석(Vision) | `ArtGallery/Analysis/VisionAnalyzer.swift` |
| 자동 찾기에서 그림·전시물만 고르는 기준 | `ArtGallery/Analysis/ExhibitModel.swift`, 다시 배우기: `tools/artfilter/` |
| 부분별 의미(상징) | `ArtGallery/Explain/PartsFinder.swift`, `GalleryCore/…/Meanings.swift` |
| 찍은 날 열린 전시회 찾기, 인증키, 사진 위 전시회 이름 | `ArtGallery/Exhibitions/`, `GalleryCore/…/ExhibitionListing.swift`, `CultureInfo.swift` |
| 포스터·입장권에서 전시회 이름 읽기 | `ArtGallery/Exhibitions/PosterReader.swift`, `GalleryCore/…/PosterText.swift` |
| 이미지 분석을 한 번에 하나씩 하기 | `ArtGallery/Analysis/VisionQueue.swift` |
| 읽은 전시회로 같은 날 사진 묶기 | `ArtGallery/Exhibitions/VisitGrouping.swift` |
| 상설 전시와 특별전 나누기 | 규칙: `GalleryCore/…/VisitSplit.swift`, 묶음에 적용: `ArtGallery/Exhibitions/VisitDivider.swift`, 저장한 기록 다시 나누기: `ArtGallery/Features/Visits/VisitSplitView.swift` |
| 작품 고르기 / 고르기 전 확인 | `ArtGallery/Features/Artwork/WorkFinderView.swift` / `WorkConfirmView.swift` (바꾸는 규칙: `Models.swift`의 `replace`) |
| 작품 제목 "원어 (한국어)" | `GalleryCore/…/CatalogWork.swift`의 `fullTitle`, `Wikidata.swift`의 `originalTitle`, 예전 제목 바꾸기: `ArtGallery/Explain/TitleUpdater.swift` |
| 작가별로 보기 / 작가 이름을 "원어 (한국어)"로 보여 주기 | `ArtGallery/Features/Artists/` / `GalleryCore/…/ArtistBook.swift` |
| 방문 기록 화면 / 지우기 확인 창 / 지우는 규칙 | `ArtGallery/Features/Visits/VisitsView.swift` / `DeleteRecords.swift` / `ArtGallery/Models/RecordDeletion.swift` |
| 앱 아이콘 | `tools/icon/icon.svg` |
| 사진 보관함·권한·원본 재연결 | `ArtGallery/Photos/` |
| 저장하는 자료, iCloud 동기화 스위치 | `ArtGallery/Models/` |
| 인터넷 요청(모두 이곳을 지남) | `ArtGallery/Net/WebClient.swift` |
| 위키백과·기기 안 AI 설명 | `ArtGallery/Explain/` (쓰는 순서: `ArtworkWriter.swift`, 위키백과: `WikipediaClient.swift`) |
| 사진 불러오기 / 작품·명판 구분과 글 읽기 / 작품으로 저장 | `ArtGallery/Photos/PhotoImport.swift` / `PhotoReading.swift` / `ArtworkSaving.swift` |
| 여러 장소 사진을 묶음으로 나누기 | `ArtGallery/Features/Discover/DraftGroups.swift` |
| 저장 전 확인 화면 / 준비 과정 / 저장 과정 / 사진 한 줄 / 기다리는 화면 | `ArtGallery/Features/Discover/`의 `DraftReviewView.swift` / `DraftLoader.swift` / `DraftSaving.swift` / `DraftRow.swift` / `WorkingView.swift` |
| 지도 화면 / 핀과 작품 목록 / 아래쪽 장소 목록 | `ArtGallery/Features/Map/`의 `MapScreen.swift` / `MapPins.swift` / `PlaceStrip.swift` |
| 넘긴 방문을 다시 제안하지 않기, 모든 사진 다시 확인하기 | `GalleryCore/…/VisitPlanner.swift`의 `pending`, `ArtGallery/Analysis/LibraryScanner.swift` |
| 그림의 일부만 찍은 사진 | `ArtworkMatcher.swift`의 `tiles`·`compare`, 전체 그림 보여 주기: `ArtGallery/Features/Artwork/WholePictureView.swift` |
| 어떤 작품인지 찾기 | `ArtGallery/Analysis/ArtworkCatalog.swift`(찾기), `ArtworkMatcher.swift`(그림 비교), `CatalogStore.swift`(받은 자료 보관) (정확도 시험: `tools/artindex/`) |
| 화면 | `ArtGallery/Features/` 안의 기능별 폴더 |
| 색, 공통 부품, 잠금, 기록 파일 보호 | `ArtGallery/App/` (보호: `DataProtection.swift`) |

`GalleryCore`는 Apple 전용 기능을 쓰지 않는 규칙 모음이라 화면과 따로 시험할 수 있습니다: `cd ios/GalleryCore && swift test`

앱 시험은 Xcode에서 ⌘U입니다. GitHub에서는 Actions → iOS → **Run workflow**를 눌렀을 때만 `.github/workflows/ios.yml`이 빌드, 시험, 화면 캡처를 합니다. 표준 무료 맥만 쓰고, 저장소가 비공개면 돌지 않습니다.
