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
$targetArtifactsPath = Join-Path $targetProjectFull "artifacts\context"
$targetVsCodePath = Join-Path $targetProjectFull ".vscode"

$targetArchitectureRoot = Join-Path $targetProjectFull "docs\architecture"
$targetArchitectureAdrPath = Join-Path $targetArchitectureRoot "adr"
$targetRunbooksPath = Join-Path $targetProjectFull "docs\runbooks"
$targetAiControlPath = Join-Path $targetProjectFull ".ai-team"
$targetAiPoliciesPath = Join-Path $targetAiControlPath "policies"
$targetAiOverridesPath = Join-Path $targetAiControlPath "overrides"
$targetAiTemplatesPath = Join-Path $targetAiControlPath "templates"
$targetArtifactsTelemetryPath = Join-Path $targetProjectFull "artifacts\telemetry"
$targetArtifactsReportsPath = Join-Path $targetProjectFull "artifacts\reports"
$targetScriptsAutomationPath = Join-Path $targetProjectFull "scripts\automation"

Ensure-Directory -Path $targetProjectFull
Ensure-Directory -Path $targetAiTeamPath
Ensure-Directory -Path $targetDocsPath
Ensure-Directory -Path $targetGithubPath
Ensure-Directory -Path $targetArtifactsPath
Ensure-Directory -Path $targetVsCodePath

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
    .ai-team/
        policies/
        overrides/
        templates/
    .github/
        copilot-instructions.md
    .vscode/
        mcp.json
    ai-team/
        *.prompt.md
        WORKFLOW.github-copilot.yaml
        docs/
    artifacts/
        context/
        reports/
        telemetry/
    docs/
        architecture/
            adr/
        runbooks/
    scripts/
        automation/
```

## Layers

- `ai-team/`: orchestration contract, prompts, and workflow definitions
- `.ai-team/`: project-local policy, overrides, and templates for agent behavior
- `artifacts/`: generated context, evidence, and operational telemetry
- `docs/architecture/`: architecture references and ADR records
- `scripts/automation/`: reproducible automation entry points
"@

        $adrTemplatePath = Join-Path $targetArchitectureAdrPath "0001-ai-team-workspace-architecture.md"
        $adrTemplate = @"
# ADR-0001: Shared AI-Team Workspace Architecture

## Status
Accepted

## Context
The workspace contains one or more interconnected projects that need consistent AI-agent orchestration.

## Decision
Use a shared-root ai-team package with per-project context under `artifacts/context/` and enforce policy/override controls through `.ai-team/`.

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
2. Review `artifacts/reports/` and `artifacts/telemetry/`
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
    $copilotTemplate = @"
# GitHub Copilot Workspace Instructions

## Workspace
[Describe your workspace: purpose, tech stack, and connected repos]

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

## AI Team Activation
Use ai-team workflow from `ai-team/WORKFLOW.github-copilot.yaml` for bug/story/task/refactoring/hotfix requests.
"@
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

$prepPath = Join-Path $targetProjectFull "ai-team-bootstrap-next-steps.md"
$prepContent = @"
# AI Team Bootstrap Next Steps

Run these commands in VS Code Copilot chat:

1. test ai-team workflow
2. refresh ai-team context
3. show ai-team context

Then describe your first real task:

- [TASK] <your task>
- [BUG] <your bug>
- [STORY] <your story>
- [REFACTOR] <your refactor task>
- [HOTFIX] <your emergency fix>

Expected preparation outcome:

- workflow health PASS
- context initialized under artifacts/context/
- role-specific context files created
- scalable project architecture scaffold created (unless skipped)
"@
Set-Content -Path $prepPath -Value $prepContent -Encoding UTF8

Write-Info "Setup completed."
Write-Info "Target project: $targetProjectFull"
Write-Info "AI Team files: $targetAiTeamPath"
Write-Info "Copilot instructions: $copilotInstructionsPath"
Write-Info "Context folder: $targetArtifactsPath"
if ($CreateMcpTemplate) {
    Write-Info "MCP template: $mcpPath"
}
if (-not $SkipArchitectureScaffold) {
    Write-Info "Architecture scaffold: enabled (docs/architecture, docs/runbooks, .ai-team, artifacts/reports, artifacts/telemetry, scripts/automation)"
}
else {
    Write-Info "Architecture scaffold: skipped"
}
Write-Info "Preparation guide: $prepPath"
Write-Info "Next: Open the target project in VS Code and run 'test ai-team workflow' in Copilot chat."
