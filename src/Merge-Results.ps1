<#
.SYNOPSIS
  Fill the "삭제 완료" column of the inventory from egg_cleaner logs.

.DESCRIPTION
  Inventory: CSV or tab-separated text with the columns
  연번, 소프트웨어명, 버전, 설치 위치(PC), 삭제 완료 (Excel: "CSV UTF-8").
  A row becomes TRUE when the newest egg_cleaner run on that PC (its -Label)
  no longer finds the product; FALSE when it still does. Rows of PCs without
  a run keep their value. The result is written beside the input.
#>
param(
    [Parameter(Mandatory = $true)] [string]$Inventory,
    [string]$LogDir = '',
    [string]$OutFile = ''
)
. (Join-Path $PSScriptRoot 'EggCleaner.Core.ps1')

if ([string]::IsNullOrWhiteSpace($LogDir)) { $LogDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'logs' }
if ([string]::IsNullOrWhiteSpace($OutFile)) {
    $OutFile = [System.IO.Path]::ChangeExtension($Inventory, $null).TrimEnd('.') + '_결과.csv'
}

$first = Get-Content -LiteralPath $Inventory -Encoding UTF8 -TotalCount 1
$delim = ','
if ($first -match "`t") { $delim = "`t" }
$rows = @(Import-Csv -LiteralPath $Inventory -Delimiter $delim -Encoding UTF8)

$results = @()
foreach ($f in Get-ChildItem -LiteralPath $LogDir -Filter *.csv -ErrorAction SilentlyContinue) {
    $results += @(Import-Csv -LiteralPath $f.FullName -Encoding UTF8)
}

$colName = '소프트웨어명'; $colLoc = '설치 위치(PC)'; $colDone = '삭제 완료'
$changed = 0; $unknown = 0
foreach ($r in $rows) {
    $done = Get-EbInventoryDone ([string]$r.$colName) ([string]$r.$colLoc) $results
    if ($null -eq $done) { $unknown++; continue }
    $v = 'FALSE'; if ($done) { $v = 'TRUE' }
    if ($r.$colDone -ne $v) { $changed++ }
    $r.$colDone = $v
}
$rows | Export-Csv -LiteralPath $OutFile -NoTypeInformation -Encoding UTF8
Write-Host ("{0}행 갱신, {1}행은 해당 PC 기록이 없어 그대로 둠 -> {2}" -f $changed, $unknown, $OutFile)
