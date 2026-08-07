Set-StrictMode -Version Latest

$script:DeploymentMetadataRetention = 3

function Get-AITeamPathComparison {
    if ([System.OperatingSystem]::IsWindows()) { return [System.StringComparison]::OrdinalIgnoreCase }
    return [System.StringComparison]::Ordinal
}

function Test-AITeamContainedPath {
    param(
        [Parameter(Mandatory)][string]$RootPath,
        [Parameter(Mandatory)][string]$CandidatePath
    )

    $root = [System.IO.Path]::GetFullPath($RootPath).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $candidate = [System.IO.Path]::GetFullPath($CandidatePath)
    $relative = [System.IO.Path]::GetRelativePath($root, $candidate)
    return $relative -ne '..' -and
        -not $relative.StartsWith("..$([System.IO.Path]::DirectorySeparatorChar)", (Get-AITeamPathComparison)) -and
        -not [System.IO.Path]::IsPathRooted($relative)
}

function Test-AITeamHardLink {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        return @($item.LinkType) -contains 'HardLink'
    }
    catch { return $true }
}

function Assert-AITeamSafeDeploymentPath {
    param(
        [Parameter(Mandatory)][string]$RootPath,
        [Parameter(Mandatory)][string]$Path,
        [switch]$AllowHardLink
    )

    $root = [System.IO.Path]::GetFullPath($RootPath)
    $candidate = [System.IO.Path]::GetFullPath($Path)
    if (-not (Test-AITeamContainedPath -RootPath $root -CandidatePath $candidate)) {
        throw "CONFLICT: Deployment path escapes the workspace: $candidate"
    }
    if (-not (Test-AITeamSafeDestinationAncestors -Path $candidate)) {
        throw "CONFLICT: Deployment path traverses a reparse point: $candidate"
    }
    if ((Test-Path -LiteralPath $candidate) -and (Test-AITeamReparsePoint -Path $candidate)) {
        throw "CONFLICT: Deployment path is a reparse point: $candidate"
    }
    if (-not $AllowHardLink -and (Test-AITeamHardLink -Path $candidate)) {
        throw "CONFLICT: Deployment path is a hard link: $candidate"
    }
    return $candidate
}

function Get-AITeamDeploymentPaths {
    param([Parameter(Mandatory)][string]$Path)

    $target = [System.IO.Path]::GetFullPath($Path).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $parent = [System.IO.Path]::GetDirectoryName($target)
    if (-not $parent) { throw 'The workspace must have a parent directory.' }
    $leaf = ([System.IO.Path]::GetFileName($target) -replace '[^A-Za-z0-9_.-]', '_')
    if (-not $leaf) { $leaf = 'workspace' }
    $metadataRoot = Join-Path $parent ".$leaf.ai-team-deployments"
    return [PSCustomObject]@{
        target = $target
        metadata_root = $metadataRoot
        backup_root = (Join-Path $metadataRoot 'backups')
        lock_path = (Join-Path $metadataRoot 'deployment.lock.json')
        journal_path = (Join-Path $metadataRoot 'journal.json')
        staging_path = (Join-Path $parent ".$leaf.ai-team-$([Guid]::NewGuid()).staging")
    }
}

function Set-AITeamUserOnlyDirectory {
    param([Parameter(Mandatory)][string]$Path)

    New-Item -ItemType Directory -Path $Path -Force -ErrorAction Stop | Out-Null
    if ([System.OperatingSystem]::IsWindows()) {
        $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
        $aclOutput = & icacls.exe $Path /inheritance:r /grant:r "${identity}:(OI)(CI)F" 2>&1
        if ($LASTEXITCODE -ne 0) { throw "Unable to secure deployment metadata for the current user: $($aclOutput | Out-String)" }
    }
    else {
        & chmod 700 -- $Path
        if ($LASTEXITCODE -ne 0) { throw "Unable to secure deployment metadata for the current user: $Path" }
    }
}

function Write-AITeamJsonFile {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][object]$Value)

    $json = $Value | ConvertTo-Json -Depth 64
    [System.IO.File]::WriteAllText($Path, $json, [System.Text.UTF8Encoding]::new($false))
}

