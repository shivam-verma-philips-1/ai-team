param(
    [Parameter(Mandatory = $true)]
    [string]$TargetProjectPath,

    [string]$SourceAiTeamPath = $PSScriptRoot,

    [switch]$CreateMcpTemplate,

    [switch]$Force,

    [switch]$SkipArchitectureScaffold,

    [switch]$SingleFolderMode,

    [switch]$SkipOnlineGithubTemplates,

    [switch]$EnableParallelFanout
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

function Normalize-YamlIndent {
    param([string]$Content)

    $lines = $Content -split "`r?`n"
    $normalizedLines = foreach ($line in $lines) {
        if ($line -match '^( +)') {
            $indentLength = $matches[1].Length
            if ($indentLength -ge 4 -and $indentLength % 2 -eq 0) {
                (" " * [int]($indentLength / 2)) + $line.Substring($indentLength)
            }
            else {
                $line
            }
        }
        else {
            $line
        }
    }

    $normalizedLines -join "`n"
}

function Merge-DirectoryContents {
    param(
        [string]$SourcePath,
        [string]$DestinationPath
    )

    if (-not (Test-Path -LiteralPath $SourcePath)) {
        return
    }

    Ensure-Directory -Path $DestinationPath
    Get-ChildItem -LiteralPath $SourcePath -Force | ForEach-Object {
        $target = Join-Path $DestinationPath $_.Name
        if ($_.PSIsContainer) {
            Copy-Item -LiteralPath $_.FullName -Destination $target -Recurse -Force
        }
        else {
            Copy-Item -LiteralPath $_.FullName -Destination $target -Force
        }
    }
}

function Remove-IfEmpty {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        return
    }

    $entries = Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if (-not $entries -or $entries.Count -eq 0) {
        Remove-Item -LiteralPath $Path -Force
    }
}

function Migrate-LegacyRootLayoutToSingleFolder {
    param(
        [string]$TargetProjectRoot,
        [string]$TargetAiTeamRoot
    )

    $legacyArtifacts = Join-Path $TargetProjectRoot "artifacts"
    $legacyDocs = Join-Path $TargetProjectRoot "docs"
    $legacyScripts = Join-Path $TargetProjectRoot "scripts"
    $legacyControl = Join-Path $TargetProjectRoot ".ai-team"

    $newArtifacts = Join-Path $TargetAiTeamRoot "artifacts"
    $newDocs = Join-Path $TargetAiTeamRoot "docs"
    $newScripts = Join-Path $TargetAiTeamRoot "scripts"
    $newControl = Join-Path $TargetAiTeamRoot ".ai-team"

    Merge-DirectoryContents -SourcePath (Join-Path $legacyArtifacts "context") -DestinationPath (Join-Path $newArtifacts "context")
    Merge-DirectoryContents -SourcePath (Join-Path $legacyArtifacts "reports") -DestinationPath (Join-Path $newArtifacts "reports")
    Merge-DirectoryContents -SourcePath (Join-Path $legacyArtifacts "telemetry") -DestinationPath (Join-Path $newArtifacts "telemetry")

    Merge-DirectoryContents -SourcePath (Join-Path $legacyDocs "architecture") -DestinationPath (Join-Path $newDocs "architecture")
    Merge-DirectoryContents -SourcePath (Join-Path $legacyDocs "runbooks") -DestinationPath (Join-Path $newDocs "runbooks")

    Merge-DirectoryContents -SourcePath (Join-Path $legacyScripts "automation") -DestinationPath (Join-Path $newScripts "automation")

    Merge-DirectoryContents -SourcePath (Join-Path $legacyControl "policies") -DestinationPath (Join-Path $newControl "policies")
    Merge-DirectoryContents -SourcePath (Join-Path $legacyControl "overrides") -DestinationPath (Join-Path $newControl "overrides")
    Merge-DirectoryContents -SourcePath (Join-Path $legacyControl "templates") -DestinationPath (Join-Path $newControl "templates")

    $legacyPrepFile = Join-Path $TargetProjectRoot "ai-team-bootstrap-next-steps.md"
    $newPrepFile = Join-Path $TargetAiTeamRoot "ai-team-bootstrap-next-steps.md"
    if (Test-Path -LiteralPath $legacyPrepFile) {
        if (-not (Test-Path -LiteralPath $newPrepFile)) {
            Copy-Item -LiteralPath $legacyPrepFile -Destination $newPrepFile -Force
        }
        Remove-Item -LiteralPath $legacyPrepFile -Force
    }

    Remove-Item -LiteralPath (Join-Path $legacyArtifacts "context") -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $legacyArtifacts "reports") -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $legacyArtifacts "telemetry") -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $legacyDocs "architecture") -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $legacyDocs "runbooks") -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $legacyScripts "automation") -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $legacyControl "policies") -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $legacyControl "overrides") -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath (Join-Path $legacyControl "templates") -Recurse -Force -ErrorAction SilentlyContinue

    Remove-IfEmpty -Path $legacyArtifacts
    Remove-IfEmpty -Path $legacyDocs
    Remove-IfEmpty -Path $legacyScripts
    Remove-IfEmpty -Path $legacyControl
}

if (-not (Test-Path -LiteralPath $SourceAiTeamPath)) {
    throw "SourceAiTeamPath not found: $SourceAiTeamPath"
}

