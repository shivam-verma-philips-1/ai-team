Set-StrictMode -Version Latest

$script:DeploymentMetadataRetention = 3

function Get-AITeamPathComparison {
    if ([OperatingSystem]::IsWindows()) { return [StringComparison]::OrdinalIgnoreCase }
    return [StringComparison]::Ordinal
}

function Get-AITeamRawHash {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash
}

function Get-AITeamBytesHash {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes))
}

function Test-AITeamContainedPath {
    param([Parameter(Mandatory)][string]$RootPath, [Parameter(Mandatory)][string]$CandidatePath)
    $root = [IO.Path]::GetFullPath($RootPath).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $candidate = [IO.Path]::GetFullPath($CandidatePath)
    $relative = [IO.Path]::GetRelativePath($root, $candidate)
    return $relative -ne '..' -and -not $relative.StartsWith("..$([IO.Path]::DirectorySeparatorChar)", (Get-AITeamPathComparison)) -and -not [IO.Path]::IsPathRooted($relative)
}

function Test-AITeamHardLink {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    try { return @((Get-Item -LiteralPath $Path -Force -ErrorAction Stop).LinkType) -contains 'HardLink' }
    catch { return $true }
}

function Assert-AITeamSafeDeploymentPath {
    param([Parameter(Mandatory)][string]$RootPath, [Parameter(Mandatory)][string]$Path, [switch]$AllowHardLink)
    $root = [IO.Path]::GetFullPath($RootPath)
    $candidate = [IO.Path]::GetFullPath($Path)
    if (-not (Test-AITeamContainedPath -RootPath $root -CandidatePath $candidate)) { throw "CONFLICT: Deployment path escapes its authorized root: $candidate" }
    if (-not (Test-AITeamSafeDestinationAncestors -Path $candidate)) { throw "CONFLICT: Deployment path traverses a reparse point: $candidate" }
    if ((Test-Path -LiteralPath $candidate) -and (Test-AITeamReparsePoint -Path $candidate)) { throw "CONFLICT: Deployment path is a reparse point: $candidate" }
    if (-not $AllowHardLink -and (Test-AITeamHardLink -Path $candidate)) { throw "CONFLICT: Deployment path is a hard link: $candidate" }
    return $candidate
}

function Get-AITeamDeploymentPaths {
    param([Parameter(Mandatory)][string]$Path)
    $target = [IO.Path]::GetFullPath($Path).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $parent = [IO.Path]::GetDirectoryName($target)
    if (-not $parent) { throw 'The workspace must have a parent directory.' }
    $leaf = ([IO.Path]::GetFileName($target) -replace '[^A-Za-z0-9_.-]', '_')
    if (-not $leaf) { $leaf = 'workspace' }
    $metadata = Join-Path $parent ".$leaf.ai-team-deployments"
    return [PSCustomObject]@{
        target = $target
        metadata_root = $metadata
        backup_root = (Join-Path $metadata 'backups')
        baseline_path = (Join-Path $metadata 'trusted-baseline.json')
        lock_path = (Join-Path $metadata 'deployment.lock.json')
        journal_path = (Join-Path $metadata 'journal.json')
        staging_path = (Join-Path $parent ".$leaf.ai-team-$([Guid]::NewGuid().ToString('N')).staging")
    }
}

function Test-AITeamMetadataSecurity {
    param([Parameter(Mandatory)][string]$Path)
    try {
        if (-not (Test-Path -LiteralPath $Path -PathType Container) -or (Test-AITeamReparsePoint -Path $Path)) { return $false }
        if ([OperatingSystem]::IsWindows()) {
            $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
            if (-not $acl.AreAccessRulesProtected) { return $false }
            $currentSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            $ownerSid = $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
            if ($ownerSid -ne $currentSid) { return $false }
            $allowed = @($acl.Access | Where-Object AccessControlType -EQ Allow)
            foreach ($rule in $allowed) {
                $sid = $rule.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value
                if ($sid -ne $currentSid -and $sid -notin @('S-1-5-18', 'S-1-5-32-544')) { return $false }
            }
            return $allowed.Count -gt 0
        }
        return ([IO.File]::GetUnixFileMode($Path) -band ([IO.UnixFileMode]::GroupRead -bor [IO.UnixFileMode]::GroupWrite -bor [IO.UnixFileMode]::GroupExecute -bor [IO.UnixFileMode]::OtherRead -bor [IO.UnixFileMode]::OtherWrite -bor [IO.UnixFileMode]::OtherExecute)) -eq 0
    }
    catch { return $false }
}

function Test-AITeamMetadataLeafSecurity {
    param([Parameter(Mandatory)][string]$Path)
    try {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf) -or (Test-AITeamReparsePoint -Path $Path) -or (Test-AITeamHardLink -Path $Path)) { return $false }
        if ([OperatingSystem]::IsWindows()) {
            $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
            $currentSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            if ($acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -ne $currentSid) { return $false }
            foreach ($rule in @($acl.Access | Where-Object AccessControlType -EQ Allow)) {
                $sid = $rule.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value
                if ($sid -ne $currentSid -and $sid -notin @('S-1-5-18', 'S-1-5-32-544')) { return $false }
            }
            return $true
        }
        return ([IO.File]::GetUnixFileMode($Path) -band ([IO.UnixFileMode]::GroupRead -bor [IO.UnixFileMode]::GroupWrite -bor [IO.UnixFileMode]::GroupExecute -bor [IO.UnixFileMode]::OtherRead -bor [IO.UnixFileMode]::OtherWrite -bor [IO.UnixFileMode]::OtherExecute)) -eq 0
    }
    catch { return $false }
}

function Initialize-AITeamSecureDirectory {
    param([Parameter(Mandatory)][string]$Path)
    $full = [IO.Path]::GetFullPath($Path)
    if (-not (Test-AITeamSafeDestinationAncestors -Path $full)) { throw "CONFLICT: Deployment metadata traverses a reparse point: $full" }
    if (Test-Path -LiteralPath $full) {
        if (-not (Test-AITeamMetadataSecurity -Path $full)) { throw "CONFLICT: Deployment metadata is linked, unowned, or not user-only: $full" }
        return
    }
    New-Item -ItemType Directory -Path $full -ErrorAction Stop | Out-Null
    if ([OperatingSystem]::IsWindows()) {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        $output = & icacls.exe $full /inheritance:r /grant:r "${identity}:(OI)(CI)F" 2>&1
        if ($LASTEXITCODE -ne 0) { throw "Unable to secure deployment metadata: $($output | Out-String)" }
    }
    else { [IO.File]::SetUnixFileMode($full, [IO.UnixFileMode]'UserRead, UserWrite, UserExecute') }
    if (-not (Test-AITeamMetadataSecurity -Path $full)) { throw "CONFLICT: Deployment metadata could not be verified as user-only: $full" }
}

function Assert-AITeamSafeMetadataLeaf {
    param([Parameter(Mandatory)][object]$Paths, [Parameter(Mandatory)][string]$Path, [switch]$MayBeAbsent)
    if (-not (Test-AITeamMetadataSecurity -Path $Paths.metadata_root)) { throw 'CONFLICT: Deployment metadata security changed.' }
    if (-not (Test-AITeamContainedPath -RootPath $Paths.metadata_root -CandidatePath $Path)) { throw 'CONFLICT: Deployment metadata leaf escaped its root.' }
    if (Test-Path -LiteralPath $Path) {
        if (-not (Test-AITeamMetadataLeafSecurity -Path $Path)) { throw "CONFLICT: Deployment metadata leaf is linked, unowned, or not user-only: $Path" }
    }
    elseif (-not $MayBeAbsent) { throw "CONFLICT: Deployment metadata leaf is missing: $Path" }
}

function Assert-AITeamMetadataMutationRoot {
    param([Parameter(Mandatory)][object]$Paths)
    $expected = Get-AITeamDeploymentPaths -Path $Paths.target
    foreach ($name in @('metadata_root','backup_root','lock_path','journal_path','baseline_path')) {
        if (-not [string]::Equals([IO.Path]::GetFullPath([string]$Paths.$name), [IO.Path]::GetFullPath([string]$expected.$name), (Get-AITeamPathComparison))) {
            throw 'CONFLICT: Deployment metadata identity changed before cleanup.'
        }
    }
    if (-not (Test-AITeamSafeDestinationAncestors -Path $Paths.metadata_root) -or -not (Test-AITeamMetadataSecurity -Path $Paths.metadata_root)) {
        throw 'CONFLICT: Deployment metadata root is unsafe for cleanup.'
    }
}

function Remove-AITeamMetadataLeafSafely {
    param([Parameter(Mandatory)][object]$Paths,[Parameter(Mandatory)][string]$Path)
    Assert-AITeamMetadataMutationRoot -Paths $Paths
    if (-not (Test-Path -LiteralPath $Path)) { return }
    Assert-AITeamSafeMetadataLeaf -Paths $Paths -Path $Path
    Remove-Item -LiteralPath $Path -Force -ErrorAction Stop
}

function Assert-AITeamSafeRemovalTree {
    param([Parameter(Mandatory)][string]$RootPath,[Parameter(Mandatory)][string]$Path)
    $root = [IO.Path]::GetFullPath($RootPath)
    $candidate = [IO.Path]::GetFullPath($Path)
    if (-not (Test-AITeamContainedPath -RootPath $root -CandidatePath $candidate) -or -not (Test-Path -LiteralPath $candidate -PathType Container) -or (Test-AITeamReparsePoint -Path $candidate)) {
        throw 'CONFLICT: Cleanup tree is outside its authorized root or linked.'
    }
    $pending = [Collections.Generic.Stack[string]]::new()
    $pending.Push($candidate)
    while ($pending.Count -gt 0) {
        $directory = $pending.Pop()
        foreach ($item in @(Get-ChildItem -LiteralPath $directory -Force -ErrorAction Stop)) {
            if (Test-AITeamReparsePoint -Path $item.FullName) { throw 'CONFLICT: Cleanup tree contains a linked entry.' }
            if ($item.PSIsContainer) { $pending.Push($item.FullName) }
            elseif (Test-AITeamHardLink -Path $item.FullName) { throw 'CONFLICT: Cleanup tree contains a hard-linked entry.' }
        }
    }
}

