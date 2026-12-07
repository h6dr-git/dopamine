#!/bin/zsh
# 앱 아이콘 컴파일: bundle/AppIcon.icon(Icon Composer 원본) → bundle/Resources/{Assets.car, AppIcon.icns}
#
# macOS 26 이후의 리퀴드 글래스 아이콘(.icon)은 Xcode의 actool로만 컴파일된다.
# 결과물은 저장소에 커밋해 두므로 install.sh는 Xcode가 없는 맥에서도 그대로 동작한다 —
# 아이콘을 고쳤을 때만 이 스크립트를 다시 돌리고, install.sh로 앱에 반영하면 된다.
#   - Assets.car   : 실제 아이콘(CFBundleIconName, macOS 13+ 전부). 26+는 유리 질감·다크·투명·틴트 모드를
#                    시스템이 직접 그리고, 13~15는 actool이 같이 넣어 둔 평면 이미지를 쓴다.
#   - AppIcon.icns : 에셋 카탈로그를 못 읽는 도구용 소형 대체본(CFBundleIconFile, 최대 256px).
# 아이콘 수정: Xcode에 들어 있는 Icon Composer로 bundle/AppIcon.icon 을 열어 고친다.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SRC="$ROOT/bundle/AppIcon.icon"
OUT="$ROOT/bundle/Resources"
# 맥 전체의 기본 개발 도구(xcode-select)는 건드리지 않고, 이 명령에만 Xcode를 지정한다.
DEV="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
ACTOOL="$DEV/usr/bin/actool"

if [ ! -x "$ACTOOL" ]; then
  echo "❌ actool을 못 찾았어요: $ACTOOL"
  echo "   Xcode(26 이상)를 설치하거나, 다른 위치라면 DEVELOPER_DIR=<Xcode>/Contents/Developer 로 알려 주세요."
  exit 1
fi

TMP="$(mktemp -d -t dopamine-icon)"
trap 'rm -rf "$TMP"' EXIT

if ! DEVELOPER_DIR="$DEV" "$ACTOOL" "$SRC" \
     --compile "$TMP" \
     --platform macosx \
     --minimum-deployment-target 13.0 \
     --app-icon AppIcon \
     --output-partial-info-plist "$TMP/partial.plist" \
     --output-format human-readable-text --notices --warnings --errors; then
  echo "❌ actool 실패. 'A required plugin failed to load'가 보이면 Xcode 첫 실행 설정이 안 된 것 — 한 번만:"
  echo "   sudo $DEV/usr/bin/xcodebuild -runFirstLaunch"
  exit 1
fi

mkdir -p "$OUT"
cp -f "$TMP/Assets.car" "$OUT/Assets.car"
cp -f "$TMP/AppIcon.icns" "$OUT/AppIcon.icns"
echo "OK — bundle/Resources 의 Assets.car·AppIcon.icns 갱신. 앱에 반영: ./install.sh"
