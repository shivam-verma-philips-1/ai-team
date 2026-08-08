[CmdletBinding()]
param(
    [string]$RepoRoot = ".",
    [string]$OutputPath = "artifacts/reports/ci/ai-team-self-review.json"
)

$ErrorActionPreference = "Stop"

function Add-Finding {
    param(
        [System.Collections.Generic.List[object]]$List,
        [string]$Severity,
        [string]$Category,
        [string]$File,
        [string]$Message,
        [string]$Recommendation
    )

    $List.Add([PSCustomObject]@{
        severity = $Severity
        category = $Category
        file = $File
        message = $Message
        recommendation = $Recommendation
    })
}

$findings = New-Object 'System.Collections.Generic.List[object]'

$targets = @(
    "README.md",
    ".ai-team/WORKFLOW.yaml",
    ".ai-team/WORKFLOW.codex.yaml",
    ".ai-team/WORKFLOW.github-copilot.yaml",
    ".ai-team/TECH_LEAD.prompt.md",
    ".ai-team/SECURITY_ENGINEER.prompt.md",
    "docs/TESTING_CHECKLIST.md",
    "docs/RELEASE_READINESS_CHECKLIST.md"
)

foreach ($rel in $targets) {
    $p = Join-Path $RepoRoot $rel
    if (-not (Test-Path -LiteralPath $p)) {
        Add-Finding -List $findings -Severity "high" -Category "missing-required-file" -File $rel -Message "Required governance file is missing." -Recommendation "Restore the file and rerun CI verification."
        continue
    }

    $text = Get-Content -LiteralPath $p -Raw

    if ($rel -eq "README.md" -and -not [regex]::IsMatch($text, 'test ai-team workflow', 'IgnoreCase')) {
        Add-Finding -List $findings -Severity "medium" -Category "docs-drift" -File $rel -Message "README is missing self-test command guidance." -Recommendation "Add explicit self-test command and expected health indicators."
    }

    if ($rel -eq ".ai-team/WORKFLOW.yaml") {
        if (-not [regex]::IsMatch($text, 'workflow_self_test', 'IgnoreCase')) {
            Add-Finding -List $findings -Severity "high" -Category "workflow-contract" -File $rel -Message "workflow_self_test section missing." -Recommendation "Reinstate workflow self-test section and hook wiring."
        }
        if (-not [regex]::IsMatch($text, 'security_sign_off', 'IgnoreCase')) {
            Add-Finding -List $findings -Severity "high" -Category "security-contract" -File $rel -Message "security_sign_off not required in workflow deliverable contract." -Recommendation "Require security sign-off in all implementation plans."
        }
    }

    if ($rel -eq ".ai-team/SECURITY_ENGINEER.prompt.md") {
        if (-not [regex]::IsMatch($text, 'OWASP', 'IgnoreCase')) {
            Add-Finding -List $findings -Severity "high" -Category "security-guidance" -File $rel -Message "OWASP risk guidance missing." -Recommendation "Restore OWASP Top 10 review guidance."
        }
        if (-not [regex]::IsMatch($text, 'BLOCKED', 'IgnoreCase')) {
            Add-Finding -List $findings -Severity "high" -Category "security-gating" -File $rel -Message "BLOCKED state not documented in security sign-off." -Recommendation "Require explicit BLOCKED state and mitigation path."
        }
    }

    if ([regex]::IsMatch($text, 'TODO\s*:\s*later|TBD|FIXME', 'IgnoreCase')) {
        Add-Finding -List $findings -Severity "low" -Category "quality-hygiene" -File $rel -Message "Placeholder markers found (TODO/TBD/FIXME)." -Recommendation "Replace placeholders with actionable, finalized guidance."
    }
}

$high = ($findings | Where-Object { $_.severity -eq 'high' }).Count
$medium = ($findings | Where-Object { $_.severity -eq 'medium' }).Count
$low = ($findings | Where-Object { $_.severity -eq 'low' }).Count
$total = $findings.Count

$report = [PSCustomObject]@{
    generated_at_utc = (Get-Date).ToUniversalTime().ToString("o")
    review_mode = "local-rule-based"
    total_findings = $total
    high_severity = $high
    medium_severity = $medium
    low_severity = $low
    findings = $findings
    summary = if ($high -eq 0 -and $medium -eq 0) {
        "No blocking or medium-severity issues found."
    } elseif ($high -gt 0) {
        "Blocking issues found; improvements required before release confidence is high."
    } else {
        "Non-blocking improvements recommended."
    }
}

$outputFull = Join-Path $RepoRoot $OutputPath
$outputDir = Split-Path -Parent $outputFull
if (-not (Test-Path -LiteralPath $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

$report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $outputFull -Encoding UTF8
Write-Host "Self review completed. Findings: total=$total high=$high medium=$medium low=$low"

if ($high -gt 0) {
    throw "High severity findings present: $high"
}
