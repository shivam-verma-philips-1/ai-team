param(
    [Parameter(Mandatory = $true)]
    [string]$TargetProjectPath,

    [string]$SourceAiTeamPath = $PSScriptRoot,

    [switch]$CreateMcpTemplate,

    [switch]$Force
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

Ensure-Directory -Path $targetProjectFull
Ensure-Directory -Path $targetAiTeamPath
Ensure-Directory -Path $targetDocsPath
Ensure-Directory -Path $targetGithubPath
Ensure-Directory -Path $targetArtifactsPath
Ensure-Directory -Path $targetVsCodePath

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
Write-Info "Preparation guide: $prepPath"
Write-Info "Next: Open the target project in VS Code and run 'test ai-team workflow' in Copilot chat."
