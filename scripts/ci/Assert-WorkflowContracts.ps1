[CmdletBinding()]
param(
    [string]$RepoRoot = ".",
    [string]$OutputPath = "artifacts/reports/ci/workflow-contract-report.json"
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

function New-Result {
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

function Assert-Contains {
    param(
        [string]$Text,
        [string]$Pattern,
        [string]$Id,
        [string]$Description
    )

    $ok = [regex]::IsMatch($Text, $Pattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    $evidence = if ($ok) { "Pattern matched: $Pattern" } else { "Missing pattern: $Pattern" }
    New-Result -Id $Id -Description $Description -Passed $ok -Evidence $evidence
}

function Assert-PathExists {
    param(
        [string]$Path,
        [string]$Id,
        [string]$Description
    )

    $ok = Test-Path -LiteralPath $Path
    $evidence = if ($ok) { "Path exists: $Path" } else { "Missing path: $Path" }
    New-Result -Id $Id -Description $Description -Passed $ok -Evidence $evidence
}

$workflowPath = Resolve-AITeamFile -RepoRoot $RepoRoot -Name "WORKFLOW.github-copilot.yaml"
$techLeadPath = Resolve-AITeamFile -RepoRoot $RepoRoot -Name "TECH_LEAD.prompt.md"
$securityPath = Resolve-AITeamFile -RepoRoot $RepoRoot -Name "SECURITY_ENGINEER.prompt.md"

if (-not (Test-Path -LiteralPath $workflowPath)) { throw "Missing workflow file: $workflowPath" }
if (-not (Test-Path -LiteralPath $techLeadPath)) { throw "Missing tech lead prompt: $techLeadPath" }
if (-not (Test-Path -LiteralPath $securityPath)) { throw "Missing security prompt: $securityPath" }

$workflow = Get-Content -LiteralPath $workflowPath -Raw
$techLead = Get-Content -LiteralPath $techLeadPath -Raw
$security = Get-Content -LiteralPath $securityPath -Raw

$results = @()
$results += Assert-Contains -Text $workflow -Pattern '(?m)^version:\s*"5\.0"' -Id "WF001" -Description "Workflow version is 5.0"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^workflow_self_test:' -Id "WF002" -Description "Workflow self-test block exists"
$results += Assert-Contains -Text $workflow -Pattern 'trigger_phrase:\s*"test ai-team workflow"' -Id "WF003" -Description "Self-test trigger phrase exists"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^\s*action:\s*workflow_self_test_dry_run\s*$' -Id "WF004" -Description "Self-test hook action exists"
$results += Assert-Contains -Text $workflow -Pattern 'required_message:\s*"⏸ PLAN GATE' -Id "WF005" -Description "Task/bug/story plan gate exists"
$results += Assert-Contains -Text $workflow -Pattern 'required_message:\s*"⏸ REFACTORING PLAN GATE' -Id "WF006" -Description "Refactoring plan gate exists"
$results += Assert-Contains -Text $workflow -Pattern 'required_message:\s*"⏸ HOTFIX PLAN GATE' -Id "WF007" -Description "Hotfix plan gate exists"
$results += Assert-Contains -Text $workflow -Pattern 'security_sign_off' -Id "WF008" -Description "Security sign-off is required in deliverables"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^bug_flow:' -Id "WF009" -Description "Bug flow exists"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^story_flow:' -Id "WF010" -Description "Story flow exists"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^task_flow:' -Id "WF011" -Description "Task flow exists"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^refactoring_flow:' -Id "WF012" -Description "Refactoring flow exists"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^hotfix_flow:' -Id "WF013" -Description "Hotfix flow exists"
$results += Assert-Contains -Text $techLead -Pattern 'Workflow Self-Test Mode' -Id "WF014" -Description "Tech lead self-test mode documented"
$results += Assert-Contains -Text $techLead -Pattern 'Never generate or modify code before the PLAN GATE is cleared' -Id "WF015" -Description "No implementation before approval rule documented"
$results += Assert-Contains -Text $security -Pattern 'Security sign-off:\s*✅ CLEAR \| ⚠️ REVIEW REQUIRED \| 🚫 BLOCKED' -Id "WF016" -Description "Security decision states are explicit"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^hybrid_topology:' -Id "WF017" -Description "Hybrid topology section exists"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^execution_model:' -Id "WF018" -Description "Execution model section exists"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^core_agents:' -Id "WF019" -Description "Core agent section exists"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^advisor_agents:' -Id "WF020" -Description "Advisor agent section exists"
$results += Assert-Contains -Text $workflow -Pattern 'hook_file:\s*\.github/hooks/plan-gate\.json' -Id "WF021" -Description "Plan-gate hook is wired in workflow"
$results += Assert-Contains -Text $workflow -Pattern 'plan_gate_state_file:\s*ai-team/runtime/plan-gate-state\.json' -Id "WF022" -Description "Plan-gate state file is wired in workflow"
$results += Assert-PathExists -Path (Join-Path $RepoRoot '.github\agents\orchestrator.agent.md') -Id "WF023" -Description "Orchestrator agent file exists"
$results += Assert-PathExists -Path (Join-Path $RepoRoot '.github\hooks\plan-gate.json') -Id "WF024" -Description "Plan-gate hook file exists"
$results += Assert-PathExists -Path (Join-Path $RepoRoot 'ai-team\runtime\scripts\Invoke-PlanGateHook.ps1') -Id "WF025" -Description "Plan-gate hook script exists"

$passed = ($results | Where-Object { $_.passed }).Count
$total = $results.Count
$failed = $total - $passed
$coverage = if ($total -eq 0) { 0 } else { [math]::Round(($passed / $total) * 100, 2) }

$report = [PSCustomObject]@{
    suite = "workflow-contracts"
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

Write-Host "Workflow contract checks: $passed/$total passed ($coverage%)"

if (-not $report.threshold_passed) {
    throw "Workflow contract coverage below threshold: $coverage% < 90%"
}