$promptFileNames = @(
    "TECH_LEAD.prompt.md",
    "REPO_ANALYST.prompt.md",
    "SECURITY_ENGINEER.prompt.md",
    "SENIOR_ARCHITECT.prompt.md",
    "PRINCIPAL_ENGINEER.prompt.md",
    "SENIOR_QA_ARCHITECT.prompt.md",
    "SENIOR_DEV.prompt.md",
    "SENIOR_UI_UX_ENGINEER.prompt.md",
    "PERFORMANCE_ENGINEER.prompt.md",
    "INFRASTRUCTURE_ENGINEER.prompt.md"
)

$requiredSourceFiles = @(
    "WORKFLOW.github-copilot.yaml"
)

$sourcePromptsCanonicalPath = Join-Path $SourceAiTeamPath "prompts"
$useCanonicalPromptFolder = Test-Path -LiteralPath $sourcePromptsCanonicalPath

foreach ($promptFile in $promptFileNames) {
    $promptPath = if ($useCanonicalPromptFolder) {
        Join-Path $sourcePromptsCanonicalPath $promptFile
    }
    else {
        Join-Path $SourceAiTeamPath $promptFile
    }

    if (-not (Test-Path -LiteralPath $promptPath)) {
        throw "Required ai-team prompt missing in source: $promptFile"
    }
}

foreach ($file in $requiredSourceFiles) {
    $fullPath = Join-Path $SourceAiTeamPath $file
    if (-not (Test-Path -LiteralPath $fullPath)) {
        throw "Required ai-team file missing in source: $file"
    }
}

$targetProjectFull = [System.IO.Path]::GetFullPath($TargetProjectPath)
$targetAiTeamPath = Join-Path $targetProjectFull "ai-team"
$targetPromptsPath = Join-Path $targetAiTeamPath "prompts"
$targetDocsPath = Join-Path $targetAiTeamPath "docs"
$targetGithubPath = Join-Path $targetProjectFull ".github"
$targetArtifactsPath = if ($SingleFolderMode) { Join-Path $targetAiTeamPath "artifacts\context" } else { Join-Path $targetProjectFull "artifacts\context" }
$targetVsCodePath = Join-Path $targetProjectFull ".vscode"
$targetGithubIssueTemplatePath = Join-Path $targetGithubPath "ISSUE_TEMPLATE"
$targetGithubWorkflowsPath = Join-Path $targetGithubPath "workflows"

$targetArchitectureRoot = if ($SingleFolderMode) { Join-Path $targetAiTeamPath "docs\architecture" } else { Join-Path $targetProjectFull "docs\architecture" }
$targetArchitectureAdrPath = Join-Path $targetArchitectureRoot "adr"
$targetRunbooksPath = if ($SingleFolderMode) { Join-Path $targetAiTeamPath "docs\runbooks" } else { Join-Path $targetProjectFull "docs\runbooks" }
$targetAiControlPath = if ($SingleFolderMode) { Join-Path $targetAiTeamPath ".ai-team" } else { Join-Path $targetProjectFull ".ai-team" }
$targetAiPoliciesPath = Join-Path $targetAiControlPath "policies"
$targetAiOverridesPath = Join-Path $targetAiControlPath "overrides"
$targetAiTemplatesPath = Join-Path $targetAiControlPath "templates"
$targetArtifactsTelemetryPath = if ($SingleFolderMode) { Join-Path $targetAiTeamPath "artifacts\telemetry" } else { Join-Path $targetProjectFull "artifacts\telemetry" }
$targetArtifactsReportsPath = if ($SingleFolderMode) { Join-Path $targetAiTeamPath "artifacts\reports" } else { Join-Path $targetProjectFull "artifacts\reports" }
$targetScriptsAutomationPath = if ($SingleFolderMode) { Join-Path $targetAiTeamPath "scripts\automation" } else { Join-Path $targetProjectFull "scripts\automation" }

Ensure-Directory -Path $targetProjectFull
Ensure-Directory -Path $targetAiTeamPath
Ensure-Directory -Path $targetPromptsPath
Ensure-Directory -Path $targetDocsPath
Ensure-Directory -Path $targetGithubPath
Ensure-Directory -Path $targetArtifactsPath
Ensure-Directory -Path $targetVsCodePath
Ensure-Directory -Path $targetGithubIssueTemplatePath
Ensure-Directory -Path $targetGithubWorkflowsPath

$targetContextReadmePath = Join-Path $targetArtifactsPath "README.md"
$targetContextManifestPath = Join-Path $targetArtifactsPath "ai-team-context-manifest.md"

$contextReadme = @"
# ai-team Context Store

This folder holds the durable context generated by ai-team.

## Architecture

- `context/{project}/` is the canonical storage location under this folder.
- `meta.yaml` marks a project context as initialized.
- `base/` contains repo-structure, git-history, and PR guardrails.
- Role folders such as `architect/`, `engineer/`, `qa/`, `dev/`, and `security/` contain specialist context extensions.

## Refresh Commands

- `refresh ai-team context` — rebuild base and specialist context for all projects.
- `refresh security context` — refresh security-only context.
- `show ai-team context` — list the current context files and timestamps.

## Verification

Run `test ai-team workflow` in Copilot chat to confirm the workflow contract is active.
"@

$contextManifest = @"
# ai-team Context Manifest

## Generated By

