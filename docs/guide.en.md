[한국어](guide.ko.md) | **English**

# egg_cleaner user guide

More detail than the quick start in the [README](../README.en.md). The window speaks Korean or English: **KO** / **EN** at its top right switches every label, note and message at once (checked rows stay checked), and the choice is kept for the next start (as `Lang` under `HKCU\Software\egg_cleaner`, the only value it stores). On a PC whose Windows is not Korean it starts in English. This guide uses the English labels. Program names stay as Windows lists them.

## The window (EggCleaner.exe)

`EggCleaner.exe` is all you need; it can run from a USB stick.

1. Double-click it and answer "Yes" to the administrator prompt (UAC).
2. The window searches this PC at once and lists the programs to review on the **Programs to review** tab.
3. In **Used at** at the top, pick company, public institution or school (company at first). The **Use at organisations** and **Advice** columns follow the choice; checked rows stay checked.
4. Check the rows to clean up. **Select all** at the top checks every row that can be removed except paid professional software (an institution may well hold its licence: pick it by hand), and clears every row.
5. Press **Remove** at the top and confirm: the checked rows are cleaned up in one run, then the window searches again and shows what is left.

| Group | Checked at start | How |
|---|---|---|
| ESTsoft (ALZip, ALSee, ALCapture, ALSong, ALDrive, ALPDF, AL PDF Chat and Summary, ALKeeper, ALQuickView, Picnic, ALClip, ALPen, ALTab, ALMind, ALFTP, ALManager, ALTools Update) | yes | Automatic: runs the uninstaller silently, then cleans up leftover folders, services, scheduled tasks, startup entries, shortcuts, settings (registry) and broken file associations |
| ESTsoft leftovers (the program is gone, folders and the like remain; ALTools shared parts) | yes | Automatic |
| ESTsecurity (ALYac and others) | no | Opens the uninstaller only: after everything else is done; the user finishes it |
| ESTsoft (products not in the catalog) | no | Uninstaller window, as Uninstall in Installed apps |
| Suspect (programs of other publishers whose names start with AL or 알) | no | Uninstaller window |
| Other makers' programs (the group column shows the maker: IrfanView, XnView, TeamViewer, Bandicam, WinRAR, Xshell, Oracle Java, VirtualBox Extension Pack, Docker Desktop, Hancom Office, Microsoft Office, Polaris Office, Adobe, Autodesk and others) | no | TeamViewer, Bandicam, WinRAR and XnView automatic (their own uninstaller run silently, their settings left, the window if that fails); the others through their uninstaller window. The VirtualBox Extension Pack is not in Installed apps: it is not removed (method "By hand") and the note says how |
| Antivirus (V3 Lite, Avast, AVG, Kaspersky, Malwarebytes, McAfee, Norton) | no | Opens the uninstaller only (as for ALYac) |

Uninstaller windows come one at a time: the next one opens when the current one is finished or closed. A window left alone is waited for up to 30 minutes.

**Check for updates** at the top asks GitHub for the latest release of the tool. If there is a newer one, it shows the link, to open in the browser or copy.

### Progress and Stop

While it works, the progress bar and the status line at the bottom say what is being done. The window stays usable meanwhile: the lists scroll and the log can be read. **Stop** finishes the item in hand and stops.

- Programs not yet started are left as they are.
- Programs already removed get their leftovers cleaned up.
- Stopping while recommended programs are downloaded removes nothing.
- Each item has a time limit: an uninstall, install or download that does not answer is cut off and the next one starts.

### Installing recommended programs

Pick programs on the **Recommended programs** tab and press **Install the picked programs only** there to install without removing anything. Or check **Install recommended programs after removal** at the top and press **Remove**: they are installed once the cleanup is done. They are grouped by the product they replace and by purpose; one program can be picked per purpose in a group.

