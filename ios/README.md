# 아트 갤러리 아이폰 앱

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
| 사진 보관함·권한·원본 재연결 | `ArtGallery/Photos/` |
| 저장하는 자료, iCloud 동기화 스위치 | `ArtGallery/Models/` |
| 위키백과·기기 안 AI 설명 | `ArtGallery/Explain/` |
| 어떤 작품인지 찾기 | `ArtGallery/Analysis/ArtworkCatalog.swift`, `ArtworkMatcher.swift` (정확도 시험: `tools/artindex/`) |
| 화면 | `ArtGallery/Features/` 안의 기능별 폴더 |
| 색, 공통 부품, 잠금 | `ArtGallery/App/` |

`GalleryCore`는 Apple 전용 기능을 쓰지 않는 규칙 모음이라 화면과 따로 시험할 수 있습니다: `cd ios/GalleryCore && swift test`

앱 시험은 Xcode에서 ⌘U입니다. GitHub에 올리면 `.github/workflows/ios.yml`이 빌드, 시험, 화면 캡처를 대신 합니다.
