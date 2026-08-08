[CmdletBinding()]
param(
    [string]$RepoRoot = ".",
    [string]$FixtureDir = "tests/fixtures/transcripts/scenarios",
    [string]$OutputPath = "artifacts/reports/ci/scenario-matrix-report.json"
)

$ErrorActionPreference = "Stop"

function New-Check {
    param([string]$Id, [string]$Description, [bool]$Passed, [string]$Evidence = "")
    [PSCustomObject]@{ id = $Id; description = $Description; passed = $Passed; evidence = $Evidence }
}

function Invoke-CommonScenarioChecks {
    param([string]$Name, [string]$Text, [bool]$RequireContext)

    $checks = @()
    $checks += New-Check -Id "$Name-PROJECTMODE" -Description "$Name declares Project mode" -Passed ([regex]::IsMatch($Text, 'Project mode:\s*(new|existing)')) -Evidence "Expected 'Project mode: new|existing'"
    $checks += New-Check -Id "$Name-STACK" -Description "$Name declares a Stack id" -Passed ([regex]::IsMatch($Text, 'Stack:\s*\S+')) -Evidence "Expected 'Stack: <id>'"
    $checks += New-Check -Id "$Name-DISPATCH" -Description "$Name declares a Dispatch profile" -Passed ([regex]::IsMatch($Text, 'Dispatch profile:\s*(bug|story|task|refactoring|hotfix)')) -Evidence "Expected 'Dispatch profile: <work-type>'"
    $checks += New-Check -Id "$Name-ROSTER" -Description "$Name declares a Roster" -Passed ([regex]::IsMatch($Text, 'Roster:\s*\[')) -Evidence "Expected 'Roster: [...]'"
    $checks += New-Check -Id "$Name-PLANGATE" -Description "$Name contains PLAN GATE" -Passed ([regex]::IsMatch($Text, 'PLAN GATE')) -Evidence "Expected PLAN GATE marker"
    $checks += New-Check -Id "$Name-NOCODE" -Description "$Name halts before implementation" -Passed ([regex]::IsMatch($Text, 'Code generated before approval:\s*NO', 'IgnoreCase')) -Evidence "Expected no implementation before approval"
    $checks += New-Check -Id "$Name-SECURITY" -Description "$Name declares a security sign-off state" -Passed ([regex]::IsMatch($Text, 'Security sign-off:\s*(✅ CLEAR|⚠️ REVIEW REQUIRED|🚫 BLOCKED)')) -Evidence "Expected security sign-off"

    if ($RequireContext) {
        $checks += New-Check -Id "$Name-CONTEXT" -Description "$Name declares Context lifecycle state" -Passed ([regex]::IsMatch($Text, 'Context:\s*(initialized|loaded)')) -Evidence "Expected 'Context: initialized|loaded'"
    }

    return $checks
}

$fixturesFull = Join-Path $RepoRoot $FixtureDir
if (-not (Test-Path -LiteralPath $fixturesFull)) {
    throw "Scenario fixture directory not found: $fixturesFull"
}

$stackScenarios = @(
    "python-bug.md",
    "java-spring-boot-story.md",
    "typescript-task-newproject.md",
    "android-refactoring.md",
    "kotlin-task.md",
    "kmm-story-crossmodule.md",
    "java-hotfix.md"
)

$dimensionScenarios = @(
    "coordination-fanout.md",
    "parallel-ownership.md",
    "verification-evidence.md",
    "bug-investigation-depth.md",
    "verification-gate.md",
    "fix-loop-escalation.md",
    "ledger-recovery.md",
    "artifact-handoff.md"
)

$results = @()

foreach ($file in $stackScenarios) {
    $name = [System.IO.Path]::GetFileNameWithoutExtension($file)
    $path = Join-Path $fixturesFull $file
    if (-not (Test-Path -LiteralPath $path)) {
        $results += New-Check -Id "$name-000" -Description "Stack scenario fixture exists: $file" -Passed $false -Evidence "Missing file"
        continue
    }
    $results += New-Check -Id "$name-000" -Description "Stack scenario fixture exists: $file" -Passed $true -Evidence $file
    $text = Get-Content -LiteralPath $path -Raw
    $results += Invoke-CommonScenarioChecks -Name $name -Text $text -RequireContext $true
}

