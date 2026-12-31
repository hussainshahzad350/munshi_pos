param([string[]]$Only = @())
$ErrorActionPreference = 'Stop'
$matchedCheckNames = @()
$taskRoot = Split-Path $PSScriptRoot -Parent
$dartExecutable = if ($env:MUNSHI_DART) { $env:MUNSHI_DART } else { 'C:\src\flutter\bin\cache\dart-sdk\bin\dart.exe' }
$evidenceDirectory = Join-Path $taskRoot 'Munshi_Codex_Handoff/evidence'
function Invoke-RecordedCheck {
    param([string]$Name, [string]$Directory, [string]$Executable, [string[]]$Arguments)
    if ($Only.Count -gt 0 -and $Name -notin $Only) { return }
    $script:matchedCheckNames += $Name
    Push-Location $Directory
    try {
        $logPath = Join-Path $evidenceDirectory "$Name.txt"
        "Command: $Executable $($Arguments -join ' ')`nWorking directory: $Directory`nCategory: implementation tests/checks`n" | Set-Content $logPath
        & $Executable @Arguments 2>&1 | Tee-Object -FilePath $logPath -Append
        $actualExit = $LASTEXITCODE
        "Exit code: $actualExit" | Add-Content $logPath
        if ($actualExit -ne 0) { throw "$Name failed with exit code $actualExit" }
    } finally { Pop-Location }
}
Invoke-RecordedCheck -Name 'm0_domain' -Directory "$taskRoot/packages/pos_core" -Executable $dartExecutable -Arguments @('test/exact_test.dart')
Invoke-RecordedCheck -Name 'm2_supplier_opening_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/supplier_opening_crash_test.dart')
Invoke-RecordedCheck -Name 'm2_purchase_sources_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/purchase_sources_crash_test.dart')
Invoke-RecordedCheck -Name 'm2_purchase_sources' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/purchase_sources_test.dart')
Invoke-RecordedCheck -Name 'm2_supplier_opening' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/supplier_opening_test.dart')
Invoke-RecordedCheck -Name 'm2_supplier_creation' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/supplier_creation_test.dart')
Invoke-RecordedCheck -Name 'm2_supplier_creation_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/supplier_creation_crash_test.dart')
Invoke-RecordedCheck -Name 'm2_suppliers' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/suppliers_test.dart')
Invoke-RecordedCheck -Name 'm2_stock_loss' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/stock_loss_test.dart')
Invoke-RecordedCheck -Name 'm2_stock_loss_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/stock_loss_crash_test.dart')
Invoke-RecordedCheck -Name 'm2_stock_opening' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/stock_opening_test.dart')
Invoke-RecordedCheck -Name 'm2_stock_opening_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/stock_opening_crash_test.dart')
Invoke-RecordedCheck -Name 'm2_stock_review' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/stock_review_test.dart')
Invoke-RecordedCheck -Name 'm2_price_domain' -Directory "$taskRoot/packages/pos_core" -Executable $dartExecutable -Arguments @('test/saved_price_test.dart')
Invoke-RecordedCheck -Name 'm2_saved_prices' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/saved_prices_test.dart')
Invoke-RecordedCheck -Name 'm2_price_upgrade' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/saved_price_upgrade_test.dart')
Invoke-RecordedCheck -Name 'm2_price_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/saved_price_crash_test.dart')
Invoke-RecordedCheck -Name 'm2_template_domain' -Directory "$taskRoot/packages/pos_core" -Executable $dartExecutable -Arguments @('test/product_templates_test.dart')
Invoke-RecordedCheck -Name 'm2_template_database' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/product_templates_test.dart')
Invoke-RecordedCheck -Name 'm2_catalogue' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/catalogue_test.dart')
Invoke-RecordedCheck -Name 'm2_catalogue_metadata' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/catalogue_metadata_test.dart')
Invoke-RecordedCheck -Name 'm2_catalogue_upgrade' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/catalogue_upgrade_test.dart')
Invoke-RecordedCheck -Name 'm2_catalogue_metadata_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/catalogue_metadata_crash_test.dart')
Invoke-RecordedCheck -Name 'm2_product_creation' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/product_creation_test.dart')
Invoke-RecordedCheck -Name 'm2_product_creation_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/product_creation_crash_test.dart')
Invoke-RecordedCheck -Name 'm0_financial' -Directory "$taskRoot/packages/pos_core" -Executable $dartExecutable -Arguments @('test/financial_test.dart')
Invoke-RecordedCheck -Name 'm0_core_analyze' -Directory "$taskRoot/packages/pos_core" -Executable $dartExecutable -Arguments @('analyze')
Invoke-RecordedCheck -Name 'm0_database' -Directory $taskRoot -Executable 'python' -Arguments @('-m','unittest','discover','-s','packages/pos_data/test','-v')
Invoke-RecordedCheck -Name 'm0_drift' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/opening_test.dart')
Invoke-RecordedCheck -Name 'm0_positive_stock' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/positive_stock_test.dart')
Invoke-RecordedCheck -Name 'm0_returns' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/returns_test.dart')
Invoke-RecordedCheck -Name 'm0_cash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/cash_test.dart')
Invoke-RecordedCheck -Name 'm0_shop_day' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/shop_day_test.dart')
Invoke-RecordedCheck -Name 'm0_money_ops' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/money_ops_test.dart')
Invoke-RecordedCheck -Name 'm0_exchange' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/exchange_test.dart')
Invoke-RecordedCheck -Name 'm0_correction' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/correction_test.dart')
Invoke-RecordedCheck -Name 'm0_correction_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/correction_crash_test.dart')
Invoke-RecordedCheck -Name 'm0_waiver' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/waiver_test.dart')
Invoke-RecordedCheck -Name 'm0_waiver_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/waiver_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_recovery' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/recovery_test.dart')
Invoke-RecordedCheck -Name 'm1_recovery_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/recovery_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_application_database' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/application_database_test.dart')
Invoke-RecordedCheck -Name 'm1_repair' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/repair_test.dart')
Invoke-RecordedCheck -Name 'm1_repair_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/repair_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_schema_upgrade' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/schema_upgrade_test.dart')
Invoke-RecordedCheck -Name 'm1_authentication' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/authentication_test.dart')
Invoke-RecordedCheck -Name 'm1_schema_upgrade_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/schema_upgrade_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_authentication_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/authentication_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_admin_recovery' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/admin_recovery_test.dart')
Invoke-RecordedCheck -Name 'm1_recovery_code_restore' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/recovery_code_restore_test.dart')
Invoke-RecordedCheck -Name 'm1_admin_recovery_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/admin_recovery_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_shop_setup' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/shop_setup_test.dart')
Invoke-RecordedCheck -Name 'm1_shop_upgrade' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/shop_upgrade_test.dart')
Invoke-RecordedCheck -Name 'm1_shop_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/shop_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_account_setup' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/account_setup_test.dart')
Invoke-RecordedCheck -Name 'm1_user_management' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/user_management_test.dart')
Invoke-RecordedCheck -Name 'm1_local_backups' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/local_backups_test.dart')
Invoke-RecordedCheck -Name 'm1_backup_schedule' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/backup_schedule_test.dart')
Invoke-RecordedCheck -Name 'm1_external_backups' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/external_backups_test.dart')
Invoke-RecordedCheck -Name 'm1_retention_preview' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/retention_preview_test.dart')
Invoke-RecordedCheck -Name 'm1_retention_cleanup' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/retention_cleanup_test.dart')
Invoke-RecordedCheck -Name 'm1_retention_cleanup_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/retention_cleanup_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_cleanup_cutover' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/cleanup_cutover_test.dart')
Invoke-RecordedCheck -Name 'm1_retirement_restore' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/retirement_restore_test.dart')
Invoke-RecordedCheck -Name 'm1_protected_restore' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/protected_restore_test.dart')
Invoke-RecordedCheck -Name 'm1_protected_restore_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/protected_restore_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_appearance' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/appearance_test.dart')
Invoke-RecordedCheck -Name 'm1_external_backup_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/external_backup_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_backup_schedule_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/backup_schedule_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_local_backup_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/local_backup_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_account_upgrade' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/account_upgrade_test.dart')
Invoke-RecordedCheck -Name 'm1_account_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/account_crash_test.dart')
Invoke-RecordedCheck -Name 'm1_account_upgrade_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/shop_crash_test.dart','account')
Invoke-RecordedCheck -Name 'm0_exchange_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/exchange_crash_test.dart')
Invoke-RecordedCheck -Name 'm0_cash_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/cash_crash_test.dart')
Invoke-RecordedCheck -Name 'm0_returns_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/returns_crash_test.dart')
Invoke-RecordedCheck -Name 'm0_crash' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('run','test/crash_test.dart')
Invoke-RecordedCheck -Name 'm0_data_analyze' -Directory "$taskRoot/packages/pos_data" -Executable $dartExecutable -Arguments @('analyze')
Invoke-RecordedCheck -Name 'pos_devices_analyze' -Directory "$taskRoot/packages/pos_devices" -Executable $dartExecutable -Arguments @('analyze')
Invoke-RecordedCheck -Name 'pos_devices_tests' -Directory "$taskRoot/packages/pos_devices" -Executable $dartExecutable -Arguments @('test')
foreach ($requestedCheck in $Only) {
    if ($requestedCheck -notin $matchedCheckNames) { throw "Unknown check name: $requestedCheck" }
}