function Remove-AITeamMetadataTreeSafely {
    param([Parameter(Mandatory)][object]$Paths,[Parameter(Mandatory)][string]$Path)
    Assert-AITeamMetadataMutationRoot -Paths $Paths
    if (-not (Test-Path -LiteralPath $Path)) { return }
    if (-not (Test-AITeamMetadataSecurity -Path $Paths.backup_root)) { throw 'CONFLICT: Deployment backup root is unsafe for cleanup.' }
    Assert-AITeamSafeRemovalTree -RootPath $Paths.backup_root -Path $Path
    Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
}

function Remove-AITeamStagingTreeSafely {
    param([Parameter(Mandatory)][object]$Paths)
    if (-not (Test-Path -LiteralPath $Paths.staging_path)) { return }
    $parent = [IO.Path]::GetDirectoryName($Paths.target)
    $leaf = ([IO.Path]::GetFileName($Paths.target) -replace '[^A-Za-z0-9_.-]', '_')
    $name = [IO.Path]::GetFileName($Paths.staging_path)
    if ($name -notmatch "^\.$([regex]::Escape($leaf))\.ai-team-[a-f0-9]{32}\.staging$") { throw 'CONFLICT: Deployment staging identity is invalid for cleanup.' }
    if (-not (Test-AITeamSafeDestinationAncestors -Path $Paths.staging_path)) { throw 'CONFLICT: Deployment staging ancestors are unsafe for cleanup.' }
    Assert-AITeamSafeRemovalTree -RootPath $parent -Path $Paths.staging_path
    Remove-Item -LiteralPath $Paths.staging_path -Recurse -Force -ErrorAction Stop
}

