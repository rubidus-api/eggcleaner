# Changelog

All notable changes to this project will be documented in this file.

This project follows Keep a Changelog.

## [Unreleased]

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
