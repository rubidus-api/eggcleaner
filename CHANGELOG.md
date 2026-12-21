# Changelog

All notable changes to this project will be documented in this file.

This project follows Keep a Changelog.

## [Unreleased]

## [0.8.0] - 2026-12-21

### Added

- GOM programs (곰플레이어, 곰오디오, 곰캠, 곰믹스, 곰픽, 곰사운드컷, 곰보이스, 곰이지박스) are listed to review, unchecked; paid editions are never listed. When picked, their leftover folders, settings and shortcuts are cleaned too.
- Ad programs that GOM installers add (CLIPDOWN, iGuard, RateCheck, WindowsOptimizer, DeskCalory, TabService) and the shopping links they put on the desktop and in Favorites are listed in their own group, checked, and removed with their tasks, services and folders. The ad link in Edge's favorites bar is reported for you to delete in Edge.

### Changed

- Refined vector SVG project icon (`docs/assets/icon.svg`) shared across both READMEs, the Pages home page and favicon, the PDF manual cover, and `EggCleaner.exe` (`launcher/eggcleaner.ico`).
- READMEs now follow the shared layout with the icon floated right beside the introduction and window screenshots.
- GitHub Pages now uses the language-first layout (`en/`, `ko/`, `en/manual/`, `ko/manual/`) and the shared runtime stylesheet.

## [0.7.3] - 2026-12-03

### Changed

- The home page shows the program's icon, the egg being polished, beside its name.

## [0.7.2] - 2026-12-02

### Changed

- The log box wraps long lines at its width, starts eight lines high, and keeps its place while you read further up; it follows new lines only when its end is in view.

## [0.7.1] - 2026-12-01

### Added

- While searching, the log box shows what is being looked for and what was found or not, step by step and product by product; the progress bar and the status line follow.

### Changed

- After a removal the result is the last line of the log box, after the new search.

## [0.7.0] - 2026-11-30

### Added

- **Save log** button: saves one log file with PC information (CPU, RAM, disks, graphics cards and VRAM, computer name, IP, network devices with MAC and IP), the programs found, the results, the recommended programs and their results, every program installed at that moment, and the detailed steps. It is for checking what was done, or for handing in when the person in charge asks for it; its tooltip lists the contents.
- Its own icon: an egg being polished.
- `-SaveLog` for `scan.bat` and `remove.bat`.

### Changed

- Nothing is saved unless **Save log** is pressed (or `-SaveLog` is given): no log, CSV or error file is written by itself. An older `eggcleaner.log` is left as it is.
- The log is named `eggcleaner-yyMMdd-HHmmss-NNN.log` (NNN: the last part of the IP, three digits), always a new file.
- The computer name, IP and MAC addresses are always in a saved log; the check box "Log PC name and IP" is gone.
- `scan.bat` and `remove.bat` ask for the location name only with `-SaveLog`.
- The English README and pages use the name EggCleaner only.

### Fixed

- `remove.bat -Lang en` keeps English after asking for administrator rights.

## [0.6.0] - 2026-11-29

### Changed

- The English name is now eggcleaner (it was egg_cleaner); the Korean name 알닦이 and the program file `EggCleaner.exe` stay. The repository is https://github.com/rubidus-api/eggcleaner and the site https://rubidus-api.github.io/eggcleaner/.
- The log file is `eggcleaner.log`; an older `egg_cleaner.log` is left as it is.
- The chosen language is kept under `HKCU\Software\eggcleaner`. The choice made in an older version is still read, and its key is removed at the next change of language.
- Copies up to 0.5.3 look for new versions at the old repository. Download 0.6.0 once from the new one.

## [0.5.3] - 2026-11-29

### Added

- User manual in Korean and English: a web edition with Back, Prev, TOC and Next, a detailed table of contents, heading search and reading settings on every page, and a PDF and a ZIP per language as release files.
- Home page: a screenshot of a real removal.

### Changed

- The user guide (`docs/`) moved into the manual; its published address leads there. The README pages are gone from the site; the README is in the repository.
- README: a Documents section; the Pages link comes right after the version.

## [0.5.2] - 2026-11-29

### Fixed

- Pages home page: the settings of the menu (text width, layout, theme) work; the PDF button that led nowhere is gone; the version is shown; the page carries its own web fonts; "Fit the window" widens the page.

## [0.5.1] - 2026-11-29

### Added

- Microsoft Office (Microsoft 365 included) as paid software: the note asks to check the licence; Select all leaves it out.
- Polaris Office: its licence says nothing on use at organisations, so it needs checking.

### Changed

- VirtualBox Extension Pack: a licence is needed at schools too (owner).
- Pages: the home page follows the workspace order for project home pages (what it is, links, background, features with screenshots, notes, licence and contact) in Korean and English; it replaces the language-choice page.

### Fixed

- README and home page: no longer say every installer's signature is checked; 7-Zip, PDFCraft and ImageGlass are unsigned.

## [0.5.0] - 2026-11-29

### Added

