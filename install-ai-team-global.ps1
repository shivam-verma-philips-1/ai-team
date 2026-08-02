param()

$ErrorActionPreference = "Stop"

$repoRoot = $PSScriptRoot
$launcherPath = Join-Path $repoRoot "ai-team-launcher.ps1"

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

$cmdAlias = @"
@echo off
pwsh -ExecutionPolicy Bypass -File "$launcherPath" %*
"@

Set-Content -Path (Join-Path $installDir "ai-team.cmd") -Value $cmdLauncher -Encoding ASCII
Set-Content -Path (Join-Path $installDir "ai-new.cmd") -Value $cmdAlias -Encoding ASCII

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

Write-Host "Installed ai-team global launchers to: $installDir"
Write-Host "Commands available after opening a new shell: ai-team, ai-new"
Write-Host "Current session can use them now if PATH refresh succeeded."
Write-Host "Examples:"
Write-Host "  ai-team my-app"
Write-Host "  ai-team existing C:\Projects\existing-app"
Write-Host "  ai-team refresh"
Write-Host "  ai-team refresh v3"
Write-Host "  ai-team self-update"
Write-Host "  ai-team self-update v3"
