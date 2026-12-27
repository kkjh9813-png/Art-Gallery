#!/bin/bash
# 이 앱은 Xcode 26 이상이 필요합니다. 맥에 기본으로 잡힌 것이 낮으면 깔려 있는 것 가운데 가장 새것으로 바꿉니다.
set -eo pipefail
major() { xcodebuild -version | awk 'NR==1 { split($2, v, "."); print v[1] }'; }
if [ "$(major)" -lt 26 ]; then
  NEW=$(ls -d /Applications/Xcode_*.app | grep -viE 'beta|_rc|candidate' | sort -V | tail -1)
  sudo xcode-select -s "$NEW"
fi
echo "맥: $(sw_vers -productVersion) $(uname -m)"
xcodebuild -version
[ "$(major)" -ge 26 ] || { echo "::error::이 맥에는 Xcode 26 이상이 없습니다. 다른 맥 종류를 골라 주세요."; exit 1; }
