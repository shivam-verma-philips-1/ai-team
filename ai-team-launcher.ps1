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
    Write-Host "  ai-team new <project-name> [--parent <path>] [--online-first] [--parallel-ready] [--single-folder] [--skip-arch] [--skip-online] [--no-mcp] [--no-force]"
    Write-Host "  ai-team existing <project-path> [--online-first] [--parallel-ready] [--single-folder] [--skip-arch] [--skip-online] [--no-mcp] [--no-force]"
    Write-Host "  ai-team setup <project-path> [--online-first] [--parallel-ready] [--single-folder] [--skip-arch] [--skip-online] [--no-mcp] [--no-force]"
    Write-Host "  ai-team refresh [<git-ref>] [--project <path>] [--repo-archive-url <url>] [--install-root <path>] [--online-first] [--parallel-ready] [--single-folder] [--skip-arch] [--skip-online] [--no-mcp] [--no-force]"
    Write-Host "  ai-team self-update [<git-ref>] [--project <path>] [--repo-archive-url <url>] [--install-root <path>] [--online-first] [--parallel-ready] [--single-folder] [--skip-arch] [--skip-online] [--no-mcp] [--no-force]"
    Write-Host "  ai-team help"
    Write-Host ""
    Write-Host "Examples:"
    Write-Host "  ai-team my-app"
    Write-Host "  ai-team new my-app --parent C:\Projects"
    Write-Host "  ai-team existing C:\Projects\existing-app"
    Write-Host "  ai-team refresh"
    Write-Host "  ai-team refresh v3"
    Write-Host "  ai-team refresh --project C:\Projects\existing-app"
    Write-Host "  ai-team refresh --single-folder"
    Write-Host "  ai-team existing C:\Projects\existing-app --online-first"
    Write-Host "  ai-team existing C:\Projects\existing-app --parallel-ready"
    Write-Host "  ai-team self-update"
    Write-Host "  ai-team self-update v3"
    Write-Host "  ai-team self-update --single-folder"
}

function Invoke-Setup {
    param(
        [Parameter(Mandatory = $true)]
        [string]$TargetProjectPath,
        [string]$SourceAiTeamPath = "",
        [string]$SetupScriptRoot = $PSScriptRoot,
        [bool]$CreateMcpTemplate,
        [bool]$Force,
        [bool]$SkipArchitectureScaffold,
        [bool]$SingleFolderMode,
        [bool]$SkipOnlineGithubTemplates,
        [bool]$EnableParallelFanout
    )

    $setupScriptPath = Join-Path $SetupScriptRoot "setup-ai-team.ps1"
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
    if ($SingleFolderMode) {
        $args += "-SingleFolderMode"
    }
    if ($SkipOnlineGithubTemplates) {
        $args += "-SkipOnlineGithubTemplates"
    }
    if ($EnableParallelFanout) {
        $args += "-EnableParallelFanout"
    }
    if (-not [string]::IsNullOrWhiteSpace($SourceAiTeamPath)) {
        $args += @("-SourceAiTeamPath", $SourceAiTeamPath)
    }

    & pwsh @args
}

function Get-ArchiveCandidates {
    param(
        [string]$RepoArchiveUrl,
        [string]$Ref
    )

    $candidates = New-Object System.Collections.Generic.List[string]

    if (-not [string]::IsNullOrWhiteSpace($RepoArchiveUrl)) {
        $candidates.Add($RepoArchiveUrl)
    }

    if (-not [string]::IsNullOrWhiteSpace($env:AI_TEAM_REPO_ARCHIVE_URL)) {
        $candidates.Add($env:AI_TEAM_REPO_ARCHIVE_URL)
    }

    if (-not [string]::IsNullOrWhiteSpace($Ref)) {
        $candidates.Add("https://github.com/shivam-verma-philips-1/ai-team/archive/refs/heads/$Ref.zip")
        $candidates.Add("https://github.com/shivam-verma-philips-1/ai-team/archive/refs/tags/$Ref.zip")
    }

    $candidates.Add("https://github.com/shivam-verma-philips-1/ai-team/archive/refs/heads/main.zip")
    $candidates.Add("https://github.com/shivam-verma-philips-1/ai-team/archive/refs/heads/master.zip")
    $candidates.Add("https://github.com/shivam-verma-philips-1/ai-team/archive/refs/heads/feature/awesome-copilot-adoption-v4.3.zip")

    return $candidates | Select-Object -Unique
}

