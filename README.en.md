[한국어](README.md) | **English** — **EggCleaner v0.7.3** — [Pages](https://rubidus-api.github.io/eggcleaner/) — [EXE](https://github.com/rubidus-api/eggcleaner/releases/download/v0.7.3/EggCleaner.exe) · [캡처 도구 안내(PDF)](https://github.com/rubidus-api/eggcleaner/releases/download/v0.7.3/windows-capture-guide-ko.pdf) · [ZIP(en)](https://github.com/rubidus-api/eggcleaner/releases/download/v0.7.3/eggcleaner-manual-0.7.3-en-html.zip) · [ZIP(ko)](https://github.com/rubidus-api/eggcleaner/releases/download/v0.7.3/eggcleaner-manual-0.7.3-ko-html.zip) · [PDF(en)](https://github.com/rubidus-api/eggcleaner/releases/download/v0.7.3/eggcleaner-manual-0.7.3-en.pdf) · [PDF(ko)](https://github.com/rubidus-api/eggcleaner/releases/download/v0.7.3/eggcleaner-manual-0.7.3-ko.pdf)

# EggCleaner

<img src="docs/assets/icon.svg" alt="EggCleaner icon" width="128" height="128" align="right"> **A Windows tool that finds programs that must not be used without a licence on company, government and school PCs, cleans them up, and makes it easy to install programs that are free there too.** It reviews software that is free only for personal or home use in one pass and installs safe free alternatives from their official sites. Nothing to install: one `EggCleaner.exe`.

[Homepage](https://rubidus-api.github.io/eggcleaner/en/) · [User manual](https://rubidus-api.github.io/eggcleaner/en/manual/) · [Releases](https://github.com/rubidus-api/eggcleaner/releases/latest)

![EggCleaner main window: where the PC is used, programs found, and their terms](https://rubidus-api.github.io/eggcleaner/shots/window-main-en.png)

## Background

EggCleaner finds the programs that companies, public institutions and schools must not use without a licence, cleans them up in one go, and installs programs that are free for institutions from their official sites. The terms of each program are shown from its maker's official licence, and use at home is never blocked.

It began as a tool to clean up ESTsoft ALTools completely so they could be reinstalled or removed, and the name comes from that time. It now reviews other programs that are free only for personal or home use as well.

The tool is not affiliated with any company in its list. Product names are trademarks of their owners. A program you want to keep can be licensed from its maker. EggCleaner cannot tell whether a copy is licensed, so a person always decides what goes.

## Download and install

Get `EggCleaner.exe` from the [releases page](https://github.com/rubidus-api/eggcleaner/releases/latest). There is nothing to install. For `scan.bat` and `remove.bat`, get the source. Building is described under [Build](#build). It uses only PowerShell 5.1 and .NET Framework 4, which come with Windows 10/11.

## Quick start

1. Double-click `EggCleaner.exe` and answer "Yes" to the administrator prompt (UAC).
2. Press **EN** at the top right for the English window (it starts in English when Windows is not in Korean; the choice is kept).
3. In **Used at** at the top, pick company, public institution or school (company at first). The same program has different terms in each, and the advice column follows the choice.
4. On the **Programs to review** tab, check what to clean up and press **Remove**. ESTsoft products are checked at first; programs by other makers must be checked by hand.
5. On the **Recommended programs** tab, pick programs and press **Install the picked programs only**, or check **Install recommended programs after removal** at the top and remove.

## Features

### Programs reviewed

| Group | Programs | How they are removed |
|---|---|---|
| ESTsoft | ALZip, ALSee, ALPDF, ALCapture, ALSong, ALDrive, ALMind and other ALTools | automatic, leftovers cleaned |
| ESTsecurity | ALYac | its uninstaller is only opened |
| Free editions for personal use | IrfanView, XnView, FastStone Image Viewer, PicPick, oCam, TeamViewer, AnyDesk, Bandicam, BandiView, WinRAR, EditPlus, CCleaner, Xshell, Xftp, Oracle Java 8 (April 2019 and later updates) and JDK 11 | TeamViewer, Bandicam, WinRAR and XnView automatic; the others through their uninstaller window |
| VirtualBox Extension Pack | Oracle VirtualBox Extension Pack (VirtualBox itself is GPL, free for anyone, and not reviewed); a licence is needed at companies, public institutions and schools | not removed by the tool; the note says how (Extension Pack Manager or `VBoxManage extpack uninstall`) |
| Depends on the organisation's size or use | Docker Desktop, Visual Studio Community, DAEMON Tools Lite, Polaris Office | uninstaller window; the note gives the terms and says to check |
| Free antivirus | V3 Lite, Avast, AVG, Kaspersky, Malwarebytes, McAfee and Norton trials | their uninstaller is only opened |
| Paid professional software | Hancom Office, Microsoft Office (Microsoft 365 included), Adobe, AutoCAD, Inventor, Revit, Maya, Civil 3D, 3ds Max, SOLIDWORKS, CATIA, SketchUp, Rhino, Mastercam, MATLAB, Ansys, Siemens NX and Solid Edge, CorelDRAW, MIDAS, Xmanager | uninstaller window; the note only says to check the institution's licence, and Select all leaves them out |
| GOM programs | GOM Player, GOM Audio, GOM Cam, GOM Mix, GOM Pic, GOM SoundCut, GOM Voice, GOM EasyBox (the paid GOM Player Plus and Biz editions are not reviewed) | unchecked at start; when picked, removed through their uninstaller window, then their leftover folders, settings and shortcuts are cleaned |
| Ad programs that GOM installers add | CLIPDOWN, iGuard, RateCheck, WindowsOptimizer, DeskCalory, TabService, shopping links on the desktop and in Favorites (Coupang, SSG and others) | checked at start; removed with their tasks, services and folders. The ad link in Edge's favorites bar is reported for you to delete in Edge |
| Bundled with other installers | IObit programs, Opera, McAfee WebAdvisor | uninstaller window |

Each entry's terms and source (the maker's licence address and the date it was read) show when the pointer rests on it. Where no source was found the note only says it needs checking. Programs that are free for institutions, such as PotPlayer, are shown as free and not suggested for removal. Paid professional software is what licence audits most often find, but the tool cannot see whether a copy is licensed, so it only asks to check the licence.

### Recommended programs

All are free for companies and institutions too. The latest version is downloaded from the official address and installed silently. Signed installers run only after their signature is checked; 7-Zip, PDFCraft and ImageGlass are published unsigned, so only files from their official address are installed. An installed one is compared by version and updated only when a newer one exists.

- Archives: Bandizip, 7-Zip
- Image viewing: Honeyview, ImageGlass
- Image editing: Paint.NET
- Music: AIMP
- PDF: Microsoft Edge (viewing), PDFCraft (editing), NAPS2 (scanning, reordering)
- Screen capture: Greenshot, ShareX, a guide to the Windows Snipping Tool (PDF)

![EggCleaner Recommended programs tab: programs free for companies and institutions](https://rubidus-api.github.io/eggcleaner/shots/window-alternatives-en.png)

### Also

- A progress bar shows how far it has got; **Stop** finishes the current item and stops.
- A log is saved only when **Save log** is pressed, next to the exe as `eggcleaner-date-time-IP end.log` (for example `eggcleaner-261231-131201-012.log`). It holds the PC's hardware and network information, the programs found, the results and steps, the recommended programs installed and every program installed at that moment. It is for checking what was done yourself, or for handing in when the person in charge asks for it; nothing is sent automatically. What was not saved is gone when the window closes.
- **Check for updates** looks up the latest GitHub release.
- The window, its advice and its progress log come in Korean and English (**KO** / **EN**); the choice is kept for the next start (this one value, `Lang` under `HKCU\Software\eggcleaner`, is all it stores).
- `scan.bat` (find only) and `remove.bat` (clean up) work without the window.

![EggCleaner removing ALTools: progress bar and live step log](https://rubidus-api.github.io/eggcleaner/shots/window-remove-en.png)

## Non-goals

- It cannot see licences, so nothing but ESTsoft products is checked by default.
- It never removes antivirus by itself. Only when picked, it opens that program's own uninstaller.
- For other makers' programs it runs only their own uninstaller and leaves their settings and folders alone.
- It does not patch program files or bypass licence checks.
- It does not delete fonts. For paid fonts it points to the official checker of the Korea Education Copyright Support Center (**Fonts** button).

## Status

Early version (0.8.0). Tested in Windows Sandbox on a Windows 11 virtual machine (2026-11-27 to 28; GOM and ad programs on 2026-12-21).

- Official ALTools installers (old and current versions) and ALYac 3.0: installed, cleaned up, no trace left.
- Recommended programs: each installed; an old NAPS2 (7.4.3) updated, a current Bandizip skipped.
- TeamViewer, AnyDesk, Bandicam, WinRAR, XnView MP: installed from their real installers and listed correctly; TeamViewer, WinRAR and XnView removed silently; Stop pressed mid-way left the rest untouched.
- The other programs reviewed (IrfanView, Oracle Java, Docker Desktop, paid professional software and others) are found by name and publisher only and have not been tested with real installs. Unit tests check that the patterns miss look-alikes (Java 8 Update 202 and earlier, OpenJDK builds, Hancom Office Viewer).
- English window: the KO / EN switch and the language kept on the next start were checked in the real window; a test checks that no Korean is left in English mode (program names stay as Windows lists them).
- GOM and ad programs (2026-12-21 sandbox): GOM Player 2.3.123.5393, WindowsOptimizer 2.7.15, TabService and the shopping links (desktop and Favorites `.url` files plus System32 and SysWOW64 icons) were removed (exit 0, 21 traces deleted, Edge `Bookmarks` kept with guidance). Unselected iGuard and Avast Free Antivirus stayed untouched, and no runtimes or fonts were removed. Real removal of GOM Audio (installer stalled), CLIPDOWN, RateCheck, DeskCalory, GOM Cam (.NET 3.5 prompt) and GOM Player Plus has not been tested yet.

The administrator prompt under a standard user account and how other antivirus programs treat the exe have not been tested. The exe is not signed, so "Windows protected your PC" may appear.

## Documentation

- [Home page](https://rubidus-api.github.io/eggcleaner/en/)
- [User manual (web edition)](https://rubidus-api.github.io/eggcleaner/en/manual/)
- The user manual as PDF and the web edition as a ZIP are on the [release page](https://github.com/rubidus-api/eggcleaner/releases/latest).

## Build

Run `build.bat` on Windows to get `dist\EggCleaner.exe`. It uses the .NET Framework compiler that comes with Windows, so nothing needs installing. Testing is described in the [user manual](https://rubidus-api.github.io/eggcleaner/en/manual/reference-tests.html).

## Copyright and license

Copyright (c) 2026 rubidus <rubidus [at] gmail.com>

MIT License. See [LICENSE](LICENSE).
