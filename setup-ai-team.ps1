param(
    [Parameter(Mandatory = $true)]
    [string]$TargetProjectPath,

    [string]$SourceAiTeamPath = $PSScriptRoot,

    [switch]$CreateMcpTemplate,

    [switch]$Force,

    [switch]$SkipArchitectureScaffold
)

$ErrorActionPreference = "Stop"

function Write-Info {
    param([string]$Message)
    Write-Host "[ai-team-setup] $Message"
}

function Ensure-Directory {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path | Out-Null
    }
}

function Write-TemplateFile {
    param(
        [string]$Path,
        [string]$Content,
        [switch]$Overwrite
    )

    if ($Overwrite -or -not (Test-Path -LiteralPath $Path)) {
        Set-Content -Path $Path -Value $Content -Encoding UTF8
    }
}

function Set-ManagedTextBlock {
    param(
        [string]$Path,
        [string]$BeginMarker,
        [string]$EndMarker,
        [string]$ManagedContent
    )

    $managedBlock = "$BeginMarker`r`n$($ManagedContent.Trim())`r`n$EndMarker"
    $existing = if (Test-Path -LiteralPath $Path) { Get-Content -LiteralPath $Path -Raw } else { "" }
    $pattern = "(?s)$([regex]::Escape($BeginMarker)).*?$([regex]::Escape($EndMarker))"

    if ([regex]::IsMatch($existing, $pattern)) {
        $updated = [regex]::Replace($existing, $pattern, [System.Text.RegularExpressions.MatchEvaluator]{ param($match) $managedBlock })
    }
    elseif ([string]::IsNullOrWhiteSpace($existing)) {
        $updated = "$managedBlock`r`n"
    }
    else {
        $updated = "$($existing.TrimEnd())`r`n`r`n$managedBlock`r`n"
    }

    Set-Content -LiteralPath $Path -Value $updated -Encoding UTF8 -NoNewline
}

if (-not (Test-Path -LiteralPath $SourceAiTeamPath)) {
    throw "SourceAiTeamPath not found: $SourceAiTeamPath"
}

$sourceCorePath = Join-Path $SourceAiTeamPath "ai-team"
if (-not (Test-Path -LiteralPath $sourceCorePath)) {
    $sourceCorePath = $SourceAiTeamPath
}

$requiredSourceFiles = @(
    "TECH_LEAD.prompt.md",
    "REPO_ANALYST.prompt.md",
    "SECURITY_ENGINEER.prompt.md",
    "SENIOR_ARCHITECT.prompt.md",
    "PRINCIPAL_ENGINEER.prompt.md",
    "SENIOR_QA_ARCHITECT.prompt.md",
    "SENIOR_DEV.prompt.md",
    "SENIOR_UI_UX_ENGINEER.prompt.md",
    "PERFORMANCE_ENGINEER.prompt.md",
    "INFRASTRUCTURE_ENGINEER.prompt.md",
    "WORKFLOW.yaml",
    "WORKFLOW.codex.yaml",
    "WORKFLOW.github-copilot.yaml"
)

foreach ($file in $requiredSourceFiles) {
    $fullPath = Join-Path $sourceCorePath $file
    if (-not (Test-Path -LiteralPath $fullPath)) {
        throw "Required ai-team file missing in source: $file"
    }
}

$sourceSkillsPath = Join-Path $sourceCorePath "skills"
if (-not (Test-Path -LiteralPath $sourceSkillsPath)) {
    throw "Required ai-team skills library missing in source: skills/"
}

