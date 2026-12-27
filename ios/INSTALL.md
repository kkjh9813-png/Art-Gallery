# 맥 없이 아이폰에 설치하기

앱은 GitHub의 맥이 만들어 줍니다. iOS 17 이상이면 됩니다.

| | 방법 1. TestFlight | 방법 2. 무료 설치 |
| --- | --- | --- |
| 필요한 것 | 아이폰만 | 아이폰 + 처음 한 번 쓸 윈도우(또는 리눅스) PC |
| 비용 | 1년에 99달러 | 0원 |
| 다시 설치·갱신 | 90일마다 새 버전 | 7일마다 갱신 |
| 앱스토어 출시 | 그대로 이어짐 | 할 수 없음 |
| 만드는 곳 | Apple 공식 | Apple과 무관한 개인 개발 도구 |

잠깐 써 보려면 방법 2, 계속 쓰거나 앱스토어에 낼 생각이면 방법 1이 맞습니다.

---

## 방법 1. TestFlight (아이폰만으로)

모두 아이폰의 Safari에서 할 수 있습니다. **아래 키와 비밀번호는 채팅에 붙여 넣지 마세요.** GitHub 설정 화면에만 넣습니다.

1. **가입:** [Apple Developer Program](https://developer.apple.com/programs/enroll/)에 개인으로 가입합니다. 승인까지 시간이 걸릴 수 있습니다.
2. **팀 ID:** [Apple Developer 계정](https://developer.apple.com/account)의 Membership details에서 Team ID 10자리를 적어 둡니다.
3. **앱 이름표 등록:** [Identifiers](https://developer.apple.com/account/resources/identifiers/list)에서 **+** → App IDs → App을 고릅니다. Bundle ID는 Explicit으로, 세상에 하나뿐인 이름을 정합니다. 예: `com.내영문이름.artgallery`
4. **앱 만들기:** [App Store Connect](https://appstoreconnect.apple.com/apps) → **+** → 새로운 앱. 플랫폼은 iOS, 번들 ID는 3번에서 만든 것, SKU는 `artgallery`처럼 아무 이름이나 씁니다. 앱 이름은 앱스토어 전체에서 겹치지 않아야 합니다.
5. **올리기용 키:** App Store Connect → 사용자 및 액세스 → 통합 → App Store Connect API → 팀 키를 **Admin** 권한으로 만듭니다. 키 ID와 Issuer ID를 적고, `.p8` 파일을 내려받습니다. 파일은 **한 번만** 받을 수 있습니다.
6. **GitHub에 넣기:** 저장소의 Settings → Secrets and variables → Actions

   | 탭 | 이름 | 값 |
   | --- | --- | --- |
   | Secrets | `APPSTORE_KEY_ID` | 키 ID |
   | Secrets | `APPSTORE_ISSUER_ID` | Issuer ID |
   | Secrets | `APPSTORE_KEY` | `.p8` 파일의 내용 전체 (파일 앱에서 이름 끝을 `.txt`로 바꾸면 열립니다) |
   | Variables | `APPLE_TEAM_ID` | 팀 ID 10자리 |
   | Variables | `APP_BUNDLE_ID` | 3번에서 정한 Bundle ID |

7. **올리기:** Claude에게 "TestFlight에 올려 줘"라고 하거나, GitHub에서 작업 브랜치에 `.github/testflight-run.txt` 파일을 만들고 아무 글이나 적어 저장합니다. 다음에 다시 올릴 때는 그 글을 바꾸면 됩니다.
8. **설치:** App Store Connect의 TestFlight에서 **내부 테스트** 그룹을 만들고 자신을 넣습니다. 아이폰에 [TestFlight](https://apps.apple.com/app/testflight/id899247664) 앱을 설치하고 같은 Apple 계정으로 열면 설치할 수 있습니다.

Admin 키는 권한이 큽니다. 쓰지 않게 되면 5번 화면에서 폐기하세요.

---

## 방법 2. 무료 설치 (PC를 한 번 빌려서)

SideStore라는 도구로 설치합니다. **Apple 공식 도구가 아니고 Apple 계정으로 로그인해야 합니다.** 꺼려지면 이 용도로만 쓸 Apple 계정을 따로 만드는 것을 권합니다. iOS 버전에 따라 안 될 수 있으니 먼저 [공식 안내](https://docs.sidestore.io/docs/installation/prerequisites)를 확인하세요.

1. **앱 파일 받기 (PC에서):** GitHub 저장소 → **Actions** → **iOS** → 초록색 체크가 있는 맨 위 실행 → 아래쪽 Artifacts의 **ArtGallery-ipa**. 받은 zip을 풀면 `ArtGallery.ipa`가 나옵니다.
2. **PC 준비 (윈도우):** [Apple의 iTunes](https://apple.co/ms)와 [iloader](https://github.com/nab138/iloader/releases)를 설치합니다. iloader는 이 주소나 iloader.app에서만 받으세요.
3. **연결:** 아이폰을 케이블로 연결하고, 아이폰에 뜨는 "이 컴퓨터를 신뢰"를 허용합니다. iloader를 열고 Apple 계정으로 로그인합니다.
4. **SideStore와 앱 설치:** iloader에서 SideStore를 설치하고, 이어서 IPA 가져오기로 `ArtGallery.ipa`를 설치합니다. PC를 매주 쓸 수 있다면 SideStore 없이 `ArtGallery.ipa`만 설치하고 7일마다 같은 방법으로 덮어 설치해도 됩니다.
5. **아이폰 설정:** 설정 → 일반 → VPN 및 기기 관리에서 내 계정을 신뢰하고, 설정 → 개인정보 보호 및 보안 → **개발자 모드**를 켭니다. (개발자 모드 메뉴는 앱을 설치한 뒤에 나타납니다.)
6. **PC 없이 갱신하기:** [SideStore 안내](https://docs.sidestore.io/docs/installation/prerequisites)에 나온 LocalDevVPN을 앱스토어에서 받아 켭니다. SideStore의 My Apps에서 **+** 로 `ArtGallery.ipa`를 한 번 설치해 두면, 그다음부터는 7일 안에 Refresh만 누르면 됩니다. 이미 설치한 앱 위에 덮어 설치하고, 먼저 지우지 마세요.

기간이 지나면 앱이 열리지 않지만 기록은 남아 있고, 갱신하면 다시 열립니다. **앱을 지우면 기록도 지워지니** 지우지 말고 갱신하세요.

방법 2에서 방법 1로 바꾸면 서로 다른 앱으로 설치되어 기록이 옮겨지지 않습니다.
