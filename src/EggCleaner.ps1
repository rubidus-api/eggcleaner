<#
.SYNOPSIS
  eggcleaner (ALTools Cleaner) - tidy up ESTsoft ALTools and its leftovers on one
  Windows PC, for a clean reinstall or removal.

.DESCRIPTION
  Scan (default): lists ALTools programs, leftover folders, services, scheduled
  tasks, startup entries and shortcuts. Changes nothing.
  Remove: stops ALTools processes, runs each uninstaller silently, removes the
  leftovers, then scans again and reports what is still there.
  List: like Scan, but writes every item as JSON (-JsonOut) for the GUI.
  Report: changes nothing; writes one log file (the window's Save log button).
  Nothing is logged to a file unless it is asked for (-SaveLog, Report).
  ALYac (antivirus), other ESTsecurity products and suspect programs (names
  starting with AL/알) are never removed automatically. They are removed only
  when picked one by one in -SelectFile, with their own uninstall window (the
  same as Settings > Installed apps > Uninstall).

.PARAMETER Mode       Scan | Remove | List | Report
.PARAMETER SelectFile Remove only what this UTF-8 file lists, one per line:
                      P:<product key>  remove that ALTools product silently, with leftovers
                      K:<registry key path>  run that program's own uninstaller (with its UI)
.PARAMETER JsonOut    List mode: where to write the JSON.
.PARAMETER SaveLog    Write a log and a CSV into -LogDir at the end. Without it nothing is saved.
.PARAMETER LogFile    Append the log to this file instead, and write no CSV (used by tests).
.PARAMETER HistoryFile  Report mode: what this window did (the @@REC lines of its runs).
.PARAMETER ShowFind   List mode: print what is being looked for and what was found (the window shows it).
.PARAMETER AppVersion Report mode: the version to write in the log.
.PARAMETER Label      Name of this PC as written in the inventory (e.g. PC-01).
.PARAMETER LogDir     Where to write the CSV/text logs (default: logs\ beside the tool).
.PARAMETER Yes        Do not ask before removing.
.PARAMETER Interactive  Run uninstallers without silent switches (fallback).
.PARAMETER NoLeftovers  Only run uninstallers; keep folders, services, tasks, shortcuts.
.PARAMETER TimeoutSec Seconds to wait for each uninstaller (default 300).

  Exit codes: 0 clean, 1 something remains or failed, 2 usage/permission error,
  3010 clean but a reboot is needed (files were in use).
#>
[CmdletBinding()]
param(
    [ValidateSet('Scan', 'Remove', 'List', 'Report')] [string]$Mode = 'Scan',
    [string]$SelectFile = '',
    [string]$JsonOut = '',
    [string]$LogFile = '',
    [switch]$SaveLog,
    [string]$HistoryFile = '',
    [string]$AppVersion = '',
    [switch]$ShowFind,
    [string]$Label = '',
    [string]$LogDir = '',
    [switch]$Yes,
    [switch]$Interactive,
    [switch]$NoLeftovers,
    [int]$TimeoutSec = 300,
    [switch]$NoElevate,
    [switch]$PauseAtEnd,
    [string[]]$Install = @(),
    [string]$CancelFile = '',
    [ValidateSet('ko', 'en')] [string]$Lang = 'ko'
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'EggCleaner.Core.ps1')
$script:EbLang = $Lang

try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$script:RunId = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + $env:COMPUTERNAME
$script:Rows = New-Object System.Collections.ArrayList
$script:RebootNeeded = $false

if ([string]::IsNullOrWhiteSpace($LogDir)) { $LogDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'logs' }
$script:Saving = [bool]($SaveLog -or $LogFile)
$script:ReportDone = $false
# What this run did, in memory only: B begin, F found, R results, A recommended programs, S steps.
# The window reads it as @@REC lines and gives it back when the user saves the log.
$script:Rec = New-Object System.Collections.ArrayList

function Add-EbRec {
    param([string]$Part, [string[]]$Lines)
    foreach ($x in $Lines) {
        [void]$script:Rec.Add($Part + '|' + $x)
        # Steps reach the window as the lines it shows.
        if ($CancelFile -and $Part -ne 'S') { Write-Host ('@@REC|{0}|{1}' -f $Part, $x) }
    }
}
$script:ItemStatus = @{}     # registry key path -> last status of that program
$script:AltResults = @{}     # recommended program key -> result text

function Write-EbLog {
    param([string]$Message, [string]$Color = 'Gray')
    $line = '{0} {1}' -f (Get-Date -Format 'HH:mm:ss'), $Message
    Write-Host $line -ForegroundColor $Color
    Add-EbRec 'S' @($line)
}

function Add-EbRow {
    param([string]$Phase, $Item, [string]$Action, [string]$Status, [string]$Detail = '')
    if ($Phase -eq 'Remove' -and $Item.Kind -eq 'Program' -and $Item.Ref) { $script:ItemStatus[[string]$Item.Ref.KeyPath] = $Status }
    [void]$script:Rows.Add([pscustomobject]@{
        RunId    = $script:RunId
        Time     = (Get-Date -Format 's')
        Computer = $env:COMPUTERNAME
        Label    = $Label
        Phase    = $Phase
        Kind     = $Item.Kind
        Product  = $Item.Product
        Class    = $Item.Class
        Name     = $Item.Name
        Version  = $Item.Version
        Location = $Item.Location
        Action   = $Action
        Status   = $Status
        Detail   = $Detail
    })
}

function Test-EbAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function New-EbItem {
    param($Kind, $Product, $Class, $Name, $Version, $Location, $Ref)
    [pscustomobject]@{ Kind = $Kind; Product = $Product; Class = $Class; Name = $Name
                       Version = $Version; Location = $Location; Ref = $Ref }
}

# ---------- discovery ----------

function Get-EbUserHives {
    Get-ChildItem -Path 'Registry::HKEY_USERS' -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -match '^S-1-5-21-[\d\-]+$' } |
        ForEach-Object { 'Registry::HKEY_USERS\' + $_.PSChildName }
}

function Get-EbUninstallRoots {
    $roots = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
               'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')
    foreach ($h in Get-EbUserHives) {
        $roots += "$h\Software\Microsoft\Windows\CurrentVersion\Uninstall"
        $roots += "$h\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
    }
    $roots
}

# ---------- alternatives (installed after removal; owner's list in Get-EbAlternatives) ----------

# Display names of every installed program (all uninstall roots, not limited to the test scope).
function Get-EbInstalledNames {
    foreach ($root in Get-EbUninstallRoots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        foreach ($k in Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue) {
            $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
            if ($p -and $p.PSObject.Properties['DisplayName']) { [string]$p.DisplayName }
        }
    }
}

# The installed version of an alternative (its uninstall entry's DisplayVersion), '' when not installed.
function Get-EbAltInstalledVersion {
    param($Alt)
    foreach ($root in Get-EbUninstallRoots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        foreach ($k in Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue) {
            $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
            if ($p -and $p.PSObject.Properties['DisplayName'] -and [string]$p.DisplayName -match $Alt.Installed) {
                if ($p.PSObject.Properties['DisplayVersion'] -and [string]$p.DisplayVersion) { return [string]$p.DisplayVersion }
                $v = Get-EbVersionFromName ([string]$p.DisplayName)
                return $(if ($v) { $v } else { '?' })
            }
        }
    }
    return ''
}

function Test-EbAltInstalled {
    param($Alt, $Names)
    if ($Alt.Key -eq 'Edge') {
        return [bool](@("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") |
                      Where-Object { $_ -and (Test-Path -LiteralPath $_) })
    }
    return [bool](@($Names | Where-Object { $_ -match $Alt.Installed }).Count)
}

function New-EbWebClient {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $w = New-Object Net.WebClient
    $w.Headers['User-Agent'] = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) eggcleaner'
    return $w
}

# The https address of the latest installer, by the catalog's Source.
function Resolve-EbAltUrl {
    param($Alt)
    $script:ResolvedVersion = ''
    switch ($Alt.Source) {
        'Url' { return $Alt.Url }
        'Page' {
            $html = (New-EbWebClient).DownloadString($Alt.Url)
            $m = [regex]::Match($html, $Alt.Pattern)
            if (-not $m.Success) { throw (T "설치 파일 주소를 찾지 못함: $($Alt.Url)" "Installer address not found: $($Alt.Url)") }
            return $Alt.Base + $m.Value
        }
        'GithubTag' {
            $r = [Net.HttpWebRequest]::Create("https://github.com/$($Alt.Repo)/releases/latest")
            $r.Method = 'HEAD'; $r.AllowAutoRedirect = $false; $r.UserAgent = 'eggcleaner'; $r.Timeout = 30000
            $resp = $r.GetResponse(); $loc = [string]$resp.Headers['Location']; $resp.Close()
            $tag = ($loc -split '/tag/')[-1]
            $ver = Get-EbTagVersion $tag
            if (-not $ver) { throw (T "최신 판을 찾지 못함: $($Alt.Repo)" "Latest version not found: $($Alt.Repo)") }
            $script:ResolvedVersion = $ver
            return "https://github.com/$($Alt.Repo)/releases/download/$tag/" + (Format-EbAssetName $Alt.Asset $ver)
        }
        'GithubApi' {
            $json = (New-EbWebClient).DownloadString("https://api.github.com/repos/$($Alt.Repo)/releases/latest") | ConvertFrom-Json
            $a = @($json.assets | Where-Object { $_.name -match $Alt.Pattern } | Select-Object -First 1)
            if ($a.Count -eq 0) { throw (T "설치 파일을 찾지 못함: $($Alt.Repo)" "Installer not found: $($Alt.Repo)") }
            $script:ResolvedVersion = Get-EbVersionFromName ([string]$a[0].name)
            return [string]$a[0].browser_download_url
        }
        default { return '' }
    }
}

# Download and check one alternative. Returns the file path; throws with a Korean reason.
function Get-EbAltInstaller {
    param($Alt, [string]$Dir)
    $url = Resolve-EbAltUrl $Alt
    if (-not (Test-EbHttpsUrl $url)) { throw (T "https 주소가 아님: $url" "Not an https address: $url") }
    $unsigned = [string]::IsNullOrWhiteSpace($Alt.Signer)
    if ($unsigned -and -not (Test-EbOfficialUrl $url $Alt.Hosts)) { throw (T "공식 주소가 아님: $url" "Not an official address: $url") }
    $inner = [string](@($Alt.PSObject.Properties | Where-Object { $_.Name -eq 'Inner' } | ForEach-Object { $_.Value }) + @(''))[0]
    $file = Join-Path $Dir ($Alt.Key + $(if ($inner) { '.zip' } elseif ($Alt.Args -eq 'msi') { '.msi' } else { '.exe' }))
    Write-EbLog ((T "  내려받는 중: {0} (약 {1} MB) {2}" "  Downloading: {0} (about {1} MB) {2}") -f $Alt.Label, $Alt.SizeMB, ([Uri]$url).Host)
    try { Save-EbUrl $url $file $Alt.Label }
    catch { Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue; throw }
    if ($inner) {
        # A zip around the installer (Paint.NET): the installer inside is what is signed and run.
        $out = Join-Path $Dir ($Alt.Key + '-zip')
        Remove-Item -LiteralPath $out -Recurse -Force -ErrorAction SilentlyContinue
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($file, $out)
        Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
        $found = @(Get-ChildItem -LiteralPath $out -Recurse -File | Where-Object { $_.Name -match $inner } | Select-Object -First 1)
        if ($found.Count -eq 0) { throw (T "압축 안에서 설치 파일을 찾지 못함: $($Alt.Label)" "No installer found inside the archive: $($Alt.Label)") }
        $file = $found[0].FullName
    }
    if ($unsigned) {
        Write-EbLog ((T "  서명 없이 배포되는 프로그램: {0} (공식 주소 {1}에서만 받음)" "  Published unsigned: {0} (downloaded only from its official address {1})") -f $Alt.Label, ([Uri]$url).Host) 'Yellow'
        return $file
    }
    $sig = Get-AuthenticodeSignature -LiteralPath $file
    $subject = if ($sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { '' }
    if (-not (Test-EbSignerMatch ([string]$sig.Status) $subject $Alt.Signer)) {
        Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
        throw ((T "서명을 확인하지 못함 (상태 {0}, 서명자 '{1}')" "Signature not verified (status {0}, signer '{1}')") -f $sig.Status, $subject)
    }
    $cn = [regex]::Match($subject, 'CN=([^,]+)'); $who = if ($cn.Success) { $cn.Groups[1].Value } else { $subject }
    Write-EbLog ((T "  서명 확인: {0} - {1}" "  Signature checked: {0} - {1}") -f $Alt.Label, $who) 'Green'
    return $file
}

# Run one checked installer silently and confirm its uninstall entry appeared.
# Microsoft Edge as the PDF viewer once ALPDF is gone (sandbox r8: after the ALPDF association
# was cleared, a .pdf opened in Edge). The machine-wide default of .pdf is set to Edge's ProgID
# only when it is empty; a user's own choice (UserChoice) is never written: Windows protects it.
function Set-EbPdfToEdge {
    $root = @(Get-EbClassRoots)[0]
    $progs = $root.Base.OpenSubKey($root.Path)
    $edge = $progs -and ($progs.GetSubKeyNames() -contains 'MSEdgePDF')
    if (-not $edge) { $script:AltResults['Edge'] = T 'PDF 연결을 찾지 못함' 'PDF association not found'; Write-EbLog (T '  PDF 보기: Microsoft Edge의 PDF 연결을 찾지 못했습니다. PDF를 처음 열 때 Edge를 고르세요.' '  PDF viewer: Microsoft Edge''s PDF association was not found. Choose Edge when you first open a PDF.') 'Yellow'; return }
    $k = $root.Base.CreateSubKey($root.Path + '\.pdf')
    $cur = [string]$k.GetValue('')
    if ([string]::IsNullOrEmpty($cur)) { $k.SetValue('', 'MSEdgePDF'); $script:AltResults['Edge'] = T 'PDF가 Edge로 열리게 함' 'PDF files now open with Edge'; Write-EbLog (T '  PDF 보기: Microsoft Edge로 열리게 했습니다.' '  PDF viewer: PDF files now open with Microsoft Edge.') 'Green' }
    elseif ($cur -eq 'MSEdgePDF') { $script:AltResults['Edge'] = T 'PDF가 이미 Edge로 열림' 'PDF files already open with Edge'; Write-EbLog (T '  PDF 보기: 이미 Microsoft Edge로 열립니다.' '  PDF viewer: PDF files already open with Microsoft Edge.') 'Green' }
    else { $script:AltResults['Edge'] = (T '다른 프로그램({0})으로 연결되어 그대로 둠' 'PDF files open with another program ({0}); left as it is') -f $cur; Write-EbLog ((T "  PDF 보기: 다른 프로그램({0})으로 연결되어 있어 그대로 둡니다." "  PDF viewer: PDF files open with another program ({0}); left as it is.") -f $cur) 'DarkGray' }
    $k.Close()
}

function Install-EbAlternative {
    param($Alt, [string]$File)
    if ($Alt.Args -eq 'msi') {
        $p = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\msiexec.exe') -ArgumentList ('/i "{0}" /qn /norestart' -f $File) -PassThru
    } else {
        $p = Start-Process -FilePath $File -ArgumentList $Alt.Args -PassThru
    }
    $limit = [Math]::Max(1200, $TimeoutSec) * 1000
    if (-not $p.WaitForExit($limit)) { return (T "시간 초과" "timed out") }
    $code = $p.ExitCode
    if ($code -eq 3010 -or $code -eq 1641) { $script:RebootNeeded = $true; $code = 0 }
    if ($code -ne 0) { return (T "종료 코드 $code" "exit code $code") }
    for ($i = 0; $i -lt 15; $i++) {
        if (Test-EbAltInstalled $Alt @(Get-EbInstalledNames)) { return '' }
        Start-Sleep -Seconds 2
    }
    return (T '설치 정보가 생기지 않음' 'no install entry appeared')
}

# ---------- progress and cancel (the window shows a bar and a Stop button) ----------

$script:StepDone = 0
$script:StepTotal = 0
$script:Cancelled = $false

# One line the window reads to move its progress bar; other callers just see it in the log.
function Step-EbProgress {
    param([string]$Text, [switch]$NoCount)
    if (-not $NoCount) { $script:StepDone++ }
    if ($script:StepDone -gt $script:StepTotal) { $script:StepTotal = $script:StepDone }
    # Only the window (which passes -CancelFile) reads these; a console run is not cluttered.
    if ($CancelFile) { Write-Host ("@@PROGRESS|{0}|{1}|{2}" -f $script:StepDone, $script:StepTotal, $Text) }
}

# True once the window asked to stop: the item in hand is finished, nothing new is started.
function Test-EbCancel {
    if (-not $script:Cancelled -and $CancelFile -and (Test-Path -LiteralPath $CancelFile)) {
        $script:Cancelled = $true
        Write-EbLog (T '중단 요청을 받았습니다. 지금 하던 항목까지만 마칩니다.' 'Stop requested. Finishing the current item only.') 'Yellow'
    }
    return $script:Cancelled
}

# Download in pieces: a stalled connection times out, and a stop request ends it between pieces.
function Save-EbUrl {
    param([string]$Url, [string]$File, [string]$Label)
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $req = [Net.HttpWebRequest]::Create($Url)
    $req.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) eggcleaner'
    $req.Timeout = 30000; $req.ReadWriteTimeout = 60000; $req.AllowAutoRedirect = $true
    $resp = $req.GetResponse()
    try {
        $total = $resp.ContentLength
        $in = $resp.GetResponseStream(); $out = [IO.File]::Create($File)
        try {
            $buf = New-Object byte[] 1048576; $got = [long]0; $next = 0
            while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
                $out.Write($buf, 0, $n); $got += $n
                if (Test-EbCancel) { throw (T '중단됨' 'stopped') }
                if ($total -gt 0) {
                    $pct = [int](100 * $got / $total)
                    if ($pct -ge $next) { Step-EbProgress ((T "내려받는 중: {0} {1}%" "Downloading: {0} {1}%") -f $Label, $pct) -NoCount; $next = $pct + 10 }
                }
            }
        } finally { $out.Close(); $in.Close() }
    } finally { $resp.Close() }
}

