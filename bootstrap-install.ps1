param(
    [string]$RepoArchiveUrl = "https://github.com/shivam-verma-philips-1/ai-team/archive/refs/heads/feature/awesome-copilot-adoption-v4.3.zip",
    [string]$InstallRoot = (Join-Path $HOME ".ai-team-src")
)

$ErrorActionPreference = "Stop"

if (-not (Get-Command pwsh -ErrorAction SilentlyContinue)) {
    throw "PowerShell 7 (pwsh) is required."
}

New-Item -ItemType Directory -Path $InstallRoot -Force | Out-Null
$zipPath = Join-Path $InstallRoot "ai-team.zip"
$extractRoot = Join-Path $InstallRoot "extract"

if (Test-Path -LiteralPath $extractRoot) {
    Remove-Item -Recurse -Force $extractRoot
}

Invoke-WebRequest -Uri $RepoArchiveUrl -OutFile $zipPath
Expand-Archive -LiteralPath $zipPath -DestinationPath $extractRoot -Force

$repoDir = Get-ChildItem -LiteralPath $extractRoot -Directory | Select-Object -First 1
if (-not $repoDir) {
    throw "Unable to locate extracted ai-team repository content."
}

$installerPath = Join-Path $repoDir.FullName "install-ai-team-global.ps1"
if (-not (Test-Path -LiteralPath $installerPath)) {
    throw "install-ai-team-global.ps1 not found in extracted repository."
}

& pwsh -ExecutionPolicy Bypass -File $installerPath

Write-Host "Bootstrap install complete from: $RepoArchiveUrl"