function Write-AITeamAtomicJson {
    param([Parameter(Mandatory)][object]$Paths, [Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][object]$Value)
    Assert-AITeamSafeMetadataLeaf -Paths $Paths -Path $Path -MayBeAbsent
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes(($Value | ConvertTo-Json -Depth 64))
    $temp = Join-Path $Paths.metadata_root ".$([IO.Path]::GetFileName($Path)).$([Guid]::NewGuid().ToString('N')).tmp"
    $stream = [IO.File]::Open($temp, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try { $stream.Write($bytes); $stream.Flush($true) } finally { $stream.Dispose() }
    if (-not [OperatingSystem]::IsWindows()) { [IO.File]::SetUnixFileMode($temp, [IO.UnixFileMode]'UserRead, UserWrite') }
    Assert-AITeamSafeMetadataLeaf -Paths $Paths -Path $temp
    Assert-AITeamSafeMetadataLeaf -Paths $Paths -Path $Path -MayBeAbsent
    [IO.File]::Move($temp, $Path, $true)
}

function Test-AITeamProcessAlive {
    param([int]$ProcessId)
    return $ProcessId -gt 0 -and $null -ne (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue)
}

function Get-AITeamAuthorizedBaseline {
    param([Parameter(Mandatory)][object]$Paths)
    if (-not (Test-Path -LiteralPath $Paths.metadata_root)) { return $null }
    if (-not (Test-AITeamMetadataSecurity -Path $Paths.metadata_root)) { throw 'CONFLICT: Trusted deployment baseline metadata is not user-only.' }
    if (-not (Test-Path -LiteralPath $Paths.baseline_path -PathType Leaf)) { return $null }
    Assert-AITeamSafeMetadataLeaf -Paths $Paths -Path $Paths.baseline_path
    try { $baseline = Get-Content -LiteralPath $Paths.baseline_path -Raw -ErrorAction Stop | ConvertFrom-Json -Depth 64 -ErrorAction Stop }
    catch { throw 'CONFLICT: Trusted deployment baseline is malformed.' }
    $required = @('schema_version','target_path','package_version','manifest_hash','inventory')
    if (@($required | Where-Object { $_ -notin $baseline.PSObject.Properties.Name }).Count -gt 0) { throw 'CONFLICT: Trusted deployment baseline inventory is invalid.' }
    if ($baseline.schema_version -ne 1 -or -not [string]::Equals([IO.Path]::GetFullPath([string]$baseline.target_path), $Paths.target, (Get-AITeamPathComparison))) { throw 'CONFLICT: Trusted deployment baseline identity is invalid.' }
    if ([string]$baseline.package_version -notmatch '^\d+\.\d+\.\d+$' -or [string]$baseline.manifest_hash -notmatch '^[A-F0-9]{64}$' -or @($baseline.inventory).Count -eq 0) { throw 'CONFLICT: Trusted deployment baseline inventory is invalid.' }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($item in @($baseline.inventory)) {
        if (@('path','kind','hash') | Where-Object { $_ -notin $item.PSObject.Properties.Name }) { throw 'CONFLICT: Trusted deployment baseline inventory is invalid.' }
        if (-not $item.path -or -not $seen.Add([string]$item.path) -or $item.kind -notin @('managed','hook','seed','block','manifest','record') -or [string]$item.hash -notmatch '^[A-F0-9]{64}$') { throw 'CONFLICT: Trusted deployment baseline inventory is invalid.' }
        try { [void](Resolve-AITeamPackagePath -RootPath $Paths.target -RelativePath ([string]$item.path)) }
        catch { throw 'CONFLICT: Trusted deployment baseline inventory is invalid.' }
    }
    $manifestItem = @($baseline.inventory | Where-Object { $_.path -eq '.ai-team/package-manifest.json' -and $_.kind -eq 'manifest' })
    $recordItem = @($baseline.inventory | Where-Object { $_.path -eq '.ai-team/runtime/deployments/install-state.json' -and $_.kind -eq 'record' })
    $missingBlock = @(Get-AITeamFixedManagedTextBlocks | Where-Object { $block = $_; -not ($baseline.inventory | Where-Object { $_.path -eq $block.path -and $_.kind -eq 'block' }) }).Count -gt 0
    if ($manifestItem.Count -ne 1 -or $manifestItem[0].hash -ne $baseline.manifest_hash -or $recordItem.Count -ne 1 -or $missingBlock) { throw 'CONFLICT: Trusted deployment baseline inventory is invalid.' }
    return $baseline
}

function Get-AITeamBaselineItem {
    param([object]$Baseline, [string]$RelativePath)
    if (-not $Baseline) { return $null }
    return @($Baseline.inventory | Where-Object { $_.path -eq $RelativePath } | Select-Object -First 1)[0]
}

function ConvertFrom-AITeamUtf8Document {
    param([Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Bytes, [Parameter(Mandatory)][string]$RelativePath)
    $hasBom = $Bytes.Length -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF
    if ($hasBom) { [byte[]]$body = $Bytes[3..($Bytes.Length - 1)] } else { [byte[]]$body = $Bytes }
    try { $text = if($body.Length){[Text.UTF8Encoding]::new($false, $true).GetString($body)}else{''} } catch { throw "CONFLICT: Managed text file is not valid UTF-8: $RelativePath" }
    return [PSCustomObject]@{ text=$text; bom=$hasBom }
}

function Get-AITeamStrictManagedBlock {
    param([Parameter(Mandatory)][string]$Text, [Parameter(Mandatory)][string]$BeginMarker, [Parameter(Mandatory)][string]$EndMarker, [Parameter(Mandatory)][string]$RelativePath)
    $beginMatches = [regex]::Matches($Text, [regex]::Escape($BeginMarker))
    $endMatches = [regex]::Matches($Text, [regex]::Escape($EndMarker))
    if ($beginMatches.Count -ne 1 -or $endMatches.Count -ne 1 -or $beginMatches[0].Index -ge $endMatches[0].Index) { throw "CONFLICT: Malformed managed block: $RelativePath" }
    foreach ($match in @($beginMatches[0], $endMatches[0])) {
        $beforeOk = $match.Index -eq 0 -or $Text[$match.Index - 1] -eq "`n"
        $after = $match.Index + $match.Length
        $afterOk = $after -eq $Text.Length -or $Text[$after] -eq "`n" -or ($Text[$after] -eq "`r" -and $after + 1 -lt $Text.Length -and $Text[$after + 1] -eq "`n")
        if (-not $beforeOk -or -not $afterOk) { throw "CONFLICT: Malformed managed block: $RelativePath" }
    }
    $end = $endMatches[0].Index + $endMatches[0].Length
    return [PSCustomObject]@{ start=$beginMatches[0].Index; end=$end; text=$Text.Substring($beginMatches[0].Index, $end-$beginMatches[0].Index) }
}

function Merge-AITeamManagedBlockBytes {
    param([AllowEmptyCollection()][byte[]]$ExistingBytes, [string]$ManagedBlock, [string]$BeginMarker, [string]$EndMarker, [string]$RelativePath)
    if ($null -eq $ExistingBytes) { $ExistingBytes = [byte[]]@() }
    $doc = ConvertFrom-AITeamUtf8Document -Bytes $ExistingBytes -RelativePath $RelativePath
    $newline = if ($doc.text.Contains("`r`n", [StringComparison]::Ordinal)) { "`r`n" } else { "`n" }
    $replacement = ($ManagedBlock -replace "`r`n", "`n" -replace "`r", "`n") -replace "`n", $newline
    $hasBegin = $doc.text.Contains($BeginMarker, [StringComparison]::Ordinal)
    $hasEnd = $doc.text.Contains($EndMarker, [StringComparison]::Ordinal)
    if ($hasBegin -or $hasEnd) {
        $block = Get-AITeamStrictManagedBlock -Text $doc.text -BeginMarker $BeginMarker -EndMarker $EndMarker -RelativePath $RelativePath
        $merged = $doc.text.Substring(0,$block.start) + $replacement + $doc.text.Substring($block.end)
    }
    elseif ($doc.text.Length -eq 0) { $merged = $replacement + $newline }
    else {
        $separator = if ($doc.text.EndsWith($newline, [StringComparison]::Ordinal)) { $newline } else { $newline + $newline }
        $merged = $doc.text + $separator + $replacement + $newline
    }
    $body = [Text.UTF8Encoding]::new($false).GetBytes($merged)
    if ($doc.bom) { return [byte[]](0xEF,0xBB,0xBF) + $body }
    return $body
}

function Get-AITeamManagedBlockHashFromBytes {
    param([byte[]]$Bytes, [object]$Block)
    $doc = ConvertFrom-AITeamUtf8Document -Bytes $Bytes -RelativePath $Block.path
    $found = Get-AITeamStrictManagedBlock -Text $doc.text -BeginMarker $Block.begin_marker -EndMarker $Block.end_marker -RelativePath $Block.path
    return Get-AITeamBytesHash -Bytes ([Text.UTF8Encoding]::new($false).GetBytes(($found.text -replace "`r`n","`n" -replace "`r","`n")))
}

function New-AITeamPlannedFile {
    param([string]$Root, [string]$RelativePath, [byte[]]$Bytes, [string]$Kind, [object]$Baseline, [switch]$ApproveHooks, [switch]$LegacyMigration)
    $target = Resolve-AITeamPackagePath -RootPath $Root -RelativePath $RelativePath
    Assert-AITeamSafeDeploymentPath -RootPath $Root -Path $target | Out-Null
    $exists = Test-Path -LiteralPath $target -PathType Leaf
    $priorHash = if ($exists) { Get-AITeamRawHash $target } else { $null }
    $intendedHash = Get-AITeamBytesHash $Bytes
    $old = Get-AITeamBaselineItem -Baseline $Baseline -RelativePath $RelativePath
    $conflict = $null
    if ($exists -and $priorHash -ne $intendedHash) {
        if ($Kind -eq 'seed') { return [PSCustomObject]@{ skip=$true; relative_path=$RelativePath; kind=$Kind; conflict=$null } }
        if ($old -and $old.hash -and $priorHash -ne [string]$old.hash) { $conflict = "User-modified managed file conflicts with deployment: $RelativePath" }
        elseif (-not $old -and $Kind -ne 'hook' -and -not $LegacyMigration) { $conflict = "Existing unmanaged file conflicts with package path: $RelativePath" }
        elseif ($Kind -eq 'hook' -and -not $ApproveHooks) { $conflict = "Hook changes require explicit consent: $RelativePath" }
    }
    elseif (-not $exists -and $Kind -eq 'hook' -and -not $ApproveHooks) { $conflict = "Hook changes require explicit consent: $RelativePath" }
    return [PSCustomObject]@{ skip=($exists -and $priorHash -eq $intendedHash); relative_path=$RelativePath; kind=$Kind; target_path=$target; bytes=$Bytes; prior_hash=$priorHash; intended_hash=$intendedHash; existed=$exists; conflict=$conflict }
}

function Test-AITeamLegacyScaffold {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RootPath)

    # Legacy migration is deliberately conservative. A project is eligible
    # only when all three canonical v5 scaffold files are present, contain the
    # expected identity/invariant markers, and advertise a version no newer
    # than the current package. This avoids treating arbitrary files with
    # familiar names as an upgradeable AI Team installation while supporting
    # installs that already contain v5.2 content but lost their manifest.
    # Pre-migration (v5.0-v5.2) projects used the dot-less `ai-team/` root
    # folder; `.ai-team/` is only ever written by this package's own deployer.
    $root = [IO.Path]::GetFullPath($RootPath)
    if (Test-Path -LiteralPath (Join-Path $root '.ai-team/package-manifest.json') -PathType Leaf) { return $false }
    $required = @{
        workflow = (Join-Path $root 'ai-team/WORKFLOW.yaml')
        codex = (Join-Path $root 'ai-team/WORKFLOW.codex.yaml')
        readme = (Join-Path $root 'ai-team/README.md')
    }
    if ($required.Values | Where-Object { -not (Test-Path -LiteralPath $_ -PathType Leaf) }) { return $false }
    try {
        $utf8 = [Text.UTF8Encoding]::new($false, $true)
        $workflow = $utf8.GetString([IO.File]::ReadAllBytes($required.workflow))
        $codex = $utf8.GetString([IO.File]::ReadAllBytes($required.codex))
        $readme = $utf8.GetString([IO.File]::ReadAllBytes($required.readme))

        # Identity and structural signatures are intentionally independent of
        # user-authored descriptions or role additions, while still requiring
        # enough canonical content to establish provenance.
        $workflowMarkers = @(
            '(?m)^name:\s*ai-team-multi-agent-workflow\s*$',
            '(?m)^platform:\s*platform-neutral\s*$',
            '(?m)^work_card_states:\s*$',
            '(?m)^prompt_sources:\s*$',
            '(?m)^hooks:\s*$',
            '(?m)plan_gate_state_file:\s*ai-team/runtime/plan-gate-state\.json'
        )
        if (@($workflowMarkers | Where-Object { $workflow -notmatch $_ }).Count -gt 0) { return $false }

        $versionMatch = [Regex]::Match($workflow, '(?m)^version:\s*["'']?(?<version>[^"''\s]+)["'']?\s*$')
        if (-not $versionMatch.Success) { return $false }
        $legacyVersion = $null
        if (-not [Version]::TryParse($versionMatch.Groups['version'].Value, [ref]$legacyVersion)) { return $false }
        # v5.2.0 is the attested current package. Newer versions must never be
        # downgraded through the legacy path.
        if ($legacyVersion -gt [Version]'5.2.0') { return $false }

        $codexMarkers = @(
            '(?m)^name:\s*ai-team-codex-adapter\s*$',
            '(?m)^platform:\s*codex\s*$',
            '(?m)^canonical_workflow:\s*ai-team/WORKFLOW\.yaml\s*$',
            '(?m)^activation:\s*$',
            '(?m)^execution:\s*$',
            '(?m)^governance:\s*$'
        )
        if (@($codexMarkers | Where-Object { $codex -notmatch $_ }).Count -gt 0) { return $false }

        $readmeMarkers = @(
            '(?im)^#\s*AI Team v5(?:\.0|\.1|\.2)(?:\s|—|-)',
            '(?i)(?:setup-ai-team\.ps1|install-ai-team-command\.ps1)',
            '(?i)(?:TargetProjectPath|ai-team\.ps1\s+new)',
            '(?i)(?:runtime/context|project-owned.*context|context.*cache)'
        )
        if (@($readmeMarkers | Where-Object { $readme -notmatch $_ }).Count -gt 0) { return $false }
        return $true
    }
    catch {
        # Invalid encoding, unreadable files, or malformed content remain
        # unmanaged and therefore conflict-protected.
        return $false
    }
}

function Get-AITeamLegacyManagedPath {
    # Maps a current `.ai-team/...` managed-file path to its pre-migration,
    # dot-less equivalent so a genuine legacy install can be retired safely.
    # Only files that were literally relocated by the .ai-team consolidation
    # are mapped; seed/mutable state is deliberately excluded by the caller.
    param([Parameter(Mandatory)][string]$RelativePath)
    switch ($RelativePath) {
        '.ai-team/ai-team.ps1' { return 'ai-team.ps1' }
        '.ai-team/setup-ai-team.ps1' { return 'setup-ai-team.ps1' }
        '.ai-team/install-ai-team-command.ps1' { return 'install-ai-team-command.ps1' }
    }
    if ($RelativePath.StartsWith('.ai-team/powershell/', [StringComparison]::Ordinal)) { return $RelativePath.Substring('.ai-team/'.Length) }
    if ($RelativePath.StartsWith('.ai-team/', [StringComparison]::Ordinal)) { return 'ai-team/' + $RelativePath.Substring('.ai-team/'.Length) }
    return $null
}

function New-AITeamDeploymentPlan {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$PackageRoot, [switch]$ApproveHooks, [object]$ReleaseProof)
    $targetRoot = [IO.Path]::GetFullPath($Path)
    $sourceRoot = [IO.Path]::GetFullPath($PackageRoot)
    $validation = Test-AITeamPackageManifest -PackageRoot $sourceRoot -ManifestPath (Join-Path $sourceRoot '.ai-team/package-manifest.json')
    if (-not $validation.healthy) { throw "Verified package contents are unhealthy: $($validation.errors -join '; ')" }
    $paths = Get-AITeamDeploymentPaths $targetRoot
    $baseline = Get-AITeamAuthorizedBaseline $paths
    # A workspace without trusted deployment metadata may still contain a
    # pre-v5/legacy scaffold. Only a validated scaffold is migratable; names
    # alone are not sufficient because they may be user-owned files.
    $legacyMigration = (-not $baseline) -and (Test-AITeamLegacyScaffold -RootPath $targetRoot)
    # Only retire files that were literally relocated by this package's own
    # managed inventory. Seed/mutable state (gate state, runtime context/work,
    # overrides, policies, architecture, runbooks) is excluded on purpose so a
    # legacy project's in-progress state is never deleted by this migration.
    $legacyRetirePaths = [Collections.Generic.List[string]]::new()
    if ($legacyMigration) {
        foreach ($relative in @(Get-AITeamManagedFileInventory -PackageRoot $sourceRoot)) {
            $legacyRelative = Get-AITeamLegacyManagedPath -RelativePath $relative
            if (-not $legacyRelative) { continue }
            if (Test-Path -LiteralPath (Join-Path $targetRoot $legacyRelative) -PathType Leaf) { $legacyRetirePaths.Add($legacyRelative) }
        }
    }
    $entries = [Collections.Generic.List[object]]::new(); $conflicts = [Collections.Generic.List[string]]::new()
    $blocks = @(Get-AITeamFixedManagedTextBlocks); $blockPaths = @($blocks.path)
    $seeds = @($validation.manifest.seed_assets | Where-Object copy_if_absent | ForEach-Object path)
    $hooks = @($validation.manifest.hooks)
    $sourceOnlyFiles = @(Get-AITeamSourceOnlyFiles)
    foreach ($relative in @(Get-AITeamManagedFileInventory -PackageRoot $sourceRoot -IncludeSeedAssets | Where-Object { $blockPaths -notcontains $_ -and $sourceOnlyFiles -notcontains $_ })) {
        $kind = if ($seeds -contains $relative) {'seed'} elseif ($hooks -contains $relative) {'hook'} else {'managed'}
        $entry = New-AITeamPlannedFile -Root $targetRoot -RelativePath $relative -Bytes ([IO.File]::ReadAllBytes((Resolve-AITeamPackagePath $sourceRoot $relative))) -Kind $kind -Baseline $baseline -ApproveHooks:$ApproveHooks -LegacyMigration:$legacyMigration
        if ($entry.conflict) {$conflicts.Add($entry.conflict)} elseif (-not $entry.skip) {$entries.Add($entry)}
    }
    foreach ($block in $blocks) {
        $target = Resolve-AITeamPackagePath $targetRoot $block.path
        Assert-AITeamSafeDeploymentPath $targetRoot $target | Out-Null
        $existing = if (Test-Path -LiteralPath $target -PathType Leaf) {[IO.File]::ReadAllBytes($target)} else {[byte[]]@()}
        if ($block.source_path) {
            $sourcePath = Resolve-AITeamPackagePath -RootPath $sourceRoot -RelativePath $block.source_path
            $sourceText = [Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes($sourcePath))
            $managed = (Get-AITeamStrictManagedBlock -Text $sourceText -BeginMarker $block.begin_marker -EndMarker $block.end_marker -RelativePath $block.source_path).text
        }
        else {
            $managed = "# BEGIN AI-TEAM MANAGED BLOCK`n.ai-team/runtime/context/`n.ai-team/runtime/work/`n.ai-team/runtime/deployments/`n# END AI-TEAM MANAGED BLOCK"
        }
        try {
            $old = Get-AITeamBaselineItem $baseline $block.path
            if ($old -and $existing.Length -gt 0 -and (Get-AITeamManagedBlockHashFromBytes $existing $block) -ne [string]$old.hash) { throw "CONFLICT: User-modified managed block conflicts with deployment: $($block.path)" }
            $bytes = Merge-AITeamManagedBlockBytes -ExistingBytes $existing -ManagedBlock $managed -BeginMarker $block.begin_marker -EndMarker $block.end_marker -RelativePath $block.path
            $entry = New-AITeamPlannedFile $targetRoot $block.path $bytes 'block' $baseline -ApproveHooks:$ApproveHooks -LegacyMigration:$legacyMigration
            if (-not $entry.skip) {$entries.Add($entry)}
        } catch {$conflicts.Add(($_.Exception.Message -replace '^CONFLICT:\s*',''))}
    }
    $manifestRel='.ai-team/package-manifest.json'
    $manifestEntry=New-AITeamPlannedFile $targetRoot $manifestRel ([IO.File]::ReadAllBytes((Join-Path $sourceRoot $manifestRel))) 'manifest' $baseline -ApproveHooks:$ApproveHooks -LegacyMigration:$legacyMigration
    if ($manifestEntry.conflict){$conflicts.Add($manifestEntry.conflict)}elseif(-not $manifestEntry.skip){$entries.Add($manifestEntry)}
    $record=[ordered]@{schema_version=1;installed_version=[string]$validation.manifest.package_version}
    $recordBytes=[Text.UTF8Encoding]::new($false).GetBytes(($record|ConvertTo-Json))
    $recordEntry=New-AITeamPlannedFile $targetRoot '.ai-team/runtime/deployments/install-state.json' $recordBytes 'record' $baseline -ApproveHooks:$ApproveHooks -LegacyMigration:$legacyMigration
    if(-not $recordEntry.skip){$entries.Add($recordEntry)}
    $proof = if ($ReleaseProof -and @($ReleaseProof.PSObject.Properties.Name) -contains 'release' -and @($ReleaseProof.PSObject.Properties.Name) -contains 'attestation' -and $ReleaseProof.release -and $ReleaseProof.attestation) {
        [PSCustomObject]@{ version=[string]$ReleaseProof.version;source_ref=[string]$ReleaseProof.attestation.command.SourceRef;artifact_path=[string]$ReleaseProof.release.artifact_path;bundle_path=[string]$ReleaseProof.release.bundle_path }
    }
    elseif ($ReleaseProof -and @($ReleaseProof.PSObject.Properties.Name) -contains 'artifact_path' -and $ReleaseProof.artifact_path) { $ReleaseProof }
    else {
        # Private test callers get local evidence for immediate rollback only. Restart
        # recovery still subjects these bytes to the production attestation verifier.
        [PSCustomObject]@{ version=[string]$validation.manifest.package_version;source_ref="refs/tags/v$($validation.manifest.package_version)";artifact_path=(Join-Path $sourceRoot '.ai-team/package-manifest.json');bundle_path=(Join-Path $sourceRoot '.ai-team/package-manifest.json') }
    }
    return [PSCustomObject]@{
        path = $targetRoot
        package_root = $sourceRoot
        manifest = $validation.manifest
        baseline = $baseline
        entries = @($entries)
        changed_files = @($entries | ForEach-Object { $_.relative_path })
        conflicts = @($conflicts)
        hook_changes = @($entries | Where-Object { $_.kind -eq 'hook' } | ForEach-Object { $_.relative_path })
        release_proof = $proof
        legacy_retire_paths = @($legacyRetirePaths)
    }
}

