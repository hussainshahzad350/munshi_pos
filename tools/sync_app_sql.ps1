$ErrorActionPreference = 'Stop'
$taskRoot = Split-Path $PSScriptRoot -Parent
$sourceSql = Join-Path $taskRoot 'packages/pos_data/sql'
$assetSql = Join-Path $taskRoot 'apps/munshi_windows/assets/sql'
New-Item -ItemType Directory -Force $assetSql | Out-Null
Get-ChildItem -LiteralPath $sourceSql -Filter '*.sql' -File | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $assetSql $_.Name)
}
