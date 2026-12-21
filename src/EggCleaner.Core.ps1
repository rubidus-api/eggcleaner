# EggCleaner.Core.ps1 - pure logic for eggcleaner (no side effects).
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
# Programs to review (not ESTsoft): never checked by default; removed with their own uninstaller (silent only when Quiet is set).
function Get-EbExtras {
    # Programs to review at companies, public institutions and schools (owner, 2026-11-28; plan
    # ops/plans/active/2026-11-28-broaden-scope.md). Company/Government/School: Free | Licensed (not
    # allowed without a licence) | Paid (a paid product: confirm the licence) | Check (no source found).
    # Cond: the free and the paid edition look the same here, so advice says "무료판이라면".
    # Exclude: names of paid editions that must not match. Source: where the terms were read (2026-11-28).
    @(
        [pscustomobject]@{ Key = 'GOMPlayer'; Label = '곰플레이어'; Vendor = '곰앤컴퍼니'; Pattern = '^(곰플레이어|GOM\s*Player)'; Publisher = 'GOM|Gretech|그래텍|곰앤컴퍼니'; Exclude = 'Plus|플러스|\+|Biz|Business|비즈니스'
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $false; AV = $false
                           Remark = '회사·교육기관·공공기관은 곰플레이어+ Biz를 사야 합니다.'; Source = 'https://www.gomlab.com/b2b-business-institution'; Checked = '2026-11-28'; Quiet = ''
                           Group = 'GOM'; Traces = (Get-EbGomTraces 'GOMPlayer') }
        [pscustomobject]@{ Key = 'PotPlayer'; Label = '팟플레이어'; Vendor = '카카오'; Pattern = '^((다음|카카오|Daum|Kakao)\s*)?(팟플레이어|PotPlayer)'; Publisher = 'Kakao|Daum|카카오'; Exclude = ''
                           Company = 'Free'; Government = 'Free'; School = 'Free'; Cond = $false; AV = $false
                           Remark = ''; Source = 'owner 2026-11-28'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'V3Lite'; Label = 'V3 Lite'; Vendor = '안랩'; Pattern = '^(AhnLab\s+|안랩\s+)?V3\s*Lite'; Publisher = 'AhnLab|안랩'; Exclude = ''
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $false; AV = $true
                           Remark = '약관상 개인의 비영리 용도로만 쓸 수 있고, 단체가 쓰는 컴퓨터에는 설치할 수 없습니다(기관용 V3는 유료).'; Source = 'https://download.ahnlab.com/kr/site/library/[AhnLab]V3_EULA_KOR_free.pdf'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'Avast'; Label = '어베스트 무료 백신'; Vendor = 'Gen Digital'; Pattern = '^(Avast\s+Free\s+Antivirus|어베스트\s*무료)'; Publisher = 'Avast|Gen Digital|AVAST'; Exclude = ''
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $false; AV = $true
                           Remark = '제작사 약관(2.1.2항)은 무료판을 개인과 가족의 비상업 용도로만 허가하고, 회사·정부기관·비영리단체·교육기관에는 허가하지 않습니다. 협찬으로 자주 함께 설치됩니다.'; Source = 'https://www.avg.com/en-us/eula'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'AVG'; Label = 'AVG 무료 백신'; Vendor = 'Gen Digital'; Pattern = '^AVG\s+(AntiVirus\s+)?Free'; Publisher = 'AVG|Avast|Gen Digital'; Exclude = ''
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $false; AV = $true
                           Remark = '제작사 약관(2.1.2항)은 무료판을 개인과 가족의 비상업 용도로만 허가하고, 회사·정부기관·비영리단체·교육기관에는 허가하지 않습니다. 협찬으로 자주 함께 설치됩니다.'; Source = 'https://www.avg.com/en-us/eula'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'Kaspersky'; Label = '카스퍼스키 무료 백신'; Vendor = 'Kaspersky'; Pattern = '^Kaspersky\s+(Free|Security\s+Cloud\s*-?\s*Free)'; Publisher = 'Kaspersky|AO Kaspersky'; Exclude = ''
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $true
                           Remark = '무료판 약관을 찾지 못했습니다. 같은 회사의 다른 무료 제품 약관은 개인의 비상업 용도만 허용합니다. 설치할 때 나온 약관을 확인하세요.'; Source = 'https://support.kaspersky.com/us/kscloud18/activation/13385'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'McAfee'; Label = '맥아피'; Vendor = 'McAfee'; Pattern = '^(McAfee|맥아피)'; Publisher = 'McAfee'; Exclude = 'Endpoint|ePolicy|Agent|Enterprise|Data Exchange|Trellix|WebAdvisor'
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $true
                           Remark = '다른 프로그램을 설치할 때 체험판이 협찬으로 자주 함께 설치됩니다.'; Source = 'vendor product pages'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'McAfeeWebAdvisor'; Label = '맥아피 웹어드바이저'; Vendor = 'McAfee'; Pattern = '^McAfee\s*WebAdvisor'; Publisher = 'McAfee'; Exclude = ''
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '다른 프로그램을 설치할 때 협찬으로 자주 함께 설치되는 브라우저 도구입니다. 필요 없으면 지우세요.'; Source = 'not found'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'Norton'; Label = '노턴'; Vendor = 'Gen Digital'; Pattern = '^(Norton|노턴)'; Publisher = 'Norton|Gen Digital|NortonLifeLock|Symantec'; Exclude = ''
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $true
                           Remark = '체험판으로 함께 설치되는 경우가 많습니다.'; Source = 'vendor product pages'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'CCleaner'; Label = 'CCleaner 무료판'; Vendor = 'Gen Digital'; Pattern = '^CCleaner'; Publisher = 'Piriform|Gen Digital|CCleaner'; Exclude = 'Business|Professional|Technician|Pro\b'
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $true; AV = $false
                           Remark = '제작사 약관(2.1.2항)은 무료판을 개인과 가족의 비상업 용도로만 허가하고, 회사·정부기관·비영리단체·교육기관에는 허가하지 않습니다.'; Source = 'https://www.avg.com/en-us/eula'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'IObit'; Label = 'IObit 프로그램'; Vendor = 'IObit'; Pattern = '^(Driver Booster|Advanced SystemCare|IObit)'; Publisher = 'IObit'; Exclude = ''
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '협찬으로 자주 함께 설치되는 PC 관리 프로그램입니다. 필요 없으면 지우세요.'; Source = 'not found'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'Opera'; Label = '오페라 브라우저'; Vendor = 'Opera'; Pattern = '^Opera\b'; Publisher = 'Opera'; Exclude = ''
                           Company = 'Free'; Government = 'Free'; School = 'Free'; Cond = $false; AV = $false
                           Remark = '협찬으로 자주 함께 설치됩니다. 쓰지 않으면 지우세요.'; Source = 'opera.com'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'IrfanView'; Label = 'IrfanView'; Vendor = 'Irfan Skiljan'; Pattern = '^IrfanView'; Publisher = 'Irfan|Skiljan'; Exclude = ''
                           Company = 'Licensed'; Government = 'Check'; School = 'Free'; Cond = $false; AV = $false
                           Remark = '가정과 교육기관(학교·대학·박물관·도서관)은 무료, 회사는 등록(구매)해야 합니다(제작사 안내).'; Source = 'https://www.irfanview.com/main_what_is_engl.htm'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'XnView'; Label = 'XnView'; Vendor = 'XnSoft'; Pattern = '^XnView'; Publisher = 'XnSoft|Gougelet|XnView'; Exclude = ''
                           Company = 'Licensed'; Government = 'Check'; School = 'Free'; Cond = $false; AV = $false
                           Remark = '개인·교육용(비영리 단체 포함)은 무료, 회사에서 쓰려면 라이선스를 사야 합니다(제작사 안내).'; Source = 'https://www.xnview.com/en/xnviewmp/'; Checked = '2026-11-28'; Quiet = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' }
        [pscustomobject]@{ Key = 'FastStoneViewer'; Label = 'FastStone Image Viewer'; Vendor = 'FastStone'; Pattern = '^FastStone Image Viewer'; Publisher = 'FastStone'; Exclude = ''
                           Company = 'Licensed'; Government = 'Check'; School = 'Free'; Cond = $false; AV = $false
                           Remark = '개인·교육용만 무료이고, 회사에서 쓰려면 상용 라이선스를 사야 합니다(제작사 안내).'; Source = 'https://www.faststone.org/order.htm'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'PicPick'; Label = '픽픽'; Vendor = 'NGWIN'; Pattern = '^(PicPick|픽픽)'; Publisher = 'NGWIN|PicPick'; Exclude = ''
                           Company = 'Licensed'; Government = 'Check'; School = 'Check'; Cond = $true; AV = $false
                           Remark = '개인·비상업 용도만 무료이고, 업무·상업 용도는 라이선스가 필요합니다(제작사 FAQ).'; Source = 'https://picpick.app/en/'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'TeamViewer'; Label = 'TeamViewer'; Vendor = 'TeamViewer'; Pattern = '^TeamViewer'; Publisher = 'TeamViewer'; Exclude = ''
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $true; AV = $false
                           Remark = '무료판은 개인 용도만 허용하고, 업무·조직 안의 사용은 상업적 사용으로 봅니다(제작사 약관).'; Source = 'https://www.teamviewer.com/en/legal/eula/'; Checked = '2026-11-28'; Quiet = '/S' }
        [pscustomobject]@{ Key = 'AnyDesk'; Label = 'AnyDesk'; Vendor = 'AnyDesk'; Pattern = '^AnyDesk'; Publisher = 'AnyDesk|philandro'; Exclude = ''
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $true; AV = $false
                           Remark = '무료판은 개인·비상업 용도만 허용하며, 학교가 학교 장비를 지원하는 것도 상업적 사용으로 봅니다(제작사 안내).'; Source = 'https://anydesk.com/en/terms'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'Bandicam'; Label = '반디캠'; Vendor = '반디캠컴퍼니'; Pattern = '^(Bandicam|반디캠)'; Publisher = 'Bandicam|Bandisoft'; Exclude = ''
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $true; AV = $false
                           Remark = '회사·학교·관공서에서 업무로 쓰려면 기업·교육용 라이선스가 필요합니다(제작사 안내).'; Source = 'https://www.bandicam.co.kr/store/buynow.php'; Checked = '2026-11-28'; Quiet = '/S' }
        [pscustomobject]@{ Key = 'BandiView'; Label = '반디뷰'; Vendor = '반디소프트'; Pattern = '^(BandiView|반디뷰)'; Publisher = 'Bandisoft'; Exclude = ''
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $true; AV = $false
                           Remark = '평가판은 가정의 비상업 용도만 허용하고, 공공기관·교육기관을 포함한 단체는 7일 평가만 할 수 있습니다(약관).'; Source = 'https://kr.bandisoft.com/bandiview/eula/eula.kr.pdf'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'Honeycam'; Label = '꿀캠'; Vendor = '반디소프트'; Pattern = '^(Honeycam|꿀캠)'; Publisher = 'Bandisoft'; Exclude = ''
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '판마다 약관이 다릅니다. 5.0 이후 판의 평가판은 가정의 비상업 용도만 허용하고, 그 전 판의 무료 에디션은 어디서나 쓸 수 있었습니다. 판을 확인하세요.'; Source = 'https://kr.bandisoft.com/honeycam/eula/eula5.kr.pdf'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'Bandicamera'; Label = '반디카메라'; Vendor = '반디소프트'; Pattern = '^(Bandicamera|반디카메라)'; Publisher = 'Bandisoft'; Exclude = ''
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '기관 사용 조건을 공식 문서에서 확인하지 못했습니다.'; Source = 'not found'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'WinRAR'; Label = 'WinRAR'; Vendor = 'win.rar GmbH'; Pattern = '^WinRAR'; Publisher = 'win\.rar|RARLAB|Alexander Roshal'; Exclude = ''
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $true; AV = $false
                           Remark = '40일 체험 뒤에는 구매하거나 지워야 합니다(약관).'; Source = 'https://www.rarlab.com/license.htm'; Checked = '2026-11-28'; Quiet = '/S' }
        [pscustomobject]@{ Key = 'EditPlus'; Label = 'EditPlus'; Vendor = 'ES-Computing'; Pattern = '^EditPlus'; Publisher = 'ES-Computing'; Exclude = ''
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $true; AV = $false
                           Remark = '30일 평가 뒤에는 라이선스를 사야 합니다(제작사 안내).'; Source = 'https://www.editplus.com/download.html'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'Adobe'; Label = '어도비 프로그램'; Vendor = 'Adobe'; Pattern = '^Adobe\s+(?!Acrobat|Genuine|Refresh|AIR|Flash|Creative Cloud$|Digital Editions)'; Publisher = 'Adobe'; Exclude = ''
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'AutoCAD'; Label = 'AutoCAD'; Vendor = 'Autodesk'; Pattern = '^(Autodesk\s+)?AutoCAD'; Publisher = 'Autodesk'; Exclude = ''
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = '3dsMax'; Label = '3ds Max'; Vendor = 'Autodesk'; Pattern = '^(Autodesk\s+)?3ds\s*Max'; Publisher = 'Autodesk'; Exclude = ''
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'SolidWorks'; Label = 'SOLIDWORKS'; Vendor = 'Dassault Systèmes'; Pattern = '^SOLIDWORKS'; Publisher = 'Dassault|SOLIDWORKS'; Exclude = ''
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'CATIA'; Label = 'CATIA'; Vendor = 'Dassault Systèmes'; Pattern = '^CATIA'; Publisher = 'Dassault'; Exclude = ''
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'SketchUp'; Label = 'SketchUp'; Vendor = 'Trimble'; Pattern = '^SketchUp'; Publisher = 'Trimble|SketchUp|Google'; Exclude = ''
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'Rhino'; Label = 'Rhino'; Vendor = 'McNeel'; Pattern = '^Rhino(ceros)?\s*\d'; Publisher = 'McNeel'; Exclude = ''
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'Mastercam'; Label = 'Mastercam'; Vendor = 'CNC Software'; Pattern = '^Mastercam'; Publisher = 'CNC Software|Mastercam'; Exclude = ''
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'Xshell'; Label = 'Xshell'; Vendor = 'NetSarang'; Pattern = '^Xshell'; Publisher = 'NetSarang'; Exclude = ''
                           Company = 'Licensed'; Government = 'Check'; School = 'Free'; Cond = $true; AV = $false
                           Remark = '무료 라이선스는 개인·교육 용도의 비상업 사용만 허용하고, 업무 용도로 쓰는 것은 약관 위반입니다(제작사 안내).'; Source = 'https://www.netsarang.com/en/free-for-home-school/'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'Xftp'; Label = 'Xftp'; Vendor = 'NetSarang'; Pattern = '^Xftp'; Publisher = 'NetSarang'; Exclude = ''
                           Company = 'Licensed'; Government = 'Check'; School = 'Free'; Cond = $true; AV = $false
                           Remark = '무료 라이선스는 개인·교육 용도의 비상업 사용만 허용하고, 업무 용도로 쓰는 것은 약관 위반입니다(제작사 안내).'; Source = 'https://www.netsarang.com/en/free-for-home-school/'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'Xmanager'; Label = 'Xmanager'; Vendor = 'NetSarang'; Pattern = '^Xmanager'; Publisher = 'NetSarang'; Exclude = ''
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'oCam'; Label = '오캠'; Vendor = 'OhSoft'; Pattern = '^(oCam|오캠)'; Publisher = 'OhSoft|ohsoft|오소프트'; Exclude = ''
                           Company = 'Licensed'; Government = 'Check'; School = 'Check'; Cond = $true; AV = $false
                           Remark = '개인의 비상업 용도만 무료이고, 상업 용도는 상용 라이선스를 사야 합니다(제작사 안내).'; Source = 'https://ohsoft.net/eng/ocam/intro.php?cate=1002'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'GOMCam'; Label = '곰캠'; Vendor = '곰앤컴퍼니'; Pattern = '^(곰캠|GOM\s*Cam)'; Publisher = 'GOM|Gretech|그래텍|곰앤컴퍼니'; Exclude = 'Plus|플러스|\+|Biz|Business|비즈니스'
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '교육·공공·기업용으로는 비즈니스판을 따로 팝니다. 무료판을 기관에서 써도 되는지 제작사에 확인하세요.'; Source = 'https://www.gomlab.com/b2b-business-institution'; Checked = '2026-11-28'; Quiet = ''
                           Group = 'GOM'; Traces = (Get-EbGomTraces 'GOMCam') }
        [pscustomobject]@{ Key = 'GOMMix'; Label = '곰믹스'; Vendor = '곰앤컴퍼니'; Pattern = '^(곰믹스|GOM\s*Mix)'; Publisher = 'GOM|Gretech|그래텍|곰앤컴퍼니'; Exclude = 'Plus|플러스|\+|Biz|Business|비즈니스'
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '교육·공공·기업용으로는 비즈니스판을 따로 팝니다. 무료판을 기관에서 써도 되는지 제작사에 확인하세요.'; Source = 'https://www.gomlab.com/b2b-business-institution'; Checked = '2026-11-28'; Quiet = ''
                           Group = 'GOM'; Traces = (Get-EbGomTraces 'GOMMix') }
        [pscustomobject]@{ Key = 'GOMAudio'; Label = '곰오디오'; Vendor = '곰앤컴퍼니'; Pattern = '^(곰오디오|GOM\s*Audio)'; Publisher = 'GOM|Gretech|그래텍|곰앤컴퍼니'; Exclude = 'Plus|플러스|\+|Biz|Business|비즈니스'
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '기관 사용 조건을 공식 문서에서 확인하지 못했습니다.'; Source = 'not found'; Checked = ''; Quiet = ''
                           Group = 'GOM'; Traces = (Get-EbGomTraces 'GOMAudio') }
        [pscustomobject]@{ Key = 'GOMPic'; Label = '곰픽'; Vendor = '곰앤컴퍼니'; Pattern = '^(곰픽|GOM\s*Pic)'; Publisher = 'GOM|Gretech|그래텍|곰앤컴퍼니'; Exclude = 'Plus|플러스|\+|Biz|Business|비즈니스'
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '교육·공공·기업용으로는 비즈니스판을 따로 팝니다. 무료판을 기관에서 써도 되는지 제작사에 확인하세요.'; Source = 'https://www.gomlab.com/b2b-business-institution'; Checked = '2026-11-28'; Quiet = ''
                           Group = 'GOM'; Traces = (Get-EbGomTraces 'GOMPic') }
        [pscustomobject]@{ Key = 'GOMSoundCut'; Label = '곰사운드컷'; Vendor = '곰앤컴퍼니'; Pattern = '^(곰사운드컷|GOM\s*Sound\s*Cut)'; Publisher = 'GOM|Gretech|그래텍|곰앤컴퍼니'; Exclude = 'Plus|플러스|\+|Biz|Business|비즈니스'
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '교육·공공·기업용으로는 비즈니스판을 따로 팝니다. 무료판을 기관에서 써도 되는지 제작사에 확인하세요.'; Source = 'https://www.gomlab.com/b2b-business-institution'; Checked = '2026-11-28'; Quiet = ''
                           Group = 'GOM'; Traces = (Get-EbGomTraces 'GOMSoundCut') }
        [pscustomobject]@{ Key = 'GOMVoice'; Label = '곰보이스'; Vendor = '곰앤컴퍼니'; Pattern = '^(곰보이스|GOM\s*Voice)'; Publisher = 'GOM|Gretech|그래텍|곰앤컴퍼니'; Exclude = 'Plus|플러스|\+|Biz|Business|비즈니스'
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '교육·공공·기업용으로는 비즈니스판을 따로 팝니다. 무료판을 기관에서 써도 되는지 제작사에 확인하세요.'; Source = 'https://www.gomlab.com/b2b-business-institution'; Checked = '2026-11-28'; Quiet = ''
                           Group = 'GOM'; Traces = (Get-EbGomTraces 'GOMVoice') }
        [pscustomobject]@{ Key = 'GOMEasyBox'; Label = '곰이지박스'; Vendor = '곰앤컴퍼니'; Pattern = '^(곰이지박스|GOM\s*Easy\s*Box)'; Publisher = 'GOM|Gretech|그래텍|곰앤컴퍼니'; Exclude = 'Plus|플러스|\+|Biz|Business|비즈니스'
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '교육·공공·기업용으로는 비즈니스판을 따로 팝니다. 무료판을 기관에서 써도 되는지 제작사에 확인하세요.'; Source = 'https://www.gomlab.com/b2b-business-institution'; Checked = '2026-11-28'; Quiet = ''
                           Group = 'GOM'; Traces = (Get-EbGomTraces 'GOMEasyBox') }
        [pscustomobject]@{ Key = 'Clipdown'; Label = '클립다운'; Vendor = 'JS Future'; Pattern = '^CLIPDOWN'; Publisher = '^JS Future'; Exclude = ''
                           Company = 'Ad'; Government = 'Ad'; School = 'Ad'; Cond = $false; AV = $false
                           Remark = '곰 프로그램을 설치할 때 기본으로 함께 깔리는 제휴 광고 프로그램입니다.'; Source = 'sandbox'; Checked = ''; Quiet = ''
                           Group = 'Ad'; Default = $true; Strict = $true; NoEntry = $false; Traces = (Get-EbAdTraces 'Clipdown') }
        [pscustomobject]@{ Key = 'iGuard'; Label = '아이가드'; Vendor = 'Adon Corp.'; Pattern = '^iGuard\b'; Publisher = '^Adon'; Exclude = ''
                           Company = 'Ad'; Government = 'Ad'; School = 'Ad'; Cond = $false; AV = $false
                           Remark = '곰 프로그램을 설치할 때 기본으로 함께 깔리는 제휴 광고 프로그램입니다.'; Source = 'sandbox'; Checked = ''; Quiet = ''
                           Group = 'Ad'; Default = $true; Strict = $true; NoEntry = $false; Traces = (Get-EbAdTraces 'iGuard') }
        [pscustomobject]@{ Key = 'RateCheck'; Label = '환율계산기'; Vendor = 'RateCheck System'; Pattern = '^(RateCheck|환율\s*계산기)$'; Publisher = '^RateCheck System'; Exclude = ''
                           Company = 'Ad'; Government = 'Ad'; School = 'Ad'; Cond = $false; AV = $false
                           Remark = '곰 프로그램을 설치할 때 기본으로 함께 깔리는 제휴 광고 프로그램입니다.'; Source = 'sandbox'; Checked = ''; Quiet = ''
                           Group = 'Ad'; Default = $true; Strict = $true; NoEntry = $false; Traces = (Get-EbAdTraces 'RateCheck') }
        [pscustomobject]@{ Key = 'WindowsOptimizer'; Label = 'Windows Optimizer'; Vendor = 'JCG'; Pattern = '^Windows\s*Optimizer$'; Publisher = '^JCG$'; Exclude = ''
                           Company = 'Ad'; Government = 'Ad'; School = 'Ad'; Cond = $false; AV = $false
                           Remark = '곰 프로그램을 설치할 때 기본으로 함께 깔리는 제휴 광고 프로그램입니다.'; Source = 'sandbox'; Checked = ''; Quiet = ''
                           Group = 'Ad'; Default = $true; Strict = $true; NoEntry = $false; Traces = (Get-EbAdTraces 'WindowsOptimizer') }
        [pscustomobject]@{ Key = 'DeskCalory'; Label = 'DeskCalory'; Vendor = 'SINGLEREP Corp'; Pattern = '^DeskCalory$'; Publisher = '^SINGLEREP'; Exclude = ''
                           Company = 'Ad'; Government = 'Ad'; School = 'Ad'; Cond = $false; AV = $false
                           Remark = '곰 프로그램을 설치할 때 기본으로 함께 깔리는 제휴 광고 프로그램입니다.'; Source = 'sandbox'; Checked = ''; Quiet = ''
                           Group = 'Ad'; Default = $true; Strict = $true; NoEntry = $false; Traces = (Get-EbAdTraces 'DeskCalory') }
        [pscustomobject]@{ Key = 'TabService'; Label = 'TabService'; Vendor = ''; Pattern = '^TabService$'; Publisher = ''; Exclude = ''
                           Company = 'Ad'; Government = 'Ad'; School = 'Ad'; Cond = $false; AV = $false
                           Remark = '곰플레이어 설치 파일에 들어 있는 광고 프로그램입니다. 제거 항목이 없어 설치된 프로그램 목록에 보이지 않습니다.'; Source = 'sandbox'; Checked = ''; Quiet = ''
                           Group = 'Ad'; Default = $true; Strict = $true; NoEntry = $true; Traces = (Get-EbAdTraces 'TabService') }
        [pscustomobject]@{ Key = 'ShopLinks'; Label = '쇼핑몰 광고 바로가기'; Vendor = ''; Pattern = '^ShopLinks$'; Publisher = ''; Exclude = ''
                           Company = 'Ad'; Government = 'Ad'; School = 'Ad'; Cond = $false; AV = $false
                           Remark = '곰플레이어 설치 때 기본으로 만들어지는 쿠팡·SSG 등 광고 주소 바로가기와 즐겨찾기입니다. Edge 즐겨찾기 모음에 들어간 링크는 직접 지우세요.'; Source = 'sandbox'; Checked = ''; Quiet = ''
                           Group = 'Ad'; Default = $true; Strict = $true; NoEntry = $true; Traces = (Get-EbAdTraces 'ShopLinks') }
        [pscustomobject]@{ Key = 'DaemonLite'; Label = 'DAEMON Tools Lite'; Vendor = 'Disc Soft'; Pattern = '^DAEMON\s+Tools\s+Lite'; Publisher = 'Disc Soft|DAEMON'; Exclude = ''
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '"기업과 개발자용" 상용 라이선스를 따로 팝니다. 무료 라이선스를 업무에 써도 되는지 확인하세요.'; Source = 'https://www.daemon-tools.cc/products/dtLite'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'OracleJava'; Label = 'Oracle Java 8 (2019년 4월 이후 판), JDK 11'; Vendor = 'Oracle'; Pattern = '^Java(\(TM\))?\s+((SE\s+Development\s+Kit\s+)?8\s+Update\s+(21[1-9]|2[2-9]\d|[3-9]\d\d)\b|SE\s+Development\s+Kit\s+11\.)'; Publisher = 'Oracle'; Exclude = ''
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $true; AV = $false
                           Remark = 'Java 8의 2019년 4월(8u211) 이후 판과 Oracle JDK 11의 모든 판은 개인 용도와 개발·시험 용도만 무료이고, 업무에 쓰는 것은 개인 용도가 아니어서 유료 구독이 필요합니다(제작사 FAQ). 업무 프로그램이 Java를 쓰면 먼저 무료 OpenJDK(예: Eclipse Temurin)로 바꾸세요.'; Source = 'https://www.oracle.com/java/technologies/javase/jdk-faqs.html'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'Malwarebytes'; Label = 'Malwarebytes'; Vendor = 'Malwarebytes'; Pattern = '^Malwarebytes'; Publisher = 'Malwarebytes'; Exclude = 'Endpoint|Nebula|ThreatDown|Business|Server'
                           Company = 'Licensed'; Government = 'Check'; School = 'Check'; Cond = $true; AV = $true
                           Remark = '약관 2(a)항: 개인의 비상업 용도로만 쓸 수 있고, 업무에 쓰는 기기에는 쓸 수 없습니다.'; Source = 'https://www.malwarebytes.com/legal/eula'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'DockerDesktop'; Label = 'Docker Desktop'; Vendor = 'Docker'; Pattern = '^Docker\s+Desktop'; Publisher = 'Docker'; Exclude = ''
                           Company = 'Check'; Government = 'Licensed'; School = 'Free'; Cond = $true; AV = $false
                           Remark = '직원 250명 미만이고 연 매출 1천만 달러 미만인 작은 회사, 개인, 교육 용도는 무료입니다. 그보다 큰 회사의 업무 용도와 정부기관은 유료 구독이 필요합니다(제작사 안내).'; Source = 'https://docs.docker.com/subscription/desktop-license/'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'VSCommunity'; Label = 'Visual Studio Community'; Vendor = 'Microsoft'; Pattern = '^(Microsoft\s+)?Visual\s+Studio\s+Community'; Publisher = 'Microsoft'; Exclude = ''
                           Company = 'Check'; Government = 'Check'; School = 'Free'; Cond = $false; AV = $false
                           Remark = 'PC가 250대를 넘거나 연 매출이 100만 달러를 넘는 기관은 수업, 학술 연구, 오픈 소스에만 쓸 수 있고, 그보다 작은 기관은 5명까지 쓸 수 있습니다(제작사 안내).'; Source = 'https://visualstudio.microsoft.com/vs/community/'; Checked = '2026-11-28'; Quiet = '' }
        # Not in Installed apps: found as a folder under VirtualBox's ExtensionPacks (Get-EbExtPackItems); shown, never removed.
        [pscustomobject]@{ Key = 'VBoxExtPack'; Label = 'VirtualBox 확장 팩'; Vendor = 'Oracle'; Pattern = '^Oracle\s+(VM\s+)?VirtualBox\s+Extension\s+Pack'; Publisher = 'Oracle'; Exclude = ''
                           Company = 'Licensed'; Government = 'Licensed'; School = 'Licensed'; Cond = $true; AV = $false
                           Remark = '확장 팩의 무료 사용은 개인 용도와 교사·학생의 수업 중 사용뿐이고, 회사·정부기관·교육기관을 운영하는 데 쓰는 것은 약관(PUEL 2조)에서 빠져 유료 라이선스가 필요합니다. 학교 PC에 설치해 두는 것도 기관 사용으로 보고 라이선스를 확인하세요. VirtualBox 본체는 GPL이라 그대로 써도 됩니다. 이 도구로는 지우지 않으니, VirtualBox 관리자의 [파일] > [도구] > [확장 팩 관리자]에서 제거하거나 관리자 명령 창에서 VBoxManage extpack uninstall "Oracle VirtualBox Extension Pack"을 실행하세요.'; Source = 'https://www.virtualbox.org/wiki/VirtualBox_PUEL'; Checked = '2026-11-28'; Quiet = '' }
        [pscustomobject]@{ Key = 'PolarisOffice'; Label = '폴라리스 오피스'; Vendor = '폴라리스오피스'; Pattern = '^(Polaris\s*Office|폴라리스\s*오피스)'; Publisher = 'Polaris|Infraware|인프라웨어|폴라리스'; Exclude = 'Viewer|뷰어|Business|비즈니스|기업'
                           Company = 'Check'; Government = 'Check'; School = 'Check'; Cond = $false; AV = $false
                           Remark = '제작사 사용권 약관(PC 버전, 2019.12.01)에는 무료판을 회사·기관에서 써도 되는지에 대한 조항이 없습니다. 판매사의 예전 답변(2017)은 업무용이면 비즈니스용을 따로 사라고 권합니다. 기관에서 쓰려면 제작사에 확인하거나 비즈니스용을 쓰세요.'; Source = 'https://www.polarisoffice.com/ko/eula'; Checked = '2026-11-29'; Quiet = '' }
        [pscustomobject]@{ Key = 'MSOffice'; Label = 'Microsoft Office'; Vendor = 'Microsoft'; Pattern = '^Microsoft\s+(Office\s+(Home|Professional|Standard|LTSC|Personal|Small\s+Business|Ultimate|Enterprise|365)|365(\s+Apps)?(\s|$))'; Publisher = 'Microsoft'; Exclude = 'Click-to-Run|Proofing|MUI|Shared|Language|Viewer|Runtime|Interop|Extensibility|Licensing|Access database engine|Web Components|OSM'
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'HancomOffice'; Label = '한컴오피스'; Vendor = '한글과컴퓨터'; Pattern = '^(한컴\s*오피스|Hancom\s*Office|한글\s*20\d\d)'; Publisher = 'Hancom|한글과컴퓨터|한컴'; Exclude = '뷰어|Viewer|업데이트|Update|입력기|공통|Common|PDF|타자'
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'MATLAB'; Label = 'MATLAB'; Vendor = 'MathWorks'; Pattern = '^MATLAB'; Publisher = 'MathWorks'; Exclude = 'Runtime'
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'Ansys'; Label = 'Ansys'; Vendor = 'Ansys'; Pattern = '^ANSYS'; Publisher = 'ANSYS'; Exclude = 'License Manager|Viewer'
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'AutodeskDesign'; Label = 'Autodesk 설계 프로그램'; Vendor = 'Autodesk'; Pattern = '^(Autodesk\s+)?(Inventor|Revit|Maya|Civil\s*3D|Navisworks)\b'; Publisher = 'Autodesk'; Exclude = 'Content|Librar|Language|Interoperability|Add-?in|Material|Viewer|Freedom|Catalog|Update|Hotfix|Server|Electrical|Read'
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'SiemensCad'; Label = 'Siemens NX·Solid Edge'; Vendor = 'Siemens'; Pattern = '^(Siemens\s+)?(NX\s*\d|Solid\s*Edge)'; Publisher = 'Siemens'; Exclude = 'Viewer|Translator'
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'CorelDRAW'; Label = 'CorelDRAW'; Vendor = 'Corel'; Pattern = '^CorelDRAW'; Publisher = 'Corel|Alludo'; Exclude = ''
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
        [pscustomobject]@{ Key = 'Midas'; Label = 'MIDAS'; Vendor = '마이다스아이티'; Pattern = '^midas\s'; Publisher = 'MIDAS'; Exclude = ''
                           Company = 'Paid'; Government = 'Paid'; School = 'Paid'; Cond = $false; AV = $false
                           Remark = ''; Source = 'vendor'; Checked = ''; Quiet = '' }
    )
}

# An optional field of a catalog row ('' or $false when the row does not have it; rows are strict objects).
function Get-EbX {
    param($Row, [string]$Name, $Default = '')
    if ($null -eq $Row -or -not $Row.PSObject.Properties[$Name]) { return $Default }
    return $Row.$Name
}

# Traces of the GOM programs and of the ad programs their installers add (sandbox rounds
# 2026-12-16, plan 2026-12-16-gom-family). Removed only after the program's own uninstaller
# finished, or for a program without an uninstall entry (TabService, ShopLinks) when it is picked.
# Dirs: PF: PF86: PD: CF86: (Common Files x86) or U: (each user's profile). Keys: LM: (HKLM) or
# U: (each loaded user). Tasks, Services, Run: anchored patterns on the name. Documents and Videos
# folders are the user's own files and are never listed.
function Get-EbGomTraces {
    param([string]$Key)
    $t = @{
        'GOMPlayer'   = @{ Dirs = @('PF86:GOM\GOMPlayer', 'PF:GOM\GOMPlayer', 'PD:GRETECH\GOMPLAYER', 'U:AppData\Roaming\GRETECH\GOMPlayer')
                           Keys = @('LM:SOFTWARE\WOW6432Node\GRETECH\GOMPlayer', 'LM:SOFTWARE\WOW6432Node\GRETECH\FirstBuild\GOMPlayer', 'LM:SOFTWARE\GRETECH\GOMPlayer', 'U:Software\GRETECH\GOMPlayer') }
        'GOMAudio'    = @{ Dirs = @('PF86:GOM\GOMAudio', 'PF:GOM\GOMAudio', 'PD:GRETECH\GomAudio', 'U:AppData\Roaming\GRETECH\GOMAudio')
                           Keys = @('LM:SOFTWARE\WOW6432Node\GRETECH\GOMAudio', 'LM:SOFTWARE\GRETECH\GOMAudio', 'U:Software\GRETECH\GOMAudio') }
        'GOMCam'      = @{ Dirs = @('PF:GOM\GOMCam2024', 'PF86:GOM\GOMCam'); Keys = @() }
        'GOMMix'      = @{ Dirs = @('PF:GOM\GOMMix10', 'PF86:GOM\GOMMix'); Keys = @() }
        'GOMPic'      = @{ Dirs = @('PF:GOM\GOMPic2024'); Keys = @() }
        'GOMSoundCut' = @{ Dirs = @('PF86:GOM\GOMSoundCut2024'); Keys = @() }
        'GOMVoice'    = @{ Dirs = @('PF86:GOM\GOMVoice2024'); Keys = @() }
        'GOMEasyBox'  = @{ Dirs = @('PF:GOM\GOMEasyBox'); Keys = @() }
    }
    $r = $t[$Key]
    foreach ($n in @('Tasks', 'Services', 'Run', 'SysFiles')) { $r[$n] = @() }
    $r.Urls = $false
    return $r
}

# GOM's vendor folders and keys, shared by every GOM program (paid editions too): removed only when
# no GOM program is left; folders and keys only when empty, except the shared DLL folder.
function Get-EbGomShared {
    @{ EmptyDirs = @('PF:GOM', 'PF86:GOM', 'PD:GRETECH', 'U:AppData\Roaming\GRETECH', 'PD:Microsoft\Windows\Start Menu\Programs\GOM')
       Dirs = @('CF86:GOM & Company')
       EmptyKeys = @('LM:SOFTWARE\WOW6432Node\GRETECH\FirstBuild', 'LM:SOFTWARE\WOW6432Node\GRETECH', 'LM:SOFTWARE\GRETECH', 'LM:SOFTWARE\GOM', 'U:Software\GRETECH', 'U:Software\GOM') }
}

# Icons GOM installers drop in System32 and SysWOW64 for their shopping links.
$script:EbShopIcons = @('coupang.ico', 'logo_coupang.ico', 'SSG.ico', 'aliexpress.ico', 'GMarket.ico', '11st_new.ico', '11st_shock.ico')
# Ad redirectors the shopping links go through.
$script:EbShopHosts = '^(ad\.planbplus\.co\.kr|click\.dotmap\.co\.kr)$'

function Get-EbAdTraces {
    param([string]$Key)
    $t = @{
        'Clipdown'         = @{ Dirs = @('PF86:clipdown', 'PF:clipdown'); Services = @('^ClipdownService$'); Tasks = @('^ClipDownScheduler_')
                                Keys = @('U:Software\JS Future', 'U:Software\jshelp_DLL_GUID') }
        'iGuard'           = @{ Dirs = @('U:AppData\Roaming\iGuard'); Tasks = @('^iGuard Update Task'); Keys = @('U:Software\iGuard') }
        'RateCheck'        = @{ Dirs = @('PD:RateCheckApp'); Tasks = @('^RateCheck(Module|Updater)$'); Keys = @('U:Software\RateCheck') }
        'WindowsOptimizer' = @{ Dirs = @('U:AppData\Local\WindowsOptimizer'); Run = @('^WindowsOptimizer$'); Keys = @('U:Software\WindowsOptimizer') }
        'DeskCalory'       = @{ Dirs = @('U:AppData\Roaming\DeskCalory'); Tasks = @('^DeskCalory Service$') }
        'TabService'       = @{ Dirs = @('PF86:TabService', 'PF:TabService'); Tasks = @('^TabServiceScheduler$'); Keys = @('U:Software\TabService', 'U:Software\TabServiceDel', 'U:Software\tabservice_DLL_GUID') }
        'ShopLinks'        = @{ SysFiles = $script:EbShopIcons; Urls = $true }
    }
    $r = $t[$Key]
    foreach ($n in @('Dirs', 'Tasks', 'Services', 'Run', 'Keys', 'SysFiles')) { if (-not $r.ContainsKey($n)) { $r[$n] = @() } }
    if (-not $r.ContainsKey('Urls')) { $r.Urls = $false }
    return $r
}

# A shopping link: an internet shortcut that goes to a known ad redirector AND shows one of the
# icons GOM's installer dropped. Its file name is never used (a user may have their own 쿠팡 link).
function Test-EbShopUrl {
    param([string]$Url, [string]$IconFile)
    if ([string]::IsNullOrWhiteSpace($Url) -or [string]::IsNullOrWhiteSpace($IconFile)) { return $false }
    $u = $null
    if (-not [Uri]::TryCreate($Url.Trim(), [UriKind]::Absolute, [ref]$u)) { return $false }
    if ($u.Host -notmatch $script:EbShopHosts) { return $false }
    $leaf = [IO.Path]::GetFileName($IconFile.Trim().Trim('"'))
    return [bool]@($script:EbShopIcons | Where-Object { $_ -ieq $leaf }).Count
}

# URL= and IconFile= of an .url file's text.
function Read-EbUrlFile {
    param([string]$Text)
    $url = ''; $icon = ''
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line -match '^\s*URL\s*=\s*(.+)$' -and -not $url) { $url = $Matches[1].Trim() }
        elseif ($line -match '^\s*IconFile\s*=\s*(.+)$' -and -not $icon) { $icon = $Matches[1].Trim() }
    }
    return [pscustomobject]@{ Url = $url; IconFile = $icon }
}

