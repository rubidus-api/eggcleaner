# Changelog

All notable changes to this project will be documented in this file.

This project follows Keep a Changelog.

## [Unreleased]

## [0.1.0] - 2026-11-28

### Added

- MIT licence (`LICENSE`).
- Scan and remove ESTsoft ALTools on one Windows PC (`scan.bat`, `remove.bat`), with leftover cleanup, ALYac protection and per-PC CSV logs.
- `src/Merge-Results.ps1` fills the inventory's done column from the logs.
- `EggCleaner.exe`: a window (built by `build.bat` with the .NET Framework compiler) that searches at start, lists ALTools, their leftovers, ALYac and suspect programs (names starting with AL or 알) with check boxes and a select-all box, and removes the checked ones in one go. ALTools go silently with their leftovers; the others run their own uninstaller, as Installed apps does.
- `-Mode List` (JSON for the window) and `-SelectFile` (remove only what is picked).
- Notices when ALCapture or ALSong (free everywhere, per the ALTools licence policy) or ALYac is checked, and on select-all or clear-all; a note column; a tooltip per row.
- The window logs to `egg_cleaner.log` beside the exe (`-LogFile`), with the PC name and IPv4 addresses unless the "PC 이름·IP 기록" box is cleared (`-HostInfo`).
- Removal also clears ALTools settings keys under `Software\ESTsoft` and file associations whose ALTools ProgID is gone (`.zip`, `.7z`, `.pdf`, `.ape` ...); live associations are left alone. Products whose traces appear only during the uninstalls go too when everything is being removed.
- Catalog: ALQuickView, Picnic, ALClip, ALPen, ALTab, ALMind, ALFTP; ecrs2 and ALSTS2 as shared parts.
- Tested with the real installers (older and current versions) in Windows Sandbox: every product uninstalls silently and nothing is left.
- List columns: install date (registry, else the install folder's creation date), state (running, installed, traces only, leftovers), and use at companies, public institutions and schools by the ALTools licence policy (licence needed, free, installer tool, to be checked). Columns fit their content.
- The window resizes freely: the top bar wraps, the list and log scroll and share a draggable divider.
- A product whose silent uninstall did not finish keeps its files so `-Interactive` can retry.

### Changed

- Named ALTools Cleaner (알툴즈 정리기): window title, README in Korean (`README.md`) and English (`README.en.md`) with the purpose, a non-affiliation note and the official licence page, and a user guide in both languages (`docs/guide.ko.md`, `docs/guide.en.md`).
- ALYac picked in the window: its uninstaller is only opened, after everything else, and the tool does not wait; the user finishes it in its own window.
- Institution use of ALTools products the licence policy does not name as free (ALMind, ALFTP, ALKeeper, ALQuickView and others) reads "to remove" instead of "to be checked".
- Shared ALTools folders and settings are kept only while an installed ESTsoft program or ALYac remains; stray unknown folders no longer keep them.
- Every ESTsecurity product picked in the window is handled like ALYac (only its uninstaller is opened), and the confirmation and result say so.
- An ALTools entry with no uninstall command is dropped as stale instead of failing every run.
- `remove.bat` double-clicked keeps its window open at the end.

- The window no longer asks for the PC's location name.

### Deprecated

### Removed

### Fixed

- The status line at the bottom of the window was cut off: its height now comes from the font at any display scale, and a long message wraps onto up to three lines.
- Programs without a publisher whose name only starts like a newer ALTools product ("Picnic Planner", "Alpenglow") or contains "Tools Update" were taken for ALTools and removed silently; now they are suspects or ignored.
- Shared ALTools parts were never cleaned when ALYac was removed in the same run; the next search now shows them as one row.
- If ALYac's uninstaller could not be opened, the run still reported success.
- ALYac's uninstall window never appeared: its uninstaller quits when another program starts it. It is now started through the desktop shell, as a double-click would, and shows its own window (checked with the real ALYac 3.0 in Windows Sandbox).
- The window could crash on an error during removal, could be closed while a removal ran, and a second copy could delete a running copy's files.
- An uninstall entry was dropped as stale when its uninstaller was a bare name (`rundll32.exe`) or held `%vars%`.
- Shared helper processes were stopped even when the shared parts were kept.
- The administrator relaunch broke on a path ending in a backslash and dropped `-LogFile` and `-HostInfo`.
- An inventory row with a blank location took its result from an unrelated run.
- The tooltip had no line for products to remove.

- The window crashed with a null reference while filling the list on a real desktop (Windows reports items before their row is attached).

### Security
