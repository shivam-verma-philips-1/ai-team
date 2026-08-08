Set-StrictMode -Version Latest

$script:PackageVersion = '6.0.0'
$script:SourceRepository = 'shivam-verma-philips-1/ai-team'
$script:SignerWorkflow = 'shivam-verma-philips-1/ai-team/.github/workflows/ai-team-release.yml'

function Test-AITeamSemanticVersion {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Version)

    return $Version -match '^v?(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$'
}

function Get-CanonicalTextSha256 {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Cannot hash missing file: $Path"
    }

    $content = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path), [System.Text.UTF8Encoding]::new($false, $true))
    $normalized = $content -replace "`r`n", "`n" -replace "`r", "`n"
    $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($normalized)
    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        return [Convert]::ToHexString($sha256.ComputeHash($bytes))
    }
    finally {
        $sha256.Dispose()
    }
}

function Get-AITeamCanonicalHash {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    return Get-CanonicalTextSha256 -Path $Path
}

function ConvertTo-AITeamRelativePath {
    param(
        [Parameter(Mandatory)][string]$RootPath,
        [Parameter(Mandatory)][string]$Path
    )

    return [System.IO.Path]::GetRelativePath($RootPath, $Path).Replace('\', '/')
}

function Test-AITeamReparsePoint {
    param([Parameter(Mandatory)][string]$Path)

    try {
        $attributes = [System.IO.File]::GetAttributes($Path)
    }
    catch {
        return $false
    }

    return ($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0
}

function Resolve-AITeamPackagePath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RootPath,
        [Parameter(Mandatory)][string]$RelativePath
    )

    $root = [System.IO.Path]::GetFullPath($RootPath)
    if (Test-AITeamReparsePoint -Path $root) {
        throw "Package root is a reparse point: $root"
    }

    if ([System.IO.Path]::IsPathRooted($RelativePath)) {
        throw "Package path escapes the allowed root: $RelativePath"
    }

    $candidate = [System.IO.Path]::GetFullPath((Join-Path $root $RelativePath))
    $relativeCandidate = [System.IO.Path]::GetRelativePath($root, $candidate)
    $parentPrefix = "..$([System.IO.Path]::DirectorySeparatorChar)"
    if ($relativeCandidate -eq '..' -or $relativeCandidate.StartsWith($parentPrefix, [System.StringComparison]::Ordinal) -or [System.IO.Path]::IsPathRooted($relativeCandidate)) {
        throw "Package path escapes the allowed root: $RelativePath"
    }
    if (Test-AITeamReparsePoint -Path $candidate) {
        throw "Package path traverses a reparse point: $candidate"
    }

    $current = Split-Path -Parent $candidate
    while ($current -and $current.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase)) {
        if (Test-AITeamReparsePoint -Path $current) {
            throw "Package path traverses a reparse point: $current"
        }
        if ($current -eq $root) { break }
        $current = Split-Path -Parent $current
    }

    return $candidate
}

function Get-AITeamManagedFileInventory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$PackageRoot,
        [switch]$IncludeSeedAssets
    )

    $root = [System.IO.Path]::GetFullPath($PackageRoot)
    # .ai-team is the single consolidated content folder: prompts, workflow, runtime scripts/skills,
    # the CLI (ai-team.ps1), the PowerShell module, and the installer/legacy shim all live under it.
    $managedRoots = @('AGENTS.md', '.ai-team', '.github/agents', '.github/hooks', '.github/skills')
    $excludedPrefixes = @(
        '.ai-team/package-manifest.json',
        '.ai-team/runtime/plan-gate-state.json',
        '.ai-team/runtime/delivery-gate-state.json',
        '.ai-team/runtime/context/',
        '.ai-team/runtime/work/',
        '.ai-team/runtime/deployments/',
        '.ai-team/runtime/overrides/',
        '.ai-team/runtime/policies/',
        '.ai-team/runtime/templates/',
        '.ai-team/architecture/',
        '.ai-team/runbooks/'
    )
    $seedAssets = @(
        '.ai-team/runtime/plan-gate-state.json',
        '.ai-team/runtime/delivery-gate-state.json'
    )

    $files = foreach ($managedRoot in $managedRoots) {
        $path = Join-Path $root $managedRoot
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            Get-Item -LiteralPath $path -Force
        }
        elseif (Test-Path -LiteralPath $path -PathType Container) {
            Get-ChildItem -LiteralPath $path -File -Recurse -Force
        }
    }

    return @($files |
        ForEach-Object { ConvertTo-AITeamRelativePath -RootPath $root -Path $_.FullName } |
        Where-Object {
            $relativePath = $_
            ($IncludeSeedAssets -and $seedAssets -contains $relativePath) -or
            -not ($excludedPrefixes | Where-Object { $relativePath -eq $_ -or $relativePath.StartsWith($_, [System.StringComparison]::OrdinalIgnoreCase) })
        } |
        Sort-Object -Unique)
}

function Get-AITeamSourceOnlyFiles {
    # Package templates are integrity-protected source material used to build
    # managed target files; they are not copied into installed projects.
    return @('.ai-team/templates/copilot-instructions.md')
}

function Read-AITeamInstallState {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    $data = $null
    $readError = $null
    try {
        $data = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop | ConvertFrom-Json -Depth 32 -ErrorAction Stop
    }
    catch {
        $readError = $_.Exception.Message
    }

    # Install state is reporting data only. It never authorizes paths or content.
    return [PSCustomObject]@{
        trusted   = $false
        data      = $data
        read_error = $readError
    }
}

