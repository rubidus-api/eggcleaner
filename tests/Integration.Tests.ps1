# End-to-end test on a real Windows PC with fake ALTools installs.
# Needs administrator rights. Safe on a PC with real ALTools: program folders
# are redirected into a sandbox, and EGG_TEST_SCOPE limits registry entries,
# services, tasks, startup entries and shortcuts to names starting "EggTest".
# Run: powershell -NoProfile -ExecutionPolicy Bypass -File tests\Integration.Tests.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\EggCleaner.Core.ps1')
$script:fail = 0; $script:pass = 0
function Ok($name, [bool]$cond) {
    if ($cond) { $script:pass++; Write-Host "ok   $name" }
    else { $script:fail++; Write-Host "FAIL $name" -ForegroundColor Red }
}

$work = Join-Path $env:TEMP ('egg_it_' + [guid]::NewGuid().ToString('N'))
$sb = Join-Path $work 'sb'
$saved = @{}
foreach ($n in @('EGG_TEST_SANDBOX', 'EGG_TEST_SCOPE')) {
    $saved[$n] = [Environment]::GetEnvironmentVariable($n, 'Process')
}
$pf = Join-Path $sb 'pf'; $pd = Join-Path $sb 'pd'
$est = Join-Path $pf 'ESTsoft'; $estData = Join-Path $pd 'ESTsoft'
$un64 = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
$un32 = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
$run = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
$lnk = Join-Path $sb 'pub\Desktop\EggTest 알집.lnk'

function Cleanup {
    foreach ($k in @("$un64\EggTest_GOMPlayer", "$un64\EggTest_GOMPlus", "$un64\EggTest_Clipdown", "$un64\EggTest_ClipdownFake", "$un64\EggTest_GOM", "$un64\EggTest_ALFake", "$un64\EggTest_ALHidden", "$un64\EggTest_ALFake3", "$un64\EggTest_ALKeeper", "$un64\EggTest_ALZip", "$un32\EggTest_ALSee", "$un64\EggTest_ALYac", "$un64\EggTest_ALFTP")) {
        if (Test-Path $k) { Remove-Item $k -Recurse -Force }
    }
    Remove-ItemProperty -Path $run -Name 'EggTestALSong' -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName 'EggTestALToolsUpdate' -Confirm:$false -ErrorAction SilentlyContinue
    foreach ($t in @('EggTestTabServiceScheduler', 'EggTestClipDownScheduler_{6CD0D4B4-7140-4EDC-B128-4E0C55F5194B}')) { Unregister-ScheduledTask -TaskName $t -Confirm:$false -ErrorAction SilentlyContinue }
    & sc.exe delete EggTestClipdownService 2>&1 | Out-Null
    & sc.exe delete EggTestALManager 2>&1 | Out-Null
    Remove-Item 'HKCU:\Software\EggTest' -Recurse -Force -ErrorAction SilentlyContinue
    foreach ($n in $saved.Keys) { [Environment]::SetEnvironmentVariable($n, $saved[$n], 'Process') }
    if (Test-Path $work) { Remove-Item $work -Recurse -Force }
}

function Use-Sandbox {
    [Environment]::SetEnvironmentVariable('EGG_TEST_SANDBOX', $sb, 'Process')
    [Environment]::SetEnvironmentVariable('EGG_TEST_SCOPE', 'EggTest', 'Process')
}