function Get-DownloadedAiTeamSource {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$ArchiveCandidates,
        [Parameter(Mandatory = $true)]
        [string]$InstallRoot
    )

    if (-not (Test-Path -LiteralPath $InstallRoot)) {
        New-Item -ItemType Directory -Path $InstallRoot -Force | Out-Null
    }

    $refreshRoot = Join-Path $InstallRoot "refresh"
    $extractRoot = Join-Path $refreshRoot "extract"
    $archivePath = Join-Path $refreshRoot "ai-team.zip"

    if (-not (Test-Path -LiteralPath $refreshRoot)) {
        New-Item -ItemType Directory -Path $refreshRoot -Force | Out-Null
    }

    foreach ($candidateUrl in $ArchiveCandidates) {
        Write-Host "[ai-team] Trying archive: $candidateUrl"
        try {
            if (Test-Path -LiteralPath $extractRoot) {
                Remove-Item -Path $extractRoot -Recurse -Force
            }
            New-Item -ItemType Directory -Path $extractRoot -Force | Out-Null

            Invoke-WebRequest -Uri $candidateUrl -OutFile $archivePath -ErrorAction Stop
            Expand-Archive -LiteralPath $archivePath -DestinationPath $extractRoot -Force

            $repoDir = Get-ChildItem -LiteralPath $extractRoot -Directory | Select-Object -First 1
            if (-not $repoDir) {
                throw "Archive extracted but no directory found."
            }

            $setupPath = Join-Path $repoDir.FullName "setup-ai-team.ps1"
            $launcherPath = Join-Path $repoDir.FullName "ai-team-launcher.ps1"
            if ((Test-Path -LiteralPath $setupPath) -and (Test-Path -LiteralPath $launcherPath)) {
                return @{
                    RepoPath = $repoDir.FullName
                    SourceUrl = $candidateUrl
                }
            }

            throw "Archive does not contain required ai-team files."
        }
        catch {
            Write-Warning "Failed archive candidate: $candidateUrl"
            Write-Warning $_.Exception.Message
        }
    }

    throw "Unable to download ai-team from GitHub. Use --repo-archive-url <url> to provide a valid archive."
}

function Install-GlobalLaunchersFromSource {
    param(
        [Parameter(Mandatory = $true)]
        [string]$SourceRepoPath
    )

    $launcherPath = Join-Path $SourceRepoPath "ai-team-launcher.ps1"
    if (-not (Test-Path -LiteralPath $launcherPath)) {
        throw "ai-team-launcher.ps1 not found at: $launcherPath"
    }

    $installDir = Join-Path $HOME "bin"
    if (-not (Test-Path -LiteralPath $installDir)) {
        New-Item -ItemType Directory -Path $installDir -Force | Out-Null
    }

    $cmdLauncher = @"
@echo off
pwsh -ExecutionPolicy Bypass -File "$launcherPath" %*
"@

    Set-Content -Path (Join-Path $installDir "ai-team.cmd") -Value $cmdLauncher -Encoding ASCII
    Set-Content -Path (Join-Path $installDir "ai-new.cmd") -Value $cmdLauncher -Encoding ASCII

    $currentUserPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $pathEntries = @()
    if (-not [string]::IsNullOrWhiteSpace($currentUserPath)) {
        $pathEntries = $currentUserPath.Split(';')
    }

    if ($pathEntries -notcontains $installDir) {
        $newUserPath = if ([string]::IsNullOrWhiteSpace($currentUserPath)) { $installDir } else { "$installDir;$currentUserPath" }
        [Environment]::SetEnvironmentVariable("Path", $newUserPath, "User")
    }

    if (($env:Path.Split(';')) -notcontains $installDir) {
        $env:Path = "$installDir;$env:Path"
    }

    Write-Host "[ai-team] Global launchers updated in: $installDir"
}

