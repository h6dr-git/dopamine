# 도파민 — 뚜껑을 닫아도 맥이 안 잠드는 메뉴바 토글

메뉴바 💊 아이콘을 **누르면 켜지고, 다시 누르면 꺼짐**. 켜져 있는 동안은 **뚜껑을 닫아도** 맥이 잠들지 않음. 터미널에 긴 작업(예: claude)을 걸어 두고 맥북을 접어도 계속 돌아감.

## 동작
- **왼클릭**: 토글. 켜짐 = 채워진 알약(💊 fill), 꺼짐 = 빈 알약(outline).
- **오른클릭(또는 ⌃클릭)**: 컴팩트 팝오버 열기 — 메인 토글 스위치 · **로터리 타이머 다이얼**(1바퀴 = 1시간, 5분 단위, 뱅글뱅글 돌려 최대 12시간까지 설정 · 트랙패드 스크롤 및 햅틱 지원 · 작동 중엔 메뉴바에 남은 시간 표시) · **로그인 시 자동 켜기(허브용)** 설정 카드 · 종료(`⌘Q`).
- **로그인하면 자동 켜기 (허브용)**: 체크하면 바로 켜지고, 이후 앱이 뜰 때마다(로그인·재시동·`install.sh` 재실행) 암호 없이 자동으로 켜짐. **sudoers 규칙(아래 권한)이 있어야 함**(없으면 암호를 묻지 않고 꺼진 채로 시작). 맥마다 따로 저장(`defaults read com.akf0526.dopamine autoOnAtLogin`) — 집에 늘 켜 두는 맥 같은 허브용 맥에서만 체크. 체크 해제는 다음 실행부터 적용(지금 상태는 그대로, 끄기는 클릭). 재시동 후 로그인 화면에서 멈춰 있으면 로그인 전까지 앱이 안 뜨므로, 그때는 뚜껑 열고 로그인 1회.
- **켜짐** = ① `pmset -a disablesleep 1` — 뚜껑을 닫아도 시스템이 안 잠듦(root 필요) + ② `caffeinate -is` — 뚜껑 열어 둔 동안 유휴 잠자기만 방지(화면은 macOS 평소 설정대로 알아서 꺼짐).
- **전원 무관**: 충전기 없이 **배터리로도 그대로 유지**. `SleepDisabled`는 시스템 전역 플래그라서(충전기가 필요한 건 애플 공식 closed-display 모드 쪽). 배터리는 계속 줄고, 잔량이 바닥나면 그때는 잠듦.
- **터미널에서**: `pkill -USR1 -x Dopamine` = 토글, `pkill -USR2 -x Dopamine` = 1시간만 켜기.

## 안전장치 (💊 채워짐일 때만 뚜껑 닫아도 안 잠듦, 그 외엔 평소 정책)
- 끄기·종료·시간 만료 때 `disablesleep 0`으로 원복. `launchctl bootout`·로그아웃의 SIGTERM과 `willPowerOff` 알림도 잡아서 원복.
- 외부에서 `pmset` 설정이 바뀌거나 `caffeinate`가 비정상 종료돼도 메뉴 열기·절전 복귀·주기 점검 때 실제 시스템 상태와 자동 동기화.
- 크래시 등으로 `disablesleep 1`이 남아 있으면 **다음 실행(로그인) 때 자동 청소**. 앱은 항상 꺼진 상태로 시작(‘로그인하면 자동 켜기’를 체크한 맥만 예외 — 켜진 채로 시작).
- caffeinate는 `-w <앱 pid>`로 앱과 운명 공동체 — 앱이 죽으면 같이 종료.
- **늘 하나만 실행**(계정마다): 이미 떠 있으면 새로 뜬 쪽은 아무것도 건드리지 않고 바로 종료(`~/Library/Application Support/com.akf0526.dopamine/instance.lock`에 flock — 앱이 죽으면 잠금도 자동으로 풀림). 로그인 때 앱을 띄우는 게 둘이어도 알약은 하나. 서로 모르는 두 인스턴스가 잠자기 설정을 엇갈리게 바꿔서 채워진 알약인데도 뚜껑을 닫으면 잠드는 일도 없음.
- 켜기·끄기에 실패하면(암호 취소 등) 어중간한 상태 없이 이전 상태를 일관되게 유지.
- ⚠️ **켠 채로 가방에 넣지 말 것** (발열·배터리). 충전기는 필수가 아니고 배터리 절약용 권장.

