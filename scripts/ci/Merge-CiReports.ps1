[CmdletBinding()]
param(
    [string]$RepoRoot = ".",
    [string]$ReportDir = "artifacts/reports/ci",
    [string]$OutputPath = "artifacts/reports/ci/summary.json"
)

$ErrorActionPreference = "Stop"

$reportDirFull = Join-Path $RepoRoot $ReportDir
if (-not (Test-Path -LiteralPath $reportDirFull)) {
    throw "Report directory not found: $reportDirFull"
}

$files = Get-ChildItem -LiteralPath $reportDirFull -Filter "*-report.json" -File
if (-not $files -or $files.Count -eq 0) {
    throw "No report files found in: $reportDirFull"
}

$reports = @()
foreach ($file in $files) {
    $reports += (Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json)
}

$totalChecks = 0
$passedChecks = 0
$failedChecks = 0
foreach ($r in $reports) {
    $totalChecks += [int]$r.total
    $passedChecks += [int]$r.passed
    $failedChecks += [int]$r.failed
}

$coverage = if ($totalChecks -eq 0) { 0 } else { [math]::Round(($passedChecks / $totalChecks) * 100, 2) }

$summary = [PSCustomObject]@{
    generated_at_utc = (Get-Date).ToUniversalTime().ToString("o")
    suites = $reports
    total_checks = $totalChecks
    passed_checks = $passedChecks
    failed_checks = $failedChecks
    aggregate_rule_coverage_percent = $coverage
    aggregate_rule_coverage_threshold_percent = 90
    aggregate_rule_coverage_passed = ($coverage -ge 90)
}

$outputFull = Join-Path $RepoRoot $OutputPath
$outputDir = Split-Path -Parent $outputFull
if (-not (Test-Path -LiteralPath $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

$summary | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $outputFull -Encoding UTF8
Write-Host "Aggregate rule coverage: $coverage% ($passedChecks/$totalChecks)"

if (-not $summary.aggregate_rule_coverage_passed) {
    throw "Aggregate rule coverage below threshold: $coverage% < 90%"
}
