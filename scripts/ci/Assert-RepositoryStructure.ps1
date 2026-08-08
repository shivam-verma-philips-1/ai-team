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
    "README.md",
    "AGENTS.md"
)

$requiredPackageFiles = @(
    ".ai-team/WORKFLOW.yaml",
    ".ai-team/WORKFLOW.codex.yaml",
    ".ai-team/WORKFLOW.github-copilot.yaml",
    ".ai-team/README.md",
    ".ai-team/TECH_LEAD.prompt.md",
    ".ai-team/REPO_ANALYST.prompt.md",
    ".ai-team/SECURITY_ENGINEER.prompt.md",
    ".ai-team/SENIOR_ARCHITECT.prompt.md",
    ".ai-team/PRINCIPAL_ENGINEER.prompt.md",
    ".ai-team/SENIOR_QA_ARCHITECT.prompt.md",
    ".ai-team/SENIOR_DEV.prompt.md",
    ".ai-team/SENIOR_UI_UX_ENGINEER.prompt.md",
    ".ai-team/PERFORMANCE_ENGINEER.prompt.md",
    ".ai-team/INFRASTRUCTURE_ENGINEER.prompt.md"
)

$legacyCompatFiles = @()

$requiredDirs = @(
    ".github/workflows",
    ".github/agents",
    ".github/hooks",
    ".ai-team",
    ".github/policies",
    "docs",
    "scripts/ci",
    "tests/ci",
    "tests/fixtures/transcripts",
    ".ai-team/skills"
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
    "scripts/ci/Assert-HarnessIntegrity.ps1",
    "scripts/ci/Assert-ScenarioMatrix.ps1",
    "scripts/ci/Assert-SkillLibrary.ps1",
    "scripts/ci/Assert-RepositoryStructure.ps1",
    "scripts/ci/Merge-CiReports.ps1"
)

$requiredHybridRuntimeFiles = @(
    ".github/agents/orchestrator.agent.md",
    ".github/agents/planner.agent.md",
    ".github/agents/coder.agent.md",
    ".github/agents/reviewer.agent.md",
    ".github/agents/tester.agent.md",
    ".github/agents/security-advisor.agent.md",
    ".github/hooks/plan-gate.json",
    ".github/hooks/delivery-gate.json",
    ".ai-team/runtime/plan-gate-state.json",
    ".ai-team/runtime/delivery-gate-state.json",
    ".ai-team/runtime/harness-manifest.json",
    ".ai-team/runtime/mcp-policy.json",
    ".ai-team/runtime/scripts/Invoke-PlanGateHook.ps1",
    ".ai-team/runtime/scripts/Set-PlanGateState.ps1",
    ".ai-team/runtime/scripts/Invoke-DeliveryGateHook.ps1",
    ".ai-team/runtime/scripts/Set-DeliveryGateState.ps1",
    ".ai-team/runtime/scripts/Update-HarnessManifest.ps1",
    ".ai-team/runtime/scripts/Invoke-HarnessDoctor.ps1",
    ".ai-team/runtime/scripts/Write-SessionMemory.ps1",
    ".ai-team/runtime/scripts/Search-SessionMemory.ps1",
    ".ai-team/runtime/scripts/Initialize-PlanWorkspace.ps1",
    ".ai-team/runtime/scripts/Write-ProgressLedger.ps1",
    ".ai-team/runtime/scripts/New-TaskBrief.ps1",
    ".ai-team/runtime/scripts/New-ReviewPackage.ps1",
    ".ai-team/runtime/scripts/Invoke-SessionStartHook.ps1",
    ".github/hooks/session-start.json",
    "tests/fixtures/transcripts/hybrid-parallel.md",
    "tests/fixtures/transcripts/scenarios/python-bug.md",
    "tests/fixtures/transcripts/scenarios/java-spring-boot-story.md",
    "tests/fixtures/transcripts/scenarios/typescript-task-newproject.md",
    "tests/fixtures/transcripts/scenarios/android-refactoring.md",
    "tests/fixtures/transcripts/scenarios/kotlin-task.md",
    "tests/fixtures/transcripts/scenarios/kmm-story-crossmodule.md",
    "tests/fixtures/transcripts/scenarios/java-hotfix.md",
    "tests/fixtures/transcripts/scenarios/coordination-fanout.md",
    "tests/fixtures/transcripts/scenarios/parallel-ownership.md",
    "tests/fixtures/transcripts/scenarios/verification-evidence.md",
    "tests/fixtures/transcripts/scenarios/bug-investigation-depth.md",
    "tests/fixtures/transcripts/scenarios/verification-gate.md",
    "tests/fixtures/transcripts/scenarios/fix-loop-escalation.md",
    "tests/fixtures/transcripts/scenarios/ledger-recovery.md",
    "tests/fixtures/transcripts/scenarios/artifact-handoff.md"
)

$results = @()

foreach ($path in $requiredRootFiles) {
    $full = Join-Path $RepoRoot $path
    $results += New-Check -Id "RSF-$path" -Description "Required root file exists: $path" -Passed (Test-Path -LiteralPath $full) -Evidence $path
}

foreach ($path in $requiredPackageFiles) {
    $full = Join-Path $RepoRoot $path
    $results += New-Check -Id "RSPKG-$path" -Description "Required package file exists: $path" -Passed (Test-Path -LiteralPath $full) -Evidence $path
}

foreach ($path in $legacyCompatFiles) {
    $full = Join-Path $RepoRoot $path
    $results += New-Check -Id "RSCOMPAT-$path" -Description "Legacy compatibility file exists: $path" -Passed (Test-Path -LiteralPath $full) -Evidence $path
}

foreach ($path in $legacyCompatFiles) {
    $legacyFull = Join-Path $RepoRoot $path
    $packageFull = Join-Path $RepoRoot (Join-Path ".ai-team" $path)

    if ((Test-Path -LiteralPath $legacyFull) -and (Test-Path -LiteralPath $packageFull)) {
        $legacyHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $legacyFull).Hash
        $packageHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $packageFull).Hash
        $results += New-Check -Id "RSMIRROR-$path" -Description "Legacy mirror is synchronized with canonical package: $path" -Passed ($legacyHash -eq $packageHash) -Evidence "legacy=$legacyHash package=$packageHash"
    }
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

foreach ($path in $requiredHybridRuntimeFiles) {
    $full = Join-Path $RepoRoot $path
    $results += New-Check -Id "RSH-$path" -Description "Required hybrid runtime file exists: $path" -Passed (Test-Path -LiteralPath $full) -Evidence $path
}

# Ensure the canonical package workflow still references the source prompt set for role mapping.
$workflowPath = Join-Path $RepoRoot ".ai-team/WORKFLOW.yaml"
$workflowText = if (Test-Path -LiteralPath $workflowPath) { Get-Content -LiteralPath $workflowPath -Raw } else { "" }
$promptSourceCount = ([regex]::Matches($workflowText, '(?m)^\s*[a-z_]+:\s*\.ai-team\/[^^\s]+\.prompt\.md\s*$', 'IgnoreCase')).Count
$results += New-Check -Id "RSP-001" -Description "Workflow references all 10 source prompt paths" -Passed ($promptSourceCount -eq 10) -Evidence "prompt source count = $promptSourceCount"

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

