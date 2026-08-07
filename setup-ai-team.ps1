[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$TargetProjectPath,
    [string]$SourceAiTeamPath = $PSScriptRoot,
    [switch]$CreateMcpTemplate,
    [switch]$Force,
    [switch]$SkipArchitectureScaffold,
    [switch]$ApproveHooks
)

$ErrorActionPreference = 'Stop'
$RequiredModuleVersion = '5.2.0'
$packageRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$requestedSource = [System.IO.Path]::GetFullPath($SourceAiTeamPath)
$comparison = if ([System.OperatingSystem]::IsWindows()) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }

if (-not [string]::Equals($requestedSource, $packageRoot, $comparison)) {
    $result = [PSCustomObject]@{ operation = 'install'; success = $false; healthy = $false; exit_code = 1; warnings = @(); errors = @('The compatibility shim does not accept unsigned offline source paths.') }
    $result | ConvertTo-Json -Depth 8 -Compress | Write-Output
    exit $result.exit_code
}

$moduleManifest = Join-Path $packageRoot 'powershell/AITeam/AITeam.psd1'
$module = Test-ModuleManifest -Path $moduleManifest -ErrorAction Stop
if ($module.Version.ToString() -ne $RequiredModuleVersion) { throw "This compatibility shim requires AITeam $RequiredModuleVersion exactly." }
Import-Module -Name $moduleManifest -RequiredVersion $RequiredModuleVersion -Force -ErrorAction Stop

$warnings = @()
if ($CreateMcpTemplate) { $warnings += '-CreateMcpTemplate is retired; existing MCP configuration is always preserved.' }
if ($Force) { $warnings += '-Force is retired and does not imply hook consent.' }
if ($SkipArchitectureScaffold) { $warnings += '-SkipArchitectureScaffold is retired; protected architecture content is always preserved.' }

$result = Install-AITeamProject -Path $TargetProjectPath -Version $RequiredModuleVersion -ApproveHooks:$ApproveHooks
if ($warnings.Count -gt 0) { $result.warnings = @($result.warnings) + $warnings }
$result | ConvertTo-Json -Depth 16 -Compress | Write-Output
exit $result.exit_code