| Group | Purpose | Program | Source |
|---|---|---|---|
| instead of ALZip | Archives | Bandizip, 7-Zip | bandisoft.com, 7-zip.org (GitHub) |
| instead of ALSee | Image viewer | Honeyview | bandisoft.com |
| instead of ALSong | Music player | AIMP | aimp.ru |
| instead of ALPDF | PDF viewer | Microsoft Edge | part of Windows |
| instead of ALPDF | PDF editor | PDFCraft | GitHub |
| instead of ALPDF | Scan and reorder PDF pages | NAPS2 | naps2.com (GitHub) |
| instead of ALCapture | Screen capture | Greenshot, ShareX | getgreenshot.org, getsharex.com (GitHub) |
| other recommendations | Image editing | Paint.NET | getpaint.net (GitHub) |
| other recommendations | Image viewer | ImageGlass | imageglass.org (GitHub) |

- All are free at companies, public institutions and schools too (each program's licence; Paint.NET's [licence page](https://www.getpaint.net/license.html) names business, government and school use).
- The latest version is downloaded from the official site. A downloaded file is installed only after its publisher's digital signature is checked. 7-Zip, PDFCraft and ImageGlass are published unsigned, so only files from their official address (GitHub) are installed. Paint.NET comes in a zip: the installer inside is taken out and its signature checked.
- Picking one that is installed already compares versions: it is updated only when a newer version exists, and skipped when current.
- Everything is downloaded and checked before anything is removed. If one download fails, nothing is removed and the window says so.
- The programs follow the Windows display language (Korean on Korean Windows).
- Honeyview is discontinued and gets no more updates. PDFCraft is an alpha with a large installer (about 460 MB). Paint.NET takes a few minutes to install. ImageGlass and PDFCraft are installed for the current user only. After Greenshot is installed, Greenshot and a donation web page may open.
- How to use the capture tool built into Windows: [Windows capture tool guide (PDF, Korean)](https://github.com/rubidus-api/egg_cleaner/releases/latest/download/windows-capture-guide-ko.pdf). Double-clicking "Windows Snipping Tool" on the recommended programs tab opens it too.
- After ALPDF is removed, PDF files open in Microsoft Edge. Another PDF program the user chose is left as it is.

### Fonts

Fonts are not removed: fonts installed with Hancom Office or Microsoft Office could go too. **Fonts** opens the [Korean Education Copyright Center](https://copyright.keris.or.kr/). Its font checker for educational institutions finds paid or personal-use-only fonts, and its school-safe fonts are free for anyone and any purpose.

### List columns

Name, version, install date, state, use at organisations, group, method, publisher and advice. Rest the pointer on a row to see its explanation.

- **Install date:** the date Windows recorded. Without one, the creation date of the install folder is used, and the explanation says it is an estimate.
- **State:** running, installed, traces only (the program files are gone, only the registration is left), leftovers (the program is gone, folders and the like remain).
- **Use at organisations:** the terms for companies, public institutions and schools. ESTsoft products follow the ALTools licence policy: licence needed (ALZip, ALSee, ALPDF, ALYac, ALDrive), free (ALCapture, ALSong), installer tool (ALManager, ALTools Update), to remove (the other products, which the policy does not list as free). The policy is in the [ALTools FAQ](https://altools.co.kr/service/FAQ?no=263); licences are sold on the [ALTools purchase page](https://secure.altools.co.kr/buy/).
- **Use at organisations, other makers:** following **Used at**, one of licence needed, free, paid (check), or needs checking. Each was set from the maker's official licence or information page; resting the pointer on the row shows that address and the date it was read. Without a source it stays "needs checking". Paid professional software (Microsoft Office, Hancom Office, Adobe, Autodesk, MATLAB and others) may well be licensed by the institution, so the note only asks to check, and **Select all** leaves it out. Where the free and the paid edition look the same in the list (TeamViewer, CCleaner and others), the note says "if this is the free edition used without a licence".
- **Advice:** what to do with the program and why.

### Notices

The rows below show a notice when they are checked, and on select-all or clear-all.

- **ALCapture, ALSong:** free to use at companies, public institutions and schools too. If you will keep using them, there is no need to remove them.
- **ALYac:** an antivirus. Once it is removed, Windows Security (Defender) takes over.

### When ALYac is picked

ALYac's uninstaller asks for a captcha so that malware cannot remove it automatically. The tool cleans up everything else first and then only opens ALYac's uninstaller window; the user types the captcha and finishes it. While ALYac is installed, the shared ALTools files stay too. After ALYac is gone, press **Scan again**: one row "ALTools shared parts" appears, and checking it cleans them up as well.

### What is cleaned up

- Folders and settings shared by several ALTools products are kept while an installed ESTsoft program (ALYac included) remains.
- File associations (.zip, .7z, .pdf …) are cleared only when they point at an ALTools entry that is gone. Associations with other programs are left alone. Windows asks which program to use the next time such a file is opened.
- The suspect list is chosen by name only, so unrelated programs (for example the ALPS touchpad driver) can appear. Check the publisher before picking one.

### Log

- Every run is appended to `egg_cleaner.log` right next to the executable, or in Documents when that folder is not writable. **Open log** opens it in Notepad.
- With **Log PC name and IP** checked (the default), the log also holds this PC's name and IP address, as proof of which PC was cleaned up. Clear it to leave them out.

### Window size

The window can be resized freely. When it is narrow, the buttons at the top wrap onto a second line and the list scrolls sideways. When it is short, the buttons and the status line stay in place and only the middle scrolls. A long status message grows the status line to at most three lines. Drag the divider between the list and the log to move it.

### Executable warning

The executable is unsigned, so when it arrives over the internet or a messenger, Windows may show "Windows protected your PC". Press "More info", then "Run anyway".

## Command-line tools (scan.bat, remove.bat)

`remove.bat` cleans up only the ALTools in the list. It leaves ALYac, other ESTsoft products and suspect programs alone.

Try it on one PC first, watch the screen and check the result, then move on to the other PCs.

1. Put this folder on a USB stick or a shared folder. Open a shared folder by its address (`\\server\share`): a mapped drive letter such as `Z:` may not be visible in the window that runs as administrator.
2. Double-click `scan.bat`. It only shows the ALTools on this PC and changes nothing.
3. Double-click `remove.bat`.
   - Answer "Yes" to the administrator prompt (UAC).
   - Type this PC's location name. If you keep an install inventory sheet, type it exactly as in the sheet's "설치 위치(PC)" (location) column, for example `PC-01`.
   - After the list is shown, press `Y` to clean up.
4. At the end it checks again, shows what is left, and keeps the window open until Enter is pressed. If it asks for a restart, restart and run `remove.bat` once more.

Results go to `logs\` as `date-PCname.csv` (opens in Excel) and `.log`.

To run without questions:

```bat
remove.bat -Label PC-01 -Yes
```

Some versions ignore the silent switch and stay installed. Then show their uninstaller window instead. A program whose uninstall did not finish keeps its folder and uninstaller, so it can be retried.

```bat
remove.bat -Interactive
```

## Filling the "done" column of an install inventory

After cleaning up several PCs, gather every PC's `logs\*.csv` into one `logs\` folder. Save the inventory sheet (columns 소프트웨어명 = software name, 설치 위치(PC) = location, 삭제 완료 = done) as "CSV UTF-8", or copy the table into Notepad and save it as `.txt`, then run:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -File src\Merge-Results.ps1 -Inventory inventory.csv
```

It writes `inventory_결과.csv`: `TRUE` when the last run on that PC no longer found the product, `FALSE` when it still did. Rows of PCs without a run, and rows with a blank location, stay as they were. Location names must match the sheet exactly.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | nothing to clean up, or everything cleaned up |
| 1 | something is left (scan mode: there is something to clean up), or the uninstaller of ALYac or a similar product could not be opened, a recommended program could not be downloaded or installed, or the run was stopped |
| 2 | no administrator rights |
| 3010 | everything cleaned up, but a restart is needed |

## Tests

```bat
powershell -NoProfile -ExecutionPolicy Bypass -File tests\Core.Tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\Integration.Tests.ps1
```

Run `Integration.Tests.ps1` as administrator, and only on a test PC without ALTools. It creates fake ALTools traces, cleans them up and removes everything it made. It refuses to run if an ESTsoft folder already exists. Build `dist\EggCleaner.exe` with `build.bat` first to test the window as well.
