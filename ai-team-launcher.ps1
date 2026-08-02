param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$CliArgs
)

$ErrorActionPreference = "Stop"

function Show-Usage {
    Write-Host "ai-team - cross-platform project bootstrap command"
    Write-Host ""
    Write-Host "Usage:"
    Write-Host "  ai-team <project-name>"
    Write-Host "  ai-team new <project-name> [--parent <path>] [--skip-arch] [--no-mcp] [--no-force]"
    Write-Host "  ai-team existing <project-path> [--skip-arch] [--no-mcp] [--no-force]"
    Write-Host "  ai-team setup <project-path> [--skip-arch] [--no-mcp] [--no-force]"
    Write-Host "  ai-team help"
    Write-Host ""
    Write-Host "Examples:"
    Write-Host "  ai-team my-app"
    Write-Host "  ai-team new my-app --parent C:\Projects"
    Write-Host "  ai-team existing C:\Projects\existing-app"
}

function Invoke-Setup {
    param(
        [Parameter(Mandatory = $true)]
        [string]$TargetProjectPath,
        [bool]$CreateMcpTemplate,
        [bool]$Force,
        [bool]$SkipArchitectureScaffold
    )

    $setupScriptPath = Join-Path $PSScriptRoot "setup-ai-team.ps1"
    if (-not (Test-Path -LiteralPath $setupScriptPath)) {
        throw "setup-ai-team.ps1 not found at: $setupScriptPath"
    }

    $args = @(
        "-ExecutionPolicy", "Bypass",
        "-File", $setupScriptPath,
        "-TargetProjectPath", $TargetProjectPath
    )

    if ($CreateMcpTemplate) {
        $args += "-CreateMcpTemplate"
    }
    if ($Force) {
        $args += "-Force"
    }
    if ($SkipArchitectureScaffold) {
        $args += "-SkipArchitectureScaffold"
    }

    & pwsh @args
}

if (-not $CliArgs -or $CliArgs.Count -eq 0) {
    Show-Usage
    exit 1
}

$createMcpTemplate = $true
$force = $true
$skipArchitectureScaffold = $false
$parentPath = (Get-Location).Path

$tokens = New-Object System.Collections.Generic.List[string]
for ($index = 0; $index -lt $CliArgs.Count; $index++) {
    $token = $CliArgs[$index]
    switch ($token) {
        "--parent" {
            if ($index + 1 -ge $CliArgs.Count) {
                throw "--parent requires a path value"
            }
            $parentPath = $CliArgs[$index + 1]
            $index++
        }
        "--skip-arch" {
            $skipArchitectureScaffold = $true
        }
        "--no-mcp" {
            $createMcpTemplate = $false
        }
        "--no-force" {
            $force = $false
        }
        default {
            $tokens.Add($token)
        }
    }
}

if ($tokens.Count -eq 0) {
    Show-Usage
    exit 1
}

$command = $tokens[0]

switch -Regex ($command) {
    "^(help|-h|--help)$" {
        Show-Usage
        exit 0
    }
    "^(existing|setup)$" {
        if ($tokens.Count -lt 2) {
            throw "ai-team $command requires <project-path>"
        }
        Invoke-Setup -TargetProjectPath $tokens[1] -CreateMcpTemplate $createMcpTemplate -Force $force -SkipArchitectureScaffold $skipArchitectureScaffold
        exit $LASTEXITCODE
    }
    "^new$" {
        if ($tokens.Count -lt 2) {
            throw "ai-team new requires <project-name>"
        }
        $targetProjectPath = Join-Path $parentPath $tokens[1]
        Invoke-Setup -TargetProjectPath $targetProjectPath -CreateMcpTemplate $createMcpTemplate -Force $force -SkipArchitectureScaffold $skipArchitectureScaffold
        exit $LASTEXITCODE
    }
    default {
        $targetProjectPath = Join-Path $parentPath $command
        Invoke-Setup -TargetProjectPath $targetProjectPath -CreateMcpTemplate $createMcpTemplate -Force $force -SkipArchitectureScaffold $skipArchitectureScaffold
        exit $LASTEXITCODE
    }
}