# A trace name (task, service, startup value) matches its pattern. Test-only: with EGG_TEST_SCOPE
# the name must start with the scope and the pattern applies to the rest, so a test can create
# "EggTestTabServiceScheduler" without touching a real "TabServiceScheduler".
function Test-EbTraceName {
    param([string]$Name, [string]$Pattern)
    if ([string]::IsNullOrEmpty($Name) -or [string]::IsNullOrEmpty($Pattern)) { return $false }
    $scope = $env:EGG_TEST_SCOPE
    if (-not [string]::IsNullOrEmpty($scope)) {
        if (-not $Name.StartsWith($scope, [StringComparison]::OrdinalIgnoreCase)) { return $false }
        $Name = $Name.Substring($scope.Length)
    }
    return ($Name -match $Pattern)
}

# Split a trace token ('PF86:GOM\GOMPlayer') into its base and relative path.
function Split-EbTrace {
    param([string]$Token)
    $m = [regex]::Match($Token, '^(PF86|PF|PD|CF86|U|LM):(.+)$')
    if (-not $m.Success) { return $null }
    $rel = $m.Groups[2].Value
    # Never climb out of the base.
    if ($rel -match '(^|\\)\.\.(\\|$)' -or $rel -match '^\\' -or $rel -match ':') { return $null }
    return [pscustomobject]@{ Base = $m.Groups[1].Value; Rel = $rel }
}

