[한국어](README.md) | **English** — **알닦이 (egg_cleaner) v0.3.0** — [EXE](https://github.com/rubidus-api/egg_cleaner/releases/download/v0.3.0/EggCleaner.exe) · [캡처 도구 안내(PDF)](https://github.com/rubidus-api/egg_cleaner/releases/download/v0.3.0/windows-capture-guide-ko.pdf) · [Pages](https://rubidus-api.github.io/egg_cleaner/)

# ALTools Cleaner (egg_cleaner)

A Windows tool that finds ESTsoft ALTools programs (ALZip, ALSee, ALCapture, ALPDF and others) and the files they leave behind, and cleans them up.

## Why it exists

ALTools Cleaner was made so that ALTools can be used more conveniently and safely: it tidies up the files of earlier installations so that ALTools can be reinstalled cleanly or removed.

After ALTools has been installed and removed a few times, removing it from Windows "Installed apps" can still leave folders, services, scheduled tasks, startup entries, shortcuts, settings and file associations behind. Those leftovers can get in the way of a fresh install of a newer version, or leave file types pointing at a program that is gone. This tool runs each program's own uninstaller and then cleans up only what is left.

This tool is not made by or affiliated with ESTsoft. ALTools, ALZip, ALYac and the other product names are trademarks of ESTsoft and ESTsecurity. To keep using ALTools at a company or institution, check the licence options on the [ALTools purchase page](https://secure.altools.co.kr/buy/).

## Download and install

Download `EggCleaner.exe` from the [release page](https://github.com/rubidus-api/egg_cleaner/releases/latest). Nothing is installed: it is a single file that uses only the PowerShell 5.1 and .NET Framework 4 built into Windows 10/11. For `scan.bat` and `remove.bat`, download the source of the repository; [Build](#build) explains how to make the executable from source.

## Quick start

1. Double-click `EggCleaner.exe` and answer "Yes" to the administrator prompt (UAC).
2. The window searches this PC and lists the ALTools-related programs it finds.
3. Check what to clean up and press **제거** (Remove) at the top. When it is done, the window searches again and shows what is left.

ALYac starts unchecked. If you check it, the tool cleans up everything else first and then only opens ALYac's own uninstaller; you finish it in ALYac's window.

## Features

- Runs each ALTools product's uninstaller silently, then cleans up leftover folders, services, scheduled tasks, startup entries, shortcuts, settings and broken file associations.
- Keeps the files shared by several products while another ESTsoft product (ALYac included) is still installed.
- Leaves file types associated with other programs untouched.
- Shows each program's install date, state, and its terms of use at companies and institutions (ALTools licence policy).
- Appends a log to `egg_cleaner.log` next to the executable on every run.
- On request, installs programs to use instead, downloaded from their official sites at the latest version: Bandizip and 7-Zip (for ALZip), Honeyview (ALSee), AIMP (ALSong), Microsoft Edge, PDFCraft and NAPS2 (ALPDF), Greenshot and ShareX (ALCapture). All are free at companies and institutions too.
- A progress bar shows how far it got; **중단** (Stop) finishes the item in hand and stops.
- Other programs that are paid or need permission at companies and institutions, such as GOM Player, PotPlayer, V3 Lite, Avast and McAfee, are listed as "clean up together" (removed only when picked; for antivirus only its own uninstaller is opened).
- **고른 대안만 설치** (Install picked alternatives only) on the alternatives tab installs without removing anything.
- **새 판 확인** (Check for a new version) asks GitHub for the latest release and offers its link to open or copy.
- `scan.bat` (search only) and `remove.bat` (clean up) work without the window.

The [user guide](docs/guide.en.md) has the details.

## What it does not do

- It never removes ALYac or other ESTsecurity products by itself. Only when you pick one does it open that product's own uninstaller.
- It does not modify ALTools program files or bypass any licence check.
- Programs from other publishers with similar names are only listed as "suspect" and are left alone unless you pick them.
- It does not remove fonts. For paid fonts it points to the official checker of the Korean Education Copyright Center (**글꼴 안내** button).

## Status

Early release (0.3.0). On a Windows 11 virtual machine, in Windows Sandbox, the official ALTools installers (older and current versions of ALZip, ALSee, ALCapture, ALSong, ALPDF and ALDrive, plus ALKeeper, ALQuickView, ALClip, ALPen and ALTab) and ALYac 3.0 were installed and cleaned up, and no ALTools traces were left afterwards (2026-11-27 to 28). Not tested yet: the administrator prompt from a standard user account, and how antivirus products other than Microsoft Defender treat the executable. The executable is unsigned, so Windows may show a "Windows protected your PC" prompt.

## Build

Run `build.bat` on Windows; it writes `dist\EggCleaner.exe` using the .NET Framework compiler that comes with Windows, so nothing needs to be installed. How to run the tests is in the [user guide](docs/guide.en.md#tests).

## License

MIT. See [LICENSE](LICENSE).
