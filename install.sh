#!/bin/zsh
# 도파민 빌드 + 설치 (재실행해도 안전 — 업데이트 겸용)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$HOME/Applications/도파민.app"
LABEL="com.akf0526.dopamine"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

# bundle/의 템플릿을 이 맥의 값으로 채운다: __USER__ → 설치하는 계정, __APP_BIN__ → 설치된 앱 실행 파일.
render() {
  local text
  text="$(<"$1")"
  text="${text//__USER__/$(id -un)}"
  text="${text//__APP_BIN__/$APP/Contents/MacOS/Dopamine}"
  printf '%s\n' "$text"
}

# 명령어 라인 도구가 꼬인 맥용 대체 빌드: swiftc로 직접 컴파일(단일 실행 타깃이라 결과물은 같다).
# 컴파일러와 기본 SDK 버전이 어긋나면("this SDK is not supported by the compiler")
# 설치된 다른 SDK를 최신순으로 시도한다. 그 밖의 오류(코드 오류 등)는 그대로 보여 주고 멈춘다.
build_with_swiftc() {
  local out="$ROOT/.build/release/Dopamine" log="$ROOT/.build/swiftc.log" sdk
  local -a sdks
  mkdir -p "$ROOT/.build/release"
  sdks=("$(xcrun --show-sdk-path 2>/dev/null || true)" /Library/Developer/CommandLineTools/SDKs/MacOSX*.sdk(NOn) /Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX*.sdk(NOn))
  for sdk in "${sdks[@]}"; do
    [ -n "$sdk" ] && [ -d "$sdk" ] || continue
    echo "→ swiftc 빌드 시도: ${sdk:t}"
    if xcrun swiftc -O -module-name Dopamine -target "$(uname -m)-apple-macosx13.0" -sdk "$sdk" \
         -o "$out" "$ROOT"/Sources/Dopamine/*.swift 2>"$log"; then
      echo "   성공"
      return 0
    fi
    if ! grep -q "SDK is not supported by the compiler" "$log"; then
      cat "$log"
      return 1
    fi
    echo "   이 SDK는 컴파일러와 버전이 안 맞음 — 다음 SDK"
  done
  echo "❌ 맞는 SDK를 못 찾았어요. 명령어 라인 도구 설치가 끝났는지 확인 후 다시 실행하세요."
  return 1
}

# SwiftPM 빌드가 기본. swift-package 자체가 안 뜨는 맥(dyld: Symbol not found …)에선 대체 빌드.
if ! swift build -c release --package-path "$ROOT"; then
  echo "⚠️ swift build 실패 — swiftc로 직접 빌드합니다."
  build_with_swiftc
fi

mkdir -p "$APP/Contents/MacOS"
cp -f "$ROOT/bundle/Info.plist" "$APP/Contents/Info.plist"
cp -f "$ROOT/.build/release/Dopamine" "$APP/Contents/MacOS/Dopamine"
# 앱 아이콘: build-icon.sh가 bundle/AppIcon.icon(Icon Composer 원본)을 컴파일해 둔 결과물이라 Xcode 없이도 설치된다.
# 서명에 포함되도록 서명 전에 넣고, 이전 설치의 찌꺼기가 남지 않게 통째로 교체한다.
if [ -d "$ROOT/bundle/Resources" ]; then
  rm -rf "$APP/Contents/Resources"
  cp -R "$ROOT/bundle/Resources" "$APP/Contents/Resources"
fi
codesign --force -s - "$APP"
# Finder·Spotlight가 예전(빈) 아이콘을 붙들고 있지 않게 번들을 다시 등록한다.
touch "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" || true

# 뚜껑 닫기 모드(pmset disablesleep)를 암호 없이 켜고 끄기 위한 sudoers 규칙.
# 최초 1회 관리자 암호 창이 뜬다. visudo 검증 통과본만 설치된다.
# 이게 없어도 앱은 동작하지만, 켤 때마다 암호를 묻고 시간 예약 자동 꺼짐이 무인으로 동작하지 못한다.
if [ ! -f /private/etc/sudoers.d/dopamine ]; then
  echo "뚜껑 닫기 모드 설정: 관리자 암호 창이 뜹니다 (최초 1회)."
  # 다운로드·문서·데스크탑 폴더는 macOS 개인정보 보호(TCC) 때문에 관리자 권한 셸도 못 읽는다
  # ("visudo: unable to open … Operation not permitted") → 임시 폴더로 복사해서 넘긴다.
  SUDOERS_SRC="$(mktemp -t dopamine-sudoers)"
  render "$ROOT/bundle/dopamine.sudoers" > "$SUDOERS_SRC"
  /usr/bin/osascript - "$SUDOERS_SRC" <<'APPLESCRIPT' || echo "⚠️ 건너뜀 — 뚜껑 닫기 모드를 켤 때마다 암호를 묻게 됩니다. 다시 시도: install.sh 재실행"
on run argv
  set src to quoted form of (item 1 of argv)
  do shell script "/bin/mkdir -p /private/etc/sudoers.d && /usr/sbin/visudo -cf " & src & " && /usr/bin/install -o root -g wheel -m 0440 " & src & " /private/etc/sudoers.d/dopamine" with administrator privileges with prompt "도파민이 '뚜껑 닫기 모드'용 잠자기 설정 권한을 준비합니다 (최초 1회)."
end run
APPLESCRIPT
  rm -f "$SUDOERS_SRC"
fi

plist_get() { /usr/libexec/PlistBuddy -c "Print :$1" "$2" 2>/dev/null; }

# 같은 앱을 띄우는 다른 이름의 LaunchAgent를 치운다. 라벨만 바꾼 옛 사본이 남아 있으면
# 로그인할 때마다 앱이 두 번 떠서 메뉴바 알약이 두 개가 된다.
# 판별: 실행 파일이 든 앱 번들의 번들 ID가 도파민 것인지 — 라벨·파일 이름·설치 위치와 무관하게 잡힌다.
# 지우지 않고 ~/Library/LaunchAgents/.dopamine-retired/ 로 옮긴다(launchd는 하위 폴더를 읽지 않는다).
# 되돌리기: 그 파일을 ~/Library/LaunchAgents/ 로 다시 옮기고 launchctl bootstrap "gui/$(id -u)" <파일>.
retire_duplicate_agents() {
  local bundle_id other prog label retired="$HOME/Library/LaunchAgents/.dopamine-retired"
  bundle_id="$(plist_get CFBundleIdentifier "$ROOT/bundle/Info.plist")"
  for other in "$HOME"/Library/LaunchAgents/*.plist(N); do
    [ "$other" = "$PLIST" ] && continue
    prog="$(plist_get ProgramArguments:0 "$other" || plist_get Program "$other" || true)"
    [[ "$prog" == */Contents/MacOS/* ]] || continue
    [ "$(plist_get CFBundleIdentifier "${prog%/MacOS/*}/Info.plist" || true)" = "$bundle_id" ] || continue
    label="$(plist_get Label "$other" || true)"
    [ -n "$label" ] && launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
    mkdir -p "$retired"
    mv -f "$other" "$retired/"
    echo "→ 같은 앱을 띄우던 다른 LaunchAgent 정리: ${other:t} → ${retired:t}/"
  done
  return 0
}

mkdir -p "$HOME/Library/LaunchAgents"
retire_duplicate_agents
render "$ROOT/bundle/$LABEL.plist" > "$PLIST"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
# launchd 밖에서 띄운 인스턴스도 끝낸다(SIGTERM → 잠자기 설정 원복 후 종료). 잠금이 계정별이라 이 계정 것만.
pkill -TERM -U "$(id -u)" -x Dopamine 2>/dev/null || true
# 이전 인스턴스가 완전히 끝나기 전에 bootstrap하면 EIO가 나거나, 새 앱이 '이미 실행 중'으로 보고 바로 끝나 버린다.
for i in {1..25}; do
  launchctl print "gui/$(id -u)/$LABEL" >/dev/null 2>&1 || pgrep -U "$(id -u)" -x Dopamine >/dev/null || break
  sleep 0.2
done
launchctl bootstrap "gui/$(id -u)" "$PLIST"

# 새 앱이 실제로 떠 있을 때만 OK. 이전 도파민이 위 5초 안에 안 끝나면(예: 앱이 띄운 암호 창이 열려 있을 때)
# 새 앱은 잠금에 막혀 바로 끝나고, 나중에 옛 앱마저 끝나면 알약이 하나도 안 남는다 — 그때는 알려 준다.
sleep 1
state="$(launchctl print "gui/$(id -u)/$LABEL" 2>/dev/null || true)"
if [[ "$state" == *"state = running"* ]]; then
  echo "OK — 메뉴바에 💊 아이콘이 떴는지 확인하세요."
else
  echo "⚠️ 새 도파민이 뜨지 못했어요 — 이전 도파민이 아직 안 끝난 것 같아요(열린 암호 창 등). 그 창을 닫고 install.sh를 다시 실행하세요."
  exit 1
fi