function Test-AITeamProcessAlive {
    param([int]$ProcessId)
    if ($ProcessId -le 0) { return $false }
    return $null -ne (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue)
}

function Restore-AITeamDeploymentJournal {
    param(
        [Parameter(Mandatory)][object]$Paths,
        [Parameter(Mandatory)][object]$Journal
    )

    foreach ($entry in @($Journal.entries) | Where-Object { $_.committed } | Sort-Object operation_index -Descending) {
        $relative = [string]$entry.relative_path
        if (-not $relative -or [System.IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\\/])\.\.([\\/]|$)') {
            throw 'Deployment recovery journal contains an unsafe relative path.'
        }
        $target = [System.IO.Path]::GetFullPath((Join-Path $Paths.target $relative))
        Assert-AITeamSafeDeploymentPath -RootPath $Paths.target -Path $target | Out-Null
        if ($entry.existed) {
            $backup = [System.IO.Path]::GetFullPath((Join-Path ([string]$Journal.backup_path) $relative))
            if (-not (Test-AITeamContainedPath -RootPath $Paths.backup_root -CandidatePath $backup) -or -not (Test-Path -LiteralPath $backup -PathType Leaf)) {
                throw "Deployment recovery backup is missing or unsafe: $relative"
            }
            $restore = "$target.$([Guid]::NewGuid()).restore"
            New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
            Copy-Item -LiteralPath $backup -Destination $restore -Force -ErrorAction Stop
            if (Test-Path -LiteralPath $target -PathType Leaf) { [System.IO.File]::Move($restore, $target, $true) }
            else { [System.IO.File]::Move($restore, $target) }
        }
        elseif (Test-Path -LiteralPath $target -PathType Leaf) {
            Remove-Item -LiteralPath $target -Force -ErrorAction Stop
        }
    }
}