function Test-AITeamPackageManifest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$PackageRoot,
        [string]$ManifestPath = (Join-Path $PackageRoot '.ai-team/package-manifest.json')
    )

    $errors = [System.Collections.Generic.List[string]]::new()
    try {
        $manifest = Get-Content -LiteralPath $ManifestPath -Raw -ErrorAction Stop | ConvertFrom-Json -Depth 32 -ErrorAction Stop
    }
    catch {
        return [PSCustomObject]@{ healthy = $false; exit_code = 1; errors = @("Manifest unreadable: $($_.Exception.Message)"); manifest = $null }
    }

    if (-not (Test-AITeamSemanticVersion -Version $manifest.package_version)) { $errors.Add('Package version is not valid semantic versioning.') }
    if ($manifest.source.repository -ne $script:SourceRepository) { $errors.Add('Package source repository is not trusted.') }
    if ($manifest.source.signer_workflow -ne $script:SignerWorkflow) { $errors.Add('Package signer workflow is not trusted.') }
    if ($manifest.hashes.algorithm -ne 'SHA256') { $errors.Add('Package hash algorithm must be SHA256.') }

    $expectedBlocks = @(Get-AITeamFixedManagedTextBlocks)
    $declaredBlocks = @($manifest.managed_text_blocks)
    if ($declaredBlocks.Count -ne $expectedBlocks.Count) {
        $errors.Add('Managed text block declarations do not match the fixed package contract.')
    }
    else {
        foreach ($expectedBlock in $expectedBlocks) {
            $declaredBlock = @($declaredBlocks | Where-Object { $_.path -eq $expectedBlock.path })[0]
            if (-not $declaredBlock -or $declaredBlock.begin_marker -cne $expectedBlock.begin_marker -or $declaredBlock.end_marker -cne $expectedBlock.end_marker -or $declaredBlock.source_path -cne $expectedBlock.source_path) {
                $errors.Add("Managed text block declaration is incorrect: $($expectedBlock.path)")
            }
        }
    }

    $expectedFiles = @(Get-AITeamManagedFileInventory -PackageRoot $PackageRoot -IncludeSeedAssets | Sort-Object)
    $managedFiles = @(Get-AITeamManagedFileInventory -PackageRoot $PackageRoot | Sort-Object)
    $hashProperties = @($manifest.hashes.files.PSObject.Properties)
    $actualFiles = @($hashProperties | ForEach-Object { $_.Name } | Sort-Object)
    if (Compare-Object -ReferenceObject $expectedFiles -DifferenceObject $actualFiles) {
        $errors.Add('Package hash inventory is incomplete or contains undeclared files.')
    }
    $expectedDeclarations = @('AGENTS.md', '.ai-team/**', '.github/agents/**', '.github/hooks/**', '.github/skills/**')
    if (Compare-Object -ReferenceObject $expectedDeclarations -DifferenceObject @($manifest.managed_files)) {
        $errors.Add('Managed file declarations do not match the fixed package contract.')
    }
    foreach ($expectedFile in $expectedFiles) {
        if (-not (@($manifest.managed_files | Where-Object { [System.Management.Automation.WildcardPattern]::new($_).IsMatch($expectedFile) }).Count -gt 0)) {
            $errors.Add("Managed file declarations do not cover: $expectedFile")
        }
    }

    foreach ($rule in @($manifest.mutable_paths) + @($manifest.protected_paths)) {
        $prefix = $rule -replace '\*\*$', ''
        if ($managedFiles | Where-Object { $_ -eq $prefix -or $_.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase) }) {
            $errors.Add("Managed hash inventory overlaps protected or mutable path: $rule")
        }
    }

    foreach ($property in $hashProperties) {
        try {
            $filePath = Resolve-AITeamPackagePath -RootPath $PackageRoot -RelativePath $property.Name
            if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
                $errors.Add("Managed file is missing: $($property.Name)")
            }
            elseif ((Get-CanonicalTextSha256 -Path $filePath) -ne $property.Value) {
                $errors.Add("Managed file hash differs: $($property.Name)")
            }
        }
        catch {
            $errors.Add($_.Exception.Message)
        }
    }

    return [PSCustomObject]@{ healthy = ($errors.Count -eq 0); exit_code = if ($errors.Count -eq 0) { 0 } else { 1 }; errors = @($errors); manifest = $manifest }
}

function New-AITeamPackageManifest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$PackageRoot,
        [string]$PackageVersion = $script:PackageVersion
    )

    if (-not (Test-AITeamSemanticVersion -Version $PackageVersion)) {
        throw "PackageVersion must be semantic versioning: $PackageVersion"
    }

    $root = [System.IO.Path]::GetFullPath($PackageRoot)
    $files = Get-AITeamManagedFileInventory -PackageRoot $root -IncludeSeedAssets
    $hashes = [ordered]@{}
    foreach ($relativePath in $files) {
        $hashes[$relativePath] = Get-CanonicalTextSha256 -Path (Resolve-AITeamPackagePath -RootPath $root -RelativePath $relativePath)
    }

    return [PSCustomObject][ordered]@{
        schema_version = 1
        package_version = $PackageVersion.TrimStart('v')
        source = [ordered]@{
            repository = $script:SourceRepository
            signer_workflow = $script:SignerWorkflow
            stable_tag_prefix = 'v'
        }
        minimum_tools = [ordered]@{ powershell = '7.4.0'; git = '2.40.0'; gh = '2.96.0' }
        managed_files = @('AGENTS.md', '.ai-team/**', '.github/agents/**', '.github/hooks/**', '.github/skills/**')
        mutable_paths = @('.ai-team/runtime/context/**', '.ai-team/runtime/work/**', '.ai-team/runtime/deployments/**')
        protected_paths = @('.ai-team/runtime/plan-gate-state.json', '.ai-team/runtime/delivery-gate-state.json', '.ai-team/architecture/**', '.ai-team/runbooks/**', '.ai-team/runtime/overrides/**', '.ai-team/runtime/policies/**', '.ai-team/runtime/templates/**', '.vscode/mcp.json')
        managed_text_blocks = @(
            [ordered]@{ path = 'AGENTS.md'; begin_marker = '<!-- BEGIN AI-TEAM MANAGED BLOCK -->'; end_marker = '<!-- END AI-TEAM MANAGED BLOCK -->'; source_path = 'AGENTS.md' },
            [ordered]@{ path = '.github/copilot-instructions.md'; begin_marker = '<!-- BEGIN AI-TEAM MANAGED BLOCK -->'; end_marker = '<!-- END AI-TEAM MANAGED BLOCK -->'; source_path = '.ai-team/templates/copilot-instructions.md' },
            [ordered]@{ path = '.gitignore'; begin_marker = '# BEGIN AI-TEAM MANAGED BLOCK'; end_marker = '# END AI-TEAM MANAGED BLOCK'; source_path = $null }
        )
        hooks = @('.github/hooks/plan-gate.json', '.github/hooks/delivery-gate.json', '.github/hooks/session-start.json')
        seed_assets = @(
            [ordered]@{ path = '.ai-team/runtime/plan-gate-state.json'; copy_if_absent = $true },
            [ordered]@{ path = '.ai-team/runtime/delivery-gate-state.json'; copy_if_absent = $true }
        )
        hashes = [ordered]@{ algorithm = 'SHA256'; files = $hashes }
    }
}

function New-AITeamAttestationVerificationCommand {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ArtifactPath,
        [Parameter(Mandatory)][string]$ReleaseTag,
        [string]$BundlePath
    )

    if (-not (Test-AITeamSemanticVersion -Version $ReleaseTag)) {
        throw "ReleaseTag must be semantic versioning: $ReleaseTag"
    }

    $tag = if ($ReleaseTag.StartsWith('v')) { $ReleaseTag } else { "v$ReleaseTag" }
    $arguments = [System.Collections.Generic.List[string]]@('attestation', 'verify', $ArtifactPath, '--repo', $script:SourceRepository, '--signer-workflow', $script:SignerWorkflow, '--source-ref', "refs/tags/$tag")
    if ($BundlePath) {
        $arguments.Add('--bundle')
        $arguments.Add($BundlePath)
    }

    return [PSCustomObject]@{ FilePath = 'gh'; ArgumentList = @($arguments); SourceRef = "refs/tags/$tag" }
}

function Test-AITeamReleaseAttestation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ArtifactPath,
        [Parameter(Mandatory)][string]$ReleaseTag,
        [string]$BundlePath
    )

    $command = New-AITeamAttestationVerificationCommand -ArtifactPath $ArtifactPath -ReleaseTag $ReleaseTag -BundlePath $BundlePath
    $arguments = @($command.ArgumentList)
    $output = & $command.FilePath @arguments 2>&1
    $exitCode = $LASTEXITCODE
    return [PSCustomObject]@{ verified = ($exitCode -eq 0); exit_code = if ($exitCode -eq 0) { 0 } else { 1 }; command = $command; output = @($output) }
}

function New-AITeamLifecycleResult {
    param(
        [Parameter(Mandatory)][string]$Operation,
        [bool]$Success = $true,
        [bool]$Healthy = $true,
        [ValidateSet(0, 1, 2, 3)][int]$ExitCode = 0,
        [string[]]$Warnings = @(),
        [string[]]$Errors = @(),
        [hashtable]$Properties = @{}
    )

    $result = [ordered]@{
        operation = $Operation
        success = $Success
        healthy = $Healthy
        exit_code = $ExitCode
        warnings = @($Warnings)
        errors = @($Errors)
    }
    foreach ($property in $Properties.GetEnumerator()) { $result[$property.Key] = $property.Value }
    return [PSCustomObject]$result
}