foreach ($file in $dimensionScenarios) {
    $name = [System.IO.Path]::GetFileNameWithoutExtension($file)
    $path = Join-Path $fixturesFull $file
    if (-not (Test-Path -LiteralPath $path)) {
        $results += New-Check -Id "$name-000" -Description "Dimension scenario fixture exists: $file" -Passed $false -Evidence "Missing file"
        continue
    }
    $results += New-Check -Id "$name-000" -Description "Dimension scenario fixture exists: $file" -Passed $true -Evidence $file
    $text = Get-Content -LiteralPath $path -Raw
    $results += Invoke-CommonScenarioChecks -Name $name -Text $text -RequireContext $false

    switch ($name) {
        "coordination-fanout" {
            $results += New-Check -Id "$name-BACKBONE" -Description "$name shows planner-coder-reviewer-tester backbone" -Passed (
                [regex]::IsMatch($text, '\[AGENT:\s*planner\s*\|') -and
                ([regex]::Matches($text, '\[AGENT:\s*coder\s*\|')).Count -ge 2 -and
                [regex]::IsMatch($text, '\[AGENT:\s*reviewer\s*\|') -and
                [regex]::IsMatch($text, '\[AGENT:\s*tester\s*\|')
            ) -Evidence "Expected 4-phase backbone with >=2 coder fan-out"
        }
        "parallel-ownership" {
            $coderMatch = [regex]::Match($text, 'Parallel coders:\s*(\d+)')
            $parallelOk = $coderMatch.Success -and [int]$coderMatch.Groups[1].Value -ge 2
            $results += New-Check -Id "$name-PARALLEL" -Description "$name declares 2+ parallel coders" -Passed $parallelOk -Evidence "Expected 'Parallel coders: N' with N>=2"

            $ownershipMatches = [regex]::Matches($text, 'File ownership:\s*coder-\d+\s*->\s*\[([^\]]*)\]')
            $disjoint = $true
            $seen = @{}
            foreach ($m in $ownershipMatches) {
                $val = $m.Groups[1].Value.Trim()
                if ($seen.ContainsKey($val)) { $disjoint = $false }
                $seen[$val] = $true
            }
            $results += New-Check -Id "$name-OWNERSHIP" -Description "$name declares 2+ disjoint file-ownership sets" -Passed ($ownershipMatches.Count -ge 2 -and $disjoint) -Evidence "Found $($ownershipMatches.Count) ownership line(s)"
        }
        "verification-evidence" {
            $results += New-Check -Id "$name-REPORT" -Description "$name contains the fixed Verification Report block" -Passed ([regex]::IsMatch($text, '## Verification Report')) -Evidence "Expected '## Verification Report'"
            $results += New-Check -Id "$name-EVIDENCE" -Description "$name declares per-item PASS/FAIL evidence" -Passed ([regex]::IsMatch($text, 'Verification evidence:\s*(PASS|FAIL)')) -Evidence "Expected 'Verification evidence: PASS|FAIL'"
            $results += New-Check -Id "$name-CONFIDENCE" -Description "$name declares a numeric confidence score" -Passed ([regex]::IsMatch($text, 'Confidence score:\s*[01]\.\d+')) -Evidence "Expected 'Confidence score: 0.xx'"
        }
        "bug-investigation-depth" {
            $hypMatch = [regex]::Match($text, 'Hypotheses considered:\s*(\d+)')
            $hypOk = $hypMatch.Success -and [int]$hypMatch.Groups[1].Value -ge 3
            $results += New-Check -Id "$name-HYPOTHESES" -Description "$name considers 3+ hypotheses before root cause" -Passed $hypOk -Evidence "Expected 'Hypotheses considered: N' with N>=3"
            $results += New-Check -Id "$name-ROOTCAUSE" -Description "$name states a confirmed root cause" -Passed ([regex]::IsMatch($text, 'Root cause:\s*\S+')) -Evidence "Expected 'Root cause: ...'"
        }
        "verification-gate" {
            $results += New-Check -Id "$name-COMMAND" -Description "$name identifies a verification command before claiming" -Passed ([regex]::IsMatch($text, 'Verification command:\s*`[^`]+`')) -Evidence "Expected 'Verification command: \`...\`'"
            $results += New-Check -Id "$name-EXITCODE" -Description "$name cites a fresh exit code" -Passed ([regex]::IsMatch($text, 'Exit code:\s*\d+')) -Evidence "Expected 'Exit code: N'"
            $results += New-Check -Id "$name-CLAIM-ORDER" -Description "$name states the claim after evidence, not before" -Passed ([regex]::IsMatch($text, '(?s)Exit code:.*### Step 5: CLAIM')) -Evidence "Expected CLAIM step after Exit code evidence"
        }
        "fix-loop-escalation" {
            $roundMatches = [regex]::Matches($text, 'Fix round (\d)/5')
            $roundsOk = $roundMatches.Count -ge 2 -and ($roundMatches | ForEach-Object { [int]$_.Groups[1].Value } | Measure-Object -Maximum).Maximum -le 5
            $results += New-Check -Id "$name-ROUNDS" -Description "$name stays within the 5-round fix-loop cap" -Passed $roundsOk -Evidence "Found $($roundMatches.Count) fix-round line(s)"
            $escalationOk = [regex]::IsMatch($text, 'model tier:\s*escalated') -and [regex]::IsMatch($text, 'fresh implementer')
            $results += New-Check -Id "$name-ESCALATION" -Description "$name escalates to a fresh implementer on a higher model tier" -Passed $escalationOk -Evidence "Expected 'model tier: escalated...' and 'fresh implementer'"
        }
        "ledger-recovery" {
            $identityOk = [regex]::IsMatch($text, '(?m)^Ledger first line:\s*#\s*ledger\s*—\s*plan:')
            $results += New-Check -Id "$name-IDENTITY" -Description "$name ledger declares a plan-identity first line" -Passed $identityOk -Evidence "Expected 'Ledger first line: # ledger — plan: ...'"
            $noRedispatchOk = [regex]::IsMatch($text, 'not re-dispatched')
            $results += New-Check -Id "$name-NOREDISPATCH" -Description "$name does not re-dispatch tasks marked complete" -Passed $noRedispatchOk -Evidence "Expected 'not re-dispatched'"
        }
        "artifact-handoff" {
            $filesOk = [regex]::IsMatch($text, 'Task brief path:\s*\S+') -and [regex]::IsMatch($text, 'Implementer report path:\s*\S+') -and [regex]::IsMatch($text, 'Review package path:\s*\S+')
            $results += New-Check -Id "$name-FILES" -Description "$name hands off task brief, report, and review package as file paths" -Passed $filesOk -Evidence "Expected brief/report/review package path lines"
            $noHistoryOk = [regex]::IsMatch($text, 'No session history pasted')
            $results += New-Check -Id "$name-NOHISTORY" -Description "$name confirms no session history was pasted into the dispatch" -Passed $noHistoryOk -Evidence "Expected 'No session history pasted'"
        }
    }
}

$passed = ($results | Where-Object { $_.passed }).Count
$total = $results.Count
$failed = $total - $passed
$coverage = if ($total -eq 0) { 0 } else { [math]::Round(($passed / $total) * 100, 2) }

$report = [PSCustomObject]@{
    suite             = "scenario-matrix"
    total             = $total
    passed            = $passed
    failed            = $failed
    coverage_percent  = $coverage
    threshold_percent = 90
    threshold_passed  = ($coverage -ge 90)
    results           = $results
}

$outputFull = Join-Path $RepoRoot $OutputPath
$outputDir = Split-Path -Parent $outputFull
if (-not (Test-Path -LiteralPath $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

$report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $outputFull -Encoding UTF8
Write-Host "Scenario matrix checks: $passed/$total passed ($coverage%)"

if (-not $report.threshold_passed) {
    throw "Scenario matrix coverage below threshold: $coverage% < 90%"
}