function Enter-AITeamDeploymentLock {
    param([Parameter(Mandatory)][object]$Paths)

    Set-AITeamUserOnlyDirectory -Path $Paths.metadata_root
    Set-AITeamUserOnlyDirectory -Path $Paths.backup_root
    if (Test-Path -LiteralPath $Paths.lock_path -PathType Leaf) {
        $stale = $true
        try {
            $lock = Get-Content -LiteralPath $Paths.lock_path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $stale = -not (Test-AITeamProcessAlive -ProcessId ([int]$lock.process_id))
        }
        catch { $stale = $true }
        if (-not $stale) { throw 'CONFLICT: Another AI Team deployment is active.' }

        if (Test-Path -LiteralPath $Paths.journal_path -PathType Leaf) {
            $journal = Get-Content -LiteralPath $Paths.journal_path -Raw -ErrorAction Stop | ConvertFrom-Json -Depth 64 -ErrorAction Stop
            if ($journal.state -eq 'applying') { Restore-AITeamDeploymentJournal -Paths $Paths -Journal $journal }
            Remove-Item -LiteralPath $Paths.journal_path -Force -ErrorAction Stop
        }
        Remove-Item -LiteralPath $Paths.lock_path -Force -ErrorAction Stop
    }

    $payload = [ordered]@{ process_id = $PID; started_at_utc = [DateTime]::UtcNow.ToString('o') }
    $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes(($payload | ConvertTo-Json -Compress))
    try {
        $stream = [System.IO.File]::Open($Paths.lock_path, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        try { $stream.Write($bytes, 0, $bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
    }
    catch { throw "CONFLICT: Unable to acquire the AI Team deployment lock: $($_.Exception.Message)" }
}

function Exit-AITeamDeploymentLock {
    param([Parameter(Mandatory)][object]$Paths)
    Remove-Item -LiteralPath $Paths.lock_path -Force -ErrorAction SilentlyContinue
}

function Get-AITeamManagedBlockText {
    param(
        [Parameter(Mandatory)][string]$Content,
        [Parameter(Mandatory)][string]$BeginMarker,
        [Parameter(Mandatory)][string]$EndMarker
    )

    $begins = [regex]::Matches($Content, [regex]::Escape($BeginMarker)).Count
    $ends = [regex]::Matches($Content, [regex]::Escape($EndMarker)).Count
    if ($begins -ne 1 -or $ends -ne 1) { throw 'The package managed-text source is malformed.' }
    $start = $Content.IndexOf($BeginMarker, [System.StringComparison]::Ordinal)
    $finish = $Content.IndexOf($EndMarker, $start, [System.StringComparison]::Ordinal)
    if ($finish -lt $start) { throw 'The package managed-text source is malformed.' }
    return $Content.Substring($start, ($finish + $EndMarker.Length) - $start)
}

function Merge-AITeamManagedBlock {
    param(
        [string]$ExistingContent,
        [Parameter(Mandatory)][string]$ManagedBlock,
        [Parameter(Mandatory)][string]$BeginMarker,
        [Parameter(Mandatory)][string]$EndMarker,
        [Parameter(Mandatory)][string]$RelativePath
    )

    if ($null -eq $ExistingContent) { $ExistingContent = '' }
    $begins = [regex]::Matches($ExistingContent, [regex]::Escape($BeginMarker)).Count
    $ends = [regex]::Matches($ExistingContent, [regex]::Escape($EndMarker)).Count
    if ($begins -ne $ends -or $begins -gt 1) { throw "CONFLICT: Malformed managed block: $RelativePath" }
    if ($begins -eq 1) {
        $pattern = '(?s)' + [regex]::Escape($BeginMarker) + '.*?' + [regex]::Escape($EndMarker)
        return [regex]::Replace($ExistingContent, $pattern, [System.Text.RegularExpressions.MatchEvaluator]{ param($match) $ManagedBlock }, 1)
    }
    if ([string]::IsNullOrWhiteSpace($ExistingContent)) { return "$ManagedBlock`n" }
    return "$($ExistingContent.TrimEnd())`n`n$ManagedBlock`n"
}

function Get-AITeamCanonicalStringHash {
    param([Parameter(Mandatory)][string]$Content)
    $normalized = $Content -replace "`r`n", "`n" -replace "`r", "`n"
    $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($normalized)
    return [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($bytes))
}

function Get-AITeamInstallRecordData {
    param([Parameter(Mandatory)][string]$Path)
    $statePath = Join-Path $Path 'ai-team/runtime/deployments/install-state.json'
    $state = Read-AITeamInstallState -Path $statePath
    if ($state.read_error -or -not $state.data -or $state.data.schema_version -ne 1) { return $null }
    return $state.data
}

function Test-AITeamInstalledStateHealth {
    param([Parameter(Mandatory)][string]$Path)

    $errors = [System.Collections.Generic.List[string]]::new()
    $state = Get-AITeamInstallRecordData -Path $Path
    if (-not $state) { return [PSCustomObject]@{ healthy = $false; state = $null; errors = @('The exact installation record is missing or malformed.') } }
    $manifest = Get-AITeamInstalledManifest -Path $Path
    if (-not $manifest -or [string]$manifest.package_version -ne [string]$state.installed_version) { $errors.Add('The installed package manifest does not match the installation record.') }

    foreach ($property in @($state.last_verified_managed_hashes.PSObject.Properties)) {
        $relative = [string]$property.Name
        if ([System.IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\\/])\.\.([\\/]|$)') { $errors.Add("Unsafe path in untrusted installation record: $relative"); continue }
        try {
            $target = Resolve-AITeamPackagePath -RootPath $Path -RelativePath $relative
            Assert-AITeamSafeDeploymentPath -RootPath $Path -Path $target | Out-Null
            if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { $errors.Add("Managed file is missing: $relative") }
            elseif ((Get-AITeamCanonicalHash -Path $target) -ne [string]$property.Value) { $errors.Add("Managed file drift: $relative") }
        }
        catch { $errors.Add(($_.Exception.Message -replace '^CONFLICT:\s*', '')) }
    }
    foreach ($block in Get-AITeamFixedManagedTextBlocks) {
        $property = $state.managed_block_hashes.PSObject.Properties[$block.path]
        $target = Join-Path $Path $block.path
        if (-not $property -or -not (Test-Path -LiteralPath $target -PathType Leaf)) { $errors.Add("Managed block is missing: $($block.path)"); continue }
        try {
            $content = [System.IO.File]::ReadAllText($target, [System.Text.UTF8Encoding]::new($false, $true))
            $managed = Get-AITeamManagedBlockText -Content $content -BeginMarker $block.begin_marker -EndMarker $block.end_marker
            if ((Get-AITeamCanonicalStringHash -Content $managed) -ne [string]$property.Value) { $errors.Add("Managed block drift: $($block.path)") }
        }
        catch { $errors.Add("Malformed managed block: $($block.path)") }
    }
    return [PSCustomObject]@{ healthy = ($errors.Count -eq 0); state = $state; errors = @($errors) }
}

function New-AITeamDeploymentEntry {
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$StagingRoot,
        [Parameter(Mandatory)][string]$RelativePath,
        [Parameter(Mandatory)][byte[]]$Bytes
    )

    $target = Resolve-AITeamPackagePath -RootPath $Root -RelativePath $RelativePath
    Assert-AITeamSafeDeploymentPath -RootPath $Root -Path $target | Out-Null
    $intendedHash = [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($Bytes))
    if ((Test-Path -LiteralPath $target -PathType Leaf) -and (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -eq $intendedHash) { return $null }
    $staged = Resolve-AITeamPackagePath -RootPath $StagingRoot -RelativePath $RelativePath
    New-Item -ItemType Directory -Path (Split-Path -Parent $staged) -Force | Out-Null
    [System.IO.File]::WriteAllBytes($staged, $Bytes)
    return [PSCustomObject]@{
        relative_path = $RelativePath
        target_path = $target
        staged_path = $staged
        intended_hash = $intendedHash
        existed = (Test-Path -LiteralPath $target -PathType Leaf)
        prior_hash = if (Test-Path -LiteralPath $target -PathType Leaf) { (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash } else { $null }
        committed = $false
        operation_index = 0
    }
}

function Invoke-AITeamAtomicFileCommit {
    param(
        [Parameter(Mandatory)][object]$Entry,
        [Parameter(Mandatory)][string]$RootPath,
        [Parameter(Mandatory)][string]$StagingRoot
    )

    $parent = Split-Path -Parent $Entry.target_path
    New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop | Out-Null
    Assert-AITeamSafeDeploymentPath -RootPath $RootPath -Path $Entry.target_path | Out-Null
    Assert-AITeamSafeDeploymentPath -RootPath $StagingRoot -Path $Entry.staged_path | Out-Null
    if ($Entry.existed) { [System.IO.File]::Move($Entry.staged_path, $Entry.target_path, $true) }
    else { [System.IO.File]::Move($Entry.staged_path, $Entry.target_path) }
}

function Remove-AITeamOldDeploymentBackups {
    param([Parameter(Mandatory)][object]$Paths)
    $old = @(Get-ChildItem -LiteralPath $Paths.backup_root -Directory -Force -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -Skip $script:DeploymentMetadataRetention)
    foreach ($item in $old) {
        if ((Test-AITeamContainedPath -RootPath $Paths.backup_root -CandidatePath $item.FullName) -and -not (Test-AITeamReparsePoint -Path $item.FullName)) {
            Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Invoke-AITeamPackageDeployment {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$PackageRoot,
        [switch]$ApproveHooks,
        [ValidateRange(0, 2147483647)][int]$FailureAfterOperations = 0
    )

    $targetRoot = [System.IO.Path]::GetFullPath($Path)
    $sourceRoot = [System.IO.Path]::GetFullPath($PackageRoot)
    if (-not (Test-AITeamGitWorkspace -Path $targetRoot)) { throw 'Install requires an existing Git workspace.' }
    Assert-AITeamSafeDeploymentPath -RootPath $targetRoot -Path $targetRoot -AllowHardLink | Out-Null
    $validation = Test-AITeamPackageManifest -PackageRoot $sourceRoot -ManifestPath (Join-Path $sourceRoot 'ai-team/package-manifest.json')
    if (-not $validation.healthy) { throw "Verified package contents are unhealthy: $($validation.errors -join '; ')" }

    $paths = Get-AITeamDeploymentPaths -Path $targetRoot
    Enter-AITeamDeploymentLock -Paths $paths
    $backupPath = $null
    $journal = $null
    try {
        $managedBlocks = @(Get-AITeamFixedManagedTextBlocks)
        $blockPaths = @($managedBlocks.path)
        $seedPaths = @($validation.manifest.seed_assets | Where-Object copy_if_absent | ForEach-Object path)
        $managedFiles = @(Get-AITeamManagedFileInventory -PackageRoot $sourceRoot -IncludeSeedAssets | Where-Object { $blockPaths -notcontains $_ })
        $state = Get-AITeamInstallRecordData -Path $targetRoot
        $conflicts = [System.Collections.Generic.List[string]]::new()

        foreach ($relative in $managedFiles) {
            if ($seedPaths -contains $relative) { continue }
            $target = Resolve-AITeamPackagePath -RootPath $targetRoot -RelativePath $relative
            Assert-AITeamSafeDeploymentPath -RootPath $targetRoot -Path $target | Out-Null
            if (Test-Path -LiteralPath $target -PathType Leaf) {
                $oldProperty = if ($state) { $state.last_verified_managed_hashes.PSObject.Properties[$relative] } else { $null }
                if (-not $oldProperty) {
                    if (@($validation.manifest.hooks) -notcontains $relative) { $conflicts.Add("Existing unmanaged file conflicts with package path: $relative") }
                }
                elseif ((Get-AITeamCanonicalHash -Path $target) -ne [string]$oldProperty.Value) {
                    $conflicts.Add("User-modified managed file conflicts with deployment: $relative")
                }
            }
        }

        $blockOutputs = [ordered]@{}
        $blockHashes = [ordered]@{}
        $sourceAgents = [System.IO.File]::ReadAllText((Join-Path $sourceRoot 'AGENTS.md'), [System.Text.UTF8Encoding]::new($false, $true))
        $agentsBlock = Get-AITeamManagedBlockText -Content $sourceAgents -BeginMarker '<!-- BEGIN AI-TEAM MANAGED BLOCK -->' -EndMarker '<!-- END AI-TEAM MANAGED BLOCK -->'
        foreach ($block in $managedBlocks) {
            $target = Resolve-AITeamPackagePath -RootPath $targetRoot -RelativePath $block.path
            Assert-AITeamSafeDeploymentPath -RootPath $targetRoot -Path $target | Out-Null
            $existing = if (Test-Path -LiteralPath $target -PathType Leaf) { [System.IO.File]::ReadAllText($target, [System.Text.UTF8Encoding]::new($false, $true)) } else { '' }
            $managedBlock = switch ($block.path) {
                '.gitignore' { "# BEGIN AI-TEAM MANAGED BLOCK`nai-team/runtime/context/`nai-team/runtime/work/`nai-team/runtime/deployments/`n# END AI-TEAM MANAGED BLOCK" }
                default { $agentsBlock }
            }
            try {
                if ($state -and $state.managed_block_hashes.PSObject.Properties[$block.path] -and $existing) {
                    try { $existingBlock = Get-AITeamManagedBlockText -Content $existing -BeginMarker $block.begin_marker -EndMarker $block.end_marker }
                    catch { throw "CONFLICT: Malformed managed block: $($block.path)" }
                    if ((Get-AITeamCanonicalStringHash -Content $existingBlock) -ne [string]$state.managed_block_hashes.PSObject.Properties[$block.path].Value) {
                        $conflicts.Add("User-modified managed block conflicts with deployment: $($block.path)")
                    }
                }
                $blockOutputs[$block.path] = Merge-AITeamManagedBlock -ExistingContent $existing -ManagedBlock $managedBlock -BeginMarker $block.begin_marker -EndMarker $block.end_marker -RelativePath $block.path
                $blockHashes[$block.path] = Get-AITeamCanonicalStringHash -Content $managedBlock
            }
            catch { $conflicts.Add(($_.Exception.Message -replace '^CONFLICT:\s*', '')) }
        }

        $hookChanges = foreach ($hook in @($validation.manifest.hooks)) {
            $target = Resolve-AITeamPackagePath -RootPath $targetRoot -RelativePath $hook
            $source = Resolve-AITeamPackagePath -RootPath $sourceRoot -RelativePath $hook
            if (-not (Test-Path -LiteralPath $target -PathType Leaf) -or (Get-AITeamCanonicalHash -Path $target) -ne (Get-AITeamCanonicalHash -Path $source)) { $hook }
        }
        if (@($hookChanges).Count -gt 0 -and -not $ApproveHooks) { $conflicts.Add("Hook changes require explicit consent: $($hookChanges -join ', ')") }
        if ($conflicts.Count -gt 0) { throw "CONFLICT: $($conflicts -join '; ')" }

        Set-AITeamUserOnlyDirectory -Path $paths.staging_path
        $entries = [System.Collections.Generic.List[object]]::new()
        $utf8 = [System.Text.UTF8Encoding]::new($false)
        foreach ($relative in $managedFiles) {
            if ($seedPaths -contains $relative -and (Test-Path -LiteralPath (Join-Path $targetRoot $relative) -PathType Leaf)) { continue }
            $source = Resolve-AITeamPackagePath -RootPath $sourceRoot -RelativePath $relative
            $entry = New-AITeamDeploymentEntry -Root $targetRoot -StagingRoot $paths.staging_path -RelativePath $relative -Bytes ([System.IO.File]::ReadAllBytes($source))
            if ($entry) { $entries.Add($entry) }
        }
        foreach ($block in $managedBlocks) {
            $entry = New-AITeamDeploymentEntry -Root $targetRoot -StagingRoot $paths.staging_path -RelativePath $block.path -Bytes $utf8.GetBytes([string]$blockOutputs[$block.path])
            if ($entry) { $entries.Add($entry) }
        }
        $manifestRelative = 'ai-team/package-manifest.json'
        $entry = New-AITeamDeploymentEntry -Root $targetRoot -StagingRoot $paths.staging_path -RelativePath $manifestRelative -Bytes ([System.IO.File]::ReadAllBytes((Join-Path $sourceRoot $manifestRelative)))
        if ($entry) { $entries.Add($entry) }

        $managedHashes = [ordered]@{}
        foreach ($relative in $managedFiles) {
            if ($seedPaths -contains $relative) { continue }
            $managedHashes[$relative] = [string]$validation.manifest.hashes.files.PSObject.Properties[$relative].Value
        }
        $record = [ordered]@{
            schema_version = 1
            installed_version = [string]$validation.manifest.package_version
            last_verified_managed_hashes = $managedHashes
            managed_block_hashes = $blockHashes
        }
        $recordBytes = $utf8.GetBytes(($record | ConvertTo-Json -Depth 64))
        $entry = New-AITeamDeploymentEntry -Root $targetRoot -StagingRoot $paths.staging_path -RelativePath 'ai-team/runtime/deployments/install-state.json' -Bytes $recordBytes
        if ($entry) { $entries.Add($entry) }

        $secondValidation = Test-AITeamPackageManifest -PackageRoot $sourceRoot -ManifestPath (Join-Path $sourceRoot 'ai-team/package-manifest.json')
        if (-not $secondValidation.healthy) { throw 'Verified package contents changed during deployment staging.' }
        foreach ($entry in $entries) {
            Assert-AITeamSafeDeploymentPath -RootPath $targetRoot -Path $entry.target_path | Out-Null
            Assert-AITeamSafeDeploymentPath -RootPath $paths.staging_path -Path $entry.staged_path | Out-Null
            if ((Get-FileHash -LiteralPath $entry.staged_path -Algorithm SHA256).Hash -ne $entry.intended_hash) { throw "Staged file integrity check failed: $($entry.relative_path)" }
        }

        if ($entries.Count -eq 0) {
            Remove-AITeamOldDeploymentBackups -Paths $paths
            return [PSCustomObject]@{ version = [string]$validation.manifest.package_version; changed_files = @(); backup_path = $null }
        }

        $transactionId = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffffZ') + '-' + [Guid]::NewGuid().ToString('N')
        $backupPath = Join-Path $paths.backup_root $transactionId
        Set-AITeamUserOnlyDirectory -Path $backupPath
        foreach ($entry in $entries | Where-Object existed) {
            Assert-AITeamSafeDeploymentPath -RootPath $targetRoot -Path $entry.target_path | Out-Null
            if ((Get-FileHash -LiteralPath $entry.target_path -Algorithm SHA256).Hash -ne $entry.prior_hash) { throw "CONFLICT: Deployment target changed before backup: $($entry.relative_path)" }
            $backup = Join-Path $backupPath $entry.relative_path
            New-Item -ItemType Directory -Path (Split-Path -Parent $backup) -Force | Out-Null
            Assert-AITeamSafeDeploymentPath -RootPath $backupPath -Path $backup | Out-Null
            Copy-Item -LiteralPath $entry.target_path -Destination $backup -Force -ErrorAction Stop
        }
        $index = 0
        foreach ($entry in $entries) { $entry.operation_index = $index; $index++ }
        $journal = [ordered]@{ schema_version = 1; state = 'applying'; target_path = $targetRoot; backup_path = $backupPath; entries = @($entries | Select-Object relative_path, existed, committed, operation_index) }
        Write-AITeamJsonFile -Path $paths.journal_path -Value $journal

        $completed = 0
        foreach ($entry in $entries) {
            Assert-AITeamSafeDeploymentPath -RootPath $targetRoot -Path $entry.target_path | Out-Null
            Assert-AITeamSafeDeploymentPath -RootPath $paths.staging_path -Path $entry.staged_path | Out-Null
            $existsNow = Test-Path -LiteralPath $entry.target_path -PathType Leaf
            if ($existsNow -ne $entry.existed) { throw "CONFLICT: Deployment target changed before commit: $($entry.relative_path)" }
            if ($entry.existed -and (Get-FileHash -LiteralPath $entry.target_path -Algorithm SHA256).Hash -ne $entry.prior_hash) { throw "CONFLICT: Deployment target changed before commit: $($entry.relative_path)" }
            if ((Get-FileHash -LiteralPath $entry.staged_path -Algorithm SHA256).Hash -ne $entry.intended_hash) { throw "Staged file changed before commit: $($entry.relative_path)" }
            Invoke-AITeamAtomicFileCommit -Entry $entry -RootPath $targetRoot -StagingRoot $paths.staging_path
            $entry.committed = $true
            $journal.entries[$entry.operation_index].committed = $true
            Write-AITeamJsonFile -Path $paths.journal_path -Value $journal
            $completed++
            if ($FailureAfterOperations -gt 0 -and $completed -ge $FailureAfterOperations) { throw "Injected deployment failure after $completed operations." }
        }
        $journal.state = 'complete'
        Write-AITeamJsonFile -Path $paths.journal_path -Value $journal
        Remove-Item -LiteralPath $paths.journal_path -Force -ErrorAction Stop
        Remove-AITeamOldDeploymentBackups -Paths $paths
        return [PSCustomObject]@{ version = [string]$validation.manifest.package_version; changed_files = @($entries.relative_path); backup_path = $backupPath }
    }
    catch {
        if ($journal -and $journal.state -eq 'applying') {
            try { Restore-AITeamDeploymentJournal -Paths $paths -Journal ([PSCustomObject]$journal); Remove-Item -LiteralPath $paths.journal_path -Force -ErrorAction SilentlyContinue }
            catch { throw "Deployment failed and rollback could not complete: $($_.Exception.Message)" }
        }
        throw
    }
    finally {
        if (Test-Path -LiteralPath $paths.staging_path) { Remove-Item -LiteralPath $paths.staging_path -Recurse -Force -ErrorAction SilentlyContinue }
        Exit-AITeamDeploymentLock -Paths $paths
    }
}
