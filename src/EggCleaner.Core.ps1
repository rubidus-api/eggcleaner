# EggCleaner.Core.ps1 - pure logic for egg_cleaner (no side effects).
# Windows PowerShell 5.1 compatible. Saved as UTF-8 with BOM (Korean literals).

Set-StrictMode -Version 2.0

# Product catalog. Order matters: more specific patterns first.
# Key    : stable id used in logs and when merging results into the inventory.
# Label  : Korean name as written in an inventory sheet.
# Pattern: case-insensitive regex matched against DisplayName / folder name.
function Get-EbCatalog {
    @(
        [pscustomobject]@{ Key = 'ALPDFChat';     Label = 'AL PDF 대화';     Pattern = '^(AL\s*PDF|알\s*PDF)\s*(대화|chat)' }
        [pscustomobject]@{ Key = 'ALPDFSummary';  Label = 'AL PDF 요약';     Pattern = '^(AL\s*PDF|알\s*PDF)\s*(요약|summar)' }
        [pscustomobject]@{ Key = 'ALPDF';         Label = '알PDF';           Pattern = '^(AL\s*PDF|알\s*PDF)' }
        [pscustomobject]@{ Key = 'ALZip';         Label = '알집';            Pattern = '^(알집|AL\s*Zip)' }
        [pscustomobject]@{ Key = 'ALSee';         Label = '알씨';            Pattern = '^(알씨|AL\s*See)' }
        [pscustomobject]@{ Key = 'ALCapture';     Label = '알캡처';          Pattern = '^(알캡처|알캡쳐|AL\s*Capture)' }
        [pscustomobject]@{ Key = 'ALSong';        Label = '알송';            Pattern = '^(알송|AL\s*Song)' }
        [pscustomobject]@{ Key = 'ALDrive';       Label = '알드라이브';      Pattern = '^(알드라이브|AL\s*Drive)' }
        [pscustomobject]@{ Key = 'ALKeeper';      Label = '알키퍼';          Pattern = '^(알키퍼|AL\s*Keeper)' }
        [pscustomobject]@{ Key = 'ALQuickView';   Label = '알퀵뷰';          Pattern = '^(알퀵뷰|AL\s*Quick\s*View)' }
        [pscustomobject]@{ Key = 'Picnic';        Label = '피크닉';          Pattern = '^(피크닉|Picnic)' }
        [pscustomobject]@{ Key = 'ALClip';        Label = '알클립';          Pattern = '^(알클립|AL\s*Clip)' }
        [pscustomobject]@{ Key = 'ALPen';         Label = '알펜';            Pattern = '^(알펜|AL\s*Pen)' }
        [pscustomobject]@{ Key = 'ALTab';         Label = '알탭';            Pattern = '^(알탭|AL\s*Tab)' }
        [pscustomobject]@{ Key = 'ALMind';        Label = '알마인드';        Pattern = '^(알마인드|AL\s*Mind)' }
        [pscustomobject]@{ Key = 'ALFTP';         Label = '알FTP';           Pattern = '^(알\s*FTP|AL\s*FTP)' }
        [pscustomobject]@{ Key = 'ALToolsUpdate'; Label = '알툴즈업데이트';  Pattern = '^(ALUpdate$|(알툴즈|AL\s*Tools)\s*(업데이트|update))' }
        [pscustomobject]@{ Key = 'ALManager';     Label = '알매니저';        Pattern = '^(알\s*매니저|알툴즈\s*매니저|AL\s*Manager|AL\s*Tools\s*Manager)' }
        [pscustomobject]@{ Key = 'ALTools';       Label = '알툴즈';          Pattern = '^(알툴즈|AL\s*Tools)' }
        # Shared parts of all ALTools products: license, context menu, update
        # helpers, ad/notice banners (names seen on a real install). Removed only
        # when no other ESTsoft product is left.
        [pscustomobject]@{ Key = 'ALToolsShared'; Label = '알툴즈 공용 구성 요소'; Pattern = '^(Common|ALAuth|ALCM|ALSTS\d*|ALNotify|ALBanner|ALAd\d*|Aplus|Popats|turkey|ecrs\d*)$' }
    )
}