# Use of a reviewed program for an audience (Company | Government | School).
function Get-EbExtraUse {
    param($Extra, [string]$Audience)
    switch ($Audience) { 'Company' { return $Extra.Company } 'Government' { return $Extra.Government } default { return $Extra.School } }
}

# English text for the window's English mode (owner, 2026-11-28): remarks follow the source's own wording.
# Key -> Label, Vendor, Remark (programs to review); Label, Purpose, Note (recommended); Label (ESTsoft products).
function Get-EbEnglish {
    @{
        'GOMPlayer' = @{ Label = 'GOM Player'; Vendor = 'GOM & Company'; Remark = 'Companies, educational and public institutions must buy GOM Player+ Business (maker''s business page).' }
        'PotPlayer' = @{ Label = 'PotPlayer'; Vendor = 'Kakao'; Remark = '' }
        'V3Lite' = @{ Label = 'V3 Lite'; Vendor = 'AhnLab'; Remark = 'The licence allows only personal, non-commercial use and no installation on an organisation''s computers (V3 for organisations is paid).' }
        'Avast' = @{ Label = 'Avast Free Antivirus'; Vendor = 'Gen Digital'; Remark = 'The maker''s licence (section 2.1.2) grants the free edition only for personal, household and non-commercial use, not to companies, government bodies, non-profits or educational institutions. Often installed as a bundled offer.' }
        'AVG' = @{ Label = 'AVG AntiVirus Free'; Vendor = 'Gen Digital'; Remark = 'The maker''s licence (section 2.1.2) grants the free edition only for personal, household and non-commercial use, not to companies, government bodies, non-profits or educational institutions. Often installed as a bundled offer.' }
        'Kaspersky' = @{ Label = 'Kaspersky Free'; Vendor = 'Kaspersky'; Remark = 'The free edition''s licence was not found; the maker''s other free products allow only personal, non-commercial use. Check the terms shown at installation.' }
        'McAfee' = @{ Label = 'McAfee'; Vendor = 'McAfee'; Remark = 'A trial is often installed together with other programs as a bundled offer.' }
        'McAfeeWebAdvisor' = @{ Label = 'McAfee WebAdvisor'; Vendor = 'McAfee'; Remark = 'A browser add-on often installed as a bundled offer. Remove it if it is not needed.' }
        'Norton' = @{ Label = 'Norton'; Vendor = 'Gen Digital'; Remark = 'Often installed as a trial.' }
        'CCleaner' = @{ Label = 'CCleaner Free'; Vendor = 'Gen Digital'; Remark = 'The maker''s licence (section 2.1.2) grants the free edition only for personal, household and non-commercial use, not to companies, government bodies, non-profits or educational institutions.' }
        'IObit' = @{ Label = 'IObit programs'; Vendor = 'IObit'; Remark = 'PC tune-up programs often installed as a bundled offer. Remove them if they are not needed.' }
        'Opera' = @{ Label = 'Opera browser'; Vendor = 'Opera'; Remark = 'Often installed as a bundled offer. Remove it if it is not used.' }
        'IrfanView' = @{ Label = 'IrfanView'; Vendor = 'Irfan Skiljan'; Remark = 'Free for home use and for educational institutions (schools, universities, museums, libraries); companies must register (buy) it (maker''s page).' }
        'XnView' = @{ Label = 'XnView'; Vendor = 'XnSoft'; Remark = 'Free for private and educational use (non-profit organisations included); companies must buy a licence (maker''s page).' }
        'FastStoneViewer' = @{ Label = 'FastStone Image Viewer'; Vendor = 'FastStone'; Remark = 'Free for personal and educational use only; companies must buy a commercial licence (maker''s page).' }
        'PicPick' = @{ Label = 'PicPick'; Vendor = 'NGWIN'; Remark = 'Free for personal, non-commercial use only; business and commercial use need a licence (maker''s FAQ).' }
        'TeamViewer' = @{ Label = 'TeamViewer'; Vendor = 'TeamViewer'; Remark = 'The free edition is for personal use only; any use at work or within an organisation counts as commercial use (maker''s licence).' }
        'AnyDesk' = @{ Label = 'AnyDesk'; Vendor = 'AnyDesk'; Remark = 'The free edition allows only personal, non-commercial use; a school supporting its own devices also counts as commercial use (maker''s page).' }
        'Bandicam' = @{ Label = 'Bandicam'; Vendor = 'Bandicam Company'; Remark = 'Work use at companies, schools and government offices needs a business or education licence (maker''s page).' }
        'BandiView' = @{ Label = 'BandiView'; Vendor = 'Bandisoft'; Remark = 'The evaluation version allows only non-commercial home use; organisations, public and educational institutions included, may evaluate it for 7 days only (licence).' }
        'Honeycam' = @{ Label = 'Honeycam'; Vendor = 'Bandisoft'; Remark = 'Terms differ by version: from 5.0 the evaluation version allows only non-commercial home use, while the free edition of earlier versions could be used anywhere. Check the version.' }
        'Bandicamera' = @{ Label = 'Bandicamera'; Vendor = 'Bandisoft'; Remark = 'Its terms for organisations were not found in an official document.' }
        'WinRAR' = @{ Label = 'WinRAR'; Vendor = 'win.rar GmbH'; Remark = 'After the 40-day trial it must be bought or removed (licence).' }
        'EditPlus' = @{ Label = 'EditPlus'; Vendor = 'ES-Computing'; Remark = 'After the 30-day evaluation a licence must be bought (maker''s page).' }
        'Adobe' = @{ Label = 'Adobe programs'; Vendor = 'Adobe'; Remark = '' }
        'AutoCAD' = @{ Label = 'AutoCAD'; Vendor = 'Autodesk'; Remark = '' }
        '3dsMax' = @{ Label = '3ds Max'; Vendor = 'Autodesk'; Remark = '' }
        'SolidWorks' = @{ Label = 'SOLIDWORKS'; Vendor = 'Dassault Systèmes'; Remark = '' }
        'CATIA' = @{ Label = 'CATIA'; Vendor = 'Dassault Systèmes'; Remark = '' }
        'SketchUp' = @{ Label = 'SketchUp'; Vendor = 'Trimble'; Remark = '' }
        'Rhino' = @{ Label = 'Rhino'; Vendor = 'McNeel'; Remark = '' }
        'Mastercam' = @{ Label = 'Mastercam'; Vendor = 'CNC Software'; Remark = '' }
        'Xshell' = @{ Label = 'Xshell'; Vendor = 'NetSarang'; Remark = 'The free licence is for personal and educational, non-commercial use only; any business use is against its terms (maker''s page).' }
        'Xftp' = @{ Label = 'Xftp'; Vendor = 'NetSarang'; Remark = 'The free licence is for personal and educational, non-commercial use only; any business use is against its terms (maker''s page).' }
        'Xmanager' = @{ Label = 'Xmanager'; Vendor = 'NetSarang'; Remark = '' }
        'oCam' = @{ Label = 'oCam'; Vendor = 'OhSoft'; Remark = 'Free for non-commercial personal use only; commercial use needs a commercial licence (maker''s page).' }
        'GOMCam' = @{ Label = 'GOM Cam'; Vendor = 'GOM & Company'; Remark = 'The maker sells separate Business editions for education, public bodies and companies. Ask the maker whether the free edition may be used at an organisation.' }
        'GOMMix' = @{ Label = 'GOM Mix'; Vendor = 'GOM & Company'; Remark = 'The maker sells separate Business editions for education, public bodies and companies. Ask the maker whether the free edition may be used at an organisation.' }
        'GOMAudio' = @{ Label = 'GOM Audio'; Vendor = 'GOM & Company'; Remark = 'Its terms for organisations were not found in an official document.' }
        'GOMPic' = @{ Label = 'GOM Pic'; Vendor = 'GOM & Company'; Remark = 'The maker sells separate Business editions for education, public bodies and companies. Ask the maker whether the free edition may be used at an organisation.' }
        'GOMSoundCut' = @{ Label = 'GOM Sound Cut'; Vendor = 'GOM & Company'; Remark = 'The maker sells separate Business editions for education, public bodies and companies. Ask the maker whether the free edition may be used at an organisation.' }
        'GOMVoice' = @{ Label = 'GOM Voice'; Vendor = 'GOM & Company'; Remark = 'The maker sells separate Business editions for education, public bodies and companies. Ask the maker whether the free edition may be used at an organisation.' }
        'GOMEasyBox' = @{ Label = 'GOM EasyBox'; Vendor = 'GOM & Company'; Remark = 'The maker sells separate Business editions for education, public bodies and companies. Ask the maker whether the free edition may be used at an organisation.' }
        'Clipdown' = @{ Label = 'CLIPDOWN'; Vendor = 'JS Future'; Remark = 'An ad program that GOM installers add by default.' }
        'iGuard' = @{ Label = 'iGuard'; Vendor = 'Adon Corp.'; Remark = 'An ad program that GOM installers add by default.' }
        'RateCheck' = @{ Label = 'RateCheck (exchange rates)'; Vendor = 'RateCheck System'; Remark = 'An ad program that GOM installers add by default.' }
        'WindowsOptimizer' = @{ Label = 'Windows Optimizer'; Vendor = 'JCG'; Remark = 'An ad program that GOM installers add by default.' }
        'DeskCalory' = @{ Label = 'DeskCalory'; Vendor = 'SINGLEREP Corp'; Remark = 'An ad program that GOM installers add by default.' }
        'TabService' = @{ Label = 'TabService'; Vendor = ''; Remark = 'An ad program inside the GOM Player installer. It has no uninstall entry, so Installed apps does not show it.' }
        'ShopLinks' = @{ Label = 'Shopping ad links'; Vendor = ''; Remark = 'Coupang, SSG and other ad links and favorites that GOM Player setup makes by default. Delete the link in Edge''s favorites bar yourself.' }
        'DaemonLite' = @{ Label = 'DAEMON Tools Lite'; Vendor = 'Disc Soft'; Remark = 'A separate Commercial License is sold "for business institutions and developers". Check whether the free licence may be used for work.' }
        'OracleJava' = @{ Label = 'Oracle Java 8 (April 2019 and later updates), JDK 11'; Vendor = 'Oracle'; Remark = 'Java 8 updates from April 2019 (8u211) and every Oracle JDK 11 release are free only for personal use and for development and testing; using Java on a desktop as part of any business operations is not personal use and needs a paid subscription (maker''s FAQ). If a work program needs Java, move it to a free OpenJDK build (for example Eclipse Temurin) first.' }
        'Malwarebytes' = @{ Label = 'Malwarebytes'; Vendor = 'Malwarebytes'; Remark = 'Section 2(a): only for personal, non-commercial purposes, and not on any device used in a business or for business purposes.' }
        'DockerDesktop' = @{ Label = 'Docker Desktop'; Vendor = 'Docker'; Remark = 'Free for small businesses (fewer than 250 employees and less than USD 10 million annual revenue), personal use and education; professional use in larger organisations and government entities need a paid subscription (maker''s page).' }
        'VSCommunity' = @{ Label = 'Visual Studio Community'; Vendor = 'Microsoft'; Remark = 'Organisations with more than 250 PCs or more than USD 1 million annual revenue may use it only for classroom learning, academic research and open source; smaller organisations may have up to five users (maker''s page).' }
        'VBoxExtPack' = @{ Label = 'VirtualBox Extension Pack'; Vendor = 'Oracle'; Remark = 'The Extension Pack is free only for personal use and for teachers and students as part of an academic curriculum; use to operate a business, organisation, governmental organisation or educational institution is excluded (PUEL section 2) and needs a paid licence. Treat a copy installed on a school PC as institutional use and check its licence. VirtualBox itself is GPL and may stay. The tool does not remove it: use File > Tools > Extension Pack Manager in VirtualBox Manager, or run VBoxManage extpack uninstall "Oracle VirtualBox Extension Pack" as administrator.' }
        'PolarisOffice' = @{ Label = 'Polaris Office'; Vendor = 'Polaris Office'; Remark = 'The maker''s licence for the PC version (2019-12-01) says nothing on whether the free edition may be used at companies or institutions. A reseller''s older answer (2017) advises buying the business edition for work use. Ask the maker, or use the business edition, before using it at an organisation.' }
        'MSOffice' = @{ Label = 'Microsoft Office'; Vendor = 'Microsoft'; Remark = '' }
        'HancomOffice' = @{ Label = 'Hancom Office'; Vendor = 'Hancom'; Remark = '' }
        'MATLAB' = @{ Label = 'MATLAB'; Vendor = 'MathWorks'; Remark = '' }
        'Ansys' = @{ Label = 'Ansys'; Vendor = 'Ansys'; Remark = '' }
        'AutodeskDesign' = @{ Label = 'Autodesk design programs'; Vendor = 'Autodesk'; Remark = '' }
        'SiemensCad' = @{ Label = 'Siemens NX, Solid Edge'; Vendor = 'Siemens'; Remark = '' }
        'CorelDRAW' = @{ Label = 'CorelDRAW'; Vendor = 'Corel'; Remark = '' }
        'Midas' = @{ Label = 'MIDAS'; Vendor = 'MIDAS IT'; Remark = '' }
        'A:Bandizip' = @{ Label = 'Bandizip'; Purpose = 'Archives'; Note = '' }
        'A:SevenZip' = @{ Label = '7-Zip'; Purpose = 'Archives'; Note = 'Unsigned: downloaded only from its official address.' }
        'A:Honeyview' = @{ Label = 'Honeyview'; Purpose = 'Photo viewer'; Note = 'Development has ended; it is no longer updated.' }
        'A:AIMP' = @{ Label = 'AIMP'; Purpose = 'Music player'; Note = '' }
        'A:Edge' = @{ Label = 'Microsoft Edge'; Purpose = 'PDF viewer'; Note = 'Part of Windows; nothing is downloaded.' }
        'A:PDFCraft' = @{ Label = 'PDFCraft'; Purpose = 'PDF editing'; Note = 'Alpha version. The installer is large (about 460 MB). Unsigned: downloaded only from its official address. Installs for the current user only.' }
        'A:NAPS2' = @{ Label = 'NAPS2'; Purpose = 'PDF scanning and page order'; Note = '' }
        'A:Greenshot' = @{ Label = 'Greenshot'; Purpose = 'Screen capture'; Note = 'When setup ends, Greenshot and a donation web page may open.' }
        'A:SnipGuide' = @{ Label = 'Windows Snipping Tool'; Purpose = 'Screen capture (built into Windows)'; Note = 'Part of Windows. Double-click to open the how-to guide (PDF, in Korean).' }
        'A:ShareX' = @{ Label = 'ShareX'; Purpose = 'Screen capture'; Note = '' }
        'A:PaintNET' = @{ Label = 'Paint.NET'; Purpose = 'Image editing'; Note = 'Free for everyone, companies and institutions included (maker''s page).' }
        'A:ImageGlass' = @{ Label = 'ImageGlass'; Purpose = 'Photo viewer'; Note = 'Open source (GPL), free for everyone. Installs for the current user only.' }
        'P:ALPDFChat' = @{ Label = 'ALPDF Chat' }
        'P:ALPDFSummary' = @{ Label = 'ALPDF Summary' }
        'P:ALPDF' = @{ Label = 'ALPDF' }
        'P:ALZip' = @{ Label = 'ALZip' }
        'P:ALSee' = @{ Label = 'ALSee' }
        'P:ALCapture' = @{ Label = 'ALCapture' }
        'P:ALSong' = @{ Label = 'ALSong' }
        'P:ALDrive' = @{ Label = 'ALDrive' }
        'P:ALKeeper' = @{ Label = 'ALKeeper' }
        'P:ALQuickView' = @{ Label = 'ALQuickView' }
        'P:Picnic' = @{ Label = 'Picnic' }
        'P:ALClip' = @{ Label = 'ALClip' }
        'P:ALPen' = @{ Label = 'ALPen' }
        'P:ALTab' = @{ Label = 'ALTab' }
        'P:ALMind' = @{ Label = 'ALMind' }
        'P:ALFTP' = @{ Label = 'ALFTP' }
        'P:ALToolsUpdate' = @{ Label = 'ALTools Update' }
        'P:ALManager' = @{ Label = 'ALManager' }
        'P:ALTools' = @{ Label = 'ALTools' }
        'P:ALToolsShared' = @{ Label = 'ALTools shared components' }
    }
}