function Get-EbUninstallItems {
    foreach ($root in Get-EbUninstallRoots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        foreach ($k in Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue) {
            if (-not (Test-EbInScope $k.PSChildName)) { continue }
            $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
            if (-not $p) { continue }
            $dn = ''; $pub = ''
            if ($p.PSObject.Properties['DisplayName']) { $dn = [string]$p.DisplayName }
            if ($p.PSObject.Properties['Publisher']) { $pub = [string]$p.Publisher }
            $hint = ''
            if ($p.PSObject.Properties['UninstallString']) { $hint += [string]$p.UninstallString + ' ' }
            if ($p.PSObject.Properties['InstallLocation']) { $hint += [string]$p.InstallLocation }
            $class = Get-EbEntryClass $dn $pub $hint
            if ($class -eq 'Ignore') { continue }
            # Installed apps hides system components; so does the suspect list.
            if ($class -eq 'Suspect' -and $p.PSObject.Properties['SystemComponent'] -and $p.SystemComponent -eq 1) { continue }
            $entry = [pscustomobject]@{
                KeyName = $k.PSChildName; KeyPath = $k.PSPath
                UninstallString = $(if ($p.PSObject.Properties['UninstallString']) { [string]$p.UninstallString } else { '' })
                QuietUninstallString = $(if ($p.PSObject.Properties['QuietUninstallString']) { [string]$p.QuietUninstallString } else { '' })
                WindowsInstaller = $(if ($p.PSObject.Properties['WindowsInstaller']) { $p.WindowsInstaller } else { 0 })
                InstallLocation = $(if ($p.PSObject.Properties['InstallLocation']) { [string]$p.InstallLocation } else { '' })
                Publisher = $pub
                InstallDate = $(if ($p.PSObject.Properties['InstallDate']) { [string]$p.InstallDate } else { '' })
            }
            $ver = ''
            if ($p.PSObject.Properties['DisplayVersion']) { $ver = [string]$p.DisplayVersion }
            $prodKey = if ($class -eq 'Extra') { Resolve-EbExtra $dn $pub } else { Resolve-EbProductName $dn }
            New-EbItem 'Program' $prodKey $class $dn $ver $entry.UninstallString $entry
        }
    }
}

# Folder bases. Test-only: EGG_TEST_SANDBOX=<dir> replaces every base with
# <dir>\pf, pf86, pd, pub and users (Windows resets %ProgramFiles% per process,
# so redirecting the environment variables is not enough).
function Get-EbBase {
    param([string]$Name)
    $sb = $env:EGG_TEST_SANDBOX
    if ($sb) {
        $map = @{ PF = 'pf'; PF86 = 'pf86'; PD = 'pd'; Public = 'pub'; Users = 'users'; CF86 = 'cf86'; Sys = 'sys32'; SysX86 = 'syswow' }
        return (Join-Path $sb $map[$Name])
    }
    switch ($Name) {
        'PF'     { return $env:ProgramFiles }
        'PF86'   { return ${env:ProgramFiles(x86)} }
        'PD'     { return $env:ProgramData }
        'Public' { return $env:PUBLIC }
        'Users'  { return (Join-Path $env:SystemDrive 'Users') }
        'CF86'   { return ${env:CommonProgramFiles(x86)} }
        'Sys'    { return [Environment]::GetFolderPath('System') }
        'SysX86' { return [Environment]::GetFolderPath('SystemX86') }
    }
}

function Get-EbUsersRoot { Get-EbBase 'Users' }

function Get-EbFolderRoots {
    $r = @()
    foreach ($base in @((Get-EbBase 'PF'), (Get-EbBase 'PF86'), (Get-EbBase 'PD'))) {
        if ($base) { $r += (Join-Path $base 'ESTsoft') }
    }
    foreach ($u in Get-ChildItem -LiteralPath (Get-EbUsersRoot) -Directory -Force -ErrorAction SilentlyContinue) {
        foreach ($sub in @('AppData\Roaming', 'AppData\Local', 'AppData\LocalLow')) {
            $r += (Join-Path (Join-Path $u.FullName $sub) 'ESTsoft')
        }
    }
    $r | Select-Object -Unique
}

function Get-EbFolderItems {
    $roots = @(Get-EbFolderRoots)
    foreach ($root in $roots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        foreach ($d in Get-ChildItem -LiteralPath $root -Directory -Force -ErrorAction SilentlyContinue) {
            if (Test-EbProtected $d.Name) { continue }
            $key = Resolve-EbProductName $d.Name
            $class = 'Unlisted'
            if ($key) { $class = 'Target' }
            New-EbItem 'Folder' $key $class $d.Name '' $d.FullName $roots
        }
    }
}

function Get-EbServiceItems {
    Get-CimInstance -ClassName Win32_Service -ErrorAction SilentlyContinue |
        Where-Object { (Test-EbEstsoftPath ([string]$_.PathName)) -and (Test-EbInScope $_.Name) } |
        ForEach-Object {
            $key = Resolve-EbProductFromPath ([string]$_.PathName)
            $class = 'Unlisted'; if ($key) { $class = 'Target' }
            New-EbItem 'Service' $key $class $_.Name '' ([string]$_.PathName) $_.Name
        }
}

function Get-EbTaskItems {
    if (-not (Get-Command Get-ScheduledTask -ErrorAction SilentlyContinue)) { return }
    foreach ($t in Get-ScheduledTask -ErrorAction SilentlyContinue) {
        foreach ($a in @($t.Actions)) {
            $exe = ''
            if ($a.PSObject.Properties['Execute']) { $exe = [string]$a.Execute }
            if (-not (Test-EbEstsoftPath $exe)) { continue }
            if (-not (Test-EbInScope $t.TaskName)) { continue }
            $key = Resolve-EbProductFromPath $exe
            $class = 'Unlisted'; if ($key) { $class = 'Target' }
            New-EbItem 'Task' $key $class ($t.TaskPath + $t.TaskName) '' $exe $t
            break
        }
    }
}

function Get-EbRunItems {
    $keys = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run',
              'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run')
    foreach ($h in Get-EbUserHives) { $keys += "$h\Software\Microsoft\Windows\CurrentVersion\Run" }
    foreach ($k in $keys) {
        if (-not (Test-Path -LiteralPath $k)) { continue }
        $p = Get-ItemProperty -LiteralPath $k -ErrorAction SilentlyContinue
        if (-not $p) { continue }
        foreach ($prop in $p.PSObject.Properties) {
            if ($prop.Name -like 'PS*') { continue }
            $v = [string]$prop.Value
            if (-not (Test-EbEstsoftPath $v)) { continue }
            if (-not (Test-EbInScope $prop.Name)) { continue }
            $key = Resolve-EbProductFromPath $v
            $class = 'Unlisted'; if ($key) { $class = 'Target' }
            New-EbItem 'Startup' $key $class $prop.Name '' $v ([pscustomobject]@{ Key = $k; Value = $prop.Name })
        }
    }
}

