# 아트 갤러리

미술관과 전시회에서 찍은 사진을 정리하는 개인용 앱입니다. 휴대폰 브라우저에서 열고 "홈 화면에 추가"하면 앱처럼 쓸 수 있습니다.

## 할 수 있는 일

- **고른 사진만 가져오기**: 갤러리 전체 권한을 요구하지 않습니다.
- **날짜·시간**: 사진의 촬영 정보에서 읽습니다. 없으면 파일 날짜를 쓰고 그렇다고 표시합니다.
- **작품 + 명판 묶음**: 찍은 순서대로 한 작품으로 묶고, 명판의 글도 저장합니다.
- **전시회 분류**: 국가·도시·장소·전시회·기간으로 나누고 찾습니다.
- **작품 설명**: 설명, 배경 이야기, 특징, 감상 포인트를 AI가 써 줍니다(선택).
- **지도**: 다녀온 곳을 미술관별·전시회별로 묶어 봅니다.

## 내 컴퓨터에서 실행하기

[Node.js](https://nodejs.org) 22.13 이상이 필요합니다.

```bash
npm install
```

```bash
npm start
```

브라우저에서 http://localhost:3000 을 엽니다. 설정을 바꾸려면 `.env.example`을 `.env`로 복사해서 값을 채웁니다.
AI 설명을 쓰려면 [Claude Console](https://platform.claude.com)에서 만든 키를 `ANTHROPIC_API_KEY`에 넣고, 앱의 설정 화면에서 켭니다. 요금은 키 주인에게 청구됩니다.

## 휴대폰과 다른 사람도 쓰게 하려면

인터넷에 연결된 서버에 올려야 합니다. Docker를 지원하고 **영구 디스크**와 **HTTPS**를 제공하는 곳이면 됩니다.

1. `npm run make-key`로 `MASTER_KEY`를 만들어 서버의 비밀 환경 변수에 넣고, 따로도 보관합니다.
2. `SIGNUP_CODE`를 정합니다. 비워 두면 주소를 아는 누구나 가입할 수 있습니다.
3. 영구 디스크를 `/data`에 연결합니다. 연결하지 않으면 재배포할 때 사진이 사라집니다.
4. 프록시 뒤라면 `TRUST_PROXY=1`로 둡니다.
5. `/data`를 주기적으로 백업합니다. 사진을 복구하려면 백업과 `MASTER_KEY`가 모두 필요합니다.

운영 모드에서는 HTTPS가 아니면 로그인되지 않습니다.

## 보안

| 걱정 | 막는 방법 | 파일 |
|---|---|---|
| 다른 사용자가 내 사진을 봄 | 모든 조회에서 주인을 확인하고, 남의 것은 "없음"으로 응답 | `server/db.js`의 `getOwned` |
| 사진 주소가 새어 나감 | 주소를 알아도 주인이 로그인하지 않으면 열리지 않음 | `server/features/photos.js` |
| 서버 디스크가 유출됨 | 사용자마다 다른 키로 사진을 암호화(AES-256-GCM) | `server/security/crypto.js` |
| 사진 속 위치·기기 정보 | 저장할 때 모두 제거 | `server/features/photo-store.js` |
| 브라우저에 사진이 남음 | 캐시 금지, 로그아웃 때 비움 | `server/security/headers.js` |
| 비밀번호 유출·대입 | scrypt 해시로만 저장, 시도 횟수 제한 | `server/security/` |

알아 둘 한계:

- 사진 파일은 암호화되지만 제목·메모·장소·이메일 같은 **글은 데이터베이스에 그대로** 저장됩니다.
- `MASTER_KEY`를 가진 **서버 관리자는 기술적으로 사진을 열 수 있습니다.** 믿는 사람이 서버를 운영해야 합니다.
- 밖으로 나가는 것은 두 가지뿐이고 설정에서 끌 수 있습니다: AI 설명(사진을 Anthropic으로 전송, 기본 꺼짐), 상세 지도(보는 지역이 OpenStreetMap에 전달, 기본 켜짐).
- 사진은 긴 변 2560픽셀로 줄여 저장합니다. 원본은 휴대폰에 따로 보관하세요.
- 비밀번호를 잊으면 서버에서 `npm run reset-password -- 이메일`로 새로 정합니다.

## 고치고 싶을 때 볼 파일

| 고칠 것 | 파일 |
|---|---|
| 색·글자 크기 | `public/css/base.css` |
| 화면별 모양 | `public/css/screens.css` |
| AI 설명의 말투·항목 | `server/features/ai/prompts.js` |
| 미술관 목록·위치 | `public/js/data/museums.js` |
| 작품 목록과 필터 | `public/js/features/library/` |
| 작품 상세·수정 | `public/js/features/artwork/` |
| 사진 추가와 명판 묶는 규칙 | `public/js/features/upload/` |
| 방문 기록 | `public/js/features/visits/` |
| 장소·전시회 입력 | `public/js/features/places/`, `server/features/places.js` |
| 지도 | `public/js/features/map/` |
| 로그인·계정 | `public/js/features/auth/`, `server/features/auth.js` |
| 저장하는 항목(데이터 구조) | `server/db.js` |
| 새 화면 추가 | `public/js/main.js`의 `SCREENS` |

고친 뒤에는 테스트를 돌려 주세요. 다른 사용자에게 자료가 보이지 않는지도 함께 확인합니다.

```bash
npm test
```
