param(
    [Parameter(Mandatory = $true)]
    [string]$PlanFile,

    [Parameter(Mandatory = $true)]
    [ValidateSet("complete", "fix_round", "parked", "minor_deferred", "blocked")]
    [string]$EntryType,

    [Parameter(Mandatory = $true)]
    [string]$Message,

    [int]$TaskNumber
)

$ErrorActionPreference = "Stop"

$initScript = Join-Path $PSScriptRoot "Initialize-PlanWorkspace.ps1"
$workspace = & $initScript -PlanFile $PlanFile | Select-Object -Last 1
$ledgerPath = Join-Path $workspace "progress.md"

$taskLabel = if ($TaskNumber) { "Task ${TaskNumber}: " } else { "" }

# entry_types contract mirrors execution_discipline.progress_ledger in .ai-team/WORKFLOW.yaml
$line = switch ($EntryType) {
    "complete" { "${taskLabel}complete ($Message)" }
    "fix_round" { "${taskLabel}$Message" }
    "parked" { "${taskLabel}parked — $Message" }
    "minor_deferred" { "${taskLabel}minor (deferred): $Message" }
    "blocked" { "${taskLabel}BLOCKED — $Message" }
}

Add-Content -LiteralPath $ledgerPath -Value $line.Trim() -Encoding UTF8
Write-Host "Ledger updated: $ledgerPath"
Write-Output $ledgerPath