$targetProjectFull = [System.IO.Path]::GetFullPath($TargetProjectPath)
$targetAiTeamPath = Join-Path $targetProjectFull "ai-team"
$targetDocsPath = Join-Path $targetAiTeamPath "docs"
$targetRuntimePath = Join-Path $targetAiTeamPath "runtime"
$targetRuntimeContextPath = Join-Path $targetRuntimePath "context"
$targetRuntimeScriptsPath = Join-Path $targetRuntimePath "scripts"
$targetRuntimePoliciesPath = Join-Path $targetRuntimePath "policies"
$targetRuntimeOverridesPath = Join-Path $targetRuntimePath "overrides"
$targetRuntimeTemplatesPath = Join-Path $targetRuntimePath "templates"
$targetPlanGateStatePath = Join-Path $targetRuntimePath "plan-gate-state.json"
$targetArchitectureRoot = Join-Path $targetAiTeamPath "architecture"
$targetArchitectureAdrPath = Join-Path $targetArchitectureRoot "adr"
$targetRunbooksPath = Join-Path $targetAiTeamPath "runbooks"
$targetBootstrapPath = Join-Path $targetAiTeamPath "bootstrap-next-steps.md"
$targetAgentsInstructionsPath = Join-Path $targetProjectFull "AGENTS.md"
$targetGithubPath = Join-Path $targetProjectFull ".github"
$targetGithubAgentsPath = Join-Path $targetGithubPath "agents"
$targetGithubHooksPath = Join-Path $targetGithubPath "hooks"
$targetVsCodePath = Join-Path $targetProjectFull ".vscode"

$sourceGithubAgentsPath = Join-Path $SourceAiTeamPath ".github" "agents"
$sourceGithubHooksPath = Join-Path $SourceAiTeamPath ".github" "hooks"
$sourceAutomationPath = Join-Path $sourceCorePath "runtime" "scripts"
if (-not (Test-Path -LiteralPath $sourceAutomationPath)) {
    $sourceAutomationPath = Join-Path $SourceAiTeamPath "scripts" "automation"
}

Ensure-Directory -Path $targetProjectFull
Ensure-Directory -Path $targetAiTeamPath
Ensure-Directory -Path $targetDocsPath
Ensure-Directory -Path $targetRuntimePath
Ensure-Directory -Path $targetRuntimeContextPath
Ensure-Directory -Path $targetRuntimeScriptsPath
Ensure-Directory -Path $targetGithubPath
Ensure-Directory -Path $targetGithubAgentsPath
Ensure-Directory -Path $targetGithubHooksPath
if ($CreateMcpTemplate) {
    Ensure-Directory -Path $targetVsCodePath
}

$targetContextReadmePath = Join-Path $targetRuntimeContextPath "README.md"
$targetContextManifestPath = Join-Path $targetRuntimeContextPath "ai-team-context-manifest.md"

$contextReadme = @"
# ai-team Context Store

This folder holds the durable, project-local context generated by ai-team.

## Architecture

- `ai-team/runtime/context/{project}/` is the canonical storage location for per-project context.
- `meta.yaml` marks a project context as initialized.
- `base/` contains repo-structure, git-history, and PR guardrails.
- Role folders such as `architect/`, `engineer/`, `qa/`, `dev/`, and `security/` contain specialist context extensions.

## Refresh Commands

- `refresh ai-team context` — rebuild base and specialist context for all projects.
- `refresh security context` — refresh security-only context.
- `show ai-team context` — list the current context files and timestamps.

## Verification

Run `test ai-team workflow` in Codex or Copilot chat to confirm the workflow contract is active.
"@

$contextManifest = @"
# ai-team Context Manifest

## Generated By

- Setup command: Setup-AITeam
- Target project: $targetProjectFull
- Architecture scaffold: $(-not $SkipArchitectureScaffold)
- MCP template requested: $CreateMcpTemplate

## Project-Local Context Layout

