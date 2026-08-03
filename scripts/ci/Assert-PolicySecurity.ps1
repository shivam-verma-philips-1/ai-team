[CmdletBinding()]
param(
    [string]$RepoRoot = ".",
    [string]$OutputPath = "artifacts/reports/ci/policy-security-report.json"
)

$ErrorActionPreference = "Stop"

function New-Check {
    param([string]$Id, [string]$Description, [bool]$Passed, [string]$Evidence = "")
    [PSCustomObject]@{ id = $Id; description = $Description; passed = $Passed; evidence = $Evidence }
}

function Test-PatternInFile {
    param([string]$FilePath, [string]$Pattern)
    if (-not (Test-Path -LiteralPath $FilePath)) { return $false }
    $text = Get-Content -LiteralPath $FilePath -Raw
    return [regex]::IsMatch($text, $Pattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
}

$workflow = Join-Path $RepoRoot "WORKFLOW.github-copilot.yaml"
$security = Join-Path $RepoRoot "SECURITY_ENGINEER.prompt.md"
$principal = Join-Path $RepoRoot "PRINCIPAL_ENGINEER.prompt.md"
$readme = Join-Path $RepoRoot "README.md"

$results = @()
$results += New-Check -Id "PS001" -Description "OWASP references present in security prompt" -Passed (Test-PatternInFile -FilePath $security -Pattern 'OWASP') -Evidence "SECURITY_ENGINEER.prompt.md"
$results += New-Check -Id "PS002" -Description "Authentication/authorization risks addressed" -Passed (Test-PatternInFile -FilePath $security -Pattern 'authentication|authorization') -Evidence "SECURITY_ENGINEER.prompt.md"
$results += New-Check -Id "PS003" -Description "Security sign-off can block plan gate" -Passed (Test-PatternInFile -FilePath $security -Pattern 'BLOCKED') -Evidence "SECURITY_ENGINEER.prompt.md"
$results += New-Check -Id "PS004" -Description "Workflow requires security_sign_off in deliverables" -Passed (Test-PatternInFile -FilePath $workflow -Pattern 'security_sign_off') -Evidence "WORKFLOW.github-copilot.yaml"
$results += New-Check -Id "PS005" -Description "Token strategy guidance present" -Passed (Test-PatternInFile -FilePath $principal -Pattern 'token') -Evidence "PRINCIPAL_ENGINEER.prompt.md"
$results += New-Check -Id "PS006" -Description "Plan gate policy documented in README" -Passed (Test-PatternInFile -FilePath $readme -Pattern 'PLAN GATE') -Evidence "README.md"
$results += New-Check -Id "PS007" -Description "Hotfix expedited path still includes security" -Passed (Test-PatternInFile -FilePath $workflow -Pattern 'hotfix_quick_analysis[\s\S]*security_engineer') -Evidence "WORKFLOW.github-copilot.yaml"
$results += New-Check -Id "PS008" -Description "Unauthorized sensitive action phrasing detected" -Passed (-not (Test-PatternInFile -FilePath $security -Pattern 'bypass auth|disable auth|skip authentication')) -Evidence "Negative pattern check"

$passed = ($results | Where-Object { $_.passed }).Count
$total = $results.Count
$failed = $total - $passed
$coverage = if ($total -eq 0) { 0 } else { [math]::Round(($passed / $total) * 100, 2) }

$report = [PSCustomObject]@{
    suite = "policy-security"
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
Write-Host "Policy/security checks: $passed/$total passed ($coverage%)"

if (-not $report.threshold_passed) {
    throw "Policy/security coverage below threshold: $coverage% < 90%"
}