function Get-AITeamModuleRoot {
    # AITeam.psm1 lives at .ai-team/powershell/AITeam/ — three levels below the repo root.
    return (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..' '..' '..')).Path
}

function Test-AITeamWorkspacePath {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return $false }
    return -not (Test-AITeamReparsePoint -Path $Path)
}

function Test-AITeamGitWorkspace {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-AITeamWorkspacePath -Path $Path)) { return $false }
    $gitMetadata = Join-Path $Path '.git'
    if (-not (Test-Path -LiteralPath $gitMetadata)) { return $false }
    & git -C $Path rev-parse --is-inside-work-tree 2>$null | Out-Null
    return $LASTEXITCODE -eq 0
}

function Get-AITeamInstalledManifest {
    param([Parameter(Mandatory)][string]$Path)

    $manifestPath = Join-Path $Path '.ai-team/package-manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { return $null }
    try { return Get-Content -LiteralPath $manifestPath -Raw -ErrorAction Stop | ConvertFrom-Json -Depth 32 -ErrorAction Stop }
    catch { return $null }
}

function Test-AITeamManagedTextBlock {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$BeginMarker, [Parameter(Mandatory)][string]$EndMarker)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    $content = Get-Content -LiteralPath $Path -Raw -ErrorAction SilentlyContinue
    $begins = [regex]::Matches($content, [regex]::Escape($BeginMarker)).Count
    $ends = [regex]::Matches($content, [regex]::Escape($EndMarker)).Count
    if ($begins -ne 1 -or $ends -ne 1) { return $false }
    return $content.IndexOf($BeginMarker, [System.StringComparison]::Ordinal) -lt $content.IndexOf($EndMarker, [System.StringComparison]::Ordinal)
}

function Get-AITeamFixedManagedTextBlocks {
    return @(
        [PSCustomObject]@{ path = 'AGENTS.md'; begin_marker = '<!-- BEGIN AI-TEAM MANAGED BLOCK -->'; end_marker = '<!-- END AI-TEAM MANAGED BLOCK -->'; source_path = 'AGENTS.md' },
        [PSCustomObject]@{ path = '.github/copilot-instructions.md'; begin_marker = '<!-- BEGIN AI-TEAM MANAGED BLOCK -->'; end_marker = '<!-- END AI-TEAM MANAGED BLOCK -->'; source_path = '.ai-team/templates/copilot-instructions.md' },
        [PSCustomObject]@{ path = '.gitignore'; begin_marker = '# BEGIN AI-TEAM MANAGED BLOCK'; end_marker = '# END AI-TEAM MANAGED BLOCK'; source_path = $null }
    )
}

function Test-AITeamIgnorePolicy {
    param([Parameter(Mandatory)][string]$Path)

    $ignorePath = Join-Path $Path '.gitignore'
    if (-not (Test-Path -LiteralPath $ignorePath -PathType Leaf)) { return $false }
    $lines = @(Get-Content -LiteralPath $ignorePath -ErrorAction SilentlyContinue | ForEach-Object { $_.Trim() })
    $missing = @(@('.ai-team/runtime/context/', '.ai-team/runtime/work/', '.ai-team/runtime/deployments/') | Where-Object { $lines -notcontains $_ })
    return $missing.Count -eq 0
}

function Test-AITeamSafeDestinationAncestors {
    param([Parameter(Mandatory)][string]$Path)

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $current = [System.IO.Path]::GetPathRoot($fullPath)
    $remainder = $fullPath.Substring($current.Length).TrimStart('\', '/')
    foreach ($part in $remainder -split '[\\/]' | Where-Object { $_ }) {
        $current = Join-Path $current $part
        if (Test-Path -LiteralPath $current) {
            if (Test-AITeamReparsePoint -Path $current) { return $false }
        }
    }
    return $true
}

function Get-AITeamCurrentUserModuleRoot {
    return Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::MyDocuments)) 'PowerShell/Modules'
}

function Test-AITeamModulePathProtection {
    param([Parameter(Mandatory)][string]$Path,[Parameter(Mandatory)][bool]$Container)
    try {
        if (-not (Test-Path -LiteralPath $Path -PathType $(if($Container){'Container'}else{'Leaf'}))) { return $false }
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or @($item.LinkType) -contains 'HardLink') { return $false }
        if ([OperatingSystem]::IsWindows()) {
            $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
            $currentSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            if (-not $acl.AreAccessRulesProtected -or $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -ne $currentSid) { return $false }
            foreach ($rule in @($acl.Access | Where-Object AccessControlType -EQ Allow)) {
                $sid = $rule.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value
                if ($sid -ne $currentSid) { return $false }
            }
            return $true
        }
        $forbidden = [IO.UnixFileMode]::GroupRead -bor [IO.UnixFileMode]::GroupWrite -bor [IO.UnixFileMode]::GroupExecute -bor [IO.UnixFileMode]::OtherRead -bor [IO.UnixFileMode]::OtherWrite -bor [IO.UnixFileMode]::OtherExecute
        return ([IO.File]::GetUnixFileMode($Path) -band $forbidden) -eq 0
    }
    catch { return $false }
}

