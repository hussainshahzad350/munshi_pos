param(
    [string[]]$Only = @('analyze','tests','build'),
    [string]$FlutterExecutable = ''
)
$ErrorActionPreference = 'Stop'
$taskRoot = Split-Path $PSScriptRoot -Parent
function Resolve-FlutterExecutable {
    param([string]$Explicit)
    if ($Explicit) { return $Explicit }
    if ($env:MUNSHI_FLUTTER) { return $env:MUNSHI_FLUTTER }
    if ($env:MUNSHI_DART) {
        $probeDir = Split-Path $env:MUNSHI_DART -Parent
        for ($depth = 0; $depth -lt 4 -and $probeDir; $depth++) {
            foreach ($name in @('flutter.bat', 'flutter')) {
                $candidate = Join-Path $probeDir $name
                if (Test-Path -LiteralPath $candidate) { return $candidate }
            }
            $probeDir = Split-Path $probeDir -Parent
        }
    }
    $onPath = Get-Command flutter -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }
    return 'C:\src\flutter\bin\flutter.bat'
}
$flutterExecutable = Resolve-FlutterExecutable -Explicit $FlutterExecutable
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
