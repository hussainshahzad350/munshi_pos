param([string[]]$Only = @('analyze','tests','build'))
$ErrorActionPreference = 'Stop'
$taskRoot = Split-Path $PSScriptRoot -Parent
$flutterExecutable = 'C:\src\flutter\bin\flutter.bat'
$evidenceDirectory = Join-Path $taskRoot 'Munshi_Codex_Handoff/evidence'
$appDirectory = Join-Path $taskRoot 'apps/munshi_windows'
function Invoke-WindowsCheck {
    param([string]$Name, [string[]]$Arguments)
    if ($Name -notin $Only) { return }
    $logPath = Join-Path $evidenceDirectory "m1_windows_$Name.txt"
    "Command: $flutterExecutable $($Arguments -join ' ')`nWorking directory: $appDirectory`nCategory: application implementation checks`n" | Set-Content $logPath
    Push-Location $appDirectory
    try {
        & $flutterExecutable @Arguments 2>&1 | Tee-Object -FilePath $logPath -Append
        $actualExit = $LASTEXITCODE
        "Exit code: $actualExit" | Add-Content $logPath
        if ($actualExit -ne 0) { throw "Windows $Name failed with exit code $actualExit" }
    } finally { Pop-Location }
}
foreach ($name in $Only) {
    if ($name -notin @('analyze','tests','build')) { throw "Unknown Windows check: $name" }
}
Invoke-WindowsCheck -Name 'analyze' -Arguments @('analyze','--no-pub')
Invoke-WindowsCheck -Name 'tests' -Arguments @('test','--no-pub','--reporter','expanded')
Invoke-WindowsCheck -Name 'build' -Arguments @('build','windows','--debug','--no-pub')