function Test-AITeamModuleProvenance {
    param(
        [Parameter(Mandatory)][string]$Destination,
        [Parameter(Mandatory)][string]$Version,
        [Parameter(Mandatory)][object]$TrustedPackageManifest,
        [Parameter(Mandatory)][string]$SourceRef
    )
    try {
        if (-not (Test-AITeamModulePathProtection -Path $Destination -Container $true)) { return $false }
        $recordPath = Join-Path $Destination '.ai-team-provenance.json'
        if (-not (Test-AITeamModulePathProtection -Path $recordPath -Container $false)) { return $false }
        $record = Get-Content -LiteralPath $recordPath -Raw -ErrorAction Stop | ConvertFrom-Json -Depth 32 -ErrorAction Stop
        if ($record.schema_version -ne 1 -or $record.version -ne $Version -or $record.source_ref -ne $SourceRef -or $SourceRef -ne "refs/tags/v$Version") { return $false }
        $expected = @($TrustedPackageManifest.hashes.files.PSObject.Properties | Where-Object Name -Like '.ai-team/powershell/AITeam/*')
        $recordFiles = @($record.files.PSObject.Properties)
        if ($expected.Count -eq 0 -or $recordFiles.Count -ne $expected.Count) { return $false }
        $expectedNames = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($property in $expected) {
            $relative = $property.Name.Substring('.ai-team/powershell/AITeam/'.Length)
            [void]$expectedNames.Add($relative)
            $recordProperty = $record.files.PSObject.Properties[$relative]
            $path = Resolve-AITeamPackagePath -RootPath $Destination -RelativePath $relative
            if ($null -eq $recordProperty -or [string]$recordProperty.Value -ne [string]$property.Value -or -not (Test-AITeamModulePathProtection -Path $path -Container $false) -or (Get-CanonicalTextSha256 -Path $path) -ne [string]$property.Value) { return $false }
        }
        $pending = [Collections.Generic.Stack[string]]::new(); $pending.Push([IO.Path]::GetFullPath($Destination))
        while ($pending.Count -gt 0) {
            $directory = $pending.Pop()
            foreach ($item in @(Get-ChildItem -LiteralPath $directory -Force -ErrorAction Stop)) {
                if ($item.PSIsContainer) {
                    if (-not (Test-AITeamModulePathProtection -Path $item.FullName -Container $true)) { return $false }
                    $pending.Push($item.FullName)
                }
                else {
                    if (-not (Test-AITeamModulePathProtection -Path $item.FullName -Container $false)) { return $false }
                    $relative = [IO.Path]::GetRelativePath($Destination,$item.FullName).Replace('\','/')
                    if ($relative -ne '.ai-team-provenance.json' -and -not $expectedNames.Contains($relative)) { return $false }
                }
            }
        }
        return $true
    }
    catch { return $false }
}

function Write-AITeamModuleProvenance {
    param(
        [Parameter(Mandatory)][string]$Destination,
        [Parameter(Mandatory)][string]$Version,
        [Parameter(Mandatory)][object]$TrustedPackageManifest,
        [Parameter(Mandatory)][string]$SourceRef
    )
    if ($SourceRef -ne "refs/tags/v$Version") { throw 'Module provenance source ref does not match the exact version.' }
    if (-not (Test-Path -LiteralPath $Destination -PathType Container) -or (Test-AITeamReparsePoint -Path $Destination) -or -not (Test-AITeamSafeDestinationAncestors -Path $Destination)) { throw 'Installed module destination is unsafe for provenance.' }
    $files = [ordered]@{}
    foreach ($property in @($TrustedPackageManifest.hashes.files.PSObject.Properties | Where-Object Name -Like '.ai-team/powershell/AITeam/*' | Sort-Object Name)) {
        $relative = $property.Name.Substring('.ai-team/powershell/AITeam/'.Length)
        $path = Resolve-AITeamPackagePath -RootPath $Destination -RelativePath $relative
        if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or (Get-CanonicalTextSha256 -Path $path) -ne [string]$property.Value) { throw "Installed module provenance hash differs: $relative" }
        $files[$relative] = [string]$property.Value
    }
    if ($files.Count -eq 0) { throw 'Installed module provenance has no trusted files.' }
    $record = [ordered]@{ schema_version=1; version=$Version; source_ref=$SourceRef; files=$files }
    $recordPath = Join-Path $Destination '.ai-team-provenance.json'
    $tempPath = Join-Path $Destination ".ai-team-provenance.$([Guid]::NewGuid().ToString('N')).tmp"
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes(($record | ConvertTo-Json -Depth 32))
    $stream = [IO.File]::Open($tempPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $stream.Write($bytes); $stream.Flush($true) } finally { $stream.Dispose() }
    [IO.File]::Move($tempPath,$recordPath,$true)
    if ([OperatingSystem]::IsWindows()) {
        $currentSid = [Security.Principal.WindowsIdentity]::GetCurrent().User
        $items = @(Get-ChildItem -LiteralPath $Destination -Recurse -Force | Sort-Object { $_.FullName.Length } -Descending) + @(Get-Item -LiteralPath $Destination -Force)
        foreach ($item in $items) {
            if ($item.PSIsContainer) {
                $acl = [Security.AccessControl.DirectorySecurity]::new()
                $inheritance = [Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
            }
            else {
                $acl = [Security.AccessControl.FileSecurity]::new()
                $inheritance = [Security.AccessControl.InheritanceFlags]::None
            }
            $acl.SetOwner($currentSid)
            $acl.SetAccessRuleProtection($true,$false)
            $rule = [Security.AccessControl.FileSystemAccessRule]::new($currentSid,[Security.AccessControl.FileSystemRights]::FullControl,$inheritance,[Security.AccessControl.PropagationFlags]::None,[Security.AccessControl.AccessControlType]::Allow)
            [void]$acl.AddAccessRule($rule)
            Set-Acl -LiteralPath $item.FullName -AclObject $acl -ErrorAction Stop
        }
    }
    else {
        foreach ($item in @(Get-ChildItem -LiteralPath $Destination -Recurse -Force)) {
            if ($item.PSIsContainer) { [IO.File]::SetUnixFileMode($item.FullName,[IO.UnixFileMode]'UserRead, UserWrite, UserExecute') }
            else { [IO.File]::SetUnixFileMode($item.FullName,[IO.UnixFileMode]'UserRead, UserWrite') }
        }
        [IO.File]::SetUnixFileMode($Destination,[IO.UnixFileMode]'UserRead, UserWrite, UserExecute')
    }
    if (-not (Test-AITeamModuleProvenance -Destination $Destination -Version $Version -TrustedPackageManifest $TrustedPackageManifest -SourceRef $SourceRef)) { throw 'Installed module provenance or protection verification failed.' }
    return $recordPath
}

function New-AITeamModuleStagingDestination {
    param([Parameter(Mandatory)][string]$Destination)

    $fullDestination = [System.IO.Path]::GetFullPath($Destination)
    $destinationParent = [System.IO.Path]::GetDirectoryName($fullDestination)
    if (-not $destinationParent) { throw 'The module destination must have a parent directory.' }
    $destinationName = [System.IO.Path]::GetFileName($fullDestination)
    return Join-Path $destinationParent ".AITeam-$destinationName-$([Guid]::NewGuid()).staging"
}

function Test-AITeamAtomicModuleMovePaths {
    param(
        [Parameter(Mandatory)][string]$StagingPath,
        [Parameter(Mandatory)][string]$DestinationPath
    )

    $stagingParent = [System.IO.Path]::GetFullPath([System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($StagingPath)))
    $destinationParent = [System.IO.Path]::GetFullPath([System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($DestinationPath)))
    $comparison = if ([System.OperatingSystem]::IsWindows()) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
    return [string]::Equals($stagingParent, $destinationParent, $comparison)
}

function Remove-AITeamModuleStagingSafely {
    param(
        [Parameter(Mandatory)][string]$StagingPath,
        [Parameter(Mandatory)][string]$DestinationPath
    )

    try {
        if (-not (Test-AITeamAtomicModuleMovePaths -StagingPath $StagingPath -DestinationPath $DestinationPath)) { return $false }
        $fullStaging = [System.IO.Path]::GetFullPath($StagingPath)
        $destinationName = [System.IO.Path]::GetFileName([System.IO.Path]::GetFullPath($DestinationPath))
        $stagingName = [System.IO.Path]::GetFileName($fullStaging)
        $comparison = if ([System.OperatingSystem]::IsWindows()) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
        if (-not $stagingName.StartsWith(".AITeam-$destinationName-", $comparison) -or -not $stagingName.EndsWith('.staging', $comparison)) { return $false }
        if (-not (Test-Path -LiteralPath $fullStaging)) { return $true }
        if (-not (Test-Path -LiteralPath $fullStaging -PathType Container)) { return $false }
        if (-not (Test-AITeamSafeDestinationAncestors -Path $fullStaging) -or (Test-AITeamReparsePoint -Path $fullStaging)) { return $false }
        Remove-Item -LiteralPath $fullStaging -Recurse -Force -ErrorAction Stop
        return -not (Test-Path -LiteralPath $fullStaging)
    }
    catch {
        return $false
    }
}

function Test-AITeamModuleStagingIntegrity {
    param(
        [Parameter(Mandatory)][object]$TrustedPackageManifest,
        [Parameter(Mandatory)][string]$StagingModulePath
    )

    try {
        if (-not (Test-Path -LiteralPath $StagingModulePath -PathType Container)) { return $false }
        if (-not (Test-AITeamSafeDestinationAncestors -Path $StagingModulePath)) { return $false }
        if (Test-AITeamReparsePoint -Path $StagingModulePath) { return $false }

        $modulePrefix = '.ai-team/powershell/AITeam/'
        $moduleHashProperties = @($TrustedPackageManifest.hashes.files.PSObject.Properties | Where-Object { $_.Name.StartsWith($modulePrefix, [System.StringComparison]::Ordinal) })
        if ($moduleHashProperties.Count -eq 0) { return $false }

        $expectedHashes = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
        $expectedDirectories = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($property in $moduleHashProperties) {
            $relative = $property.Name.Substring($modulePrefix.Length)
            if (-not $relative -or $expectedHashes.ContainsKey($relative)) { return $false }
            $expectedHashes.Add($relative, [string]$property.Value)
            $parent = [System.IO.Path]::GetDirectoryName($relative.Replace('/', [System.IO.Path]::DirectorySeparatorChar))
            while ($parent) {
                [void]$expectedDirectories.Add($parent.Replace('\', '/'))
                $parent = [System.IO.Path]::GetDirectoryName($parent)
            }
        }

        $actualFiles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        $actualDirectories = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        $pendingDirectories = [System.Collections.Generic.Queue[string]]::new()
        $pendingDirectories.Enqueue([System.IO.Path]::GetFullPath($StagingModulePath))
        while ($pendingDirectories.Count -gt 0) {
            $directory = $pendingDirectories.Dequeue()
            foreach ($item in Get-ChildItem -LiteralPath $directory -Force -ErrorAction Stop) {
                if (Test-AITeamReparsePoint -Path $item.FullName) { return $false }
                $relative = ConvertTo-AITeamRelativePath -RootPath $StagingModulePath -Path $item.FullName
                if ($item.PSIsContainer) {
                    if (-not $actualDirectories.Add($relative)) { return $false }
                    $pendingDirectories.Enqueue($item.FullName)
                }
                elseif (Test-Path -LiteralPath $item.FullName -PathType Leaf) {
                    if (-not $actualFiles.Add($relative)) { return $false }
                }
                else { return $false }
            }
        }

        if ($actualFiles.Count -ne $expectedHashes.Count -or $actualDirectories.Count -ne $expectedDirectories.Count) { return $false }
        foreach ($relative in $actualFiles) {
            if (-not $expectedHashes.ContainsKey($relative)) { return $false }
        }
        foreach ($relative in $actualDirectories) {
            if (-not $expectedDirectories.Contains($relative)) { return $false }
        }
        foreach ($relative in $expectedHashes.Keys) {
            $stagedFile = Resolve-AITeamPackagePath -RootPath $StagingModulePath -RelativePath $relative
            if (-not (Test-Path -LiteralPath $stagedFile -PathType Leaf)) { return $false }
            if ((Get-AITeamCanonicalHash -Path $stagedFile) -ne $expectedHashes[$relative]) { return $false }
        }
        return $true
    }
    catch {
        return $false
    }
}

function Test-AITeamRemoteToolFloor {
    [CmdletBinding()]
    param()

    $errors = [System.Collections.Generic.List[string]]::new()
    if ($PSVersionTable.PSVersion -lt [version]'7.4.0') { $errors.Add('PowerShell 7.4.0 or later is required for remote operations.') }
    $gh = Get-Command -Name gh -ErrorAction SilentlyContinue
    if (-not $gh) {
        $errors.Add('GitHub CLI 2.96.0 or later is required for remote operations.')
    }
    else {
        $versionText = (& gh --version 2>$null | Select-Object -First 1)
        if (-not $versionText -or $versionText -notmatch '(\d+\.\d+\.\d+)' -or [version]$Matches[1] -lt [version]'2.96.0') {
            $errors.Add('GitHub CLI 2.96.0 or later is required for remote operations.')
        }
    }
    return [PSCustomObject]@{ healthy = ($errors.Count -eq 0); errors = @($errors) }
}

function Resolve-AITeamStableRelease {
    [CmdletBinding()]
    param([string]$Version)

    $requested = if ($Version) { $Version.TrimStart('v') } else { $null }
    if ($requested -and -not ($requested -match '^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$')) {
        throw 'Only stable MAJOR.MINOR.PATCH releases can be updated.'
    }

    $releaseArgs = [System.Collections.Generic.List[string]]@('release', 'view')
    if ($requested) { $releaseArgs.Add("v$requested") }
    $releaseArgs.Add('--repo'); $releaseArgs.Add($script:SourceRepository)
    $releaseArgs.Add('--json'); $releaseArgs.Add('tagName,isDraft,isPrerelease')
    $release = (& gh @releaseArgs 2>&1 | Out-String)
    if ($LASTEXITCODE -ne 0) { throw "Unable to resolve a stable AI Team release: $release" }
    $metadata = $release | ConvertFrom-Json -ErrorAction Stop
    if ($metadata.isDraft -or $metadata.isPrerelease -or $metadata.tagName -notmatch '^v\d+\.\d+\.\d+$') { throw 'Resolved release is not a stable tagged release.' }
    $resolvedVersion = $metadata.tagName.TrimStart('v')

    $cache = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-release-$([Guid]::NewGuid())"
    New-Item -ItemType Directory -Path $cache -Force | Out-Null
    $artifactName = "ai-team-$resolvedVersion.zip"
    $bundleName = "ai-team-$resolvedVersion.intoto.jsonl"
    $downloadOutput = & gh release download $metadata.tagName --repo $script:SourceRepository --pattern $artifactName --pattern $bundleName --dir $cache 2>&1
    if ($LASTEXITCODE -ne 0) { Remove-Item -LiteralPath $cache -Recurse -Force -ErrorAction SilentlyContinue; throw "Unable to download the release assets: $($downloadOutput | Out-String)" }
    $artifact = Join-Path $cache $artifactName
    $bundle = Join-Path $cache $bundleName
    if (-not (Test-Path -LiteralPath $artifact -PathType Leaf) -or -not (Test-Path -LiteralPath $bundle -PathType Leaf)) { throw 'Stable release assets are incomplete.' }
    return [PSCustomObject]@{ version = $resolvedVersion; artifact_path = $artifact; bundle_path = $bundle; cache_path = $cache }
}

function Resolve-AITeamMasterPreview {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    $cache = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-master-$([Guid]::NewGuid())"
    $archive = Join-Path $cache 'master.zip'
    New-Item -ItemType Directory -Path $cache -Force | Out-Null
    & gh api "repos/$script:SourceRepository/zipball/master" > $archive
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $archive -PathType Leaf)) { Remove-Item -LiteralPath $cache -Recurse -Force -ErrorAction SilentlyContinue; throw 'Unable to download master preview.' }
    $expanded = Join-Path $cache 'expanded'
    Expand-Archive -LiteralPath $archive -DestinationPath $expanded -Force
    $root = @(Get-ChildItem -LiteralPath $expanded -Directory -Force | Select-Object -First 1)[0].FullName
    $changed = foreach ($file in Get-ChildItem -LiteralPath $root -File -Recurse -Force) {
        $relative = [System.IO.Path]::GetRelativePath($root, $file.FullName).Replace('\', '/')
        $targetFile = Join-Path $Path $relative
        if (-not (Test-Path -LiteralPath $targetFile -PathType Leaf) -or (Get-AITeamCanonicalHash -Path $file.FullName) -ne (Get-AITeamCanonicalHash -Path $targetFile)) { $relative }
    }
    return [PSCustomObject]@{ version = 'master'; archive_path = $archive; changed_files = @($changed); errors = @() }
}

. (Join-Path $PSScriptRoot 'Private/Deployment.ps1')

function Install-AITeamProject {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$Version,
        [switch]$ApproveHooks
    )

    if (-not (Test-AITeamGitWorkspace -Path $Path)) {
        return New-AITeamLifecycleResult -Operation 'install' -Success $false -Healthy $false -ExitCode 1 -Errors @('Install requires an existing Git workspace.')
    }
    try {
        $verified = Resolve-AITeamVerifiedReleasePackage -Version $Version
        $plan = New-AITeamDeploymentPlan -Path $Path -PackageRoot $verified.package_root -ApproveHooks:$ApproveHooks -ReleaseProof $verified
        $deployment = Invoke-AITeamDeploymentPlan -Plan $plan -ApproveHooks:$ApproveHooks
        $deployWarnings = if (@($deployment.PSObject.Properties.Name) -contains 'warnings') { @($deployment.warnings) } else { @() }
        return New-AITeamLifecycleResult -Operation 'install' -Warnings $deployWarnings -Properties @{ path = [System.IO.Path]::GetFullPath($Path); installed_version = $deployment.version; changed_files = @($deployment.changed_files); backup_path = $deployment.backup_path; retired_legacy_paths = @(if (@($deployment.PSObject.Properties.Name) -contains 'retired_legacy_paths') { $deployment.retired_legacy_paths } else { @() }) }
    }
    catch {
        $message = $_.Exception.Message
        $exitCode = if ($message -match '^(CONFLICT:)|reparse point|hard link|Malformed managed block|modified managed') { 3 } else { 1 }
        return New-AITeamLifecycleResult -Operation 'install' -Success $false -Healthy $false -ExitCode $exitCode -Errors @($message -replace '^CONFLICT:\s*', '')
    }
}

function New-AITeamProject {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [switch]$ApproveHooks)

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    if (Test-Path -LiteralPath $fullPath) {
        if (-not (Test-AITeamWorkspacePath -Path $fullPath)) { return New-AITeamLifecycleResult -Operation 'new' -Success $false -Healthy $false -ExitCode 1 -Errors @('New requires a normal local directory path.') }
        $children = @(Get-ChildItem -LiteralPath $fullPath -Force)
        if ($children.Count -gt 0 -and -not (Test-AITeamGitWorkspace -Path $fullPath)) {
            return New-AITeamLifecycleResult -Operation 'new' -Success $false -Healthy $false -ExitCode 1 -Errors @('The target is a non-empty non-Git directory. Use ai-team install <path> instead.')
        }
    }
    if (-not $ApproveHooks) {
        return New-AITeamLifecycleResult -Operation 'new' -Success $false -Healthy $false -ExitCode 3 -Errors @('Hook changes require explicit consent. Re-run with -ApproveHooks.')
    }
    $createdDirectory = -not (Test-Path -LiteralPath $fullPath)
    try {
        if ($createdDirectory) { New-Item -ItemType Directory -Path $fullPath -ErrorAction Stop | Out-Null }
        if (-not (Test-AITeamGitWorkspace -Path $fullPath)) {
            & git -C $fullPath init --quiet
            if ($LASTEXITCODE -ne 0) { throw 'Unable to initialize the new Git workspace.' }
        }
        $install = Install-AITeamProject -Path $fullPath -ApproveHooks
        if (-not $install.success) { throw ($install.errors -join '; ') }
        return New-AITeamLifecycleResult -Operation 'new' -Properties @{ path = $fullPath; installed_version = $install.installed_version; changed_files = @($install.changed_files) }
    }
    catch {
        if ($createdDirectory -and (Test-Path -LiteralPath $fullPath)) { Remove-Item -LiteralPath $fullPath -Recurse -Force -ErrorAction SilentlyContinue }
        return New-AITeamLifecycleResult -Operation 'new' -Success $false -Healthy $false -ExitCode 1 -Errors @($_.Exception.Message)
    }
}