function Get-EbShortcutItems {
    $dirs = @((Join-Path (Get-EbBase 'Public') 'Desktop'),
              (Join-Path (Get-EbBase 'PD') 'Microsoft\Windows\Start Menu\Programs'))
    foreach ($u in Get-ChildItem -LiteralPath (Get-EbUsersRoot) -Directory -Force -ErrorAction SilentlyContinue) {
        $dirs += (Join-Path $u.FullName 'Desktop')
        $dirs += (Join-Path $u.FullName 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs')
        $dirs += (Join-Path $u.FullName 'AppData\Roaming\Microsoft\Internet Explorer\Quick Launch')
    }
    $shell = New-Object -ComObject WScript.Shell
    $seen = @{}
    foreach ($d in $dirs) {
        $norm = $d.TrimEnd('\').ToLowerInvariant()
        if ($seen.ContainsKey($norm)) { continue }
        $seen[$norm] = $true
        if (-not (Test-Path -LiteralPath $d)) { continue }
        foreach ($f in Get-ChildItem -LiteralPath $d -Filter *.lnk -Recurse -Force -ErrorAction SilentlyContinue) {
            $target = ''
            try { $target = [string]$shell.CreateShortcut($f.FullName).TargetPath } catch { }
            if (-not (Test-EbEstsoftPath $target)) { continue }
            if (-not (Test-EbInScope $f.Name)) { continue }
            $key = Resolve-EbProductFromPath $target
            $class = 'Unlisted'; if ($key) { $class = 'Target' }
            New-EbItem 'Shortcut' $key $class $f.Name '' $f.FullName $target
        }
    }
}

# Settings keys under Software\ESTsoft (machine, 32-bit view and every loaded user).
function Get-EbRegistryRoots {
    if ($env:EGG_TEST_SANDBOX) { return @('HKCU:\Software\EggTest\Reg\ESTsoft', 'HKCU:\Software\EggTest\Reg32\ESTsoft') }
    $r = @('HKLM:\SOFTWARE\ESTsoft', 'HKLM:\SOFTWARE\WOW6432Node\ESTsoft')
    foreach ($h in Get-EbUserHives) { $r += "$h\Software\ESTsoft"; $r += "$h\Software\WOW6432Node\ESTsoft" }
    $r
}

function Get-EbRegistryItems {
    foreach ($root in Get-EbRegistryRoots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        foreach ($k in Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue) {
            if (Test-EbProtected $k.PSChildName) { continue }
            $key = Resolve-EbProductName $k.PSChildName
            $class = 'Unlisted'; if ($key) { $class = 'Target' }
            New-EbItem 'Registry' $key $class $k.PSChildName '' ($root + '\' + $k.PSChildName) $k.PSPath
        }
    }
}

# Classes roots: machine and each loaded user's own classes hive, as .NET keys.
function Get-EbClassRoots {
    if ($env:EGG_TEST_SANDBOX) {
        return @([pscustomobject]@{ Base = [Microsoft.Win32.Registry]::CurrentUser; Path = 'Software\EggTest\Classes'; Show = 'HKCU\Software\EggTest\Classes' })
    }
    $r = @([pscustomobject]@{ Base = [Microsoft.Win32.Registry]::LocalMachine; Path = 'SOFTWARE\Classes'; Show = 'HKLM\SOFTWARE\Classes' })
    foreach ($sid in [Microsoft.Win32.Registry]::Users.GetSubKeyNames()) {
        if ($sid -match '^S-1-5-21-[\d\-]+_Classes$') {
            $r += [pscustomobject]@{ Base = [Microsoft.Win32.Registry]::Users; Path = $sid; Show = 'HKU\' + $sid }
        }
    }
    $r
}

# ALTools ProgIDs, and file extensions whose default still names an ALTools ProgID.
function Get-EbAssociationItems {
    foreach ($cr in Get-EbClassRoots) {
        $root = $cr.Base.OpenSubKey($cr.Path)
        if (-not $root) { continue }
        try {
            foreach ($name in $root.GetSubKeyNames()) {
                if ($name.StartsWith('.')) {
                    $sub = $root.OpenSubKey($name)
                    if (-not $sub) { continue }
                    $v = [string]$sub.GetValue('')
                    $sub.Close()
                    $key = Resolve-EbProgId $v
                    if ($key) {
                        New-EbItem 'Association' $key 'Target' ("{0} -> {1}" -f $name, $v) '' ($cr.Show + '\' + $name) `
                            ([pscustomobject]@{ Type = 'ext'; Root = $cr; Name = $name; ProgId = $v })
                    }
                } else {
                    $key = Resolve-EbProgId $name
                    if ($key) {
                        New-EbItem 'Association' $key 'Target' $name '' ($cr.Show + '\' + $name) `
                            ([pscustomobject]@{ Type = 'progid'; Root = $cr; Name = $name; ProgId = $name })
                    }
                }
            }
        } finally { $root.Close() }
    }
}

function Get-EbProcessItems {
    Get-Process -ErrorAction SilentlyContinue | ForEach-Object {
        $path = ''
        try { $path = [string]$_.Path } catch { }
        if ((Test-EbEstsoftPath $path) -and (Test-EbInScope $_.ProcessName)) {
            $key = Resolve-EbProductFromPath $path
            $class = 'Unlisted'; if ($key) { $class = 'Target' }
            New-EbItem 'Process' $key $class $_.ProcessName '' $path $_.Id
        }
    }
}

# VirtualBox Extension Pack (PUEL): it has no entry in Installed apps; it is a folder under
# VirtualBox's ExtensionPacks. Listed for review with its version, never removed by the tool.
function Get-EbExtPackItems {
    $dirs = @()
    if (-not $env:EGG_TEST_SANDBOX) {
        $reg = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Oracle\VirtualBox' -ErrorAction SilentlyContinue
        if ($reg -and $reg.PSObject.Properties['InstallDir'] -and $reg.InstallDir) { $dirs += [string]$reg.InstallDir }
    }
    $dirs += (Join-Path (Get-EbBase 'PF') 'Oracle\VirtualBox')
    foreach ($d in @($dirs | ForEach-Object { $_.TrimEnd('\') } | Select-Object -Unique)) {
        $ep = Join-Path $d 'ExtensionPacks'
        if (-not (Test-Path -LiteralPath $ep)) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $ep -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^Oracle_(VM_)?VirtualBox_Extension_Pack$' })) {
            $name = 'Oracle VirtualBox Extension Pack'; $ver = ''
            $xml = Join-Path $f.FullName 'ExtPack.xml'
            if (Test-Path -LiteralPath $xml) {
                $t = [IO.File]::ReadAllText($xml)
                $m = [regex]::Match($t, '<Name>([^<]+)</Name>'); if ($m.Success) { $name = $m.Groups[1].Value.Trim() }
                $m = [regex]::Match($t, '<Version[^>]*>([^<]+)</Version>'); if ($m.Success) { $ver = $m.Groups[1].Value.Trim() }
            }
            $entry = [pscustomobject]@{ KeyName = ''; KeyPath = 'ExtPack:' + $f.FullName; UninstallString = ''; QuietUninstallString = ''
                                        WindowsInstaller = 0; InstallLocation = $f.FullName; Publisher = 'Oracle Corporation'; InstallDate = '' }
            New-EbItem 'Program' 'VBoxExtPack' 'Extra' $name $ver $f.FullName $entry
        }
    }
}

# ---------- GOM programs and ad programs: traces named per program (R9) ----------

# Full paths of a program's trace folders (U: once for every user profile).
function Get-EbTraceDirs {
    param([string[]]$Tokens)
    foreach ($t in @($Tokens)) {
        $x = Split-EbTrace $t
        if (-not $x -or $x.Base -eq 'LM') { continue }
        if ($x.Base -eq 'U') {
            foreach ($u in Get-ChildItem -LiteralPath (Get-EbUsersRoot) -Directory -Force -ErrorAction SilentlyContinue) { Join-Path $u.FullName $x.Rel }
        } else {
            $b = Get-EbBase $x.Base
            if ($b) { Join-Path $b $x.Rel }
        }
    }
}

# Registry paths of a program's trace keys: LM: HKLM, U: every loaded user. Test-only: under
# HKCU\Software\EggTest\LM and ...\U.
function Get-EbTraceKeys {
    param([string[]]$Tokens)
    foreach ($t in @($Tokens)) {
        $x = Split-EbTrace $t
        if (-not $x -or ($x.Base -ne 'LM' -and $x.Base -ne 'U')) { continue }
        if ($env:EGG_TEST_SANDBOX) { 'HKCU:\Software\EggTest\' + $x.Base + '\' + $x.Rel; continue }
        if ($x.Base -eq 'LM') { 'HKLM:\' + $x.Rel }
        else { foreach ($h in Get-EbUserHives) { $h + '\' + $x.Rel } }
    }
}

function Get-EbTraceTasks {
    param([string[]]$Patterns)
    if (@($Patterns).Count -eq 0 -or -not (Get-Command Get-ScheduledTask -ErrorAction SilentlyContinue)) { return }
    foreach ($t in @(Get-ScheduledTask -ErrorAction SilentlyContinue)) {
        foreach ($p in @($Patterns)) { if (Test-EbTraceName $t.TaskName $p) { $t; break } }
    }
}

function Get-EbTraceServices {
    param([string[]]$Patterns)
    if (@($Patterns).Count -eq 0) { return }
    foreach ($v in @(Get-CimInstance -ClassName Win32_Service -ErrorAction SilentlyContinue)) {
        foreach ($p in @($Patterns)) { if (Test-EbTraceName ([string]$v.Name) $p) { $v; break } }
    }
}

# Startup values by name: machine Run keys and every loaded user's.
function Get-EbTraceRun {
    param([string[]]$Patterns)
    if (@($Patterns).Count -eq 0) { return }
    $keys = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run')
    foreach ($h in Get-EbUserHives) { $keys += "$h\Software\Microsoft\Windows\CurrentVersion\Run" }
    foreach ($k in $keys) {
        $p = Get-ItemProperty -LiteralPath $k -ErrorAction SilentlyContinue
        if (-not $p) { continue }
        foreach ($prop in $p.PSObject.Properties) {
            if ($prop.Name -like 'PS*') { continue }
            foreach ($pat in @($Patterns)) { if (Test-EbTraceName $prop.Name $pat) { [pscustomobject]@{ Key = $k; Value = $prop.Name }; break } }
        }
    }
}

# Shopping links: .url files on the desktops and in the Favorites folders that go to an ad
# redirector with GOM's icon (Test-EbShopUrl), and the icons themselves in System32/SysWOW64.
function Get-EbShopUrlFiles {
    $dirs = @((Join-Path (Get-EbBase 'Public') 'Desktop'))
    foreach ($u in Get-ChildItem -LiteralPath (Get-EbUsersRoot) -Directory -Force -ErrorAction SilentlyContinue) {
        $dirs += (Join-Path $u.FullName 'Desktop'); $dirs += (Join-Path $u.FullName 'Favorites')
    }
    foreach ($d in $dirs) {
        if (-not (Test-Path -LiteralPath $d)) { continue }
        foreach ($f in Get-ChildItem -LiteralPath $d -Filter *.url -Recurse -Force -ErrorAction SilentlyContinue) {
            $text = ''
            try { $text = [IO.File]::ReadAllText($f.FullName) } catch { continue }
            $u = Read-EbUrlFile $text
            if (Test-EbShopUrl $u.Url $u.IconFile) { $f.FullName }
        }
    }
}

function Get-EbTraceSysFiles {
    param([string[]]$Names)
    foreach ($b in @((Get-EbBase 'Sys'), (Get-EbBase 'SysX86')) | Select-Object -Unique) {
        if (-not $b) { continue }
        foreach ($n in @($Names)) { $f = Join-Path $b $n; if (Test-Path -LiteralPath $f -PathType Leaf) { $f } }
    }
}

# A GOM program's install folder when it sits right under a GOM vendor folder (any version).
function Get-EbGomInstallDir {
    param($Entry)
    if (-not $Entry) { return $null }
    $loc = [string]$Entry.InstallLocation
    if (-not $loc) {
        $s = Split-EbCommandLine ([string]$Entry.UninstallString)
        if ($s -and $s.File) { $loc = Split-Path -Parent ([Environment]::ExpandEnvironmentVariables($s.File)) }
    }
    if (-not $loc) { return $null }
    $loc = $loc.Trim().Trim('"').TrimEnd('\')
    $parent = Split-Path -Parent $loc
    foreach ($b in @((Get-EbBase 'PF'), (Get-EbBase 'PF86'))) {
        if ($b -and $parent -ieq (Join-Path $b 'GOM')) { return $loc }
    }
    return $null
}

# What is left of a program's traces now (folders, keys, tasks, services, startup values, links, icons).
function Get-EbTracesPresent {
    param($Extra, [string[]]$MoreDirs = @())
    $t = Get-EbX $Extra 'Traces' $null
    if (-not $t) { return @() }
    $r = @()
    foreach ($d in @(@(Get-EbTraceDirs $t.Dirs) + @($MoreDirs) | Where-Object { $_ } | Select-Object -Unique)) {
        if (Test-Path -LiteralPath $d) { $r += [pscustomobject]@{ Kind = 'Folder'; Path = $d; Ref = $null } }
    }
    foreach ($k in @(Get-EbTraceKeys $t.Keys)) { if (Test-Path -LiteralPath $k) { $r += [pscustomobject]@{ Kind = 'Registry'; Path = $k; Ref = $null } } }
    foreach ($x in @(Get-EbTraceTasks $t.Tasks)) { $r += [pscustomobject]@{ Kind = 'Task'; Path = $x.TaskPath + $x.TaskName; Ref = $x } }
    foreach ($x in @(Get-EbTraceServices $t.Services)) { $r += [pscustomobject]@{ Kind = 'Service'; Path = [string]$x.Name; Ref = $x } }
    foreach ($x in @(Get-EbTraceRun $t.Run)) { $r += [pscustomobject]@{ Kind = 'Startup'; Path = $x.Key + '\' + $x.Value; Ref = $x } }
    if ($t.Urls) { foreach ($f in @(Get-EbShopUrlFiles)) { $r += [pscustomobject]@{ Kind = 'Link'; Path = $f; Ref = $null } } }
    foreach ($f in @(Get-EbTraceSysFiles $t.SysFiles)) { $r += [pscustomobject]@{ Kind = 'File'; Path = $f; Ref = $null } }
    return $r
}

# Ad programs without an uninstall entry (TabService, shopping links): one Program row when any
# of their traces is there, removed by deleting those traces.
function Get-EbTraceItems {
    foreach ($x in @(Get-EbExtras | Where-Object { Get-EbX $_ 'NoEntry' $false })) {
        $left = @(Get-EbTracesPresent $x)
        if ($left.Count -eq 0) { continue }
        $entry = [pscustomobject]@{ KeyName = ''; KeyPath = 'Trace:' + $x.Key; UninstallString = ''; QuietUninstallString = ''
                                    WindowsInstaller = 0; InstallLocation = [string]$left[0].Path; Publisher = ''; InstallDate = '' }
        New-EbItem 'Program' $x.Key 'Extra' ([string]$x.Label) '' ([string]$left[0].Path) $entry
    }
}

# Deletes a picked program's traces: running copies, tasks, services and startup values first,
# then links into its folders, the folders, its keys, its shopping links and icons. Each step
# gets a row; true when nothing is left.
function Remove-EbTraces {
    param($Item, $Extra)
    $more = @()
    if ((Get-EbX $Extra 'Group') -eq 'GOM') { $gd = Get-EbGomInstallDir $Item.Ref; if ($gd) { $more += $gd } }
    $left = @(Get-EbTracesPresent $Extra $more)
    if ($left.Count -eq 0) { return $true }
    Write-EbLog ((T "  {0}: 남은 흔적 {1}개 지우기" "  {0}: removing {1} traces") -f $Item.Name, $left.Count)
    $dirs = @($left | Where-Object { $_.Kind -eq 'Folder' } | ForEach-Object { $_.Path.TrimEnd('\') + '\' })
    foreach ($p in @(Get-Process -ErrorAction SilentlyContinue)) {
        $path = ''; try { $path = [string]$p.Path } catch { }
        if (-not $path) { continue }
        foreach ($d in $dirs) { if ($path.StartsWith($d, [StringComparison]::OrdinalIgnoreCase)) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; break } }
    }
    $order = @{ Task = 1; Service = 2; Startup = 3; Link = 4; Folder = 5; Registry = 6; File = 7 }
    foreach ($t in @($left | Sort-Object { $order[$_.Kind] })) {
        $ok = $true; $why = ''
        try {
            switch ($t.Kind) {
                'Task'     { Unregister-ScheduledTask -TaskName $t.Ref.TaskName -TaskPath $t.Ref.TaskPath -Confirm:$false -ErrorAction Stop }
                'Service'  { Stop-Service -Name $t.Path -Force -ErrorAction SilentlyContinue; $o = & sc.exe delete $t.Path 2>&1; if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 1072) { $ok = $false; $why = ($o -join ' ') } }
                'Startup'  { Remove-ItemProperty -LiteralPath $t.Ref.Key -Name $t.Ref.Value -ErrorAction Stop }
                'Registry' { Remove-Item -LiteralPath $t.Path -Recurse -Force -ErrorAction Stop }
                default    { Remove-Item -LiteralPath $t.Path -Recurse -Force -ErrorAction Stop }
            }
        } catch { $ok = $false; $why = $_.Exception.Message }
        if ($ok -and $t.Kind -ne 'Task' -and $t.Kind -ne 'Service' -and $t.Kind -ne 'Startup' -and (Test-Path -LiteralPath $t.Path)) { $ok = $false; $why = 'still there' }
        $ti = New-EbItem $t.Kind $Item.Product 'Extra' $t.Path '' $t.Path $null
        if ($ok) { Write-EbLog ((T "  지움: {0} {1}" "  Removed: {0} {1}") -f $t.Kind, $t.Path) } else { Write-EbLog ((T "  지우지 못함: {0} {1} ({2})" "  Not removed: {0} {1} ({2})") -f $t.Kind, $t.Path, $why) 'Yellow' }
        Add-EbRow 'Remove' $ti ('Remove' + $t.Kind) $(if ($ok) { 'OK' } else { 'Failed' }) $why
    }
    # Shortcuts into the removed folders (start menu, desktops, quick launch).
    if ($dirs.Count -gt 0) {
        $sdirs = @((Join-Path (Get-EbBase 'Public') 'Desktop'), (Join-Path (Get-EbBase 'PD') 'Microsoft\Windows\Start Menu\Programs'))
        foreach ($u in Get-ChildItem -LiteralPath (Get-EbUsersRoot) -Directory -Force -ErrorAction SilentlyContinue) {
            $sdirs += (Join-Path $u.FullName 'Desktop'); $sdirs += (Join-Path $u.FullName 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs')
            $sdirs += (Join-Path $u.FullName 'AppData\Roaming\Microsoft\Internet Explorer\Quick Launch')
        }
        $shell = New-Object -ComObject WScript.Shell
        foreach ($sd in @($sdirs | Select-Object -Unique)) {
            if (-not (Test-Path -LiteralPath $sd)) { continue }
            foreach ($f in @(Get-ChildItem -LiteralPath $sd -Filter *.lnk -Recurse -Force -ErrorAction SilentlyContinue)) {
                $target = ''; try { $target = [string]$shell.CreateShortcut($f.FullName).TargetPath } catch { }
                if (-not $target) { continue }
                foreach ($d in $dirs) {
                    if ($target.StartsWith($d, [StringComparison]::OrdinalIgnoreCase)) {
                        Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
                        Add-EbRow 'Remove' (New-EbItem 'Shortcut' $Item.Product 'Extra' $f.Name '' $f.FullName $target) 'RemoveShortcut' $(if (Test-Path -LiteralPath $f.FullName) { 'Failed' } else { 'OK' })
                        # An empty start menu folder of its own goes too (clipdown, DeskCalory).
                        $pdir = Split-Path -Parent $f.FullName
                        if ($pdir -notmatch '\\(Programs|Desktop|Quick Launch)$' -and -not (Get-ChildItem -LiteralPath $pdir -Force -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $pdir -Force -ErrorAction SilentlyContinue }
                        break
                    }
                }
            }
        }
    }
    if ($Extra.Key -eq 'ShopLinks') { Write-EbEdgeShopNotice }
    return (@(Get-EbTracesPresent $Extra $more).Count -eq 0)
}

# The shopping link in Edge's favorites bar lives in Edge's own Bookmarks file, which the tool
# never edits (R9.5): the log tells the user to delete it.
function Write-EbEdgeShopNotice {
    foreach ($u in Get-ChildItem -LiteralPath (Get-EbUsersRoot) -Directory -Force -ErrorAction SilentlyContinue) {
        foreach ($bf in @(Get-ChildItem -LiteralPath (Join-Path $u.FullName 'AppData\Local\Microsoft\Edge\User Data') -Filter Bookmarks -Recurse -Depth 1 -Force -ErrorAction SilentlyContinue)) {
            $text = ''; try { $text = [IO.File]::ReadAllText($bf.FullName) } catch { continue }
            if ($text -match 'ad\.planbplus\.co\.kr|click\.dotmap\.co\.kr') {
                Write-EbLog ((T "  Edge 즐겨찾기 모음에 광고 링크가 있습니다({0}). Edge에서 직접 지우세요." "  Edge's favorites bar has an ad link ({0}). Delete it in Edge.") -f $u.Name) 'Yellow'
                Add-EbRow 'Remove' (New-EbItem 'File' 'ShopLinks' 'Extra' $bf.FullName '' $bf.FullName $null) 'EdgeBookmark' 'Kept' 'delete it in Edge'
            }
        }
    }
}

# Any GOM program still installed (paid editions included: their publisher is GOM's).
function Test-EbGomLeft {
    foreach ($e in @(Get-EbInstalledEntries)) {
        if (-not (Test-EbInScope ([string]$e.Key))) { continue }
        if ($e.Publisher -match '^(GOM|Gretech|그래텍|곰앤컴퍼니)') { return $true }
    }
    return $false
}

# GOM's vendor folders and keys once no GOM program is left: empty ones, and the shared DLL folder.
function Remove-EbGomShared {
    if (Test-EbGomLeft) { return }
    $sh = Get-EbGomShared
    foreach ($d in @(Get-EbTraceDirs $sh.Dirs)) {
        if (Test-Path -LiteralPath $d) {
            Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue
            Add-EbRow 'Remove' (New-EbItem 'Folder' 'GOM' 'Extra' $d '' $d $null) 'RemoveFolder' $(if (Test-Path -LiteralPath $d) { 'Failed' } else { 'OK' })
        }
    }
    foreach ($d in @(Get-EbTraceDirs $sh.EmptyDirs)) {
        if ((Test-Path -LiteralPath $d) -and -not (Get-ChildItem -LiteralPath $d -Force -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $d -Force -ErrorAction SilentlyContinue }
    }
    foreach ($k in @(Get-EbTraceKeys $sh.EmptyKeys)) {
        if ((Test-Path -LiteralPath $k) -and -not (Get-ChildItem -LiteralPath $k -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $k -Force -ErrorAction SilentlyContinue }
    }
}

$script:FindStep = 0
$script:FindTotal = 13

# The window reads "@@SCAN|step|of|text" (its bar and status) and "@@FIND|text" (its log).
function Show-EbFind {
    param([string]$Text)
    if (-not $ShowFind) { return }
    $script:FindStep++
    Write-Host ('@@SCAN|{0}|{1}|{2}' -f $script:FindStep, $script:FindTotal, $Text)
    Write-Host ((T '@@FIND|찾는 중 ({0}/{1}): {2}' '@@FIND|Looking ({0}/{1}): {2}') -f $script:FindStep, $script:FindTotal, $Text)
}
function Show-EbFound {
    param([string]$Text)
    if ($ShowFind) { Write-Host ('@@FIND|  -> ' + $Text) }
}

# One search step: says what it looks for, runs it, says what it found.
function Invoke-EbFind {
    param([string]$Text, [scriptblock]$Read, [switch]$ByProduct)
    Show-EbFind $Text
    $found = @(& $Read | Where-Object { $_ })
    if ($ShowFind) {
        Show-EbFound (Format-EbFind @($found | ForEach-Object { if ($ByProduct -and $_.Product) { $k = $_.Product; $x = @(Get-EbCatalog | Where-Object { $_.Key -eq $k }); if ($x.Count) { Get-EbText $x[0] 'Label' $script:EbLang 'P:' } else { [string]$_.Name } } else { Get-EbNameVersion ([string]$_.Name) ([string]$_.Version) } }))
    }
    return $found
}

function Get-EbAll {
    param([switch]$WithProcesses)
    $all = @()
    $all += @(Invoke-EbFind (T '설치된 프로그램' 'installed programs') { Get-EbUninstallItems })
    $all += @(Invoke-EbFind (T 'VirtualBox 확장 팩' 'the VirtualBox Extension Pack') { Get-EbExtPackItems })
    $all += @(Invoke-EbFind (T '광고 프로그램 흔적(TabService, 쇼핑 링크)' 'ad program traces (TabService, shopping links)') { Get-EbTraceItems })
    $all += @(Invoke-EbFind (T '이스트소프트 폴더' 'ESTsoft folders') { Get-EbFolderItems } -ByProduct)
    $all += @(Invoke-EbFind (T '서비스' 'services') { Get-EbServiceItems } -ByProduct)
    $all += @(Invoke-EbFind (T '예약 작업' 'scheduled tasks') { Get-EbTaskItems } -ByProduct)
    $all += @(Invoke-EbFind (T '시작 프로그램' 'startup entries') { Get-EbRunItems } -ByProduct)
    $all += @(Invoke-EbFind (T '바로 가기' 'shortcuts') { Get-EbShortcutItems } -ByProduct)
    $all += @(Invoke-EbFind (T '설정(레지스트리)' 'settings (registry)') { Get-EbRegistryItems } -ByProduct)
    $all += @(Invoke-EbFind (T '파일 연결' 'file associations') { Get-EbAssociationItems } -ByProduct)
    if ($WithProcesses) { $all += @(Invoke-EbFind (T '실행 중인 프로그램' 'running programs') { Get-EbProcessItems } -ByProduct) }
    $all | Where-Object { $_ }
}

# ---------- removal ----------

function Stop-EbProcesses {
    param([string[]]$Only = @(), [string[]]$Skip = @())
    foreach ($i in @(Get-EbProcessItems)) {
        if ($i.Class -ne 'Target') { continue }
        if (-not ($Only -contains $i.Product)) { continue }
        if ($i.Product -and ($Skip -contains $i.Product)) { continue }
        try {
            Stop-Process -Id $i.Ref -Force -ErrorAction Stop
            Write-EbLog ((T "  종료: {0} ({1})" "  Closed: {0} ({1})") -f $i.Name, $i.Location)
            Add-EbRow 'Remove' $i 'StopProcess' 'OK'
        } catch {
            Add-EbRow 'Remove' $i 'StopProcess' 'Failed' $_.Exception.Message
        }
    }
}

function Wait-EbKeyGone {
    param([string]$KeyPath, [int]$Seconds)
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        if (-not (Test-Path -LiteralPath $KeyPath)) { return $true }
        Start-Sleep -Seconds 2
    }
    return (-not (Test-Path -LiteralPath $KeyPath))
}

function Remove-EbProgram {
    param($Item)
    $e = $Item.Ref
    $cmd = Get-EbUninstallCommand $e ([bool]$Interactive)
    if ((-not $cmd) -or (($cmd.Kind -ne 'Msi') -and (Test-EbUninstallerMissing $cmd.File))) {
        # No uninstall command, or its uninstaller is gone (deleted by hand): drop the stale entry.
        $what = $(if ($cmd) { $cmd.File } else { 'no command' })
        if ($NoLeftovers) {
            Add-EbRow 'Remove' $Item 'Uninstall' $(if ($cmd) { 'MissingUninstaller' } else { 'NoCommand' }) $what
            return
        }
        Remove-Item -LiteralPath $e.KeyPath -Recurse -Force -ErrorAction SilentlyContinue
        $ok = -not (Test-Path -LiteralPath $e.KeyPath)
        Write-EbLog ((T "  삭제 프로그램이 없어 등록 정보만 지움: {0}" "  No uninstaller; removed only its registration: {0}") -f $Item.Name) 'Yellow'
        Add-EbRow 'Remove' $Item 'DropStaleEntry' $(if ($ok) { 'OK' } else { 'Failed' }) $what
        return
    }
    Write-EbLog ((T "  삭제 실행: {0} {1} -> {2} {3}" "  Removing: {0} {1} -> {2} {3}") -f $Item.Name, $Item.Version, $cmd.File, $cmd.Args)
    $exit = $null
    try {
        $sp = @{ FilePath = $cmd.File; PassThru = $true; ErrorAction = 'Stop' }
        if ($cmd.Args) { $sp.ArgumentList = $cmd.Args }
        $p = Start-Process @sp
        if (-not $p.WaitForExit($TimeoutSec * 1000)) {
            Write-EbLog (T '  시간 초과: 삭제 창이 응답을 기다리는지 화면을 확인하세요.' '  Timed out: check the screen in case the uninstaller is waiting for an answer.') 'Yellow'
        } else { $exit = $p.ExitCode }
    } catch {
        Add-EbRow 'Remove' $Item 'Uninstall' 'StartFailed' $_.Exception.Message
        Write-EbLog ((T "  실행 실패: {0}" "  Could not run: {0}") -f $_.Exception.Message) 'Red'
        return
    }
    # NSIS uninstallers copy themselves to %TEMP% and exit at once, so the
    # exit code means little: wait for the registry entry to disappear.
    $gone = Wait-EbKeyGone $e.KeyPath ([Math]::Max(30, $TimeoutSec))
    if ($exit -eq 3010 -or $exit -eq 1641) { $script:RebootNeeded = $true }
    if ($gone) {
        Write-EbLog ((T "  완료: {0}" "  Done: {0}") -f $Item.Name) 'Green'
        Add-EbRow 'Remove' $Item 'Uninstall' 'OK' ("{0} exit={1}" -f $cmd.Kind, $exit)
    } else {
        Write-EbLog ((T "  남아 있음: {0} (exit={1}). -Interactive 로 다시 시도해 보세요." "  Still there: {0} (exit={1}). Try again with -Interactive.") -f $Item.Name, $exit) 'Red'
        Add-EbRow 'Remove' $Item 'Uninstall' 'StillPresent' ("{0} exit={1}" -f $cmd.Kind, $exit)
    }
}

# NSIS uninstallers copy themselves to the temp folder and run from there, so the started process
# ends at once. Waits while a process runs from the temp folder or the uninstaller's folder (the
# window is still open or still deleting), up to the limit; true when the entry is gone. Processes
# that ran before the uninstaller started (this tool's own window among them) do not count.
function Wait-EbUninstallerDone {
    param([string]$KeyPath, [string]$File, [int]$Seconds, [int[]]$Before = @())
    $dirs = @(([IO.Path]::GetTempPath()).TrimEnd('\') + '\')
    if ($File) { $dirs += (Split-Path -Parent $File).TrimEnd('\') + '\' }
    $end = (Get-Date).AddSeconds($Seconds)
    $idle = 0
    while ((Get-Date) -lt $end) {
        if (-not (Test-Path -LiteralPath $KeyPath)) { return $true }
        if (Test-EbCancel) { return $false }
        $busy = $false
        foreach ($p in @(Get-Process -ErrorAction SilentlyContinue)) {
            if ($Before -contains $p.Id) { continue }
            $path = ''; try { $path = [string]$p.Path } catch { }
            if (-not $path) { continue }
            foreach ($d in $dirs) { if ($path.StartsWith($d, [StringComparison]::OrdinalIgnoreCase)) { $busy = $true; break } }
            if ($busy) { break }
        }
        if ($busy) { $idle = 0 } else { $idle++; if ($idle -ge 15) { break } }
        Start-Sleep -Seconds 2
    }
    return (-not (Test-Path -LiteralPath $KeyPath))
}

# The program's own uninstaller with its windows, as Settings > Installed apps
# > Uninstall does. Never deletes the registry entry or any file itself.
function Invoke-EbUiUninstall {
    param($Item)
    $cmd = Get-EbUninstallCommand $Item.Ref $true
    if (-not $cmd) {
        Write-EbLog ((T "  제거 명령이 없습니다: {0}" "  No uninstall command: {0}") -f $Item.Name) 'Yellow'
        Add-EbRow 'Remove' $Item 'UiUninstall' 'NoCommand'
        return
    }
    Write-EbLog ((T "  제거 창 실행: {0} -> {1} {2}" "  Uninstall window: {0} -> {1} {2}") -f $Item.Name, $cmd.File, $cmd.Args)
    try {
        $sp = @{ FilePath = $cmd.File; PassThru = $true; ErrorAction = 'Stop' }
        if ($cmd.Args) { $sp.ArgumentList = $cmd.Args }
        $pre = @(Get-Process -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
        $p = Start-Process @sp
        $ended = $p.WaitForExit([Math]::Max($TimeoutSec, 1800) * 1000)
    } catch {
        Write-EbLog ((T "  실행 실패: {0}" "  Could not run: {0}") -f $_.Exception.Message) 'Red'
        Add-EbRow 'Remove' $Item 'UiUninstall' 'StartFailed' $_.Exception.Message
        return
    }
    if ((Wait-EbKeyGone $Item.Ref.KeyPath 30) -or ($ended -and (Wait-EbUninstallerDone $Item.Ref.KeyPath $cmd.File ([Math]::Max($TimeoutSec, 1800)) $pre))) {
        Write-EbLog ((T "  완료: {0}" "  Done: {0}") -f $Item.Name) 'Green'
        Add-EbRow 'Remove' $Item 'UiUninstall' 'OK'
    } else {
        Write-EbLog ((T "  아직 남아 있음: {0} (제거 창을 취소했거나 재부팅 후 끝나는 경우)" "  Still there: {0} (the uninstall window was cancelled, or it finishes after a restart)") -f $Item.Name) 'Yellow'
        Add-EbRow 'Remove' $Item 'UiUninstall' 'NotFinished'
    }
}

# Silent switches of a program to review, set in the catalog only after a sandbox run (r12).
function Get-EbExtraQuiet {
    param($Item)
    if ($Item.Class -ne 'Extra' -or -not $Item.Product) { return '' }
    $x = @(Get-EbExtras | Where-Object { $_.Key -eq $Item.Product })
    if ($x.Count -eq 0) { return '' }
    return [string]$x[0].Quiet
}

# Its own uninstaller with the catalog's silent switches (in place of the entry's arguments).
# True when the entry is gone; false sends the caller to the uninstaller window.
function Invoke-EbQuietUninstall {
    param($Item, [string]$QuietArgs)
    $cmd = Get-EbUninstallCommand $Item.Ref $true
    if (-not $cmd -or $cmd.Kind -eq 'Msi' -or (Test-EbUninstallerMissing $cmd.File)) { return $false }
    Write-EbLog ((T "  삭제 실행: {0} -> {1} {2}" "  Removing: {0} -> {1} {2}") -f $Item.Name, $cmd.File, $QuietArgs)
    try {
        $p = Start-Process -FilePath $cmd.File -ArgumentList $QuietArgs -PassThru -ErrorAction Stop
        if (-not $p.WaitForExit($TimeoutSec * 1000)) { Write-EbLog (T '  시간 초과: 조용한 삭제가 끝나지 않았습니다.' '  Timed out: the silent removal did not finish.') 'Yellow' }
    } catch {
        Write-EbLog ((T "  실행 실패: {0}" "  Could not run: {0}") -f $_.Exception.Message) 'Red'
        return $false
    }
    if (Wait-EbKeyGone $Item.Ref.KeyPath ([Math]::Max(30, $TimeoutSec))) {
        Write-EbLog ((T "  완료: {0}" "  Done: {0}") -f $Item.Name) 'Green'
        Add-EbRow 'Remove' $Item 'QuietUninstall' 'OK'
        return $true
    }
    Write-EbLog ((T "  {0}: 조용히 지우지 못해 제거 창을 엽니다." "  {0}: silent removal failed; opening its uninstall window.") -f $Item.Name) 'Yellow'
    Add-EbRow 'Remove' $Item 'QuietUninstall' 'StillPresent'
    return $false
}

# Opens the program's own uninstaller and returns at once: the user finishes it
# (ALYac asks questions and may restart the PC). Never deletes anything itself.
function Open-EbUiUninstall {
    param($Item)
    $cmd = Get-EbUninstallCommand $Item.Ref $true
    if (-not $cmd) {
        Write-EbLog ((T "  {0}: 제거 창을 열지 못했습니다 (제거 명령 없음)." "  {0}: could not open its uninstall window (no uninstall command).") -f $Item.Name) 'Red'
        Add-EbRow 'Remove' $Item 'UiLaunch' 'NoCommand'
        return $false
    }
    if (($cmd.Kind -ne 'Msi') -and (Test-EbUninstallerMissing $cmd.File)) {
        Write-EbLog ((T "  {0}: 제거 창을 열지 못했습니다 (제거 프로그램 파일 없음: {1})." "  {0}: could not open its uninstall window (uninstaller file missing: {1}).") -f $Item.Name, $cmd.File) 'Red'
        Add-EbRow 'Remove' $Item 'UiLaunch' 'MissingUninstaller' $cmd.File
        return $false
    }
    try {
        # ALYac's uninstaller quits at once (exit -1, no window) when another program starts it;
        # started by the desktop shell, as a double-click would, it shows its own window. So go
        # through explorer.exe when this session has one and the command has no arguments.
        $mySession = (Get-Process -Id $PID).SessionId
        $shell = @(Get-Process explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $mySession })
        if ($shell.Count -gt 0 -and -not $cmd.Args -and $cmd.Kind -ne 'Msi') {
            Start-Process -FilePath (Join-Path $env:SystemRoot 'explorer.exe') -ArgumentList ('"{0}"' -f $cmd.File) -ErrorAction Stop
        } else {
            $sp = @{ FilePath = $cmd.File; ErrorAction = 'Stop' }
            if ($cmd.Args) { $sp.ArgumentList = $cmd.Args }
            Start-Process @sp
        }
    } catch {
        Write-EbLog ((T "  {0}: 제거 창을 열지 못했습니다 ({1})." "  {0}: could not open its uninstall window ({1}).") -f $Item.Name, $_.Exception.Message) 'Red'
        Add-EbRow 'Remove' $Item 'UiLaunch' 'StartFailed' $_.Exception.Message
        return $false
    }
    Write-EbLog ((T "  {0}: 제거 창을 열었습니다. 창의 안내에 따라 직접 마치세요." "  {0}: its uninstall window is open. Follow it to finish.") -f $Item.Name) 'Yellow'
    Add-EbRow 'Remove' $Item 'UiLaunch' 'Launched' $cmd.File
    return $true
}

function Remove-EbLeftover {
    param($Item)
    $status = 'OK'; $detail = ''
    try {
        switch ($Item.Kind) {
            'Service' {
                Stop-Service -Name $Item.Ref -Force -ErrorAction SilentlyContinue
                $out = & sc.exe delete $Item.Ref 2>&1
                if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 1072) { $status = 'Failed'; $detail = ($out -join ' ') }
                if ($LASTEXITCODE -eq 1072) { $script:RebootNeeded = $true; $detail = 'marked for deletion' }
            }
            'Task' {
                Unregister-ScheduledTask -TaskName $Item.Ref.TaskName -TaskPath $Item.Ref.TaskPath -Confirm:$false -ErrorAction Stop
            }
            'Startup' {
                Remove-ItemProperty -LiteralPath $Item.Ref.Key -Name $Item.Ref.Value -ErrorAction Stop
            }
            'Shortcut' {
                Remove-Item -LiteralPath $Item.Location -Force -ErrorAction Stop
                # Drop now-empty start menu groups (e.g. a vendor group and its product subfolder).
                $parent = Split-Path -Parent $Item.Location
                for ($n = 0; $n -lt 3; $n++) {
                    if (-not (Test-EbEstsoftFolderName (Split-Path -Leaf $parent))) { break }
                    if (Get-ChildItem -LiteralPath $parent -Force -ErrorAction SilentlyContinue) { break }
                    Remove-Item -LiteralPath $parent -Force -ErrorAction SilentlyContinue
                    $parent = Split-Path -Parent $parent
                }
            }
            'Registry' {
                Remove-Item -LiteralPath $Item.Ref -Recurse -Force -ErrorAction Stop
            }
            'Association' {
                $r = $Item.Ref
                $root = $r.Root.Base.OpenSubKey($r.Root.Path, $true)
                try {
                    if ($r.Type -eq 'progid') {
                        $root.DeleteSubKeyTree($r.Name, $false)
                    } else {
                        # Only an extension whose ProgID is gone: a live association is left alone.
                        $alive = $root.OpenSubKey($r.ProgId)
                        if ($alive) { $alive.Close(); $status = 'Skipped'; $detail = 'ProgID still exists' }
                        else {
                            $ext = $root.OpenSubKey($r.Name, $true)
                            if ($ext) {
                                if ([string]$ext.GetValue('') -eq $r.ProgId) { $ext.DeleteValue('', $false) }
                                $owp = $ext.OpenSubKey('OpenWithProgids', $true)
                                if ($owp) { $owp.DeleteValue($r.ProgId, $false); $owp.Close() }
                                $ext.Close()
                            }
                        }
                    }
                } finally { $root.Close() }
            }
            'Folder' {
                if (-not (Test-EbSafeLeftoverFolder $Item.Location $Item.Ref)) {
                    $status = 'Skipped'; $detail = 'not a known product folder'
                } else {
                    Remove-Item -LiteralPath $Item.Location -Recurse -Force -ErrorAction SilentlyContinue
                    if (Test-Path -LiteralPath $Item.Location) {
                        $status = 'InUse'; $detail = 'some files are in use; reboot and run again'
                        $script:RebootNeeded = $true
                    }
                }
            }
        }
    } catch { $status = 'Failed'; $detail = $_.Exception.Message }
    $color = 'Green'; if ($status -ne 'OK') { $color = 'Yellow' }
    Write-EbLog ("  {0} {1}: {2} {3}" -f $Item.Kind, $Item.Name, $status, $detail) $color
    Add-EbRow 'Remove' $Item ('Remove' + $Item.Kind) $status $detail
}

function Test-EbEstsoftFolderName {
    param([string]$Name)
    if (Test-EbProtected $Name) { return $false }
    return (($Name -match '^(ESTsoft|이스트소프트)$') -or [bool](Resolve-EbProductName $Name))
}

function Remove-EbEmptyRoots {
    param([bool]$NothingLeft = $false)
    # A vendor settings key with no subkeys goes when it has no values either, or
    # when no ESTsoft program or protected product is left to use its values.
    foreach ($root in Get-EbRegistryRoots) {
        if ((Test-Path -LiteralPath $root) -and -not (Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            $vals = @((Get-Item -LiteralPath $root).Property)
            if ($vals.Count -eq 0 -or $NothingLeft) { Remove-Item -LiteralPath $root -Force -ErrorAction SilentlyContinue }
        }
    }
    foreach ($root in Get-EbFolderRoots) {
        if ((Test-Path -LiteralPath $root) -and -not (Get-ChildItem -LiteralPath $root -Force -ErrorAction SilentlyContinue)) {
            Remove-Item -LiteralPath $root -Force -ErrorAction SilentlyContinue
        }
    }
}

# ---------- report ----------

$script:KindKo = @{ Program = '프로그램'; Folder = '폴더'; Service = '서비스'; Task = '예약 작업'
                    Startup = '시작 프로그램'; Shortcut = '바로 가기'; Process = '실행 중'
                    Registry = '레지스트리'; Association = '파일 연결' }
$script:ClassKo = @{ Target = '삭제 대상'; Unlisted = '목록 밖(그대로 둠)'; Protected = '알약 등(그대로 둠)'
                     Suspect = '의심(AL·알로 시작, 그대로 둠)'; Extra = '점검할 프로그램(고르면 지움)' }
if ($Lang -eq 'en') {
    $script:KindKo = @{ Program = 'program'; Folder = 'folder'; Service = 'service'; Task = 'task'
                        Startup = 'startup'; Shortcut = 'shortcut'; Process = 'running'
                        Registry = 'registry'; Association = 'file type' }
    $script:ClassKo = @{ Target = 'to remove'; Unlisted = 'not listed (kept)'; Protected = 'ALYac etc. (kept)'
                         Suspect = 'suspect (starts with AL, kept)'; Extra = 'to review (removed if picked)' }
}

function Show-EbItems {
    param($Items, [string]$Title)
    Write-EbLog $Title 'Cyan'
    $list = @($Items)
    if ($list.Count -eq 0) { Write-EbLog (T '  (없음)' '  (none)') 'Green'; return }
    foreach ($i in $list | Sort-Object Class, Kind, Name) {
        $c = 'White'; if ($i.Class -ne 'Target') { $c = 'DarkGray' }
        Write-EbLog ("  [{0}] {1,-6} {2} {3}  {4}" -f $script:ClassKo[$i.Class], $script:KindKo[$i.Kind], $i.Name, $i.Version, $i.Location) $c
    }
}

function Save-EbCsv {
    if (-not $SaveLog -or $LogFile) { return }
    if (-not (Test-Path -LiteralPath $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
    $csv = Join-Path $LogDir ("{0}.csv" -f $script:RunId)
    # UTF-8 with BOM so Excel shows Korean correctly.
    $script:Rows | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8
    Write-EbLog ((T "CSV 기록 파일: {0}" "CSV log file: {0}") -f $csv) 'Cyan'
}

# A report part never stops the run: what cannot be read says so and the rest goes on.
function Get-EbPart {
    param([scriptblock]$Read)
    try { $r = @(& $Read); if ($r.Count -gt 0) { return $r } } catch { }
    return @('  ' + (T '알 수 없음' 'unknown'))
}

function Get-EbNetConfigs {
    try { return @(Get-CimInstance -ClassName Win32_NetworkAdapterConfiguration -ErrorAction Stop) } catch { return @() }
}

# 64-bit video memory from the driver's key of this very adapter; $null when the driver gives none.
function Get-EbQwMemory {
    param([string]$PnpId)
    try {
        $drv = [string](Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Enum\$PnpId" -Name Driver -ErrorAction Stop).Driver
        $v = (Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$drv" -Name 'HardwareInformation.qwMemorySize' -ErrorAction Stop).'HardwareInformation.qwMemorySize'
        if ($v -is [byte[]]) { if ($v.Length -ge 8) { return [BitConverter]::ToInt64($v, 0) } else { return $null } }
        return $v
    } catch { return $null }
}

function Get-EbPcInfo {
    param($Configs, [string]$Ip)
    $unk = T '알 수 없음' 'unknown'
    $l = @()
    $l += (T '컴퓨터 이름: ' 'Computer name: ') + $env:COMPUTERNAME
    $l += 'IP: ' + $(if ($Ip) { $Ip } else { $unk })
    $l += 'Windows:'
    $l += Get-EbPart { Get-CimInstance Win32_OperatingSystem -ErrorAction Stop | ForEach-Object { '  {0} {1} {2}' -f $_.Caption, $_.Version, $_.OSArchitecture } }
    $l += 'CPU:'
    $l += Get-EbPart { Get-CimInstance Win32_Processor -ErrorAction Stop | ForEach-Object { (T '  {0} (코어 {1}, 스레드 {2})' '  {0} (cores {1}, threads {2})') -f ([string]$_.Name).Trim(), $_.NumberOfCores, $_.NumberOfLogicalProcessors } }
    $l += (T '램:' 'RAM:')
    $l += Get-EbPart {
        $mods = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction SilentlyContinue | Where-Object { $_.Capacity })
        if ($mods.Count -gt 0) {
            $sum = [double]0; foreach ($m in $mods) { $sum += [double]$m.Capacity }
            '  {0} ({1})' -f (Format-EbSize $sum), (@($mods | ForEach-Object { Format-EbSize $_.Capacity }) -join ' + ')
        } else { '  ' + (Format-EbSize (Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).TotalPhysicalMemory) }
    }
    $script:EbDisks = @()
    $read = Get-EbPart { $script:EbDisks = @(Get-CimInstance Win32_DiskDrive -ErrorAction Stop | Sort-Object Index); $script:EbDisks | ForEach-Object { '  {0}: {1}, {2} ({3})' -f $_.Index, ([string]$_.Model).Trim(), (Format-EbSize $_.Size), $_.InterfaceType } }
    $l += (T '디스크 {0}개:' 'Disks ({0}):') -f @($script:EbDisks).Count
    $l += $read
    $l += (T '그래픽카드:' 'Graphics cards:')
    $l += Get-EbPart { Get-CimInstance Win32_VideoController -ErrorAction Stop | ForEach-Object { '  {0}, VRAM {1}' -f $_.Name, (Format-EbVram (Get-EbQwMemory ([string]$_.PNPDeviceID)) $_.AdapterRAM) } }
    $l += (T '네트워크 장치:' 'Network devices:')
    $l += Get-EbPart {
        foreach ($a in @(Get-CimInstance Win32_NetworkAdapter -ErrorAction Stop)) {
            $ips = @($Configs | Where-Object { $_.Index -eq $a.Index } | ForEach-Object { $_.IPAddress } | Where-Object { $_ })
            if (-not ($a.PhysicalAdapter -or $a.MACAddress -or $ips.Count)) { continue }
            '  {0} | {1} | MAC {2} | IP {3}' -f $(if ($a.NetConnectionID) { $a.NetConnectionID } else { '-' }), $a.Name,
                $(if ($a.MACAddress) { $a.MACAddress } else { '-' }), $(if ($ips.Count) { $ips -join ', ' } else { '-' })
        }
    }
    return $l
}

# The programs a search found, whatever their class.
function Get-EbFound {
    param($Items)
    $l = @()
    $progs = @($Items | Where-Object { $_.Kind -eq 'Program' })
    if ($progs.Count -eq 0) { $l += (T '  (없음)' '  (none)') }
    foreach ($i in $progs | Sort-Object Class, Name) {
        $d = ConvertTo-EbDate ([string]$i.Ref.InstallDate)
        $l += '  {0} | {1} | {2} | {3} | {4}' -f $i.Name, $(if ($i.Version) { $i.Version } else { '-' }), $(if ($i.Ref.Publisher) { $i.Ref.Publisher } else { '-' }), $(if ($d) { $d } else { '-' }), $script:ClassKo[$i.Class]
    }
    $other = @($Items | Where-Object { $_.Kind -ne 'Program' -and $_.Kind -ne 'Process' })
    $l += (T '  그 밖의 남은 흔적(폴더, 서비스, 레지스트리 등): {0}개' '  Other traces (folders, services, registry and so on): {0}') -f $other.Count
    return $l
}

function Get-EbInstalledEntries {
    foreach ($root in Get-EbUninstallRoots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        foreach ($k in Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue) {
            $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
            if (-not $p) { continue }
            $v = @{}; foreach ($n in 'DisplayName', 'DisplayVersion', 'Publisher', 'SystemComponent', 'ParentKeyName') {
                $v[$n] = $(if ($p.PSObject.Properties[$n]) { [string]$p.$n } else { '' }) }
            [pscustomobject]@{ Key = $k.PSChildName; Name = $v.DisplayName; Version = $v.DisplayVersion; Publisher = $v.Publisher
                               Hidden = ($v.SystemComponent -eq '1' -or $v.ParentKeyName -ne '') }
        }
    }
}

# The results of this run, once, at its end however it ended.
function Add-EbResult {
    param([int]$Code)
    if ($script:ReportDone) { return }
    $script:ReportDone = $true
    $scan = ($Mode -eq 'Scan')
    $l = @()
    $l += (T '전체 결과: ' 'Overall: ') + $(
        if ($scan) { T '점검만 함' 'scanned only' }
        elseif ($script:Cancelled) { T '사용자가 중단함' 'stopped by the user' }
        elseif ($Code -eq 0) { T '완료' 'done' }
        elseif ($Code -eq 3010) { T '완료(재부팅 필요)' 'done (restart needed)' }
        else { T '일부가 남았거나 실패함' 'something is left or failed' }) + (' (exit {0})' -f $Code)
    $picked = @($targets) + @($uiItems) + @($avItems)
    foreach ($i in @($before | Where-Object { $_.Kind -eq 'Program' } | Sort-Object Class, Name)) {
        $kp = [string]$i.Ref.KeyPath
        $present = $(if ($kp.StartsWith('ExtPack:')) { Test-Path -LiteralPath $i.Location }
                     elseif ($kp.StartsWith('Trace:')) { $tk = $kp.Substring(6); @(Get-EbTracesPresent (@(Get-EbExtras | Where-Object { $_.Key -eq $tk })[0])).Count -gt 0 }
                     else { Test-Path -LiteralPath $kp })
        $l += '  {0}: {1}' -f (Get-EbNameVersion $i.Name $i.Version), (Get-EbOutcome ([bool]($picked -contains $i)) ([bool]$present) ([string]$script:ItemStatus[$kp]) $scan)
    }
    $left = @($script:Rows | Where-Object { $_.Phase -eq 'Remove' -and $_.Kind -notin @('Program', 'Process', 'Alternative') })
    if ($left.Count -gt 0) {
        $l += (T '남은 흔적 정리: ' 'Leftovers cleaned up: ') + (@($left | Group-Object Status | ForEach-Object { '{0} {1}' -f $_.Name, $_.Count }) -join ', ')
        foreach ($r in @($left | Where-Object { $_.Status -ne 'OK' })) { $l += '  {0} {1}: {2} {3}' -f $script:KindKo[$r.Kind], $r.Name, $r.Status, $r.Detail }
    }
    Add-EbRec 'R' $l
    $l = @()
    if (@($alts).Count -eq 0) { $l += (T '  (고르지 않음)' '  (none picked)') }
    foreach ($a in @($alts)) {
        $r = $script:AltResults[[string]$a.Key]
        $l += '  {0}: {1}' -f (Get-EbText $a 'Label' $script:EbLang 'A:'), $(if ($r) { $r } else { T '처리하지 않음' 'not handled' })
    }
    Add-EbRec 'A' $l
}

# Every program installed at this moment.
function Get-EbInstalledLines {
    $l = @()
    # Set outside Get-EbPart so that an empty or failed list still shows its count line.
    $list = Get-EbPart { Select-EbInstalledList @(Get-EbInstalledEntries) | ForEach-Object { '  ' + $_ } }
    $l += (T '데스크톱 프로그램 {0}개:' 'Desktop programs ({0}):') -f @($list).Count
    $l += $list
    $l += (T 'Microsoft Store 앱:' 'Microsoft Store apps:')
    $l += Get-EbPart {
        $p = @{ ErrorAction = 'Stop' }; if (Test-EbAdmin) { $p.AllUsers = $true }
        Get-AppxPackage @p | Where-Object { -not $_.IsFramework -and -not $_.IsResourcePackage -and [string]$_.SignatureKind -ne 'System' } |
            ForEach-Object { '  {0} | {1}' -f $_.Name, $_.Version } | Sort-Object -Unique
    }
    return $l
}

# Writes the whole log at once and returns its path. Throws when it cannot be written.
function Save-EbReport {
    param($Current, [string[]]$Rec)
    $configs = @(Get-EbNetConfigs)
    $ip = Select-EbPrimaryIp $configs
    $now = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $runs = @(ConvertTo-EbRuns $Rec)
    $l = @(('==== eggcleaner {0} {1} ====' -f $AppVersion, (T '처리 기록' 'log')) -replace '  +', ' ')
    $l += (T '저장한 시각: ' 'Saved at: ') + $now
    if ($Label) { $l += (T '위치: ' 'Location: ') + $Label }
    $l += (T '용도: 처리 기록 확인, 담당자 요청 시 제출' 'Purpose: to check what was done, or to hand in when the person in charge asks for it')
    $l += @('', ('[1] ' + (T 'PC 기본 정보' 'PC information')))
    $l += Get-EbPart { Get-EbPcInfo $configs $ip }
    $l += @('', ('[2] ' + (T '발견한 점검 대상 프로그램 (이름 | 버전 | 게시자 | 설치일 | 분류)' 'Programs found (name | version | publisher | installed | class)')))
    $l += Join-EbRuns $runs 'F' (T '처리 전' 'before run') ''
    $l += (T '저장할 때({0}):' 'When saved ({0}):') -f $now
    $l += Get-EbPart { Get-EbFound $Current }
    $none = T '  (처리한 것 없음, 점검만 함)' '  (nothing was done, scanned only)'
    $l += @('', ('[3] ' + (T '처리 결과' 'Results')))
    $l += Join-EbRuns $runs 'R' (T '처리' 'run') $none
    $l += @('', ('[4] ' + (T '새로 설치한 추천 프로그램과 결과' 'Recommended programs and their results')))
    $l += Join-EbRuns $runs 'A' (T '처리' 'run') (T '  (없음)' '  (none)')
    $l += @('', ('[5] ' + (T '저장할 때 PC에 설치되어 있는 프로그램 전체 (이름 | 버전 | 게시자)' 'All programs installed when saved (name | version | publisher)')))
    $l += Get-EbPart { Get-EbInstalledLines }
    $l += @('', ('[6] ' + (T '처리 과정 (자세히)' 'Steps (details)')))
    $l += Join-EbRuns $runs 'S' (T '처리' 'run') (T '  (없음)' '  (none)')
    $l += @('', ('==== {0} ====' -f (T '기록 끝' 'end of log')))
    $utf8 = New-Object Text.UTF8Encoding $true
    if ($LogFile) { [IO.File]::AppendAllText($LogFile, (($l -join "`r`n") + "`r`n"), $utf8); return $LogFile }
    if (-not (Test-Path -LiteralPath $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force -ErrorAction Stop | Out-Null }
    # Always a new file: a name taken in the same second waits for the next one.
    do {
        $file = Join-Path $LogDir (Get-EbLogName (Get-Date) $ip)
        $taken = Test-Path -LiteralPath $file
        if ($taken) { Start-Sleep -Milliseconds 500 }
    } while ($taken)
    [IO.File]::WriteAllText($file, (($l -join "`r`n") + "`r`n"), $utf8)
    return $file
}

function Exit-Eb {
    param([int]$Code)
    if ($script:Saving -or $CancelFile) {
        try { Add-EbResult $Code } catch { Write-EbLog ((T '처리 결과를 정리하지 못했습니다: {0}' 'The results could not be put together: {0}') -f $_.Exception.Message) 'Yellow' }
    }
    if ($script:Saving) {
        try { Write-Host ((T '기록 파일: {0}' 'Log file: {0}') -f (Save-EbReport @(Get-EbAll) @($script:Rec))) -ForegroundColor Cyan }
        catch { Write-Host ((T '기록을 저장하지 못했습니다: {0}' 'The log could not be saved: {0}') -f $_.Exception.Message) -ForegroundColor Red }
    }
    if ($PauseAtEnd) { [void](Read-Host (T '끝났습니다. Enter 를 누르면 창이 닫힙니다' 'Finished. Press Enter to close the window')) }
    exit $Code
}

# ---------- main ----------

if ([string]::IsNullOrWhiteSpace($Label) -and $SaveLog -and -not $Yes -and ($Mode -eq 'Scan' -or $Mode -eq 'Remove') -and -not $SelectFile) {
    $Label = (Read-Host (T '이 PC의 위치 이름 (현황표의 "설치 위치(PC)", 예: PC-01). 모르면 Enter' 'Location name of this PC (the inventory''s "location (PC)", for example PC-01). Press Enter if unknown')).Trim()
}

if ($Mode -eq 'Remove' -and -not (Test-EbAdmin)) {
    if ($NoElevate) {
        Write-Host (T '관리자 권한이 필요합니다.' 'Administrator rights are needed.') -ForegroundColor Red
        exit 2
    }
    # Run again as administrator in a new window (UAC prompt).
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (ConvertTo-EbQuotedArg $PSCommandPath),
           '-Mode', 'Remove', '-NoElevate', '-PauseAtEnd', '-TimeoutSec', $TimeoutSec)
    if ($Label) { $a += @('-Label', (ConvertTo-EbQuotedArg $Label)) }
    if ($PSBoundParameters.ContainsKey('LogDir')) { $a += @('-LogDir', (ConvertTo-EbQuotedArg $LogDir)) }
    if ($LogFile) { $a += @('-LogFile', (ConvertTo-EbQuotedArg $LogFile)) }
    if ($SaveLog) { $a += '-SaveLog' }
    $a += @('-Lang', $Lang)
    if ($Yes) { $a += '-Yes' }
    if ($SelectFile) { $a += @('-SelectFile', (ConvertTo-EbQuotedArg $SelectFile)) }
    if ($Interactive) { $a += '-Interactive' }
    if ($NoLeftovers) { $a += '-NoLeftovers' }
    if ($Install.Count -gt 0) { $a += @('-Install', (ConvertTo-EbQuotedArg ($Install -join ','))) }
    try {
        $p = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList ($a -join ' ') -Verb RunAs -PassThru -ErrorAction Stop
        $p.WaitForExit()
        exit $p.ExitCode
    } catch {
        Write-Host (T '관리자 권한을 얻지 못했습니다 (UAC 취소).' 'Administrator rights were not granted (UAC cancelled).') -ForegroundColor Red
        exit 2
    }
}

if ($Mode -eq 'Report') {
    try {
        $hist = @()
        if ($HistoryFile) { $hist = [IO.File]::ReadAllLines($HistoryFile, [Text.Encoding]::UTF8) }
        Write-Host ('@@LOGFILE|' + (Save-EbReport @(Get-EbAll) $hist))
        exit 0
    } catch {
        Write-Host ((T '기록을 저장하지 못했습니다: {0}' 'The log could not be saved: {0}') -f $_.Exception.Message) -ForegroundColor Red
        exit 1
    }
}

if ($Mode -ne 'List') {
    Add-EbRec 'B' @('{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $(if ($Mode -eq 'Scan') { T '점검' 'scan' } else { T '정리' 'clean up' }))
    Write-Host ((T "eggcleaner {0} / PC {1} / 위치 '{2}'" "eggcleaner {0} / PC {1} / location '{2}'") -f $Mode, $env:COMPUTERNAME, $Label) -ForegroundColor Cyan
}

$before = @(Get-EbAll -WithProcesses)

# ALYac and other ESTsecurity products: the tool only opens their uninstaller (R3.1).
function Test-EbOpenOnly {
    param($Item)
    if ($Item.Class -eq 'Protected' -or (Test-EbAntivirusName ([string]$Item.Name))) { return $true }
    # Other antivirus in the "clean up together" group (V3 Lite, Avast, McAfee): only their own window.
    if ($Item.Class -eq 'Extra') { return [bool]@(Get-EbExtras | Where-Object { $_.Key -eq $Item.Product -and $_.AV }).Count }
    return $false
}

# Install date: the registry's InstallDate, else the install folder's creation date.
function Get-EbInstallDate {
    param($Item)
    $d = ConvertTo-EbDate ([string]$Item.Ref.InstallDate)
    if ($d) { return @($d, 'registry') }
    $dir = [string]$Item.Ref.InstallLocation
    if (-not $dir) {
        $c = Get-EbUninstallCommand $Item.Ref $true
        if ($c -and $c.Kind -ne 'Msi') { $dir = Split-Path -Parent $c.File }
    }
    if ($dir -and (Test-Path -LiteralPath $dir)) {
        return @((Get-Item -LiteralPath $dir).CreationTime.ToString('yyyy-MM-dd'), 'folder')
    }
    return @('', '')
}

# Running (a process of the product runs), Missing (uninstaller file gone:
# only the registration is left), or Installed.
function Get-EbProgramState {
    param($Item, $Running)
    if ($Item.Product -and ($Running -contains $Item.Product)) { return 'Running' }
    $c = Get-EbUninstallCommand $Item.Ref $true
    if ($c -and $c.Kind -ne 'Msi' -and [IO.Path]::IsPathRooted($c.File) -and -not (Test-Path -LiteralPath $c.File)) { return 'Missing' }
    return 'Installed'
}

if ($Mode -eq 'List') {
    $objs = @()
    $n = 0
    Show-EbFind (T '찾은 프로그램의 설치일과 상태' 'install dates and states of what was found')
    $running = @($before | Where-Object { $_.Kind -eq 'Process' -and $_.Product } | ForEach-Object { $_.Product } | Select-Object -Unique)
    # The shared parts can go when no ESTsoft program, ALYac or other ALTools trace needs them.
    $sharedFree = @($before | Where-Object { $_.Kind -ne 'Process' -and (
        ($_.Class -eq 'Protected') -or
        ($_.Kind -eq 'Program' -and ($_.Class -eq 'Unlisted' -or $_.Class -eq 'Target')) -or
        ($_.Class -eq 'Target' -and $_.Kind -ne 'Registry' -and $_.Kind -ne 'Association' -and $_.Product -ne 'ALToolsShared')) }).Count -eq 0
    foreach ($i in $before) {
        $n++
        $kp = ''; $pub = ''; $can = $false; $date = @('', ''); $state = ''
        if ($i.Kind -eq 'Program') {
            $kp = [string]$i.Ref.KeyPath; $pub = [string]$i.Ref.Publisher
            $can = [bool]($i.Ref.UninstallString -or $i.Ref.QuietUninstallString -or ([string]$i.Ref.KeyPath).StartsWith('Trace:'))
            $date = Get-EbInstallDate $i
            $state = Get-EbProgramState $i $running
        }
        $av = ($i.Kind -eq 'Program' -and ((Test-EbAntivirusName ([string]$i.Name)) -or
               ($i.Class -eq 'Extra' -and @(Get-EbExtras | Where-Object { $_.Key -eq $i.Product -and $_.AV }).Count -gt 0)))
        $use = ''
        if ($i.Class -eq 'Target' -or $av) { $use = Get-EbInstitutionUse ([string]$i.Product) $av }
        $note = ''; $vendor = ''; $src = ''; $chk = ''; $quiet = $false; $uc = ''; $ug = ''; $us = ''; $ac = ''; $ag = ''; $as = ''
        $vendorEn = ''; $acEn = ''; $agEn = ''; $asEn = ''; $group = ''; $defChecked = $false
        if ($i.Class -eq 'Extra') {
            $x = @(Get-EbExtras | Where-Object { $_.Key -eq $i.Product })[0]
            $uc = $x.Company; $ug = $x.Government; $us = $x.School
            $ac = Get-EbAdvice $x 'Company' 'ko'; $ag = Get-EbAdvice $x 'Government' 'ko'; $as = Get-EbAdvice $x 'School' 'ko'
            $acEn = Get-EbAdvice $x 'Company' 'en'; $agEn = Get-EbAdvice $x 'Government' 'en'; $asEn = Get-EbAdvice $x 'School' 'en'
            $vendorEn = Get-EbText $x 'Vendor' 'en'
            $use = $uc; $note = $ac; $vendor = $x.Vendor; $src = $x.Source; $chk = $x.Checked; $quiet = [bool]$x.Quiet
            # Ad programs start checked (R9.2, R9.3); one without an entry is removed by the tool itself.
            $group = [string](Get-EbX $x 'Group'); $defChecked = [bool](Get-EbX $x 'Default' $false)
            if ($kp.StartsWith('Trace:')) { $quiet = $true }
        }
        if ($i.Class -eq 'Target' -or $i.Class -eq 'Unlisted' -or $i.Class -eq 'Protected') {
            $vendor = $(if ($i.Class -eq 'Protected') { '이스트시큐리티' } else { '이스트소프트' })
            $vendorEn = $(if ($i.Class -eq 'Protected') { 'ESTsecurity' } else { 'ESTsoft' })
        }
        $label = ''; $labelEn = ''
        if ($i.Product -and $i.Class -eq 'Extra') {
            $x = (@(Get-EbExtras | Where-Object { $_.Key -eq $i.Product }) + @([pscustomobject]@{ Key = ''; Label = '' }))[0]
            $label = $x.Label; $labelEn = Get-EbText $x 'Label' 'en'
        } elseif ($i.Product) {
            $x = (@(Get-EbCatalog | Where-Object { $_.Key -eq $i.Product }) + @([pscustomobject]@{ Key = ''; Label = '' }))[0]
            $label = $x.Label; $labelEn = Get-EbText $x 'Label' 'en' 'P:'
        }
        $objs += [pscustomobject]@{ Id = $n; Kind = $i.Kind; Product = [string]$i.Product; ProductLabel = [string]$label; ProductLabelEn = [string]$labelEn
                                    Class = $i.Class; Name = [string]$i.Name; Version = [string]$i.Version
                                    Publisher = $pub; Location = [string]$i.Location; KeyPath = $kp; CanUninstall = $can
                                    FreeForBusiness = (Test-EbFreeForBusiness ([string]$i.Product))
                                    Antivirus = $av; OpenOnly = ($i.Kind -eq 'Program' -and (Test-EbOpenOnly $i))
                                    SharedFree = ($i.Product -eq 'ALToolsShared' -and $sharedFree); InstitutionUse = $use
                                    InstallDate = [string]$date[0]; InstallDateFrom = [string]$date[1]; State = $state
                                    Note = $note; Vendor = $vendor; Source = $src; Checked = $chk; Quiet = $quiet
                                    Group = $group; DefaultChecked = $defChecked
                                    UseCompany = $uc; UseGovernment = $ug; UseSchool = $us
                                    AdviceCompany = $ac; AdviceGovernment = $ag; AdviceSchool = $as
                                    VendorEn = $vendorEn; NoteEn = $acEn
                                    AdviceCompanyEn = $acEn; AdviceGovernmentEn = $agEn; AdviceSchoolEn = $asEn }
    }
    # The alternatives the window offers, with whether each is already installed.
    Show-EbFind (T '추천 프로그램이 설치되어 있는지' 'recommended programs already installed')
    $altHave = @()
    $names = @(Get-EbInstalledNames)
    foreach ($a in @(Get-EbAlternatives)) {
        $n++
        if ($ShowFind -and (Test-EbAltInstalled $a $names)) { $altHave += (Get-EbText $a 'Label' $script:EbLang 'A:') }
        $altHost = ''
        if ($a.Source -ne 'Builtin' -and $a.Source -ne 'Guide') { $altHost = ([Uri]$a.Page).Host }
        $objs += [pscustomobject]@{ Id = $n; Kind = 'Alternative'; Product = [string]$a.For; ProductLabel = ''
                                    Class = 'Alternative'; Name = [string]$a.Label; Version = ''; Publisher = ''
                                    Location = [string]$a.Page; KeyPath = [string]$a.Key; CanUninstall = $false
                                    FreeForBusiness = ($a.Use -eq 'Free'); Antivirus = $false; OpenOnly = $false; SharedFree = $false
                                    InstitutionUse = [string]$a.Use; InstallDate = ''; InstallDateFrom = ''
                                    State = $(if (Test-EbAltInstalled $a $names) { 'Installed' } else { '' })
                                    InstalledVersion = $(if ($a.Source -eq 'Builtin' -or $a.Source -eq 'Guide') { '' } else { Get-EbAltInstalledVersion $a })
                                    Purpose = [string]$a.Purpose; Note = [string]$a.Note; SizeMB = [int]$a.SizeMB; Host = $altHost
                                    NameEn = (Get-EbText $a 'Label' 'en' 'A:'); PurposeEn = (Get-EbText $a 'Purpose' 'en' 'A:'); NoteEn = (Get-EbText $a 'Note' 'en' 'A:') }
    }
    Show-EbFound (Format-EbFind $altHave)
    if ($ShowFind) {
        $progs = @($before | Where-Object { $_.Kind -eq 'Program' })
        Write-Host (T '@@FIND|제품별 결과:' '@@FIND|By product:')
        # What was found comes last: the log box shows its end.
        $fl = @(Get-EbFindLines $progs); $mark = T '  [없음]' '  [none]'
        foreach ($x in @($fl | Where-Object { $_.StartsWith($mark) })) { Write-Host ('@@FIND|' + $x) }
        foreach ($x in @($fl | Where-Object { -not $_.StartsWith($mark) })) { Write-Host ('@@FIND|' + $x) }
        Write-Host ((T '@@FIND|검색을 마쳤습니다. 점검할 프로그램 {0}개를 찾았습니다.' '@@FIND|Search finished. Programs to review found: {0}.') -f $progs.Count)
    }
    $json = ConvertTo-Json -InputObject @($objs) -Depth 3
    if ($JsonOut) { [IO.File]::WriteAllText($JsonOut, $json, (New-Object Text.UTF8Encoding $false)) } else { $json }
    exit 0
}

foreach ($i in $before) { Add-EbRow 'Scan' $i 'Found' '' }
if ($script:Saving -or $CancelFile) { Add-EbRec 'F' @(Get-EbPart { Get-EbFound $before }) }
Show-EbItems $before (T '찾은 항목:' 'Found:')

# What to remove. Without -SelectFile: every listed ALTools product, silently.
$selProducts = @(); $selKeys = @()
if ($SelectFile) {
    foreach ($line in [IO.File]::ReadAllLines($SelectFile, [Text.Encoding]::UTF8)) {
        $t = $line.Trim()
        if ($t.StartsWith('P:')) { $selProducts += $t.Substring(2) }
        elseif ($t.StartsWith('K:')) { $selKeys += $t.Substring(2) }
        elseif ($t.StartsWith('A:')) { $Install += $t.Substring(2) }
    }
} else {
    $selProducts = @($before | Where-Object { $_.Class -eq 'Target' -and $_.Product -and $_.Product -ne 'ALToolsShared' } |
                     ForEach-Object { $_.Product } | Select-Object -Unique)
}
$targets = @($before | Where-Object { $_.Class -eq 'Target' -and $_.Kind -ne 'Process' -and ($selProducts -contains $_.Product) })
# A K: line must name an entry this scan found (never a path taken on trust).
$uiItems = @($before | Where-Object { $_.Kind -eq 'Program' -and ($selKeys -contains [string]$_.Ref.KeyPath) -and
                                      -not ($selProducts -contains $_.Product -and $_.Class -eq 'Target') })
# ALYac and other antivirus: only its uninstaller window is opened, last; the user finishes it.
$avItems = @($uiItems | Where-Object { Test-EbOpenOnly $_ })
$avFailed = 0
$uiItems = @($uiItems | Where-Object { $avItems -notcontains $_ })
# Alternatives to install afterwards: catalog keys only, never an address from outside.
$altCatalog = @(Get-EbAlternatives)
$alts = @()
foreach ($k in @($Install | ForEach-Object { ([string]$_).Split(',') } | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique)) {
    $a = @($altCatalog | Where-Object { $_.Key -eq $k })
    if ($a.Count -eq 0) { Write-EbLog ((T "  알 수 없는 추천 프로그램 이름: {0}" "  Unknown recommended program: {0}") -f $k) 'Yellow'; continue }
    $alts += $a[0]
}
$altFailed = @()

if ($Mode -eq 'Scan') {
    foreach ($i in @($before | Where-Object { $_.Class -eq 'Target' -and $_.Kind -ne 'Process' -and $_.Product -ne 'ALToolsShared' })) {
        Add-EbRow 'Final' $i 'Remaining' 'Present'
    }
    Add-EbRow 'Summary' (New-EbItem '' '' '' '' '' '' $null) 'Scan' ("targets={0}" -f $targets.Count)
    Save-EbCsv
    if ($targets.Count -eq 0) { Exit-Eb 0 } else { Exit-Eb 1 }
}

# Products other than the ones being removed, which shared ALTools folders serve.
function Get-EbOthers {
    param($Items)
    # Installed programs (any ESTsoft one, or a picked product whose uninstall did not
    # finish) and protected products keep the shared folders; stray unknown folders,
    # settings keys and associations do not.
    @($Items | Where-Object { $_.Kind -ne 'Process' -and (
        ($_.Class -eq 'Protected') -or
        ($_.Kind -eq 'Program' -and ($_.Class -eq 'Unlisted' -or $_.Class -eq 'Target')) -or
        ($_.Class -eq 'Target' -and $_.Kind -ne 'Registry' -and $_.Kind -ne 'Association' -and $_.Product -ne 'ALToolsShared' -and -not ($selProducts -contains $_.Product))) })
}

$sharedAll = @($before | Where-Object { $_.Class -eq 'Target' -and $_.Product -eq 'ALToolsShared' })
if (-not $SelectFile -and $targets.Count -eq 0 -and $uiItems.Count -eq 0 -and @(Get-EbOthers $before).Count -eq 0) {
    $targets = $sharedAll
    if ($targets.Count -gt 0) { $selProducts += 'ALToolsShared' }
}
if ($SelectFile -and $selProducts -contains 'ALToolsShared') { $targets += $sharedAll }
if ($targets.Count -eq 0 -and $uiItems.Count -eq 0 -and $avItems.Count -eq 0 -and $alts.Count -eq 0) {
    Write-EbLog (T '삭제할 알툴즈 프로그램이 없습니다.' 'There are no ALTools programs to remove.') 'Green'
    Add-EbRow 'Summary' (New-EbItem '' '' '' '' '' '' $null) 'Remove' 'clean'
    Save-EbCsv
    Exit-Eb 0
}
if (-not $Yes) {
    $ans = Read-Host ((T "위의 '삭제 대상' {0}개를 지울까요? (Y/N)" "Remove the {0} items marked 'to remove' above? (Y/N)") -f ($targets.Count + $uiItems.Count + $avItems.Count))
    if ($ans -notmatch '^(y|yes|ㅛ|예|네)$') { $script:Cancelled = $true; Write-EbLog (T '취소했습니다.' 'Cancelled.') 'Yellow'; Save-EbCsv; Exit-Eb 1 }
}

# Alternatives are fetched and checked before anything is removed: a dead network or a bad
# signature stops the run while the PC is still as it was.
$altFiles = @{}
$altSkip = @()
$altFrom = @{}   # version before an update
$altDir = ''
$script:StepTotal = 2 * @($alts | Where-Object { $_.Source -ne 'Builtin' -and $_.Source -ne 'Guide' }).Count + @($alts | Where-Object { $_.Source -eq 'Builtin' -or $_.Source -eq 'Guide' }).Count +
                    @($targets | Where-Object { $_.Kind -eq 'Program' }).Count + $uiItems.Count + $avItems.Count + 1
Step-EbProgress (T '준비' 'Preparing') -NoCount
if ($alts.Count -gt 0) {
    Write-EbLog (T '0) 추천 프로그램 내려받기와 서명 확인' '0) Download the recommended programs and check their signatures') 'Cyan'
    $names = @(Get-EbInstalledNames)
    $altDir = Join-Path $env:TEMP ('eggcleaner_alt_' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $altDir | Out-Null
    foreach ($a in $alts) {
        if (Test-EbCancel) { break }
        if ($a.Source -eq 'Builtin' -or $a.Source -eq 'Guide') { continue }
        Step-EbProgress ((T "내려받기: {0}" "Download: {0}") -f $a.Label)
        $haveVer = if (Test-EbAltInstalled $a $names) { Get-EbAltInstalledVersion $a } else { '' }
        if (-not [Environment]::Is64BitOperatingSystem) { Write-EbLog ((T "  64비트 Windows가 아니라 건너뜀: {0}" "  Skipped, Windows is not 64-bit: {0}") -f $a.Label) 'Yellow'; $altFailed += $a.Label; $script:AltResults[[string]$a.Key] = T '실패: 64비트 Windows가 아님' 'failed: Windows is not 64-bit'; continue }
        try {
            $file = Get-EbAltInstaller $a $altDir
            if ($haveVer) {
                # Already installed: update only when the downloaded installer is newer.
                $newVer = $script:ResolvedVersion
                if (-not $newVer) { $vi = (Get-Item -LiteralPath $file).VersionInfo; $newVer = if ($vi.ProductVersion) { $vi.ProductVersion } else { $vi.FileVersion } }
                $cmp = Compare-EbVersion $newVer $haveVer
                if ($cmp -eq 1) { $altFrom[$a.Key] = $haveVer; Write-EbLog ((T "  업데이트 예정: {0} {1} -> {2}" "  Will update: {0} {1} -> {2}") -f $a.Label, $haveVer, $newVer) 'Cyan'; $altFiles[$a.Key] = $file }
                else {
                    if ($null -eq $cmp) { $script:AltResults[[string]$a.Key] = (T '이미 설치됨({0}), 판을 비교하지 못해 그대로 둠' 'already installed ({0}); versions could not be compared, left as it is') -f $haveVer; Write-EbLog ((T "  {0}: 이미 설치됨({1}). 판을 비교하지 못해 그대로 둡니다." "  {0}: already installed ({1}). The versions could not be compared; left as it is.") -f $a.Label, $haveVer) 'DarkGray' }
                    else { $script:AltResults[[string]$a.Key] = (T '이미 최신 판({0})' 'already the latest version ({0})') -f $haveVer; Write-EbLog ((T "  {0}: 이미 최신 판입니다({1})." "  {0}: already the latest version ({1}).") -f $a.Label, $haveVer) 'Green' }
                    Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
                    $altSkip += $a.Key
                }
            } else { $altFiles[$a.Key] = $file }
        }
        catch {
            Write-EbLog ((T "  {0}: {1}. 공식 페이지에서 직접 받으세요: {2}" "  {0}: {1}. Download it yourself from the official page: {2}") -f $a.Label, $_.Exception.Message, $a.Page) 'Red'
            Add-EbRow 'Remove' (New-EbItem 'Alternative' $a.For 'Alternative' $a.Label '' $a.Page $null) 'Download' 'Failed' $_.Exception.Message
            $altFailed += $a.Label
            $script:AltResults[[string]$a.Key] = (T '내려받기 실패: {0}' 'download failed: {0}') -f $_.Exception.Message
        }
    }
    if ($altFailed.Count -gt 0 -or $script:Cancelled) {
        Remove-Item -LiteralPath $altDir -Recurse -Force -ErrorAction SilentlyContinue
        if ($script:Cancelled) { Write-EbLog (T '중단했습니다. 아무것도 지우지 않았습니다.' 'Stopped. Nothing was removed.') 'Yellow'; Save-EbCsv; Exit-Eb 1 }
        Write-EbLog ((T "추천 프로그램을 준비하지 못해 아무것도 지우지 않았습니다: {0}. 그 항목을 빼고 다시 실행하세요." "Nothing was removed: a recommended program could not be prepared: {0}. Leave it out and run again.") -f ($altFailed -join ', ')) 'Red'
        Save-EbCsv
        Exit-Eb 1
    }
}

Write-EbLog (T '1) 지울 프로그램이 실행 중이면 끝내기' '1) Close the programs to remove if they are running') 'Cyan'
# Shared helper processes are stopped only when the shared parts go too.
$othersBefore = @(Get-EbOthers $before | Where-Object { -not ($_.Class -eq 'Target' -and ($selProducts -contains $_.Product)) })
$stopFirst = $selProducts
if ($othersBefore.Count -gt 0) { $stopFirst = @($selProducts | Where-Object { $_ -ne 'ALToolsShared' }) }
Stop-EbProcesses -Only $stopFirst

Write-EbLog (T '2) 프로그램 삭제' '2) Remove the programs') 'Cyan'
foreach ($i in @($targets | Where-Object { $_.Kind -eq 'Program' })) {
    if (Test-EbCancel) { break }
    Step-EbProgress ((T "삭제: {0}" "Remove: {0}") -f $i.Name)
    Remove-EbProgram $i
}
$gomPicked = $false
foreach ($i in $uiItems) {
    if (Test-EbCancel) { break }
    $xr = $null
    if ($i.Class -eq 'Extra' -and $i.Product) { $xr = @(Get-EbExtras | Where-Object { $_.Key -eq $i.Product })[0] }
    if ((Get-EbX $xr 'Group') -eq 'GOM') { $gomPicked = $true }
    if (([string]$i.Ref.KeyPath).StartsWith('Trace:')) {
        # No uninstall entry (TabService, shopping links): its traces are the program (R9.3).
        Step-EbProgress ((T "삭제: {0}" "Remove: {0}") -f $i.Name)
        $tok = Remove-EbTraces $i $xr
        if ($tok) { Write-EbLog ((T "  완료: {0}" "  Done: {0}") -f $i.Name) 'Green' }
        Add-EbRow 'Remove' $i 'RemoveProgram' $(if ($tok) { 'OK' } else { 'Failed' })
        continue
    }
    $qa = Get-EbExtraQuiet $i
    if ($qa) {
        Step-EbProgress ((T "삭제: {0}" "Remove: {0}") -f $i.Name)
        if (-not (Invoke-EbQuietUninstall $i $qa)) { Invoke-EbUiUninstall $i }
    } else {
        Step-EbProgress ((T "제거 창: {0}" "Uninstall window: {0}") -f $i.Name)
        Invoke-EbUiUninstall $i
    }
    # Its traces go only once its own uninstaller finished (R9.4).
    if ((Get-EbX $xr 'Traces' $null) -and -not $NoLeftovers) {
        if (Test-Path -LiteralPath $i.Ref.KeyPath) {
            Write-EbLog ((T "  {0}: 삭제가 끝나지 않아 남은 흔적을 그대로 둠" "  {0}: its removal did not finish; its traces are kept") -f $i.Name) 'Yellow'
        } else { [void](Remove-EbTraces $i $xr) }
    }
}
if ($gomPicked -and -not $NoLeftovers -and -not $script:Cancelled) { Remove-EbGomShared }
if ($script:Cancelled) { Write-EbLog (T '  아직 시작하지 않은 프로그램은 그대로 둡니다. 이미 지운 것의 남은 파일만 정리합니다.' '  Programs not started yet are kept. Only the leftovers of those already removed are cleaned up.') 'Yellow' }

# A product whose uninstaller failed keeps all its files, so that a retry
# (for example with -Interactive) still finds its uninstaller.
$failed = @(Get-EbUninstallItems | Where-Object { $_.Class -eq 'Target' -and $_.Product -and ($selProducts -contains $_.Product) } |
            ForEach-Object { $_.Product } | Select-Object -Unique)

if (-not $NoLeftovers) {
    Write-EbLog (T '3) 남은 서비스, 예약 작업, 시작 프로그램, 바로 가기, 폴더 지우기' '3) Remove leftover services, scheduled tasks, startup entries, shortcuts and folders') 'Cyan'
    Step-EbProgress (T '남은 파일 정리' 'Cleaning up leftovers')
    $order = @{ Service = 1; Task = 2; Startup = 3; Shortcut = 4; Folder = 5; Registry = 6; Association = 7 }
    $now = @(Get-EbAll)
    # When every ALTools product found is being removed, products whose traces only
    # appear during the uninstalls (an updater's settings key, say) go with them.
    $beforeProducts = @($before | Where-Object { $_.Class -eq 'Target' -and $_.Product -and $_.Product -ne 'ALToolsShared' } |
                        ForEach-Object { $_.Product } | Select-Object -Unique)
    $allPicked = (-not $script:Cancelled) -and @($beforeProducts | Where-Object { -not ($selProducts -contains $_) }).Count -eq 0
    if ($allPicked) {
        $selProducts += @($now | Where-Object { $_.Class -eq 'Target' -and $_.Product -and $_.Product -ne 'ALToolsShared' -and
                                                -not ($selProducts -contains $_.Product) } | ForEach-Object { $_.Product } | Select-Object -Unique)
    }
    $others = @(Get-EbOthers $now)
    $stopNow = $selProducts
    if ($others.Count -gt 0) { $stopNow = @($selProducts | Where-Object { $_ -ne 'ALToolsShared' }) }
    Stop-EbProcesses -Only $stopNow -Skip $failed
    $left = @($now | Where-Object { $_.Class -eq 'Target' -and $order.ContainsKey($_.Kind) -and
                                    (($selProducts -contains $_.Product) -or $_.Product -eq 'ALToolsShared') } |
              Sort-Object { $order[$_.Kind] }, { if ($_.Kind -eq 'Association' -and $_.Ref.Type -eq 'ext') { 1 } else { 0 } })
    foreach ($i in $left) {
        if ($failed -contains $i.Product) {
            Write-EbLog ((T "  {0} {1}: 프로그램 삭제가 끝나지 않아 그대로 둠" "  {0} {1}: kept, the program's removal did not finish") -f $i.Kind, $i.Name) 'Yellow'
            Add-EbRow 'Remove' $i ('Remove' + $i.Kind) 'Kept' 'uninstall did not finish'
            continue
        }
        # Shared ALTools folders stay while any other ESTsoft product remains.
        if ($i.Product -eq 'ALToolsShared' -and $others.Count -gt 0) {
            Write-EbLog ((T "  {0} {1}: 다른 이스트소프트 제품이 남아 있어 그대로 둠" "  {0} {1}: kept, another ESTsoft product still needs it") -f $i.Kind, $i.Name) 'DarkGray'
            Add-EbRow 'Remove' $i ('Remove' + $i.Kind) 'Kept' 'other ESTsoft products remain'
            continue
        }
        Remove-EbLeftover $i
    }
    Remove-EbEmptyRoots (@(Get-EbOthers @(Get-EbAll)).Count -eq 0)
}

if ($alts.Count -gt 0 -and -not $script:Cancelled) {
    Write-EbLog (T '4) 추천 프로그램 설치' '4) Install the recommended programs') 'Cyan'
    foreach ($a in $alts) {
        if (Test-EbCancel) { break }
        Step-EbProgress ((T "설치: {0}" "Install: {0}") -f $a.Label)
        if ($altSkip -contains $a.Key) { continue }
        if ($a.Source -eq 'Guide') { $script:AltResults[[string]$a.Key] = T '설치할 것 없음(안내만)' 'nothing to install (guide only)'; Write-EbLog ((T "  {0}: 설치할 것이 없습니다. 안내: {1}" "  {0}: nothing to install. Guide: {1}") -f $a.Label, $a.Page); continue }
        if ($a.Key -eq 'Edge') {
            if (Test-EbAltInstalled $a @()) { Set-EbPdfToEdge } else { $script:AltResults[[string]$a.Key] = T '실패: Microsoft Edge가 없음' 'failed: Microsoft Edge is missing'; Write-EbLog (T '  Microsoft Edge가 없습니다. PDF 보기 프로그램을 따로 설치하세요.' '  Microsoft Edge is missing. Install a PDF viewer yourself.') 'Yellow' }
            continue
        }
        $why = Install-EbAlternative $a $altFiles[$a.Key]
        $item = New-EbItem 'Alternative' $a.For 'Alternative' $a.Label '' $a.Page $null
        if ($why) { Write-EbLog ((T "  설치 실패: {0} ({1})" "  Install failed: {0} ({1})") -f $a.Label, $why) 'Red'; Add-EbRow 'Remove' $item 'Install' 'Failed' $why; $altFailed += $a.Label; $script:AltResults[[string]$a.Key] = (T '설치 실패: {0}' 'install failed: {0}') -f $why }
        else { $nv = Get-EbAltInstalledVersion $a; $script:AltResults[[string]$a.Key] = $(if ($altFrom[$a.Key]) { (T '업데이트 완료: {0} -> {1}' 'updated: {0} -> {1}') -f $altFrom[$a.Key], $nv } else { (T '설치 완료: {0}' 'installed: {0}') -f $nv }); Write-EbLog ((T "  설치 완료: {0} {1}" "  Installed: {0} {1}") -f $a.Label, (Get-EbAltInstalledVersion $a)) 'Green'; Add-EbRow 'Remove' $item 'Install' 'OK' }
    }
    Remove-Item -LiteralPath $altDir -Recurse -Force -ErrorAction SilentlyContinue
}

if ($alts.Count -gt 0 -and $script:Cancelled -and $altDir) { Remove-Item -LiteralPath $altDir -Recurse -Force -ErrorAction SilentlyContinue }
if ($avItems.Count -gt 0 -and -not (Test-EbCancel)) {
    Write-EbLog (T '5) 알약 등 제거 창 열기 (마무리는 사용자가 합니다)' '5) Open the uninstall windows of ALYac and others (you finish them)') 'Cyan'
    Step-EbProgress (T '알약 등 제거 창' 'Uninstall windows of ALYac and others')
    foreach ($i in $avItems) { if (-not (Open-EbUiUninstall $i)) { $avFailed++ } }
}

$final = @(Get-EbAll)
foreach ($i in @($final | Where-Object { $_.Class -eq 'Target' -and $_.Product -ne 'ALToolsShared' })) {
    Add-EbRow 'Final' $i 'Remaining' 'Present'
}
$after = @($final | Where-Object { $_.Class -eq 'Target' -and ($selProducts -contains $_.Product) -and $_.Product -ne 'ALToolsShared' })
$avKeys = @($avItems | ForEach-Object { [string]$_.Ref.KeyPath })
$uiLeft = @($final | Where-Object { $_.Kind -eq 'Program' -and ($selKeys -contains [string]$_.Ref.KeyPath) -and
                                    -not ($avKeys -contains [string]$_.Ref.KeyPath) })
$after += $uiLeft
Show-EbItems $after (T '삭제 후 남은 선택 항목:' 'Selected items left after removal:')
$status = 'clean'
if ($after.Count -gt 0 -or $avFailed -gt 0 -or $altFailed.Count -gt 0) { $status = 'remaining' }
if ($script:Cancelled) { $status = 'cancelled' } elseif ($script:RebootNeeded) { $status = 'reboot' }
Add-EbRow 'Summary' (New-EbItem '' '' '' '' '' '' $null) 'Remove' $status ("remaining={0}" -f $after.Count)
Save-EbCsv

Step-EbProgress (T '끝' 'Finished') -NoCount
if ($script:Cancelled) { Write-EbLog (T '중단했습니다. 지운 것과 남은 것은 위의 목록과 같습니다.' 'Stopped. What was removed and what is left is listed above.') 'Yellow'; Exit-Eb 1 }
if ($after.Count -gt 0) { Write-EbLog (T '일부가 남았습니다. 재부팅 후 다시 실행하거나 -Interactive 로 시도하세요.' 'Some items are left. Restart and run again, or try -Interactive.') 'Red'; Exit-Eb 1 }
if ($avFailed -gt 0) { Write-EbLog (T '알약 등의 제거 창을 열지 못했습니다. 설정 > 앱 > 설치된 앱에서 직접 제거하세요.' 'The uninstall windows of ALYac and others did not open. Remove them in Settings > Apps > Installed apps.') 'Red'; Exit-Eb 1 }
if ($altFailed.Count -gt 0) { Write-EbLog ((T "추천 프로그램 설치에 실패했습니다: {0}. 공식 페이지에서 직접 설치하세요." "Recommended programs not installed: {0}. Install them yourself from their official pages.") -f ($altFailed -join ', ')) 'Red'; Exit-Eb 1 }
if ($script:RebootNeeded) { Write-EbLog (T '완료. 사용 중이던 파일 정리를 위해 재부팅하세요.' 'Done. Restart to clean up the files that were in use.') 'Yellow'; Exit-Eb 3010 }
if ($avItems.Count -gt 0) { Write-EbLog (T '완료. 알약 등은 열린 제거 창에서 직접 마치세요.' 'Done. Finish ALYac and the others in their open uninstall windows.') 'Green'; Exit-Eb 0 }
if ($alts.Count -gt 0) { Write-EbLog (T '완료. 고른 항목을 지우고 추천 프로그램을 설치했습니다.' 'Done. The picked items are removed and the recommended programs installed.') 'Green'; Exit-Eb 0 }
Write-EbLog (T '완료. 선택한 항목을 모두 지웠습니다.' 'Done. All selected items are removed.') 'Green'
Exit-Eb 0
