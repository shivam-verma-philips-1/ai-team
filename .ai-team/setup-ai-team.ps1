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
$RequiredModuleVersion = '6.0.0'
function Get-AITeamBootstrapCanonicalHash {
    param([Parameter(Mandatory)][string]$Path)

    $text = [IO.File]::ReadAllText($Path,[Text.UTF8Encoding]::new($false,$true)) -replace "`r`n","`n" -replace "`r","`n"
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.UTF8Encoding]::new($false).GetBytes($text)))
}

function Resolve-AITeamProtectedModuleManifest {
    param([Parameter(Mandatory)][string]$Version)

    $comparison = if ([OperatingSystem]::IsWindows()) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
    $forbiddenMode = [IO.UnixFileMode]::GroupRead -bor [IO.UnixFileMode]::GroupWrite -bor [IO.UnixFileMode]::GroupExecute -bor [IO.UnixFileMode]::OtherRead -bor [IO.UnixFileMode]::OtherWrite -bor [IO.UnixFileMode]::OtherExecute
    $testProtected = {
        param([string]$Path,[bool]$Container)
        if (-not (Test-Path -LiteralPath $Path -PathType $(if($Container){'Container'}else{'Leaf'}))) { return $false }
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or @($item.LinkType) -contains 'HardLink') { return $false }
        if ([OperatingSystem]::IsWindows()) {
            $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
            $currentSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            if ($acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -ne $currentSid) { return $false }
            foreach ($rule in @($acl.Access | Where-Object AccessControlType -EQ Allow)) {
                $sid = $rule.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value
                if ($sid -ne $currentSid -and $sid -notin @('S-1-5-18','S-1-5-32-544')) { return $false }
            }
            return $true
        }
        return ([IO.File]::GetUnixFileMode($Path) -band $forbiddenMode) -eq 0
    }

    foreach ($rootText in @($env:PSModulePath -split [IO.Path]::PathSeparator | Where-Object { $_ })) {
        try {
            $root = [IO.Path]::GetFullPath($rootText)
            $candidate = [IO.Path]::GetFullPath((Join-Path $root "AITeam/$Version"))
            $relativeCandidate = [IO.Path]::GetRelativePath($root,$candidate)
            if ([IO.Path]::IsPathRooted($relativeCandidate) -or $relativeCandidate -eq '..' -or $relativeCandidate.StartsWith("..$([IO.Path]::DirectorySeparatorChar)",$comparison)) { continue }
            $recordPath = Join-Path $candidate '.ai-team-provenance.json'
            if (-not (& $testProtected $candidate $true) -or -not (& $testProtected $recordPath $false)) { continue }
            $record = Get-Content -LiteralPath $recordPath -Raw -ErrorAction Stop | ConvertFrom-Json -Depth 32 -ErrorAction Stop
            if ($record.schema_version -ne 1 -or $record.version -ne $Version -or $record.source_ref -ne "refs/tags/v$Version") { continue }
            $expected = @($record.files.PSObject.Properties)
            if ($expected.Count -eq 0) { continue }
            $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $valid = $true
            foreach ($property in $expected) {
                $relative = [string]$property.Name
                if ([IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\/])\.\.([\/]|$)' -or -not $seen.Add($relative)) { $valid=$false; break }
                $path = [IO.Path]::GetFullPath((Join-Path $candidate $relative))
                $inside = [IO.Path]::GetRelativePath($candidate,$path)
                if ([IO.Path]::IsPathRooted($inside) -or $inside -eq '..' -or $inside.StartsWith("..$([IO.Path]::DirectorySeparatorChar)",$comparison) -or -not (& $testProtected $path $false) -or (Get-AITeamBootstrapCanonicalHash -Path $path) -ne [string]$property.Value) { $valid=$false; break }
            }
            if (-not $valid) { continue }
            $actual = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $pending = [Collections.Generic.Stack[string]]::new(); $pending.Push($candidate)
            while ($pending.Count -gt 0 -and $valid) {
                $directory = $pending.Pop()
                foreach ($item in @(Get-ChildItem -LiteralPath $directory -Force -ErrorAction Stop)) {
                    if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { $valid=$false; break }
                    if ($item.PSIsContainer) { $pending.Push($item.FullName) }
                    elseif ($item.Name -ne '.ai-team-provenance.json') { [void]$actual.Add([IO.Path]::GetRelativePath($candidate,$item.FullName).Replace('\','/')) }
                }
            }
            if (-not $valid -or $actual.Count -ne $seen.Count -or @($actual | Where-Object { -not $seen.Contains($_) }).Count -gt 0) { continue }
            $manifestPath = Join-Path $candidate 'AITeam.psd1'
            $module = Test-ModuleManifest -Path $manifestPath -ErrorAction Stop
            if ($module.Version.ToString() -ne $Version) { continue }
            return $manifestPath
        }
        catch { continue }
    }
    throw "No protected, attested AITeam $Version module provenance record was found."
}
$packageRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$requestedSource = [System.IO.Path]::GetFullPath($SourceAiTeamPath)
$comparison = if ([System.OperatingSystem]::IsWindows()) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }

if (-not [string]::Equals($requestedSource, $packageRoot, $comparison)) {
    $result = [PSCustomObject]@{ operation = 'install'; success = $false; healthy = $false; exit_code = 1; warnings = @(); errors = @('The compatibility shim does not accept unsigned offline source paths.') }
    $result | ConvertTo-Json -Depth 8 -Compress | Write-Output
    exit $result.exit_code
}

$moduleManifest = Resolve-AITeamProtectedModuleManifest -Version $RequiredModuleVersion
Import-Module -Name $moduleManifest -RequiredVersion $RequiredModuleVersion -Force -ErrorAction Stop

$warnings = @()
if ($CreateMcpTemplate) { $warnings += '-CreateMcpTemplate is retired; existing MCP configuration is always preserved.' }
if ($Force) { $warnings += '-Force is retired and does not imply hook consent.' }
if ($SkipArchitectureScaffold) { $warnings += '-SkipArchitectureScaffold is retired; protected architecture content is always preserved.' }

$result = Install-AITeamProject -Path $TargetProjectPath -Version $RequiredModuleVersion -ApproveHooks:$ApproveHooks
if ($warnings.Count -gt 0) { $result.warnings = @($result.warnings) + $warnings }
$result | ConvertTo-Json -Depth 16 -Compress | Write-Output
exit $result.exit_code