try {
    foreach ($d in @($work, (Join-Path $sb 'pub\Desktop'), (Join-Path $sb 'users\u1\AppData\Roaming\ESTsoft\ALSee'))) {
        New-Item -ItemType Directory -Force -Path $d | Out-Null
    }
    Set-Content -Path (Join-Path $sb 'users\u1\AppData\Roaming\ESTsoft\ALSee\a.ini') -Value 'x'
    # VirtualBox Extension Pack: a folder only, no entry in Installed apps.
    $extPack = Join-Path $sb 'pf\Oracle\VirtualBox\ExtensionPacks\Oracle_VirtualBox_Extension_Pack'
    New-Item -ItemType Directory -Force -Path $extPack | Out-Null
    [IO.File]::WriteAllText((Join-Path $extPack 'ExtPack.xml'), '<?xml version="1.0"?><VirtualBoxExtensionPack xmlns="http://www.virtualbox.org/VirtualBoxExtensionPack" version="1.0"><Name>Oracle VirtualBox Extension Pack</Name><Version revision="158379">7.0.10</Version></VirtualBoxExtensionPack>')
    # 1. A normal install whose uninstaller must be called with /S.
    $zip = Join-Path $est 'ALZip'
    New-Item -ItemType Directory -Force -Path $zip | Out-Null
    Set-Content -Path (Join-Path $zip 'ALZip.exe') -Value 'dummy'
    $marker = Join-Path $work 'uninstall-args.txt'
    $cmdText = "@echo off`r`necho %*> `"$marker`"`r`nreg delete `"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EggTest_ALZip`" /f >nul`r`n"
    [IO.File]::WriteAllText((Join-Path $zip 'Uninstall.cmd'), $cmdText, [Text.Encoding]::ASCII)
    New-Item -Path "$un64\EggTest_ALZip" -Force | Out-Null
    Set-ItemProperty "$un64\EggTest_ALZip" -Name DisplayName -Value '알집'
    Set-ItemProperty "$un64\EggTest_ALZip" -Name DisplayVersion -Value '12.37'
    Set-ItemProperty "$un64\EggTest_ALZip" -Name InstallDate -Value '20240315'
    Set-ItemProperty "$un64\EggTest_ALZip" -Name Publisher -Value 'ESTsoft Corp.'
    Set-ItemProperty "$un64\EggTest_ALZip" -Name UninstallString -Value ('"{0}"' -f (Join-Path $zip 'Uninstall.cmd'))
    # 1b. An uninstaller that ignores the silent switch: it removes its entry
    # only when run without /S (as with -Interactive).
    $keeper = Join-Path $est 'ALKeeper'
    New-Item -ItemType Directory -Force -Path $keeper | Out-Null
    $kt = "@echo off`r`nif /i `"%~1`"==`"/S`" exit /b 0`r`nreg delete `"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EggTest_ALKeeper`" /f >nul`r`n"
    [IO.File]::WriteAllText((Join-Path $keeper 'Uninstall.cmd'), $kt, [Text.Encoding]::ASCII)
    New-Item -Path "$un64\EggTest_ALKeeper" -Force | Out-Null
    Set-ItemProperty "$un64\EggTest_ALKeeper" -Name DisplayName -Value '알키퍼'
    Set-ItemProperty "$un64\EggTest_ALKeeper" -Name Publisher -Value 'ESTsoft Corp.'
    Set-ItemProperty "$un64\EggTest_ALKeeper" -Name UninstallString -Value ('"{0}"' -f (Join-Path $keeper 'Uninstall.cmd'))
    # 2. A stale entry: the program folder was deleted by hand.
    New-Item -Path "$un32\EggTest_ALSee" -Force | Out-Null
    Set-ItemProperty "$un32\EggTest_ALSee" -Name DisplayName -Value '알씨'
    Set-ItemProperty "$un32\EggTest_ALSee" -Name Publisher -Value '(주)이스트소프트'
    Set-ItemProperty "$un32\EggTest_ALSee" -Name UninstallString -Value 'C:\Program Files (x86)\ESTsoft\ALSee\Uninstall.exe'
    # 3. Leftovers only.
    New-Item -ItemType Directory -Force -Path (Join-Path $estData 'ALCapture') | Out-Null
    Set-Content -Path (Join-Path $estData 'ALCapture\settings.ini') -Value 'x'
    New-Item -ItemType Directory -Force -Path (Join-Path $est 'ALSong') | Out-Null
    Set-Content -Path (Join-Path $est 'ALSong\ALSong.exe') -Value 'dummy'
    Set-ItemProperty -Path $run -Name 'EggTestALSong' -Value ('"{0}" /tray' -f (Join-Path $est 'ALSong\ALSong.exe'))
    $act = New-ScheduledTaskAction -Execute (Join-Path $est 'ALToolsUpdate\update.exe')
    Register-ScheduledTask -TaskName 'EggTestALToolsUpdate' -Action $act -User 'SYSTEM' | Out-Null
    & sc.exe create EggTestALManager binPath= ('"{0}"' -f (Join-Path $est 'ALManager\svc.exe')) start= demand | Out-Null
    $sh = New-Object -ComObject WScript.Shell
    $l = $sh.CreateShortcut($lnk); $l.TargetPath = (Join-Path $zip 'ALZip.exe'); $l.Save()
    $grp = Join-Path $pd 'Microsoft\Windows\Start Menu\Programs\이스트소프트\알집'
    New-Item -ItemType Directory -Force -Path $grp | Out-Null
    $l = $sh.CreateShortcut((Join-Path $grp 'EggTest 알집.lnk')); $l.TargetPath = (Join-Path $zip 'ALZip.exe'); $l.Save()
    New-Item -ItemType Directory -Force -Path (Join-Path $sb 'users\u1\AppData\Roaming\ESTsoft\ALNotify') | Out-Null
    # 3b. Suspects: another publisher's "AL..." program (kept unless picked), and a
    # hidden system component that Installed apps does not show.
    $fake = Join-Path $sb 'pf\Other\ALFake'
    New-Item -ItemType Directory -Force -Path $fake | Out-Null
    $fakeMarker = Join-Path $work 'alfake-args.txt'
    $ft = "@echo off`r`necho %*> `"$fakeMarker`"`r`nreg delete `"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EggTest_ALFake`" /f >nul`r`n"
    [IO.File]::WriteAllText((Join-Path $fake 'uninst.cmd'), $ft, [Text.Encoding]::ASCII)
    New-Item -Path "$un64\EggTest_ALFake" -Force | Out-Null
    Set-ItemProperty "$un64\EggTest_ALFake" -Name DisplayName -Value 'ALFake Tool'
    Set-ItemProperty "$un64\EggTest_ALFake" -Name Publisher -Value 'Other Corp'
    Set-ItemProperty "$un64\EggTest_ALFake" -Name UninstallString -Value ('"{0}" /u' -f (Join-Path $fake 'uninst.cmd'))
    New-Item -Path "$un64\EggTest_ALHidden" -Force | Out-Null
    Set-ItemProperty "$un64\EggTest_ALHidden" -Name DisplayName -Value 'ALHidden Runtime'
    Set-ItemProperty "$un64\EggTest_ALHidden" -Name Publisher -Value 'Other Corp'
    Set-ItemProperty "$un64\EggTest_ALHidden" -Name SystemComponent -Value 1 -Type DWord
    Set-ItemProperty "$un64\EggTest_ALHidden" -Name UninstallString -Value 'C:\none.exe'
    # 3c. Settings keys and file associations (redirected under HKCU\Software\EggTest).
    $rg = 'HKCU:\Software\EggTest\Reg\ESTsoft'
    foreach ($k in @('ALCapture', 'ALSTS2', 'UnknownX')) { New-Item -Path "$rg\$k" -Force | Out-Null }
    $rg32 = 'HKCU:\Software\EggTest\Reg32\ESTsoft'
    New-Item -Path "$rg32\Popats" -Force | Out-Null
    Set-ItemProperty $rg32 -Name 'InstallID' -Value 'x'
    $cl = 'HKCU:\Software\EggTest\Classes'
    New-Item -Path "$cl\ALZip.eggz\shell\open\command" -Force | Out-Null
    Set-ItemProperty "$cl\ALZip.eggz\shell\open\command" -Name '(default)' -Value '"C:\x\ALZip.exe" "%1"'
    New-Item -Path "$cl\.eggz\OpenWithProgids" -Force | Out-Null
    Set-ItemProperty "$cl\.eggz" -Name '(default)' -Value 'ALZip.eggz'
    New-ItemProperty "$cl\.eggz\OpenWithProgids" -Name 'ALZip.eggz' -Value '' -PropertyType String -Force | Out-Null
    New-Item -Path "$cl\.eggp" -Force | Out-Null
    Set-ItemProperty "$cl\.eggp" -Name '(default)' -Value 'ALPDF.EggGone'
    New-Item -Path "$cl\.eggk" -Force | Out-Null
    Set-ItemProperty "$cl\.eggk" -Name '(default)' -Value 'OtherApp.File'
    # 4. Must survive: ALYac and an unknown ESTsoft folder.
    New-Item -ItemType Directory -Force -Path (Join-Path $est 'ALYac') | Out-Null
    Set-Content -Path (Join-Path $est 'ALYac\keep.txt') -Value 'x'
    New-Item -ItemType Directory -Force -Path (Join-Path $est 'Common') | Out-Null
    Set-Content -Path (Join-Path $est 'Common\shared.dll') -Value 'x'
    New-Item -ItemType Directory -Force -Path (Join-Path $est 'ESTHelper') | Out-Null
    Set-Content -Path (Join-Path $est 'ESTHelper\keep.txt') -Value 'x'
    New-Item -Path "$un64\EggTest_ALYac" -Force | Out-Null
    Set-ItemProperty "$un64\EggTest_ALYac" -Name DisplayName -Value '알약'
    Set-ItemProperty "$un64\EggTest_ALYac" -Name Publisher -Value 'ESTsecurity Corp.'
    Set-ItemProperty "$un64\EggTest_ALYac" -Name UninstallString -Value ('"{0}"' -f (Join-Path $est 'ALYac\never.exe'))
    # 6. GOM Player: cleaned up together only when picked, with its own uninstaller.
    $gomDir = Join-Path $sb 'pf\Other\GOM'
    New-Item -ItemType Directory -Force -Path $gomDir | Out-Null
    [IO.File]::WriteAllText((Join-Path $gomDir 'u.cmd'), "@echo off`r`nreg delete `"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EggTest_GOM`" /f >nul`r`n", [Text.Encoding]::ASCII)
    New-Item -Path "$un64\EggTest_GOM" -Force | Out-Null
    Set-ItemProperty "$un64\EggTest_GOM" -Name DisplayName -Value '곰플레이어'
    Set-ItemProperty "$un64\EggTest_GOM" -Name Publisher -Value 'GOM & Company'
    Set-ItemProperty "$un64\EggTest_GOM" -Name UninstallString -Value ('"{0}"' -f (Join-Path $gomDir 'u.cmd'))
    # 5. An ALTools entry with no uninstall command at all: stale, its entry goes (R2.6).
    New-Item -Path "$un64\EggTest_ALFTP" -Force | Out-Null
    Set-ItemProperty "$un64\EggTest_ALFTP" -Name DisplayName -Value '알FTP'
    Set-ItemProperty "$un64\EggTest_ALFTP" -Name Publisher -Value 'ESTsoft Corp.'

    Use-Sandbox
    $tool = Join-Path $root 'src\EggCleaner.ps1'
    $logs = Join-Path $work 'logs'

    # Nothing is saved unless it is asked for.
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode Scan -LogDir $logs | Out-Null
    Ok 'scan without -SaveLog exit 1' ($LASTEXITCODE -eq 1)
    Ok 'nothing saved without -SaveLog' (-not (Test-Path $logs))

    # Scan changes nothing and reports targets.
    & powershell -NoProfile -ExecutionPolicy Bypass -File $tool -Mode Scan -Label '시험' -SaveLog -LogDir $logs | Out-Null
    Ok 'scan exit 1 (targets found)' ($LASTEXITCODE -eq 1)
    Ok 'scan kept entry' (Test-Path "$un64\EggTest_ALZip")
    $scan = @(Import-Csv (Get-ChildItem $logs -Filter *.csv | Select-Object -First 1).FullName -Encoding UTF8)
    $found = @($scan | Where-Object { $_.Phase -eq 'Scan' -and $_.Class -eq 'Target' } | ForEach-Object { "$($_.Kind):$($_.Product)" })
    Ok 'scan saw nothing outside the sandbox' (@($scan | Where-Object { $_.Phase -eq 'Scan' -and $_.Kind -eq 'Program' -and $_.Name -notin @('알집', '알씨', '알약', '알키퍼', '알FTP', '곰플레이어', 'ALFake Tool', 'Oracle VirtualBox Extension Pack') }).Count -eq 0)
    Ok 'scan listed no folder outside the sandbox' (@($scan | Where-Object { $_.Phase -eq 'Scan' -and $_.Kind -eq 'Folder' -and -not $_.Location.StartsWith($sb) }).Count -eq 0)
    foreach ($w in @('Registry:ALCapture', 'Registry:ALToolsShared', 'Association:ALZip', 'Association:ALPDF', 'Program:ALZip', 'Program:ALSee', 'Folder:ALCapture', 'Folder:ALSong', 'Folder:ALZip', 'Folder:ALSee', 'Startup:ALSong',
                     'Task:ALToolsUpdate', 'Service:ALManager', 'Shortcut:ALZip')) {
        Ok "scan found $w" ($found -contains $w)
    }
    Ok 'scan: ALYac protected' (@($scan | Where-Object { $_.Name -eq '알약' -and $_.Class -eq 'Protected' }).Count -eq 1)
    Ok 'scan: Common is shared' (@($scan | Where-Object { $_.Name -eq 'Common' -and $_.Product -eq 'ALToolsShared' }).Count -eq 1)
    Ok 'scan: ESTHelper unlisted' (@($scan | Where-Object { $_.Name -eq 'ESTHelper' -and $_.Class -eq 'Unlisted' }).Count -eq 1)
    Remove-Item $logs -Recurse -Force

    # List mode (for the GUI): JSON with every item, Korean intact, nothing changed.
    $jf = Join-Path $work 'list.json'
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode List -JsonOut $jf -LogDir $logs | Out-Null
    Ok 'list exit 0' ($LASTEXITCODE -eq 0)
    # PS 5.1 ConvertFrom-Json emits the array as one object: unroll it.
    $list = @(Get-Content $jf -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })
    Ok 'list has many items' ($list.Count -gt 5)
    Ok 'list has 알집 (Korean intact)' (@($list | Where-Object { $_.Name -eq '알집' -and $_.Class -eq 'Target' -and $_.Product -eq 'ALZip' }).Count -eq 1)
    Ok 'list has suspect ALFake' (@($list | Where-Object { $_.Name -eq 'ALFake Tool' -and $_.Class -eq 'Suspect' -and $_.CanUninstall }).Count -eq 1)
    Ok 'list hides system component' (@($list | Where-Object { $_.Name -eq 'ALHidden Runtime' }).Count -eq 0)
    Ok 'list has ALYac as protected' (@($list | Where-Object { $_.Name -eq '알약' -and $_.Class -eq 'Protected' }).Count -eq 1)
    Ok 'list: ALCapture free for business' (@($list | Where-Object { $_.Product -eq 'ALCapture' -and $_.FreeForBusiness }).Count -ge 1)
    Ok 'list: ALZip not free' (@($list | Where-Object { $_.Kind -ne 'Alternative' -and $_.Product -eq 'ALZip' -and $_.FreeForBusiness }).Count -eq 0)
    Ok 'list: 알약 open-only' (@($list | Where-Object { $_.Name -eq '알약' -and $_.OpenOnly }).Count -eq 1)
    Ok 'list: ALZip not open-only' (@($list | Where-Object { $_.Name -eq '알집' -and $_.OpenOnly }).Count -eq 0)
    Ok 'list: shared parts not free while ALYac remains' (@($list | Where-Object { $_.Product -eq 'ALToolsShared' -and $_.SharedFree }).Count -eq 0)
    Ok 'list: 알약 marked antivirus' (@($list | Where-Object { $_.Name -eq '알약' -and $_.Antivirus }).Count -eq 1)
    Ok 'list: ALZip date from registry, licence needed' (@($list | Where-Object { $_.Kind -eq 'Program' -and $_.Name -eq '알집' -and $_.InstallDate -eq '2024-03-15' -and $_.InstallDateFrom -eq 'registry' -and $_.InstitutionUse -eq 'Licensed' -and $_.State -eq 'Installed' }).Count -eq 1)
    Ok 'list: ALKeeper date from folder, to remove' (@($list | Where-Object { $_.Name -eq '알키퍼' -and $_.InstallDateFrom -eq 'folder' -and $_.InstallDate -match '^\d{4}-\d{2}-\d{2}$' -and $_.InstitutionUse -eq 'Remove' }).Count -eq 1)
    Ok 'list: stale ALSee is Missing' (@($list | Where-Object { $_.Kind -eq 'Program' -and $_.Name -eq '알씨' -and $_.State -eq 'Missing' -and $_.InstitutionUse -eq 'Licensed' }).Count -eq 1)
    Ok 'list: ALCapture free' (@($list | Where-Object { $_.Product -eq 'ALCapture' -and $_.InstitutionUse -eq 'Free' }).Count -ge 1)
    Ok 'list: 알약 licence needed' (@($list | Where-Object { $_.Name -eq '알약' -and $_.InstitutionUse -eq 'Licensed' }).Count -eq 1)
    Ok 'list: GOM Player listed to clean up together, licence needed' (@($list | Where-Object { $_.Name -eq '곰플레이어' -and $_.Class -eq 'Extra' -and $_.InstitutionUse -eq 'Licensed' -and $_.CanUninstall }).Count -eq 1)
    Ok 'list: alternatives offered' (@($list | Where-Object { $_.Kind -eq 'Alternative' -and $_.KeyPath -eq 'Bandizip' -and $_.Purpose -eq '압축' -and $_.Host -eq 'www.bandisoft.com' }).Count -eq 1)
    Ok 'list: suspect has no institution use' (@($list | Where-Object { $_.Name -eq 'ALFake Tool' -and $_.InstitutionUse -eq '' -and $_.State -eq 'Installed' }).Count -eq 1)
    Ok 'list: VirtualBox Extension Pack found, licence needed at companies, not removable' (@($list | Where-Object { $_.Product -eq 'VBoxExtPack' -and $_.Class -eq 'Extra' -and $_.Name -eq 'Oracle VirtualBox Extension Pack' -and $_.Version -eq '7.0.10' -and -not $_.CanUninstall -and $_.UseCompany -eq 'Licensed' -and $_.UseSchool -eq 'Licensed' -and $_.InstallDateFrom -eq 'folder' }).Count -eq 1)
    Ok 'list wrote no log' (-not (Test-Path $logs) -or @(Get-ChildItem $logs).Count -eq 0)

    # A stop request before anything starts: nothing is removed, exit 1.
    $stopFile = Join-Path $work 'cancel'
    Set-Content -Path $stopFile -Value 'stop'
    $sl = Join-Path $work 'stop.log'
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode Remove -Yes -NoElevate -LogDir $logs -LogFile $sl -CancelFile $stopFile -TimeoutSec 30 | Out-Null
    Ok 'stop: exit 1' ($LASTEXITCODE -eq 1)
    Ok 'stop: ALZip entry untouched' (Test-Path "$un64\EggTest_ALZip")
    Ok 'stop: ALZip folder untouched' (Test-Path $zip)
    $st = Get-Content $sl -Raw -Encoding UTF8
    Ok 'stop: log says it stopped' ($st -match '중단')
    Remove-Item $stopFile -Force

    # Remove, in English (the window's EN mode passes -Lang en): the log is English but for names and paths.
    $logsBefore = @(Get-ChildItem $logs -Filter '*.log' -EA SilentlyContinue | ForEach-Object { $_.FullName })
    & powershell -NoProfile -ExecutionPolicy Bypass -File $tool -Mode Remove -Yes -NoElevate -Label '시험' -SaveLog -LogDir $logs -TimeoutSec 30 -Lang en | Out-Null
    Ok 'remove exit 1 (ALKeeper ignored /S)' ($LASTEXITCODE -eq 1)
    $enLog = @(Get-ChildItem $logs -Filter '*.log' | Where-Object { $logsBefore -notcontains $_.FullName } | Sort-Object LastWriteTime | Select-Object -Last 1)
    $el = $(if ($enLog.Count) { Get-Content $enLog[0].FullName -Raw -Encoding UTF8 } else { '' })
    Ok 'remove en: English steps' ($el -match '1\) Close the programs to remove' -and $el -match '2\) Remove the programs' -and $el -match 'Found:' -and $el -match '\[to remove\] program')
    # Parts 1 and 5 hold the PC's own names, which may be Korean.
    Ok 'report en: all six parts, English' (@(@('[1] PC information', '[2] Programs found', '[3] Results', '[4] Recommended programs', '[5] All programs installed', '[6] Steps') | Where-Object { -not $el.Contains($_) }).Count -eq 0)
    Ok 'report: run name' ($enLog.Count -eq 1 -and $enLog[0].Name -match '^eggcleaner-\d{6}-\d{6}-\d{3}\.log$')
    Ok 'report en: outcomes (removed, failed, not picked)' ($el -match '알집 12\.37: removed' -and $el -match '알키퍼: not removed \[StillPresent\]' -and $el -match ': not picked \(kept\)')
    Ok 'report en: overall' ($el -match 'Overall: something is left or failed \(exit 1\)')
    $cut = $el.IndexOf('[5] All'); $from = $el.IndexOf('[2] Programs'); $st6 = $el.IndexOf('[6] Steps')
    if ($from -ge 0 -and $cut -gt $from -and $st6 -gt $cut) { $el = $el.Substring($from, $cut - $from) + $el.Substring($st6) }
    $koWords = @('제거됨', '고르지 않음', '처리 결과', '발견한', '알 수 없음', '찾은 항목', '삭제 대상', '프로그램 삭제', '끝내기', '남은 서비스', '삭제 실행', '완료', '남아 있음', '그대로 둠', '종료:', '일부가 남았습니다', '바로 가기', '예약 작업', '시작 프로그램', '레지스트리', '목록 밖', '의심(')
    $koHit = @($koWords | Where-Object { $el.Contains($_) })
    if ($koHit.Count) { Write-Host ("  gui-free korean in English log: " + ($koHit -join ', ')) }
    Ok 'remove en: no Korean messages' ($koHit.Count -eq 0)
    Ok 'suspect not removed automatically' (Test-Path "$un64\EggTest_ALFake")
    Ok 'VirtualBox Extension Pack never removed' (Test-Path (Join-Path $extPack 'ExtPack.xml'))
    Ok 'GOM Player not removed unless picked' (Test-Path "$un64\EggTest_GOM")
    Ok 'failed product keeps its entry' (Test-Path "$un64\EggTest_ALKeeper")
    Ok 'failed product keeps its uninstaller' (Test-Path (Join-Path $keeper 'Uninstall.cmd'))
    & powershell -NoProfile -ExecutionPolicy Bypass -File $tool -Mode Remove -Yes -NoElevate -Interactive -Label '시험' -SaveLog -LogDir $logs -TimeoutSec 30 | Out-Null
    Ok 'interactive retry exit 0/3010' (($LASTEXITCODE -eq 0) -or ($LASTEXITCODE -eq 3010))
    Ok 'ALKeeper entry gone after retry' (-not (Test-Path "$un64\EggTest_ALKeeper"))
    Ok 'ALKeeper folder gone after retry' (-not (Test-Path $keeper))
    Ok 'uninstaller got /S' ((Test-Path $marker) -and ((Get-Content $marker -Raw).Trim() -ceq '/S'))
    Ok 'no-command entry dropped as stale' (-not (Test-Path "$un64\EggTest_ALFTP"))
    Ok 'ALZip entry gone' (-not (Test-Path "$un64\EggTest_ALZip"))
    Ok 'stale ALSee entry gone' (-not (Test-Path "$un32\EggTest_ALSee"))
    Ok 'ALZip folder gone' (-not (Test-Path $zip))
    Ok 'ALSong folder gone' (-not (Test-Path (Join-Path $est 'ALSong')))
    Ok 'ALCapture data gone' (-not (Test-Path (Join-Path $estData 'ALCapture')))
    Ok 'registry: product key gone' (-not (Test-Path "$rg\ALCapture"))
    Ok 'registry: shared key kept while ALYac remains' (Test-Path "$rg\ALSTS2")
    Ok 'registry: unknown key kept' (Test-Path "$rg\UnknownX")
    Ok 'assoc: ALZip ProgID gone' (-not (Test-Path "$cl\ALZip.eggz"))
    Ok 'assoc: extension default cleared' ([string](Get-Item "$cl\.eggz").GetValue('') -eq '')
    Ok 'assoc: OpenWithProgids entry gone' ($null -eq (Get-ItemProperty "$cl\.eggz\OpenWithProgids" -Name 'ALZip.eggz' -ErrorAction SilentlyContinue))
    Ok 'assoc: dangling ALPDF extension cleared' ([string](Get-Item "$cl\.eggp").GetValue('') -eq '')
    Ok 'assoc: other program untouched' ([string](Get-Item "$cl\.eggk").GetValue('') -eq 'OtherApp.File')
    Ok 'user AppData ALSee gone' (-not (Test-Path (Join-Path $sb 'users\u1\AppData\Roaming\ESTsoft\ALSee')))
    Ok 'empty ProgramData\ESTsoft gone' (-not (Test-Path $estData))
    Ok 'run entry gone' ($null -eq (Get-ItemProperty -Path $run -Name 'EggTestALSong' -ErrorAction SilentlyContinue))
    Ok 'task gone' ($null -eq (Get-ScheduledTask -TaskName 'EggTestALToolsUpdate' -ErrorAction SilentlyContinue))
    Ok 'service gone' ($null -eq (Get-Service -Name 'EggTestALManager' -ErrorAction SilentlyContinue))
    Ok 'shortcut gone' (-not (Test-Path $lnk))
    Ok 'empty start menu group gone' (-not (Test-Path (Join-Path $pd 'Microsoft\Windows\Start Menu\Programs\이스트소프트')))
    Ok 'ALNotify kept while ALYac remains' (Test-Path (Join-Path $sb 'users\u1\AppData\Roaming\ESTsoft\ALNotify'))
    Ok 'ALYac entry kept' (Test-Path "$un64\EggTest_ALYac")
    Ok 'ALYac folder kept' (Test-Path (Join-Path $est 'ALYac\keep.txt'))
    Ok 'shared Common kept while ALYac/ESTHelper remain' (Test-Path (Join-Path $est 'Common\shared.dll'))
    Ok 'ESTHelper kept' (Test-Path (Join-Path $est 'ESTHelper\keep.txt'))

    # Merge into an inventory (tab separated, as copied from the sheet).
    $inv = Join-Path $work 'inv.txt'
    $tsv = "연번`t소프트웨어명`t버전`t설치 위치(PC)`t삭제 완료`r`n" +
           "27`t알집`t11.28`t시험`tFALSE`r`n" +
           "6`tALSEE`t-`t시험`tFALSE`r`n" +
           "14`t알드라이브`t2.12`tPC-01`tFALSE`r`n"
    [IO.File]::WriteAllText($inv, $tsv, (New-Object Text.UTF8Encoding $true))
    $out = Join-Path $work 'inv_out.csv'
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'src\Merge-Results.ps1') -Inventory $inv -LogDir $logs -OutFile $out | Out-Null
    $m = @(Import-Csv $out -Encoding UTF8)
    Ok 'merge 알집 TRUE' ($m[0].'삭제 완료' -eq 'TRUE')
    Ok 'merge ALSEE TRUE' ($m[1].'삭제 완료' -eq 'TRUE')
    Ok 'merge other PC untouched' ($m[2].'삭제 완료' -eq 'FALSE')

    # Without other ESTsoft products, a second run also clears the shared folder.
    Remove-Item "$un64\EggTest_ALYac" -Recurse -Force
    Remove-Item (Join-Path $est 'ALYac'), (Join-Path $est 'ESTHelper') -Recurse -Force
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode List -JsonOut $jf -LogDir $logs | Out-Null
    $list = @(Get-Content $jf -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })
    Ok 'list: shared parts free once nothing else is left' (@($list | Where-Object { $_.Product -eq 'ALToolsShared' }).Count -gt 0 -and
                                                          @($list | Where-Object { $_.Product -eq 'ALToolsShared' -and -not $_.SharedFree }).Count -eq 0)
    & powershell -NoProfile -ExecutionPolicy Bypass -File $tool -Mode Remove -Yes -NoElevate -Label '시험' -SaveLog -LogDir $logs | Out-Null
    Ok 'second run exit 0' ($LASTEXITCODE -eq 0)
    Ok 'shared Common gone' (-not (Test-Path (Join-Path $est 'Common')))
    Ok 'registry: shared key gone on second run' (-not (Test-Path "$rg\ALSTS2"))
    Ok 'registry: unknown key still kept' (Test-Path "$rg\UnknownX")
    Ok 'registry: root with values only goes when nothing is left' (-not (Test-Path $rg32))
    Ok 'ALNotify gone' (-not (Test-Path (Join-Path $sb 'users\u1\AppData\Roaming\ESTsoft')))
    Ok 'empty ESTsoft root gone' (-not (Test-Path $est))
    Ok 'suspect did not block shared cleanup' (Test-Path "$un64\EggTest_ALFake")

    # Picked one by one (GUI): K: runs the program's own uninstaller, no silent switch.
    $selF = Join-Path $work 'select.txt'
    $kp = 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EggTest_ALFake'
    [IO.File]::WriteAllLines($selF, @("K:$kp"), (New-Object Text.UTF8Encoding $false))
    $lf = Join-Path $work 'one.log'
    $csvBefore = @(Get-ChildItem $logs -Filter *.csv).Count
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode Remove -Yes -NoElevate -SelectFile $selF -LogDir $logs -LogFile $lf | Out-Null
    $lt = Get-Content $lf -Raw -Encoding UTF8
    Ok 'log file written, PC name always' (($lt -match '====') -and $lt.Contains('컴퓨터 이름: ' + $env:COMPUTERNAME))
    # Shapes only: the log holds the test PC's own data, which must not reach the test output.
    Ok 'report: hardware' ($lt -match 'CPU:\r\n  \S.*코어 \d+' -and $lt -match '램:\r\n  [\d.]+ GB' -and $lt -match '디스크 [1-9]\d*개:\r\n  \d+: ' -and $lt -match '그래픽카드:\r\n  \S.*, VRAM ')
    Ok 'report: IP' ($lt -match '(?m)^IP: \d+\.\d+\.\d+\.\d+\r?$')
    Ok 'report: network device with MAC and IP' ($lt -match '(?m)^  .+ \| .+ \| MAC ([0-9A-F]{2}:){5}[0-9A-F]{2} \| IP \d+\.\d+\.\d+\.\d+')
    Ok 'report: parts in order' ($lt -match '(?s)용도: .*\[1\] PC.*\[2\] 발견한.*처리 전 1 \(.*저장할 때\(.*\[3\] 처리 결과.*\[4\] 새로.*\[5\] 저장할 때.*\[6\] 처리 과정.*기록 끝 ====')
    Ok 'report: every heading once' (@(1..6 | Where-Object { [regex]::Matches($lt, "(?m)^\[$_\] ").Count -ne 1 }).Count -eq 0)
    Ok 'report: run heading in Korean' ($lt -match '처리 1 \([\d: -]+ 정리\):')
    Ok 'report: picked one removed' ($lt -match '(?s)\[3\].*: 제거됨.*\[4\]')
    Ok 'report: installed list, not cut by the scope' ($lt -match '데스크톱 프로그램 ([2-9]|\d\d+)개:' -and $lt -match '(?m)^  .+ \| .+ \| ')
    Ok 'report: nothing failed to write' ($lt -notmatch '정리하지 못했습니다|도중에 끝남')
    Ok 'log file mode writes no CSV' (@(Get-ChildItem $logs -Filter *.csv).Count -eq $csvBefore)
    Ok 'picked suspect exit 0' ($LASTEXITCODE -eq 0)
    Ok 'picked suspect removed' (-not (Test-Path "$un64\EggTest_ALFake"))
    [IO.File]::WriteAllLines($selF, @('K:Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EggTest_GOM'), (New-Object Text.UTF8Encoding $false))
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode Remove -Yes -NoElevate -SelectFile $selF -LogDir $logs -LogFile $lf | Out-Null
    Ok 'picked GOM Player removed with its own uninstaller' (($LASTEXITCODE -eq 0) -and -not (Test-Path "$un64\EggTest_GOM"))
    Ok 'its uninstaller got only its own args' ((Test-Path $fakeMarker) -and ((Get-Content $fakeMarker -Raw).Trim() -ceq '/u'))
    # A K: line that names no found entry does nothing.
    [IO.File]::WriteAllLines($selF, @('K:Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Nope'), (New-Object Text.UTF8Encoding $false))
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode Remove -Yes -NoElevate -SelectFile $selF -LogDir $logs -LogFile $lf | Out-Null
    Ok 'unknown key exit 0, nothing done' ($LASTEXITCODE -eq 0)
    $lt = Get-Content $lf -Raw -Encoding UTF8
    Ok 'report: written also when there is nothing to do' (([regex]::Matches($lt, '\[6\] 처리 과정')).Count -eq 3)

    # R9: a GOM program and the ad programs its installers add, with their traces (all in the sandbox).
    $u1 = Join-Path $sb 'users\u1'
    $gp = Join-Path $sb 'pf86\GOM\GOMPlayer'; $gplus = Join-Path $sb 'pf86\GOM\GOMPlayerPlus'
    $cd = Join-Path $sb 'pf86\clipdown'; $tab = Join-Path $sb 'pf86\TabService'
    foreach ($d in @($gp, $gplus, $cd, $tab, (Join-Path $sb 'pd\GRETECH\GOMPLAYER'), (Join-Path $u1 'AppData\Roaming\GRETECH\GOMPlayer'),
                     (Join-Path $sb 'cf86\GOM & Company'), (Join-Path $u1 'Desktop'), (Join-Path $u1 'Favorites'), (Join-Path $sb 'sys32'), (Join-Path $sb 'syswow'),
                     (Join-Path $u1 'AppData\Local\Microsoft\Edge\User Data\Default'), (Join-Path $u1 'Videos\Clipdown'))) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
    foreach ($f in @((Join-Path $gp 'GOM.EXE'), (Join-Path $gplus 'GOM.EXE'), (Join-Path $cd 'clipdown.exe'), (Join-Path $tab 'tabservicepack.exe'),
                     (Join-Path $sb 'cf86\GOM & Company\VSUtil.dll'), (Join-Path $sb 'sys32\coupang.ico'), (Join-Path $sb 'syswow\SSG.ico'),
                     (Join-Path $sb 'sys32\shell32.dll'), (Join-Path $u1 'Videos\Clipdown\my video.mp4'))) { Set-Content -LiteralPath $f -Value 'x' }
    [IO.File]::WriteAllText((Join-Path $gp 'Uninstall.cmd'), "@echo off`r`nreg delete `"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EggTest_GOMPlayer`" /f >nul`r`n", [Text.Encoding]::ASCII)
    [IO.File]::WriteAllText((Join-Path $cd 'uninst.cmd'), "@echo off`r`nreg delete `"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EggTest_Clipdown`" /f >nul`r`n", [Text.Encoding]::ASCII)
    New-Item -Path "$un64\EggTest_GOMPlayer" -Force | Out-Null
    Set-ItemProperty "$un64\EggTest_GOMPlayer" -Name DisplayName -Value '곰플레이어'
    Set-ItemProperty "$un64\EggTest_GOMPlayer" -Name Publisher -Value 'GOM & Company'
    Set-ItemProperty "$un64\EggTest_GOMPlayer" -Name UninstallString -Value ('"{0}"' -f (Join-Path $gp 'Uninstall.cmd'))
    New-Item -Path "$un64\EggTest_GOMPlus" -Force | Out-Null
    Set-ItemProperty "$un64\EggTest_GOMPlus" -Name DisplayName -Value '곰플레이어+ 10'
    Set-ItemProperty "$un64\EggTest_GOMPlus" -Name Publisher -Value 'GOM & Company'
    Set-ItemProperty "$un64\EggTest_GOMPlus" -Name UninstallString -Value ('"{0}"' -f (Join-Path $gplus 'never.exe'))
    New-Item -Path "$un64\EggTest_Clipdown" -Force | Out-Null
    Set-ItemProperty "$un64\EggTest_Clipdown" -Name DisplayName -Value 'CLIPDOWN 1.0'
    Set-ItemProperty "$un64\EggTest_Clipdown" -Name Publisher -Value 'JS Future'
    Set-ItemProperty "$un64\EggTest_Clipdown" -Name UninstallString -Value ('"{0}"' -f (Join-Path $cd 'uninst.cmd'))
    New-Item -Path "$un64\EggTest_ClipdownFake" -Force | Out-Null
    Set-ItemProperty "$un64\EggTest_ClipdownFake" -Name DisplayName -Value 'CLIPDOWN Helper'
    Set-ItemProperty "$un64\EggTest_ClipdownFake" -Name UninstallString -Value 'C:\none.exe'
    $act = New-ScheduledTaskAction -Execute 'clipdown.exe' -Argument '-boot'
    Register-ScheduledTask -TaskName 'EggTestClipDownScheduler_{6CD0D4B4-7140-4EDC-B128-4E0C55F5194B}' -Action $act -User 'SYSTEM' | Out-Null
    $act = New-ScheduledTaskAction -Execute (Join-Path $tab 'tabservicepack.exe')
    Register-ScheduledTask -TaskName 'EggTestTabServiceScheduler' -Action $act -User 'SYSTEM' | Out-Null
    & sc.exe create EggTestClipdownService binPath= ('"{0}"' -f (Join-Path $cd 'cdsrvc.exe')) start= demand | Out-Null
    foreach ($k in @('U\Software\JS Future', 'U\Software\TabService', 'U\Software\GRETECH\GOMPlayer\OPTION', 'LM\SOFTWARE\WOW6432Node\GRETECH\GOMPlayer', 'LM\SOFTWARE\WOW6432Node\GRETECH\GOMPlayerPlus')) {
        New-Item -Path "HKCU:\Software\EggTest\$k" -Force | Out-Null
    }
    $l = $sh.CreateShortcut((Join-Path $u1 'Desktop\CLIPDOWN.lnk')); $l.TargetPath = (Join-Path $cd 'clipdown.exe'); $l.Save()
    $l = $sh.CreateShortcut((Join-Path $sb 'pub\Desktop\곰플레이어.lnk')); $l.TargetPath = (Join-Path $gp 'GOM.EXE'); $l.Save()
    $adUrl = "[InternetShortcut]`r`nURL=https://ad.planbplus.co.kr/adLink/?k=MTQ5OQ==`r`nIconFile=C:\Windows\system32\logo_coupang.ico`r`nIconIndex=0`r`n"
    [IO.File]::WriteAllText((Join-Path $u1 'Desktop\쿠팡.URL'), $adUrl, [Text.Encoding]::ASCII)
    [IO.File]::WriteAllText((Join-Path $u1 'Favorites\로켓배송은 쿠팡!.url'), $adUrl.Replace('logo_coupang', 'coupang'), [Text.Encoding]::ASCII)
    $ownUrl = "[InternetShortcut]`r`nURL=https://www.coupang.com/`r`nIconFile=C:\Windows\system32\coupang.ico`r`n"
    [IO.File]::WriteAllText((Join-Path $u1 'Desktop\내 쿠팡.url'), $ownUrl, [Text.Encoding]::ASCII)
    $bm = Join-Path $u1 'AppData\Local\Microsoft\Edge\User Data\Default\Bookmarks'
    [IO.File]::WriteAllText($bm, '{"roots":{"bookmark_bar":{"children":[{"name":"x","type":"url","url":"https://ad.planbplus.co.kr/adLink/?k=MTUwMQ=="}]}}}')
    $bmBefore = (Get-FileHash $bm).Hash

    $jg = Join-Path $work 'gom.json'
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode List -JsonOut $jg -LogDir $logs | Out-Null
    $gl = @(Get-Content $jg -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })
    Ok 'gom: list read' ($gl.Count -gt 0)
    $row = { param($p) @($gl | Where-Object { $_.Kind -eq 'Program' -and $_.Product -eq $p }) }
    $r = @(& $row 'GOMPlayer'); Ok 'gom: GOM Player row, GOM group, unchecked' ($r.Count -eq 1 -and $r[0].Group -eq 'GOM' -and -not $r[0].DefaultChecked)
    $r = @(& $row 'Clipdown'); Ok 'gom: CLIPDOWN row, ad group, checked' ($r.Count -eq 1 -and $r[0].Group -eq 'Ad' -and $r[0].DefaultChecked -and $r[0].CanUninstall)
    $r = @(& $row 'TabService'); Ok 'gom: TabService found by its traces, checked, removable' ($r.Count -eq 1 -and $r[0].KeyPath -eq 'Trace:TabService' -and $r[0].DefaultChecked -and $r[0].CanUninstall -and $r[0].Quiet)
    $r = @(& $row 'ShopLinks'); Ok 'gom: shopping links found, checked' ($r.Count -eq 1 -and $r[0].DefaultChecked)
    Ok 'gom: paid GOM Player+ not listed' (@($gl | Where-Object { $_.Name -like '곰플레이어+*' }).Count -eq 0)
    Ok 'gom: CLIPDOWN name without its publisher not an ad row' (@($gl | Where-Object { $_.Name -eq 'CLIPDOWN Helper' -and $_.Product }).Count -eq 0)

    $sel = @('K:Trace:TabService', 'K:Trace:ShopLinks')
    foreach ($p in @('GOMPlayer', 'Clipdown')) { $sel += 'K:' + @(& $row $p)[0].KeyPath }
    [IO.File]::WriteAllLines($selF, [string[]]$sel, (New-Object Text.UTF8Encoding $false))
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode Remove -Yes -NoElevate -SelectFile $selF -LogDir $logs -LogFile $lf | Out-Null
    Ok 'gom: remove exit 0' ($LASTEXITCODE -eq 0)
    Ok 'gom: GOM Player and CLIPDOWN entries gone' (-not (Test-Path "$un64\EggTest_GOMPlayer") -and -not (Test-Path "$un64\EggTest_Clipdown"))
    Ok 'gom: GOM Player folders gone' (-not (Test-Path $gp) -and -not (Test-Path (Join-Path $sb 'pd\GRETECH\GOMPLAYER')) -and -not (Test-Path (Join-Path $u1 'AppData\Roaming\GRETECH\GOMPlayer')))
    Ok 'gom: GOM Player keys gone, the paid edition''s kept' (-not (Test-Path 'HKCU:\Software\EggTest\U\Software\GRETECH\GOMPlayer') -and -not (Test-Path 'HKCU:\Software\EggTest\LM\SOFTWARE\WOW6432Node\GRETECH\GOMPlayer') -and (Test-Path 'HKCU:\Software\EggTest\LM\SOFTWARE\WOW6432Node\GRETECH\GOMPlayerPlus'))
    Ok 'gom: paid edition and GOM shared parts kept while it is installed' ((Test-Path $gplus) -and (Test-Path (Join-Path $sb 'cf86\GOM & Company\VSUtil.dll')) -and (Test-Path "$un64\EggTest_GOMPlus"))
    Ok 'gom: shortcut into GOM Player gone' (-not (Test-Path (Join-Path $sb 'pub\Desktop\곰플레이어.lnk')))
    Ok 'gom: CLIPDOWN folder, task, service, key, shortcut gone' (-not (Test-Path $cd) -and -not (Get-ScheduledTask -TaskName 'EggTestClipDownScheduler_*' -ErrorAction SilentlyContinue) -and -not (Get-Service EggTestClipdownService -ErrorAction SilentlyContinue) -and -not (Test-Path 'HKCU:\Software\EggTest\U\Software\JS Future') -and -not (Test-Path (Join-Path $u1 'Desktop\CLIPDOWN.lnk')))
    Ok 'gom: the user''s downloaded videos kept' (Test-Path (Join-Path $u1 'Videos\Clipdown\my video.mp4'))
    Ok 'gom: TabService folder, task, key gone' (-not (Test-Path $tab) -and -not (Get-ScheduledTask -TaskName 'EggTestTabServiceScheduler' -ErrorAction SilentlyContinue) -and -not (Test-Path 'HKCU:\Software\EggTest\U\Software\TabService'))
    Ok 'gom: ad links and icons gone' (-not (Test-Path (Join-Path $u1 'Desktop\쿠팡.URL')) -and -not (Test-Path (Join-Path $u1 'Favorites\로켓배송은 쿠팡!.url')) -and -not (Test-Path (Join-Path $sb 'sys32\coupang.ico')) -and -not (Test-Path (Join-Path $sb 'syswow\SSG.ico')))
    Ok 'gom: the user''s own link and other system files kept' ((Test-Path (Join-Path $u1 'Desktop\내 쿠팡.url')) -and (Test-Path (Join-Path $sb 'sys32\shell32.dll')))
    Ok 'gom: Edge bookmarks untouched, reported' (((Get-FileHash $bm).Hash -eq $bmBefore) -and ((Get-Content $lf -Raw -Encoding UTF8) -match 'Edge'))
    # Once the paid edition is gone too, GOM's shared parts and empty vendor folders go with the next GOM removal.
    Remove-Item "$un64\EggTest_GOMPlus" -Recurse -Force
    New-Item -Path "$un64\EggTest_GOMPlayer" -Force | Out-Null
    New-Item -ItemType Directory -Force -Path $gp | Out-Null
    [IO.File]::WriteAllText((Join-Path $gp 'Uninstall.cmd'), "@echo off`r`nreg delete `"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EggTest_GOMPlayer`" /f >nul`r`n", [Text.Encoding]::ASCII)
    Set-ItemProperty "$un64\EggTest_GOMPlayer" -Name DisplayName -Value '곰플레이어'
    Set-ItemProperty "$un64\EggTest_GOMPlayer" -Name Publisher -Value 'GOM & Company'
    Set-ItemProperty "$un64\EggTest_GOMPlayer" -Name UninstallString -Value ('"{0}"' -f (Join-Path $gp 'Uninstall.cmd'))
    Remove-Item -LiteralPath $gplus -Recurse -Force
    Remove-Item 'HKCU:\Software\EggTest\LM\SOFTWARE\WOW6432Node\GRETECH\GOMPlayerPlus' -Recurse -Force
    [IO.File]::WriteAllLines($selF, @('K:Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EggTest_GOMPlayer'), (New-Object Text.UTF8Encoding $false))
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode Remove -Yes -NoElevate -SelectFile $selF -LogDir $logs -LogFile $lf | Out-Null
    Ok 'gom: last GOM program gone, shared parts and empty vendor folders and keys too' (($LASTEXITCODE -eq 0) -and -not (Test-Path (Join-Path $sb 'cf86\GOM & Company')) -and -not (Test-Path (Join-Path $sb 'pf86\GOM')) -and -not (Test-Path (Join-Path $sb 'pd\GRETECH')) -and -not (Test-Path 'HKCU:\Software\EggTest\LM\SOFTWARE\WOW6432Node\GRETECH'))
    Remove-Item "$un64\EggTest_ClipdownFake" -Recurse -Force

    # Picked ALYac: its uninstaller window is only opened; the user finishes it, the tool does not wait.
    $avDir = Join-Path $work 'avun'
    New-Item -ItemType Directory -Force -Path $avDir | Out-Null
    $avMarker = Join-Path $avDir 'started.txt'
    $avEnded = Join-Path $avDir 'ended.txt'
    $avCmd = Join-Path $avDir 'unins.cmd'
    [IO.File]::WriteAllText($avCmd, "@echo off`r`necho started> `"$avMarker`"`r`nping -n 180 127.0.0.1 >nul`r`necho ended> `"$avEnded`"`r`n", [Text.Encoding]::ASCII)
    New-Item -Path "$un64\EggTest_ALYac" -Force | Out-Null
    Set-ItemProperty "$un64\EggTest_ALYac" -Name DisplayName -Value '알약'
    Set-ItemProperty "$un64\EggTest_ALYac" -Name Publisher -Value 'ESTsecurity Corp.'
    Set-ItemProperty "$un64\EggTest_ALYac" -Name UninstallString -Value ('"{0}"' -f $avCmd)
    $avKey = 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EggTest_ALYac'
    [IO.File]::WriteAllLines($selF, @("K:$avKey"), (New-Object Text.UTF8Encoding $false))
    $sw = [Diagnostics.Stopwatch]::StartNew()
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode Remove -Yes -NoElevate -SelectFile $selF -LogDir $logs -LogFile $lf | Out-Null
    $avExit = $LASTEXITCODE; $sw.Stop(); $avDone = Test-Path $avEnded
    for ($w = 0; $w -lt 10 -and -not (Test-Path $avMarker); $w++) { Start-Sleep -Seconds 1 }
    Ok 'ALYac: uninstaller started' (Test-Path $avMarker)
    # Its window (180 s here) is still open when the tool returns; a time limit alone fails on a slow PC.
    Ok ('ALYac: tool did not wait for its window ({0} s)' -f [int]$sw.Elapsed.TotalSeconds) (-not $avDone)
    Ok 'ALYac: exit 0, left to the user' ($avExit -eq 0)
    Ok 'ALYac: entry untouched by the tool' (Test-Path "$un64\EggTest_ALYac")
    $lt = Get-Content $lf -Raw -Encoding UTF8
    Ok 'ALYac: log tells the user to finish it' ($lt -match '제거 창을 열었습니다')
    # Its uninstaller cannot start: exit 1, and the log says so.
    Set-ItemProperty "$un64\EggTest_ALYac" -Name UninstallString -Value ('"{0}"' -f (Join-Path $avDir 'gone.exe'))
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode Remove -Yes -NoElevate -SelectFile $selF -LogDir $logs -LogFile $lf | Out-Null
    Ok 'ALYac: failed start exits 1' ($LASTEXITCODE -eq 1)
    $lt = Get-Content $lf -Raw -Encoding UTF8
    Ok 'ALYac: failed start is logged' ($lt -match '제거 창을 열지 못했습니다')
    Ok 'ALYac: entry still untouched' (Test-Path "$un64\EggTest_ALYac")
    # Alternatives by catalog key only; Edge (part of Windows) needs no download.
    [IO.File]::WriteAllLines($selF, @('A:Evil', 'A:Edge'), (New-Object Text.UTF8Encoding $false))
    & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode Remove -Yes -NoElevate -SelectFile $selF -LogDir $logs -LogFile $lf | Out-Null
    Ok 'alt: Edge only exits 0' ($LASTEXITCODE -eq 0)
    $lt = Get-Content $lf -Raw -Encoding UTF8
    Ok 'alt: unknown key ignored' ($lt -match '알 수 없는 추천 프로그램 이름: Evil')
    Ok 'alt: Edge step ran' ($lt -match 'PDF 보기')
    Ok 'report: Edge result' ($lt -match '(?s)\[4\] [^\r]*\r\n처리 1 \([^\r]*\r\n  Microsoft Edge[^:\r]*: .*(PDF|Edge|연결)')
    Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" | Where-Object { $_.CommandLine -like '*avun*' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Remove-Item "$un64\EggTest_ALYac" -Recurse -Force

    # The GUI (build.bat), when built: its self-test hooks drive the same path as the window.
    $exe = Join-Path $root 'dist\EggCleaner.exe'
    if (Test-Path $exe) {
        New-Item -ItemType Directory -Force -Path (Join-Path $est 'ALSong') | Out-Null
        Set-Content -Path (Join-Path $est 'ALSong\ALSong.exe') -Value 'dummy'
        $f3 = Join-Path $sb 'pf\Other\ALFake3'
        New-Item -ItemType Directory -Force -Path $f3 | Out-Null
        [IO.File]::WriteAllText((Join-Path $f3 'u.cmd'), "@echo off`r`nreg delete `"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\EggTest_ALFake3`" /f >nul`r`n", [Text.Encoding]::ASCII)
        New-Item -Path "$un64\EggTest_ALFake3" -Force | Out-Null
        Set-ItemProperty "$un64\EggTest_ALFake3" -Name DisplayName -Value '알리미 도우미'
        Set-ItemProperty "$un64\EggTest_ALFake3" -Name Publisher -Value 'Other Corp'
        Set-ItemProperty "$un64\EggTest_ALFake3" -Name UninstallString -Value ('"{0}"' -f (Join-Path $f3 'u.cmd'))
        $tmpBefore = @(Get-ChildItem $env:TEMP -Filter 'eggcleaner_*' -Directory -EA SilentlyContinue).Count
        $o1 = Join-Path $work 'gui1.txt'
        $p = Start-Process -FilePath $exe -ArgumentList @('--selftest', ('"{0}"' -f $o1)) -Wait -PassThru
        $r1 = @(Get-Content $o1 -Encoding UTF8)
        Ok 'gui selftest exit 0' ($p.ExitCode -eq 0)
        Ok 'gui: no exception in window callbacks' (-not (Test-Path ($o1 + '.exc')))
        if (Test-Path ($o1 + '.exc')) { Get-Content ($o1 + '.exc') -Encoding UTF8 | Select-Object -First 3 | ForEach-Object { Write-Host "  gui exc: $_" } }
        Ok 'gui: rows were dumped' (@($r1 | Where-Object { $_ -like 'row|*' }).Count -ge 2)
        if ($env:EGG_TEST_DEBUG) { $r1 | Where-Object { $_ -like 'row|*' } | ForEach-Object { Write-Host "gui-dbg $_" } }
        Ok 'gui: leftover-only ALSong row, checked, free note' (@($r1 | Where-Object { $_ -like 'row|이스트소프트 남은 파일|알송 (남은 파일 *개)|checked|checkable|P:ALSong|학교·기관 무료||남은 파일|무료' }).Count -eq 1)
        Ok 'gui: select-all notice names ALSong' (@($r1 | Where-Object { $_ -like 'notice-all-on|전체 선택했습니다*알송*' }).Count -eq 1)
        Ok 'gui: clear-all notice too' (@($r1 | Where-Object { $_ -like 'notice-all-off|전체 해제했습니다*알송*' }).Count -eq 1)
        $exeDir = Split-Path -Parent $exe
        $fd = @($r1 | Where-Object { $_ -like 'find|*' })
        Ok 'gui search: every step announced, in order' (@($fd | Where-Object { $_ -match '^find\|@@SCAN\|(\d+)\|13\|' } | ForEach-Object { [int]$Matches[1] }) -join ',' -eq '1,2,3,4,5,6,7,8,9,10,11,12,13')
        Ok 'gui search: says what it looks for' (@($fd | Where-Object { $_ -match '찾는 중 \(1/13\): 설치된 프로그램' }).Count -eq 1 -and @($fd | Where-Object { $_ -match '찾는 중 \(13/13\): 추천' }).Count -eq 1)
        Ok 'gui search: found folder named' (@($fd | Where-Object { $_ -match '-> \d+개 찾음: .*알송' }).Count -ge 1)
        Ok 'gui search: not found said' (@($fd | Where-Object { $_ -match '\[없음\] 알집$' }).Count -eq 1)
        Ok 'gui search: found said, after the ones not found' (@($fd | Where-Object { $_ -match '\[찾음\] 이름이 AL.*알리미 도우미' }).Count -eq 1 -and $fd[-2] -match '\[찾음\]' -and $fd[-1] -match '검색을 마쳤습니다')
        # English search lines, without the PC's own names; and nothing extra unless asked.
        $je = Join-Path $work 'find.json'
        $fe = @(& powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode List -JsonOut $je -ShowFind -Lang en)
        Ok 'search en: steps in English' (@($fe | Where-Object { $_ -match '^@@SCAN' -and $_ -match '[가-힣]' }).Count -eq 0 -and @($fe | Where-Object { $_ -match '\[none\] ' }).Count -gt 20)
        $fq = @(& powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode List -JsonOut $je)
        Ok 'search: silent without -ShowFind' (@($fq | Where-Object { $_ -match '@@' }).Count -eq 0)
        $lb = @($r1 | Where-Object { $_ -like 'logbox|*' })
        Ok ('gui: log box wraps, follows, stays while reading ({0})' -f ($lb -join '')) ($lb.Count -eq 1 -and $lb[0] -eq 'logbox|wrap,follow,stay,sel,again,narrow,low')
        Ok 'gui: its own icon, 16 px included' (@($r1 | Where-Object { $_ -eq 'icon|16|False' }).Count -eq 1)
        Add-Type -AssemblyName System.Drawing
        $bi = [Drawing.Icon]::ExtractAssociatedIcon($exe).ToBitmap(); $px = $bi.GetPixel(3, [int]($bi.Height / 2))
        Ok 'gui: the exe carries the icon (teal edge)' ($px.B -gt $px.R + 60 -and $px.G -gt $px.R + 60)
        Ok 'gui: logs go beside the exe' (@($r1 | Where-Object { $_ -eq ('logdir|' + $exeDir) }).Count -eq 1)
        Ok 'gui: a scan leaves no file beside the exe' (@(Get-ChildItem $exeDir -Filter 'eggcleaner*').Count -eq 0 -or @(Get-ChildItem $exeDir -Filter 'eggcleaner*' | Where-Object { $_.Name -ne 'EggCleaner.exe' }).Count -eq 0)
        Ok 'gui: VirtualBox Extension Pack row, locked, by hand' (@($r1 | Where-Object { $_ -like 'row|Oracle|Oracle VirtualBox Extension Pack|-|locked|K:ExtPack:*|라이선스 필요' }).Count -eq 1)
        Ok 'gui: VirtualBox Extension Pack tip says how to remove' (@($r1 | Where-Object { $_ -like 'tip|Oracle VirtualBox Extension Pack|*직접: 이 도구로는 지우지 않습니다*VBoxManage extpack uninstall*' }).Count -eq 1)
        Ok 'gui: Korean suspect row, unchecked' (@($r1 | Where-Object { $_ -like 'row|의심*|알리미 도우미|-|checkable|K:*EggTest_ALFake3||2*|설치됨|-' }).Count -eq 1)
        $o2 = Join-Path $work 'gui2.txt'
        $p = Start-Process -FilePath $exe -ArgumentList @('--selftest-remove', ('"{0}"' -f $o2)) -Wait -PassThru
        $r2 = @(Get-Content $o2 -Encoding UTF8)
        Ok 'gui remove: no exception' (-not (Test-Path ($o2 + '.exc')))
        Ok 'gui remove exit 0' (@($r2 | Where-Object { $_ -eq 'remove-exit|0' }).Count -eq 1)
        Ok 'gui removed checked ALSong' (-not (Test-Path (Join-Path $est 'ALSong')))
        Ok 'gui kept unchecked suspect' (Test-Path "$un64\EggTest_ALFake3")
        $afterIdx = [array]::IndexOf($r2, 'after')
        Ok 'gui list refreshed without ALSong' ($afterIdx -gt 0 -and @($r2[$afterIdx..($r2.Count - 1)] | Where-Object { $_ -like '*P:ALSong' }).Count -eq 0)
        $guiLogs = @(Get-ChildItem $exeDir -Filter 'eggcleaner-*.log')
        Ok 'gui: one log after Save log, named by date, time and IP end' ($guiLogs.Count -eq 1 -and $guiLogs[0].Name -match '^eggcleaner-\d{6}-\d{6}-\d{3}\.log$')
        $guiLog = $guiLogs[0].FullName
        Ok 'gui: a removal alone saves no log' (@($r2 | Where-Object { $_ -eq 'unsaved|' }).Count -eq 1)
        Ok 'gui: Save log reports its path' (@($r2 | Where-Object { $_ -eq ('saved|' + $guiLog) }).Count -eq 1)
        Ok 'gui: the window knows its log' (@($r2 | Where-Object { $_ -eq ('logfile|' + $guiLog) }).Count -eq 1)
        Ok 'gui: log marker line not shown' (@($r2 | Where-Object { $_ -match '@@(LOGFILE|REC)' }).Count -eq 0)
        $gl = Get-Content $guiLog -Raw -Encoding UTF8
        Ok 'gui log has the PC name and all parts' ($gl.Contains('컴퓨터 이름: ' + $env:COMPUTERNAME) -and $gl -match '\[3\] 처리 결과\r\n처리 1 \([^\r]*\r\n전체 결과: 완료' -and $gl -match '(?s)\[5\] 저장할 때.*\[6\] 처리 과정.*2\) 프로그램 삭제')
        Ok 'gui log: version and purpose' ($gl -match '==== eggcleaner \d+\.\d+\.\d+ 처리 기록 ====' -and $gl.Contains('담당자 요청 시 제출'))
        Ok 'gui: Save log tooltip lists the contents and the purpose' (@($r1 | Where-Object { $_ -like 'ko-back|*로그 저장*담기는 정보*MAC 주소*담당자의 요청이 있을 때 제출*' }).Count -eq 1)
        # Saved without any removal: the same parts, and it says nothing was done.
        $rd = Join-Path $work 'rep'
        $ro = @(& powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode Report -LogDir $rd)
        Ok 'report mode exit 0, names its file' ($LASTEXITCODE -eq 0 -and @($ro | Where-Object { $_ -like '@@LOGFILE|*.log' }).Count -eq 1)
        $rt = Get-Content (@(Get-ChildItem $rd -Filter 'eggcleaner-*.log')[0].FullName) -Raw -Encoding UTF8
        Ok 'report mode: nothing done, all parts' ($rt -match '(?s)\[1\].*\[2\].*저장할 때\(.*\[3\].*처리한 것 없음.*\[4\].*\[5\].*\[6\].*기록 끝')
        $bad = Join-Path $work 'notadir'; Set-Content $bad 'x'
        & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tool -Mode Report -LogDir (Join-Path $bad 'x') | Out-Null
        Ok 'report mode: a failed save exits 1' ($LASTEXITCODE -eq 1)
        Ok 'gui log name ends with the IP' ($gl -match '(?m)^IP: \d+\.\d+\.\d+\.(\d+)' -and $guiLog.EndsWith(('-{0:000}.log' -f [int]$Matches[1])))
        Ok 'gui writes no logs folder' (-not (Test-Path (Join-Path (Split-Path -Parent $exe) 'logs')))
        Remove-Item $guiLog -Force
        Ok 'gui cleaned its temp folder' (@(Get-ChildItem $env:TEMP -Filter 'eggcleaner_*' -Directory -EA SilentlyContinue).Count -eq $tmpBefore)
        # Rows from a given list: shared parts alone get a row; an ESTsecurity program is open-only.
        $jx = Join-Path $work 'gui3.json'
        $o3 = Join-Path $work 'gui3.txt'
        $items = @(
            [pscustomobject]@{ Id = 1; Kind = 'Folder'; Product = 'ALToolsShared'; ProductLabel = ''; Class = 'Target'; Name = 'Common'; Version = ''; Publisher = ''; Location = 'C:\x'; KeyPath = ''; CanUninstall = $false; FreeForBusiness = $false; Antivirus = $false; OpenOnly = $false; SharedFree = $true; InstitutionUse = 'Tool'; InstallDate = ''; InstallDateFrom = ''; State = '' }
            [pscustomobject]@{ Id = 2; Kind = 'Program'; Product = ''; ProductLabel = ''; Class = 'Protected'; Name = '이스트시큐리티 도구'; Version = '1'; Publisher = 'ESTsecurity Corp.'; Location = ''; KeyPath = 'HKLM:\x'; CanUninstall = $true; FreeForBusiness = $false; Antivirus = $false; OpenOnly = $true; SharedFree = $false; InstitutionUse = ''; InstallDate = ''; InstallDateFrom = ''; State = 'Installed' }
            [pscustomobject]@{ Id = 4; Kind = 'Alternative'; Product = 'ALZip'; ProductLabel = ''; Class = 'Alternative'; Name = '반디집'; Version = ''; Publisher = ''; Location = 'https://www.bandisoft.com/bandizip/'; KeyPath = 'Bandizip'; CanUninstall = $false; FreeForBusiness = $true; Antivirus = $false; OpenOnly = $false; SharedFree = $false; InstitutionUse = 'Free'; InstallDate = ''; InstallDateFrom = ''; State = ''; Purpose = '압축'; Note = ''; SizeMB = 8; Host = 'www.bandisoft.com' }
            [pscustomobject]@{ Id = 8; Kind = 'Alternative'; Product = 'ALSong'; ProductLabel = ''; Class = 'Alternative'; Name = 'AIMP'; Version = ''; Publisher = ''; Location = 'https://www.aimp.ru/'; KeyPath = 'AIMPold'; CanUninstall = $false; FreeForBusiness = $true; Antivirus = $false; OpenOnly = $false; SharedFree = $false; InstitutionUse = 'Free'; InstallDate = ''; InstallDateFrom = ''; State = 'Installed'; InstalledVersion = '5.30'; Purpose = '음악 재생(설치됨)'; Note = ''; SizeMB = 21; Host = 'www.aimp.ru' }
            [pscustomobject]@{ Id = 5; Kind = 'Alternative'; Product = 'ALZip'; ProductLabel = ''; Class = 'Alternative'; Name = '7-Zip'; Version = ''; Publisher = ''; Location = 'https://www.7-zip.org/'; KeyPath = 'SevenZip'; CanUninstall = $false; FreeForBusiness = $true; Antivirus = $false; OpenOnly = $false; SharedFree = $false; InstitutionUse = 'Free'; InstallDate = ''; InstallDateFrom = ''; State = ''; Purpose = '압축'; Note = ''; SizeMB = 2; Host = 'www.7-zip.org' }
            [pscustomobject]@{ Id = 6; Kind = 'Alternative'; Product = 'ALSong'; ProductLabel = ''; Class = 'Alternative'; Name = 'AIMP'; Version = ''; Publisher = ''; Location = 'https://www.aimp.ru/'; KeyPath = 'AIMP'; CanUninstall = $false; FreeForBusiness = $true; Antivirus = $false; OpenOnly = $false; SharedFree = $false; InstitutionUse = 'Free'; InstallDate = ''; InstallDateFrom = ''; State = ''; Purpose = '음악 재생'; Note = ''; SizeMB = 21; Host = 'www.aimp.ru' }
            [pscustomobject]@{ Id = 7; Kind = 'Alternative'; Product = 'ALPDF'; ProductLabel = ''; Class = 'Alternative'; Name = 'Microsoft Edge'; Version = ''; Publisher = ''; Location = 'https://www.microsoft.com/edge'; KeyPath = 'Edge'; CanUninstall = $false; FreeForBusiness = $true; Antivirus = $false; OpenOnly = $false; SharedFree = $false; InstitutionUse = 'Free'; InstallDate = ''; InstallDateFrom = ''; State = 'Installed'; Purpose = 'PDF 보기'; Note = ''; SizeMB = 0; Host = '' }
            [pscustomobject]@{ Id = 9; Kind = 'Program'; Product = 'IrfanView'; ProductLabel = 'IrfanView'; Class = 'Extra'; Name = 'IrfanView 4.70'; Version = '4.70'; Publisher = 'Irfan Skiljan'; Location = ''; KeyPath = 'HKLM:\z'; CanUninstall = $true; FreeForBusiness = $false; Antivirus = $false; OpenOnly = $false; SharedFree = $false; InstitutionUse = 'Free'; InstallDate = ''; InstallDateFrom = ''; State = 'Installed'; Note = ''; Vendor = 'Irfan Skiljan'; Source = 'https://www.irfanview.com/main_what_is_engl.htm'; UseCompany = 'Licensed'; UseGovernment = 'Check'; UseSchool = 'Free'; AdviceCompany = '삭제를 권장합니다. 회사에서는 라이선스 없이 쓸 수 없습니다.'; AdviceGovernment = '공공기관의 사용 조건은 확인하지 못했습니다.'; AdviceSchool = '학교에서도 무료로 쓸 수 있습니다.' }
            [pscustomobject]@{ Id = 11; Kind = 'Program'; Product = 'AutoCAD'; ProductLabel = 'AutoCAD'; Class = 'Extra'; Name = 'Autodesk AutoCAD 2025'; Version = '25.0'; Publisher = 'Autodesk, Inc.'; Location = ''; KeyPath = 'HKLM:\w'; CanUninstall = $true; FreeForBusiness = $false; Antivirus = $false; OpenOnly = $false; SharedFree = $false; InstitutionUse = 'Paid'; InstallDate = ''; InstallDateFrom = ''; State = 'Installed'; Note = ''; Vendor = 'Autodesk'; Source = 'vendor'; UseCompany = 'Paid'; UseGovernment = 'Paid'; UseSchool = 'Paid'; AdviceCompany = '유료 프로그램입니다. 기관이 정식 라이선스를 갖고 있는지 확인하세요.'; AdviceGovernment = '유료 프로그램입니다. 기관이 정식 라이선스를 갖고 있는지 확인하세요.'; AdviceSchool = '유료 프로그램입니다. 기관이 정식 라이선스를 갖고 있는지 확인하세요.' }
            [pscustomobject]@{ Id = 10; Kind = 'Alternative'; Product = ''; ProductLabel = ''; Class = 'Alternative'; Name = 'Paint.NET'; Version = ''; Publisher = ''; Location = 'https://www.getpaint.net/'; KeyPath = 'PaintNET'; CanUninstall = $false; FreeForBusiness = $true; Antivirus = $false; OpenOnly = $false; SharedFree = $false; InstitutionUse = 'Free'; InstallDate = ''; InstallDateFrom = ''; State = ''; Purpose = '그림 편집'; Note = ''; SizeMB = 90; Host = 'github.com' }
            [pscustomobject]@{ Id = 3; Kind = 'Program'; Product = 'ALMind'; ProductLabel = '알마인드'; Class = 'Target'; Name = '알마인드'; Version = '1'; Publisher = 'ESTsoft Corp.'; Location = ''; KeyPath = 'HKLM:\y'; CanUninstall = $true; FreeForBusiness = $false; Antivirus = $false; OpenOnly = $false; SharedFree = $true; InstitutionUse = 'Remove'; InstallDate = ''; InstallDateFrom = ''; State = 'Installed' }
        )
        # The English fields the backend adds to every row (the window's English mode reads them).
        foreach ($it in $items) {
            if ($it.Kind -eq 'Alternative') {
                $alt = @(Get-EbAlternatives | Where-Object { $_.Key -eq ($it.KeyPath -replace 'old$', '') })[0]
                $pe = Get-EbText $alt 'Purpose' 'en' 'A:'; if ($it.KeyPath -eq 'AIMPold') { $pe = 'Music player (installed)' }
                $it | Add-Member NameEn (Get-EbText $alt 'Label' 'en' 'A:'); $it | Add-Member PurposeEn $pe; $it | Add-Member NoteEn (Get-EbText $alt 'Note' 'en' 'A:')
            }
            if ($it.Class -eq 'Extra') {
                $x = @(Get-EbExtras | Where-Object { $_.Key -eq $it.Product })[0]
                $it | Add-Member VendorEn (Get-EbText $x 'Vendor' 'en')
                $it | Add-Member AdviceCompanyEn (Get-EbAdvice $x 'Company' 'en'); $it | Add-Member AdviceGovernmentEn (Get-EbAdvice $x 'Government' 'en')
                $it | Add-Member AdviceSchoolEn (Get-EbAdvice $x 'School' 'en')
            }
            if ($it.Product -eq 'ALMind') { $it | Add-Member ProductLabelEn 'ALMind' }
        }
        [IO.File]::WriteAllText($jx, (ConvertTo-Json -InputObject $items -Depth 3), (New-Object Text.UTF8Encoding $false))
        $p = Start-Process -FilePath $exe -ArgumentList @('--selftest-json', ('"{0}"' -f $jx), ('"{0}"' -f $o3)) -Wait -PassThru
        $r3 = @(Get-Content $o3 -Encoding UTF8)
        if ($env:EGG_TEST_DEBUG) { $r3 | ForEach-Object { Write-Host "gui3-dbg $_" } }
        Ok 'gui json: exit 0, no exception' ($p.ExitCode -eq 0 -and -not (Test-Path ($o3 + '.exc')))
        if (Test-Path ($o3 + '.exc')) { Get-Content ($o3 + '.exc') -Encoding UTF8 | Select-Object -First 3 | ForEach-Object { Write-Host "  gui exc: $_" } }
        Ok 'gui json: shared parts row, checked' (@($r3 | Where-Object { $_ -like 'row|이스트소프트 남은 파일|알툴즈 공용 부분 (남은 파일 1개)|checked|checkable|P:ALToolsShared|*' }).Count -eq 1)
        Ok 'gui json: open-only confirm' (@($r3 | Where-Object { $_ -like 'confirm|*제거 창만 열어*직접 마치세요*' -and $_ -notlike '*Defender*' }).Count -eq 1)
        Ok 'gui: status line fits on one line when wide' (@($r3 | Where-Object { $_ -like 'status-wide|fits|*' }).Count -eq 1)
        Ok 'gui: status line wraps, not cut, when narrow' (@($r3 | Where-Object { $_ -like 'status-narrow|fits|*' }).Count -eq 1)
        Ok 'gui json: removal-target tooltip' (@($r3 | Where-Object { $_ -like 'tip|알마인드|*기관 사용: *다른 알툴즈처럼 지웁니다*' }).Count -eq 1)
        Ok 'gui json: alternatives grouped under 알집 대신' (@($r3 | Where-Object { $_ -like 'alt|알집 대신|반디집|압축|-|checkable|A:Bandizip|*' }).Count -eq 1)
        Ok 'gui json: installed alternative locked' (@($r3 | Where-Object { $_ -like 'alt|알PDF 대신|Microsoft Edge|PDF 보기|-|locked|A:Edge|설치됨|*' }).Count -eq 1)
        Ok 'gui json: version compare (older, same, newer, not a version)' (@($r3 | Where-Object { $_ -eq 'ver|-1|0|1|-2' }).Count -eq 1)
        Ok 'gui json: installed alternative can be picked to update' (@($r3 | Where-Object { $_ -like 'alt|알송 대신|AIMP|음악 재생(설치됨)|-|checkable|A:AIMPold|설치됨 5.30|*' }).Count -eq 1)
        Ok 'gui json: one pick per purpose' (@($r3 | Where-Object { $_ -eq 'altpick|A:SevenZip,A:AIMP' }).Count -eq 1)
        Ok 'gui json: confirm lists downloads and hosts' (@($r3 | Where-Object { $_ -like 'confirm-alt|*추천 프로그램 2개*7-Zip (압축): www.7-zip.org*[중단]*' }).Count -eq 1)
        Ok 'gui json: ALMind use reads 삭제 대상' (@($r3 | Where-Object { $_ -like 'row|이스트소프트|알마인드|checked|*|삭제 대상' }).Count -eq 1)
        Ok 'gui json: audience school, IrfanView free' (@($r3 | Where-Object { $_ -like 'aud|2|IrfanView 4.70|무료|학교에서도 무료*|-|Irfan Skiljan' }).Count -eq 1)
        Ok 'gui json: audience company, IrfanView licence' (@($r3 | Where-Object { $_ -like 'aud|0|IrfanView 4.70|라이선스 필요|삭제를 권장합니다. 회사에서는*|-|Irfan Skiljan' }).Count -eq 1)
        Ok 'gui json: audience government, IrfanView unknown' (@($r3 | Where-Object { $_ -like 'aud|1|IrfanView 4.70|확인 필요|공공기관의 사용 조건은 확인하지 못했습니다*' }).Count -eq 1)
        Ok 'gui json: window starts on 회사 (IrfanView needs a licence)' (@($r3 | Where-Object { $_ -like 'row|Irfan Skiljan|IrfanView 4.70|-|checkable|*|라이선스 필요' }).Count -eq 1)
        Ok 'gui json: review rows never checked by default' (@($r3 | Where-Object { $_ -like 'aud|*|checked|*' }).Count -eq 0)
        Ok 'gui json: tip names the source' (@($r3 | Where-Object { $_ -like 'tip|IrfanView 4.70|*근거: https://www.irfanview.com/*' }).Count -eq 1)
        Ok 'gui json: own recommendations grouped' (@($r3 | Where-Object { $_ -like 'alt|그 밖의 추천 (기관에서도 무료)|Paint.NET|그림 편집|-|checkable|A:PaintNET|*' }).Count -eq 1)
        # English mode (KO / EN switch): nothing the tool writes is Korean; Korean comes back on KO.
        $hangul = '[\uAC00-\uD7A3]'
        foreach ($pair in @(@('json', $r3), @('scan', $r1))) {
            $enLines = @($pair[1] | Where-Object { $_ -like 'en-*' })
            Ok ('gui ' + $pair[0] + ': English lines dumped') ($enLines.Count -ge 5)
            $ko = @($enLines | Where-Object { $_ -match $hangul })
            if ($ko.Count -gt 0) { $ko | Select-Object -First 5 | ForEach-Object { Write-Host "  korean in English mode: $_" } }
            Ok ('gui ' + $pair[0] + ': English mode has no Korean') ($ko.Count -eq 0)
            Ok ('gui ' + $pair[0] + ': Korean again after KO') (@($pair[1] | Where-Object { $_ -like 'ko-back|알닦이 (eggcleaner)|전체 선택|제거|*' }).Count -eq 1)
        }
        Ok 'gui json en: title and buttons' (@($r3 | Where-Object { $_ -like 'en-ui|eggcleaner|Select all|Remove|Stop|Scan again|Used at|*' }).Count -eq 1)
        Ok 'gui json en: status line' (@($r3 | Where-Object { $_ -like 'en-ui|*|* found, * selected. Pick, then press `[Remove`].|*' }).Count -eq 1)
        Ok 'gui json en: IrfanView company advice' (@($r3 | Where-Object { $_ -like 'en-row|<name>|<name>|*|Licence needed|Uninstaller|Removal is recommended. A company may not use it without a licence.*' }).Count -eq 1)
        Ok 'gui json en: IrfanView school free' (@($r3 | Where-Object { $_ -like 'en-aud|2|<name>|Free|Free to use at a school as well.*|<name>' }).Count -eq 1)
        Ok 'gui json en: group header' (@($r3 | Where-Object { $_ -like 'en-alt|Instead of ALZip|Bandizip|Archives|Free||*' }).Count -eq 1)
        Ok 'gui json en: own recommendations' (@($r3 | Where-Object { $_ -like 'en-alt|More recommendations (free at organisations too)|Paint.NET|Image editing|*' }).Count -eq 1)
        Ok 'gui json en: ESTsoft row' (@($r3 | Where-Object { $_ -like 'en-row|ESTsoft|<name>|*|To remove|Auto|*' }).Count -eq 1)
        Ok 'gui json en: shared parts row' (@($r3 | Where-Object { $_ -like 'en-row|ESTsoft leftovers|ALTools shared parts (1 leftovers)|Leftovers|Installer tool|Auto|*' }).Count -eq 1)
        Ok 'gui json en: confirm' (@($r3 | Where-Object { $_ -like 'en-confirm|*selected items will be removed*Continue?' }).Count -eq 1)
        Ok 'gui scan en: leftover ALSong row' (@($r1 | Where-Object { $_ -like 'en-row|ESTsoft leftovers|ALSong (* leftovers)|Leftovers|Free|Auto||Free at schools and organisations|checked' }).Count -eq 1)
        Ok 'gui json: select all checks review rows' (@($r3 | Where-Object { $_ -like 'all|IrfanView 4.70|*|checked' }).Count -eq 1)
        Ok 'gui json: select all leaves paid software out' (@($r3 | Where-Object { $_ -like 'all|Autodesk AutoCAD 2025|유료 (확인)|-' }).Count -eq 1)
        Ok 'gui json: select all keeps a paid pick made by hand' (@($r3 | Where-Object { $_ -like 'all2|Autodesk AutoCAD 2025|*|checked' }).Count -eq 1)
        Ok 'gui json: select all still adds the others' (@($r3 | Where-Object { $_ -like 'all2|IrfanView 4.70|*|checked' }).Count -eq 1)
        Ok 'gui json en: paid advice' (@($r3 | Where-Object { $_ -like 'en-row|Autodesk|<name>|*|Paid (check)|Uninstaller|A paid program. Check that the organisation holds a proper licence.*' }).Count -eq 1)
        $exeLogs = Join-Path (Split-Path -Parent $exe) 'logs'
        if (Test-Path $exeLogs) { Remove-Item $exeLogs -Recurse -Force }
    } else {
        Write-Host 'skip gui tests: dist\EggCleaner.exe not built'
    }
}
finally {
    Cleanup
}
Write-Host ("{0} passed, {1} failed" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
exit 0
