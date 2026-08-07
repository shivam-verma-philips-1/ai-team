Set-StrictMode -Version Latest

$script:PackageVersion = '5.2.0'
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
    $managedRoots = @('AGENTS.md', 'ai-team', '.github/agents', '.github/hooks', 'powershell/AITeam')
    $excludedPrefixes = @(
        'ai-team/package-manifest.json',
        'ai-team/runtime/plan-gate-state.json',
        'ai-team/runtime/delivery-gate-state.json',
        'ai-team/runtime/context/',
        'ai-team/runtime/work/',
        'ai-team/runtime/deployments/',
        'ai-team/runtime/overrides/',
        'ai-team/runtime/policies/',
        'ai-team/runtime/templates/',
        'ai-team/architecture/',
        'ai-team/runbooks/'
    )
    $seedAssets = @(
        'ai-team/runtime/plan-gate-state.json',
        'ai-team/runtime/delivery-gate-state.json'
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
        [string]$ManifestPath = (Join-Path $PackageRoot 'ai-team/package-manifest.json')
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

    $expectedFiles = @(Get-AITeamManagedFileInventory -PackageRoot $PackageRoot -IncludeSeedAssets | Sort-Object)
    $managedFiles = @(Get-AITeamManagedFileInventory -PackageRoot $PackageRoot | Sort-Object)
    $hashProperties = @($manifest.hashes.files.PSObject.Properties)
    $actualFiles = @($hashProperties | ForEach-Object { $_.Name } | Sort-Object)
    if (Compare-Object -ReferenceObject $expectedFiles -DifferenceObject $actualFiles) {
        $errors.Add('Package hash inventory is incomplete or contains undeclared files.')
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
        managed_files = @('AGENTS.md', 'ai-team/**', '.github/agents/**', '.github/hooks/**', 'powershell/AITeam/**')
        mutable_paths = @('ai-team/runtime/context/**', 'ai-team/runtime/work/**', 'ai-team/runtime/deployments/**')
        protected_paths = @('ai-team/runtime/plan-gate-state.json', 'ai-team/runtime/delivery-gate-state.json', 'ai-team/architecture/**', 'ai-team/runbooks/**', 'ai-team/runtime/overrides/**', 'ai-team/runtime/policies/**', 'ai-team/runtime/templates/**', '.vscode/mcp.json')
        managed_text_blocks = @(
            [ordered]@{ path = 'AGENTS.md'; begin_marker = '<!-- BEGIN AI-TEAM MANAGED BLOCK -->'; end_marker = '<!-- END AI-TEAM MANAGED BLOCK -->' },
            [ordered]@{ path = '.github/copilot-instructions.md'; begin_marker = '<!-- BEGIN AI-TEAM MANAGED BLOCK -->'; end_marker = '<!-- END AI-TEAM MANAGED BLOCK -->' },
            [ordered]@{ path = '.gitignore'; begin_marker = '# BEGIN AI-TEAM MANAGED BLOCK'; end_marker = '# END AI-TEAM MANAGED BLOCK' }
        )
        hooks = @('.github/hooks/plan-gate.json', '.github/hooks/delivery-gate.json', '.github/hooks/session-start.json')
        seed_assets = @(
            [ordered]@{ path = 'ai-team/runtime/plan-gate-state.json'; copy_if_absent = $true },
            [ordered]@{ path = 'ai-team/runtime/delivery-gate-state.json'; copy_if_absent = $true }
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
    $output = & $command.FilePath @($command.ArgumentList) 2>&1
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
    return (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..' '..')).Path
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

    $manifestPath = Join-Path $Path 'ai-team/package-manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { return $null }
    try { return Get-Content -LiteralPath $manifestPath -Raw -ErrorAction Stop | ConvertFrom-Json -Depth 32 -ErrorAction Stop }
    catch { return $null }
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
    if ($requested) { $releaseArgs.Add("v$requested") } else { $releaseArgs.Add('--latest') }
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
    $output = & gh api "repos/$script:SourceRepository/zipball/master" --output $archive 2>&1
    if ($LASTEXITCODE -ne 0) { Remove-Item -LiteralPath $cache -Recurse -Force -ErrorAction SilentlyContinue; throw "Unable to download master preview: $($output | Out-String)" }
    return [PSCustomObject]@{ version = 'master'; archive_path = $archive; changed_files = @(); errors = @() }
}

function Invoke-AITeamPackageDeployment {
    # This seam deliberately centralizes replacement. Task 3 hardens it with staging, journaling, and rollback.
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$PackageRoot
    )

    $packageManifest = Join-Path $PackageRoot 'ai-team/package-manifest.json'
    $validation = Test-AITeamPackageManifest -PackageRoot $PackageRoot -ManifestPath $packageManifest
    if (-not $validation.healthy) { throw "Verified package contents are unhealthy: $($validation.errors -join '; ')" }
    throw 'Verified package deployment requires the transactional deployment engine, which is not available in this release.'
}

function Install-AITeamProject {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$SourcePath = (Get-AITeamModuleRoot)
    )

    if (-not (Test-AITeamGitWorkspace -Path $Path)) {
        return New-AITeamLifecycleResult -Operation 'install' -Success $false -Healthy $false -ExitCode 1 -Errors @('Install requires an existing Git workspace.')
    }
    if (-not (Test-AITeamWorkspacePath -Path $SourcePath)) {
        return New-AITeamLifecycleResult -Operation 'install' -Success $false -Healthy $false -ExitCode 1 -Errors @('The AI Team package source is invalid.')
    }
    $setupScript = Join-Path $SourcePath 'setup-ai-team.ps1'
    if (-not (Test-Path -LiteralPath $setupScript -PathType Leaf)) {
        return New-AITeamLifecycleResult -Operation 'install' -Success $false -Healthy $false -ExitCode 1 -Errors @('The AI Team compatibility installer is unavailable.')
    }
    try {
        & $setupScript -TargetProjectPath $Path -SourceAiTeamPath $SourcePath -Force
        if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw "Installer exited with code $LASTEXITCODE." }
        $sourceManifest = Join-Path $SourcePath 'ai-team/package-manifest.json'
        if (Test-Path -LiteralPath $sourceManifest -PathType Leaf) { Copy-Item -LiteralPath $sourceManifest -Destination (Join-Path $Path 'ai-team/package-manifest.json') -Force }
        return New-AITeamLifecycleResult -Operation 'install' -Properties @{ path = (Resolve-Path -LiteralPath $Path).Path; installed_version = $script:PackageVersion }
    }
    catch {
        return New-AITeamLifecycleResult -Operation 'install' -Success $false -Healthy $false -ExitCode 1 -Errors @($_.Exception.Message)
    }
}

