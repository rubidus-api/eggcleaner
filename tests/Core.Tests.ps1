# Unit tests for src/EggCleaner.Core.ps1 (no Pester needed).
# Run: powershell -NoProfile -ExecutionPolicy Bypass -File tests\Core.Tests.ps1
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\EggCleaner.Core.ps1')
$script:fail = 0; $script:pass = 0
function Eq($name, $actual, $expected) {
    if ("$actual" -ceq "$expected") { $script:pass++ }
    else { $script:fail++; Write-Host "FAIL $name : got [$actual] want [$expected]" -ForegroundColor Red }
}

# Every product name as written in an inventory sheet resolves to the right product.
$inv = @{
    '알드라이브' = 'ALDrive'; '알매니저' = 'ALManager'; '알송' = 'ALSong'; '알씨' = 'ALSee'
    '알집' = 'ALZip'; '알캡처' = 'ALCapture'; '알키퍼' = 'ALKeeper'; '알툴즈업데이트' = 'ALToolsUpdate'
    '알PDF' = 'ALPDF'; 'AL PDF 대화' = 'ALPDFChat'; 'AL PDF 요약' = 'ALPDFSummary'
    'ALSEE' = 'ALSee'; 'ALZIP' = 'ALZip'
}
foreach ($k in $inv.Keys) { Eq "inventory $k" (Resolve-EbProductName $k) $inv[$k] }

# Typical DisplayName variants.
Eq 'alzip ver'   (Resolve-EbProductName '알집 12.37') 'ALZip'
Eq 'alpdf eng'   (Resolve-EbProductName 'ALPDF') 'ALPDF'
Eq 'alcap typo'  (Resolve-EbProductName '알캡쳐') 'ALCapture'
Eq 'update eng'  (Resolve-EbProductName 'ALTools Update') 'ALToolsUpdate'
Eq 'altools'     (Resolve-EbProductName '알툴즈') 'ALTools'
Eq 'alyac'       (Resolve-EbProductName '알약') ''
Eq 'alyac eng'   (Resolve-EbProductName 'ALYac') ''
Eq 'other'       (Resolve-EbProductName '한컴오피스') ''
Eq 'alarm word'  (Resolve-EbProductName 'Alarm Clock') ''

# Folder names seen on a real ALTools install.
Eq 'dir manager'  (Resolve-EbProductName 'ALToolsManager') 'ALManager'
Eq 'dir update'   (Resolve-EbProductName 'ALUpdate') 'ALToolsUpdate'
Eq 'disp update'  (Resolve-EbProductName '알툴즈 업데이트') 'ALToolsUpdate'
Eq 'dir zippf'    (Resolve-EbProductName 'ALZipPF') 'ALZip'
Eq 'dir common'   (Resolve-EbProductName 'Common') 'ALToolsShared'
Eq 'dir alauth'   (Resolve-EbProductName 'ALAuth') 'ALToolsShared'
foreach ($n in @('ALNotify', 'ALBanner', 'ALAd2', 'Aplus', 'Popats', 'turkey')) { Eq "dir $n" (Resolve-EbProductName $n) 'ALToolsShared' }
Eq 'not common2'  (Resolve-EbProductName 'CommonFiles') ''

# Licence and antivirus facts for the window's notices.
Eq 'free capture' (Test-EbFreeForBusiness 'ALCapture') 'True'
Eq 'free song'    (Test-EbFreeForBusiness 'ALSong') 'True'
Eq 'paid zip'     (Test-EbFreeForBusiness 'ALZip') 'False'
Eq 'av alyac'     (Test-EbAntivirusName '알약') 'True'
Eq 'av alyac en'  (Test-EbAntivirusName 'ALYac 4.0') 'True'
Eq 'av not zip'   (Test-EbAntivirusName '알집') 'False'

Eq 'use zip'      (Get-EbInstitutionUse 'ALZip') 'Licensed'
Eq 'use see'      (Get-EbInstitutionUse 'ALSee') 'Licensed'
Eq 'use pdf'      (Get-EbInstitutionUse 'ALPDF') 'Licensed'
Eq 'use drive'    (Get-EbInstitutionUse 'ALDrive') 'Licensed'
Eq 'use capture'  (Get-EbInstitutionUse 'ALCapture') 'Free'
Eq 'use song'     (Get-EbInstitutionUse 'ALSong') 'Free'
Eq 'use alyac'    (Get-EbInstitutionUse '' $true) 'Licensed'
Eq 'use manager'  (Get-EbInstitutionUse 'ALManager') 'Tool'
Eq 'use keeper'   (Get-EbInstitutionUse 'ALKeeper') 'Remove'
Eq 'use pdfchat'  (Get-EbInstitutionUse 'ALPDFChat') 'Remove'
Eq 'use other'    (Get-EbInstitutionUse '') ''
Eq 'date ok'      (ConvertTo-EbDate '20240315') '2024-03-15'
Eq 'date bad'     (ConvertTo-EbDate '2024-03-15') ''
Eq 'date month'   (ConvertTo-EbDate '20241315') ''
Eq 'date empty'   (ConvertTo-EbDate '') ''

Eq 'progid zip'    (Resolve-EbProgId 'ALZip.7z') 'ALZip'
Eq 'progid pdf'    (Resolve-EbProgId 'ALPDF.AssocFile.PDF') 'ALPDF'
Eq 'progid other'  (Resolve-EbProgId 'AcroExch.Document') ''
Eq 'progid nodot'  (Resolve-EbProgId 'ALZip') ''
Eq 'shared sts2'   (Resolve-EbProductName 'ALSTS2') 'ALToolsShared'
Eq 'shared ecrs2'  (Resolve-EbProductName 'ecrs2') 'ALToolsShared'
Eq 'reg update'    (Resolve-EbProductName 'ALUpdate') 'ALToolsUpdate'

# Entry classes.
Eq 'class target'    (Get-EbEntryClass '알집' 'ESTsoft Corp.') 'Target'
Eq 'class nopub'     (Get-EbEntryClass '알씨' '') 'Target'
Eq 'class foreign'   (Get-EbEntryClass 'ALZip' 'Someone Else') 'Suspect'
Eq 'suspect AL'      (Get-EbEntryClass 'ALPS Pointing-device Driver' 'Alps Electric') 'Suspect'
Eq 'suspect 알'      (Get-EbEntryClass '알리미 서비스' 'Some Corp') 'Suspect'
Eq 'not suspect Al'  (Get-EbEntryClass 'Alarm Clock' 'Some Corp') 'Ignore'
Eq 'not suspect sp'  (Get-EbEntryClass 'My ALZip helper' 'Some Corp') 'Ignore'
Eq 'alyac other pub' (Get-EbEntryClass '알약' 'Other Corp') 'Suspect'
Eq 'class alyac'     (Get-EbEntryClass '알약' 'ESTsecurity Corp.') 'Protected'
Eq 'class alyac2'    (Get-EbEntryClass '알약' 'ESTsoft Corp.') 'Protected'
Eq 'class unlisted'  (Get-EbEntryClass '줌인 도우미' '(주)이스트소프트') 'Unlisted'
foreach ($n in @{ '알퀵뷰' = 'ALQuickView'; 'ALQuickView' = 'ALQuickView'; '피크닉' = 'Picnic'; '알클립' = 'ALClip'; '알펜' = 'ALPen'; '알탭' = 'ALTab'; '알마인드' = 'ALMind'; '알FTP' = 'ALFTP' }.GetEnumerator()) {
    Eq "new product $($n.Key)" (Resolve-EbProductName $n.Key) $n.Value
}
Eq 'use quickview' (Get-EbInstitutionUse 'ALQuickView') 'Remove'
Eq 'use mind'      (Get-EbInstitutionUse 'ALMind') 'Remove'
Eq 'use ftp'       (Get-EbInstitutionUse 'ALFTP') 'Remove'
$env:EGG_TEST_SCOPE = 'EggTest'
Eq 'scope in'  (Test-EbInScope 'EggTest_ALZip') 'True'
Eq 'scope out' (Test-EbInScope '{ABC}') 'False'
$env:EGG_TEST_SCOPE = $null
Eq 'scope off' (Test-EbInScope '{ABC}') 'True'
Eq 'class other'     (Get-EbEntryClass 'Notepad++' 'Notepad++ Team') 'Ignore'

