Describe "Hybrid runtime scaffolding" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $agentsDir = Join-Path $repoRoot ".github" "agents"
        $hooksDir  = Join-Path $repoRoot ".github" "hooks"
        $aiTeamDir = Join-Path $repoRoot "ai-team" "runtime"
        $automDir  = Join-Path $repoRoot "ai-team" "runtime" "scripts"

        $coreAgents    = @("orchestrator", "planner", "coder", "reviewer", "tester")
        $advisorAgents = @("security-advisor", "architect-advisor", "principal-advisor",
                           "performance-advisor", "infrastructure-advisor", "uiux-advisor")
        $allAgents     = $coreAgents + $advisorAgents

        Get-Module AITeam | Remove-Module -Force -ErrorAction SilentlyContinue
        Import-Module (Join-Path $repoRoot "powershell" "AITeam" "AITeam.psd1") -Force
        function Install-HybridTestPackage {
            param([Parameter(Mandatory)][string]$Path)
            $global:AITeamHybridTarget = $Path
            $global:AITeamHybridPackage = $repoRoot
            InModuleScope AITeam {
                Invoke-AITeamTrustedTestInstall -Path $global:AITeamHybridTarget -PackageRoot $global:AITeamHybridPackage -ApproveHooks
            }
        }
    }

    Context "Agent files exist" {
        It "all 11 agent files are present" {
            foreach ($agent in $allAgents) {
                $path = Join-Path $agentsDir "$agent.agent.md"
                Test-Path -LiteralPath $path | Should -BeTrue -Because "$agent.agent.md must exist"
            }
        }
    }

    Context "Agent YAML frontmatter" {
        It "each agent file has opening and closing frontmatter markers" {
            foreach ($agent in $allAgents) {
                $path = Join-Path $agentsDir "$agent.agent.md"
                $text = Get-Content -LiteralPath $path -Raw
                ($text -match "(?s)^---(.+?)---") | Should -BeTrue -Because "$agent must have YAML frontmatter"
            }
        }

        It "each agent file has a description field" {
            foreach ($agent in $allAgents) {
                $path = Join-Path $agentsDir "$agent.agent.md"
                $text = Get-Content -LiteralPath $path -Raw
                ($text -match "(?m)^description:") | Should -BeTrue -Because "$agent must declare a description"
            }
        }

        It "each agent file has a tools field" {
            foreach ($agent in $allAgents) {
                $path = Join-Path $agentsDir "$agent.agent.md"
                $text = Get-Content -LiteralPath $path -Raw
                ($text -match "(?m)^tools:") | Should -BeTrue -Because "$agent must declare tools"
            }
        }

        It "each agent file has a body after frontmatter" {
            foreach ($agent in $allAgents) {
                $path = Join-Path $agentsDir "$agent.agent.md"
                $text = Get-Content -LiteralPath $path -Raw
                # Body = anything after the second ---
                $bodyMatch = [regex]::Match($text, "(?s)^---.*?---\s*(.+)$")
                $bodyMatch.Success | Should -BeTrue -Because "$agent must have body content"
                $bodyMatch.Groups[1].Value.Trim().Length | Should -BeGreaterThan 20 -Because "$agent body must be non-trivial"
            }
        }
    }

    Context "Invocability contract" {
        It "orchestrator is user-invocable (entry-point for end users)" {
            $path = Join-Path $agentsDir "orchestrator.agent.md"
            $text = Get-Content -LiteralPath $path -Raw
            # Must NOT contain user-invocable: false
            ($text -match "user-invocable:\s*false") | Should -BeFalse -Because "orchestrator must be user-invocable"
        }

        It "backbone non-orchestrator agents are NOT user-invocable (subagents only)" {
            $nonEntryPoints = @("planner", "coder", "reviewer", "tester")
            foreach ($agent in $nonEntryPoints) {
                $path = Join-Path $agentsDir "$agent.agent.md"
                $text = Get-Content -LiteralPath $path -Raw
                ($text -match "user-invocable:\s*false") | Should -BeTrue -Because "$agent must be user-invocable: false"
            }
        }

        It "all advisor agents are NOT user-invocable (subagents only)" {
            foreach ($agent in $advisorAgents) {
                $path = Join-Path $agentsDir "$agent.agent.md"
                $text = Get-Content -LiteralPath $path -Raw
                ($text -match "user-invocable:\s*false") | Should -BeTrue -Because "$agent must be user-invocable: false"
            }
        }
    }

    Context "Advisor constraint — read-only tools" {
        It "advisor agents do not have edit or execute tools (read-only reviewers)" {
            foreach ($agent in $advisorAgents) {
                $path = Join-Path $agentsDir "$agent.agent.md"
                $text = Get-Content -LiteralPath $path -Raw
                $toolsMatch = [regex]::Match($text, "(?m)^tools:\s*\[([^\]]+)\]")
                if ($toolsMatch.Success) {
                    $tools = $toolsMatch.Groups[1].Value
                    ($tools -match "\bedit\b")    | Should -BeFalse -Because "$agent advisor must not have edit tool"
                    ($tools -match "\bexecute\b") | Should -BeFalse -Because "$agent advisor must not have execute tool"
                }
            }
        }
    }

    Context "Plan-gate hook JSON" {
        It "plan-gate.json is valid JSON" {
            $path = Join-Path $hooksDir "plan-gate.json"
            Test-Path -LiteralPath $path | Should -BeTrue
            { Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -Depth 10 } | Should -Not -Throw
        }

        It "plan-gate.json has hooks.PreToolUse array" {
            $path = Join-Path $hooksDir "plan-gate.json"
            $json = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -Depth 10
            $null -ne $json.hooks | Should -BeTrue
            $null -ne $json.hooks.PreToolUse | Should -BeTrue
            $json.hooks.PreToolUse.Count | Should -BeGreaterThan 0
        }

        It "plan-gate.json PreToolUse entry has a command for windows" {
            $path = Join-Path $hooksDir "plan-gate.json"
            $json = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -Depth 10
            $entry = $json.hooks.PreToolUse[0]
            $entry.type | Should -Be "command"
            [string]::IsNullOrWhiteSpace($entry.windows) | Should -BeFalse -Because "windows command must be set (per https://code.visualstudio.com/docs/copilot/customization/hooks, windows/linux/osx are plain command strings, not nested objects)"
        }
    }

    Context "Plan-gate state JSON" {
        It "plan-gate-state.json is valid JSON" {
            $path = Join-Path $aiTeamDir "plan-gate-state.json"
            Test-Path -LiteralPath $path | Should -BeTrue
            { Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -Depth 10 } | Should -Not -Throw
        }

        It "plan-gate-state.json has required governance fields" {
            $path = Join-Path $aiTeamDir "plan-gate-state.json"
            $json = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -Depth 10
            $null -ne $json.approved         | Should -BeTrue -Because "approved field required"
            $null -ne $json.plan_status      | Should -BeTrue -Because "plan_status field required"
            $null -ne $json.security_sign_off | Should -BeTrue -Because "security_sign_off field required"
        }

        It "plan-gate-state.json ships with approved = false (no pre-approved default)" {
            $path = Join-Path $aiTeamDir "plan-gate-state.json"
            $json = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -Depth 10
            $json.approved | Should -BeFalse -Because "default state must require explicit approval"
        }
    }

    Context "Automation scripts" {
        It "Invoke-PlanGateHook.ps1 parses cleanly" {
            $path = Join-Path $automDir "Invoke-PlanGateHook.ps1"
            Test-Path -LiteralPath $path | Should -BeTrue
            $errors = $null
            [void][System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$errors)
            $errors.Count | Should -Be 0
        }

        It "Set-PlanGateState.ps1 parses cleanly" {
            $path = Join-Path $automDir "Set-PlanGateState.ps1"
            Test-Path -LiteralPath $path | Should -BeTrue
            $errors = $null
            [void][System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$errors)
            $errors.Count | Should -Be 0
        }

        It "Set-PlanGateState.ps1 accepts approved PlanStatus and writes valid JSON" {
            $path = Join-Path $automDir "Set-PlanGateState.ps1"
            $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-test-$(New-Guid)"
            New-Item -ItemType Directory -Path $tmpDir | Out-Null
            $innerDir = Join-Path $tmpDir "ai-team" "runtime"
            New-Item -ItemType Directory -Path $innerDir | Out-Null
            try {
                Push-Location $tmpDir
                & $path -PlanStatus "approved" -SecuritySignOff "CLEAR" -ApprovedBy "test"
                $state = Get-Content -LiteralPath (Join-Path $innerDir "plan-gate-state.json") -Raw | ConvertFrom-Json
                $state.approved | Should -BeTrue
                $state.security_sign_off | Should -Be "CLEAR"
            }
            finally {
                Pop-Location
                Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It "Set-PlanGateState.ps1 ships default PlanStatus as pending (not approved)" {
            $content = Get-Content -LiteralPath (Join-Path $automDir "Set-PlanGateState.ps1") -Raw
            $content | Should -Match '\[string\]\$PlanStatus\s*=\s*"pending"'
        }
    }

    Context "Trusted package deploys hybrid runtime" {
        It "scaffolds .github/agents and .github/hooks into target project" {
            $tmpTarget = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-setup-test-$(New-Guid)"
            New-Item -ItemType Directory -Path $tmpTarget | Out-Null
            & git -C $tmpTarget init --quiet
            try {
                (Install-HybridTestPackage -Path $tmpTarget).exit_code | Should -Be 0
                Test-Path -LiteralPath (Join-Path $tmpTarget ".github" "agents") | Should -BeTrue -Because "agents dir must be created"
                Test-Path -LiteralPath (Join-Path $tmpTarget ".github" "hooks")  | Should -BeTrue -Because "hooks dir must be created"
                Test-Path -LiteralPath (Join-Path $tmpTarget "ai-team" "runtime" "plan-gate-state.json") | Should -BeTrue -Because "plan-gate state must be deployed"
                Test-Path -LiteralPath (Join-Path $tmpTarget "AGENTS.md") | Should -BeTrue -Because "Codex project instructions must be deployed"
                foreach ($workflowName in @("WORKFLOW.yaml", "WORKFLOW.codex.yaml", "WORKFLOW.github-copilot.yaml")) {
                    Test-Path -LiteralPath (Join-Path $tmpTarget "ai-team" $workflowName) | Should -BeTrue -Because "$workflowName must be deployed"
                }
            }
            finally {
                Remove-Item -LiteralPath $tmpTarget -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It "keeps the minimal install visually focused on ai-team" {
            $tmpTarget = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-setup-minimal-test-$(New-Guid)"
            New-Item -ItemType Directory -Path $tmpTarget | Out-Null
            & git -C $tmpTarget init --quiet
            try {
                (Install-HybridTestPackage -Path $tmpTarget).exit_code | Should -Be 0
                Test-Path -LiteralPath (Join-Path $tmpTarget "artifacts") | Should -BeFalse -Because "minimal installs should not create root artifacts/"
                Test-Path -LiteralPath (Join-Path $tmpTarget "scripts") | Should -BeFalse -Because "minimal installs should not create root scripts/"
                Test-Path -LiteralPath (Join-Path $tmpTarget ".ai-team") | Should -BeFalse -Because "minimal installs should not create root .ai-team/"
                Test-Path -LiteralPath (Join-Path $tmpTarget "ai-team-bootstrap-next-steps.md") | Should -BeFalse -Because "bootstrap guidance should live inside ai-team/"
                Test-Path -LiteralPath (Join-Path $tmpTarget "ai-team" "runtime" "harness-manifest.json") | Should -BeTrue -Because "verified runtime assets should live inside ai-team/"
            }
            finally {
                Remove-Item -LiteralPath $tmpTarget -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It "deploys orchestrator and backbone agents into .github/agents/" {
            $tmpTarget = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-setup-agents-test-$(New-Guid)"
            New-Item -ItemType Directory -Path $tmpTarget | Out-Null
            & git -C $tmpTarget init --quiet
            try {
                (Install-HybridTestPackage -Path $tmpTarget).exit_code | Should -Be 0
                foreach ($agent in @("orchestrator", "planner", "coder", "reviewer", "tester")) {
                    $agentPath = Join-Path $tmpTarget ".github" "agents" "$agent.agent.md"
                    Test-Path -LiteralPath $agentPath | Should -BeTrue -Because "$agent.agent.md must be deployed"
                }
            }
            finally {
                Remove-Item -LiteralPath $tmpTarget -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It "deploys plan-gate hook into .github/hooks/" {
            $tmpTarget = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-setup-hooks-test-$(New-Guid)"
            New-Item -ItemType Directory -Path $tmpTarget | Out-Null
            & git -C $tmpTarget init --quiet
            try {
                (Install-HybridTestPackage -Path $tmpTarget).exit_code | Should -Be 0
                Test-Path -LiteralPath (Join-Path $tmpTarget ".github" "hooks" "plan-gate.json") | Should -BeTrue -Because "plan-gate.json must be deployed"
            }
            finally {
                Remove-Item -LiteralPath $tmpTarget -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It "preserves existing user-authored AGENTS.md instructions" {
            $tmpTarget = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-setup-agents-preserve-test-$(New-Guid)"
            New-Item -ItemType Directory -Path $tmpTarget | Out-Null
            & git -C $tmpTarget init --quiet
            try {
                $agentsPath = Join-Path $tmpTarget "AGENTS.md"
                Set-Content -LiteralPath $agentsPath -Value "# User instructions`nKeep this custom rule." -Encoding UTF8
                (Install-HybridTestPackage -Path $tmpTarget).exit_code | Should -Be 0
                $agents = Get-Content -LiteralPath $agentsPath -Raw
                $agents | Should -Match "Keep this custom rule\."
                $agents | Should -Match "BEGIN AI-TEAM MANAGED BLOCK"
                $agents | Should -Match "automatically use AI Team for engineering work"
            }
            finally {
                Remove-Item -LiteralPath $tmpTarget -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It "idempotently replaces an older managed AGENTS.md block" {
            $tmpTarget = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-setup-agents-refresh-test-$(New-Guid)"
            New-Item -ItemType Directory -Path $tmpTarget | Out-Null
            & git -C $tmpTarget init --quiet
            try {
                $agentsPath = Join-Path $tmpTarget "AGENTS.md"
                $oldBlock = @"
# User instructions
Keep this custom rule.

<!-- BEGIN AI-TEAM MANAGED BLOCK -->
STALE AI TEAM INSTRUCTIONS
<!-- END AI-TEAM MANAGED BLOCK -->
"@
                Set-Content -LiteralPath $agentsPath -Value $oldBlock -Encoding UTF8
                (Install-HybridTestPackage -Path $tmpTarget).exit_code | Should -Be 0
                (Install-HybridTestPackage -Path $tmpTarget).exit_code | Should -Be 0
                $agents = Get-Content -LiteralPath $agentsPath -Raw
                ([regex]::Matches($agents, '<!-- BEGIN AI-TEAM MANAGED BLOCK -->')).Count | Should -Be 1
                ([regex]::Matches($agents, '<!-- END AI-TEAM MANAGED BLOCK -->')).Count | Should -Be 1
                $agents | Should -Not -Match "STALE AI TEAM INSTRUCTIONS"
                $agents | Should -Match "Keep this custom rule\."
                $agents | Should -Match "WORKFLOW\.codex\.yaml"
            }
            finally {
                Remove-Item -LiteralPath $tmpTarget -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    Context "Workflow hybrid topology" {
        BeforeAll {
            $wf = Get-Content -LiteralPath (Join-Path $repoRoot "ai-team" "WORKFLOW.yaml") -Raw
            $codexAdapter = Get-Content -LiteralPath (Join-Path $repoRoot "ai-team" "WORKFLOW.codex.yaml") -Raw
            $copilotAdapter = Get-Content -LiteralPath (Join-Path $repoRoot "ai-team" "WORKFLOW.github-copilot.yaml") -Raw
        }

        It "workflow declares hybrid_topology with 4-phase backbone" {
            $wf | Should -Match "(?m)^hybrid_topology:"
            $wf | Should -Match "backbone:\s*\[planner,\s*coder,\s*reviewer,\s*tester\]"
        }

        It "canonical workflow leaves runtime binding to adapters" {
            $wf | Should -Match "runtime:\s*adapter_defined"
        }

        It "Copilot adapter wires plan-gate hook while canonical workflow owns state" {
            $copilotAdapter | Should -Match "plan_gate_hook_file:\s*\.github/hooks/plan-gate\.json"
            $wf | Should -Match "plan_gate_state_file:\s*ai-team/runtime/plan-gate-state\.json"
        }

        It "both thin adapters reference the canonical workflow" {
            $codexAdapter | Should -Match "(?m)^canonical_workflow:\s*ai-team/WORKFLOW\.yaml\s*$"
            $copilotAdapter | Should -Match "(?m)^canonical_workflow:\s*ai-team/WORKFLOW\.yaml\s*$"
        }

        It "platform adapters do not duplicate canonical flow or prompt definitions" {
            foreach ($adapter in @($codexAdapter, $copilotAdapter)) {
                $adapter | Should -Not -Match "(?m)^(bug_flow|story_flow|task_flow|refactoring_flow|hotfix_flow|prompt_sources|graph_spec|workflow_self_test):"
            }
        }

        It "Codex and Copilot adapters bind the same orchestration contract to native runtimes" {
            $codexAdapter | Should -Match "runtime:\s*codex_subagents"
            $copilotAdapter | Should -Match "runtime:\s*vscode_custom_agents"
            $codexAdapter | Should -Match "explicit_user_approval_required:\s*true"
            $copilotAdapter | Should -Match "explicit_user_approval_required:\s*true"
            $codexAdapter | Should -Match "security_sign_off_required:\s*true"
            $copilotAdapter | Should -Match "security_sign_off_required:\s*true"
        }

        It "workflow still retains all 5 work-type flows from master" {
            $wf | Should -Match "(?m)^bug_flow:"
            $wf | Should -Match "(?m)^story_flow:"
            $wf | Should -Match "(?m)^task_flow:"
            $wf | Should -Match "(?m)^refactoring_flow:"
            $wf | Should -Match "(?m)^hotfix_flow:"
        }

        It "workflow preserves PLAN GATE gates for all work types" {
            ([regex]::Matches($wf, "PLAN GATE")).Count | Should -BeGreaterOrEqual 5
        }

        It "workflow preserves security_sign_off requirement" {
            $wf | Should -Match "security_sign_off"
        }

        It "expedited hotfix analysis still stops at the hotfix approval gate" {
            $wf | Should -Match 'condition:\s*"user_choice == EXPEDITED OR user_choice == FULL_PLAN_GATE"'
            $wf | Should -Match 'depends_on:\s*\[hotfix_approval_gate\]'
            $wf | Should -Match 'condition:\s*"user_approval_received == true"'
            $wf | Should -Not -Match 'Skip full plan, deploy now'
        }

        It "workflow declares dispatch profiles for work types" {
            $wf | Should -Match "(?m)^\s*dispatch_profiles:"
            $wf | Should -Match "(?m)^\s*bug:\s*$"
            $wf | Should -Match "(?m)^\s*story:\s*$"
            $wf | Should -Match "(?m)^\s*task:\s*$"
            $wf | Should -Match "(?m)^\s*refactoring:\s*$"
            $wf | Should -Match "(?m)^\s*hotfix:\s*$"
        }

        It "workflow exposes on-demand skill refs for high-value skills" {
            $skillRefCount = ([regex]::Matches($wf, 'skill_ref:\s*docs/')).Count
            $skillRefCount | Should -BeGreaterOrEqual 4
            $wf | Should -Match "FEATURE_DEV_SKILL\.md"
            $wf | Should -Match "FRONTEND_DESIGN_SKILL\.md"
            $wf | Should -Match "PERSISTENT_MEMORY_SKILL\.md"
            $wf | Should -Match "OBSIDIAN_SKILL\.md"
        }

        It "workflow records model tiers for core and advisor agents" {
            ([regex]::Matches($wf, "model_tier:")).Count | Should -Be 11
        }

        It "all 10 source prompt paths are still referenced in prompt_sources" {
            $matches = [regex]::Matches($wf, '(?m)^\s*[a-z_]+:\s*ai-team\/[^\s]+\.prompt\.md\s*$')
            $matches.Count | Should -Be 10 -Because "all 10 role prompts must remain referenced"
        }

        It "normalizes the canonical workflow and active adapters to 5.2.0" {
            $wf | Should -Match '(?m)^version:\s*"5\.2\.0"\s*$'
            $codexAdapter | Should -Match '(?m)^version:\s*"5\.2\.0"\s*$'
            $copilotAdapter | Should -Match '(?m)^version:\s*"5\.2\.0"\s*$'
        }

        It "uses AGENTS.md as Codex's authoritative automatic pickup path" {
            $agents = Get-Content -LiteralPath (Join-Path $repoRoot "AGENTS.md") -Raw
            $agents | Should -Match 'authoritative automatic pickup path'
            $codexAdapter | Should -Match 'project_instructions:\s*AGENTS\.md'
            $codexAdapter | Should -Match 'authoritative_activation_path:\s*AGENTS\.md'
        }

        It "labels session hooks as best-effort rather than an activation guarantee" {
            $sessionHook = Get-Content -LiteralPath (Join-Path $repoRoot ".github" "hooks" "session-start.json") -Raw
            $wf | Should -Match '(?m)^\s*reliability:\s*best_effort\s*$'
            $sessionHook | Should -Match 'Best-effort SessionStart hook'
            $sessionHook | Should -Match 'authoritative automatic pickup path is AGENTS\.md'
        }

        It "keeps role prompts platform-neutral" {
            $promptPaths = [regex]::Matches($wf, '(?m)^\s*[a-z_]+:\s*(ai-team\/[^\s]+\.prompt\.md)\s*$') |
                ForEach-Object { Join-Path $repoRoot $_.Groups[1].Value }
            foreach ($promptPath in $promptPaths) {
                $prompt = Get-Content -LiteralPath $promptPath -Raw
                $prompt | Should -Not -Match 'GitHub Copilot (multi-agent engineering team|workflows)' -Because "role prompt identity must not bind to a client platform"
            }
        }

        It "batches the smallest sufficient roster by available runtime capacity" {
            $wf | Should -Match '(?m)^\s*capacity_aware_subagent_dispatch:\s*$'
            $wf | Should -Match 'roster_selection:\s*smallest_sufficient'
            $wf | Should -Match 'max_concurrent_subagents:\s*runtime_available_capacity'
            $wf | Should -Match 'overflow_strategy:\s*sequential_batches_with_fan_in'
            $wf | Should -Match 'mandatory_roles:\s*\[security_engineer\]'
            $wf | Should -Not -Match 'always_required:\s*\[senior_architect, principal_engineer, senior_qa_architect, senior_dev, security_engineer\]'
        }

        It "permits only exact ignored non-linked runtime caches before PLAN GATE approval" {
            $agents = Get-Content -LiteralPath (Join-Path $repoRoot "AGENTS.md") -Raw
            $gitignore = Get-Content -LiteralPath (Join-Path $repoRoot ".gitignore") -Raw
            $agents | Should -Match 'only exact ignored, non-linked runtime cache paths'
            $agents | Should -Match 'ai-team/runtime/context/'
            $agents | Should -Match 'ai-team/runtime/work/'
            $wf | Should -Match '(?m)^\s*pre_plan_cache_exception:\s*$'
            $wf | Should -Match 'allowed_paths:\s*\[ai-team/runtime/context/, ai-team/runtime/work/\]'
            $wf | Should -Match 'product_or_project_source_mutations_forbidden:\s*true'
            $gitignore | Should -Match '(?m)^ai-team/runtime/context/\s*$'
            $gitignore | Should -Match '(?m)^ai-team/runtime/work/\s*$'
        }

        It "defines a bounded read-only Codex runtime smoke with security and fan-in" {
            $wf | Should -Match 'trigger_phrase:\s*"test ai-team codex runtime"'
            $wf | Should -Match '(?m)^codex_runtime_smoke_test:'
            $wf | Should -Match 'minimum_read_only_subagents:\s*2'
            $wf | Should -Match 'security_engineer_required:\s*true'
            $wf | Should -Match 'no_workspace_writes:\s*true'
            $wf | Should -Match 'wait_for_all_dispatched_subagents:\s*true'
            $wf | Should -Match 'fan_in_owner:\s*primary_codex_agent'
            $wf | Should -Match 'overall_health:\s*"PASS \| PARTIAL \| FAIL"'
        }
    }
}
