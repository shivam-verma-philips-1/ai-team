$packageName = 'ai-team'
$toolsDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
$repoRoot = Split-Path -Parent $toolsDir

& pwsh -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'uninstall-ai-team-global.ps1')
