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

    $primary = Join-Path $RepoRoot (Join-Path ".ai-team" $Name)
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
    $rootFull = [System.IO.Path]::GetFullPath((Resolve-Path -LiteralPath $RepoRoot).Path)
    $pathFull = [System.IO.Path]::GetFullPath($Path)
    $relative = [System.IO.Path]::GetRelativePath($rootFull, $pathFull).Replace('\', '/')
    $evidence = if ($ok) { "Path exists: $relative" } else { "Missing path: $relative" }
    New-Result -Id $Id -Description $Description -Passed $ok -Evidence $evidence
}

$workflowPath = Resolve-AITeamFile -RepoRoot $RepoRoot -Name "WORKFLOW.yaml"
$codexAdapterPath = Resolve-AITeamFile -RepoRoot $RepoRoot -Name "WORKFLOW.codex.yaml"
$copilotAdapterPath = Resolve-AITeamFile -RepoRoot $RepoRoot -Name "WORKFLOW.github-copilot.yaml"
$techLeadPath = Resolve-AITeamFile -RepoRoot $RepoRoot -Name "TECH_LEAD.prompt.md"
$securityPath = Resolve-AITeamFile -RepoRoot $RepoRoot -Name "SECURITY_ENGINEER.prompt.md"
$agentsPath = Join-Path $RepoRoot "AGENTS.md"
$gitignorePath = Join-Path $RepoRoot ".gitignore"
$sessionHookPath = Join-Path $RepoRoot ".github/hooks/session-start.json"

if (-not (Test-Path -LiteralPath $workflowPath)) { throw "Missing workflow file: $workflowPath" }
if (-not (Test-Path -LiteralPath $codexAdapterPath)) { throw "Missing Codex adapter: $codexAdapterPath" }
if (-not (Test-Path -LiteralPath $copilotAdapterPath)) { throw "Missing GitHub Copilot adapter: $copilotAdapterPath" }
if (-not (Test-Path -LiteralPath $techLeadPath)) { throw "Missing tech lead prompt: $techLeadPath" }
if (-not (Test-Path -LiteralPath $securityPath)) { throw "Missing security prompt: $securityPath" }
if (-not (Test-Path -LiteralPath $agentsPath)) { throw "Missing Codex project instructions: $agentsPath" }

$workflow = Get-Content -LiteralPath $workflowPath -Raw
$codexAdapter = Get-Content -LiteralPath $codexAdapterPath -Raw
$copilotAdapter = Get-Content -LiteralPath $copilotAdapterPath -Raw
$techLead = Get-Content -LiteralPath $techLeadPath -Raw
$security = Get-Content -LiteralPath $securityPath -Raw
$agents = Get-Content -LiteralPath $agentsPath -Raw
$gitignore = Get-Content -LiteralPath $gitignorePath -Raw
$sessionHook = Get-Content -LiteralPath $sessionHookPath -Raw

$results = @()
$results += Assert-Contains -Text $workflow -Pattern '(?m)^version:\s*"5\.2\.0"' -Id "WF001" -Description "Workflow version is 5.2.0"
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
$results += Assert-Contains -Text $copilotAdapter -Pattern 'plan_gate_hook_file:\s*\.github/hooks/plan-gate\.json' -Id "WF021" -Description "Copilot adapter wires the plan-gate hook"
$results += Assert-Contains -Text $workflow -Pattern 'plan_gate_state_file:\s*\.ai-team/runtime/plan-gate-state\.json' -Id "WF022" -Description "Plan-gate state file is wired in workflow"
$results += Assert-PathExists -Path (Join-Path $RepoRoot '.github/agents/orchestrator.agent.md') -Id "WF023" -Description "Orchestrator agent file exists"
$results += Assert-PathExists -Path (Join-Path $RepoRoot '.github/hooks/plan-gate.json') -Id "WF024" -Description "Plan-gate hook file exists"
$results += Assert-PathExists -Path (Join-Path $RepoRoot '.ai-team/runtime/scripts/Invoke-PlanGateHook.ps1') -Id "WF025" -Description "Plan-gate hook script exists"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^platform:\s*platform-neutral\s*$' -Id "WF026" -Description "Canonical workflow is platform-neutral"
$results += Assert-Contains -Text $codexAdapter -Pattern '(?m)^canonical_workflow:\s*\.ai-team/WORKFLOW\.yaml\s*$' -Id "WF027" -Description "Codex adapter references canonical workflow"
$results += Assert-Contains -Text $copilotAdapter -Pattern '(?m)^canonical_workflow:\s*\.ai-team/WORKFLOW\.yaml\s*$' -Id "WF028" -Description "Copilot adapter references canonical workflow"
$adapterText = "$codexAdapter`n$copilotAdapter"
$adapterHasCanonicalDefinitions = [regex]::IsMatch($adapterText, '(?m)^(bug_flow|story_flow|task_flow|refactoring_flow|hotfix_flow|prompt_sources|graph_spec|workflow_self_test):')
$results += New-Result -Id "WF029" -Description "Platform adapters do not duplicate canonical workflow definitions" -Passed (-not $adapterHasCanonicalDefinitions) -Evidence $(if ($adapterHasCanonicalDefinitions) { "Canonical definition found in adapter" } else { "Adapters contain bindings only" })
$results += Assert-Contains -Text $codexAdapter -Pattern 'runtime:\s*codex_subagents' -Id "WF030" -Description "Codex adapter maps execution to Codex subagents"
$results += Assert-Contains -Text $copilotAdapter -Pattern 'runtime:\s*vscode_custom_agents' -Id "WF031" -Description "Copilot adapter maps execution to VS Code custom agents"
$results += Assert-Contains -Text $agents -Pattern 'automatically use AI Team for engineering work' -Id "WF032" -Description "AGENTS.md activates AI Team for ordinary engineering prompts"

