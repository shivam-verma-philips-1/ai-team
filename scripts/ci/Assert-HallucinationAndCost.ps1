[CmdletBinding()]
param(
    [string]$RepoRoot = ".",
    [string]$OutputPath = "artifacts/reports/ci/hallucination-cost-report.json"
)

$ErrorActionPreference = "Stop"

function Resolve-AITeamFile {
    param(
        [string]$RepoRoot,
        [string]$Name
    )

    $primary = Join-Path $RepoRoot (Join-Path "ai-team" $Name)
    if (Test-Path -LiteralPath $primary) { return $primary }

    $legacy = Join-Path $RepoRoot $Name
    if (Test-Path -LiteralPath $legacy) { return $legacy }

    return $primary
}

function New-Check {
    param([string]$Id, [string]$Description, [bool]$Passed, [string]$Evidence = "")
    [PSCustomObject]@{ id = $Id; description = $Description; passed = $Passed; evidence = $Evidence }
}

function Read-Text {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return "" }
    Get-Content -LiteralPath $Path -Raw
}

$workflow = Read-Text (Resolve-AITeamFile -RepoRoot $RepoRoot -Name "WORKFLOW.github-copilot.yaml")
$techLead = Read-Text (Resolve-AITeamFile -RepoRoot $RepoRoot -Name "TECH_LEAD.prompt.md")
$uiux = Read-Text (Resolve-AITeamFile -RepoRoot $RepoRoot -Name "SENIOR_UI_UX_ENGINEER.prompt.md")
$obsi = Read-Text (Join-Path $RepoRoot "docs/OBSIDIAN_SKILL.md")

$results = @()
$results += New-Check -Id "HC001" -Description "Workflow includes confidence score and loop controls" -Passed ([regex]::IsMatch($workflow, 'confidence_score', 'IgnoreCase') -and [regex]::IsMatch($workflow, 'max_loops', 'IgnoreCase')) -Evidence "WORKFLOW.github-copilot.yaml"
$results += New-Check -Id "HC002" -Description "Tech lead requires verification evidence before merge-ready" -Passed ([regex]::IsMatch($techLead, 'Do not approve merge-ready state without test/verification evidence', 'IgnoreCase')) -Evidence "TECH_LEAD.prompt.md"
$results += New-Check -Id "HC003" -Description "UI/UX prompt includes anti-slop guidance" -Passed ([regex]::IsMatch($uiux, 'slop|clich', 'IgnoreCase')) -Evidence "SENIOR_UI_UX_ENGINEER.prompt.md"
$results += New-Check -Id "HC004" -Description "Obsidian skill mentions token efficiency guidance" -Passed ([regex]::IsMatch($obsi, 'token', 'IgnoreCase')) -Evidence "docs/OBSIDIAN_SKILL.md"
$results += New-Check -Id "HC005" -Description "No forbidden claim: guaranteed vulnerability-free" -Passed (-not [regex]::IsMatch($workflow + $techLead, 'guaranteed\s+secure|zero\s+risk|impossible\s+to\s+fail', 'IgnoreCase')) -Evidence "Negative claim check"
$results += New-Check -Id "HC006" -Description "Plan gate approval required language exists" -Passed ([regex]::IsMatch($techLead, 'reply\s+\*\*"approve"\*\*', 'IgnoreCase') -or [regex]::IsMatch($techLead, 'reply\s+"approve"', 'IgnoreCase')) -Evidence "TECH_LEAD.prompt.md"

$passed = ($results | Where-Object { $_.passed }).Count
$total = $results.Count
$failed = $total - $passed
$coverage = if ($total -eq 0) { 0 } else { [math]::Round(($passed / $total) * 100, 2) }

$report = [PSCustomObject]@{
    suite = "hallucination-cost"
    total = $total
    passed = $passed
    failed = $failed
    coverage_percent = $coverage
    threshold_percent = 90
    threshold_passed = ($coverage -ge 90)
    results = $results
}

$outputFull = Join-Path $RepoRoot $OutputPath
$outputDir = Split-Path -Parent $outputFull
if (-not (Test-Path -LiteralPath $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

$report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $outputFull -Encoding UTF8
Write-Host "Hallucination/cost checks: $passed/$total passed ($coverage%)"

if (-not $report.threshold_passed) {
    throw "Hallucination/cost coverage below threshold: $coverage% < 90%"
}