- Setup command: Setup-AITeam
- Target project: $targetProjectFull
- Architecture scaffold: $(-not $SkipArchitectureScaffold)
- MCP template requested: $CreateMcpTemplate
- Single folder mode: $SingleFolderMode

## Context Layout

- $targetArtifactsPath/README.md
- $targetArtifactsPath/ai-team-context-manifest.md
- $targetArtifactsPath/{project}/meta.yaml
- $targetArtifactsPath/{project}/base/repo-structure.md
- $targetArtifactsPath/{project}/base/git-history-summary.md
- $targetArtifactsPath/{project}/base/pr-guardrails.md
- $targetArtifactsPath/{project}/architect/architecture-context.md
- $targetArtifactsPath/{project}/engineer/technical-context.md
- $targetArtifactsPath/{project}/qa/qa-context.md
- $targetArtifactsPath/{project}/dev/dev-context.md
- $targetArtifactsPath/{project}/security/security-context.md
"@

Write-TemplateFile -Path $targetContextReadmePath -Content $contextReadme -Overwrite:$Force
Write-TemplateFile -Path $targetContextManifestPath -Content $contextManifest -Overwrite:$Force

if (-not $SkipArchitectureScaffold) {
        Ensure-Directory -Path $targetArchitectureRoot
        Ensure-Directory -Path $targetArchitectureAdrPath
        Ensure-Directory -Path $targetRunbooksPath
        Ensure-Directory -Path $targetAiControlPath
        Ensure-Directory -Path $targetAiPoliciesPath
        Ensure-Directory -Path $targetAiOverridesPath
        Ensure-Directory -Path $targetAiTemplatesPath
        Ensure-Directory -Path $targetArtifactsTelemetryPath
        Ensure-Directory -Path $targetArtifactsReportsPath
        Ensure-Directory -Path $targetScriptsAutomationPath

        $projectStructureTemplatePath = Join-Path $targetArchitectureRoot "PROJECT_STRUCTURE.md"
        $projectStructureTemplate = @"
# Scalable AI-Agent Project Structure

## Recommended Workspace Layout

```text
<workspace-root>/
    ai-team/
        prompts/
            *.prompt.md
        WORKFLOW.github-copilot.yaml
        docs/
        .ai-team/
            policies/
            overrides/
            templates/
        artifacts/
            context/
            reports/
            telemetry/
        scripts/
            automation/
    .github/
        copilot-instructions.md
        pull_request_template.md
        ONLINE_BRANCH_PROTECTION.md
        ISSUE_TEMPLATE/
            ai-team-bug.yml
            ai-team-task.yml
            ai-team-story.yml
            config.yml
        workflows/
            ai-team-pr-governance.yml
            ai-team-ci-gates.yml
            ai-team-security-scan.yml
    .vscode/
        mcp.json
```

## Layers

- `ai-team/`: orchestration contract, prompts, and workflow definitions
- `ai-team/.ai-team/`: project-local policy, overrides, and templates for agent behavior
- `ai-team/artifacts/`: generated context, evidence, and operational telemetry
- `ai-team/docs/architecture/`: architecture references and ADR records
- `ai-team/scripts/automation/`: reproducible automation entry points
- `.github/`: online issue/PR intake contracts and CI/security governance checks
"@

        $adrTemplatePath = Join-Path $targetArchitectureAdrPath "0001-ai-team-workspace-architecture.md"
        $adrTemplate = @"
# ADR-0001: Shared AI-Team Workspace Architecture

## Status
Accepted

## Context
The workspace contains one or more interconnected projects that need consistent AI-agent orchestration.

## Decision
Use an ai-team-contained package with per-project context under `ai-team/artifacts/context/` and enforce policy/override controls through `ai-team/.ai-team/`.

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
2. Review `ai-team/artifacts/reports/` and `ai-team/artifacts/telemetry/`
3. Rotate/update MCP credentials if needed
"@

        $policiesTemplatePath = Join-Path $targetAiPoliciesPath "AGENT_GUARDRAILS.md"
        $policiesTemplate = @"
# Agent Guardrails

- Keep changes scoped and reversible.
- Enforce PLAN GATE before implementation.
- Security sign-off required for all implementation plans.
- Capture evidence for verification in `artifacts/reports/`.
"@

        $overridesTemplatePath = Join-Path $targetAiOverridesPath "README.md"
        $overridesTemplate = @"
# Agent Overrides

Use this folder for workspace-specific prompt fragments or role adjustments.
Do not modify core ai-team files unless changes are intended for all projects.
"@

        $automationTemplatePath = Join-Path $targetScriptsAutomationPath "README.md"
        $automationTemplate = @"
# Automation Scripts

Place repeatable operational scripts here (context refresh helpers, report aggregation, workspace checks).
"@

        Write-TemplateFile -Path $projectStructureTemplatePath -Content $projectStructureTemplate -Overwrite:$Force
        Write-TemplateFile -Path $adrTemplatePath -Content $adrTemplate -Overwrite:$Force
        Write-TemplateFile -Path $runbookTemplatePath -Content $runbookTemplate -Overwrite:$Force
        Write-TemplateFile -Path $policiesTemplatePath -Content $policiesTemplate -Overwrite:$Force
        Write-TemplateFile -Path $overridesTemplatePath -Content $overridesTemplate -Overwrite:$Force
        Write-TemplateFile -Path $automationTemplatePath -Content $automationTemplate -Overwrite:$Force
}

