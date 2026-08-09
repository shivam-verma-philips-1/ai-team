param(
    [Parameter(Mandatory = $true)]
    [string]$PlanFile,

    [Parameter(Mandatory = $true)]
    [string]$Base,

    [Parameter(Mandatory = $true)]
    [string]$Head,

    [int]$TaskNumber = 0,

    [string]$RequirementsReference
)

$ErrorActionPreference = "Stop"

function Invoke-GitOutput {
    param([Parameter(Mandatory)][string[]]$Arguments)

    $output = @(& git @Arguments 2>&1)
    if ($LASTEXITCODE -ne 0) {
        throw "Git command failed (exit $LASTEXITCODE): $($output -join ' ')"
    }
    return $output
}

# Never accept HEAD~1 as Base: it silently drops all but the last commit of a multi-commit task.
if ($Base -match '~\d*$' -or $Base -eq 'HEAD~1') {
    throw "Base '$Base' looks like a relative HEAD~N reference. Pass the recorded commit SHA instead — HEAD~1 drops earlier commits in a multi-commit task."
}

$initScript = Join-Path $PSScriptRoot "Initialize-PlanWorkspace.ps1"
$workspace = & $initScript -PlanFile $PlanFile | Select-Object -Last 1

$shortBase = $Base.Substring(0, [Math]::Min(7, $Base.Length))
$shortHead = $Head.Substring(0, [Math]::Min(7, $Head.Length))
$packagePath = Join-Path $workspace "review-$shortBase-$shortHead.diff.md"

$log = Invoke-GitOutput -Arguments @('log', '--oneline', "$Base..$Head")
$stat = Invoke-GitOutput -Arguments @('diff', '--stat', "$Base..$Head")
$diff = Invoke-GitOutput -Arguments @('diff', '-U10', "$Base..$Head")

$planLines = Get-Content -LiteralPath $PlanFile
$planExcerpt = $planLines -join "`n"
if ($TaskNumber -gt 0) {
    $taskStart = -1
    for ($i = 0; $i -lt $planLines.Count; $i++) {
        if ($planLines[$i] -match "^###\s+Task\s+$TaskNumber\s*:") { $taskStart = $i; break }
    }
    if ($taskStart -lt 0) { throw "Task $TaskNumber header not found in $PlanFile" }
    $taskEnd = $planLines.Count - 1
    for ($i = $taskStart + 1; $i -lt $planLines.Count; $i++) {
        if ($planLines[$i] -match '^###\s+Task\s+\d+\s*:' -or $planLines[$i] -match '^##\s+') { $taskEnd = $i - 1; break }
    }
    $planExcerpt = $planLines[$taskStart..$taskEnd] -join "`n"
}
$requirements = if ([string]::IsNullOrWhiteSpace($RequirementsReference)) {
    if ($TaskNumber -gt 0) { "Task $TaskNumber in $PlanFile" } else { "Plan $PlanFile" }
} else {
    $RequirementsReference
}

$content = @()
$content += "# Review package: $Base..$Head"
$content += ""
$content += "## Description"
$content += "Implementation for $requirements"
$content += ""
$content += "## Requirements reference"
$content += "Plan: $PlanFile"
$content += "Reference: $requirements"
$content += ""
$content += "## Plan excerpt"
$content += '```markdown'
$content += $planExcerpt
$content += '```'
$content += ""
$content += "## Commit log"
$content += '```'
$content += $log
$content += '```'
$content += ""
$content += "## Diff stat"
$content += '```'
$content += $stat
$content += '```'
$content += ""
$content += "## Full diff"
$content += '```diff'
$content += $diff
$content += '```'

$content -join "`n" | Set-Content -LiteralPath $packagePath -Encoding UTF8

Write-Host "Review package written: $packagePath"
Write-Output $packagePath