# One field of a row in a language: Korean from the catalog row, English from Get-EbEnglish.
function Get-EbText {
    param($Row, [string]$Field, [string]$Lang, [string]$Prefix = '')
    if ($Lang -ne 'en') { return [string]$Row.$Field }
    if ($null -eq $script:EbEn) { $script:EbEn = Get-EbEnglish }
    $e = $script:EbEn[$Prefix + $Row.Key]
    if ($e -and $e.ContainsKey($Field)) { return [string]$e[$Field] }
    return [string]$Row.$Field
}

# Language of messages: 'ko' (default) or 'en' (the window's English mode passes -Lang en).
$script:EbLang = 'ko'
$script:EbEn = $null
function T { param([string]$Ko, [string]$En) if ($script:EbLang -eq 'en') { return $En } return $Ko }

# The 안내 text for an audience, from the use value and the program's remark.
function Get-EbAdvice {
    param($Extra, [string]$Audience, [string]$Lang = $script:EbLang)
    $use = Get-EbExtraUse $Extra $Audience
    if ($Lang -eq 'en') {
        $who = switch ($Audience) { 'Company' { 'A company' } 'Government' { 'A public institution' } default { 'A school' } }
        $at = switch ($Audience) { 'Company' { 'a company' } 'Government' { 'a public institution' } default { 'a school' } }
        $r = Get-EbText $Extra 'Remark' 'en'
        $text = switch ($use) {
            'Licensed' { $(if ($Extra.Cond) { 'If this is the free edition used without a licence, removal is recommended. ' } else { 'Removal is recommended. ' }) + $who + ' may not use it without a licence. ' + $r }
            'Paid'     { 'A paid program. Check that the organisation holds a proper licence. ' + $r }
            'Free'     { 'Free to use at ' + $at + ' as well. ' + $r }
            'Ad'       { 'An ad program: removal is recommended. ' + $r }
            default    { 'Check whether ' + $at + ' may use it. ' + $r }
        }
        return $text.Trim()
    }
    $where = switch ($Audience) { 'Company' { '회사' } 'Government' { '공공기관' } default { '학교' } }
    $r = [string]$Extra.Remark
    $text = switch ($use) {
        'Licensed' { $(if ($Extra.Cond) { '라이선스 없이 쓰는 무료판이라면 삭제를 권장합니다. ' } else { '삭제를 권장합니다. ' }) + $where + '에서는 라이선스 없이 쓸 수 없습니다. ' + $r }
        'Paid'     { '유료 프로그램입니다. 기관이 정식 라이선스를 갖고 있는지 확인하세요. ' + $r }
        'Free'     { $where + '에서도 무료로 쓸 수 있습니다. ' + $r }
        'Ad'       { '광고 프로그램입니다. 삭제를 권장합니다. ' + $r }
        default    { $where + '에서 쓸 수 있는지 확인이 필요합니다. ' + $r }
    }
    return $text.Trim()
}