$filesToCopy = @(
    "WORKFLOW.github-copilot.yaml",
    "README.md"
)

foreach ($pattern in $filesToCopy) {
    $sourcePatternPath = Join-Path $SourceAiTeamPath $pattern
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

$promptSourceRoot = if ($useCanonicalPromptFolder) { $sourcePromptsCanonicalPath } else { $SourceAiTeamPath }
if ($Force) {
    foreach ($promptFile in $promptFileNames) {
        $sourcePromptPath = Join-Path $promptSourceRoot $promptFile
        Copy-Item -Path $sourcePromptPath -Destination (Join-Path $targetPromptsPath $promptFile) -Force
    }

    # Clean up legacy root-level prompt files in target ai-team folder.
    foreach ($promptFile in $promptFileNames) {
        $legacyPromptPath = Join-Path $targetAiTeamPath $promptFile
        if (Test-Path -LiteralPath $legacyPromptPath) {
            Remove-Item -LiteralPath $legacyPromptPath -Force -ErrorAction SilentlyContinue
        }
    }
}
else {
    foreach ($promptFile in $promptFileNames) {
        $sourcePromptPath = Join-Path $promptSourceRoot $promptFile
        $destinationPromptPath = Join-Path $targetPromptsPath $promptFile
        if (-not (Test-Path -LiteralPath $destinationPromptPath)) {
            Copy-Item -Path $sourcePromptPath -Destination $destinationPromptPath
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

$copilotInstructionsPath = Join-Path $targetGithubPath "copilot-instructions.md"
if ($Force -or -not (Test-Path -LiteralPath $copilotInstructionsPath)) {
    $workflowPath = if ($SingleFolderMode) { "ai-team/WORKFLOW.github-copilot.yaml" } else { "ai-team/WORKFLOW.github-copilot.yaml" }
    $contextPath = if ($SingleFolderMode) { "ai-team/artifacts/context/" } else { "artifacts/context/" }
    $copilotTemplate = @'
# GitHub Copilot Workspace Instructions

## Workspace
[Describe your workspace: purpose, tech stack, and connected repos]

## AI Team Activation
For every engineering request in this workspace, use ai-team as the default orchestration contract.
Use ai-team workflow from `<WORKFLOW_PATH>` for bug/story/task/refactoring/hotfix requests.
Always consult the project-local context under `<CONTEXT_PATH>` before planning or implementation.
When ai-team context is stale or missing, run the refresh flow before proceeding.

## GitHub Online Mode
When work starts from GitHub issues/PRs (web or mobile), enforce this contract:
- always implement via a new branch and pull request
- never push directly to protected branches
- include test, lint, and security evidence in the PR body
- require at least one human reviewer approval before merge
- keep implementation scoped to the issue objective and acceptance criteria

Online trigger preference:
- assign the issue to GitHub Copilot coding agent
- keep follow-up clarifications in issue/PR comments

Parallel mode:
- `analysis_only` keeps planning/synthesis parallel in chat and executes implementation as a single lane.
- `analysis_plus_fanout` splits independently implementable workstreams into child issues/PR lanes.
- use `analysis_plus_fanout` only when tasks are independent and conflict risk is low.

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
    $copilotTemplate = $copilotTemplate.Replace("<WORKFLOW_PATH>", $workflowPath).Replace("<CONTEXT_PATH>", $contextPath)
    Set-Content -Path $copilotInstructionsPath -Value $copilotTemplate -Encoding UTF8
}

if (-not $SkipOnlineGithubTemplates) {
        $issueConfigPath = Join-Path $targetGithubIssueTemplatePath "config.yml"
    $quickstartTemplatePath = Join-Path $targetGithubIssueTemplatePath "ai-team-online-quickstart.yml"
    $parallelParentTemplatePath = Join-Path $targetGithubIssueTemplatePath "ai-team-parallel-parent.yml"
        $bugTemplatePath = Join-Path $targetGithubIssueTemplatePath "ai-team-bug.yml"
        $taskTemplatePath = Join-Path $targetGithubIssueTemplatePath "ai-team-task.yml"
        $storyTemplatePath = Join-Path $targetGithubIssueTemplatePath "ai-team-story.yml"
        $pullRequestTemplatePath = Join-Path $targetGithubPath "pull_request_template.md"
        $prGovernanceWorkflowPath = Join-Path $targetGithubWorkflowsPath "ai-team-pr-governance.yml"
        $ciGatesWorkflowPath = Join-Path $targetGithubWorkflowsPath "ai-team-ci-gates.yml"
        $securityWorkflowPath = Join-Path $targetGithubWorkflowsPath "ai-team-security-scan.yml"
    $parallelFanoutWorkflowPath = Join-Path $targetGithubWorkflowsPath "ai-team-parallel-fanout.yml"
        $branchProtectionGuidePath = Join-Path $targetGithubPath "ONLINE_BRANCH_PROTECTION.md"

                $issueConfig = @'
blank_issues_enabled: false
contact_links:
    - name: AI Team Usage Guide
        url: https://github.com/shivam-verma-philips-1/ai-team
        about: Read setup and workflow guidance before creating uncategorized issues.
'@

                $quickstartTemplate = @'
name: "[START] AI Team Online Quickstart"
description: Start a task quickly and route it to Copilot coding agent with branch + PR delivery.
title: "[TASK] "
labels: ["ai-team", "task"]
body:
    - type: markdown
        attributes:
            value: |
                Use this template for the fastest online flow:
                1. Fill objective and acceptance criteria.
                2. Create issue.
                3. Assign issue to Copilot coding agent.
                4. Review resulting branch and PR.
    - type: textarea
        id: objective
        attributes:
            label: Objective
            description: One-sentence implementation objective.
        validations:
            required: true
    - type: textarea
        id: acceptance
        attributes:
            label: Acceptance Criteria
            description: List concrete pass/fail criteria.
        validations:
            required: true
    - type: checkboxes
        id: contract
        attributes:
            label: Branch and PR Contract
            options:
                - label: Implement via branch + PR (no direct push)
                    required: true
                - label: Human reviewer approval required before merge
                    required: true
'@

                $bugTemplate = @'
name: "[BUG] AI Team Online Task"
description: Report a defect for Copilot coding-agent implementation through branch + PR flow.
title: "[BUG] "
labels: ["bug", "ai-team"]
body:
    - type: textarea
        id: objective
        attributes:
            label: Objective
            description: One-sentence bug objective.
            placeholder: Fix the null reference crash when saving route assignments.
        validations:
            required: true
    - type: textarea
        id: reproduce
        attributes:
            label: Reproduction Steps
            description: List exact steps and observed behavior.
        validations:
            required: true
    - type: textarea
        id: expected
        attributes:
            label: Expected Behavior
            description: Describe expected result.
        validations:
            required: true
    - type: textarea
        id: acceptance
        attributes:
            label: Acceptance Criteria
            description: Add measurable pass/fail criteria.
        validations:
            required: true
    - type: checkboxes
        id: online-contract
        attributes:
            label: Online Contract
            options:
                - label: Branch + PR is required (no direct push)
                    required: true
                - label: Human reviewer approval is required before merge
                    required: true
'@

        $parallelParentTemplate = @'
name: "[PARALLEL] AI Team Parent Task"
description: Create a parent task that can fan out into child issues for concurrent branch/PR execution.
title: "[PARALLEL] "
labels: ["ai-team", "task", "parallel-parent"]
body:
    - type: textarea
        id: objective
        attributes:
            label: Parent Objective
            description: One sentence describing the overall objective.
        validations:
            required: true
    - type: textarea
        id: workstreams
        attributes:
            label: Independent Workstreams
            description: One workstream per line in the format `Title | Description`.
            placeholder: |
                Auth hardening | Add token expiry and refresh handling
                UI cleanup | Improve dashboard loading and empty states
                Test coverage | Add integration tests for auth and dashboard
        validations:
            required: true
    - type: input
        id: max-lanes
        attributes:
            label: Max Parallel Lanes
            description: Number of child issues to create concurrently.
            value: "3"
        validations:
            required: true
    - type: textarea
        id: dependencies
        attributes:
            label: Dependency Constraints
            description: Note any lane dependencies or overlap risks.
    - type: checkboxes
        id: contract
        attributes:
            label: Parallel Contract
            options:
                - label: Each child issue must use branch + PR (no direct push)
                    required: true
                - label: Parent closes only after all child PRs are merged
                    required: true
'@

                $taskTemplate = @'
name: "[TASK] AI Team Online Task"
description: Request a scoped engineering task for Copilot coding-agent execution.
title: "[TASK] "
labels: ["task", "ai-team"]
body:
    - type: textarea
        id: objective
        attributes:
            label: Objective
            description: One-sentence engineering objective.
        validations:
            required: true
    - type: textarea
        id: scope
        attributes:
            label: Scope
            description: Include in-scope and out-of-scope boundaries.
        validations:
            required: true
    - type: textarea
        id: acceptance
        attributes:
            label: Acceptance Criteria
            description: Include testable completion criteria.
        validations:
            required: true
    - type: textarea
        id: constraints
        attributes:
            label: Constraints
            description: Performance, security, compatibility, or rollout constraints.
    - type: checkboxes
        id: online-contract
        attributes:
            label: Online Contract
            options:
                - label: Branch + PR is required (no direct push)
                    required: true
                - label: Human reviewer approval is required before merge
                    required: true
'@

                $storyTemplate = @'
name: "[STORY] AI Team Online Task"
description: Request a feature story for Copilot coding-agent implementation with PR delivery.
title: "[STORY] "
labels: ["enhancement", "ai-team"]
body:
    - type: textarea
        id: objective
        attributes:
            label: Story Objective
            description: One-sentence user value objective.
        validations:
            required: true
    - type: textarea
        id: user-story
        attributes:
            label: User Story
            description: As a..., I want..., so that...
        validations:
            required: true
    - type: textarea
        id: acceptance
        attributes:
            label: Acceptance Criteria
            description: List testable criteria.
        validations:
            required: true
    - type: textarea
        id: risks
        attributes:
            label: Risks
            description: Mention data, security, rollout, or compatibility risks.
    - type: checkboxes
        id: online-contract
        attributes:
            label: Online Contract
            options:
                - label: Branch + PR is required (no direct push)
                    required: true
                - label: Human reviewer approval is required before merge
                    required: true
'@

        $pullRequestTemplate = @'
## AI Team PR Summary

### Objective
<!-- One sentence objective linked to issue -->

### Work Type
<!-- BUG | STORY | TASK | REFACTOR | HOTFIX -->

### Plan Summary
<!-- 3-8 bullet steps of implemented plan -->

### File-Level Change Map
<!-- Key files changed and why -->

### Risks and Mitigations
<!-- At least one risk and mitigation -->

### Verification Evidence
- [ ] Tests executed
- [ ] Lint/format checks executed
- [ ] Security checks executed

### Acceptance Criteria Status
- [ ] All acceptance criteria are met

### Merge Contract
- [ ] Branch + PR flow used (no direct push)
- [ ] Human reviewer approval required before merge
'@

                $prGovernanceWorkflow = @'
name: ai-team-pr-governance

on:
    pull_request:
        types: [opened, edited, synchronize, reopened, ready_for_review]
    pull_request_review:
        types: [submitted, dismissed]

permissions:
    contents: read
    pull-requests: read

jobs:
    enforce-template:
        runs-on: ubuntu-latest
        steps:
            - name: Validate PR body sections and checklist
                uses: actions/github-script@v7
                with:
                    script: |
                        const body = context.payload.pull_request.body || "";
                        const requiredHeaders = [
                            "### Objective",
                            "### Work Type",
                            "### Plan Summary",
                            "### File-Level Change Map",
                            "### Risks and Mitigations",
                            "### Verification Evidence",
                            "### Acceptance Criteria Status",
                            "### Merge Contract"
                        ];

                        const requiredChecks = [
                            "- [x] Tests executed",
                            "- [x] Lint/format checks executed",
                            "- [x] Security checks executed",
                            "- [x] All acceptance criteria are met",
                            "- [x] Branch + PR flow used (no direct push)",
                            "- [x] Human reviewer approval required before merge"
                        ];

                        const missingHeaders = requiredHeaders.filter(h => !body.includes(h));
                        const missingChecks = requiredChecks.filter(c => !body.includes(c));

                        if (missingHeaders.length || missingChecks.length) {
                            core.setFailed([
                                "ai-team PR governance check failed.",
                                missingHeaders.length ? `Missing sections: ${missingHeaders.join(", ")}` : "",
                                missingChecks.length ? `Unchecked required boxes: ${missingChecks.join(" | ")}` : ""
                            ].filter(Boolean).join("\n"));
                        }

    human-approval:
        runs-on: ubuntu-latest
        steps:
            - name: Require at least one human approval review
                uses: actions/github-script@v7
                with:
                    script: |
                        const pr = context.payload.pull_request;
                        if (!pr) {
                            core.setFailed("No pull request payload found.");
                            return;
                        }

                        const { data: reviews } = await github.rest.pulls.listReviews({
                            owner: context.repo.owner,
                            repo: context.repo.repo,
                            pull_number: pr.number,
                            per_page: 100
                        });

                        const approvedHumans = reviews.filter(r => r.state === "APPROVED" && !r.user?.login?.includes("[bot]"));

                        if (approvedHumans.length < 1) {
                            core.setFailed("At least one human review approval is required before merge.");
                        }
'@

                $ciGatesWorkflow = @'
name: ai-team-ci-gates

on:
    pull_request:
        types: [opened, synchronize, reopened, ready_for_review]

permissions:
    contents: read

jobs:
    quality-gates:
        runs-on: ubuntu-latest
        steps:
            - name: Checkout
                uses: actions/checkout@v4

            - name: Setup Node
                uses: actions/setup-node@v4
                with:
                    node-version: "20"

            - name: Setup Python
                uses: actions/setup-python@v5
                with:
                    python-version: "3.11"

            - name: Setup .NET
                uses: actions/setup-dotnet@v4
                with:
                    dotnet-version: "8.0.x"

            - name: Setup Go
                uses: actions/setup-go@v5
                with:
                    go-version: "1.22"

            - name: Run tests and lint gates
                shell: bash
                run: |
                    set -euo pipefail
                    ran_tests=0
                    ran_lint=0

                    if [ -f package.json ]; then
                        if [ -f package-lock.json ]; then npm ci; else npm install; fi
                        if npm run | grep -Eq "\\blint\\b"; then npm run lint; ran_lint=1; fi
                        if npm run | grep -Eq "\\btest\\b"; then npm test -- --ci || npm test; ran_tests=1; fi
                    fi

                    if [ -f pyproject.toml ] || [ -f requirements.txt ]; then
                        python -m pip install --upgrade pip
                        if [ -f requirements.txt ]; then python -m pip install -r requirements.txt; fi
                        if [ -f pyproject.toml ]; then python -m pip install . || true; fi
                        if python -c "import importlib.util,sys;sys.exit(0 if importlib.util.find_spec('ruff') else 1)"; then
                            python -m ruff check .
                            ran_lint=1
                        fi
                        if [ -d tests ] || [ -f pytest.ini ] || [ -f pyproject.toml ]; then
                            if python -c "import importlib.util,sys;sys.exit(0 if importlib.util.find_spec('pytest') else 1)"; then
                                python -m pytest
                                ran_tests=1
                            fi
                        fi
                    fi

                    if [ -f mvnw ]; then chmod +x mvnw; ./mvnw -B test; ran_tests=1; fi
                    if [ -f gradlew ]; then chmod +x gradlew; ./gradlew test; ran_tests=1; fi

                    if ls *.sln *.csproj 1> /dev/null 2>&1; then
                        dotnet test
                        ran_tests=1
                        dotnet format --verify-no-changes || true
                    fi

                    if [ -f go.mod ]; then
                        go test ./...
                        ran_tests=1
                    fi

                    if [ "$ran_tests" -eq 0 ]; then
                        echo "::error::No test command was executed. Configure ai-team-ci-gates.yml for your repository stack."
                        exit 1
                    fi

                    if [ "$ran_lint" -eq 0 ]; then
                        echo "::warning::No lint command was executed. Configure lint steps for your stack."
                    fi
'@

                $securityWorkflow = @'
name: ai-team-security-scan

on:
    pull_request:
        branches: ["**"]
    push:
        branches: [main, master]
    schedule:
        - cron: "30 3 * * 1"

permissions:
    actions: read
    contents: read
    security-events: write

jobs:
    codeql:
        name: CodeQL
        runs-on: ubuntu-latest
        steps:
            - name: Checkout
                uses: actions/checkout@v4

            - name: Initialize CodeQL
                uses: github/codeql-action/init@v3
                with:
                    languages: javascript-typescript, python, java, csharp, go, rust

            - name: Autobuild
                uses: github/codeql-action/autobuild@v3

            - name: Analyze
                uses: github/codeql-action/analyze@v3
'@

                $parallelFanoutWorkflow = @'
name: ai-team-parallel-fanout

on:
    workflow_dispatch:
        inputs:
            parent_issue_number:
                description: "Parent issue number"
                required: true
            max_parallel_lanes:
                description: "Maximum child issues to create"
                required: false
                default: "3"
    issues:
        types: [labeled]

permissions:
    contents: read
    issues: write

jobs:
    fanout:
        if: >-
            github.event_name == 'workflow_dispatch' ||
            (github.event_name == 'issues' && github.event.label.name == 'parallel-fanout')
        runs-on: ubuntu-latest
        steps:
            - name: Create child issues from parent
                uses: actions/github-script@v7
                with:
                    script: |
                        const eventName = context.eventName;
                        const parentIssueNumber = eventName === "workflow_dispatch"
                            ? Number(core.getInput("parent_issue_number"))
                            : context.payload.issue.number;

                        const maxLanesRaw = eventName === "workflow_dispatch"
                            ? core.getInput("max_parallel_lanes")
                            : "3";

                        const maxLanes = Math.max(1, Math.min(6, Number(maxLanesRaw || "3") || 3));

                        const { data: parentIssue } = await github.rest.issues.get({
                            owner: context.repo.owner,
                            repo: context.repo.repo,
                            issue_number: parentIssueNumber
                        });

                        const body = parentIssue.body || "";
                        const marker = "### Independent Workstreams";
                        const markerIndex = body.indexOf(marker);

                        if (markerIndex < 0) {
                            core.setFailed("Parent issue does not include 'Independent Workstreams' section.");
                            return;
                        }

                        const tail = body.slice(markerIndex + marker.length);
                        const lines = tail.split("\n")
                            .map(l => l.trim())
                            .filter(l => l.length > 0 && !l.startsWith("###") && !l.startsWith("- ["));

                        const workstreams = lines
                            .map(line => {
                                const parts = line.split("|");
                                if (parts.length >= 2) {
                                    return { title: parts[0].trim(), description: parts.slice(1).join("|").trim() };
                                }
                                return { title: line, description: line };
                            })
                            .slice(0, maxLanes);

                        if (workstreams.length === 0) {
                            core.setFailed("No parseable workstreams found under Independent Workstreams.");
                            return;
                        }

                        const created = [];
                        for (const [index, ws] of workstreams.entries()) {
                            const childTitle = `[PARALLEL-CHILD ${index + 1}] ${ws.title}`;
                            const childBody = [
                                `Parent issue: #${parentIssueNumber}`,
                                "",
                                "### Objective",
                                ws.description,
                                "",
                                "### Contract",
                                "- Branch + PR only (no direct push)",
                                "- Include verification evidence in PR",
                                "- Require human approval before merge"
                            ].join("\n");

                            const { data: child } = await github.rest.issues.create({
                                owner: context.repo.owner,
                                repo: context.repo.repo,
                                title: childTitle,
                                body: childBody,
                                labels: ["ai-team", "parallel-child"]
                            });

                            created.push(`#${child.number}`);
                        }

                        await github.rest.issues.createComment({
                            owner: context.repo.owner,
                            repo: context.repo.repo,
                            issue_number: parentIssueNumber,
                            body: [
                                "Parallel fanout completed.",
                                "",
                                `Created ${created.length} child issues: ${created.join(", ")}`,
                                "Assign these child issues to Copilot coding agent for concurrent branch/PR execution."
                            ].join("\n")
                        });
'@

        $branchProtectionGuide = @'
# Online Branch Protection Contract

Configure branch protection for your default branch with these required checks:

- ai-team-pr-governance / enforce-template
- ai-team-pr-governance / human-approval
- ai-team-ci-gates / quality-gates
- ai-team-security-scan / CodeQL

Required protection settings:

1. Require a pull request before merging.
2. Require at least one approval.
3. Dismiss stale approvals when new commits are pushed.
4. Require status checks to pass before merging.
5. Restrict direct pushes to protected branches.

This repository uses branch + PR as the only online implementation path.
'@

        Write-TemplateFile -Path $quickstartTemplatePath -Content (Normalize-YamlIndent -Content $quickstartTemplate) -Overwrite:$Force
        Write-TemplateFile -Path $issueConfigPath -Content (Normalize-YamlIndent -Content $issueConfig) -Overwrite:$Force
        Write-TemplateFile -Path $bugTemplatePath -Content (Normalize-YamlIndent -Content $bugTemplate) -Overwrite:$Force
        Write-TemplateFile -Path $taskTemplatePath -Content (Normalize-YamlIndent -Content $taskTemplate) -Overwrite:$Force
        Write-TemplateFile -Path $storyTemplatePath -Content (Normalize-YamlIndent -Content $storyTemplate) -Overwrite:$Force
        if ($EnableParallelFanout) {
            Write-TemplateFile -Path $parallelParentTemplatePath -Content (Normalize-YamlIndent -Content $parallelParentTemplate) -Overwrite:$Force
            Write-TemplateFile -Path $parallelFanoutWorkflowPath -Content (Normalize-YamlIndent -Content $parallelFanoutWorkflow) -Overwrite:$Force
        }
        Write-TemplateFile -Path $pullRequestTemplatePath -Content $pullRequestTemplate -Overwrite:$Force
        Write-TemplateFile -Path $prGovernanceWorkflowPath -Content (Normalize-YamlIndent -Content $prGovernanceWorkflow) -Overwrite:$Force
        Write-TemplateFile -Path $ciGatesWorkflowPath -Content (Normalize-YamlIndent -Content $ciGatesWorkflow) -Overwrite:$Force
        Write-TemplateFile -Path $securityWorkflowPath -Content (Normalize-YamlIndent -Content $securityWorkflow) -Overwrite:$Force
        Write-TemplateFile -Path $branchProtectionGuidePath -Content $branchProtectionGuide -Overwrite:$Force
}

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

$prepPath = if ($SingleFolderMode) { Join-Path $targetAiTeamPath "ai-team-bootstrap-next-steps.md" } else { Join-Path $targetProjectFull "ai-team-bootstrap-next-steps.md" }
$prepContent = @"
# AI Team Bootstrap Next Steps

Run these commands in VS Code Copilot chat:

1. test ai-team workflow
2. refresh ai-team context
3. show ai-team context
4. open $targetContextReadmePath

Then describe your first real task:

- [TASK] <your task>
- [BUG] <your bug>
- [STORY] <your story>
- [REFACTOR] <your refactor task>
- [HOTFIX] <your emergency fix>

For GitHub online mode validation:

1. Create a new issue from `.github/ISSUE_TEMPLATE/`
2. Assign issue to GitHub Copilot coding agent
3. Verify branch + PR are created
4. Verify `ai-team-pr-governance`, `ai-team-ci-gates`, and `ai-team-security-scan` checks run

Expected preparation outcome:

- workflow health PASS
- context initialized under $targetArtifactsPath
- role-specific context files created
- project-local context README created
- scalable project architecture scaffold created (unless skipped)
- online governance scaffolding created under `.github/`
"@
Set-Content -Path $prepPath -Value $prepContent -Encoding UTF8

if ($SingleFolderMode) {
    Migrate-LegacyRootLayoutToSingleFolder -TargetProjectRoot $targetProjectFull -TargetAiTeamRoot $targetAiTeamPath
}

Write-Info "Setup completed."
Write-Info "Target project: $targetProjectFull"
Write-Info "AI Team files: $targetAiTeamPath"
Write-Info "Copilot instructions: $copilotInstructionsPath"
Write-Info "Context folder: $targetArtifactsPath"
if ($CreateMcpTemplate) {
    Write-Info "MCP template: $mcpPath"
}
if ($SkipOnlineGithubTemplates) {
    Write-Info "GitHub online templates: skipped"
}
else {
    if ($EnableParallelFanout) {
        Write-Info "GitHub online templates: enabled with parallel fanout (.github/ISSUE_TEMPLATE, ai-team-parallel-parent.yml, pull_request_template.md, workflows/ai-team-pr-governance.yml, workflows/ai-team-ci-gates.yml, workflows/ai-team-security-scan.yml, workflows/ai-team-parallel-fanout.yml, .github/ONLINE_BRANCH_PROTECTION.md)"
    }
    else {
        Write-Info "GitHub online templates: enabled (.github/ISSUE_TEMPLATE, pull_request_template.md, workflows/ai-team-pr-governance.yml, workflows/ai-team-ci-gates.yml, workflows/ai-team-security-scan.yml, .github/ONLINE_BRANCH_PROTECTION.md)"
    }
}
if (-not $SkipArchitectureScaffold) {
    if ($SingleFolderMode) {
        Write-Info "Architecture scaffold: enabled (under ai-team/: docs/architecture, docs/runbooks, .ai-team, artifacts/reports, artifacts/telemetry, scripts/automation)"
    }
    else {
        Write-Info "Architecture scaffold: enabled (docs/architecture, docs/runbooks, .ai-team, artifacts/reports, artifacts/telemetry, scripts/automation)"
    }
}
else {
    Write-Info "Architecture scaffold: skipped"
}
if ($SingleFolderMode) {
    Write-Info "Single folder mode: enabled (generated assets are contained under ai-team/)"
}
else {
    Write-Info "Single folder mode: disabled"
}
Write-Info "Preparation guide: $prepPath"
Write-Info "Next: Open the target project in VS Code and run 'test ai-team workflow' in Copilot chat."