function Invoke-Refresh {
    param(
        [Parameter(Mandatory = $true)]
        [string]$TargetProjectPath,
        [string]$RepoArchiveUrl,
        [string]$Ref,
        [string]$InstallRoot,
        [bool]$CreateMcpTemplate,
        [bool]$Force,
        [bool]$SkipArchitectureScaffold,
        [bool]$SingleFolderMode,
        [bool]$SkipOnlineGithubTemplates,
        [bool]$EnableParallelFanout
    )

    if ([string]::IsNullOrWhiteSpace($InstallRoot)) {
        $InstallRoot = Join-Path $HOME ".ai-team-src"
    }

    try {
        $archiveCandidates = Get-ArchiveCandidates -RepoArchiveUrl $RepoArchiveUrl -Ref $Ref
        $downloadResult = Get-DownloadedAiTeamSource -ArchiveCandidates $archiveCandidates -InstallRoot $InstallRoot

        Write-Host "[ai-team] Downloaded latest source from: $($downloadResult.SourceUrl)"
        Invoke-Setup -TargetProjectPath $TargetProjectPath -SourceAiTeamPath $downloadResult.RepoPath -SetupScriptRoot $downloadResult.RepoPath -CreateMcpTemplate $CreateMcpTemplate -Force $Force -SkipArchitectureScaffold $SkipArchitectureScaffold -SingleFolderMode $SingleFolderMode -SkipOnlineGithubTemplates $SkipOnlineGithubTemplates -EnableParallelFanout $EnableParallelFanout
        Write-Host "[ai-team] Refresh complete for project: $TargetProjectPath"
        return
    }
    catch {
        $gitDir = Join-Path $PSScriptRoot ".git"
        if (Test-Path -LiteralPath $gitDir) {
            Write-Warning "GitHub archive download failed. Trying local git update at: $PSScriptRoot"
            & git -C $PSScriptRoot pull --ff-only
            if ($LASTEXITCODE -eq 0) {
                Invoke-Setup -TargetProjectPath $TargetProjectPath -SourceAiTeamPath $PSScriptRoot -SetupScriptRoot $PSScriptRoot -CreateMcpTemplate $CreateMcpTemplate -Force $Force -SkipArchitectureScaffold $SkipArchitectureScaffold -SingleFolderMode $SingleFolderMode -SkipOnlineGithubTemplates $SkipOnlineGithubTemplates -EnableParallelFanout $EnableParallelFanout
                Write-Host "[ai-team] Refresh complete from local git clone for project: $TargetProjectPath"
                return
            }
        }

        throw
    }
}