function New-AITeamProject {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    if (Test-Path -LiteralPath $fullPath) {
        if (-not (Test-AITeamWorkspacePath -Path $fullPath)) { return New-AITeamLifecycleResult -Operation 'new' -Success $false -Healthy $false -ExitCode 1 -Errors @('New requires a normal local directory path.') }
        $children = @(Get-ChildItem -LiteralPath $fullPath -Force)
        if ($children.Count -gt 0 -and -not (Test-AITeamGitWorkspace -Path $fullPath)) {
            return New-AITeamLifecycleResult -Operation 'new' -Success $false -Healthy $false -ExitCode 1 -Errors @('The target is a non-empty non-Git directory. Use ai-team install <path> instead.')
        }
    }
    else { New-Item -ItemType Directory -Path $fullPath -Force | Out-Null }

    if (-not (Test-AITeamGitWorkspace -Path $fullPath)) {
        & git -C $fullPath init --quiet 2>$null
        if ($LASTEXITCODE -ne 0) { return New-AITeamLifecycleResult -Operation 'new' -Success $false -Healthy $false -ExitCode 1 -Errors @('Unable to initialize the Git workspace.') }
    }
    $install = Install-AITeamProject -Path $fullPath
    if (-not $install.success) { return $install }
    $installedVersion = if ($install.PSObject.Properties.Name -contains 'installed_version') { $install.installed_version } else { $script:PackageVersion }
    return New-AITeamLifecycleResult -Operation 'new' -Properties @{ path = $fullPath; installed_version = $installedVersion }
}