- English window: **KO** / **EN** at the top right switches every label, note, advice and progress message at once, keeping the picks; the choice is kept, and a PC whose Windows is not Korean starts in English.
- Programs to review, from the makers' own terms (read 2026-11-28): Xshell and Xftp (free for personal and educational use only), oCam (free for personal use), Oracle Java 8 from update 211 and Oracle JDK 11 (free for personal and development use only), Malwarebytes (personal use only), Docker Desktop (free for small businesses and education, paid for larger companies and government), Visual Studio Community (limits for larger organisations), GOM Cam, GOM Mix and DAEMON Tools Lite (business editions sold: check).
- VirtualBox Extension Pack (free only for personal use and classroom use under its PUEL; VirtualBox itself is GPL and not reviewed): found in VirtualBox's ExtensionPacks folder and shown with how to remove it; the tool does not remove it.
- Paid professional software often found in licence audits: Hancom Office, MATLAB, Ansys, Autodesk Inventor, Revit, Maya and Civil 3D, Siemens NX and Solid Edge, CorelDRAW, MIDAS, Xmanager.

### Changed

- Select all leaves out paid professional software (an institution may hold its licence); it is checked by hand.
- The English pages show the English window.

## [0.4.0] - 2026-11-28

### Changed

- Purpose: find the programs that companies, public institutions and schools must not use without a licence, clean them up, and install programs that are free there too. ALTools are now one maker (ESTsoft) among others.
- Tabs are "점검할 프로그램" (programs to review) and "추천 프로그램" (recommended programs); the group column shows the maker.
- Every program to review states its use for companies, public institutions and schools, with the maker's licence page and the date it was read; without a source it says it needs checking.
- NAPS2 is installed from its exe installer, so an older copy installed the same way is updated.
- PotPlayer is shown as free at companies and public offices.

### Added

- "쓰는 곳" (where the PC is used): company (the default), public institution or school; the use and advice columns follow it.
- Programs to review: IrfanView, XnView, FastStone Image Viewer, PicPick, TeamViewer, AnyDesk, Bandicam, BandiView, Honeycam, Bandicamera, WinRAR, EditPlus, Kaspersky Free, AVG, Norton, CCleaner, IObit, Opera, McAfee WebAdvisor, and paid professional software (Adobe, AutoCAD, 3ds Max, SOLIDWORKS, CATIA, SketchUp, Rhino, Mastercam), never checked by default.
- TeamViewer, Bandicam, WinRAR and XnView are removed silently with their own uninstaller (tried in Windows Sandbox); the others open their uninstaller window.
- Recommended programs: Paint.NET (installer taken out of its zip and its signature checked) and ImageGlass.
- An installed recommended program is updated only when a newer version exists.

## [0.3.0] - 2026-11-28

### Added

- "Clean up together": PotPlayer, and the antivirus V3 Lite, Avast and McAfee (only their own uninstaller is opened).
- Install picked alternatives without removing anything (button on the alternatives tab).
- Check for a new version on GitHub, with the link to open or copy.

### Changed

- Buttons at the top are as wide as their text.
- The Windows capture tool guide shows the Windows + Shift + S toolbar, quick markup, the capture menu, the notification and the editor.

## [0.2.0] - 2026-11-28

### Added

- Install alternatives after removal (optional, in their own tab): Bandizip, 7-Zip, Honeyview, AIMP, Microsoft Edge (PDF viewer), PDFCraft, NAPS2, Greenshot, ShareX, downloaded from the official sites at the latest version; each download is checked by its publisher's signature (7-Zip and PDFCraft, published unsigned: by their official address) before anything is removed.
- A progress bar and a Stop button: Stop finishes the item in hand; nothing new is started, removed programs still get their leftovers cleaned up.
- GOM Player and similar programs, paid at companies and institutions, in a group "함께 정리" (removed only when picked, with their own uninstaller).
- A font guide button pointing to the Korean Education Copyright Center (font checker, school-safe fonts).
- A guide (PDF, Korean) to the capture tool built into Windows, as an alternative to ALCapture; screenshots of the window on the web pages.

## [0.1.1] - 2026-11-28

### Changed

- The Korean name is 알닦이 (window title, Korean README and guide, web pages). The English name stays ALTools Cleaner.

## [0.1.0] - 2026-11-28

First release of ALTools Cleaner (알툴즈 정리기).

### Added

- `EggCleaner.exe`: a window that searches the PC at start and lists ALTools products, their leftovers, ALYac and other ESTsecurity products, and suspect programs (names starting with AL or 알), with check boxes and a select-all box. The checked rows are cleaned up in one run, then the window searches again.
- ALTools products are uninstalled silently with their own uninstallers; then leftover folders, services, scheduled tasks, startup entries, shortcuts, settings under `Software\ESTsoft` and file associations whose ALTools entry is gone are cleaned up. Associations with other programs are left alone.
- Files shared by several ALTools products are kept while another ESTsoft product (ALYac included) is installed; once nothing needs them, the window offers them as one row.
- ALYac and other ESTsecurity products are never removed automatically. When picked, only their own uninstaller window is opened, after everything else; the user finishes it.
- Products: ALZip, ALSee, ALCapture, ALSong, ALDrive, ALPDF, AL PDF Chat and Summary, ALKeeper, ALQuickView, Picnic, ALClip, ALPen, ALTab, ALMind, ALFTP, ALManager, ALTools Update.
- List columns: install date, state (running, installed, traces only, leftovers) and use at companies and institutions under the ALTools licence policy; a notice when ALCapture, ALSong (free everywhere) or ALYac is checked; a tooltip per row.
- Log `egg_cleaner.log` beside the executable, optionally with the PC name and IP address.
- The window resizes freely; on narrow or short screens the list and log scroll and the status line wraps.
- `scan.bat` (search only) and `remove.bat` (clean up) for use without the window; `src/Merge-Results.ps1` fills the "done" column of an install inventory sheet from their logs.
- README and user guide in Korean and English; MIT licence.