function Get-AITeamStatus {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [switch]$Json)

    $manifest = Get-AITeamInstalledManifest -Path $Path
    $stateCheck = Test-AITeamInstalledStateHealth -Path $Path
    $installed = $null -ne $stateCheck.state
    $warnings = [System.Collections.Generic.List[string]]::new()
    $drift = @()
    $conflicts = [System.Collections.Generic.List[string]]::new()
    foreach ($block in Get-AITeamFixedManagedTextBlocks) {
        $blockPath = Resolve-AITeamPackagePath -RootPath $Path -RelativePath $block.path
        if ((Test-Path -LiteralPath $blockPath -PathType Leaf) -and -not (Test-AITeamManagedTextBlock -Path $blockPath -BeginMarker $block.begin_marker -EndMarker $block.end_marker)) {
            $conflicts.Add("Malformed managed block: $($block.path)")
        }
    }
    $healthy = $false
    if ($installed) {
        $healthy = $stateCheck.healthy
        $drift = @($stateCheck.errors)
        if (-not $healthy) { $warnings.Add('Installed package drift or manifest validation errors were detected.') }
    }
    else { $warnings.Add('AI Team is not installed in this workspace.') }
    $statusExitCode = if ($conflicts.Count -gt 0) { 3 } elseif ($healthy) { 0 } else { 2 }
    $result = New-AITeamLifecycleResult -Operation 'status' -Success $true -Healthy $healthy -ExitCode $statusExitCode -Warnings @($warnings) -Properties @{
        path = [System.IO.Path]::GetFullPath($Path)
        installed_version = if ($stateCheck.state) { $stateCheck.state.installed_version } else { $null }
        current_version = $script:PackageVersion
        available_version = $null
        source_channel = 'stable'
        installed = $installed
        drift = $drift
        conflicts = @($conflicts)
    }
    if ($Json) { return ($result | ConvertTo-Json -Depth 16 -Compress) }
    return $result
}

