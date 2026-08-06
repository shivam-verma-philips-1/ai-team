param(
    [string]$SetupScriptPath = (Join-Path $PSScriptRoot "setup-ai-team.ps1")
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $SetupScriptPath)) {
    throw "setup-ai-team.ps1 not found at: $SetupScriptPath"
}

$profilePath = $PROFILE.CurrentUserAllHosts
$profileDir = Split-Path -Parent $profilePath
if (-not (Test-Path -LiteralPath $profileDir)) {
    New-Item -ItemType Directory -Path $profileDir | Out-Null
}
if (-not (Test-Path -LiteralPath $profilePath)) {
    New-Item -ItemType File -Path $profilePath | Out-Null
}

$beginMarker = "# >>> AI_TEAM_SETUP_COMMAND >>>"
$endMarker = "# <<< AI_TEAM_SETUP_COMMAND <<<"

$profileContent = Get-Content -LiteralPath $profilePath -Raw
$escapedSetupPath = $SetupScriptPath.Replace("'", "''")

$block = @"
$beginMarker
function Setup-AITeam {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = `$true)]
        [string]`$TargetProjectPath,
        [switch]`$CreateMcpTemplate,
        [switch]`$Force,
        [switch]`$SkipArchitectureScaffold,
        [string]`$SourceAiTeamPath = ""
    )

    `$scriptPath = '$escapedSetupPath'
    if (-not (Test-Path -LiteralPath `$scriptPath)) {
        throw "setup-ai-team.ps1 was not found at `$scriptPath"
    }

    `$args = @(
        "-ExecutionPolicy", "Bypass",
        "-File", `$scriptPath,
        "-TargetProjectPath", `$TargetProjectPath
    )

    if (`$SourceAiTeamPath -ne "") {
        `$args += @("-SourceAiTeamPath", `$SourceAiTeamPath)
    }
    if (`$CreateMcpTemplate) {
        `$args += "-CreateMcpTemplate"
    }
    if (`$Force) {
        `$args += "-Force"
    }
    if (`$SkipArchitectureScaffold) {
        `$args += "-SkipArchitectureScaffold"
    }

    & pwsh @args
}

function New-AITeamProject {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = `$true)]
        [string]`$ParentPath,
        [Parameter(Mandatory = `$true)]
        [string]`$ProjectName,
        [switch]`$CreateMcpTemplate,
        [switch]`$Force,
        [switch]`$SkipArchitectureScaffold,
        [string]`$SourceAiTeamPath = ""
    )

    if ([string]::IsNullOrWhiteSpace(`$ProjectName)) {
        throw "ProjectName cannot be empty."
    }

    if (-not (Test-Path -LiteralPath `$ParentPath)) {
        New-Item -ItemType Directory -Path `$ParentPath -Force | Out-Null
    }

    `$targetProjectPath = Join-Path `$ParentPath `$ProjectName
    if ((Test-Path -LiteralPath `$targetProjectPath) -and -not `$Force) {
        `$existingItems = Get-ChildItem -LiteralPath `$targetProjectPath -Force -ErrorAction SilentlyContinue
        if (`$existingItems -and `$existingItems.Count -gt 0) {
            throw "Target project folder already exists and is not empty: `$targetProjectPath. Use -Force to continue."
        }
    }

    if (-not (Test-Path -LiteralPath `$targetProjectPath)) {
        New-Item -ItemType Directory -Path `$targetProjectPath | Out-Null
    }

    `$setupParams = @{
        TargetProjectPath = `$targetProjectPath
        CreateMcpTemplate = `$CreateMcpTemplate
        Force = `$Force
        SkipArchitectureScaffold = `$SkipArchitectureScaffold
    }
    if (`$SourceAiTeamPath -ne "") {
        `$setupParams.SourceAiTeamPath = `$SourceAiTeamPath
    }

    Setup-AITeam @setupParams

    Write-Host "Created ai-team-ready project folder: `$targetProjectPath"
}
$endMarker
"@

$pattern = [regex]::Escape($beginMarker) + ".*?" + [regex]::Escape($endMarker)
if ($profileContent -match $pattern) {
    $newContent = [regex]::Replace($profileContent, $pattern, [System.Text.RegularExpressions.MatchEvaluator]{ param($m) $block }, [System.Text.RegularExpressions.RegexOptions]::Singleline)
} else {
    if ($profileContent.Length -gt 0 -and -not $profileContent.EndsWith("`n")) {
        $profileContent += "`n"
    }
    $newContent = $profileContent + "`n" + $block + "`n"
}

Set-Content -LiteralPath $profilePath -Value $newContent -Encoding UTF8

Write-Host "Installed Setup-AITeam command in profile: $profilePath"
Write-Host "Reload your shell or run: . `$PROFILE.CurrentUserAllHosts"
Write-Host "Then run from any folder: Setup-AITeam -TargetProjectPath C:\\path\\to\\project -CreateMcpTemplate -Force"
Write-Host "Or create a new empty project folder: New-AITeamProject -ParentPath C:\\path\\to -ProjectName my-project -CreateMcpTemplate -Force"
Write-Host "Full multi-agent runtime is available in Codex through generated AGENTS.md instructions and in VS Code Copilot Chat through its adapter; GitHub CLI and GitHub web Copilot remain companion/manual channels."