# Paths.
Eq 'path zip'    (Resolve-EbProductFromPath 'C:\Program Files\ESTsoft\ALZip\ALZip.exe') 'ALZip'
Eq 'path quoted' (Resolve-EbProductFromPath '"C:\Program Files (x86)\ESTsoft\ALSee\ALSee.exe" /tray') 'ALSee'
Eq 'path leaf'   (Resolve-EbProductFromPath 'C:\Program Files\ESTsoft\Common\ALCapture.exe') 'ALCapture'
Eq 'path alyac'  (Resolve-EbProductFromPath 'C:\Program Files\ESTsoft\ALYac\AYAgent.aye') ''
Eq 'path none'   (Resolve-EbProductFromPath 'C:\Windows\notepad.exe') ''
Eq 'est path'    (Test-EbEstsoftPath 'C:\Program Files\ESTsoft\ALZip\x.exe') 'True'
Eq 'est alyac'   (Test-EbEstsoftPath 'C:\Program Files\ESTsoft\ALYac\x.exe') 'False'

# Command lines.
$s = Split-EbCommandLine '"C:\Program Files\ESTsoft\ALZip\uninst.exe" /x'
Eq 'split q file' $s.File 'C:\Program Files\ESTsoft\ALZip\uninst.exe'
Eq 'split q args' $s.Args '/x'
$s = Split-EbCommandLine 'C:\Program Files\ESTsoft\ALSee\Uninstall.exe'
Eq 'split u file' $s.File 'C:\Program Files\ESTsoft\ALSee\Uninstall.exe'
Eq 'split u args' $s.Args ''

$c = Get-EbUninstallCommand ([pscustomobject]@{ KeyName = 'ALZip'; UninstallString = '"C:\P\ESTsoft\ALZip\Uninstall.exe"'; QuietUninstallString = ''; WindowsInstaller = 0 })
Eq 'nsis kind' $c.Kind 'Nsis'
Eq 'nsis args' $c.Args '/S'
$c = Get-EbUninstallCommand ([pscustomobject]@{ KeyName = 'X'; UninstallString = '"C:\P\ESTsoft\ALZip\Uninstall.exe" /S'; QuietUninstallString = ''; WindowsInstaller = 0 })
Eq 'nsis no dup' $c.Args '/S'
$c = Get-EbUninstallCommand ([pscustomobject]@{ KeyName = 'X'; UninstallString = 'C:\P\ESTsoft\ALPDF\unins000.exe'; QuietUninstallString = ''; WindowsInstaller = 0 })
Eq 'inno kind' $c.Kind 'Inno'
Eq 'inno args' $c.Args '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART'
$c = Get-EbUninstallCommand ([pscustomobject]@{ KeyName = 'X'; UninstallString = '"C:\P\ESTsoft\ALZip\unins000.exe"'; QuietUninstallString = '"C:\P\ESTsoft\ALZip\unins000.exe" /SILENT'; WindowsInstaller = 0 })
Eq 'inno over quiet' "$($c.Kind) $($c.Args)" 'Inno /VERYSILENT /SUPPRESSMSGBOXES /NORESTART'
$g = '{12345678-1234-1234-1234-123456789ABC}'
$c = Get-EbUninstallCommand ([pscustomobject]@{ KeyName = $g; UninstallString = "MsiExec.exe /I$g"; QuietUninstallString = ''; WindowsInstaller = 1 })
Eq 'msi kind' $c.Kind 'Msi'
Eq 'msi args' $c.Args "/x $g /qn /norestart"
$c = Get-EbUninstallCommand ([pscustomobject]@{ KeyName = 'X'; UninstallString = '"C:\a.exe"'; QuietUninstallString = '"C:\a.exe" /quiet'; WindowsInstaller = 0 })
Eq 'quiet kind' $c.Kind 'Quiet'
Eq 'quiet args' $c.Args '/quiet'
$c = Get-EbUninstallCommand ([pscustomobject]@{ KeyName = 'X'; UninstallString = '"C:\a.exe" /u'; QuietUninstallString = '"C:\a.exe" /quiet'; WindowsInstaller = 0 }) $true
Eq 'interactive' "$($c.Kind) $($c.Args)" 'Interactive /u'

# Interactive commands (same as Installed apps > Uninstall).
function Cmd($u) { Get-EbUninstallCommand ([pscustomobject]@{ KeyName = 'X'; UninstallString = $u; QuietUninstallString = '"C:\q.exe" /quiet'; WindowsInstaller = 0 }) $true }
$c = Cmd '"C:\Program Files\Other\ALFake\uninst.exe" /u /lang=ko'
Eq 'ui quoted' "$($c.Kind)|$($c.File)|$($c.Args)" 'Interactive|C:\Program Files\Other\ALFake\uninst.exe|/u /lang=ko'
$c = Cmd 'C:\Program Files (x86)\Other App\Uninstall.exe /x'
Eq 'ui unquoted spaces' "$($c.File)|$($c.Args)" 'C:\Program Files (x86)\Other App\Uninstall.exe|/x'
$c = Cmd 'MsiExec.exe /X{12345678-1234-1234-1234-123456789ABC}'
Eq 'ui msi' "$($c.Kind)|$($c.File)|$($c.Args)" 'Msi|msiexec.exe|/x {12345678-1234-1234-1234-123456789ABC} /norestart'
$c = Cmd 'rundll32.exe "C:\Other\x.dll",Uninstall'
Eq 'ui rundll32' "$($c.File)|$($c.Args)" 'rundll32.exe|"C:\Other\x.dll",Uninstall'