function Invoke-AITeamDoctor {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [switch]$Strict, [switch]$Json)

    $status = Get-AITeamStatus -Path $Path
    $manifestData = Get-AITeamInstalledManifest -Path $Path
    $markers = Get-AITeamFixedManagedTextBlocks
    $markerChecks = @($markers | ForEach-Object { Test-AITeamManagedTextBlock -Path (Join-Path $Path $_.path) -BeginMarker $_.begin_marker -EndMarker $_.end_marker })
    $planState = Join-Path $Path '.ai-team/runtime/plan-gate-state.json'
    $deliveryState = Join-Path $Path '.ai-team/runtime/delivery-gate-state.json'
    $stateValid = $true
    foreach ($statePath in @($planState, $deliveryState)) { try { Get-Content -LiteralPath $statePath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop | Out-Null } catch { $stateValid = $false } }
    $checks = [ordered]@{
        workspace = (Test-AITeamWorkspacePath -Path $Path)
        git = ((Test-AITeamGitWorkspace -Path $Path) -and ((& git --version 2>$null | Select-Object -First 1) -match '(\d+\.\d+\.\d+)' -and [version]$Matches[1] -ge [version]'2.40.0'))
        package = $status.installed
        manifest = $status.healthy
        managed_blocks = ($markerChecks.Count -gt 0 -and -not ($markerChecks -contains $false))
        ignore_policy = (Test-AITeamIgnorePolicy -Path $Path)
        state = $stateValid
        prerequisites = ($PSVersionTable.PSVersion -ge [version]'7.4.0')
    }
    $warning = @($checks.GetEnumerator() | Where-Object { -not $_.Value } | ForEach-Object { "Doctor check failed: $($_.Key)" })
    $exitCode = if ($warning.Count -eq 0) { 0 } elseif ($Strict) { 1 } else { 2 }
    $result = New-AITeamLifecycleResult -Operation 'doctor' -Success ($exitCode -ne 1) -Healthy ($exitCode -eq 0) -ExitCode $exitCode -Warnings $warning -Properties @{ path = [System.IO.Path]::GetFullPath($Path); checks = [PSCustomObject]$checks; drift = $status.drift }
    if ($Json) { return ($result | ConvertTo-Json -Depth 16 -Compress) }
    return $result
}