# ALTools products free everywhere, including companies, public institutions and
# schools. Source: altools.co.kr FAQ no=263, licence policy ("이외의 알캡처, 알송
# 제품은 어디서나 무료입니다"; licence needed for ALZip, ALSee, ALPDF, ALYac, ALDrive).
# Checked 2026-11-27.
$script:EbFreeForBusiness = @('ALCapture', 'ALSong')

function Test-EbFreeForBusiness {
    param([string]$Key)
    return ($script:EbFreeForBusiness -contains $Key)
}

# Use at companies, public institutions and schools, by the same licence policy:
# Licensed (licence needed), Free, Tool (installer/updater helper), Remove (the
# policy does not name it as free: remove it like the others), '' (not an ALTools product).
$script:EbLicensed = @('ALZip', 'ALSee', 'ALPDF', 'ALDrive')
$script:EbTools = @('ALManager', 'ALToolsUpdate', 'ALToolsShared')

function Get-EbInstitutionUse {
    param([string]$Key, [bool]$Antivirus = $false)
    if ($Antivirus) { return 'Licensed' }
    if ([string]::IsNullOrEmpty($Key)) { return '' }
    if (Test-EbFreeForBusiness $Key) { return 'Free' }
    if ($script:EbLicensed -contains $Key) { return 'Licensed' }
    if ($script:EbTools -contains $Key) { return 'Tool' }
    return 'Remove'
}

# Registry InstallDate (yyyyMMdd) as yyyy-MM-dd, or ''.
function ConvertTo-EbDate {
    param([string]$Raw)
    if ([string]::IsNullOrWhiteSpace($Raw)) { return '' }
    $m = [regex]::Match($Raw.Trim(), '^(\d{4})(\d{2})(\d{2})$')
    if (-not $m.Success) { return '' }
    $y = [int]$m.Groups[1].Value; $mo = [int]$m.Groups[2].Value; $d = [int]$m.Groups[3].Value
    if ($y -lt 1990 -or $mo -lt 1 -or $mo -gt 12 -or $d -lt 1 -or $d -gt 31) { return '' }
    return ('{0:D4}-{1:D2}-{2:D2}' -f $y, $mo, $d)
}

function Test-EbAntivirusName {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return $false }
    return ($Name.Trim() -match '^(알약|AL\s*Yac)')
}

# Products from the same publisher that must never be touched (antivirus etc.).
$script:EbProtectedPattern = '(알약|AL\s*Yac|ESTsecurity|이스트시큐리티)'
$script:EbPublisherPattern = '(ESTsoft|이스트소프트)'

function Test-EbProtected {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return $false }
    return ($Text -match $script:EbProtectedPattern)
}

# Test-only: when EGG_TEST_SCOPE is set, registry entries, services, tasks,
# startup entries, shortcuts and processes count only if their name starts
# with it, so a test can run on a PC that has real ALTools installed.
function Test-EbInScope {
    param([string]$Name)
    $scope = $env:EGG_TEST_SCOPE
    if ([string]::IsNullOrEmpty($scope)) { return $true }
    if ([string]::IsNullOrEmpty($Name)) { return $false }
    return $Name.StartsWith($scope, [System.StringComparison]::OrdinalIgnoreCase)
}

function Test-EbPublisher {
    param([string]$Publisher)
    if ([string]::IsNullOrEmpty($Publisher)) { return $false }
    return ($Publisher -match $script:EbPublisherPattern)
}

# Name -> catalog key, or $null. Protected names never resolve.
function Resolve-EbProductName {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return $null }
    $n = $Name.Trim()
    if (Test-EbProtected $n) { return $null }
    foreach ($p in Get-EbCatalog) {
        if ($n -match $p.Pattern) { return $p.Key }
    }
    return $null
}

# A program name that starts with "AL" (upper case) or "알": maybe an ALTools
# product under another name. Listed for the user, never removed automatically.
function Test-EbSuspectName {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return $false }
    return ($Name.Trim() -cmatch '^(AL|알)')
}

