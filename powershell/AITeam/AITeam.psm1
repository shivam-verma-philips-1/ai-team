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

Export-ModuleMember -Function @(
    'Get-AITeamCanonicalHash',
    'Get-AITeamManagedFileInventory',
    'Resolve-AITeamPackagePath',
    'Read-AITeamInstallState',
    'Test-AITeamPackageManifest',
    'New-AITeamPackageManifest',
    'New-AITeamAttestationVerificationCommand',
    'Test-AITeamReleaseAttestation'
)