function New-AITeamBaselineFromPlan {
    param([object]$Plan)
    $inventory=[Collections.Generic.List[object]]::new()
    $entryMap=@{}; foreach($entry in $Plan.entries){$entryMap[$entry.relative_path]=$entry}
    $blocks=@{}; foreach($block in Get-AITeamFixedManagedTextBlocks){$blocks[$block.path]=$block}
    $blockPaths=@((Get-AITeamFixedManagedTextBlocks).path)
    $sourceOnlyFiles = @(Get-AITeamSourceOnlyFiles)
    foreach($relative in @(Get-AITeamManagedFileInventory -PackageRoot $Plan.package_root -IncludeSeedAssets|Where-Object{$blockPaths-notcontains$_ -and $sourceOnlyFiles-notcontains$_})){
        $kind=if(@($Plan.manifest.seed_assets.path)-contains $relative){'seed'}elseif(@($Plan.manifest.hooks)-contains $relative){'hook'}else{'managed'}
        $target=Join-Path $Plan.path $relative; $hash=if(Test-Path $target -PathType Leaf){Get-AITeamRawHash $target}else{Get-AITeamBytesHash ([IO.File]::ReadAllBytes((Join-Path $Plan.package_root $relative)))}
        $inventory.Add([ordered]@{path=$relative;kind=$kind;hash=$hash})
    }
    foreach($block in Get-AITeamFixedManagedTextBlocks){$target=Join-Path $Plan.path $block.path;$inventory.Add([ordered]@{path=$block.path;kind='block';hash=(Get-AITeamManagedBlockHashFromBytes ([IO.File]::ReadAllBytes($target)) $block)})}
    foreach($special in @(@{path='.ai-team/package-manifest.json';kind='manifest'},@{path='.ai-team/runtime/deployments/install-state.json';kind='record'})){$inventory.Add([ordered]@{path=$special.path;kind=$special.kind;hash=(Get-AITeamRawHash (Join-Path $Plan.path $special.path))})}
    return [ordered]@{schema_version=1;target_path=$Plan.path;package_version=[string]$Plan.manifest.package_version;manifest_hash=(Get-AITeamRawHash (Join-Path $Plan.path '.ai-team/package-manifest.json'));inventory=@($inventory)}
}

function Get-AITeamJournalAuthorizedPaths {
    param([object]$Paths,[object]$VerifiedManifest)
    $authorized = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    if (-not $VerifiedManifest) {
        try { $validation=Test-AITeamPackageManifest -PackageRoot (Get-AITeamModuleRoot);if($validation.healthy){$VerifiedManifest=$validation.manifest} } catch { }
    }
    if ($VerifiedManifest) { foreach ($relative in @(Get-AITeamVerifiedManifestAuthorizedPaths -Manifest $VerifiedManifest -ForRecovery)) { [void]$authorized.Add($relative) } }
    return $authorized
}

function Test-AITeamProtectedGateStatePath {
    param([Parameter(Mandatory)][string]$RelativePath)
    return $RelativePath -in @('.ai-team/runtime/plan-gate-state.json','.ai-team/runtime/delivery-gate-state.json')
}