function Update-AITeamProject {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [string]$Version, [switch]$WhatIf, [switch]$ApproveHooks, [switch]$Json)

    if ($Version -and $Version -notmatch '^v?\d+\.\d+\.\d+$') {
        $invalid = New-AITeamLifecycleResult -Operation 'update' -Success $false -Healthy $false -ExitCode 1 -Errors @('Only stable MAJOR.MINOR.PATCH releases can be updated; master and prereleases are preview-only.')
        if ($Json) { return ($invalid | ConvertTo-Json -Depth 16 -Compress) }; return $invalid
    }
    if (-not (Test-AITeamGitWorkspace -Path $Path)) {
        $invalidTarget = New-AITeamLifecycleResult -Operation 'update' -Success $false -Healthy $false -ExitCode 1 -Errors @('Update requires an existing Git workspace.')
        if ($Json) { return ($invalidTarget | ConvertTo-Json -Depth 16 -Compress) }; return $invalidTarget
    }
    try {
        $installed = (Get-AITeamStatus -Path $Path).installed_version
        $verified = Resolve-AITeamVerifiedReleasePackage -Version $Version -InstalledVersion $installed
        $plan = New-AITeamDeploymentPlan -Path $Path -PackageRoot $verified.package_root -ApproveHooks:$ApproveHooks -ReleaseProof $verified
        if (@($plan.conflicts).Count -gt 0) { throw "CONFLICT: $($plan.conflicts -join '; ')" }
        if ($WhatIf) {
            $preview = New-AITeamLifecycleResult -Operation 'update' -ExitCode 2 -Warnings @('Verified stable update preview; no files were changed.') -Properties @{ path = [System.IO.Path]::GetFullPath($Path); version = $verified.version; preview = $true; applied = $false; source_channel = 'stable'; changed_files = @($plan.changed_files); conflicts = @() }
            if ($Json) { return ($preview | ConvertTo-Json -Depth 16 -Compress) }; return $preview
        }
        $deployment = Invoke-AITeamDeploymentPlan -Plan $plan -ApproveHooks:$ApproveHooks
    }
    catch {
        $message = $_.Exception.Message
        $failure = New-AITeamLifecycleResult -Operation 'update' -Success $false -Healthy $false -ExitCode $(if ($message -match '^(CONFLICT:)|reparse point|hard link|Malformed managed block|modified managed') { 3 } else { 1 }) -Errors @($message -replace '^CONFLICT:\s*', '')
        if ($Json) { return ($failure | ConvertTo-Json -Depth 16 -Compress) }; return $failure
    }
    $success = New-AITeamLifecycleResult -Operation 'update' -Properties @{ path = [System.IO.Path]::GetFullPath($Path); preview = $false; applied = (@($deployment.changed_files).Count -gt 0); source_channel = 'stable'; changed_files = @($deployment.changed_files); version = $deployment.version }
    if ($Json) { return ($success | ConvertTo-Json -Depth 16 -Compress) }; return $success
}

function Get-AITeamPreview {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][ValidateSet('Master')][string]$Channel, [switch]$Json)

    $tools = Test-AITeamRemoteToolFloor
    if (-not $tools.healthy) {
        $missing = New-AITeamLifecycleResult -Operation 'preview' -Success $false -Healthy $false -ExitCode 1 -Errors @($tools.errors)
        if ($Json) { return ($missing | ConvertTo-Json -Depth 16 -Compress) }; return $missing
    }
    try {
        $previewData = Resolve-AITeamMasterPreview -Path $Path
        $result = New-AITeamLifecycleResult -Operation 'preview' -ExitCode 2 -Warnings @('Master is preview-only and was not applied.') -Properties @{ path = [System.IO.Path]::GetFullPath($Path); source_channel = 'master'; version = 'master'; preview = $true; applied = $false; changed_files = @($previewData.changed_files) }
    }
    catch { $result = New-AITeamLifecycleResult -Operation 'preview' -Success $false -Healthy $false -ExitCode 1 -Errors @($_.Exception.Message) }
    if ($Json) { return ($result | ConvertTo-Json -Depth 16 -Compress) }
    return $result
}

