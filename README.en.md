[한국어](README.md) | **English** — **알닦이 (egg_cleaner) v0.4.0** — [EXE](https://github.com/rubidus-api/egg_cleaner/releases/download/v0.4.0/EggCleaner.exe) · [캡처 도구 안내(PDF)](https://github.com/rubidus-api/egg_cleaner/releases/download/v0.4.0/windows-capture-guide-ko.pdf) · [Pages](https://rubidus-api.github.io/egg_cleaner/)

# egg_cleaner (알닦이)

A Windows tool that finds programs that must not be used without a licence on company, government and school PCs, cleans them up, and makes it easy to install programs that are free there too.

## Why

egg_cleaner finds the programs that companies, public institutions and schools must not use without a licence, cleans them up in one go, and installs programs that are free for institutions from their official sites. The terms of each program are shown from its maker's official licence, and use at home is never blocked.

It began as a tool to clean up ESTsoft ALTools completely so they could be reinstalled or removed, and the name comes from that time. It now reviews other programs that are free only for personal or home use as well.

The tool is not affiliated with any company in its list. Product names are trademarks of their owners. A program you want to keep can be licensed from its maker. egg_cleaner cannot tell whether a copy is licensed, so a person always decides what goes.

## Download

Get `EggCleaner.exe` from the [releases page](https://github.com/rubidus-api/egg_cleaner/releases/latest). There is nothing to install. For `scan.bat` and `remove.bat`, get the source. Building is described under [Build](#build). It uses only PowerShell 5.1 and .NET Framework 4, which come with Windows 10/11.

## Quick start

1. Double-click `EggCleaner.exe` and answer "Yes" to the administrator prompt (UAC).
2. In **쓰는 곳** (where the PC is used) at the top, pick company, public institution or school (company at first). The same program has different terms in each, and the advice column follows the choice.
3. On the **점검할 프로그램** (programs to review) tab, check what to clean up and press **제거** (remove). ESTsoft products are checked at first; programs by other makers must be checked by hand.
4. On the **추천 프로그램** (recommended programs) tab, pick programs and press **고른 프로그램만 설치** (install the picked ones only), or check **제거 후 추천 프로그램 설치** at the top and remove.

## Programs reviewed

| Group | Programs | How they are removed |
|---|---|---|
| ESTsoft | ALZip, ALSee, ALPDF, ALCapture, ALSong, ALDrive, ALMind and other ALTools | automatic, leftovers cleaned |
| ESTsecurity | ALYac | its uninstaller is only opened |
| Free editions for personal use | IrfanView, XnView, FastStone Image Viewer, PicPick, TeamViewer, AnyDesk, Bandicam, BandiView, WinRAR, EditPlus, CCleaner, GOM Player | TeamViewer, Bandicam, WinRAR and XnView automatic; the others through their uninstaller window |
| Free antivirus | V3 Lite, Avast, AVG, Kaspersky, McAfee and Norton trials | their uninstaller is only opened |
| Paid professional software | Adobe, AutoCAD, 3ds Max, SOLIDWORKS, CATIA, SketchUp, Rhino, Mastercam | uninstaller window; the note only says to check the institution's licence |
| Bundled with other installers | IObit programs, Opera, McAfee WebAdvisor | uninstaller window |

Each entry's terms and source (the maker's licence address and the date it was read) show when the pointer rests on it. Where no source was found the note only says it needs checking. Programs that are free for institutions, such as PotPlayer, are shown as free and not suggested for removal.

## Recommended programs

All are free for companies and institutions too. The latest version is downloaded from the official address, its signature checked, and it is installed silently. An installed one is compared by version and updated only when a newer one exists.

- Archives: Bandizip, 7-Zip
- Image viewing: Honeyview, ImageGlass
- Image editing: Paint.NET
- Music: AIMP
- PDF: Microsoft Edge (viewing), PDFCraft (editing), NAPS2 (scanning, reordering)
- Screen capture: Greenshot, ShareX, a guide to the Windows Snipping Tool (PDF)

## Also

- A progress bar shows how far it has got; **중단** (stop) finishes the current item and stops.
- Every run writes `egg_cleaner.log` next to the exe.
- **새 판 확인** (check for a new version) looks up the latest GitHub release.
- `scan.bat` (find only) and `remove.bat` (clean up) work without the window.

The full manual is in [docs/guide.en.md](docs/guide.en.md).

## What it does not do

- It cannot see licences, so nothing but ESTsoft products is checked by default.
- It never removes antivirus by itself. Only when picked, it opens that program's own uninstaller.
- For other makers' programs it runs only their own uninstaller and leaves their settings and folders alone.
- It does not patch program files or bypass licence checks.
- It does not delete fonts. For paid fonts it points to the official checker of the Korea Education Copyright Support Center ([글꼴 안내] button).

## Status

Early version (0.4.0). Tested in Windows Sandbox on a Windows 11 virtual machine (2026-11-27 to 28).

- Official ALTools installers (old and current versions) and ALYac 3.0: installed, cleaned up, no trace left.
- Recommended programs: each installed; an old NAPS2 (7.4.3) updated, a current Bandizip skipped.
- TeamViewer, AnyDesk, Bandicam, WinRAR, XnView MP: installed from their real installers and listed correctly; TeamViewer, WinRAR and XnView removed silently; Stop pressed mid-way left the rest untouched.
- The other programs reviewed (IrfanView, paid professional software and others) are found by name and publisher only and have not been tested with real installs.

The administrator prompt under a standard user account and how other antivirus programs treat the exe have not been tested. The exe is not signed, so "Windows protected your PC" may appear.

## Build

Run `build.bat` on Windows to get `dist\EggCleaner.exe`. It uses the .NET Framework compiler that comes with Windows, so nothing needs installing. Testing is described in the [manual](docs/guide.en.md#testing).

## Licence

MIT. See [LICENSE](LICENSE).