function Invoke-SelfUpdate {
    param(
        [Parameter(Mandatory = $true)]
        [string]$TargetProjectPath,
        [string]$RepoArchiveUrl,
        [string]$Ref,
        [string]$InstallRoot,
        [bool]$CreateMcpTemplate,
        [bool]$Force,
        [bool]$SkipArchitectureScaffold,
        [bool]$SingleFolderMode,
        [bool]$SkipOnlineGithubTemplates,
        [bool]$EnableParallelFanout
    )

    if ([string]::IsNullOrWhiteSpace($InstallRoot)) {
        $InstallRoot = Join-Path $HOME ".ai-team-src"
    }

    $stableRoot = Join-Path $InstallRoot "current"

    try {
        $archiveCandidates = Get-ArchiveCandidates -RepoArchiveUrl $RepoArchiveUrl -Ref $Ref
        $downloadResult = Get-DownloadedAiTeamSource -ArchiveCandidates $archiveCandidates -InstallRoot $InstallRoot

        if (Test-Path -LiteralPath $stableRoot) {
            Remove-Item -Path $stableRoot -Recurse -Force
        }
        New-Item -ItemType Directory -Path $stableRoot -Force | Out-Null

        Copy-Item -Path (Join-Path $downloadResult.RepoPath "*") -Destination $stableRoot -Recurse -Force

        Write-Host "[ai-team] Self-update downloaded from: $($downloadResult.SourceUrl)"
        Install-GlobalLaunchersFromSource -SourceRepoPath $stableRoot

        Invoke-Setup -TargetProjectPath $TargetProjectPath -SourceAiTeamPath $stableRoot -SetupScriptRoot $stableRoot -CreateMcpTemplate $CreateMcpTemplate -Force $Force -SkipArchitectureScaffold $SkipArchitectureScaffold -SingleFolderMode $SingleFolderMode -SkipOnlineGithubTemplates $SkipOnlineGithubTemplates -EnableParallelFanout $EnableParallelFanout
        Write-Host "[ai-team] Self-update complete. Project refreshed: $TargetProjectPath"
        return
    }
    catch {
        $gitDir = Join-Path $PSScriptRoot ".git"
        if (Test-Path -LiteralPath $gitDir) {
            Write-Warning "Self-update download failed. Trying local git update at: $PSScriptRoot"
            & git -C $PSScriptRoot pull --ff-only
            if ($LASTEXITCODE -eq 0) {
                Install-GlobalLaunchersFromSource -SourceRepoPath $PSScriptRoot
                Invoke-Setup -TargetProjectPath $TargetProjectPath -SourceAiTeamPath $PSScriptRoot -SetupScriptRoot $PSScriptRoot -CreateMcpTemplate $CreateMcpTemplate -Force $Force -SkipArchitectureScaffold $SkipArchitectureScaffold -SingleFolderMode $SingleFolderMode -SkipOnlineGithubTemplates $SkipOnlineGithubTemplates -EnableParallelFanout $EnableParallelFanout
                Write-Host "[ai-team] Self-update complete from local git clone. Project refreshed: $TargetProjectPath"
                return
            }
        }

        throw
    }
}

if (-not $CliArgs -or $CliArgs.Count -eq 0) {
    Show-Usage
    exit 1
}