# Classify an Uninstall registry entry.
# Returns 'Target' (listed product), 'Protected' (e.g. ALYac: report only),
# 'Unlisted' (ESTsoft but not in catalog: report only), 'Suspect' (another
# program whose name starts with AL/알: report only) or 'Ignore'.
function Get-EbEntryClass {
    param([string]$DisplayName, [string]$Publisher, [string]$PathHint = '')
    $c = Get-EbEntryClassCore $DisplayName $Publisher $PathHint
    if ($c -eq 'Ignore' -and (Test-EbSuspectName $DisplayName)) { return 'Suspect' }
    return $c
}

# Other programs the window offers to clean up too (owner, 2026-11-28): listed in their own group
# "함께 정리하는 프로그램", unchecked, removed with their own uninstaller window. Use: as Get-EbInstitutionUse.
function Get-EbExtras {
    @(
        [pscustomobject]@{ Key = 'GOMPlayer'; Label = '곰플레이어'; Pattern = '^(곰플레이어|GOM\s*Player)'
                           Publisher = 'GOM|Gretech|그래텍|곰앤컴퍼니'; Use = 'Licensed'; AV = $false }
        [pscustomobject]@{ Key = 'PotPlayer'; Label = '팟플레이어'; Pattern = '^((다음|카카오|Daum|Kakao)\s*)?(팟플레이어|PotPlayer)'
                           Publisher = 'Kakao|Daum|카카오'; Use = 'Licensed'; AV = $false }
        [pscustomobject]@{ Key = 'V3Lite'; Label = 'V3 Lite'; Pattern = '^(AhnLab\s+|안랩\s+)?V3\s*Lite'
                           Publisher = 'AhnLab|안랩'; Use = 'Licensed'; AV = $true }
        [pscustomobject]@{ Key = 'Avast'; Label = '어베스트 백신'; Pattern = '^(Avast|어베스트)'
                           Publisher = 'Avast|Gen Digital|AVAST'; Use = 'Licensed'; AV = $true }
        [pscustomobject]@{ Key = 'McAfee'; Label = '맥아피'; Pattern = '^(McAfee|맥아피)'
                           Publisher = 'McAfee'; Use = 'Licensed'; AV = $true }
    )
}

function Resolve-EbExtra {
    param([string]$DisplayName, [string]$Publisher)
    foreach ($x in Get-EbExtras) {
        if ($DisplayName -match $x.Pattern -and ([string]::IsNullOrWhiteSpace($Publisher) -or $Publisher -match $x.Publisher)) { return $x.Key }
    }
    return $null
}

function Get-EbEntryClassCore {
    param([string]$DisplayName, [string]$Publisher, [string]$PathHint = '')
    if ([string]::IsNullOrWhiteSpace($DisplayName)) { return 'Ignore' }
    if (Resolve-EbExtra $DisplayName $Publisher) { return 'Extra' }
    if ((Test-EbProtected $DisplayName) -or (Test-EbProtected $Publisher)) {
        if ((Test-EbPublisher $Publisher) -or (Test-EbProtected $Publisher)) { return 'Protected' }
        return 'Ignore'
    }
    $key = Resolve-EbProductName $DisplayName
    $isPub = Test-EbPublisher $Publisher
    if ($key) {
        # A matching name from a foreign publisher is somebody else's program.
        if ($isPub) { return 'Target' }
        if (-not [string]::IsNullOrWhiteSpace($Publisher)) { return 'Ignore' }
        # No publisher: an English prefix (Picnic, ALPen...) is too weak on its own. The Korean
        # name or an install path under ESTsoft makes it ALTools; otherwise it is only a suspect.
        if ($DisplayName -match '^\s*[가-힣]' -or $PathHint -match '\\ESTsoft\\') { return 'Target' }
        return 'Suspect'
    }
    if ($isPub) { return 'Unlisted' }
    return 'Ignore'
}

# File-association ProgIDs written by ALTools products (ALZip.7z, ALPDF.AssocFile.PDF ...).
$script:EbProgIdPattern = '^(ALZip|ALSee|ALPDF|ALSong|ALCapture|ALDrive|ALQuickView|ALQuickview|ALTab|ALPen|ALClip|ALKeeper)\.'

