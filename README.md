**한국어** | [English](README.en.md) — **알닦이 (eggcleaner) v0.7.3** — [Pages](https://rubidus-api.github.io/eggcleaner/) — [EXE](https://github.com/rubidus-api/eggcleaner/releases/download/v0.7.3/EggCleaner.exe) · [캡처 도구 안내(PDF)](https://github.com/rubidus-api/eggcleaner/releases/download/v0.7.3/windows-capture-guide-ko.pdf) · [ZIP(en)](https://github.com/rubidus-api/eggcleaner/releases/download/v0.7.3/eggcleaner-manual-0.7.3-en-html.zip) · [ZIP(ko)](https://github.com/rubidus-api/eggcleaner/releases/download/v0.7.3/eggcleaner-manual-0.7.3-ko-html.zip) · [PDF(en)](https://github.com/rubidus-api/eggcleaner/releases/download/v0.7.3/eggcleaner-manual-0.7.3-en.pdf) · [PDF(ko)](https://github.com/rubidus-api/eggcleaner/releases/download/v0.7.3/eggcleaner-manual-0.7.3-ko.pdf)

# 알닦이 (eggcleaner)

<img src="docs/assets/icon.svg" alt="알닦이 아이콘" width="128" height="128" align="right"> **회사 · 공공기관 · 학교의 PC에서 라이선스 없이 쓰면 안 되는 프로그램을 찾아 정리하고, 기관에서도 무료로 쓸 수 있는 프로그램을 쉽게 설치하도록 돕는 Windows 도구입니다.** 개인 · 가정에서만 무료인 프로그램을 한 번에 점검해 지우고, 공식 사이트에서 안전한 무료 대체 프로그램을 내려받아 설치합니다. 설치할 것 없이 `EggCleaner.exe` 하나로 바로 쓸 수 있습니다.

[홈페이지](https://rubidus-api.github.io/eggcleaner/ko/) · [사용 설명서](https://rubidus-api.github.io/eggcleaner/ko/manual/) · [릴리스](https://github.com/rubidus-api/eggcleaner/releases/latest)

![알닦이 주 창: 쓰는 곳 선택, 점검할 프로그램 목록과 사용 조건 안내](https://rubidus-api.github.io/eggcleaner/shots/window-main.png)

## 배경

알닦이는 회사·공공기관·학교에서 라이선스 없이 쓰면 안 되는 프로그램을 찾아 한 번에 정리하고, 기관에서도 무료로 쓸 수 있는 프로그램을 공식 사이트에서 받아 쉽게 설치하도록 돕는 도구입니다. 각 프로그램의 사용 조건은 제작사의 공식 약관을 근거로 안내하며, 개인·가정에서 쓰는 것은 막지 않습니다.

처음에는 이스트소프트 알툴즈를 깔끔하게 정리해 다시 설치하거나 지울 수 있도록 만든 도구였고, 이름은 그때의 것입니다. 지금은 알툴즈 말고도 개인 · 가정에서만 무료인 여러 프로그램을 함께 점검합니다.

이 도구는 목록에 나오는 어느 회사와도 관계없이 만든 것입니다. 제품 이름은 각 회사의 상표입니다. 계속 쓰려는 프로그램은 제작사에서 라이선스를 사면 됩니다. 알닦이는 라이선스가 있는지 알 수 없으므로, 무엇을 지울지는 늘 사람이 고릅니다.

## 받기와 설치

[릴리스 페이지](https://github.com/rubidus-api/eggcleaner/releases/latest)에서 `EggCleaner.exe`를 받습니다. 설치할 것은 없고, 이 한 파일만 있으면 됩니다. `scan.bat` · `remove.bat`을 쓰시려면 저장소의 소스를 받으세요. 소스에서 실행 파일을 만드는 법은 아래 [빌드](#빌드)에 있습니다. Windows 10/11에 들어 있는 PowerShell 5.1과 .NET Framework 4만 씁니다.

## 빠른 사용

1. `EggCleaner.exe`를 더블클릭하고, 관리자 권한을 묻는 창(UAC)에서 "예"를 누릅니다.
2. 위쪽 **쓰는 곳**에서 회사 · 공공기관 · 학교 중 이 PC를 쓰는 곳을 고릅니다(처음 값은 회사). 같은 프로그램도 쓰는 곳마다 사용 조건이 다르므로 안내 칸이 그에 맞게 바뀝니다.
3. **점검할 프로그램** 탭에서 정리할 항목에 체크하고 **제거**를 누릅니다. 이스트소프트 제품은 처음부터 체크되어 있고, 다른 회사 프로그램은 직접 체크해야 합니다.
4. **추천 프로그램** 탭에서 설치할 프로그램을 고르고 **고른 프로그램만 설치**를 누르거나, 위의 **제거 후 추천 프로그램 설치**에 체크하고 제거합니다.

창 오른쪽 위의 **KO** / **EN**으로 한국어와 영어를 바로 바꿀 수 있습니다.

## 기능

### 점검하는 프로그램

| 분류 | 프로그램 | 지우는 방법 |
|---|---|---|
| 이스트소프트 | 알집, 알씨, 알PDF, 알캡처, 알송, 알드라이브, 알마인드 등 알툴즈 | 자동(남은 파일까지 정리) |
| 이스트시큐리티 | 알약 | 제거 창만 열어 드림 |
| 무료판이 개인용인 프로그램 | IrfanView, XnView, FastStone Image Viewer, 픽픽, 오캠, TeamViewer, AnyDesk, 반디캠, 반디뷰, WinRAR, EditPlus, CCleaner, Xshell, Xftp, 오라클 Java 8(2019년 4월 이후 판) · JDK 11 | TeamViewer · 반디캠 · WinRAR · XnView는 자동, 나머지는 제거 창 |
| VirtualBox 확장 팩 | Oracle VirtualBox Extension Pack (VirtualBox 본체는 GPL이라 누구나 무료이고 점검하지 않음). 회사 · 공공기관 · 학교 모두 라이선스 필요 | 이 도구가 지우지 않음. 확장 팩 관리자나 `VBoxManage extpack uninstall`로 지우는 법을 안내 |
| 기관 규모나 용도에 따라 다른 것 | Docker Desktop, Visual Studio Community, DAEMON Tools Lite, 폴라리스 오피스 | 제거 창. 조건을 안내하고 "확인이 필요합니다"라고 씀 |
| 무료 백신 | V3 Lite, 어베스트, AVG, 카스퍼스키, Malwarebytes, 맥아피 · 노턴 체험판 | 제거 창만 열어 드림 |
| 유료 전문 프로그램 | 한컴오피스, Microsoft Office(Microsoft 365 포함), 어도비, AutoCAD, Inventor · Revit · Maya · Civil 3D, 3ds Max, SOLIDWORKS, CATIA, SketchUp, Rhino, Mastercam, MATLAB, Ansys, Siemens NX · Solid Edge, CorelDRAW, MIDAS, Xmanager | 제거 창. "기관의 라이선스를 확인하세요"라고만 안내하고, 전체 선택에서 빠짐 |
| 곰 제품 | 곰플레이어, 곰오디오, 곰캠, 곰믹스, 곰픽, 곰사운드컷, 곰보이스, 곰이지박스 (유료판인 곰플레이어+ · Biz는 점검하지 않음) | 처음엔 체크 안 됨. 고르면 제거 창으로 지우고 남은 폴더 · 설정 · 바로 가기까지 정리 |
| 곰 설치 때 함께 깔리는 광고 프로그램 | CLIPDOWN, iGuard, RateCheck(환율계산기), WindowsOptimizer, DeskCalory, TabService, 바탕화면 · 즐겨찾기의 쇼핑 링크(쿠팡, SSG 등) | 처음부터 체크됨. 지운 뒤 예약 작업 · 서비스 · 폴더까지 정리. Edge 즐겨찾기 모음의 광고 링크는 Edge에서 직접 지우도록 알려 드림 |
| 협찬으로 함께 깔리는 것 | IObit 프로그램, 오페라, 맥아피 웹어드바이저 | 제거 창 |

각 항목의 사용 조건과 근거(제작사 약관 주소, 확인한 날)는 항목에 마우스를 올리면 보입니다. 근거를 찾지 못한 것은 "확인이 필요합니다"라고만 씁니다. 팟플레이어처럼 기관에서도 무료인 프로그램은 "무료"로 보여 주고 지우라고 하지 않습니다. 유료 전문 프로그램은 라이선스 단속에서 자주 문제가 되는 제품들이지만, 이 도구는 정품인지 알 수 없으므로 라이선스를 확인하라고만 합니다.

### 추천 프로그램

모두 회사 · 기관에서도 무료이고, 공식 주소에서 최신 판을 받아 조용히 설치합니다. 서명이 있는 파일은 서명을 확인한 뒤에만 설치하고, 서명 없이 배포되는 7-Zip, PDFCraft, ImageGlass는 공식 주소에서 받은 것만 설치합니다. 이미 설치되어 있으면 판을 비교해 새 판이 있을 때만 업데이트합니다.

- 압축: 반디집, 7-Zip
- 사진 보기: 꿀뷰, ImageGlass
- 그림 편집: Paint.NET
- 음악: AIMP
- PDF: Microsoft Edge(보기), PDFCraft(편집), NAPS2(스캔 · 순서 변경)
- 화면 캡처: Greenshot, ShareX, Windows 캡처 도구 안내(PDF)

![알닦이 추천 프로그램 탭: 회사·기관에서도 무료인 프로그램 목록](https://rubidus-api.github.io/eggcleaner/shots/window-alternatives.png)

### 그 밖의 기능

- 진행 막대로 어디까지 했는지 보여 주고, **중단**을 누르면 하던 항목까지만 마치고 멈춥니다.
- 로그는 **로그 저장**을 누를 때만 exe 옆에 `eggcleaner-년월일-시분초-IP 끝자리.log`(예: `eggcleaner-261231-131201-012.log`)로 저장합니다. PC 사양과 네트워크 정보, 발견한 프로그램, 처리 결과와 과정, 설치한 추천 프로그램, 저장할 때 설치된 프로그램 전체를 한꺼번에 담습니다. 본인이 처리 기록을 확인하거나 담당자의 요청이 있을 때 제출하기 위한 것이며, 어디로도 자동으로 보내지 않습니다. 창을 닫으면 저장하지 않은 기록은 사라집니다.
- **새 판 확인**으로 GitHub 릴리스의 최신 판을 확인합니다.
- 창, 안내, 진행 기록을 영어로도 볼 수 있습니다(**KO** / **EN**). 고른 언어는 다음에도 그대로 열립니다(이 값 하나만 `HKCU\Software\eggcleaner`의 `Lang`에 저장합니다).
- 창 없이 쓰는 `scan.bat`(찾기만 함), `remove.bat`(정리)도 있습니다.

![알툴즈 제거 진행 화면: 진행 막대와 실시간 처리 기록](https://rubidus-api.github.io/eggcleaner/shots/window-remove.png)

## 하지 않는 것

- 라이선스가 있는지 확인하지 못하므로, 이스트소프트 제품 말고는 저절로 체크하지 않습니다.
- 백신은 저절로 지우지 않습니다. 고른 경우에만 그 백신의 제거 창을 열어 드립니다.
- 다른 회사 프로그램은 그 프로그램의 제거 도구만 실행하고, 남은 설정이나 폴더는 건드리지 않습니다.
- 프로그램 파일을 고치거나 라이선스 확인을 건너뛰지 않습니다.
- 글꼴은 지우지 않습니다. 유료 글꼴 점검은 교육저작권지원센터의 공식 프로그램을 안내합니다([글꼴 안내] 단추).

## 상태

초기 판(0.8.0)입니다. Windows 11 가상 머신의 Windows 샌드박스에서 시험했습니다(2026-11-27~28, 곰 제품 · 광고 프로그램은 2026-12-21).

- 알툴즈 공식 설치 파일(옛 판과 최신 판)과 알약 3.0: 설치하고 정리한 뒤 흔적이 남지 않음을 확인했습니다.
- 추천 프로그램: 모두 설치해 보았고, NAPS2 옛 판(7.4.3)이 새 판으로 업데이트되고 최신 반디집은 건너뜀을 확인했습니다.
- TeamViewer, AnyDesk, 반디캠, WinRAR, XnView MP: 실제 설치 파일로 설치해 목록에 바르게 나오는지 확인했고, TeamViewer · WinRAR · XnView는 조용히 지워짐을, 도중에 [중단]을 누르면 나머지는 그대로 남음을 확인했습니다.
- 그 밖의 점검 대상(IrfanView, 오라클 Java, Docker Desktop, 유료 전문 프로그램 등)은 이름과 게시자로만 찾으며, 실제 설치본으로는 아직 시험하지 못했습니다. 이름 규칙은 비슷한 이름(예: Java 8 Update 202 이전 판, OpenJDK, 한컴오피스 뷰어)에 걸리지 않는지 단위 시험으로 확인했습니다.
- 영어 화면: 실제 창에서 KO / EN 전환과 다음 실행 때 언어 유지를 확인했고, 시험에서 영어 화면에 한국어가 남지 않는지 확인합니다(프로그램 이름은 Windows에 등록된 그대로).
- 곰 제품과 광고 프로그램(2026-12-21 샌드박스): 공식 곰플레이어 설치로 깔린 곰플레이어 2.3.123.5393, WindowsOptimizer 2.7.15, TabService, 쇼핑몰 광고 바로 가기(바탕화면 · 즐겨찾기 `.url`, System32 · SysWOW64 아이콘)가 모두 정리됨(exit 0, 남은 흔적 21개 삭제, Edge `Bookmarks` 보존 및 안내)을 확인했습니다. 고르지 않은 iGuard와 Avast Free Antivirus는 그대로 남았고, 런타임과 글꼴은 건드리지 않았습니다. 곰오디오(설치기가 끝나지 않음), CLIPDOWN, RateCheck, DeskCalory, 곰캠(.NET 3.5 안내 창), 곰플레이어+의 실제 제거는 아직 시험하지 못했습니다.

표준 사용자 계정에서 뜨는 관리자 권한 창과, 다른 백신 프로그램이 이 실행 파일을 어떻게 다루는지는 아직 시험하지 못했습니다. 서명하지 않은 실행 파일이라 "Windows의 PC 보호" 창이 뜰 수 있습니다.

## 문서

- [홈페이지](https://rubidus-api.github.io/eggcleaner/ko/)
- [사용 설명서(웹판)](https://rubidus-api.github.io/eggcleaner/ko/manual/)
- 사용 설명서 PDF와 웹판 묶음(ZIP)은 [릴리스](https://github.com/rubidus-api/eggcleaner/releases/latest)에 있습니다.

## 빌드

Windows에서 `build.bat`을 실행하면 `dist\EggCleaner.exe`가 생깁니다. Windows에 들어 있는 .NET Framework 컴파일러를 쓰므로 따로 설치할 것은 없습니다. 시험 방법은 [사용 설명서](https://rubidus-api.github.io/eggcleaner/ko/manual/reference-tests.html)에 있습니다.

## 저작권과 라이선스

Copyright (c) 2026 rubidus <rubidus [at] gmail.com>

MIT 라이선스입니다. [LICENSE](LICENSE)를 보세요.