$createMcpTemplate = $true
$force = $true
$skipArchitectureScaffold = $false
$singleFolderMode = $false
$skipOnlineGithubTemplates = $false
$onlineFirstMode = $false
$parallelReadyMode = $false
$enableParallelFanout = $false
$parentPath = (Get-Location).Path
$repoArchiveUrl = ""
$refreshRef = ""
$installRoot = ""
$refreshProjectPath = ""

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
        "--project" {
            if ($index + 1 -ge $CliArgs.Count) {
                throw "--project requires a path value"
            }
            $refreshProjectPath = $CliArgs[$index + 1]
            $index++
        }
        "--repo-archive-url" {
            if ($index + 1 -ge $CliArgs.Count) {
                throw "--repo-archive-url requires a URL value"
            }
            $repoArchiveUrl = $CliArgs[$index + 1]
            $index++
        }
        "--ref" {
            if ($index + 1 -ge $CliArgs.Count) {
                throw "--ref requires a git ref value"
            }
            $refreshRef = $CliArgs[$index + 1]
            $index++
        }
        "--install-root" {
            if ($index + 1 -ge $CliArgs.Count) {
                throw "--install-root requires a path value"
            }
            $installRoot = $CliArgs[$index + 1]
            $index++
        }
        "--skip-arch" {
            $skipArchitectureScaffold = $true
        }
        "--single-folder" {
            $singleFolderMode = $true
        }
        "--skip-online" {
            $skipOnlineGithubTemplates = $true
        }
        "--online-first" {
            $onlineFirstMode = $true
        }
        "--parallel-ready" {
            $parallelReadyMode = $true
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

if ($parallelReadyMode) {
    $onlineFirstMode = $true
    $enableParallelFanout = $true
}

if ($onlineFirstMode) {
    $singleFolderMode = $true
    $skipArchitectureScaffold = $true
    $createMcpTemplate = $false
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
        Invoke-Setup -TargetProjectPath $tokens[1] -CreateMcpTemplate $createMcpTemplate -Force $force -SkipArchitectureScaffold $skipArchitectureScaffold -SingleFolderMode $singleFolderMode -SkipOnlineGithubTemplates $skipOnlineGithubTemplates -EnableParallelFanout $enableParallelFanout
        exit $LASTEXITCODE
    }
    "^refresh$" {
        if ($tokens.Count -ge 2 -and [string]::IsNullOrWhiteSpace($refreshRef)) {
            $refreshRef = $tokens[1]
        }

        if ($refreshRef -match "^(help|-h|--help)$") {
            Show-Usage
            exit 0
        }

        $targetProjectPath = if ([string]::IsNullOrWhiteSpace($refreshProjectPath)) { (Get-Location).Path } else { $refreshProjectPath }
        Invoke-Refresh -TargetProjectPath $targetProjectPath -RepoArchiveUrl $repoArchiveUrl -Ref $refreshRef -InstallRoot $installRoot -CreateMcpTemplate $createMcpTemplate -Force $force -SkipArchitectureScaffold $skipArchitectureScaffold -SingleFolderMode $singleFolderMode -SkipOnlineGithubTemplates $skipOnlineGithubTemplates -EnableParallelFanout $enableParallelFanout
        exit $LASTEXITCODE
    }
    "^self-update$" {
        if ($tokens.Count -ge 2 -and [string]::IsNullOrWhiteSpace($refreshRef)) {
            $refreshRef = $tokens[1]
        }

        if ($refreshRef -match "^(help|-h|--help)$") {
            Show-Usage
            exit 0
        }

        $targetProjectPath = if ([string]::IsNullOrWhiteSpace($refreshProjectPath)) { (Get-Location).Path } else { $refreshProjectPath }
        Invoke-SelfUpdate -TargetProjectPath $targetProjectPath -RepoArchiveUrl $repoArchiveUrl -Ref $refreshRef -InstallRoot $installRoot -CreateMcpTemplate $createMcpTemplate -Force $force -SkipArchitectureScaffold $skipArchitectureScaffold -SingleFolderMode $singleFolderMode -SkipOnlineGithubTemplates $skipOnlineGithubTemplates -EnableParallelFanout $enableParallelFanout
        exit $LASTEXITCODE
    }
    "^new$" {
        if ($tokens.Count -lt 2) {
            throw "ai-team new requires <project-name>"
        }
        $targetProjectPath = Join-Path $parentPath $tokens[1]
        Invoke-Setup -TargetProjectPath $targetProjectPath -CreateMcpTemplate $createMcpTemplate -Force $force -SkipArchitectureScaffold $skipArchitectureScaffold -SingleFolderMode $singleFolderMode -SkipOnlineGithubTemplates $skipOnlineGithubTemplates -EnableParallelFanout $enableParallelFanout
        exit $LASTEXITCODE
    }
    default {
        $targetProjectPath = Join-Path $parentPath $command
        Invoke-Setup -TargetProjectPath $targetProjectPath -CreateMcpTemplate $createMcpTemplate -Force $force -SkipArchitectureScaffold $skipArchitectureScaffold -SingleFolderMode $singleFolderMode -SkipOnlineGithubTemplates $skipOnlineGithubTemplates -EnableParallelFanout $enableParallelFanout
        exit $LASTEXITCODE
    }
}
