[CmdletBinding()]
param(
    [string]$RepoRoot = ".",
    [string]$OutputPath = "artifacts/reports/ci/repository-structure-report.json"
)

$ErrorActionPreference = "Stop"

function New-Check {
    param([string]$Id, [string]$Description, [bool]$Passed, [string]$Evidence = "")
    [PSCustomObject]@{ id = $Id; description = $Description; passed = $Passed; evidence = $Evidence }
}

$requiredRootFiles = @(
    "WORKFLOW.github-copilot.yaml",
    "README.md",
    "TECH_LEAD.prompt.md",
    "REPO_ANALYST.prompt.md",
    "SECURITY_ENGINEER.prompt.md",
    "SENIOR_ARCHITECT.prompt.md",
    "PRINCIPAL_ENGINEER.prompt.md",
    "SENIOR_QA_ARCHITECT.prompt.md",
    "SENIOR_DEV.prompt.md",
    "SENIOR_UI_UX_ENGINEER.prompt.md",
    "PERFORMANCE_ENGINEER.prompt.md",
    "INFRASTRUCTURE_ENGINEER.prompt.md"
)

$requiredDirs = @(
    ".github/workflows",
    ".github/policies",
    "docs",
    "scripts/ci",
    "tests/ci",
    "tests/fixtures/transcripts"
)

$requiredWorkflowFiles = @(
    ".github/workflows/ai-team-ci-verification.yml",
    ".github/workflows/ai-team-self-review.yml"
)

$requiredCiScripts = @(
    "scripts/ci/Invoke-CiVerification.ps1",
    "scripts/ci/Assert-WorkflowContracts.ps1",
    "scripts/ci/Assert-MockedTranscripts.ps1",
    "scripts/ci/Assert-PolicySecurity.ps1",
    "scripts/ci/Assert-HallucinationAndCost.ps1",
    "scripts/ci/Assert-RepositoryStructure.ps1",
    "scripts/ci/Merge-CiReports.ps1"
)

$results = @()

foreach ($path in $requiredRootFiles) {
    $full = Join-Path $RepoRoot $path
    $results += New-Check -Id "RSF-$path" -Description "Required root file exists: $path" -Passed (Test-Path -LiteralPath $full) -Evidence $path
}

foreach ($path in $requiredDirs) {
    $full = Join-Path $RepoRoot $path
    $results += New-Check -Id "RSD-$path" -Description "Required directory exists: $path" -Passed (Test-Path -LiteralPath $full) -Evidence $path
}

foreach ($path in $requiredWorkflowFiles) {
    $full = Join-Path $RepoRoot $path
    $results += New-Check -Id "RSW-$path" -Description "Required workflow exists: $path" -Passed (Test-Path -LiteralPath $full) -Evidence $path
}

foreach ($path in $requiredCiScripts) {
    $full = Join-Path $RepoRoot $path
    $results += New-Check -Id "RSC-$path" -Description "Required CI script exists: $path" -Passed (Test-Path -LiteralPath $full) -Evidence $path
}

# Ensure workflow references all 10 agent prompt files using ai-team package paths.
$workflowPath = Join-Path $RepoRoot "WORKFLOW.github-copilot.yaml"
$workflowText = if (Test-Path -LiteralPath $workflowPath) { Get-Content -LiteralPath $workflowPath -Raw } else { "" }
$promptPathCount = ([regex]::Matches($workflowText, 'prompt_file:\s*ai-team\/[^\s]+\.prompt\.md', 'IgnoreCase')).Count
$results += New-Check -Id "RSP-001" -Description "Workflow references all 10 agent prompt paths" -Passed ($promptPathCount -eq 10) -Evidence "prompt_file count = $promptPathCount"

$passed = ($results | Where-Object { $_.passed }).Count
$total = $results.Count
$failed = $total - $passed
$coverage = if ($total -eq 0) { 0 } else { [math]::Round(($passed / $total) * 100, 2) }

$report = [PSCustomObject]@{
    suite = "repository-structure"
    total = $total
    passed = $passed
    failed = $failed
    coverage_percent = $coverage
    threshold_percent = 95
    threshold_passed = ($coverage -ge 95)
    results = $results
}

$outputFull = Join-Path $RepoRoot $OutputPath
$outputDir = Split-Path -Parent $outputFull
if (-not (Test-Path -LiteralPath $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

$report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $outputFull -Encoding UTF8
Write-Host "Repository structure checks: $passed/$total passed ($coverage%)"

if (-not $report.threshold_passed) {
    throw "Repository structure coverage below threshold: $coverage% < 95%"
}