function Resolve-EbExtra {
    param([string]$DisplayName, [string]$Publisher)
    foreach ($x in Get-EbExtras) {
        if (Get-EbX $x 'NoEntry' $false) { continue }
        if ($x.Exclude -and $DisplayName -match $x.Exclude) { continue }
        if ($DisplayName -notmatch $x.Pattern) { continue }
        # An ad program is checked by default: its name alone is not enough (R9.2).
        if (Get-EbX $x 'Strict' $false) {
            if (-not [string]::IsNullOrWhiteSpace($Publisher) -and $Publisher -match $x.Publisher) { return $x.Key }
            continue
        }
        if ([string]::IsNullOrWhiteSpace($Publisher) -or $Publisher -match $x.Publisher) { return $x.Key }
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
                           Page = 'https://www.naps2.com/'; Source = 'GithubTag'; Repo = 'cyanfish/naps2'; Asset = 'naps2-{0}-win-x64.exe'
                           Signer = 'NAPS2 Software'; Args = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-'; Installed = '^NAPS2'; SizeMB = 54; Note = '' }
        [pscustomobject]@{ Key = 'Greenshot'; For = 'ALCapture'; Purpose = '화면 캡처';      Label = 'Greenshot'; Use = 'Free'
                           Page = 'https://getgreenshot.org/'; Source = 'GithubTag'; Repo = 'greenshot/greenshot'; Asset = 'Greenshot-INSTALLER-{0}-RELEASE.exe'
                           Signer = 'Thomas Braun'; Args = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /ALLUSERS'; Installed = '^Greenshot'; SizeMB = 4
                           Note = '설치가 끝나면 Greenshot과 후원 안내 웹 페이지가 열릴 수 있습니다.' }
        [pscustomobject]@{ Key = 'SnipGuide'; For = 'ALCapture'; Purpose = '화면 캡처(Windows 기본)'; Label = 'Windows 캡처 도구'; Use = 'Free'
                           Page = 'https://github.com/rubidus-api/eggcleaner/releases/latest/download/windows-capture-guide-ko.pdf'; Source = 'Guide'; Url = ''
                           Signer = ''; Args = ''; Installed = '^$'; SizeMB = 0
                           Note = 'Windows에 들어 있습니다. 두 번 누르면 쓰는 법(PDF)을 엽니다.' }
        [pscustomobject]@{ Key = 'ShareX';    For = 'ALCapture'; Purpose = '화면 캡처';      Label = 'ShareX';   Use = 'Free'
                           Page = 'https://getsharex.com/'; Source = 'GithubTag'; Repo = 'ShareX/ShareX'; Asset = 'ShareX-{0}-setup-x64.exe'
                           Signer = 'Ember Swan'; Args = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /NORUN /SP-'; Installed = '^ShareX'; SizeMB = 170; Note = '' }
        # Recommended on their own (owner, 2026-11-28): For is empty, the window groups them as 그 밖의 추천.
        [pscustomobject]@{ Key = 'PaintNET';  For = '';          Purpose = '그림 편집';      Label = 'Paint.NET'; Use = 'Free'
                           Page = 'https://www.getpaint.net/'; Source = 'GithubTag'; Repo = 'paintdotnet/release'; Asset = 'paint.net.{0}.install.x64.zip'
                           Inner = '^paint\.net\..*install.*\.exe$'; Hosts = 'github.com'
                           Signer = 'dotPDN LLC'; Args = '/auto DESKTOPSHORTCUT=0'; Installed = '^paint\.net'; SizeMB = 90
                           Note = '회사·기관을 포함해 누구나 무료입니다(제작사 안내).' }
        [pscustomobject]@{ Key = 'ImageGlass'; For = '';         Purpose = '사진 보기';      Label = 'ImageGlass'; Use = 'Free'
                           Page = 'https://imageglass.org/'; Source = 'GithubTag'; Repo = 'd2phap/ImageGlass'; Asset = 'ImageGlass_{0}_win-x64.msi'; Hosts = 'github.com'
                           Signer = ''; Args = 'msi'; Installed = '^ImageGlass'; SizeMB = 34
                           Note = '오픈 소스(GPL)로 누구나 무료입니다. 현재 사용자에게만 설치됩니다.' }
    )
}

# Compare two version strings by their numbers ('5.40.2731' vs 'v5.40'): 1 if A is newer,
# 0 if equal, -1 if older, $null when either holds no number.
function Compare-EbVersion {
    param([string]$A, [string]$B)
    $ma = [regex]::Match([string]$A, '\d+(\.\d+)*'); $mb = [regex]::Match([string]$B, '\d+(\.\d+)*')
    if (-not $ma.Success -or -not $mb.Success) { return $null }
    $pa = @($ma.Value.Split('.') | ForEach-Object { [long]$_ }); $pb = @($mb.Value.Split('.') | ForEach-Object { [long]$_ })
    for ($i = 0; $i -lt [Math]::Max($pa.Count, $pb.Count); $i++) {
        $x = if ($i -lt $pa.Count) { $pa[$i] } else { 0 }
        $y = if ($i -lt $pb.Count) { $pb[$i] } else { 0 }
        if ($x -gt $y) { return 1 }
        if ($x -lt $y) { return -1 }
    }
    return 0
}

# The version inside an installer's file name ('PDFCraft_0.1.0_x64-setup.exe' -> '0.1.0').
function Get-EbVersionFromName {
    param([string]$Name)
    $m = [regex]::Match([string]$Name, '\d+(\.\d+)+')
    if ($m.Success) { return $m.Value }
    return ''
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

# ---------- the log as a report (R8) ----------

# eggcleaner-yyMMdd-HHmmss-NNN.log: NNN is the last part of the IPv4 address, 000 without one.
function Get-EbLogName {
    param([datetime]$When, [string]$Ip)
    $n = 0
    if ($Ip -match '^\d{1,3}\.\d{1,3}\.\d{1,3}\.(\d{1,3})$') { $n = [int]$Matches[1] }
    return ('eggcleaner-{0}-{1:000}.log' -f $When.ToString('yyMMdd-HHmmss', [Globalization.CultureInfo]::InvariantCulture), $n)
}

# The IPv4 address this PC is known by: the adapter with the default gateway (lowest metric), else
# the first usable one. Each entry has IPAddress, DefaultIPGateway and IPConnectionMetric.
function Select-EbPrimaryIp {
    param($Configs)
    $best = ''; $bestMetric = [long]::MaxValue; $first = ''
    foreach ($c in @($Configs)) {
        if ($null -eq $c) { continue }
        $v4 = @($c.IPAddress | Where-Object { $_ -match '^\d+\.\d+\.\d+\.\d+$' -and $_ -notmatch '^(0\.|127\.|169\.254\.)' })
        if ($v4.Count -eq 0) { continue }
        if (-not $first) { $first = [string]$v4[0] }
        if (@($c.DefaultIPGateway | Where-Object { $_ -match '^\d+\.\d+\.\d+\.\d+$' }).Count -eq 0) { continue }
        $m = [long]0; if ($null -ne $c.IPConnectionMetric) { $m = [long]$c.IPConnectionMetric }
        if ($m -lt $bestMetric) { $best = [string]$v4[0]; $bestMetric = $m }
    }
    if ($best) { return $best }
    return $first
}

function Format-EbSize {
    param($Bytes)
    if ($null -eq $Bytes -or [double]$Bytes -le 0) { return (T '알 수 없음' 'unknown') }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    if ([double]$Bytes -ge 1GB) { return ([Math]::Round([double]$Bytes / 1GB, 1).ToString($inv) + ' GB') }
    return ([Math]::Round([double]$Bytes / 1MB).ToString($inv) + ' MB')
}

# Video memory. qwMemorySize (64-bit, from the driver's key) first; AdapterRAM is a 32-bit number
# that cannot tell a 4 GB card from a larger one.
function Format-EbVram {
    param($QwMemory, $AdapterRam)
    if ($null -ne $QwMemory -and [double]$QwMemory -gt 0) { return (Format-EbSize $QwMemory) }
    if ($null -ne $AdapterRam -and [double]$AdapterRam -ge 4293918720) { return (T '4 GB 이상' '4 GB or more') }
    return (Format-EbSize $AdapterRam)
}

# What became of one program the search found.
function Get-EbOutcome {
    param([bool]$Picked, [bool]$Present, [string]$Status, [bool]$ScanOnly = $false)
    if ($ScanOnly) { return (T '점검만 함' 'scanned only') }
    if (-not $Present) { return (T '제거됨' 'removed') }
    if (-not $Picked) { return (T '고르지 않음(그대로 둠)' 'not picked (kept)') }
    switch ($Status) {
        ''         { return (T '처리하지 않음' 'not handled') }
        'Launched' { return (T '제거 창을 열었음(사용자가 마침)' 'its uninstall window was opened (the user finishes it)') }
    }
    return ((T '제거하지 못함' 'not removed') + (' [{0}]' -f $Status))
}

# The installed-program list: what Settings > Installed apps would show, each once, sorted.
function Select-EbInstalledList {
    param($Entries)
    @($Entries | Where-Object { $_ -and $_.Name -and -not $_.Hidden } |
        ForEach-Object { '{0} | {1} | {2}' -f (([string]$_.Name) -replace '\s+', ' ').Trim(), $(if ($_.Version) { $_.Version } else { '-' }),
                                               $(if ($_.Publisher) { (([string]$_.Publisher) -replace '\s+', ' ').Trim() } else { '-' }) } |
        Sort-Object -Unique)
}

# What one search step found: "none", or the count and the first names.
function Format-EbFind {
    param([string[]]$Names)
    $all = @($Names | Where-Object { $_ })
    if ($all.Count -eq 0) { return (T '없음' 'none') }
    $u = @($all | Select-Object -Unique)
    $t = (T '{0}개 찾음: {1}' '{0} found: {1}') -f $all.Count, (@($u | Select-Object -First 6) -join ', ')
    if ($u.Count -gt 6) { $t += (T ' 외 {0}' ' and {0} more') -f ($u.Count - 6) }
    return $t
}

# One line for every product the search knows: found (with the installed names) or not. Programs
# that are found but belong to no known product follow.
function Get-EbFindLines {
    param($Programs)
    $progs = @($Programs | Where-Object { $_ })
    $known = @()
    foreach ($x in @(Get-EbCatalog | Where-Object { $_.Key -ne 'ALToolsShared' })) { $known += [pscustomobject]@{ Key = $x.Key; Extra = $false; Label = (Get-EbText $x 'Label' $script:EbLang 'P:') } }
    foreach ($x in @(Get-EbExtras)) { $known += [pscustomobject]@{ Key = $x.Key; Extra = $true; Label = (Get-EbText $x 'Label' $script:EbLang) } }
    foreach ($k in $known) {
        $hit = @($progs | Where-Object { $_.Product -eq $k.Key -and (($_.Class -eq 'Extra') -eq $k.Extra) -and $_.Class -ne 'Protected' -and $_.Class -ne 'Suspect' })
        if ($hit.Count -eq 0) { (T '  [없음] {0}' '  [none] {0}') -f $k.Label }
        else { (T '  [찾음] {0}: {1}' '  [FOUND] {0}: {1}') -f $k.Label, (@($hit | ForEach-Object { Get-EbNameVersion $_.Name $_.Version }) -join ', ') }
    }
    $keys = @($known | ForEach-Object { [string]$_.Extra + $_.Key })
    foreach ($g in @(@('Protected', (T '알약 등 이스트시큐리티 제품' 'ESTsecurity products such as ALYac')), @('Unlisted', (T '그 밖의 이스트소프트 제품' 'other ESTsoft products')),
                     @('Suspect', (T '이름이 AL·알로 시작하는 프로그램' 'programs whose name starts with AL')))) {
        $hit = @($progs | Where-Object { $_.Class -eq $g[0] -and ($_.Class -ne 'Unlisted' -or $keys -notcontains ('False' + $_.Product)) })
        if ($hit.Count -eq 0) { (T '  [없음] {0}' '  [none] {0}') -f $g[1] }
        else { (T '  [찾음] {0}: {1}' '  [FOUND] {0}: {1}') -f $g[1], (@($hit | ForEach-Object { Get-EbNameVersion $_.Name $_.Version }) -join ', ') }
    }
}

# "Name version", without repeating a version the name already holds.
function Get-EbNameVersion {
    param([string]$Name, [string]$Version)
    if (-not $Version -or $Name -match ('(^|[^\d.])' + [regex]::Escape($Version) + '($|[^\d.])')) { return $Name }
    return ($Name + ' ' + $Version)
}

# The recorded lines ("B|...", "F|...", "R|...", "A|...", "S|...") as one object per run, in order.
# Lines before the first B belong to no run and are kept as a run without a time.
function ConvertTo-EbRuns {
    param([string[]]$Rec)
    $runs = New-Object System.Collections.ArrayList
    foreach ($x in @($Rec)) {
        if ([string]$x -notmatch '^([BFRAS])\|(.*)$') { continue }
        $k = $Matches[1]; $v = $Matches[2]
        if ($k -eq 'B') { [void]$runs.Add(@{ B = $v; F = @(); R = @(); A = @(); S = @() }); continue }
        if ($runs.Count -eq 0) { [void]$runs.Add(@{ B = '-'; F = @(); R = @(); A = @(); S = @() }) }
        $runs[$runs.Count - 1][$k] += $v
    }
    foreach ($r in $runs) { [pscustomobject]$r }
}

# One part of every run under a heading with its number and time; $None when there is none.
function Join-EbRuns {
    param($Runs, [string]$Part, [string]$Word, [string]$None)
    $n = 0; $out = @()
    foreach ($r in @($Runs)) {
        if ($null -eq $r) { continue }
        $n++
        $out += '{0} {1} ({2}):' -f $Word, $n, $r.B
        if (@($r.$Part).Count) { $out += @($r.$Part) } else { $out += (T '  (기록 없음: 도중에 끝남)' '  (no record: it ended early)') }
    }
    if ($n -eq 0 -and $None) { $out += $None }
    return $out
}
