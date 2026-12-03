# 혼세마왕 할일목록

화면 왼쪽 위에 항상 떠 있는 체크리스트 앱. 게임 업무창처럼 보이는 디자인 3종을 고를 수 있음.

## 내려받기

**[Releases 최신판](https://github.com/enyu2303/HSMW_Todolist/releases/latest)** 에서 받으세요. (무료)

| 컴퓨터 | 파일 |
|---|---|
| Mac (macOS 13 이상, 애플 칩·인텔 둘 다) | `HSMW_Todolist_V1-mac.dmg` → 열고 할일목록을 응용 프로그램 폴더로 끌기 |
| Windows 10·11 (64비트) | `HSMW_Todolist_V1-windows-setup.exe` (설치판) 또는 `HSMW_Todolist_V1-windows-portable.exe` (받아서 바로 실행) |

서명을 안 한 앱이라 처음 열 때 경고가 뜰 수 있어요.

- Mac: '열 수 없음' 창이 뜨면 시스템 설정 › 개인정보 보호 및 보안 › 맨 아래 **'그래도 열기'**
- Windows: 파란 'Windows의 PC 보호' 창에서 **'추가 정보'** › **'실행'**

구스구스덕·어몽어스 디자인은 게임 화면을 참고해 만든 팬메이드이고, 각 게임 제작사와 관계없어요.

- **디자인**: 기본 / 구스구스덕(맵 색 갈색·초록·보라·회색) / 어몽어스(한국어판 화면 기준)
- **글꼴**: 기본(운영체제 글꼴) / 게임(Noto Sans KR + Arimo, 앱 안에 들어 있음)
- **기능**: 체크, 진행 바, Enter로 추가, 더블클릭으로 수정, 마우스를 올리면 나오는 ✕로 삭제, 줄을 끌어 순서 바꾸기, 위쪽 바를 끌어 창 옮기기(위치 기억), 설정 창(폭·글자 크기·투명도), 모니터 선택, 숨기기
- **실행 취소 (2026-12-01~)**: Mac ⌘Z / ⇧⌘Z, Windows Ctrl+Z / Ctrl+Y(또는 Ctrl+Shift+Z)로 추가·체크·삭제·수정·순서 바꾸기·완료 지우기를 되돌림(100번까지, 앱을 끄면 사라짐). 상단바(트레이)·독·줄 오른쪽 클릭 메뉴에도 있음. 지운 글은 `지운 항목.md`(할일.md 옆)에 날짜와 함께 남음
- **저장**: Mac `~/Library/Application Support/할일목록/할일.md`, Windows `%APPDATA%\할일목록\할일.md` — `- [ ] 할 일` / `- [x] 끝낸 일` 형식이고, 파일을 직접 고쳐도 1.5초 안에 반영됨

## 폴더 구조

- `main.swift` — Mac판 전체 (SwiftUI + NSPanel, 메뉴 막대 아이콘, 설정 창)
- `build.sh` — Mac 앱 빌드 → `할일목록.app` (애플 칩·인텔 따로 빌드해서 lipo로 합침, ad-hoc 서명)
- `make-dmg.sh` — build.sh를 돌린 뒤 설치 파일 → `배포/혼세마왕_할일목록_V1-mac.dmg` (다른 판은 `V=V2 bash make-dmg.sh`)
- `fonts/` — Noto Sans KR · Arimo (둘 다 OFL, 라이선스 파일 포함). Mac 앱의 Contents/Resources/Fonts에 복사됨
- `win/` — Windows판 (Electron 33.2.1 + electron-builder 25.1.8). Mac판과 기능·디자인이 같음
  - `main.js` 창·트레이·메뉴·파일 저장 / `app.js` 목록 화면 / `style.css` 디자인 / `settings.html` 설정 창 / `preload.js` / `icon.js` (트레이·설치 아이콘 PNG를 그려 `build/icon.png`로 저장)
  - `fonts/` — 위와 같은 글꼴 사본 (@font-face로 씀)

## 빌드

### Mac (Xcode 또는 Command Line Tools 필요, macOS 13 이상)

    bash make-dmg.sh

### Windows 설치 파일 (Mac에서도 만들 수 있음, Node.js 필요)

    cd win
    npm install
    npm run dist:win

결과는 `win/dist/`의 `TodoList-Setup-1.0.0.exe`(설치판)와 `TodoList-Portable-1.0.0.exe`(설치 없이 실행). 배포할 때 이름을 바꿈:

- `혼세마왕_할일목록_V1-windows-설치.exe`
- `혼세마왕_할일목록_V1-windows-설치없이실행.exe`

참고: wine이 없으면 exe 파일 아이콘은 못 바꿔서(`signAndEditExecutable: false`) Electron 기본 아이콘으로 나옴. 트레이와 설치 프로그램 아이콘은 직접 그린 것.

Mac에서 Windows판을 미리 돌려 보려면 `cd win && npx electron .` (Mac판과 같은 할일.md를 씀).

## 배포

설치 파일 세 개(dmg 약 7MB, exe 약 86MB × 2)는 저장소 안에 넣지 않고 **GitHub Releases**에 첨부함. `.gitignore`가 빌드 결과물(`win/node_modules`, `win/dist`, `배포/`, `할일목록.app`)을 빼 둠
- GitHub Releases는 한글 파일 이름을 못 받아서 올릴 때 `HSMW_Todolist_V1-mac.dmg` · `-windows-setup.exe` · `-windows-portable.exe`로 바꿔 올림(표시 이름은 한글 라벨)

## 앱 아이콘

Mac판은 독에도 뜸(2026-11-21~, 예전엔 상단바 전용). 독 아이콘을 누르면 숨긴 목록이 다시 나오고, 오른쪽 클릭하면 상단바 아이콘과 같은 메뉴가 나옴.

이 폴더에 `icon.png`(정사각형, 1024px 권장)를 넣고 빌드하면 Mac판(`build.sh` → AppIcon.icns)과 Windows판(`npm run dist:win` → build/icon.png) 둘 다 그 그림을 씀. 없으면 Mac은 기본 아이콘, Windows는 `win/icon.js`가 그리는 체크리스트 모양. (메뉴 막대·트레이의 작은 아이콘은 따로: Mac은 시스템 기호 "checklist", Windows는 icon.js 그림)

## 고칠 때 주의

- **Mac판(`main.swift`)을 고치면 `win/`도 같이 고칠 것** (두 판이 같은 모양·기능이어야 함)
- 디자인 값은 실제 게임 화면(스팀 공식 스크린샷, 사용자 캡처, 한국어판 플레이 화면)에서 잰 것이라 함부로 바꾸지 말 것. 코드 주석에 어디서 잰 값인지 적혀 있음
- Windows판은 아직 실제 Windows PC에서 실행해 본 적이 없음 (Mac에서 Electron으로만 확인)
