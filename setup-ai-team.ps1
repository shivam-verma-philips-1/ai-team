param(
    [Parameter(Mandatory = $true)]
    [string]$TargetProjectPath,

    [string]$SourceAiTeamPath = $PSScriptRoot,

    [switch]$CreateMcpTemplate,

    [switch]$Force,

    [switch]$SkipArchitectureScaffold,

    [switch]$SingleFolderMode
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
    "WORKFLOW.github-copilot.yaml"
)

foreach ($file in $requiredSourceFiles) {
    $fullPath = Join-Path $SourceAiTeamPath $file
    if (-not (Test-Path -LiteralPath $fullPath)) {
        throw "Required ai-team file missing in source: $file"
    }
}

$targetProjectFull = [System.IO.Path]::GetFullPath($TargetProjectPath)
$targetAiTeamPath = Join-Path $targetProjectFull "ai-team"
$targetDocsPath = Join-Path $targetAiTeamPath "docs"
$targetGithubPath = Join-Path $targetProjectFull ".github"
$targetArtifactsPath = if ($SingleFolderMode) { Join-Path $targetAiTeamPath "artifacts\context" } else { Join-Path $targetProjectFull "artifacts\context" }
$targetVsCodePath = Join-Path $targetProjectFull ".vscode"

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
Ensure-Directory -Path $targetDocsPath
Ensure-Directory -Path $targetGithubPath
Ensure-Directory -Path $targetArtifactsPath
Ensure-Directory -Path $targetVsCodePath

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
    .vscode/
        mcp.json
```

## Layers

- `ai-team/`: orchestration contract, prompts, and workflow definitions
- `ai-team/.ai-team/`: project-local policy, overrides, and templates for agent behavior
- `ai-team/artifacts/`: generated context, evidence, and operational telemetry
- `ai-team/docs/architecture/`: architecture references and ADR records
- `ai-team/scripts/automation/`: reproducible automation entry points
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
    "*.prompt.md",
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

Expected preparation outcome:

- workflow health PASS
- context initialized under $targetArtifactsPath
- role-specific context files created
- project-local context README created
- scalable project architecture scaffold created (unless skipped)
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