# ── v5.2 execution-discipline / skill-library checks ──────────────────────
$results += Assert-Contains -Text $workflow -Pattern '(?m)^skill_library:' -Id "WF033" -Description "skill_library map section exists"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^execution_discipline:' -Id "WF034" -Description "execution_discipline section exists"
$results += Assert-Contains -Text $workflow -Pattern 'max_rounds:\s*5' -Id "WF035" -Description "fix_loop max_rounds is capped at 5"
$results += Assert-Contains -Text $workflow -Pattern 'path_pattern:\s*\.ai-team/runtime/work/\{plan-slug\}/progress\.md' -Id "WF036" -Description "progress_ledger path pattern is wired"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^\s*model_selection:' -Id "WF037" -Description "model_selection block exists"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^\s*review_severity:' -Id "WF038" -Description "review_severity block exists"
$results += Assert-Contains -Text $workflow -Pattern 'silent_discard_forbidden:\s*true' -Id "WF039" -Description "fix_loop forbids silent discard of findings"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^\s*session_start_hook:' -Id "WF040" -Description "session_start_hook is documented in hooks section"
$results += Assert-PathExists -Path (Join-Path $RepoRoot '.ai-team/skills/using-ai-team/SKILL.md') -Id "WF041" -Description "using-ai-team bootstrap skill file exists"
$results += Assert-PathExists -Path (Join-Path $RepoRoot '.github/hooks/session-start.json') -Id "WF042" -Description "Session-start hook file exists"
$results += Assert-PathExists -Path (Join-Path $RepoRoot '.ai-team/runtime/scripts/Invoke-SessionStartHook.ps1') -Id "WF043" -Description "Session-start hook script exists"
$results += Assert-PathExists -Path (Join-Path $RepoRoot '.ai-team/runtime/scripts/Initialize-PlanWorkspace.ps1') -Id "WF044" -Description "Initialize-PlanWorkspace.ps1 exists"
$results += Assert-PathExists -Path (Join-Path $RepoRoot '.ai-team/runtime/scripts/Write-ProgressLedger.ps1') -Id "WF045" -Description "Write-ProgressLedger.ps1 exists"
$results += Assert-PathExists -Path (Join-Path $RepoRoot '.ai-team/runtime/scripts/New-TaskBrief.ps1') -Id "WF046" -Description "New-TaskBrief.ps1 exists"
$results += Assert-PathExists -Path (Join-Path $RepoRoot '.ai-team/runtime/scripts/New-ReviewPackage.ps1') -Id "WF047" -Description "New-ReviewPackage.ps1 exists"
$results += Assert-Contains -Text $agents -Pattern '## Session Bootstrap' -Id "WF048" -Description "AGENTS.md documents the Session Bootstrap fallback"
$results += Assert-Contains -Text $agents -Pattern 'Do not create, edit, delete, move, format, generate, stage, commit' -Id "WF072" -Description "AGENTS.md blocks mutation before PLAN GATE approval"
$hotfixDirectImplementation = [regex]::IsMatch($workflow, 'hotfix_plan[\s\S]{0,2500}hotfix_implementation[\s\S]{0,500}condition:\s*"[^\"]*user_choice\s*==\s*EXPEDITED')
$results += New-Result -Id "WF073" -Description "Expedited hotfixes still require PLAN GATE approval" -Passed (-not $hotfixDirectImplementation) -Evidence $(if ($hotfixDirectImplementation) { "Expedited route bypasses approval" } else { "All hotfix implementations depend on approval" })
$results += Assert-Contains -Text $codexAdapter -Pattern '(?m)^version:\s*"5\.2\.0"' -Id "WF049" -Description "Codex adapter version is 5.2.0"
$results += Assert-Contains -Text $copilotAdapter -Pattern '(?m)^version:\s*"5\.2\.0"' -Id "WF050" -Description "Copilot adapter version is 5.2.0"
$results += Assert-Contains -Text $agents -Pattern 'authoritative automatic pickup path' -Id "WF051" -Description "AGENTS.md is the authoritative Codex activation path"
$results += Assert-Contains -Text $codexAdapter -Pattern 'authoritative_activation_path:\s*AGENTS\.md' -Id "WF052" -Description "Codex adapter binds authoritative activation to AGENTS.md"
$results += Assert-Contains -Text $workflow -Pattern 'reliability:\s*best_effort' -Id "WF053" -Description "Session hook reliability is explicitly best-effort"
$results += Assert-Contains -Text $sessionHook -Pattern 'authoritative automatic pickup path is AGENTS\.md' -Id "WF054" -Description "Session hook defers activation authority to AGENTS.md"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^\s*capacity_aware_subagent_dispatch:\s*$' -Id "WF055" -Description "Capacity-aware subagent dispatch contract exists"
$results += Assert-Contains -Text $workflow -Pattern 'max_concurrent_subagents:\s*runtime_available_capacity' -Id "WF056" -Description "Subagent dispatch uses live runtime capacity"
$results += Assert-Contains -Text $workflow -Pattern 'overflow_strategy:\s*sequential_batches_with_fan_in' -Id "WF057" -Description "Capacity overflow uses sequential batches with fan-in"
$results += Assert-Contains -Text $workflow -Pattern 'mandatory_roles:\s*\[security_engineer\]' -Id "WF058" -Description "Security remains mandatory in the smallest roster"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^pre_plan_cache_exception:' -Id "WF059" -Description "Pre-plan cache exception is explicitly bounded"
$results += Assert-Contains -Text $workflow -Pattern 'allowed_paths:\s*\[\.ai-team/runtime/context/, \.ai-team/runtime/work/\]' -Id "WF060" -Description "Only exact runtime cache paths may be initialized pre-plan"
$results += Assert-Contains -Text $workflow -Pattern 'product_or_project_source_mutations_forbidden:\s*true' -Id "WF061" -Description "Pre-plan product and project source mutations remain forbidden"
$results += Assert-Contains -Text $gitignore -Pattern '(?m)^\.ai-team/runtime/context/\s*$' -Id "WF062" -Description "Runtime context cache is ignored"
$results += Assert-Contains -Text $gitignore -Pattern '(?m)^\.ai-team/runtime/work/\s*$' -Id "WF063" -Description "Runtime work cache is ignored"
$results += Assert-Contains -Text $workflow -Pattern '(?m)^codex_runtime_smoke_test:' -Id "WF064" -Description "Live Codex runtime smoke test exists"
$results += Assert-Contains -Text $workflow -Pattern 'trigger_phrase:\s*"test ai-team codex runtime"' -Id "WF065" -Description "Live Codex runtime smoke test has an explicit trigger"
$results += Assert-Contains -Text $workflow -Pattern 'minimum_read_only_subagents:\s*2' -Id "WF066" -Description "Live Codex smoke dispatches at least two read-only subagents"
$results += Assert-Contains -Text $workflow -Pattern 'security_engineer_required:\s*true' -Id "WF067" -Description "Live Codex smoke requires security participation"
$results += Assert-Contains -Text $workflow -Pattern 'no_workspace_writes:\s*true' -Id "WF068" -Description "Live Codex smoke prohibits workspace writes"
$results += Assert-Contains -Text $workflow -Pattern 'wait_for_all_dispatched_subagents:\s*true' -Id "WF069" -Description "Live Codex smoke waits for all dispatched subagents"
$results += Assert-Contains -Text $workflow -Pattern 'fan_in_owner:\s*primary_codex_agent' -Id "WF070" -Description "Live Codex smoke requires primary-agent fan-in"
$promptFiles = Get-ChildItem -LiteralPath (Join-Path $RepoRoot ".ai-team") -Filter "*.prompt.md" -File
$platformBoundPrompt = @($promptFiles | Where-Object { (Get-Content -LiteralPath $_.FullName -Raw) -match 'GitHub Copilot (multi-agent engineering team|workflows)' })
$results += New-Result -Id "WF071" -Description "Role prompt identities are platform-neutral" -Passed ($platformBoundPrompt.Count -eq 0) -Evidence $(if ($platformBoundPrompt.Count -eq 0) { "No role prompt identity names a client platform" } else { "Platform-bound prompts: $($platformBoundPrompt.Name -join ', ')" })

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

$outputFull = if ([System.IO.Path]::IsPathRooted($OutputPath)) {
    [System.IO.Path]::GetFullPath($OutputPath)
}
else {
    Join-Path $RepoRoot $OutputPath
}
$outputDir = Split-Path -Parent $outputFull
if (-not (Test-Path -LiteralPath $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

$report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $outputFull -Encoding UTF8

Write-Host "Workflow contract checks: $passed/$total passed ($coverage%)"

if (-not $report.threshold_passed) {
    throw "Workflow contract coverage below threshold: $coverage% < 90%"
}