# Product key of an ALTools ProgID, or $null.
function Resolve-EbProgId {
    param([string]$ProgId)
    if ([string]::IsNullOrWhiteSpace($ProgId)) { return $null }
    if ($ProgId -notmatch $script:EbProgIdPattern) { return $null }
    return Resolve-EbProductName ($ProgId.Split('.')[0])
}

# Product key for a file system path: the folder right after "\ESTsoft\",
# then the file name as a fallback. $null if not an ESTsoft path or protected.
function Resolve-EbProductFromPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    if (Test-EbProtected $Path) { return $null }
    $m = [regex]::Match($Path, '\\(ESTsoft|이스트소프트)\\([^\\"]+)', 'IgnoreCase')
    if (-not $m.Success) { return $null }
    $key = Resolve-EbProductName $m.Groups[2].Value
    if ($key -and $key -ne 'ALToolsShared') { return $key }
    # A file in a shared folder (Common\ALCapture.exe) belongs to its product.
    $leaf = [regex]::Match($Path, '([^\\"]+?)(\.exe|\.dll)?"?(\s+[-/].*)?\s*$', 'IgnoreCase')
    if ($leaf.Success) {
        $lk = Resolve-EbProductName $leaf.Groups[1].Value
        if ($lk) { return $lk }
    }
    return $key
}

function Test-EbEstsoftPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if (Test-EbProtected $Path) { return $false }
    return ($Path -match '\\(ESTsoft|이스트소프트)\\')
}

# Split "C:\a b\x.exe" /arg or C:\x.exe /arg into File + Args.
function Split-EbCommandLine {
    param([string]$CommandLine)
    $c = ''
    if ($CommandLine) { $c = $CommandLine.Trim() }
    if ($c -eq '') { return $null }
    if ($c.StartsWith('"')) {
        $end = $c.IndexOf('"', 1)
        if ($end -lt 0) { return [pscustomobject]@{ File = $c.Trim('"'); Args = '' } }
        return [pscustomobject]@{ File = $c.Substring(1, $end - 1); Args = $c.Substring($end + 1).Trim() }
    }
    # Unquoted: take the shortest prefix ending in .exe (paths with spaces).
    $m = [regex]::Match($c, '^(.+?\.exe)(\s+(.*))?$', 'IgnoreCase')
    if ($m.Success) { return [pscustomobject]@{ File = $m.Groups[1].Value; Args = $m.Groups[3].Value.Trim() } }
    $sp = $c.IndexOf(' ')
    if ($sp -lt 0) { return [pscustomobject]@{ File = $c; Args = '' } }
    return [pscustomobject]@{ File = $c.Substring(0, $sp); Args = $c.Substring($sp + 1).Trim() }
}

# Build the command that removes one Uninstall entry.
# Entry needs: KeyName, UninstallString, QuietUninstallString, WindowsInstaller.
# Interactive = $true runs the vendor uninstaller without silent switches.
# Returns File, Args, Kind (Msi|Quiet|Inno|Nsis|Interactive) or $null.
function Get-EbUninstallCommand {
    param($Entry, [bool]$Interactive = $false)
    $u = [string]$Entry.UninstallString
    $q = [string]$Entry.QuietUninstallString
    $guid = $null
    if ([string]$Entry.KeyName -match '^\{[0-9A-Fa-f\-]{36}\}$') { $guid = $Entry.KeyName }
    $isMsi = ($Entry.WindowsInstaller -eq 1) -or ($u -match 'msiexec')
    if ($isMsi) {
        if (-not $guid) {
            $g = [regex]::Match($u, '\{[0-9A-Fa-f\-]{36}\}')
            if ($g.Success) { $guid = $g.Value }
        }
        if ($guid) {
            $a = "/x $guid /norestart"
            if (-not $Interactive) { $a = "/x $guid /qn /norestart" }
            return [pscustomobject]@{ File = 'msiexec.exe'; Args = $a; Kind = 'Msi' }
        }
    }
    $s = Split-EbCommandLine $u
    if ((-not $s) -and $q) { $s = Split-EbCommandLine $q }
    if (-not $s) { return $null }
    # REG_SZ values may hold %vars% that only REG_EXPAND_SZ would have expanded.
    $s.File = [Environment]::ExpandEnvironmentVariables($s.File)
    if ($Interactive) { return [pscustomobject]@{ File = $s.File; Args = $s.Args; Kind = 'Interactive' } }
    # ALTools use Inno Setup. Their QuietUninstallString says only /SILENT,
    # which still shows windows: use the stronger Inno switches instead.
    $leaf = [System.IO.Path]::GetFileName($s.File)
    if ($leaf -match '^unins\d+\.exe$') {
        $add = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART'
        return [pscustomobject]@{ File = $s.File; Args = (Join-EbArgs $s.Args $add '/VERYSILENT'); Kind = 'Inno' }
    }
    if ($q) {
        $qs = Split-EbCommandLine $q
        if ($qs) { return [pscustomobject]@{ File = [Environment]::ExpandEnvironmentVariables($qs.File); Args = $qs.Args; Kind = 'Quiet' } }
    }
    # ESTsoft setup programs are NSIS based; NSIS takes /S (case-sensitive).
    return [pscustomobject]@{ File = $s.File; Args = (Join-EbArgs $s.Args '/S' '/S'); Kind = 'Nsis' }
}