# Leftover folder safety.
$roots = @('C:\Program Files\ESTsoft', 'C:\Users\a\AppData\Roaming\ESTsoft')
Eq 'safe zip'      (Test-EbSafeLeftoverFolder 'C:\Program Files\ESTsoft\ALZip' $roots) 'True'
Eq 'safe appdata'  (Test-EbSafeLeftoverFolder 'C:\Users\a\AppData\Roaming\ESTsoft\ALSee\' $roots) 'True'
Eq 'unsafe root'   (Test-EbSafeLeftoverFolder 'C:\Program Files\ESTsoft' $roots) 'False'
Eq 'unsafe alyac'  (Test-EbSafeLeftoverFolder 'C:\Program Files\ESTsoft\ALYac' $roots) 'False'
Eq 'unsafe deep'   (Test-EbSafeLeftoverFolder 'C:\Program Files\ESTsoft\ALZip\sub' $roots) 'False'
Eq 'unsafe other'  (Test-EbSafeLeftoverFolder 'C:\Program Files\ALZip' $roots) 'False'
Eq 'safe shared'   (Test-EbSafeLeftoverFolder 'C:\Program Files\ESTsoft\Common' $roots) 'True'
Eq 'unsafe unknown' (Test-EbSafeLeftoverFolder 'C:\Program Files\ESTsoft\ESTHelper' $roots) 'False'
Eq 'unsafe empty'  (Test-EbSafeLeftoverFolder '' $roots) 'False'

# Inventory merge.
$res = @(
    [pscustomobject]@{ RunId = 'r1'; Time = '2026-11-27T10:00:00'; Label = 'PC-01'; Phase = 'Summary'; Product = '' }
    [pscustomobject]@{ RunId = 'r1'; Time = '2026-11-27T10:00:00'; Label = 'PC-01'; Phase = 'Final'; Product = 'ALZip' }
    [pscustomobject]@{ RunId = 'r2'; Time = '2026-11-27T11:00:00'; Label = 'PC-01'; Phase = 'Summary'; Product = '' }
    [pscustomobject]@{ RunId = 'r2'; Time = '2026-11-27T11:00:00'; Label = 'PC-01'; Phase = 'Final'; Product = 'ALSee' }
)
Eq 'merge done'    (Get-EbInventoryDone '알집' 'PC-01' $res) 'True'
Eq 'merge left'    (Get-EbInventoryDone 'ALSEE' 'PC-01' $res) 'False'
Eq 'merge no run'  (Get-EbInventoryDone '알집' 'PC-02' $res) ''
$res += [pscustomobject]@{ RunId = 'r3'; Time = '2026-11-27T12:00:00'; Label = ''; Phase = 'Summary'; Product = '' }
Eq 'merge blank location' (Get-EbInventoryDone '알집' '' $res) ''
Eq 'merge space location' (Get-EbInventoryDone '알집' '  ' $res) ''

# Alternatives (owner's list 2026-11-28).
$alts = @(Get-EbAlternatives)
Eq 'alt keys unique' (@($alts | ForEach-Object { $_.Key } | Select-Object -Unique).Count -eq $alts.Count) 'True'
Eq 'alt no KingTools' (@($alts | Where-Object { $_.Label -match '킹|King' }).Count) '0'
Eq 'alt every product' (@('ALZip','ALSee','ALSong','ALPDF','ALCapture' | Where-Object { $p = $_; @($alts | Where-Object { $_.For -eq $p }).Count -eq 0 }).Count) '0'
Eq 'alt https pages' (@($alts | Where-Object { -not (Test-EbHttpsUrl $_.Page) }).Count) '0'
Eq 'alt unsigned have hosts' (@($alts | Where-Object { $_.Source -ne 'Builtin' -and $_.Source -ne 'Guide' -and -not $_.Signer -and -not ($_.PSObject.Properties['Hosts'] -and $_.Hosts) }).Count) '0'
Eq 'alt free for institutions' (@($alts | Where-Object { $_.Use -ne 'Free' }).Count) '0'
Eq 'tag version'      (Get-EbTagVersion 'v1.3.328') '1.3.328'
Eq 'tag plain'        (Get-EbTagVersion '26.06') '26.06'
Eq 'tag none'         (Get-EbTagVersion 'latest') ''
Eq 'asset 7z'         (Format-EbAssetName '7z{1}-x64.exe' '26.06') '7z2606-x64.exe'
Eq 'asset naps2'      (Format-EbAssetName 'naps2-{0}-win-x64.msi' '8.6.1') 'naps2-8.6.1-win-x64.msi'
Eq 'https ok'         (Test-EbHttpsUrl 'https://www.7-zip.org/a/x.exe') 'True'
Eq 'http refused'     (Test-EbHttpsUrl 'http://www.7-zip.org/a/x.exe') 'False'
Eq 'file refused'     (Test-EbHttpsUrl 'file:///C:/x.exe') 'False'
Eq 'official host'    (Test-EbOfficialUrl 'https://github.com/ip7z/7zip/releases/download/26.06/7z2606-x64.exe' 'github.com') 'True'
Eq 'other host'       (Test-EbOfficialUrl 'https://evil.example/7z.exe' 'github.com') 'False'
Eq 'lookalike host'   (Test-EbOfficialUrl 'https://github.com.evil.example/x.exe' 'github.com') 'False'
Eq 'no hosts'         (Test-EbOfficialUrl 'https://github.com/x.exe' '') 'False'
# The signer check against real signatures: a Microsoft-signed file, then an unsigned one.
$ms = Get-AuthenticodeSignature (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe')
$msSubject = if ($ms.SignerCertificate) { $ms.SignerCertificate.Subject } else { '' }
Eq 'signer microsoft'  (Test-EbSignerMatch ([string]$ms.Status) $msSubject 'Microsoft') 'True'
Eq 'signer wrong name' (Test-EbSignerMatch ([string]$ms.Status) $msSubject 'Bandisoft International') 'False'
Eq 'signer empty pat'  (Test-EbSignerMatch ([string]$ms.Status) $msSubject '') 'False'
$unsignedFile = Join-Path $env:TEMP ('egg_unsigned_' + [Guid]::NewGuid().ToString('N') + '.cmd')
[IO.File]::WriteAllText($unsignedFile, "@echo off`r`n", [Text.Encoding]::ASCII)
$us = Get-AuthenticodeSignature $unsignedFile
Eq 'signer unsigned'   (Test-EbSignerMatch ([string]$us.Status) '' 'Microsoft') 'False'
Remove-Item $unsignedFile -Force

# Programs cleaned up together (GOM Player).
Eq 'extra gom'        (Get-EbEntryClass 'GOM Player' 'GOM & Company') 'Extra'
Eq 'extra gom ko'     (Get-EbEntryClass '곰플레이어' '') 'Extra'
Eq 'extra gom key'    (Resolve-EbExtra '곰플레이어' 'Gretech Corp.') 'GOMPlayer'
Eq 'extra foreign'    (Get-EbEntryClass 'GOM Player' 'Other Corp') 'Ignore'
Eq 'extra potplayer'  (Resolve-EbExtra 'PotPlayer (64-bit)' 'Kakao Corp.') 'PotPlayer'
Eq 'extra daum pot'   (Resolve-EbExtra '다음 팟플레이어' 'Daum Communications') 'PotPlayer'
Eq 'extra v3 lite'    (Resolve-EbExtra 'AhnLab V3 Lite' 'AhnLab, Inc.') 'V3Lite'
Eq 'extra avast'      (Resolve-EbExtra 'Avast Free Antivirus' 'Gen Digital Inc.') 'Avast'
Eq 'extra mcafee'     (Resolve-EbExtra 'McAfee LiveSafe' 'McAfee, LLC') 'McAfee'
Eq 'webadvisor'       (Resolve-EbExtra 'McAfee WebAdvisor' 'McAfee, LLC') 'McAfeeWebAdvisor'
Eq 'autocad prefix'   (Resolve-EbExtra 'Autodesk AutoCAD 2025' 'Autodesk, Inc.') 'AutoCAD'
Eq 'dated if sourced' (@(Get-EbExtras | Where-Object { ($_.Source -match '^https://') -ne ($_.Checked -match '^\d{4}-\d{2}-\d{2}$') }).Count) '0'
Eq 'quiet not av'     (@(Get-EbExtras | Where-Object { $_.Quiet -and $_.AV }).Count) '0'
Eq 'quiet teamviewer' (@(Get-EbExtras | Where-Object { $_.Key -eq 'TeamViewer' })[0].Quiet) '/S'
Eq 'honeycam check'   (@(Get-EbExtras | Where-Object { $_.Key -eq 'Honeycam' })[0].School) 'Check'
Eq 'extra v3 is av'   ([bool]@(Get-EbExtras | Where-Object { $_.Key -eq 'V3Lite' -and $_.AV }).Count) 'True'
Eq 'extra pot not av' ([bool]@(Get-EbExtras | Where-Object { $_.Key -eq 'PotPlayer' -and $_.AV }).Count) 'False'
Eq 'v3 not alyac'     (Get-EbEntryClass 'AhnLab V3 Lite' 'AhnLab, Inc.') 'Extra'
Eq 'extra avg'        (Resolve-EbExtra 'AVG AntiVirus FREE' 'Gen Digital Inc.') 'AVG'
Eq 'extra norton'     (Resolve-EbExtra 'Norton 360' 'Gen Digital Inc.') 'Norton'
Eq 'extra ccleaner'   (Resolve-EbExtra 'CCleaner' 'Piriform Software Ltd') 'CCleaner'
Eq 'extra iobit'      (Resolve-EbExtra 'Driver Booster 12' 'IObit') 'IObit'
Eq 'extra opera'      (Resolve-EbExtra 'Opera Stable 115.0' 'Opera Norway AS') 'Opera'
Eq 'extra not avgx'   (Resolve-EbExtra 'AVGenius Tool' 'Someone') $null
Eq 'pot free'         (@(Get-EbExtras | Where-Object { $_.Key -eq 'PotPlayer' })[0].Company) 'Free'
# A "cannot use without a licence" claim needs an https source and a date (plan T3).
Eq 'licensed sourced'  (@(Get-EbExtras | Where-Object { ($_.Company -eq 'Licensed' -or $_.Government -eq 'Licensed' -or $_.School -eq 'Licensed') -and ($_.Source -notmatch '^https://' -or $_.Checked -notmatch '^\d{4}-\d{2}-\d{2}$') }).Count) '0'
Eq 'use values'        (@(Get-EbExtras | ForEach-Object { $_.Company; $_.Government; $_.School } | Where-Object { @('Free','Licensed','Paid','Check','Ad') -notcontains $_ }).Count) '0'
Eq 'keys unique'       (@(Get-EbExtras | Group-Object Key | Where-Object { $_.Count -gt 1 }).Count) '0'
Eq 'irfan school free' (Get-EbExtraUse (@(Get-EbExtras | Where-Object { $_.Key -eq 'IrfanView' })[0]) 'School') 'Free'

# R9: GOM programs (unchecked, paid editions never) and the ad programs GOM installers add.
$gomPub = 'GOM & Company'
foreach ($c in @(@('곰오디오', 'GOMAudio'), @('곰픽 2024', 'GOMPic'), @('곰믹스10', 'GOMMix'), @('곰사운드컷 2024', 'GOMSoundCut'),
                 @('곰보이스 2024', 'GOMVoice'), @('곰이지박스', 'GOMEasyBox'), @('곰캠 2024', 'GOMCam'), @('곰플레이어', 'GOMPlayer'))) {
    Eq "gom $($c[0])" (Resolve-EbExtra $c[0] $gomPub) $c[1]
}
foreach ($n in @('곰플레이어+', '곰플레이어+ 10', 'GOM Player Plus', '곰플레이어 Biz', '곰믹스 비즈니스', 'GOM Cam Business')) { Eq "gom paid $n" (Resolve-EbExtra $n $gomPub) $null }
Eq 'gom not default'  (@(Get-EbExtras | Where-Object { (Get-EbX $_ 'Group') -eq 'GOM' -and (Get-EbX $_ 'Default' $false) }).Count) '0'
Eq 'gom count'        (@(Get-EbExtras | Where-Object { (Get-EbX $_ 'Group') -eq 'GOM' }).Count) '8'
Eq 'ad clipdown'      (Resolve-EbExtra 'CLIPDOWN 1.0' 'JS Future') 'Clipdown'
Eq 'ad iguard'        (Resolve-EbExtra 'iGuard 2026.4.16.2' 'Adon Corp.') 'iGuard'
Eq 'ad ratecheck'     (Resolve-EbExtra 'RateCheck' 'RateCheck System') 'RateCheck'
Eq 'ad optimizer'     (Resolve-EbExtra 'WindowsOptimizer' 'JCG') 'WindowsOptimizer'
Eq 'ad deskcalory'    (Resolve-EbExtra 'DeskCalory' 'SINGLEREP Corp') 'DeskCalory'
Eq 'ad class'         (Get-EbEntryClass 'CLIPDOWN 1.0' 'JS Future') 'Extra'
Eq 'ad no publisher'  (Resolve-EbExtra 'CLIPDOWN 1.0' '') $null
Eq 'ad other pub'     (Resolve-EbExtra 'iGuard' 'Some Security Inc.') $null
Eq 'ad optimizer pub' (Resolve-EbExtra 'Windows Optimizer' 'JCG Soft') $null
Eq 'ad trace only'    (Resolve-EbExtra 'TabService' '') $null
Eq 'ad all default'   (@(Get-EbExtras | Where-Object { (Get-EbX $_ 'Group') -eq 'Ad' -and -not ((Get-EbX $_ 'Default' $false) -and (Get-EbX $_ 'Strict' $false)) }).Count) '0'
Eq 'ad count'         (@(Get-EbExtras | Where-Object { (Get-EbX $_ 'Group') -eq 'Ad' }).Count) '7'
Eq 'ad use'           (Get-EbExtraUse (@(Get-EbExtras | Where-Object { $_.Key -eq 'Clipdown' })[0]) 'School') 'Ad'
Eq 'ad advice'        ((Get-EbAdvice (@(Get-EbExtras | Where-Object { $_.Key -eq 'Clipdown' })[0]) 'Company' 'ko') -match '^광고 프로그램입니다') 'True'
Eq 'ad advice en'     ((Get-EbAdvice (@(Get-EbExtras | Where-Object { $_.Key -eq 'Clipdown' })[0]) 'Company' 'en') -match '^An ad program') 'True'
Eq 'traces parse'     (@(Get-EbExtras | Where-Object { Get-EbX $_ 'Traces' $null } | ForEach-Object { $t = $_.Traces; @($t.Dirs) + @($t.Keys) } | Where-Object { -not (Split-EbTrace $_) }).Count) '0'
Eq 'grouped have traces' (@(Get-EbExtras | Where-Object { (Get-EbX $_ 'Group') -and -not (Get-EbX $_ 'Traces' $null) }).Count) '0'
Eq 'no user files'    (@(Get-EbExtras | Where-Object { Get-EbX $_ 'Traces' $null } | ForEach-Object { @($_.Traces.Dirs) } | Where-Object { $_ -match '^U:(Documents|Videos|Pictures|Music|Desktop|Downloads)\\' }).Count) '0'
Eq 'english for all'  (@(Get-EbExtras | Where-Object { -not (Get-EbEnglish).ContainsKey($_.Key) }).Count) '0'
Eq 'trace split'      ((Split-EbTrace 'PF86:GOM\GOMPlayer').Rel) 'GOM\GOMPlayer'
Eq 'trace up'         (Split-EbTrace 'PF:GOM\..\Windows') $null
Eq 'trace abs'        (Split-EbTrace 'PF:C:\Windows') $null
Eq 'trace base'       (Split-EbTrace 'XX:foo') $null
Eq 'shop url'         (Test-EbShopUrl 'https://ad.planbplus.co.kr/adLink/?k=MTQ5OQ==' 'C:\Windows\system32\logo_coupang.ico') 'True'
Eq 'shop url ssg'     (Test-EbShopUrl 'https://click.dotmap.co.kr/?pf_code=1' 'C:\Windows\system32\SSG.ico') 'True'
Eq 'shop own link'    (Test-EbShopUrl 'https://www.coupang.com/' 'C:\Windows\system32\coupang.ico') 'False'
Eq 'shop other icon'  (Test-EbShopUrl 'https://ad.planbplus.co.kr/adLink/?k=1' 'C:\icons\mine.ico') 'False'
Eq 'shop no icon'     (Test-EbShopUrl 'https://ad.planbplus.co.kr/adLink/?k=1' '') 'False'
Eq 'shop host suffix' (Test-EbShopUrl 'https://ad.planbplus.co.kr.evil.example/' 'C:\Windows\system32\coupang.ico') 'False'
$uf = Read-EbUrlFile "[InternetShortcut]`r`nURL=https://ad.planbplus.co.kr/adLink/?k=MTQ5OQ==`r`nIconFile=C:\Windows\system32\logo_coupang.ico`r`nIconIndex=0"
Eq 'url file'         ($uf.Url + '|' + $uf.IconFile) 'https://ad.planbplus.co.kr/adLink/?k=MTQ5OQ==|C:\Windows\system32\logo_coupang.ico'
$savedScope = $env:EGG_TEST_SCOPE
$env:EGG_TEST_SCOPE = ''
Eq 'trace name'       (Test-EbTraceName 'ClipDownScheduler_{6CD0D4B4-7140-4EDC-B128-4E0C55F5194B}' '^ClipDownScheduler_') 'True'
Eq 'trace name other' (Test-EbTraceName 'MyClipDownScheduler_' '^ClipDownScheduler_') 'False'
$env:EGG_TEST_SCOPE = 'EggTest'
Eq 'trace name scope' (Test-EbTraceName 'EggTestTabServiceScheduler' '^TabServiceScheduler$') 'True'
Eq 'trace name real'  (Test-EbTraceName 'TabServiceScheduler' '^TabServiceScheduler$') 'False'
$env:EGG_TEST_SCOPE = $savedScope
Eq 'irfan company'     (Get-EbExtraUse (@(Get-EbExtras | Where-Object { $_.Key -eq 'IrfanView' })[0]) 'Company') 'Licensed'
Eq 'advice school'     ((Get-EbAdvice (@(Get-EbExtras | Where-Object { $_.Key -eq 'IrfanView' })[0]) 'School') -like '학교에서도 무료*') 'True'
Eq 'advice company'    ((Get-EbAdvice (@(Get-EbExtras | Where-Object { $_.Key -eq 'IrfanView' })[0]) 'Company') -like '삭제를 권장합니다. 회사에서는*') 'True'
Eq 'advice cond'       ((Get-EbAdvice (@(Get-EbExtras | Where-Object { $_.Key -eq 'TeamViewer' })[0]) 'Company') -like '라이선스 없이 쓰는 무료판이라면*') 'True'
Eq 'advice paid'       ((Get-EbAdvice (@(Get-EbExtras | Where-Object { $_.Key -eq 'AutoCAD' })[0]) 'School') -like '유료 프로그램입니다.*') 'True'
Eq 'paid never remove' (@(Get-EbExtras | Where-Object { $_.Company -eq 'Paid' } | Where-Object { (Get-EbAdvice $_ 'Company') -match '삭제를 권장' }).Count) '0'
Eq 'irfanview'         (Resolve-EbExtra 'IrfanView 4.70 (64-bit)' 'Irfan Skiljan') 'IrfanView'
Eq 'xnview mp'         (Resolve-EbExtra 'XnView MP 1.8.6' 'Gougelet Pierre-e') 'XnView'
Eq 'faststone'         (Resolve-EbExtra 'FastStone Image Viewer 8.5' 'FastStone Soft') 'FastStoneViewer'
Eq 'picpick'           (Resolve-EbExtra 'PicPick' 'NGWIN') 'PicPick'
Eq 'teamviewer'        (Resolve-EbExtra 'TeamViewer' 'TeamViewer Germany GmbH') 'TeamViewer'
Eq 'anydesk'           (Resolve-EbExtra 'AnyDesk' 'AnyDesk Software GmbH') 'AnyDesk'
Eq 'bandicam'          (Resolve-EbExtra 'Bandicam' 'Bandicam Company') 'Bandicam'
Eq 'bandiview'         (Resolve-EbExtra 'BandiView' 'Bandisoft.com') 'BandiView'
Eq 'honeycam'          (Resolve-EbExtra '꿀캠' 'Bandisoft.com') 'Honeycam'
Eq 'not bandizip'      (Resolve-EbExtra 'Bandizip' 'Bandisoft.com') $null
Eq 'not honeyview'     (Resolve-EbExtra 'Honeyview' 'Bandisoft.com') $null
Eq 'winrar'            (Resolve-EbExtra 'WinRAR 7.13 (64-bit)' 'win.rar GmbH') 'WinRAR'
Eq 'editplus'          (Resolve-EbExtra 'EditPlus (64 bit)' 'ES-Computing') 'EditPlus'
Eq 'kaspersky free'    (Resolve-EbExtra 'Kaspersky Free' 'AO Kaspersky Lab') 'Kaspersky'
Eq 'kaspersky paid no' (Resolve-EbExtra 'Kaspersky Premium' 'AO Kaspersky Lab') $null
Eq 'avast paid no'     (Resolve-EbExtra 'Avast Premium Security' 'Gen Digital Inc.') $null
Eq 'gom biz no'        (Resolve-EbExtra '곰플레이어 플러스' 'GOM & Company') $null
Eq 'mcafee ent no'     (Resolve-EbExtra 'McAfee Agent' 'McAfee, LLC') $null
Eq 'adobe photoshop'   (Resolve-EbExtra 'Adobe Photoshop 2025' 'Adobe Inc.') 'Adobe'
Eq 'adobe reader no'   (Resolve-EbExtra 'Adobe Acrobat (64-bit)' 'Adobe') $null
Eq 'adobe genuine no'  (Resolve-EbExtra 'Adobe Genuine Service' 'Adobe Inc.') $null
Eq 'autocad'           (Resolve-EbExtra 'AutoCAD 2025 - 한국어 (Korean)' 'Autodesk, Inc.') 'AutoCAD'
Eq 'sketchup'          (Resolve-EbExtra 'SketchUp 2024' 'Trimble, Inc.') 'SketchUp'
Eq 'rhino'             (Resolve-EbExtra 'Rhino 8' 'Robert McNeel & Associates') 'Rhino'
Eq 'paid not av'       ([bool]@(Get-EbExtras | Where-Object { $_.Key -eq 'AutoCAD' -and $_.AV }).Count) 'False'
Eq 'ver newer'        (Compare-EbVersion '26.06' '23.01') '1'
Eq 'ver same'         (Compare-EbVersion 'v5.40.2731' '5.40.2731') '0'
Eq 'ver older'        (Compare-EbVersion '1.3.9' '1.3.328') '-1'
Eq 'ver short'        (Compare-EbVersion '7.47' '7.47.0') '0'
Eq 'ver none'         ($null -eq (Compare-EbVersion 'latest' '1.0')) 'True'
Eq 'ver from name'    (Get-EbVersionFromName 'PDFCraft_0.1.0_x64-setup.exe') '0.1.0'

# Review 2026-11-28.
Eq 'update unanchored'  (Resolve-EbProductName 'Digital Tools Update') ''
Eq 'update anchored'    (Resolve-EbProductName '알툴즈 업데이트') 'ALToolsUpdate'
Eq 'update class'       (Get-EbEntryClass 'Universal Tools Update' '') 'Ignore'
Eq 'nopub weak name'    (Get-EbEntryClass 'Picnic Planner' '') 'Suspect'
Eq 'nopub alpen'        (Get-EbEntryClass 'Alpenglow Viewer' '') 'Suspect'
Eq 'nopub Korean'       (Get-EbEntryClass '알펜' '') 'Target'
Eq 'nopub ESTsoft path' (Get-EbEntryClass 'ALPen' '' 'C:\Program Files\ESTsoft\ALPen\unins000.exe') 'Target'
Eq 'pub weak name'      (Get-EbEntryClass 'ALPen' 'ESTsoft Corp.') 'Target'
$c = Get-EbUninstallCommand ([pscustomobject]@{ KeyName = 'X'; UninstallString = '"%SystemRoot%\x\unins000.exe"'; QuietUninstallString = ''; WindowsInstaller = 0 })
Eq 'env expanded'       ($c.File -notmatch '%') 'True'
Eq 'missing rooted'     (Test-EbUninstallerMissing 'C:\nope\none\unins000.exe') 'True'
Eq 'missing bare name'  (Test-EbUninstallerMissing 'rundll32.exe') 'False'
Eq 'missing relative'   (Test-EbUninstallerMissing 'nope_tool_x.exe') 'False'
Eq 'missing existing'   (Test-EbUninstallerMissing (Join-Path $env:SystemRoot 'notepad.exe')) 'False'
Eq 'quote plain'        (ConvertTo-EbQuotedArg 'D:\logs') '"D:\logs"'
Eq 'quote trailing bs'  (ConvertTo-EbQuotedArg 'D:\logs\') '"D:\logs\\"'
Eq 'quote inner quote'  (ConvertTo-EbQuotedArg 'a"b') '"ab"'

# Second wave of programs to review (owner, 2026-11-28): patterns hit the edition named and nothing near it.
Eq 'java 8u401'         (Resolve-EbExtra 'Java 8 Update 401 (64-bit)' 'Oracle Corporation') 'OracleJava'
Eq 'java 8u211'         (Resolve-EbExtra 'Java 8 Update 211' 'Oracle Corporation') 'OracleJava'
Eq 'java 8u202 free'    (Resolve-EbExtra 'Java 8 Update 202' 'Oracle Corporation') $null
Eq 'java 8u45 free'     (Resolve-EbExtra 'Java 8 Update 45' 'Oracle Corporation') $null
Eq 'jdk 8u251'          (Resolve-EbExtra 'Java(TM) SE Development Kit 8 Update 251 (64-bit)' 'Oracle Corporation') 'OracleJava'
Eq 'jdk 11'             (Resolve-EbExtra 'Java(TM) SE Development Kit 11.0.20 (64-bit)' 'Oracle Corporation') 'OracleJava'
Eq 'jdk 14 not in text' (Resolve-EbExtra 'Java(TM) SE Development Kit 14.0.2 (64-bit)' 'Oracle Corporation') $null
Eq 'jdk 17 nftc'        (Resolve-EbExtra 'Java(TM) SE Development Kit 17.0.8 (64-bit)' 'Oracle Corporation') $null
Eq 'temurin not oracle' (Resolve-EbExtra 'Eclipse Temurin JDK with Hotspot 8u402 (x64)' 'Eclipse Adoptium') $null
Eq 'openjdk not oracle' (Resolve-EbExtra 'Java 8 Update 401' 'Azul Systems, Inc.') $null
Eq 'java updater'       (Resolve-EbExtra 'Java Auto Updater' 'Oracle Corporation') $null
Eq 'hancom office'      (Resolve-EbExtra '한컴오피스 2022' 'Hancom Inc.') 'HancomOffice'
Eq 'hancom hangul'      (Resolve-EbExtra '한글 2020' '한글과컴퓨터') 'HancomOffice'
Eq 'hancom viewer'      (Resolve-EbExtra '한컴오피스 뷰어' 'Hancom Inc.') $null
Eq 'hancom common'      (Resolve-EbExtra 'Hancom Office 2020 Common' 'Hancom Inc.') $null
Eq 'revit'              (Resolve-EbExtra 'Autodesk Revit 2024' 'Autodesk, Inc.') 'AutodeskDesign'
Eq 'revit content'      (Resolve-EbExtra 'Autodesk Revit Content Libraries 2024' 'Autodesk, Inc.') $null
Eq 'inventor'           (Resolve-EbExtra 'Autodesk Inventor Professional 2024' 'Autodesk, Inc.') 'AutodeskDesign'
Eq 'matlab'             (Resolve-EbExtra 'MATLAB R2023b' 'MathWorks') 'MATLAB'
Eq 'matlab runtime'     (Resolve-EbExtra 'MATLAB Runtime 9.13' 'MathWorks') $null
Eq 'docker desktop'     (Resolve-EbExtra 'Docker Desktop' 'Docker Inc.') 'DockerDesktop'
Eq 'xshell'             (Resolve-EbExtra 'Xshell 8' 'NetSarang Computer, Inc.') 'Xshell'
Eq 'xftp'               (Resolve-EbExtra 'Xftp 8' 'NetSarang Computer, Inc.') 'Xftp'
Eq 'vs community'       (Resolve-EbExtra 'Visual Studio Community 2022' 'Microsoft Corporation') 'VSCommunity'
Eq 'vs professional'    (Resolve-EbExtra 'Visual Studio Professional 2022' 'Microsoft Corporation') $null
Eq 'malwarebytes'       (Resolve-EbExtra 'Malwarebytes version 4.6.1' 'Malwarebytes') 'Malwarebytes'
Eq 'mbam is av'         ([bool]@(Get-EbExtras | Where-Object { $_.Key -eq 'Malwarebytes' -and $_.AV }).Count) 'True'
Eq 'ocam'               (Resolve-EbExtra 'oCam version 550.0' 'OhSoft') 'oCam'
Eq 'gom cam'            (Resolve-EbExtra '곰캠' 'GOM & Company') 'GOMCam'
Eq 'gom cam business'   (Resolve-EbExtra '곰캠 비즈니스' 'GOM & Company') $null
Eq 'daemon lite'        (Resolve-EbExtra 'DAEMON Tools Lite' 'Disc Soft Ltd') 'DaemonLite'
Eq 'solid edge'         (Resolve-EbExtra 'Solid Edge 2024' 'Siemens') 'SiemensCad'
Eq 'virtualbox itself'  (Resolve-EbExtra 'Oracle VirtualBox 7.0.10' 'Oracle Corporation') $null
Eq 'vbox ext pack'      (Resolve-EbExtra 'Oracle VirtualBox Extension Pack' 'Oracle Corporation') 'VBoxExtPack'
$vb = @(Get-EbExtras | Where-Object { $_.Key -eq 'VBoxExtPack' })[0]
Eq 'vbox company'       (Get-EbExtraUse $vb 'Company') 'Licensed'
Eq 'vbox government'    (Get-EbExtraUse $vb 'Government') 'Licensed'
Eq 'vbox school'        (Get-EbExtraUse $vb 'School') 'Licensed'
Eq 'office pro plus'    (Resolve-EbExtra 'Microsoft Office Professional Plus 2019 - ko-kr' 'Microsoft Corporation') 'MSOffice'
Eq 'office ltsc'        (Resolve-EbExtra 'Microsoft Office LTSC Professional Plus 2021 - ko-kr' 'Microsoft Corporation') 'MSOffice'
Eq 'office home'        (Resolve-EbExtra 'Microsoft Office Home and Business 2021 - ko-kr' 'Microsoft Corporation') 'MSOffice'
Eq 'm365 apps'          (Resolve-EbExtra 'Microsoft 365 Apps for enterprise - ko-kr' 'Microsoft Corporation') 'MSOffice'
Eq 'm365 consumer'      (Resolve-EbExtra 'Microsoft 365 - ko-kr' 'Microsoft Corporation') 'MSOffice'
Eq 'office proofing'    (Resolve-EbExtra 'Microsoft Office Proofing Tools 2016 - Korean' 'Microsoft Corporation') $null
Eq 'office c2r'         (Resolve-EbExtra 'Office 16 Click-to-Run Extensibility Component' 'Microsoft Corporation') $null
Eq 'office ade'         (Resolve-EbExtra 'Microsoft Access database engine 2016 (Korean)' 'Microsoft Corporation') $null
Eq 'onenote free'       (Resolve-EbExtra 'Microsoft OneNote - ko-kr' 'Microsoft Corporation') $null
Eq 'office not others'  (Resolve-EbExtra 'Microsoft Office Professional Plus 2019' 'Somebody Else') $null
Eq 'polaris office'     (Resolve-EbExtra 'Polaris Office' 'Polaris Office Corp.') 'PolarisOffice'
Eq 'polaris korean'     (Resolve-EbExtra '폴라리스 오피스' 'Polaris Office Corp.') 'PolarisOffice'
Eq 'polaris business'   (Resolve-EbExtra 'Polaris Office Business' 'Polaris Office Corp.') $null
Eq 'polaris check'      (Get-EbExtraUse (@(Get-EbExtras | Where-Object { $_.Key -eq 'PolarisOffice' })[0]) 'Company') 'Check'
Eq 'office paid'        (Get-EbExtraUse (@(Get-EbExtras | Where-Object { $_.Key -eq 'MSOffice' })[0]) 'School') 'Paid'
Eq 'bandizip untouched' (Resolve-EbExtra 'Bandizip' 'Bandisoft.com') $null
Eq 'docker gov licence' (Get-EbExtraUse (@(Get-EbExtras | Where-Object { $_.Key -eq 'DockerDesktop' })[0]) 'Government') 'Licensed'
Eq 'docker company chk' (Get-EbExtraUse (@(Get-EbExtras | Where-Object { $_.Key -eq 'DockerDesktop' })[0]) 'Company') 'Check'
Eq 'xshell school free' (Get-EbExtraUse (@(Get-EbExtras | Where-Object { $_.Key -eq 'Xshell' })[0]) 'School') 'Free'

# English mode: every program, recommendation and ESTsoft product has English text, and none of it is Korean.
$en = Get-EbEnglish
Eq 'en every extra'     (@(Get-EbExtras | Where-Object { -not $en.ContainsKey($_.Key) }).Count) '0'
Eq 'en every alt'       (@(Get-EbAlternatives | Where-Object { -not $en.ContainsKey('A:' + $_.Key) }).Count) '0'
Eq 'en every product'   (@(Get-EbCatalog | Where-Object { -not $en.ContainsKey('P:' + $_.Key) }).Count) '0'
Eq 'en no extra keys'   (@($en.Keys | Where-Object { $k = $_; -not (@(Get-EbExtras | Where-Object { $_.Key -eq $k }) + @(Get-EbAlternatives | Where-Object { ('A:' + $_.Key) -eq $k }) + @(Get-EbCatalog | Where-Object { ('P:' + $_.Key) -eq $k })).Count }).Count) '0'
Eq 'en no hangul'       (@($en.Values | ForEach-Object { $_.Values } | Where-Object { $_ -match '[\uAC00-\uD7A3]' }).Count) '0'
Eq 'en remark if ko'    (@(Get-EbExtras | Where-Object { $_.Remark -and -not $en[$_.Key].Remark }).Count) '0'
Eq 'en note if ko'      (@(Get-EbAlternatives | Where-Object { $_.Note -and -not $en['A:' + $_.Key].Note }).Count) '0'
$irf = @(Get-EbExtras | Where-Object { $_.Key -eq 'IrfanView' })[0]
Eq 'en advice company'  ((Get-EbAdvice $irf 'Company' 'en') -like 'Removal is recommended. A company may not use it without a licence. Free for home use*') 'True'
Eq 'en advice school'   ((Get-EbAdvice $irf 'School' 'en') -like 'Free to use at a school as well.*') 'True'
Eq 'en advice check'    ((Get-EbAdvice $irf 'Government' 'en') -like 'Check whether a public institution may use it.*') 'True'
Eq 'en advice cond'     ((Get-EbAdvice (@(Get-EbExtras | Where-Object { $_.Key -eq 'TeamViewer' })[0]) 'Company' 'en') -like 'If this is the free edition used without a licence*') 'True'
Eq 'en advice paid'     ((Get-EbAdvice (@(Get-EbExtras | Where-Object { $_.Key -eq 'AutoCAD' })[0]) 'School' 'en') -like 'A paid program.*') 'True'
Eq 'en advice no ko'    (@(Get-EbExtras | ForEach-Object { $x = $_; 'Company', 'Government', 'School' | ForEach-Object { Get-EbAdvice $x $_ 'en' } } | Where-Object { $_ -match '[\uAC00-\uD7A3]' }).Count) '0'
Eq 'ko advice default'  ((Get-EbAdvice $irf 'Company') -like '삭제를 권장합니다.*') 'True'
Eq 'text en alt'        (Get-EbText (@(Get-EbAlternatives | Where-Object { $_.Key -eq 'Bandizip' })[0]) 'Label' 'en' 'A:') 'Bandizip'
Eq 'text ko alt'        (Get-EbText (@(Get-EbAlternatives | Where-Object { $_.Key -eq 'Bandizip' })[0]) 'Label' 'ko' 'A:') '반디집'
$script:EbLang = 'en'
Eq 'T english'          (T '끝' 'Finished') 'Finished'
$script:EbLang = 'ko'
Eq 'T korean'           (T '끝' 'Finished') '끝'

# The log as a report (R8).
$when = New-Object DateTime 2026, 12, 31, 13, 12, 1
Eq 'log name'           (Get-EbLogName $when '192.0.2.12') 'eggcleaner-261231-131201-012.log'
Eq 'log name one digit' (Get-EbLogName $when '192.0.2.3') 'eggcleaner-261231-131201-003.log'
Eq 'log name 3 digits'  (Get-EbLogName $when '192.0.2.254') 'eggcleaner-261231-131201-254.log'
Eq 'log name no ip'     (Get-EbLogName $when '') 'eggcleaner-261231-131201-000.log'
$c1 = [pscustomobject]@{ IPAddress = @('192.0.2.5'); DefaultIPGateway = $null; IPConnectionMetric = 5 }
$c2 = [pscustomobject]@{ IPAddress = @('fe80::1', '192.0.2.6'); DefaultIPGateway = @('192.0.2.1'); IPConnectionMetric = 50 }
$c3 = [pscustomobject]@{ IPAddress = @('192.0.2.7'); DefaultIPGateway = @('192.0.2.1'); IPConnectionMetric = 25 }
$c4 = [pscustomobject]@{ IPAddress = @('169.254.1.1'); DefaultIPGateway = @('192.0.2.1'); IPConnectionMetric = 1 }
$c5 = [pscustomobject]@{ IPAddress = $null; DefaultIPGateway = $null; IPConnectionMetric = $null }
Eq 'ip gateway first'   (Select-EbPrimaryIp @($c1, $c2)) '192.0.2.6'
Eq 'ip lowest metric'   (Select-EbPrimaryIp @($c1, $c2, $c3, $c4)) '192.0.2.7'
Eq 'ip no gateway'      (Select-EbPrimaryIp @($c5, $c4, $c1)) '192.0.2.5'
Eq 'ip none'            (Select-EbPrimaryIp @()) ''
Eq 'size gb'            (Format-EbSize 17179869184) '16 GB'
Eq 'size mb'            (Format-EbSize 536870912) '512 MB'
Eq 'size unknown'       (Format-EbSize $null) '알 수 없음'
Eq 'vram 64-bit first'  (Format-EbVram ([long]8589934592) ([uint32]4293918720)) '8 GB'
Eq 'vram 32-bit capped' (Format-EbVram $null ([uint32]4293918720)) '4 GB 이상'
Eq 'vram small'         (Format-EbVram $null ([uint32]1073741824)) '1 GB'
Eq 'vram unknown'       (Format-EbVram $null $null) '알 수 없음'
Eq 'outcome removed'    (Get-EbOutcome $true $false 'OK') '제거됨'
Eq 'outcome kept'       (Get-EbOutcome $false $true '') '고르지 않음(그대로 둠)'
Eq 'outcome stopped'    (Get-EbOutcome $true $true '') '처리하지 않음'
Eq 'outcome av window'  (Get-EbOutcome $true $true 'Launched') '제거 창을 열었음(사용자가 마침)'
Eq 'outcome failed'     (Get-EbOutcome $true $true 'StillPresent') '제거하지 못함 [StillPresent]'
Eq 'outcome scan'       (Get-EbOutcome $false $true '' $true) '점검만 함'
$ents = @([pscustomobject]@{ Name = 'B'; Version = '2'; Publisher = 'P'; Hidden = $false }, [pscustomobject]@{ Name = 'A'; Version = ''; Publisher = ''; Hidden = $false },
          [pscustomobject]@{ Name = 'B'; Version = '2'; Publisher = 'P'; Hidden = $false }, [pscustomobject]@{ Name = 'C'; Version = '1'; Publisher = ''; Hidden = $true },
          [pscustomobject]@{ Name = ''; Version = '1'; Publisher = ''; Hidden = $false })
Eq 'installed list'     ((Select-EbInstalledList $ents) -join ';') 'A | - | -;B | 2 | P'

Eq 'find none'          (Format-EbFind @()) '없음'
Eq 'find some'          (Format-EbFind @('a', 'b', 'a')) '3개 찾음: a, b'
Eq 'find many'          (Format-EbFind @('1', '2', '3', '4', '5', '6', '7', '8')) '8개 찾음: 1, 2, 3, 4, 5, 6 외 2'
$fp = @([pscustomobject]@{ Product = 'ALZip'; Class = 'Target'; Name = '알집 12.38'; Version = '12.38' }, [pscustomobject]@{ Product = 'GOMPlayer'; Class = 'Extra'; Name = '곰플레이어'; Version = '2' },
        [pscustomobject]@{ Product = ''; Class = 'Suspect'; Name = 'ALFake'; Version = '' })
$fl = @(Get-EbFindLines $fp)
Eq 'find line found'    (@($fl | Where-Object { $_ -ceq '  [찾음] 알집: 알집 12.38' }).Count) 1
Eq 'find line extra'    (@($fl | Where-Object { $_ -ceq '  [찾음] 곰플레이어: 곰플레이어 2' }).Count) 1
Eq 'find line none'     (@($fl | Where-Object { $_ -ceq '  [없음] 알씨' }).Count) 1
Eq 'find line suspect'  (@($fl | Where-Object { $_ -like '*찾음* 이름이 AL*: ALFake' }).Count) 1
Eq 'find lines: one per product' $fl.Count (@(Get-EbCatalog).Count - 1 + @(Get-EbExtras).Count + 3)
$script:EbLang = 'en'
Eq 'find lines english' (@(Get-EbFindLines @() | Where-Object { $_ -match '[가-힣]' }).Count) 0
$script:EbLang = 'ko'
Eq 'name with version'  (Get-EbNameVersion '알집 12.38' '12.38') '알집 12.38'
Eq 'name adds version'  (Get-EbNameVersion '알집 12.38' '2.38') '알집 12.38 2.38'
Eq 'name no version'    (Get-EbNameVersion '알키퍼' '') '알키퍼'
Eq 'name plus version'  (Get-EbNameVersion '알매니저' '1.17') '알매니저 1.17'
$runs = @(ConvertTo-EbRuns @('B|t1 Remove', 'F|a', 'S|s1|x', 'R|r1', 'junk', 'B|t2 Remove', 'S|s2'))
Eq 'runs: count'        $runs.Count 2
Eq 'runs: bar in text'  (@($runs[0].S) -join ';') 's1|x'
Eq 'runs: none'         @(ConvertTo-EbRuns @()).Count 0
Eq 'runs: joined'       ((Join-EbRuns $runs 'R' '처리' '-') -join ';') '처리 1 (t1 Remove):;r1;처리 2 (t2 Remove):;  (기록 없음: 도중에 끝남)'
Eq 'runs: nothing'      ((Join-EbRuns @() 'R' '처리' '-') -join ';') '-'

Write-Host ("{0} passed, {1} failed" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
exit 0
