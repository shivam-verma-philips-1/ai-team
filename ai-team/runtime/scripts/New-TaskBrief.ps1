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

$taskText = $lines[$startIndex..$endIndex] -join "`n"
$briefPath = Join-Path $workspace "task-$TaskNumber-brief.md"
$taskText | Set-Content -LiteralPath $briefPath -Encoding UTF8

Write-Host "Task brief written: $briefPath"
Write-Output $briefPath