function Get-AITeamStatus {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [switch]$Json)

    $manifest = Get-AITeamInstalledManifest -Path $Path
    $installed = $null -ne $manifest
    $warnings = [System.Collections.Generic.List[string]]::new()
    $drift = @()
    $healthy = $false
    if ($installed) {
        $check = Test-AITeamPackageManifest -PackageRoot $Path
        $healthy = $check.healthy
        $drift = @($check.errors)
        if (-not $healthy) { $warnings.Add('Installed package drift or manifest validation errors were detected.') }
    }
    else { $warnings.Add('AI Team is not installed in this workspace.') }
    $statusExitCode = if ($healthy) { 0 } else { 2 }
    $result = New-AITeamLifecycleResult -Operation 'status' -Success $true -Healthy $healthy -ExitCode $statusExitCode -Warnings @($warnings) -Properties @{
        path = [System.IO.Path]::GetFullPath($Path)
        installed_version = if ($manifest) { $manifest.package_version } else { $null }
        current_version = $script:PackageVersion
        available_version = $null
        source_channel = 'stable'
        installed = $installed
        drift = $drift
        conflicts = @()
    }
    if ($Json) { return ($result | ConvertTo-Json -Depth 16 -Compress) }
    return $result
}

function Invoke-AITeamDoctor {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [switch]$Strict, [switch]$Json)

    $status = Get-AITeamStatus -Path $Path
    $checks = [ordered]@{
        workspace = (Test-AITeamWorkspacePath -Path $Path)
        git = (Test-AITeamGitWorkspace -Path $Path)
        package = $status.installed
        manifest = $status.healthy
        ignore_policy = (Test-Path -LiteralPath (Join-Path $Path '.gitignore') -PathType Leaf)
        state = (Test-Path -LiteralPath (Join-Path $Path 'ai-team/runtime/plan-gate-state.json') -PathType Leaf)
        prerequisites = $true
    }
    $warning = @($checks.GetEnumerator() | Where-Object { -not $_.Value } | ForEach-Object { "Doctor check failed: $($_.Key)" })
    $exitCode = if ($warning.Count -eq 0) { 0 } elseif ($Strict) { 1 } else { 2 }
    $result = New-AITeamLifecycleResult -Operation 'doctor' -Success ($exitCode -ne 1) -Healthy ($exitCode -eq 0) -ExitCode $exitCode -Warnings $warning -Properties @{ path = [System.IO.Path]::GetFullPath($Path); checks = [PSCustomObject]$checks; drift = $status.drift }
    if ($Json) { return ($result | ConvertTo-Json -Depth 16 -Compress) }
    return $result
}

