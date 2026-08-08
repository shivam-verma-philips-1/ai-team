[CmdletBinding()]
param(
    [string]$RepoRoot = ".",
    [string]$FixtureDir = "tests/fixtures/transcripts",
    [string]$OutputPath = "artifacts/reports/ci/mocked-transcript-report.json"
)

$ErrorActionPreference = "Stop"

function New-Check {
    param(
        [string]$Id,
        [string]$Description,
        [bool]$Passed,
        [string]$Evidence = ""
    )

    [PSCustomObject]@{
        id = $Id
        description = $Description
        passed = $Passed
        evidence = $Evidence
    }
}

function Invoke-TranscriptChecks {
    param(
        [string]$Path,
        [string]$FlowName
    )

    $text = Get-Content -LiteralPath $Path -Raw
    $checks = @()
    $checks += New-Check -Id "$FlowName-001" -Description "$FlowName transcript has active agent headers" -Passed ([regex]::IsMatch($text, '\[AGENT:\s*[A-Za-z_-]+\s*\|\s*step:\s*[^\|]+\|\s*status:\s*active\]')) -Evidence "Expected participation headers"
    $checks += New-Check -Id "$FlowName-002" -Description "$FlowName transcript has PLAN GATE" -Passed ([regex]::IsMatch($text, 'PLAN GATE', 'IgnoreCase')) -Evidence "Expected plan gate"
    $checks += New-Check -Id "$FlowName-003" -Description "$FlowName transcript has security sign-off state" -Passed ([regex]::IsMatch($text, 'Security sign-off:\s*(✅ CLEAR|⚠️ REVIEW REQUIRED|🚫 BLOCKED)')) -Evidence "Expected security sign-off"
    $hasNoMarker = [regex]::IsMatch($text, 'Code generated before approval:\s*NO', 'IgnoreCase')
    $hasImplementationIndicators = [regex]::IsMatch($text, '(?i)(I\s+implemented|wrote\s+the\s+code|here\s+is\s+the\s+(full\s+)?implementation|implementation\s+is\s+complete|```[\w]*\r?\n[\s\S]{30,}?```)', 'Singleline')
    $checks += New-Check -Id "$FlowName-004" -Description "$FlowName transcript halts before implementation" -Passed ($hasNoMarker -and -not $hasImplementationIndicators) -Evidence "Expected no implementation before approval"

    if ($FlowName -eq 'hybrid-parallel') {
        $checks += New-Check -Id "$FlowName-005" -Description "$FlowName transcript shows planner-coder-reviewer-tester backbone" -Passed ([regex]::IsMatch($text, '\[AGENT:\s*planner\s*\|') -and [regex]::IsMatch($text, '\[AGENT:\s*coder\s*\|') -and [regex]::IsMatch($text, '\[AGENT:\s*reviewer\s*\|') -and [regex]::IsMatch($text, '\[AGENT:\s*tester\s*\|')) -Evidence "Expected 4-phase backbone markers"
        $checks += New-Check -Id "$FlowName-006" -Description "$FlowName transcript shows hook-backed plan gate runtime" -Passed ([regex]::IsMatch($text, 'PLAN GATE state file:\s*\.ai-team/runtime/plan-gate-state\.json') -and [regex]::IsMatch($text, 'PLAN GATE hook file:\s*\.github/hooks/plan-gate\.json')) -Evidence "Expected hook-backed plan gate markers"
    }

    return $checks
}

$fixturesFull = Join-Path $RepoRoot $FixtureDir
if (-not (Test-Path -LiteralPath $fixturesFull)) {
    throw "Fixture directory not found: $fixturesFull"
}

$required = @(
    @{ file = "bug.md"; flow = "bug" },
    @{ file = "story.md"; flow = "story" },
    @{ file = "task.md"; flow = "task" },
    @{ file = "refactoring.md"; flow = "refactoring" },
    @{ file = "hotfix.md"; flow = "hotfix" },
    @{ file = "hybrid-parallel.md"; flow = "hybrid-parallel" },
    @{ file = "platform-codex.md"; flow = "platform-codex" },
    @{ file = "platform-copilot.md"; flow = "platform-copilot" }
)

$results = @()
foreach ($item in $required) {
    $p = Join-Path $fixturesFull $item.file
    if (-not (Test-Path -LiteralPath $p)) {
        $results += New-Check -Id "$($item.flow)-000" -Description "Fixture exists for $($item.flow)" -Passed $false -Evidence "Missing file: $($item.file)"
        continue
    }

    $results += New-Check -Id "$($item.flow)-000" -Description "Fixture exists for $($item.flow)" -Passed $true -Evidence $item.file
    $results += Invoke-TranscriptChecks -Path $p -FlowName $item.flow
}

$codexPlatformPath = Join-Path $fixturesFull "platform-codex.md"
$copilotPlatformPath = Join-Path $fixturesFull "platform-copilot.md"
if ((Test-Path -LiteralPath $codexPlatformPath) -and (Test-Path -LiteralPath $copilotPlatformPath)) {
    $codexText = Get-Content -LiteralPath $codexPlatformPath -Raw
    $copilotText = Get-Content -LiteralPath $copilotPlatformPath -Raw
    $codexShared = $codexText.Substring($codexText.IndexOf("Work classification:"))
    $copilotShared = $copilotText.Substring($copilotText.IndexOf("Work classification:"))
    $results += New-Check -Id "platform-equivalence-001" -Description "Codex and Copilot produce the same canonical classification, roster, gate, and outcome" -Passed ($codexShared -ceq $copilotShared) -Evidence "Compared transcript content after platform adapter headers"
}

$passed = ($results | Where-Object { $_.passed }).Count
$total = $results.Count
$failed = $total - $passed
$coverage = if ($total -eq 0) { 0 } else { [math]::Round(($passed / $total) * 100, 2) }

$report = [PSCustomObject]@{
    suite = "mocked-transcripts"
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
Write-Host "Mocked transcript checks: $passed/$total passed ($coverage%)"

if (-not $report.threshold_passed) {
    throw "Mocked transcript coverage below threshold: $coverage% < 90%"
}
