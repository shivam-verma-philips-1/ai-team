param()

$ErrorActionPreference = "Stop"

$installDir = Join-Path $HOME "bin"
$filesToRemove = @(
    Join-Path $installDir "ai-team.cmd",
    Join-Path $installDir "ai-new.cmd"
)

foreach ($filePath in $filesToRemove) {
    if (Test-Path -LiteralPath $filePath) {
        Remove-Item -LiteralPath $filePath -Force
    }
}

$currentUserPath = [Environment]::GetEnvironmentVariable("Path", "User")
if (-not [string]::IsNullOrWhiteSpace($currentUserPath)) {
    $pathEntries = $currentUserPath.Split(';') | Where-Object { $_ -and $_ -ne $installDir }
    $newUserPath = ($pathEntries -join ';').Trim(';')
    [Environment]::SetEnvironmentVariable("Path", $newUserPath, "User")
}

$sessionEntries = $env:Path.Split(';') | Where-Object { $_ -and $_ -ne $installDir }
$env:Path = $sessionEntries -join ';'

Write-Host "Removed ai-team global launchers from: $installDir"
Write-Host "Open a new shell to confirm ai-team is no longer on PATH."