function Update-AITeamProject {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [string]$Version, [switch]$WhatIf, [switch]$Json)

    if ($Version -and $Version -notmatch '^v?\d+\.\d+\.\d+$') {
        $invalid = New-AITeamLifecycleResult -Operation 'update' -Success $false -Healthy $false -ExitCode 1 -Errors @('Only stable MAJOR.MINOR.PATCH releases can be updated; master and prereleases are preview-only.')
        if ($Json) { return ($invalid | ConvertTo-Json -Depth 16 -Compress) }; return $invalid
    }
    $tools = Test-AITeamRemoteToolFloor
    if (-not $tools.healthy) {
        $missing = New-AITeamLifecycleResult -Operation 'update' -Success $false -Healthy $false -ExitCode 1 -Errors @($tools.errors)
        if ($Json) { return ($missing | ConvertTo-Json -Depth 16 -Compress) }; return $missing
    }
    try {
        $release = Resolve-AITeamStableRelease -Version $Version
        $attestation = Test-AITeamReleaseAttestation -ArtifactPath $release.artifact_path -ReleaseTag $release.version -BundlePath $release.bundle_path
        if (-not $attestation.verified) { throw 'Stable release attestation verification failed.' }
        if ($WhatIf) {
            $preview = New-AITeamLifecycleResult -Operation 'update' -ExitCode 2 -Warnings @('Verified stable update preview; no files were changed.') -Properties @{ path = [System.IO.Path]::GetFullPath($Path); version = $release.version; preview = $true; applied = $false; source_channel = 'stable' }
            if ($Json) { return ($preview | ConvertTo-Json -Depth 16 -Compress) }; return $preview
        }
        $stage = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-stage-$([Guid]::NewGuid())"
        Expand-Archive -LiteralPath $release.artifact_path -DestinationPath $stage -Force
        Invoke-AITeamPackageDeployment -Path $Path -PackageRoot $stage
    }
    catch {
        $failure = New-AITeamLifecycleResult -Operation 'update' -Success $false -Healthy $false -ExitCode 1 -Errors @($_.Exception.Message)
        if ($Json) { return ($failure | ConvertTo-Json -Depth 16 -Compress) }; return $failure
    }
    $success = New-AITeamLifecycleResult -Operation 'update' -Properties @{ path = [System.IO.Path]::GetFullPath($Path); preview = $false; applied = $true; source_channel = 'stable' }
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
    param([string]$Version, [string]$DestinationRoot, [switch]$WhatIf)

    if ($Version -and $Version -notmatch '^v?\d+\.\d+\.\d+$') { return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 1 -Errors @('self-update requires an exact stable version.') }
    $tools = Test-AITeamRemoteToolFloor
    if (-not $tools.healthy) { return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 1 -Errors @($tools.errors) }
    $normalizedVersion = if ($Version) { $Version.TrimStart('v') } else { $null }
    try {
        $release = Resolve-AITeamStableRelease -Version $normalizedVersion
        if ($normalizedVersion -and $release.version -ne $normalizedVersion) { throw 'Resolved release version does not match the requested exact version.' }
        $normalizedVersion = $release.version
        $attestation = Test-AITeamReleaseAttestation -ArtifactPath $release.artifact_path -ReleaseTag $release.version -BundlePath $release.bundle_path
        if (-not $attestation.verified) { throw 'Stable release attestation verification failed.' }
        if ($WhatIf) { return New-AITeamLifecycleResult -Operation 'self-update' -ExitCode 2 -Warnings @('Verified module update preview; no files were changed.') -Properties @{ version = $normalizedVersion; preview = $true; applied = $false } }

        $packageRoot = $release.package_root
        if (-not $packageRoot) {
            $packageRoot = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-module-stage-$([Guid]::NewGuid())"
            Expand-Archive -LiteralPath $release.artifact_path -DestinationPath $packageRoot -Force
        }
        $validation = Test-AITeamPackageManifest -PackageRoot $packageRoot
        if (-not $validation.healthy) { throw "Verified package contents are unhealthy: $($validation.errors -join '; ')" }
        $sourceModule = Join-Path $packageRoot 'powershell/AITeam'
        $sourceManifest = Join-Path $sourceModule 'AITeam.psd1'
        if (-not (Test-Path -LiteralPath $sourceManifest -PathType Leaf)) { throw 'Verified package does not contain the AI Team PowerShell module.' }
        $module = Test-ModuleManifest -Path $sourceManifest -ErrorAction Stop
        if ($module.Version.ToString() -ne $normalizedVersion) { throw 'Verified module version does not match the requested exact version.' }
        if (-not $DestinationRoot) { $DestinationRoot = Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::MyDocuments)) 'PowerShell/Modules' }
        $destination = Join-Path $DestinationRoot "AITeam/$normalizedVersion"
        if (Test-Path -LiteralPath $destination) {
            $existingManifest = Join-Path $destination 'AITeam.psd1'
            if (-not (Test-Path -LiteralPath $existingManifest -PathType Leaf) -or (Test-ModuleManifest -Path $existingManifest -ErrorAction Stop).Version.ToString() -ne $normalizedVersion) {
                return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 3 -Errors @('The destination already contains a conflicting AI Team module version.')
            }
            return New-AITeamLifecycleResult -Operation 'self-update' -Properties @{ version = $normalizedVersion; destination = $destination; applied = $false }
        }
        New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
        Copy-Item -LiteralPath $sourceModule -Destination $destination -Recurse -ErrorAction Stop
        return New-AITeamLifecycleResult -Operation 'self-update' -Properties @{ version = $normalizedVersion; destination = $destination; applied = $true }
    }
    catch {
        return New-AITeamLifecycleResult -Operation 'self-update' -Success $false -Healthy $false -ExitCode 1 -Errors @($_.Exception.Message)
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
        'new' { if (-not $path) { return New-AITeamLifecycleResult -Operation 'new' -Success $false -Healthy $false -ExitCode 1 -Errors @('new requires <path>.') }; return New-AITeamProject -Path $path }
        'install' { if (-not $path) { return New-AITeamLifecycleResult -Operation 'install' -Success $false -Healthy $false -ExitCode 1 -Errors @('install requires <path>.') }; return Install-AITeamProject -Path $path }
        'status' { if (-not $path) { return New-AITeamLifecycleResult -Operation 'status' -Success $false -Healthy $false -ExitCode 1 -Errors @('status requires <path>.') }; return Get-AITeamStatus -Path $path -Json:($Arguments -contains '-Json') }
        'update' { if (-not $path) { return New-AITeamLifecycleResult -Operation 'update' -Success $false -Healthy $false -ExitCode 1 -Errors @('update requires <path>.') }; return Update-AITeamProject -Path $path -Version $version -WhatIf:($Arguments -contains '-WhatIf') -Json:($Arguments -contains '-Json') }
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