function Update-AITeamModule {
    [CmdletBinding()]
    param([string]$Version, [switch]$WhatIf)

    if ($Version -and $Version -notmatch '^v?\d+\.\d+\.\d+$') { return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 1 -Errors @('self-update requires an exact stable version.') }
    $tools = Test-AITeamRemoteToolFloor
    if (-not $tools.healthy) { return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 1 -Errors @($tools.errors) }
    $normalizedVersion = if ($Version) { $Version.TrimStart('v') } else { $null }
    $stagingDestination = $null
    $destination = $null
    try {
        $release = Resolve-AITeamStableRelease -Version $normalizedVersion
        if ($normalizedVersion -and $release.version -ne $normalizedVersion) { throw 'Resolved release version does not match the requested exact version.' }
        if ([version]$release.version -lt [version]$script:PackageVersion) { throw "Semantic downgrade from $script:PackageVersion to $($release.version) is not allowed." }
        $normalizedVersion = $release.version
        $attestation = Test-AITeamReleaseAttestation -ArtifactPath $release.artifact_path -ReleaseTag $release.version -BundlePath $release.bundle_path
        if (-not $attestation.verified -or -not $attestation.command -or $attestation.command.SourceRef -ne "refs/tags/v$normalizedVersion") { throw 'Stable release attestation verification failed or returned a mismatched source ref.' }
        $packageRoot = if (@($release.PSObject.Properties.Name) -contains 'package_root') { $release.package_root } else { $null }
        if (-not $packageRoot) {
            $packageRoot = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-module-stage-$([Guid]::NewGuid())"
            Expand-Archive -LiteralPath $release.artifact_path -DestinationPath $packageRoot -Force
            $candidateRoots = [System.Collections.Generic.List[string]]::new()
            $candidateRoots.Add($packageRoot)
            $children = @(Get-ChildItem -LiteralPath $packageRoot -Directory -Force -ErrorAction SilentlyContinue)
            if ($children.Count -eq 1) { $candidateRoots.Add($children[0].FullName) }
            $resolvedPackageRoot = $null
            foreach ($candidateRoot in $candidateRoots) {
                if (Test-Path -LiteralPath (Join-Path $candidateRoot '.ai-team/package-manifest.json') -PathType Leaf) {
                    $resolvedPackageRoot = $candidateRoot
                    break
                }
            }
            if (-not $resolvedPackageRoot) { throw 'Verified release archive does not contain .ai-team/package-manifest.json.' }
            $packageRoot = $resolvedPackageRoot
        }
        $validation = Test-AITeamPackageManifest -PackageRoot $packageRoot
        if (-not $validation.healthy) { throw "Verified package contents are unhealthy: $($validation.errors -join '; ')" }
        if ([string]$validation.manifest.package_version -ne $normalizedVersion) { throw 'Verified package manifest version does not match the requested exact version.' }
        $sourceModule = Join-Path $packageRoot '.ai-team/powershell/AITeam'
        $sourceManifest = Join-Path $sourceModule 'AITeam.psd1'
        if (-not (Test-Path -LiteralPath $sourceManifest -PathType Leaf)) { throw 'Verified package does not contain the AI Team PowerShell module.' }
        $module = Test-ModuleManifest -Path $sourceManifest -ErrorAction Stop
        if ($module.Version.ToString() -ne $normalizedVersion) { throw 'Verified module version does not match the requested exact version.' }
        if ($WhatIf) { return New-AITeamLifecycleResult -Operation 'self-update' -ExitCode 2 -Warnings @('Verified module update preview; no files were changed.') -Properties @{ version = $normalizedVersion; preview = $true; applied = $false } }
        $destinationRoot = Get-AITeamCurrentUserModuleRoot
        $destination = Join-Path $DestinationRoot "AITeam/$normalizedVersion"
        if (-not (Test-AITeamSafeDestinationAncestors -Path $destination)) { return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 3 -Errors @('The current-user module destination traverses a reparse point.') }
        if (Test-Path -LiteralPath $destination) {
            return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 3 -Errors @('The destination already contains an AI Team module version and cannot be replaced without transactional consent.')
        }
        $destinationParent = Split-Path -Parent $destination
        if (-not (Test-AITeamSafeDestinationAncestors -Path $destinationParent)) { return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 3 -Errors @('The module destination ancestor changed before creation.') }
        New-Item -ItemType Directory -Path $destinationParent -Force | Out-Null
        if (-not (Test-AITeamSafeDestinationAncestors -Path $destinationParent)) { return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 3 -Errors @('The module destination ancestor changed during creation.') }
        $stagingDestination = New-AITeamModuleStagingDestination -Destination $destination
        if (-not (Test-AITeamAtomicModuleMovePaths -StagingPath $stagingDestination -DestinationPath $destination)) { return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 3 -Errors @('The module staging path is not on the destination filesystem.') }
        if (-not (Test-AITeamSafeDestinationAncestors -Path $stagingDestination)) { return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 3 -Errors @('The module staging ancestor is unsafe before copying files.') }
        Copy-Item -LiteralPath $sourceModule -Destination $stagingDestination -Recurse -ErrorAction Stop
        if (-not (Test-AITeamModuleStagingIntegrity -TrustedPackageManifest $validation.manifest -StagingModulePath $stagingDestination)) { throw 'Staged module integrity verification failed.' }
        [void](Write-AITeamModuleProvenance -Destination $stagingDestination -Version $normalizedVersion -TrustedPackageManifest $validation.manifest -SourceRef $attestation.command.SourceRef)
        if (-not (Test-AITeamModuleProvenance -Destination $stagingDestination -Version $normalizedVersion -TrustedPackageManifest $validation.manifest -SourceRef $attestation.command.SourceRef)) { throw 'Staged module provenance verification failed.' }
        if ((-not (Test-AITeamSafeDestinationAncestors -Path $stagingDestination)) -or (-not (Test-AITeamSafeDestinationAncestors -Path $destination)) -or (-not (Test-AITeamAtomicModuleMovePaths -StagingPath $stagingDestination -DestinationPath $destination))) { throw 'Module staging or destination changed before atomic move.' }
        if (Test-Path -LiteralPath $destination) {
            $cleanupWarning = if (Remove-AITeamModuleStagingSafely -StagingPath $stagingDestination -DestinationPath $destination) { @() } else { @('The validated module staging directory could not be removed safely.') }
            return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 3 -Warnings $cleanupWarning -Errors @('The destination appeared before the atomic module move; the staged module was not installed.')
        }
        Move-Item -LiteralPath $stagingDestination -Destination $destination -ErrorAction Stop
        $stagingDestination = $null
        $provenancePath = Join-Path $destination '.ai-team-provenance.json'
        return New-AITeamLifecycleResult -Operation 'self-update' -Properties @{ version = $normalizedVersion; destination = $destination; provenance_path = $provenancePath; applied = $true }
    }
    catch {
        $warnings = @()
        if ($stagingDestination -and $destination -and (Test-Path -LiteralPath $stagingDestination) -and -not (Remove-AITeamModuleStagingSafely -StagingPath $stagingDestination -DestinationPath $destination)) {
            $warnings += 'The validated module staging directory could not be removed safely.'
        }
        return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 1 -Warnings $warnings -Errors @($_.Exception.Message)
    }
}

function Invoke-AITeamCli {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$Arguments)

    if ($Arguments.Count -eq 0) { return New-AITeamLifecycleResult -Operation 'help' -Success $false -Healthy $false -ExitCode 1 -Errors @('Usage: ai-team <new|install|status|update|preview|doctor|self-update>') }
    $command = $Arguments[0].ToLowerInvariant()
    $path = if ($Arguments.Count -gt 1) { $Arguments[1] } else { $null }
    $versionIndex = [Array]::IndexOf([string[]]$Arguments, '-Version')
    $version = if ($versionIndex -ge 0 -and $versionIndex -lt ($Arguments.Count - 1)) { $Arguments[$versionIndex + 1] } else { $null }
    if ($versionIndex -eq ($Arguments.Count - 1)) { return New-AITeamLifecycleResult -Operation $command -Success $false -Healthy $false -ExitCode 1 -Errors @('-Version requires a value.') }
    switch ($command) {
        'new' { if (-not $path) { return New-AITeamLifecycleResult -Operation 'new' -Success $false -Healthy $false -ExitCode 1 -Errors @('new requires <path>.') }; return New-AITeamProject -Path $path -ApproveHooks:($Arguments -contains '-ApproveHooks') }
        'install' { if (-not $path) { return New-AITeamLifecycleResult -Operation 'install' -Success $false -Healthy $false -ExitCode 1 -Errors @('install requires <path>.') }; return Install-AITeamProject -Path $path -Version $version -ApproveHooks:($Arguments -contains '-ApproveHooks') }
        'status' { if (-not $path) { return New-AITeamLifecycleResult -Operation 'status' -Success $false -Healthy $false -ExitCode 1 -Errors @('status requires <path>.') }; return Get-AITeamStatus -Path $path -Json:($Arguments -contains '-Json') }
        'update' { if (-not $path) { return New-AITeamLifecycleResult -Operation 'update' -Success $false -Healthy $false -ExitCode 1 -Errors @('update requires <path>.') }; return Update-AITeamProject -Path $path -Version $version -WhatIf:($Arguments -contains '-WhatIf') -ApproveHooks:($Arguments -contains '-ApproveHooks') -Json:($Arguments -contains '-Json') }
        'preview' { if (-not $path -or -not ($Arguments -contains '-Channel') -or -not ($Arguments -contains 'Master')) { return New-AITeamLifecycleResult -Operation 'preview' -Success $false -Healthy $false -ExitCode 1 -Errors @('preview requires <path> -Channel Master.') }; return Get-AITeamPreview -Path $path -Channel Master -Json:($Arguments -contains '-Json') }
        'doctor' { if (-not $path) { return New-AITeamLifecycleResult -Operation 'doctor' -Success $false -Healthy $false -ExitCode 1 -Errors @('doctor requires <path>.') }; return Invoke-AITeamDoctor -Path $path -Strict:($Arguments -contains '-Strict') -Json:($Arguments -contains '-Json') }
        'self-update' { return Update-AITeamModule -Version $version -WhatIf:($Arguments -contains '-WhatIf') }
        default { return New-AITeamLifecycleResult -Operation 'help' -Success $false -Healthy $false -ExitCode 1 -Errors @("Unknown command: $command") }
    }
}

Export-ModuleMember -Function @(
    'Get-AITeamCanonicalHash',
    'Get-AITeamManagedFileInventory',
    'Resolve-AITeamPackagePath',
    'Read-AITeamInstallState',
    'Test-AITeamPackageManifest',
    'New-AITeamPackageManifest',
    'New-AITeamAttestationVerificationCommand',
    'Test-AITeamReleaseAttestation',
    'New-AITeamProject',
    'Install-AITeamProject',
    'Get-AITeamStatus',
    'Update-AITeamProject',
    'Get-AITeamPreview',
    'Invoke-AITeamDoctor',
    'Update-AITeamModule',
    'Invoke-AITeamCli'
)
