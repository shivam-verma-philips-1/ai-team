param(
    [Parameter(Mandatory = $true)]
    [string]$PlanFile,

    [Parameter(Mandatory = $true)]
    [string]$Base,

    [Parameter(Mandatory = $true)]
    [string]$Head
)

$ErrorActionPreference = "Stop"

# Never accept HEAD~1 as Base: it silently drops all but the last commit of a multi-commit task.
if ($Base -match '~\d*$' -or $Base -eq 'HEAD~1') {
    throw "Base '$Base' looks like a relative HEAD~N reference. Pass the recorded commit SHA instead — HEAD~1 drops earlier commits in a multi-commit task."
}

$initScript = Join-Path $PSScriptRoot "Initialize-PlanWorkspace.ps1"
$workspace = & $initScript -PlanFile $PlanFile | Select-Object -Last 1

$shortBase = $Base.Substring(0, [Math]::Min(7, $Base.Length))
$shortHead = $Head.Substring(0, [Math]::Min(7, $Head.Length))
$packagePath = Join-Path $workspace "review-$shortBase-$shortHead.diff.md"

$log = git log --oneline "$Base..$Head" 2>&1
$stat = git diff --stat "$Base..$Head" 2>&1
$diff = git diff -U10 "$Base..$Head" 2>&1

$content = @()
$content += "# Review package: $Base..$Head"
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
