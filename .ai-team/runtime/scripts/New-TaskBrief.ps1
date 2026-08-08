param(
    [Parameter(Mandatory = $true)]
    [string]$PlanFile,

    [Parameter(Mandatory = $true)]
    [int]$TaskNumber
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $PlanFile)) {
    throw "Plan file not found: $PlanFile"
}

$initScript = Join-Path $PSScriptRoot "Initialize-PlanWorkspace.ps1"
$workspace = & $initScript -PlanFile $PlanFile | Select-Object -Last 1

$lines = Get-Content -LiteralPath $PlanFile
$startPattern = "^###\s+Task\s+$TaskNumber\s*:"
$startIndex = -1
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match $startPattern) { $startIndex = $i; break }
}

if ($startIndex -lt 0) {
    throw "Task $TaskNumber header ('### Task ${TaskNumber}:') not found in $PlanFile"
}

$endIndex = $lines.Count - 1
for ($i = $startIndex + 1; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match "^###\s+Task\s+\d+\s*:" -or $lines[$i] -match "^##\s+") {
        $endIndex = $i - 1
        break
    }
}

$globalStart = -1
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^##\s+Global constraints\s*$') { $globalStart = $i; break }
}
if ($globalStart -lt 0) {
    throw "Plan is missing the required '## Global constraints' section: $PlanFile"
}
$globalEnd = $lines.Count - 1
for ($i = $globalStart + 1; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^##\s+' -and $lines[$i] -notmatch '^###') {
        $globalEnd = $i - 1
        break
    }
}
$planHeader = $lines[0..($globalStart - 1)] -join "`n"
$globalConstraints = $lines[$globalStart..$globalEnd] -join "`n"
$taskText = $lines[$startIndex..$endIndex] -join "`n"
$briefContent = @(
    '# Plan context (required for every task)',
    '',
    $planHeader,
    '',
    $globalConstraints,
    '',
    $taskText
) -join "`n"
$briefPath = Join-Path $workspace "task-$TaskNumber-brief.md"
$briefContent | Set-Content -LiteralPath $briefPath -Encoding UTF8

Write-Host "Task brief written: $briefPath"
Write-Output $briefPath