## 권한 (sudoers)
`pmset disablesleep`은 root가 필요해서, 설치 때 관리자 암호 **1회**로 `/etc/sudoers.d/dopamine`을 설치. 내용은 `bundle/dopamine.sudoers`(설치하는 계정 이름이 채워짐)이고, **정확히 `pmset -a disablesleep 1`·`0` 두 명령만** 암호 없이 허용. 덕분에 토글이 조용히 동작하고, 시간 예약 자동 꺼짐·‘로그인하면 자동 켜기’·종료 원복 같은 무인 동작도 가능. 규칙이 없으면 직접 켜고 끌 때마다 암호 창이 뜨고, 무인 동작은 실패함(허브 맥은 규칙 필수).

## 요구 사항
- macOS 13 이상
- Xcode 명령어 라인 도구(`xcode-select --install`)
- 관리자 계정(최초 설치 때 암호 1회)

## 설치 (업데이트도 동일)
```sh
git clone https://github.com/h6dr-git/dopamine
cd dopamine
./install.sh
```
설치물: `~/Applications/도파민.app` + `~/Library/LaunchAgents/com.akf0526.dopamine.plist`(로그인 때 자동 시작, 꺼진 상태로) + `/etc/sudoers.d/dopamine`(최초 1회). 업데이트는 `git pull` 후 `./install.sh` 다시 실행. `swift build`가 안 되는 맥에서는 `swiftc`로 직접 빌드하는 대체 경로를 자동으로 시도.

같은 앱을 띄우는 다른 이름의 LaunchAgent(예: 라벨만 바꾼 옛 사본)가 있으면 설치 때 내리고 `~/Library/LaunchAgents/.dopamine-retired/`로 옮김(지우지 않음). 그대로 두면 로그인할 때마다 앱이 두 번 실행됨. 판별은 실행 파일이 든 앱의 번들 ID로 해서 라벨·파일 이름이 뭐든 잡힘.

## 구조
- `Sources/Dopamine/` — 메뉴바 앱(AppKit, 서드파티 의존성 0). `main`/`AppController`/`PopoverController`(팝오버·로터리 타이머 다이얼)/`Awake`(caffeinate)/`LidMode`(pmset)/`SingleInstance`(중복 실행 방지).
- `bundle/` — 앱 Info.plist + LaunchAgent plist + sudoers 템플릿 + 앱 아이콘(`AppIcon.icon` 원본, `Resources/` 컴파일본).
- 메뉴바 구조는 [claude-pace](https://github.com/h6dr-git/claude-pace)에서 재사용.

## 앱 아이콘
일렉트릭 바이올렛 배경에 마젠타·골드 투톤 캡슐(메뉴바 알약과 같은 -45°)과 오른쪽 위 노란 반짝이를 올린 **리퀴드 글래스** 아이콘(macOS 26+ 방식). 메뉴바 앱이라 독에는 안 뜨고 Finder·Spotlight 같은 곳에서 보임.
- 원본: `bundle/AppIcon.icon` — Icon Composer 형식(`icon.json` + 레이어 SVG). Xcode의 Icon Composer로 열어 수정.
- 컴파일본: `bundle/Resources/Assets.car` — 지원하는 모든 macOS(13+)가 `CFBundleIconName`으로 읽는 실제 아이콘. macOS 26+는 안의 레이어로 유리·다크·투명·틴트 모드를 시스템이 직접 그리고, 13~15는 함께 든 평면 이미지를 사용. `AppIcon.icns`는 에셋 카탈로그를 못 읽는 도구용 소형 대체본(`CFBundleIconFile`, 최대 256px). 둘 다 커밋돼 있어서 **설치에는 Xcode가 필요 없음**.
- 아이콘을 고쳤을 때만 다시 컴파일(Xcode 필요): `./build-icon.sh` → `./install.sh`로 반영.

## 제거
```sh
launchctl bootout "gui/$(id -u)/com.akf0526.dopamine"
rm -rf "$HOME/Applications/도파민.app" ~/Library/LaunchAgents/com.akf0526.dopamine.plist
defaults delete com.akf0526.dopamine 2>/dev/null
rm -rf "$HOME/Library/Application Support/com.akf0526.dopamine"
rm -rf ~/Library/LaunchAgents/.dopamine-retired
sudo rm -f /etc/sudoers.d/dopamine
sudo pmset -a disablesleep 0
```
`defaults delete`는 설정(‘로그인하면 자동 켜기’ 등)을 지움. `Application Support/com.akf0526.dopamine`에는 중복 실행 방지 잠금 파일이, `.dopamine-retired`에는 install.sh가 치워 둔 옛 LaunchAgent가 들어 있음(없으면 그냥 넘어감). 마지막 `pmset` 줄은 켜진 채였다면 원복.

## 만든 방식
기능·안전장치 결정과 실사용 검증은 직접, 코드는 AI 코딩 도구(Claude Code)로 작성.

## 라이선스
[MIT](LICENSE)