function Test-AITeamFixedManagedRelativePath {
    param([Parameter(Mandatory)][string]$RelativePath)
    if ([IO.Path]::IsPathRooted($RelativePath) -or $RelativePath.Contains('\') -or $RelativePath -match '(^|/)\.\.(/|$)') { return $false }
    if ($RelativePath -in @('.ai-team/runtime/plan-gate-state.json','.ai-team/runtime/delivery-gate-state.json')) { return $true }
    foreach ($prefix in @('.ai-team/architecture/','.ai-team/runbooks/','.ai-team/runtime/context/','.ai-team/runtime/work/','.ai-team/runtime/deployments/','.ai-team/runtime/overrides/','.ai-team/runtime/policies/','.ai-team/runtime/templates/','.vscode/')) {
        if ($RelativePath.StartsWith($prefix,[StringComparison]::Ordinal)) { return $RelativePath -eq '.ai-team/runtime/deployments/install-state.json' }
    }
    if ($RelativePath -in @('AGENTS.md','.github/copilot-instructions.md','.gitignore','.ai-team/ai-team.ps1','.ai-team/setup-ai-team.ps1','.ai-team/install-ai-team-command.ps1')) { return $true }
    return $null -ne (@('.ai-team/','.github/agents/','.github/hooks/','.github/skills/') | Where-Object { $RelativePath.StartsWith($_,[StringComparison]::Ordinal) } | Select-Object -First 1)
}

function Get-AITeamAuthorizedPathsHash {
    param([Parameter(Mandatory)][string[]]$Paths)
    $canonical = @($Paths | Sort-Object -Unique) -join "`n"
    return Get-AITeamBytesHash -Bytes ([Text.UTF8Encoding]::new($false).GetBytes($canonical))
}

function Get-AITeamVerifiedManifestAuthorizedPaths {
    param([Parameter(Mandatory)][object]$Manifest,[switch]$ForRecovery)
    $paths = @(
        @($Manifest.hashes.files.PSObject.Properties | ForEach-Object Name)
        @((Get-AITeamFixedManagedTextBlocks).path)
        '.ai-team/package-manifest.json'
        '.ai-team/runtime/deployments/install-state.json'
    ) | Sort-Object -Unique
    if ($ForRecovery) { $paths = @($paths | Where-Object { -not (Test-AITeamProtectedGateStatePath -RelativePath $_) }) }
    foreach ($relative in $paths) {
        if (-not (Test-AITeamFixedManagedRelativePath -RelativePath $relative)) { throw "CONFLICT: Verified package contains a protected or unauthorized deployment path: $relative" }
    }
    return @($paths)
}

function Get-AITeamPlanAuthorizedPaths {
    param([Parameter(Mandatory)][object]$Plan)
    $paths = @(Get-AITeamVerifiedManifestAuthorizedPaths -Manifest $Plan.manifest -ForRecovery)
    foreach ($relative in $paths) { [void](Resolve-AITeamPackagePath -RootPath $Plan.path -RelativePath $relative) }
    return $paths
}

function Get-AITeamTransactionProofPaths {
    param([Parameter(Mandatory)][object]$Paths,[Parameter(Mandatory)][string]$TransactionId)
    if ($TransactionId -notmatch '^[a-f0-9]{32}$') { throw 'CONFLICT: Deployment proof transaction identity is invalid.' }
    return [PSCustomObject]@{
        artifact_path = Join-Path $Paths.metadata_root "transaction-$TransactionId.release.zip"
        bundle_path = Join-Path $Paths.metadata_root "transaction-$TransactionId.intoto.jsonl"
        manifest_path = Join-Path $Paths.metadata_root "transaction-$TransactionId.package-manifest.json"
    }
}

function Write-AITeamAtomicBytes {
    param([Parameter(Mandatory)][object]$Paths,[Parameter(Mandatory)][string]$Path,[Parameter(Mandatory)][byte[]]$Bytes)
    Assert-AITeamSafeMetadataLeaf -Paths $Paths -Path $Path -MayBeAbsent
    $temp=Join-Path $Paths.metadata_root ".$([IO.Path]::GetFileName($Path)).$([Guid]::NewGuid().ToString('N')).tmp"
    $stream=[IO.File]::Open($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try{$stream.Write($Bytes);$stream.Flush($true)}finally{$stream.Dispose()}
    if(-not [OperatingSystem]::IsWindows()){[IO.File]::SetUnixFileMode($temp,[IO.UnixFileMode]'UserRead, UserWrite')}
    Assert-AITeamSafeMetadataLeaf -Paths $Paths -Path $temp
    [IO.File]::Move($temp,$Path,$true)
    Assert-AITeamSafeMetadataLeaf -Paths $Paths -Path $Path
}

function Copy-AITeamTransactionProof {
    param([Parameter(Mandatory)][object]$Paths,[Parameter(Mandatory)][object]$Plan,[Parameter(Mandatory)][string]$TransactionId)
    $proofPaths=Get-AITeamTransactionProofPaths -Paths $Paths -TransactionId $TransactionId
    foreach($source in @($Plan.release_proof.artifact_path,$Plan.release_proof.bundle_path,(Join-Path $Plan.package_root '.ai-team/package-manifest.json'))){if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw 'CONFLICT: Verified release recovery proof is incomplete.'}}
    Write-AITeamAtomicBytes -Paths $Paths -Path $proofPaths.artifact_path -Bytes ([IO.File]::ReadAllBytes($Plan.release_proof.artifact_path))
    Write-AITeamAtomicBytes -Paths $Paths -Path $proofPaths.bundle_path -Bytes ([IO.File]::ReadAllBytes($Plan.release_proof.bundle_path))
    Write-AITeamAtomicBytes -Paths $Paths -Path $proofPaths.manifest_path -Bytes ([IO.File]::ReadAllBytes((Join-Path $Plan.package_root '.ai-team/package-manifest.json')))
    return [PSCustomObject]@{
        paths=$proofPaths;version=[string]$Plan.release_proof.version;source_ref=[string]$Plan.release_proof.source_ref
        artifact_hash=Get-AITeamRawHash $proofPaths.artifact_path;bundle_hash=Get-AITeamRawHash $proofPaths.bundle_path;manifest_hash=Get-AITeamRawHash $proofPaths.manifest_path
    }
}

function Remove-AITeamTransactionProofSafely {
    param([Parameter(Mandatory)][object]$Paths,[Parameter(Mandatory)][string]$TransactionId)
    $proofPaths=Get-AITeamTransactionProofPaths -Paths $Paths -TransactionId $TransactionId
    foreach($path in @($proofPaths.artifact_path,$proofPaths.bundle_path,$proofPaths.manifest_path)){Remove-AITeamMetadataLeafSafely -Paths $Paths -Path $path}
}

function Get-AITeamInterruptedTransactionArtifacts {
    param([Parameter(Mandatory)][object]$Paths,[Parameter(Mandatory)][object]$Lock)
    $lockProperties=@($Lock.PSObject.Properties.Name)
    $transactionId=if($lockProperties -contains 'transaction_id'){[string]$Lock.transaction_id}else{''}
    $authorizationPath=if($lockProperties -contains 'authorization_path'){[string]$Lock.authorization_path}else{''}
    $authorizationHash=if($lockProperties -contains 'authorization_hash'){[string]$Lock.authorization_hash}else{''}
    if (-not $transactionId -and -not $authorizationPath -and -not $authorizationHash) { return $null }
    if ($Lock.schema_version -ne 3) { throw 'CONFLICT: Stale deployment lock schema is invalid.' }
    if ($transactionId -notmatch '^[a-f0-9]{32}$' -or -not $authorizationPath -or $authorizationHash -notmatch '^[A-F0-9]{64}$') { throw 'CONFLICT: Interrupted deployment transaction identity is invalid.' }
    $expectedAuthorizationPath=Join-Path $Paths.metadata_root "transaction-$transactionId.authorization.json"
    try { $authorizationIdentity=[IO.Path]::GetFullPath($authorizationPath) }
    catch { throw 'CONFLICT: Interrupted deployment authorization path is invalid.' }
    if (-not [string]::Equals($authorizationIdentity,[IO.Path]::GetFullPath($expectedAuthorizationPath),(Get-AITeamPathComparison))) { throw 'CONFLICT: Interrupted deployment authorization path is invalid.' }
    Assert-AITeamSafeMetadataLeaf -Paths $Paths -Path $expectedAuthorizationPath
    if ((Get-AITeamRawHash $expectedAuthorizationPath) -ne $authorizationHash) { throw 'CONFLICT: Interrupted deployment authorization hash differs.' }
    try { $authorization=Get-Content -LiteralPath $expectedAuthorizationPath -Raw -ErrorAction Stop|ConvertFrom-Json -Depth 64 -ErrorAction Stop }
    catch { throw 'CONFLICT: Interrupted deployment authorization is malformed.' }
    if ($authorization.schema_version -ne 3 -or [string]$authorization.transaction_id -ne $transactionId -or -not [string]::Equals([IO.Path]::GetFullPath([string]$authorization.target_path),$Paths.target,(Get-AITeamPathComparison))) { throw 'CONFLICT: Interrupted deployment authorization identity is invalid.' }
    if ([string]$authorization.release_version -notmatch '^\d+\.\d+\.\d+$' -or [string]$authorization.source_ref -ne "refs/tags/v$($authorization.release_version)") { throw 'CONFLICT: Interrupted deployment release identity is invalid.' }

    $proofPaths=Get-AITeamTransactionProofPaths -Paths $Paths -TransactionId $transactionId
    foreach($name in @('artifact_path','bundle_path','manifest_path')) {
        if (-not [string]::Equals([IO.Path]::GetFullPath([string]$authorization.$name),[IO.Path]::GetFullPath([string]$proofPaths.$name),(Get-AITeamPathComparison))) { throw 'CONFLICT: Interrupted deployment proof path is invalid.' }
        Assert-AITeamSafeMetadataLeaf -Paths $Paths -Path $proofPaths.$name
    }
    foreach($binding in @(@('artifact_path','artifact_hash'),@('bundle_path','bundle_hash'),@('manifest_path','manifest_hash'))) {
        $digest=[string]$authorization.($binding[1])
        if ($digest -notmatch '^[A-F0-9]{64}$' -or (Get-AITeamRawHash $proofPaths.($binding[0])) -ne $digest) { throw 'CONFLICT: Interrupted deployment proof digest differs.' }
    }
    $authorizedPaths=@($authorization.authorized_paths)
    if ($authorizedPaths.Count -eq 0 -or @($authorizedPaths|Sort-Object -Unique).Count -ne $authorizedPaths.Count -or [string]$authorization.authorized_paths_hash -ne (Get-AITeamAuthorizedPathsHash -Paths $authorizedPaths)) { throw 'CONFLICT: Interrupted deployment inventory is invalid.' }
    foreach($relative in $authorizedPaths) {
        if ((Test-AITeamProtectedGateStatePath -RelativePath ([string]$relative)) -or -not (Test-AITeamFixedManagedRelativePath -RelativePath ([string]$relative))) { throw 'CONFLICT: Interrupted deployment inventory contains a protected path.' }
        [void](Resolve-AITeamPackagePath -RootPath $Paths.target -RelativePath ([string]$relative))
    }
    return [PSCustomObject]@{transaction_id=$transactionId;authorization_path=$expectedAuthorizationPath;proof_paths=$proofPaths}
}

function Remove-AITeamInterruptedTransactionArtifactsSafely {
    param([Parameter(Mandatory)][object]$Paths,[Parameter(Mandatory)][object]$Artifacts)
    Assert-AITeamMetadataMutationRoot -Paths $Paths
    foreach($path in @($Artifacts.proof_paths.artifact_path,$Artifacts.proof_paths.bundle_path,$Artifacts.proof_paths.manifest_path,$Artifacts.authorization_path)) {
        Remove-AITeamMetadataLeafSafely -Paths $Paths -Path $path
    }
}

function Remove-AITeamOldTransactionArtifacts {
    param([Parameter(Mandatory)][object]$Paths)
    Assert-AITeamMetadataMutationRoot -Paths $Paths
    $groups=@{}
    foreach($item in @(Get-ChildItem -LiteralPath $Paths.metadata_root -File -Force -ErrorAction Stop)) {
        if ($item.Name -notmatch '^transaction-([a-f0-9]{32})\.(?:authorization\.json|release\.zip|intoto\.jsonl|package-manifest\.json)$') { continue }
        $transactionId=$Matches[1]
        if (-not $groups.ContainsKey($transactionId)) { $groups[$transactionId]=[Collections.Generic.List[object]]::new() }
        $groups[$transactionId].Add($item)
    }
    $transactions=@($groups.GetEnumerator()|ForEach-Object {
        [PSCustomObject]@{transaction_id=$_.Key;last_write_utc=($_.Value|Measure-Object -Property LastWriteTimeUtc -Maximum).Maximum;files=@($_.Value)}
    }|Sort-Object last_write_utc -Descending)
    foreach($transaction in @($transactions|Select-Object -Skip $script:DeploymentMetadataRetention)) {
        foreach($item in $transaction.files) { Remove-AITeamMetadataLeafSafely -Paths $Paths -Path $item.FullName }
    }
}

function Test-AITeamRecoveryReleaseProof {
    param([Parameter(Mandatory)][string]$ArtifactPath,[Parameter(Mandatory)][string]$BundlePath,[Parameter(Mandatory)][string]$ManifestPath,[Parameter(Mandatory)][string]$Version,[Parameter(Mandatory)][string]$SourceRef,[Parameter(Mandatory)][string]$ArtifactHash,[Parameter(Mandatory)][string]$BundleHash,[Parameter(Mandatory)][string]$ManifestHash)
    if ($Version -notmatch '^\d+\.\d+\.\d+$' -or $SourceRef -ne "refs/tags/v$Version" -or (Get-AITeamRawHash $ArtifactPath) -ne $ArtifactHash -or (Get-AITeamRawHash $BundlePath) -ne $BundleHash -or (Get-AITeamRawHash $ManifestPath) -ne $ManifestHash) { throw 'CONFLICT: Restart recovery proof identity or digest differs.' }
    $expanded=Join-Path ([IO.Path]::GetTempPath()) "ai-team-recovery-proof-$([Guid]::NewGuid().ToString('N'))"
    try {
        $attestation=Test-AITeamReleaseAttestation -ArtifactPath $ArtifactPath -ReleaseTag $Version -BundlePath $BundlePath
        if(-not$attestation.verified-or-not$attestation.command-or$attestation.command.SourceRef-ne$SourceRef){throw 'CONFLICT: Restart recovery release attestation is invalid.'}
        Expand-Archive -LiteralPath $ArtifactPath -DestinationPath $expanded -ErrorAction Stop
        $validation=Assert-AITeamReleaseIdentity -PackageRoot $expanded -RequestedVersion $Version -ResolvedVersion $Version -Attestation $attestation
        if((Get-AITeamRawHash (Join-Path $expanded '.ai-team/package-manifest.json'))-ne$ManifestHash){throw 'CONFLICT: Restart recovery manifest digest differs from the attested artifact.'}
        return [PSCustomObject]@{manifest=$validation.manifest;authorized_paths=@(Get-AITeamVerifiedManifestAuthorizedPaths -Manifest $validation.manifest -ForRecovery)}
    }
    finally {
        if(Test-Path -LiteralPath $expanded -PathType Container){$item=Get-Item -LiteralPath $expanded -Force;if(($item.Attributes-band[IO.FileAttributes]::ReparsePoint)-eq0-and$item.Name-match'^ai-team-recovery-proof-[a-f0-9]{32}$'){Remove-Item -LiteralPath $expanded -Recurse -Force -ErrorAction SilentlyContinue}}
    }
}

function Test-AITeamJournalAuthorization {
    param([object]$Paths,[object]$Lock,[object]$Journal,[string[]]$VerifiedAuthorizedPaths)
    if ($Journal.schema_version -ne 4 -or $Journal.transaction_id -notmatch '^[a-f0-9]{32}$' -or $Journal.state -ne 'applying' -or $Journal.authorized_paths_hash -notmatch '^[A-F0-9]{64}$') { throw 'CONFLICT: Stale deployment journal schema is invalid.' }
    if (-not [string]::Equals([IO.Path]::GetFullPath([string]$Journal.target_path), $Paths.target, (Get-AITeamPathComparison))) { throw 'CONFLICT: Stale deployment journal target is invalid.' }
    $expectedBackup = Join-Path $Paths.backup_root ([string]$Journal.transaction_id)
    if (-not [string]::Equals([IO.Path]::GetFullPath([string]$Journal.backup_path), $expectedBackup, (Get-AITeamPathComparison))) { throw 'CONFLICT: Stale deployment journal backup identity is invalid.' }
    $authPath = Join-Path $Paths.metadata_root "transaction-$($Journal.transaction_id).authorization.json"
    if ($Lock.schema_version -ne 3 -or $Lock.transaction_id -ne $Journal.transaction_id -or -not [string]::Equals([IO.Path]::GetFullPath([string]$Lock.authorization_path), $authPath, (Get-AITeamPathComparison)) -or $Lock.authorization_hash -notmatch '^[A-F0-9]{64}$') { throw 'CONFLICT: Stale deployment journal is not authenticated.' }
    Assert-AITeamSafeMetadataLeaf $Paths $authPath
    if ((Get-AITeamRawHash $authPath) -ne [string]$Lock.authorization_hash) { throw 'CONFLICT: Stale deployment authorization hash differs.' }
    try { $auth = Get-Content $authPath -Raw | ConvertFrom-Json -Depth 64 -ErrorAction Stop }
    catch { throw 'CONFLICT: Stale deployment authorization is malformed.' }
    if ($auth.schema_version -ne 3 -or $auth.transaction_id -ne $Journal.transaction_id -or -not [string]::Equals([IO.Path]::GetFullPath([string]$auth.target_path), $Paths.target, (Get-AITeamPathComparison))) { throw 'CONFLICT: Stale deployment authorization identity is invalid.' }
    if (@($auth.entries).Count -ne @($Journal.entries).Count) { throw 'CONFLICT: Stale deployment authorization entry count differs.' }

    $transactionPaths = @($auth.authorized_paths)
    if ($transactionPaths.Count -eq 0 -or @($transactionPaths | Sort-Object -Unique).Count -ne $transactionPaths.Count) { throw 'CONFLICT: Stale deployment transaction inventory is invalid.' }
    $inventoryHash = Get-AITeamAuthorizedPathsHash -Paths $transactionPaths
    if ($auth.authorized_paths_hash -ne $inventoryHash -or $Journal.authorized_paths_hash -ne $inventoryHash) { throw 'CONFLICT: Stale deployment transaction inventory hash differs.' }
    $proofPaths=Get-AITeamTransactionProofPaths -Paths $Paths -TransactionId ([string]$Journal.transaction_id)
    foreach($name in @('artifact_path','bundle_path','manifest_path')){
        if(-not[string]::Equals([IO.Path]::GetFullPath([string]$auth.$name),[IO.Path]::GetFullPath([string]$proofPaths.$name),(Get-AITeamPathComparison))){throw 'CONFLICT: Restart recovery proof path is invalid.'}
        Assert-AITeamSafeMetadataLeaf -Paths $Paths -Path $proofPaths.$name
    }
    foreach($name in @('artifact_hash','bundle_hash','manifest_hash')){
        if([string]$auth.$name-notmatch'^[A-F0-9]{64}$'-or[string]$Journal.$name-ne[string]$auth.$name){throw 'CONFLICT: Restart recovery proof digest binding is invalid.'}
    }
    if([string]$auth.release_version-notmatch'^\d+\.\d+\.\d+$'-or[string]$auth.source_ref-ne"refs/tags/v$($auth.release_version)"-or[string]$Journal.release_version-ne[string]$auth.release_version-or[string]$Journal.source_ref-ne[string]$auth.source_ref){throw 'CONFLICT: Restart recovery release identity is invalid.'}
    $verifiedPaths = if ($PSBoundParameters.ContainsKey('VerifiedAuthorizedPaths')) { @($VerifiedAuthorizedPaths | Sort-Object -Unique) }
    else {
        $verified=Test-AITeamRecoveryReleaseProof -ArtifactPath $proofPaths.artifact_path -BundlePath $proofPaths.bundle_path -ManifestPath $proofPaths.manifest_path -Version ([string]$auth.release_version) -SourceRef ([string]$auth.source_ref) -ArtifactHash ([string]$auth.artifact_hash) -BundleHash ([string]$auth.bundle_hash) -ManifestHash ([string]$auth.manifest_hash)
        @(Get-AITeamVerifiedManifestAuthorizedPaths -Manifest $verified.manifest -ForRecovery)
    }
    if (Compare-Object -ReferenceObject @($verifiedPaths | Sort-Object) -DifferenceObject @($transactionPaths | Sort-Object)) { throw 'CONFLICT: Stale deployment inventory is absent from the independently verified release manifest.' }
    $allowedPaths=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach($relative in $verifiedPaths){if(-not(Test-AITeamFixedManagedRelativePath -RelativePath ([string]$relative))){throw 'CONFLICT: Independently verified recovery inventory contains a protected path.'};[void](Resolve-AITeamPackagePath -RootPath $Paths.target -RelativePath ([string]$relative));[void]$allowedPaths.Add([string]$relative)}
    $authEntries = @{}
    foreach ($entry in @($auth.entries)) {
        $relative = [string]$entry.relative_path
        if (-not $relative -or $authEntries.ContainsKey($relative) -or -not $allowedPaths.Contains($relative) -or $transactionPaths -notcontains $relative -or $entry.prior_hash -and $entry.prior_hash -notmatch '^[A-F0-9]{64}$' -or $entry.intended_hash -notmatch '^[A-F0-9]{64}$') { throw 'CONFLICT: Stale deployment authorization entries are invalid.' }
        [void](Resolve-AITeamPackagePath -RootPath $Paths.target -RelativePath $relative)
        $authEntries[$relative] = $entry
    }
    $seenPaths = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $seenIndexes = [Collections.Generic.HashSet[int]]::new()
    foreach ($entry in @($Journal.entries)) {
        $relative = [string]$entry.relative_path
        $index = [int]$entry.operation_index
        if (-not $seenPaths.Add($relative) -or -not $seenIndexes.Add($index) -or $index -lt 0 -or $index -ge @($Journal.entries).Count -or $entry.state -notin @('pending','intent','applied') -or $entry.prior_hash -and $entry.prior_hash -notmatch '^[A-F0-9]{64}$' -or $entry.intended_hash -notmatch '^[A-F0-9]{64}$') { throw 'CONFLICT: Stale deployment journal entries are invalid.' }
        $authorized = $authEntries[$relative]
        if ($null -eq $authorized -or [bool]$authorized.existed -ne [bool]$entry.existed -or $authorized.prior_hash -ne $entry.prior_hash -or $authorized.intended_hash -ne $entry.intended_hash) { throw 'CONFLICT: Stale deployment journal entry is unauthorized.' }
    }
    return $auth
}

function Restore-AITeamDeploymentJournal {
    param([object]$Paths,[object]$Lock,[object]$Journal,[string[]]$VerifiedAuthorizedPaths)
    if($PSBoundParameters.ContainsKey('VerifiedAuthorizedPaths')){[void](Test-AITeamJournalAuthorization -Paths $Paths -Lock $Lock -Journal $Journal -VerifiedAuthorizedPaths $VerifiedAuthorizedPaths)}else{[void](Test-AITeamJournalAuthorization -Paths $Paths -Lock $Lock -Journal $Journal)}
    foreach($entry in @($Journal.entries)|Where-Object state -in @('intent','applied')|Sort-Object operation_index -Descending){
        $target=Resolve-AITeamPackagePath $Paths.target ([string]$entry.relative_path);Assert-AITeamSafeDeploymentPath $Paths.target $target|Out-Null
        if((Get-AITeamRawHash $target)-ne[string]$entry.intended_hash){continue}
        if($entry.existed){
            $backup=Join-Path ([string]$Journal.backup_path) ([string]$entry.relative_path)
            if(-not(Test-AITeamContainedPath $Paths.backup_root $backup)-or(Get-AITeamRawHash $backup)-ne[string]$entry.prior_hash){throw 'CONFLICT: Stale deployment backup validation failed.'}
            $restore="$target.$([Guid]::NewGuid().ToString('N')).restore";Copy-Item $backup $restore -Force
            if((Get-AITeamRawHash $target)-eq[string]$entry.intended_hash){[IO.File]::Move($restore,$target,$true)}else{Remove-Item $restore -Force}
        }elseif((Get-AITeamRawHash $target)-eq[string]$entry.intended_hash){Remove-Item $target -Force}
    }
    $targetRoot=(Get-Item -LiteralPath $Paths.target).FullName.TrimEnd('\','/')
    foreach($entry in @($Journal.entries)|Where-Object{-not$_.existed}|Sort-Object{(([string]$_.relative_path) -replace '\\','/').Split('/').Count} -Descending){
        $dir=Split-Path -Parent (Resolve-AITeamPackagePath $Paths.target ([string]$entry.relative_path))
        while($dir-and($dir.TrimEnd('\','/')-ne$targetRoot)-and(Test-AITeamContainedPath $Paths.target $dir)-and(Test-Path -LiteralPath $dir -PathType Container)){
            if(@(Get-ChildItem -LiteralPath $dir -Force).Count-gt0){break}
            Remove-Item -LiteralPath $dir -Force
            $dir=Split-Path -Parent $dir
        }
    }
}

function Enter-AITeamDeploymentLock {
    param([object]$Paths)
    if(Test-Path $Paths.metadata_root){if(-not(Test-AITeamMetadataSecurity $Paths.metadata_root)){throw 'CONFLICT: Deployment metadata root is unsafe.'}}
    else{Initialize-AITeamSecureDirectory $Paths.metadata_root}
    if(-not(Test-Path $Paths.backup_root)){Initialize-AITeamSecureDirectory $Paths.backup_root}elseif(-not(Test-AITeamMetadataSecurity $Paths.backup_root)){throw 'CONFLICT: Deployment backup root is unsafe.'}
    if(Test-Path $Paths.lock_path){
        Assert-AITeamSafeMetadataLeaf $Paths $Paths.lock_path
        try{$lock=Get-Content $Paths.lock_path -Raw|ConvertFrom-Json -Depth 64}catch{throw 'CONFLICT: Stale deployment lock is malformed.'}
        if((Test-AITeamProcessAlive ([int]$lock.process_id))-and-not$lock.simulated_crash){throw 'CONFLICT: Another AI Team deployment is active.'}
        if(Test-Path $Paths.journal_path){
            Assert-AITeamSafeMetadataLeaf $Paths $Paths.journal_path
            try{$journal=Get-Content $Paths.journal_path -Raw|ConvertFrom-Json -Depth 64}catch{throw 'CONFLICT: Stale deployment journal is malformed.'}
            Restore-AITeamDeploymentJournal $Paths $lock $journal
            Remove-AITeamMetadataLeafSafely -Paths $Paths -Path $Paths.journal_path
            if($lock.authorization_path-and(Test-Path $lock.authorization_path)){Remove-AITeamMetadataLeafSafely -Paths $Paths -Path $lock.authorization_path}
            Remove-AITeamTransactionProofSafely -Paths $Paths -TransactionId ([string]$journal.transaction_id)
        }
        else {
            $interruptedArtifacts=Get-AITeamInterruptedTransactionArtifacts -Paths $Paths -Lock $lock
            if($interruptedArtifacts){Remove-AITeamInterruptedTransactionArtifactsSafely -Paths $Paths -Artifacts $interruptedArtifacts}
        }
        Remove-AITeamMetadataLeafSafely -Paths $Paths -Path $Paths.lock_path
    }
    Remove-AITeamOldTransactionArtifacts -Paths $Paths
    $lock=[ordered]@{schema_version=3;process_id=$PID;started_at_utc=[DateTime]::UtcNow.ToString('o');transaction_id=$null;authorization_path=$null;authorization_hash=$null;simulated_crash=$false}
    $bytes=[Text.UTF8Encoding]::new($false).GetBytes(($lock|ConvertTo-Json -Compress))
    $stream=[IO.File]::Open($Paths.lock_path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None);try{$stream.Write($bytes);$stream.Flush($true)}finally{$stream.Dispose()}
    if(-not [OperatingSystem]::IsWindows()){[IO.File]::SetUnixFileMode($Paths.lock_path,[IO.UnixFileMode]'UserRead, UserWrite')}
    Assert-AITeamSafeMetadataLeaf $Paths $Paths.lock_path
    return $lock
}

function Remove-AITeamOldDeploymentBackups {
    param([object]$Paths)
    Assert-AITeamMetadataMutationRoot -Paths $Paths
    if(-not(Test-Path $Paths.backup_root)){return}
    if(-not(Test-AITeamMetadataSecurity $Paths.backup_root)){throw 'CONFLICT: Deployment backup root is unsafe for retention.'}
    foreach($item in @(Get-ChildItem $Paths.backup_root -Directory -Force|Sort-Object LastWriteTimeUtc -Descending|Select-Object -Skip $script:DeploymentMetadataRetention)){
        Remove-AITeamMetadataTreeSafely -Paths $Paths -Path $item.FullName
    }
}

function Invoke-AITeamDeploymentPlan {
    param([object]$Plan,[switch]$ApproveHooks,[string]$FailurePoint,[scriptblock]$BeforeCommit)
    if(@($Plan.conflicts).Count){throw "CONFLICT: $($Plan.conflicts -join '; ')"}
    $paths=Get-AITeamDeploymentPaths $Plan.path;$lock=$null;$journal=$null;$simulatedCrash=$false;$lockAcquired=$false;$id=$null
    try{
        $lock=Enter-AITeamDeploymentLock $paths
        $lockAcquired=$true
        $fresh=New-AITeamDeploymentPlan $Plan.path $Plan.package_root -ApproveHooks:$ApproveHooks -ReleaseProof $Plan.release_proof
        if(@($fresh.conflicts).Count){throw "CONFLICT: $($fresh.conflicts -join '; ')"};$Plan=$fresh
        if(@($Plan.entries).Count-eq0){return [PSCustomObject]@{version=[string]$Plan.manifest.package_version;changed_files=@();backup_path=$null}}
        Initialize-AITeamSecureDirectory $paths.staging_path
        foreach($entry in $Plan.entries){$stage=Resolve-AITeamPackagePath $paths.staging_path $entry.relative_path;New-Item -ItemType Directory (Split-Path -Parent $stage)-Force|Out-Null;[IO.File]::WriteAllBytes($stage,$entry.bytes);$entry|Add-Member staged_path $stage}
        $id=[Guid]::NewGuid().ToString('N');$backup=Join-Path $paths.backup_root $id;Initialize-AITeamSecureDirectory $backup
        foreach($entry in $Plan.entries|Where-Object existed){$dest=Join-Path $backup $entry.relative_path;New-Item -ItemType Directory (Split-Path -Parent $dest)-Force|Out-Null;Copy-Item $entry.target_path $dest;if(-not [OperatingSystem]::IsWindows()){[IO.File]::SetUnixFileMode($dest,[IO.UnixFileMode]'UserRead, UserWrite')};if((Get-AITeamRawHash $dest)-ne$entry.prior_hash){throw 'Backup verification failed.'};$entry|Add-Member backup_hash $entry.prior_hash}
        $releaseProof=Copy-AITeamTransactionProof -Paths $paths -Plan $Plan -TransactionId $id
        $authPath=Join-Path $paths.metadata_root "transaction-$id.authorization.json"
        $authorizedPaths=Get-AITeamPlanAuthorizedPaths -Plan $Plan
        $authorizedPathsHash=Get-AITeamAuthorizedPathsHash -Paths $authorizedPaths
        $recoveryEntries=@($Plan.entries|Where-Object{-not(Test-AITeamProtectedGateStatePath -RelativePath $_.relative_path)})
        $auth=[ordered]@{schema_version=3;transaction_id=$id;target_path=$Plan.path;release_version=$releaseProof.version;source_ref=$releaseProof.source_ref;artifact_path=$releaseProof.paths.artifact_path;bundle_path=$releaseProof.paths.bundle_path;manifest_path=$releaseProof.paths.manifest_path;artifact_hash=$releaseProof.artifact_hash;bundle_hash=$releaseProof.bundle_hash;manifest_hash=$releaseProof.manifest_hash;authorized_paths=@($authorizedPaths);authorized_paths_hash=$authorizedPathsHash;entries=@($recoveryEntries|Select-Object relative_path,existed,prior_hash,intended_hash)}
        Write-AITeamAtomicJson $paths $authPath $auth
        $lock.transaction_id=$id;$lock.authorization_path=$authPath;$lock.authorization_hash=Get-AITeamRawHash $authPath;Write-AITeamAtomicJson $paths $paths.lock_path $lock
        $index=0;$journalEntries=@();$journalEntriesByPath=@{};foreach($entry in $recoveryEntries){$journalEntry=[PSCustomObject][ordered]@{relative_path=$entry.relative_path;existed=$entry.existed;prior_hash=$entry.prior_hash;intended_hash=$entry.intended_hash;backup_hash=if($entry.existed){$entry.prior_hash}else{$null};state='pending';operation_index=$index};$journalEntries+=$journalEntry;$journalEntriesByPath[$entry.relative_path]=$journalEntry;$index++}
        $journal=[ordered]@{schema_version=4;transaction_id=$id;target_path=$Plan.path;state='applying';backup_path=$backup;release_version=$releaseProof.version;source_ref=$releaseProof.source_ref;artifact_hash=$releaseProof.artifact_hash;bundle_hash=$releaseProof.bundle_hash;manifest_hash=$releaseProof.manifest_hash;authorized_paths_hash=$authorizedPathsHash;entries=$journalEntries};Write-AITeamAtomicJson $paths $paths.journal_path $journal
        for($i=0;$i-lt$Plan.entries.Count;$i++){
            $entry=$Plan.entries[$i];$journalEntry=$journalEntriesByPath[$entry.relative_path];if($journalEntry){$journalEntry.state='intent';Write-AITeamAtomicJson $paths $paths.journal_path $journal}
            if($FailurePoint-eq"after-intent:$i"){throw "Injected deployment failure at $FailurePoint"}
            if($BeforeCommit){&$BeforeCommit $entry}
            Assert-AITeamSafeDeploymentPath $Plan.path $entry.target_path|Out-Null;Assert-AITeamSafeDeploymentPath $paths.staging_path $entry.staged_path|Out-Null
            if((Get-AITeamRawHash $entry.target_path)-ne$entry.prior_hash){throw "CONFLICT: Deployment destination changed before rename: $($entry.relative_path)"}
            New-Item -ItemType Directory (Split-Path -Parent $entry.target_path)-Force|Out-Null;Assert-AITeamSafeDeploymentPath $Plan.path $entry.target_path|Out-Null
            [IO.File]::Move($entry.staged_path,$entry.target_path,$true)
            if($FailurePoint-eq"after-rename:$i"){$lock.simulated_crash=$true;Write-AITeamAtomicJson $paths $paths.lock_path $lock;$simulatedCrash=$true;throw "Injected deployment crash at $FailurePoint"}
            if($journalEntry){$journalEntry.state='applied';Write-AITeamAtomicJson $paths $paths.journal_path $journal}
        }
        Write-AITeamAtomicJson $paths $paths.baseline_path (New-AITeamBaselineFromPlan $Plan)
        Remove-AITeamMetadataLeafSafely -Paths $paths -Path $paths.journal_path
        Remove-AITeamMetadataLeafSafely -Paths $paths -Path $authPath
        # Legacy retirement happens after the atomic transaction is durable and
        # is best-effort: a retirement failure must never roll back an already
        # successful migration, so failures are reported as warnings only.
        $retiredLegacyPaths = [Collections.Generic.List[string]]::new()
        $retirementWarnings = [Collections.Generic.List[string]]::new()
        foreach ($legacyRelative in @($Plan.legacy_retire_paths)) {
            try {
                $legacyTarget = Resolve-AITeamPackagePath -RootPath $Plan.path -RelativePath $legacyRelative
                Assert-AITeamSafeDeploymentPath -RootPath $Plan.path -Path $legacyTarget | Out-Null
                if (-not (Test-Path -LiteralPath $legacyTarget -PathType Leaf)) { continue }
                Remove-Item -LiteralPath $legacyTarget -Force -ErrorAction Stop
                $retiredLegacyPaths.Add($legacyRelative)
            }
            catch { $retirementWarnings.Add("Unable to retire legacy path '$legacyRelative': $($_.Exception.Message)") }
        }
        if ($retiredLegacyPaths.Count -gt 0) {
            $legacyTargetRoot = (Get-Item -LiteralPath $Plan.path).FullName.TrimEnd('\', '/')
            foreach ($legacyRelative in $retiredLegacyPaths | Sort-Object { ($_ -replace '\\', '/').Split('/').Count } -Descending) {
                $dir = Split-Path -Parent (Resolve-AITeamPackagePath -RootPath $Plan.path -RelativePath $legacyRelative)
                while ($dir -and ($dir.TrimEnd('\', '/') -ne $legacyTargetRoot) -and (Test-AITeamContainedPath -RootPath $Plan.path -CandidatePath $dir) -and (Test-Path -LiteralPath $dir -PathType Container)) {
                    if (@(Get-ChildItem -LiteralPath $dir -Force).Count -gt 0) { break }
                    try { Remove-Item -LiteralPath $dir -Force } catch { break }
                    $dir = Split-Path -Parent $dir
                }
            }
        }
        return [PSCustomObject]@{version=[string]$Plan.manifest.package_version;changed_files=@($Plan.changed_files);backup_path=$backup;retired_legacy_paths=@($retiredLegacyPaths);warnings=@($retirementWarnings)}
    }catch{
        if(-not$simulatedCrash-and$journal){try{Restore-AITeamDeploymentJournal -Paths $paths -Lock $lock -Journal ([PSCustomObject]$journal) -VerifiedAuthorizedPaths $authorizedPaths;Remove-AITeamMetadataLeafSafely -Paths $paths -Path $paths.journal_path;if($lock.authorization_path){Remove-AITeamMetadataLeafSafely -Paths $paths -Path $lock.authorization_path}}catch{throw "Deployment failed and rollback could not complete: $($_.Exception.Message)"}}
        throw
    }finally{
        if($lockAcquired-and-not$simulatedCrash){if($id){Remove-AITeamTransactionProofSafely -Paths $paths -TransactionId $id};Remove-AITeamMetadataLeafSafely -Paths $paths -Path $paths.lock_path;Remove-AITeamStagingTreeSafely -Paths $paths}
        if($lockAcquired){Remove-AITeamOldDeploymentBackups $paths}
    }
}

function Invoke-AITeamTrustedTestInstall {
    param([string]$Path,[string]$PackageRoot,[switch]$ApproveHooks,[string]$FailurePoint,[scriptblock]$BeforeCommit)
    try{$plan=New-AITeamDeploymentPlan $Path $PackageRoot -ApproveHooks:$ApproveHooks;$result=Invoke-AITeamDeploymentPlan $plan -ApproveHooks:$ApproveHooks -FailurePoint $FailurePoint -BeforeCommit $BeforeCommit;return New-AITeamLifecycleResult -Operation 'install' -Properties @{path=[IO.Path]::GetFullPath($Path);installed_version=$result.version;changed_files=@($result.changed_files);backup_path=$result.backup_path}}
    catch{$message=$_.Exception.Message;$code=if($message-match'CONFLICT:|reparse|hard link|metadata|Malformed managed'){3}else{1};return New-AITeamLifecycleResult -Operation 'install' -Success $false -Healthy $false -ExitCode $code -Errors @($message-replace'^CONFLICT:\s*','')}
}

function Assert-AITeamReleaseIdentity {
    param(
        [string]$PackageRoot,
        [string]$RequestedVersion,
        [string]$ResolvedVersion,
        [object]$Attestation,
        [string]$InstalledVersion
    )
    $requested = if($RequestedVersion){$RequestedVersion.TrimStart('v')}else{$ResolvedVersion}
    if($requested-ne$ResolvedVersion){throw "Release identity mismatch: requested version $requested differs from resolved tag $ResolvedVersion."}
    if($InstalledVersion-and[version]$ResolvedVersion-lt[version]$InstalledVersion){throw "Semantic downgrade from $InstalledVersion to $ResolvedVersion is not allowed."}
    $expectedRef="refs/tags/v$ResolvedVersion"
    if(-not$Attestation.verified-or-not$Attestation.command-or$Attestation.command.SourceRef-ne$expectedRef){throw "Release identity mismatch: attestation source ref must be $expectedRef."}
    $validation=Test-AITeamPackageManifest -PackageRoot $PackageRoot
    if(-not$validation.healthy){throw "Verified package contents are unhealthy: $($validation.errors -join '; ')"}
    if([string]$validation.manifest.package_version-ne$ResolvedVersion){throw 'Release identity mismatch: manifest package version differs from the resolved tag.'}
    $modulePath=Join-Path $PackageRoot '.ai-team/powershell/AITeam/AITeam.psd1'
    $module=Test-ModuleManifest -Path $modulePath -ErrorAction Stop
    if($module.Version.ToString()-ne$ResolvedVersion){throw 'Release identity mismatch: module version differs from the resolved tag.'}
    return $validation
}

function Resolve-AITeamVerifiedReleasePackage {
    param([string]$Version,[string]$InstalledVersion)
    $tools=Test-AITeamRemoteToolFloor
    if(-not$tools.healthy){throw ($tools.errors -join '; ')}
    $release=Resolve-AITeamStableRelease -Version $Version
    $attestation=Test-AITeamReleaseAttestation -ArtifactPath $release.artifact_path -ReleaseTag $release.version -BundlePath $release.bundle_path
    $root=if(@($release.PSObject.Properties.Name)-contains'package_root'){$release.package_root}else{$null}
    if(-not$root){$root=Join-Path ([IO.Path]::GetTempPath()) "ai-team-verified-$([Guid]::NewGuid().ToString('N'))";Expand-Archive -LiteralPath $release.artifact_path -DestinationPath $root}
    $validation=Assert-AITeamReleaseIdentity -PackageRoot $root -RequestedVersion $Version -ResolvedVersion $release.version -Attestation $attestation -InstalledVersion $InstalledVersion
    return [PSCustomObject]@{version=$release.version;package_root=$root;manifest=$validation.manifest;release=$release;attestation=$attestation}
}

function Test-AITeamInstalledStateHealth {
    param([Parameter(Mandatory)][string]$Path)
    $errors=[Collections.Generic.List[string]]::new();$paths=Get-AITeamDeploymentPaths $Path
    try{$baseline=Get-AITeamAuthorizedBaseline $paths}catch{$errors.Add($_.Exception.Message);$baseline=$null}
    if(-not$baseline){if(-not$errors.Count){$errors.Add('Cryptographically trusted prior-package metadata is unavailable.')}return [PSCustomObject]@{healthy=$false;state=$null;baseline=$null;errors=@($errors)}}
    foreach($item in @($baseline.inventory)){
        if($item.kind -eq 'seed'){continue};$target=Resolve-AITeamPackagePath $Path ([string]$item.path)
        try{Assert-AITeamSafeDeploymentPath $Path $target|Out-Null;if($item.kind -eq 'block'){$block=@(Get-AITeamFixedManagedTextBlocks | Where-Object { $_.path -eq $item.path })[0];$hash=Get-AITeamManagedBlockHashFromBytes ([IO.File]::ReadAllBytes($target)) $block}else{$hash=Get-AITeamRawHash $target};if($hash -ne [string]$item.hash){$errors.Add("Managed drift: $($item.path)")}}catch{$errors.Add($_.Exception.Message)}
    }
    return [PSCustomObject]@{healthy=($errors.Count-eq0);state=[PSCustomObject]@{installed_version=$baseline.package_version};baseline=$baseline;errors=@($errors)}
}
