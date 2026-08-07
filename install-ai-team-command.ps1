[CmdletBinding()]
param([switch]$WhatIf)

$ErrorActionPreference = 'Stop'
$RequiredModuleVersion = '5.2.0'
$packageRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$moduleManifest = Join-Path $packageRoot 'powershell/AITeam/AITeam.psd1'
$module = Test-ModuleManifest -Path $moduleManifest -ErrorAction Stop
if ($module.Version.ToString() -ne $RequiredModuleVersion) { throw "This compatibility shim requires AITeam $RequiredModuleVersion exactly." }
Import-Module -Name $moduleManifest -RequiredVersion $RequiredModuleVersion -Force -ErrorAction Stop

# One-release compatibility path: install only the exact, remotely attested stable module.
# No PowerShell profile content or mutable script path is created.
$result = Update-AITeamModule -Version $RequiredModuleVersion -WhatIf:$WhatIf
$result | ConvertTo-Json -Depth 16 -Compress | Write-Output
exit $result.exit_code
