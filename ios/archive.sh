#!/bin/bash
# 배포용 앱을 서명 없이 만듭니다. 서명은 설치 도구나 TestFlight 단계에서 합니다.
# 사용법: archive.sh [앱 고유 이름] [빌드 번호]
set -eo pipefail
cd "$(dirname "$0")"
ARGS=(CODE_SIGNING_ALLOWED=NO)
if [ -n "$1" ]; then ARGS+=("PRODUCT_BUNDLE_IDENTIFIER=$1"); fi
if [ -n "$2" ]; then ARGS+=("CURRENT_PROJECT_VERSION=$2"); fi
xcodebuild archive -project ArtGallery.xcodeproj -scheme ArtGallery -configuration Release -destination 'generic/platform=iOS' \
  -archivePath release.xcarchive "${ARGS[@]}" 2>&1 | tee build.log | grep -E '^/.*(error|warning):|^error:|\*\* '
