# Antigravity Usage Widget (안티그래비티 사용량 위젯)

> **Google Antigravity Windows 데스크톱 앱용 실시간 토큰·할당량(Quota) 플로팅 위젯**  
> A lightweight, zero-patch Windows floating overlay widget that displays real-time **Google Antigravity** model quotas (Weekly & 5-Hour limits) docked cleanly above the **Settings** button.

**[한국어](#-한국어) · [English](#-english)**

<p align="left">
  <img src="./assets/preview.png" alt="Antigravity Usage Widget Preview" width="260" />
</p>

---

## 🇰🇷 한국어

### 주요 특징

- **앱 변조 없음**: Antigravity 실행 파일이나 Electron 리소스를 수정하지 않는 독립 Windows 위젯입니다. 앱이 업데이트되어도 깨지지 않습니다.
- **공식 CLI 데이터 연동**: 구글 공식 [`agy usage --json`](https://antigravity.google/docs/cli/commands/usage) 명령어로 실시간 잔여 할당량과 충전 남은 시간을 안전하게 조회합니다.
- **실시간 자동 도킹 (0ms 딜레이)**: Win32 `SetWinEventHook` 기반으로 Antigravity 창이 움직일 때만 즉시 따라다니며, 유휴 상태에서는 CPU를 거의 사용하지 않습니다.
- **스마트 표시/숨김**: Antigravity 창이 활성화되어 있을 때만 나타나고, 다른 앱으로 전환하거나 창을 최소화·종료하면 자동으로 숨습니다.
- **고해상도 선명한 UI**: Per-Monitor DPI v2 + ClearType 적용으로 125% / 150% / 200% 배율에서도 글자가 선명합니다.
- **모델 그룹 전환**: `⇄` 버튼으로 **Gemini** 모델 그룹과 **Claude / GPT** 모델 그룹의 주간 한도·5시간 한도를 전환해 확인할 수 있습니다.
- **드래그 위치 미세 조정**: 마우스로 카드를 끌어 원하는 위치에 놓으면 Antigravity 창 기준 상대 위치로 자동 저장됩니다.

### 지원 환경

- **OS**: Windows 10 / Windows 11 (WPF + Win32 API)
- **App**: Google Antigravity Desktop App (Google 계정 로그인)
- **CLI**: 공식 Antigravity CLI (`agy`) — *설치 스크립트 실행 시 없으면 자동 설치됩니다.*

> **참고**: Gemini API 키로 로그인한 계정은 공식 `agy usage` 명령어가 지원되지 않습니다.

### 빠른 설치

#### 방법 1: ZIP 다운로드 후 1줄 실행 (가장 간단)

1. 이 저장소 우측 상단 **Code → Download ZIP**을 눌러 압축을 풉니다.
2. 압축을 푼 폴더에서 PowerShell을 열고 아래 명령어를 실행합니다.

**한국어 버전 설치 (기본값):**
```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

**영어 UI 버전 설치 (`-eng`):**
```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -eng
```

#### 방법 2: Git으로 받아서 설치

**한국어 버전 설치 (기본값):**
```powershell
git clone https://github.com/Sonbonx/antigravity-usage-widget.git
cd antigravity-usage-widget
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

**영어 UI 버전 설치 (`-eng`):**
```powershell
git clone https://github.com/Sonbonx/antigravity-usage-widget.git
cd antigravity-usage-widget
powershell -ExecutionPolicy Bypass -File .\install.ps1 -eng
```

설치가 끝나면 `%LOCALAPPDATA%\agy-usage-widget`에 설치되고 **Windows 시작프로그램**에 자동 등록됩니다. PC 재부팅 후에도 백그라운드에서 대기하다가 **Antigravity를 실행하면 자동으로 Settings 버튼 위에 나타납니다.**

### 사용 방법

| 동작 / 버튼 | 기능 |
| :--- | :--- |
| **카드 드래그** | 위치 미세 조정 (Antigravity 창 기준 상대 위치 자동 저장) |
| **`⇄`** | 모델 그룹 전환 (`Gemini` ↔ `Claude / GPT`) |
| **`↻`** | 즉시 새로고침 (기본 60초마다 자동 갱신) |
| **`×`** | 위젯 종료 |
| **마우스 올리기 (Hover)** | 주간 충전 시간, 5시간 충전 시간, 최근 갱신 시각 툴팁 확인 |
| **트레이 아이콘 우클릭** | 보이기/숨기기, **기본 위치로 되돌리기 (Settings 위)**, **언어 전환 (한국어 ↔ English)**, 새로고침, 종료 |

### 제거 방법

```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

### 자주 묻는 질문 (FAQ)

**Q. Antigravity 앱 파일을 수정하거나 해킹하는 건가요?**  
아니요. Antigravity 앱 파일은 전혀 건드리지 않으며, 공식 `agy usage --json` 명령어의 출력만 읽어 별도 투명 창으로 띄우는 독립 유틸리티입니다.

**Q. 내 사이드바 폭과 기본 위치가 살짝 안 맞아요.**  
위젯 카드를 마우스로 드래그해서 원하는 위치에 놓으시면 Antigravity 창 기준 상대 좌표(`state.json`)가 저장되어 창을 옮겨도 계속 그 자리에 붙어 다닙니다.

**Q. Antigravity를 껐는데 위젯이 계속 떠 있나요?**  
아니요. Antigravity가 꺼져 있거나 최소화·비활성 상태일 때는 자동으로 숨고, 다시 Antigravity를 열면 자동으로 나타납니다.

---

## 🇺🇸 English

### Features

- **Zero App Patching**: Standalone Windows overlay that never modifies Antigravity's binaries or Electron bundle. Survives every app update.
- **Official CLI Data**: Reads live Weekly & 5-Hour model quotas and reset timers via the official [`agy usage --json`](https://antigravity.google/docs/cli/commands/usage) CLI.
- **Event-Driven Auto-Docking (0ms Lag)**: Uses Win32 `SetWinEventHook` + native `SetWindowPos` to follow the Antigravity window smoothly with near-zero idle CPU usage.
- **Smart Auto Show/Hide**: Appears only when the Antigravity window is active, and automatically hides when you switch apps, minimize, or close Antigravity.
- **Razor-Sharp HiDPI UI**: Per-Monitor DPI v2 + ClearType rendering keeps text crisp at 125% / 150% / 200% scaling.
- **Model Group Switcher**: Click `⇄` to switch between **Gemini** and **Claude / GPT** quota groups.
- **Drag to Reposition**: Drag the card anywhere—its relative offset to the Antigravity window is saved automatically.

### Requirements

- **OS**: Windows 10 / Windows 11 (WPF + Win32 API)
- **App**: Google Antigravity Desktop App (signed in with a Google Account)
- **CLI**: Official Antigravity CLI (`agy`) — *automatically installed by `install.ps1` if missing.*

> **Note**: `agy usage` is not supported for Gemini API key sign-in.

### Quick Install

#### Option 1: Download ZIP & Run (Easiest)

1. Click **Code → Download ZIP** and extract the archive.
2. Open PowerShell in the extracted folder and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -eng
```

#### Option 2: Git Clone & Install

```powershell
git clone https://github.com/Sonbonx/antigravity-usage-widget.git
cd antigravity-usage-widget
powershell -ExecutionPolicy Bypass -File .\install.ps1 -eng
```

*(Omit `-eng` for Korean UI. You can also toggle Korean / English anytime from the system tray menu.)*

Once installed, the widget is placed in `%LOCALAPPDATA%\agy-usage-widget`, registered in **Windows Startup**, and will automatically appear above the **Settings** button whenever you open Antigravity.

### Usage

| Action / Button | Description |
| :--- | :--- |
| **Drag card** | Adjust position (saved relative to the Antigravity window) |
| **`⇄`** | Switch model group (`Gemini` ↔ `Claude / GPT`) |
| **`↻`** | Refresh now (auto-refreshes every 60s) |
| **`×`** | Close widget |
| **Hover card** | Show tooltip with Weekly reset, 5h reset, and last updated time |
| **Right-click tray icon** | Show/Hide, **Reset Position (Above Settings)**, **Switch Language (EN ↔ KO)**, Refresh, Exit |

### Uninstall

```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

---

## Disclaimer & License

- This is an **unofficial community open-source tool**, not affiliated with or endorsed by Google or Google Antigravity.
- Licensed under the [MIT License](./LICENSE).