- ai-team/runtime/context/README.md
- ai-team/runtime/context/ai-team-context-manifest.md
- ai-team/runtime/context/{project}/meta.yaml
- ai-team/runtime/context/{project}/base/repo-structure.md
- ai-team/runtime/context/{project}/base/git-history-summary.md
- ai-team/runtime/context/{project}/base/pr-guardrails.md
- ai-team/runtime/context/{project}/architect/architecture-context.md
- ai-team/runtime/context/{project}/engineer/technical-context.md
- ai-team/runtime/context/{project}/qa/qa-context.md
- ai-team/runtime/context/{project}/dev/dev-context.md
- ai-team/runtime/context/{project}/security/security-context.md
- AGENTS.md
- ai-team/WORKFLOW.yaml
- ai-team/WORKFLOW.codex.yaml
- ai-team/WORKFLOW.github-copilot.yaml
- .github/agents/*.agent.md
- .github/hooks/*.json
- ai-team/runtime/plan-gate-state.json
- ai-team/runtime/scripts/Invoke-PlanGateHook.ps1
- ai-team/runtime/scripts/Set-PlanGateState.ps1
- ai-team/bootstrap-next-steps.md
"@

$planGateStateTemplate = @"
{
    "approved": false,
    "plan_status": "pending",
    "security_sign_off": "REVIEW_REQUIRED",
    "approved_by": "",
    "approved_at": null,
    "notes": ""
}
"@

Write-TemplateFile -Path $targetContextReadmePath -Content $contextReadme -Overwrite:$Force
Write-TemplateFile -Path $targetContextManifestPath -Content $contextManifest -Overwrite:$Force
Write-TemplateFile -Path $targetPlanGateStatePath -Content $planGateStateTemplate -Overwrite:$Force

if (-not $SkipArchitectureScaffold) {
        Ensure-Directory -Path $targetArchitectureRoot
        Ensure-Directory -Path $targetArchitectureAdrPath
        Ensure-Directory -Path $targetRunbooksPath
    Ensure-Directory -Path $targetRuntimePoliciesPath
    Ensure-Directory -Path $targetRuntimeOverridesPath
    Ensure-Directory -Path $targetRuntimeTemplatesPath

        $projectStructureTemplatePath = Join-Path $targetArchitectureRoot "PROJECT_STRUCTURE.md"
        $projectStructureTemplate = @"
# Scalable AI-Agent Project Structure

## Recommended Workspace Layout

```text
<workspace-root>/
    .github/
        copilot-instructions.md
        agents/
        hooks/
    .vscode/
        mcp.json
    ai-team/
        *.prompt.md
        WORKFLOW.yaml
        WORKFLOW.codex.yaml
        WORKFLOW.github-copilot.yaml
        docs/
        architecture/
            adr/
        runbooks/
        runtime/
            context/
            scripts/
            policies/
            overrides/
            templates/
```

## Layers

- `ai-team/WORKFLOW.yaml`: platform-neutral orchestration contract and single source of truth
- `ai-team/WORKFLOW.codex.yaml`: thin Codex runtime adapter
- `ai-team/WORKFLOW.github-copilot.yaml`: thin GitHub Copilot runtime adapter
- `AGENTS.md`: Codex automatic-activation instructions with a setup-managed block
- `ai-team/runtime/`: plan-gate state, context cache, runtime scripts, and optional local policy overlays
- `.github/agents/`: VS Code custom agents for the 4-phase backbone and advisors
- `.github/hooks/`: deterministic governance hooks
- `ai-team/architecture/`: architecture references and ADR records
- `ai-team/runbooks/`: operational runbooks for the packaged ai-team install
"@

        $adrTemplatePath = Join-Path $targetArchitectureAdrPath "0001-ai-team-workspace-architecture.md"
        $adrTemplate = @"
# ADR-0001: Shared AI-Team Workspace Architecture

## Status
Accepted

## Context
The workspace contains one or more interconnected projects that need consistent AI-agent orchestration.

## Decision
Use a packaged ai-team folder with per-project context and plan-gate runtime state under `ai-team/runtime/`.

## Consequences
- Consistent planning and guardrails across projects
- Faster onboarding for new repositories
- Centralized workflow and easier governance
"@

        $runbookTemplatePath = Join-Path $targetRunbooksPath "AI_TEAM_OPERATIONS.md"
        $runbookTemplate = @"
# AI Team Operations Runbook

## Daily Operations
1. `test ai-team workflow`
2. `show ai-team context`
3. Execute planned tasks with PLAN GATE approval flow

## Weekly Hygiene
1. `refresh ai-team context`
2. Review `ai-team/runtime/context/` freshness and plan-gate state
3. Rotate/update MCP credentials if needed
"@

    $policiesTemplatePath = Join-Path $targetRuntimePoliciesPath "AGENT_GUARDRAILS.md"
        $policiesTemplate = @"
# Agent Guardrails

- Keep changes scoped and reversible.
- Enforce PLAN GATE before implementation.
- Security sign-off required for all implementation plans.
- Capture evidence paths inside the ai-team package wherever practical.
"@

    $overridesTemplatePath = Join-Path $targetRuntimeOverridesPath "README.md"
        $overridesTemplate = @"
# Agent Overrides

Use this folder for workspace-specific prompt fragments or role adjustments.
Do not modify core ai-team files unless changes are intended for all projects.
"@

        Write-TemplateFile -Path $projectStructureTemplatePath -Content $projectStructureTemplate -Overwrite:$Force
        Write-TemplateFile -Path $adrTemplatePath -Content $adrTemplate -Overwrite:$Force
        Write-TemplateFile -Path $runbookTemplatePath -Content $runbookTemplate -Overwrite:$Force
        Write-TemplateFile -Path $policiesTemplatePath -Content $policiesTemplate -Overwrite:$Force
        Write-TemplateFile -Path $overridesTemplatePath -Content $overridesTemplate -Overwrite:$Force
}

$filesToCopy = @(
    "*.prompt.md",
    "WORKFLOW*.yaml",
    "README.md"
)

foreach ($pattern in $filesToCopy) {
    $sourcePatternPath = Join-Path $sourceCorePath $pattern
    if ($Force) {
        Copy-Item -Path $sourcePatternPath -Destination $targetAiTeamPath -Force
    }
    else {
        Get-ChildItem -Path $sourcePatternPath | ForEach-Object {
            $destinationPath = Join-Path $targetAiTeamPath $_.Name
            if (-not (Test-Path -LiteralPath $destinationPath)) {
                Copy-Item -Path $_.FullName -Destination $destinationPath
            }
        }
    }
}

if (Test-Path -LiteralPath $sourceGithubAgentsPath) {
    if ($Force) {
        Copy-Item -Path (Join-Path $sourceGithubAgentsPath "*") -Destination $targetGithubAgentsPath -Force
    }
    else {
        Get-ChildItem -Path $sourceGithubAgentsPath -File | ForEach-Object {
            $destinationPath = Join-Path $targetGithubAgentsPath $_.Name
            if (-not (Test-Path -LiteralPath $destinationPath)) {
                Copy-Item -Path $_.FullName -Destination $destinationPath
            }
        }
    }
}

if (Test-Path -LiteralPath $sourceGithubHooksPath) {
    if ($Force) {
        Copy-Item -Path (Join-Path $sourceGithubHooksPath "*") -Destination $targetGithubHooksPath -Force
    }
    else {
        Get-ChildItem -Path $sourceGithubHooksPath -File | ForEach-Object {
            $destinationPath = Join-Path $targetGithubHooksPath $_.Name
            if (-not (Test-Path -LiteralPath $destinationPath)) {
                Copy-Item -Path $_.FullName -Destination $destinationPath
            }
        }
    }
}

if (Test-Path -LiteralPath $sourceAutomationPath) {
    if ($Force) {
        Copy-Item -Path (Join-Path $sourceAutomationPath "*") -Destination $targetRuntimeScriptsPath -Force
    }
    else {
        Get-ChildItem -Path $sourceAutomationPath -File | ForEach-Object {
            $destinationPath = Join-Path $targetRuntimeScriptsPath $_.Name
            if (-not (Test-Path -LiteralPath $destinationPath)) {
                Copy-Item -Path $_.FullName -Destination $destinationPath
            }
        }
    }
}

$sourceDocsPath = Join-Path $SourceAiTeamPath "docs"
if (Test-Path -LiteralPath $sourceDocsPath) {
    if ($Force) {
        Copy-Item -Path (Join-Path $sourceDocsPath "*") -Destination $targetDocsPath -Recurse -Force
    }
    else {
        Get-ChildItem -Path $sourceDocsPath -File | ForEach-Object {
            $destinationPath = Join-Path $targetDocsPath $_.Name
            if (-not (Test-Path -LiteralPath $destinationPath)) {
                Copy-Item -Path $_.FullName -Destination $destinationPath
            }
        }
    }
}

$targetSkillsPath = Join-Path $targetAiTeamPath "skills"
Ensure-Directory -Path $targetSkillsPath
if (Test-Path -LiteralPath $sourceSkillsPath) {
    if ($Force) {
        Copy-Item -Path (Join-Path $sourceSkillsPath "*") -Destination $targetSkillsPath -Recurse -Force
    }
    else {
        Get-ChildItem -Path $sourceSkillsPath -Directory | ForEach-Object {
            $destinationSkillDir = Join-Path $targetSkillsPath $_.Name
            if (-not (Test-Path -LiteralPath $destinationSkillDir)) {
                Copy-Item -Path $_.FullName -Destination $destinationSkillDir -Recurse
            }
        }
    }
}

$copilotInstructionsPath = Join-Path $targetGithubPath "copilot-instructions.md"
if ($Force -or -not (Test-Path -LiteralPath $copilotInstructionsPath)) {
    $copilotTemplate = @'
# GitHub Copilot Workspace Instructions

## Workspace
[Describe your workspace: purpose, tech stack, and connected repos]

## AI Team Activation
For every engineering request in this workspace, use ai-team as the default orchestration contract.
Load the GitHub Copilot adapter from `ai-team/WORKFLOW.github-copilot.yaml`, then follow the single canonical workflow in `ai-team/WORKFLOW.yaml`.
At session start, and after any context compaction, apply `ai-team/skills/using-ai-team/SKILL.md` — check `ai-team/skills/` for a relevant skill before any response.
Always consult the project-local context under `ai-team/runtime/context/` before planning or implementation.
When ai-team context is stale or missing, run the refresh flow before proceeding.

## Compliance Framework
COMPLIANCE_FRAMEWORKS:
  GDPR: false
    HIPAA: false
  PCI-DSS: false
  SOC2: false

## Team Profile
TEAM_MATURITY: Mid
TEAM_STRENGTHS: []
TEAM_WEAKNESSES: []
'@
    Set-Content -Path $copilotInstructionsPath -Value $copilotTemplate -Encoding UTF8
}

$agentsBeginMarker = "<!-- BEGIN AI-TEAM MANAGED BLOCK -->"
$agentsEndMarker = "<!-- END AI-TEAM MANAGED BLOCK -->"
$agentsManagedContent = @'
# AI Team — Codex Project Instructions

## Automatic activation

- When `ai-team/WORKFLOW.codex.yaml` exists, automatically use AI Team for engineering work: bugs, stories, tasks, features, refactoring, hotfixes, architecture, code review, testing, security, performance, infrastructure, and UI/UX changes.
- Do not require the user to mention AI Team. A normal engineering request is sufficient.
- Answer non-engineering conversation and explanation-only questions normally without starting the multi-agent workflow.

## Canonical contract

1. Read `ai-team/WORKFLOW.codex.yaml` for Codex-specific activation and execution bindings.
2. Read `ai-team/WORKFLOW.yaml` as the only canonical source for work classification, role routing, gates, prompts, and completion rules.
3. Load only the relevant role prompts named in the canonical `prompt_sources` map.
4. Consult `ai-team/runtime/context/` before planning or implementation; initialize or refresh it when required by the canonical lifecycle rules.

Do not copy, reconstruct, or independently reinterpret the canonical workflow inside this file.

## Orchestration

- Classify the engineering request using the canonical workflow and select the smallest sufficient roster.
- Delegate independent, read-heavy analysis to Codex subagents using the roles and prompt sources selected by the workflow.
- Give every subagent a concrete bounded task, wait for all dispatched agents, and synthesize their findings in the primary chat.
- Keep write ownership explicit and avoid parallel edits to overlapping files.
- Security sign-off is mandatory before implementation.

## Session Bootstrap

- At the start of every session, and again after any context compaction, apply `ai-team/skills/using-ai-team/SKILL.md`: check `ai-team/skills/` for a relevant skill before any response, including clarifying questions.
- Process skills (`brainstorming`, `systematic-debugging`, `writing-plans`) take priority over implementation-detail skills when both apply.

## Mandatory PLAN GATE

- Before approval, perform read-only discovery and produce the complete plan required by `ai-team/WORKFLOW.yaml`.
- Do not create, edit, delete, move, format, generate, stage, commit, or otherwise mutate project files before the user explicitly replies `approve` to the current AI Team plan.
- After presenting the PLAN GATE, stop and wait. A request to implement that has not yet approved the AI Team plan does not bypass this gate.
- If the user asks to revise the plan, update it and present a new PLAN GATE; prior approval does not carry over to a materially changed plan.

## Approved implementation and completion

- After explicit approval, implement only the approved scope.
- Run the canonical reviewer and tester phases and provide verification evidence before declaring completion.
- Never weaken the security sign-off, PLAN GATE, or verification requirements in a platform adapter.
'@
Set-ManagedTextBlock -Path $targetAgentsInstructionsPath -BeginMarker $agentsBeginMarker -EndMarker $agentsEndMarker -ManagedContent $agentsManagedContent

$mcpPath = Join-Path $targetVsCodePath "mcp.json"
if ($CreateMcpTemplate -and ($Force -or -not (Test-Path -LiteralPath $mcpPath))) {
    $mcpTemplate = @"
{
  "mcpServers": {
    "github": {
      "type": "http",
      "url": "https://api.githubcopilot.com/mcp/"
    },
    "sonarqube": {
      "command": "npx",
      "args": ["-y", "sonarqube-mcp-server@latest"],
      "env": {
        "SONARQUBE_URL": "https://your-sonarqube-url",
        "SONARQUBE_TOKEN": "your-token"
      }
    }
  }
}
"@
    Set-Content -Path $mcpPath -Value $mcpTemplate -Encoding UTF8
}

$prepPath = Join-Path $targetProjectFull "ai-team-bootstrap-next-steps.md"
$prepPath = $targetBootstrapPath
$prepContent = @"
# AI Team Bootstrap Next Steps

Run these commands in Codex or VS Code Copilot chat:

1. test ai-team workflow
2. refresh ai-team context
3. show ai-team context
4. open ai-team/runtime/context/README.md

Recommended runtime by client:

- Codex: ordinary engineering prompts activate AI Team automatically through the managed block in `AGENTS.md`; `ai-team/WORKFLOW.codex.yaml` binds Codex subagents to `ai-team/WORKFLOW.yaml` and preserves the mandatory PLAN GATE.
- VS Code Copilot Chat: `ai-team/WORKFLOW.github-copilot.yaml` binds the same canonical workflow to the custom agents and `.github/hooks/plan-gate.json`.
- GitHub Copilot on github.com: use the GitHub Copilot adapter plus `ai-team/WORKFLOW.yaml` as a manual orchestration contract because repository-local custom agents and hooks are not executed there.
- GitHub CLI: use `gh` for PR/review/checks and `pwsh -ExecutionPolicy Bypass -File .\scripts\ci\Invoke-CiVerification.ps1 -RepoRoot .` for verification around the same workflow.

Then describe your first real task:

- [TASK] <your task>
- [BUG] <your bug>
- [STORY] <your story>
- [REFACTOR] <your refactor task>
- [HOTFIX] <your emergency fix>

Expected preparation outcome:

- workflow health PASS
- context initialized under ai-team/runtime/context/
- role-specific context files created
- project-local context README created
- optional ai-team internal architecture scaffold created (unless skipped)
- client runtime selected with the right support model
"@
Set-Content -Path $prepPath -Value $prepContent -Encoding UTF8

Write-Info "Setup completed."
Write-Info "Target project: $targetProjectFull"
Write-Info "AI Team files: $targetAiTeamPath"
Write-Info "Codex instructions: $targetAgentsInstructionsPath"
Write-Info "Copilot instructions: $copilotInstructionsPath"
Write-Info "Context folder: $targetRuntimeContextPath"
if ($CreateMcpTemplate) {
    Write-Info "MCP template: $mcpPath"
}
if (-not $SkipArchitectureScaffold) {
    Write-Info "Architecture scaffold: enabled (ai-team/architecture, ai-team/runbooks, ai-team/runtime/policies, ai-team/runtime/overrides, ai-team/runtime/templates)"
}
else {
    Write-Info "Architecture scaffold: skipped"
}
Write-Info "Preparation guide: $prepPath"
Write-Info "Next: Open the target project in Codex or VS Code and run 'test ai-team workflow' in chat."