# True only when the uninstaller is given by a full path that does not exist. A bare name
# (rundll32.exe) is found through PATH by Windows, so it is never called missing.
function Test-EbUninstallerMissing {
    param([string]$File)
    if ([string]::IsNullOrWhiteSpace($File)) { return $false }
    $f = [Environment]::ExpandEnvironmentVariables($File)
    if (-not [IO.Path]::IsPathRooted($f)) { return $false }
    return (-not (Test-Path -LiteralPath $f))
}

# One argument for a command line (CommandLineToArgvW rules): quotes, inner quotes dropped,
# trailing backslashes doubled so they do not escape the closing quote.
function ConvertTo-EbQuotedArg {
    param([string]$Value)
    $v = ([string]$Value).Replace('"', '')
    $m = [regex]::Match($v, '\\+$')
    if ($m.Success) { $v = $v + $m.Value }
    return '"' + $v + '"'
}

function Join-EbArgs {
    param([string]$Existing, [string]$Add, [string]$Marker)
    $e = ''
    if ($Existing) { $e = $Existing.Trim() }
    if ($e -cmatch ('(^|\s)' + [regex]::Escape($Marker) + '(\s|$)')) { return $e }
    if ($e -eq '') { return $Add }
    return "$e $Add"
}

# A leftover folder may be deleted only if it is a product folder directly
# below an ESTsoft root (never the root itself, never a protected product).
function Test-EbSafeLeftoverFolder {
    param([string]$Path, [string[]]$Roots)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if (Test-EbProtected $Path) { return $false }
    $full = $Path.TrimEnd('\')
    foreach ($r in $Roots) {
        if ([string]::IsNullOrWhiteSpace($r)) { continue }
        $root = $r.TrimEnd('\')
        if ($root -notmatch '\\(ESTsoft|이스트소프트)$') { continue }
        $parent = Split-Path -Parent $full
        if (($parent -ieq $root) -and ($full.Length -gt $root.Length + 1)) {
            return [bool](Resolve-EbProductName (Split-Path -Leaf $full))
        }
    }
    return $false
}

# Inventory row -> did the final scan of that PC still find the product?
# Results: objects with Label, Product, Phase ('Final'), Status.
# Alternatives offered after removal (owner's list, 2026-11-28; ops/plans/active/2026-11-28-alternatives.md).
# For      : the ALTools product it replaces (catalog key); Purpose: what it is for (Korean, shown in the window)
# Source   : how the latest installer is found:
#              Url        a fixed https address that always serves the latest (it may redirect)
#              Page       an https page; Pattern finds the installer path; Base is prefixed
#              GithubTag  Repo's releases/latest redirect gives the tag; Asset is a format ({0} = version)
#              GithubApi  the GitHub API's latest release; Pattern picks the asset by name
#              Builtin    part of Windows; nothing is downloaded
# Signer   : regex the Authenticode signer's subject must match; the file never runs otherwise.
#            '' = the vendor publishes it unsigned (7-Zip, PDFCraft): then only https on the catalog's
#            Hosts is trusted (owner's decision 2026-11-28)
# Args     : silent install arguments ('msi' = msiexec /i /qn); Installed: uninstall DisplayName regex
# Use      : use at companies and institutions: Free, or the note to show
function Get-EbAlternatives {
    @(
        [pscustomobject]@{ Key = 'Bandizip';  For = 'ALZip';     Purpose = '압축';           Label = '반디집';   Use = 'Free'
                           Page = 'https://www.bandisoft.com/bandizip/'; Source = 'Url'; Url = 'https://www.bandisoft.com/bandizip/dl.php?web'
                           Signer = 'Bandisoft International'; Args = '/S'; Installed = '^Bandizip'; SizeMB = 8; Note = '' }
        [pscustomobject]@{ Key = 'SevenZip';  For = 'ALZip';     Purpose = '압축';           Label = '7-Zip';    Use = 'Free'
                           Page = 'https://www.7-zip.org/'; Source = 'GithubTag'; Repo = 'ip7z/7zip'; Asset = '7z{1}-x64.exe'; Hosts = 'github.com'
                           Signer = ''; Args = '/S'; Installed = '^7-Zip'; SizeMB = 2; Note = '서명이 없어 공식 주소에서만 받습니다.' }
        [pscustomobject]@{ Key = 'Honeyview'; For = 'ALSee';     Purpose = '사진 보기';      Label = '꿀뷰';     Use = 'Free'
                           Page = 'https://www.bandisoft.com/honeyview/'; Source = 'Url'; Url = 'https://www.bandisoft.com/honeyview/dl.php?web'
                           Signer = 'Bandisoft International'; Args = '/S'; Installed = '^(Honeyview|꿀뷰)'; SizeMB = 7
                           Note = '개발이 끝나 더 이상 업데이트되지 않습니다.' }
        [pscustomobject]@{ Key = 'AIMP';      For = 'ALSong';    Purpose = '음악 재생';      Label = 'AIMP';     Use = 'Free'
                           Page = 'https://www.aimp.ru/'; Source = 'Url'; Url = 'https://www.aimp.ru/?do=download.file&id=3'
                           Signer = 'Izmaylov Artem'; Args = '/AUTO /SILENT'; Installed = '^AIMP'; SizeMB = 21; Note = '' }
        [pscustomobject]@{ Key = 'Edge';      For = 'ALPDF';     Purpose = 'PDF 보기';       Label = 'Microsoft Edge'; Use = 'Free'
                           Page = 'https://www.microsoft.com/edge'; Source = 'Builtin'; Url = ''
                           Signer = ''; Args = ''; Installed = '^Microsoft Edge$'; SizeMB = 0; Note = 'Windows에 들어 있습니다. 내려받지 않습니다.' }
        [pscustomobject]@{ Key = 'PDFCraft';  For = 'ALPDF';     Purpose = 'PDF 편집';       Label = 'PDFCraft'; Use = 'Free'
                           Page = 'https://github.com/PDFCraftTool/pdfcraft'; Source = 'GithubApi'; Repo = 'PDFCraftTool/pdfcraft'; Pattern = '_x64-setup\.exe$'; Hosts = 'github.com'
                           Signer = ''; Args = '/S'; Installed = '^PDFCraft'; SizeMB = 460
                           Note = '알파판입니다. 설치 파일이 큽니다(약 460 MB). 서명이 없어 공식 주소에서만 받습니다. 현재 사용자에게만 설치됩니다.' }
        [pscustomobject]@{ Key = 'NAPS2';     For = 'ALPDF';     Purpose = 'PDF 스캔·순서 변경'; Label = 'NAPS2'; Use = 'Free'
                           Page = 'https://www.naps2.com/'; Source = 'GithubTag'; Repo = 'cyanfish/naps2'; Asset = 'naps2-{0}-win-x64.msi'
                           Signer = 'NAPS2 Software'; Args = 'msi'; Installed = '^NAPS2'; SizeMB = 54; Note = '' }
        [pscustomobject]@{ Key = 'Greenshot'; For = 'ALCapture'; Purpose = '화면 캡처';      Label = 'Greenshot'; Use = 'Free'
                           Page = 'https://getgreenshot.org/'; Source = 'GithubTag'; Repo = 'greenshot/greenshot'; Asset = 'Greenshot-INSTALLER-{0}-RELEASE.exe'
                           Signer = 'Thomas Braun'; Args = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /ALLUSERS'; Installed = '^Greenshot'; SizeMB = 4
                           Note = '설치가 끝나면 Greenshot과 후원 안내 웹 페이지가 열릴 수 있습니다.' }
        [pscustomobject]@{ Key = 'SnipGuide'; For = 'ALCapture'; Purpose = '화면 캡처(Windows 기본)'; Label = 'Windows 캡처 도구'; Use = 'Free'
                           Page = 'https://github.com/rubidus-api/egg_cleaner/releases/latest/download/windows-capture-guide-ko.pdf'; Source = 'Guide'; Url = ''
                           Signer = ''; Args = ''; Installed = '^$'; SizeMB = 0
                           Note = 'Windows에 들어 있습니다. 두 번 누르면 쓰는 법(PDF)을 엽니다.' }
        [pscustomobject]@{ Key = 'ShareX';    For = 'ALCapture'; Purpose = '화면 캡처';      Label = 'ShareX';   Use = 'Free'
                           Page = 'https://getsharex.com/'; Source = 'GithubTag'; Repo = 'ShareX/ShareX'; Asset = 'ShareX-{0}-setup-x64.exe'
                           Signer = 'Ember Swan'; Args = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /NORUN /SP-'; Installed = '^ShareX'; SizeMB = 170; Note = '' }
    )
}

# The version in a GitHub release tag ('v1.3.328' -> '1.3.328'); '' when it holds none.
function Get-EbTagVersion {
    param([string]$Tag)
    $m = [regex]::Match([string]$Tag, '(\d+(\.\d+)+)')
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}

# Is a signature acceptable? Status Valid and a signer subject matching the catalog's pattern.
function Test-EbSignerMatch {
    param([string]$Status, [string]$Subject, [string]$Pattern)
    if ([string]::IsNullOrWhiteSpace($Pattern)) { return $false }
    return ($Status -eq 'Valid' -and [string]$Subject -match $Pattern)
}

# For a vendor that publishes unsigned installers: the address must be https on one of its hosts.
function Test-EbOfficialUrl {
    param([string]$Url, [string]$Hosts)
    if (-not (Test-EbHttpsUrl $Url) -or [string]::IsNullOrWhiteSpace($Hosts)) { return $false }
    $h = ([Uri]$Url).Host.ToLowerInvariant()
    return [bool](@($Hosts.Split(',') | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ -and $h -eq $_ }).Count)
}

# A GitHub release asset name: {0} = version (26.06), {1} = the same without dots (2606).
function Format-EbAssetName {
    param([string]$Format, [string]$Version)
    return ($Format -f $Version, ($Version -replace '\.', ''))
}

# An https URL only (downloads never follow plain http or file paths).
function Test-EbHttpsUrl {
    param([string]$Url)
    return ([string]$Url -match '^https://[A-Za-z0-9.-]+(/|$)')
}

function Get-EbInventoryDone {
    param([string]$SoftwareName, [string]$Location, $Results)
    $key = Resolve-EbProductName $SoftwareName
    if (-not $key) { return $null }
    # A blank location would match every run made without a label.
    if ([string]::IsNullOrWhiteSpace($Location)) { return $null }
    $runs = @($Results | Where-Object { $_.Label -eq $Location -and $_.Phase -eq 'Summary' })
    if ($runs.Count -eq 0) { return $null }
    # Use the newest run of that PC.
    $last = ($runs | Sort-Object Time | Select-Object -Last 1).RunId
    $left = @($Results | Where-Object { $_.RunId -eq $last -and $_.Phase -eq 'Final' -and $_.Product -eq $key })
    return ($left.Count -eq 0)
}
