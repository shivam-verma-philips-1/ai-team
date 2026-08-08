[CmdletBinding()]
param([string]$Version,[switch]$WhatIf)

$ErrorActionPreference = 'Stop'
$RequiredModuleVersion = '6.0.0'
$SourceRepository = 'shivam-verma-philips-1/ai-team'
$SignerWorkflow = 'shivam-verma-philips-1/ai-team/.github/workflows/ai-team-release.yml'

function Test-AITeamBootstrapProtectedPath {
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
                if ($sid -ne $currentSid -and $sid -notin @('S-1-5-18','S-1-5-32-544')) { return $false }
            }
            return $true
        }
        $forbidden = [IO.UnixFileMode]::GroupRead -bor [IO.UnixFileMode]::GroupWrite -bor [IO.UnixFileMode]::GroupExecute -bor [IO.UnixFileMode]::OtherRead -bor [IO.UnixFileMode]::OtherWrite -bor [IO.UnixFileMode]::OtherExecute
        return ([IO.File]::GetUnixFileMode($Path) -band $forbidden) -eq 0
    }
    catch { return $false }
}

function Set-AITeamBootstrapTreeProtection {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Container) -or (Get-Item -LiteralPath $Path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Bootstrap tree is linked or missing.' }
    $items = @(Get-ChildItem -LiteralPath $Path -Recurse -Force | Sort-Object { $_.FullName.Length } -Descending) + @(Get-Item -LiteralPath $Path -Force)
    if ([OperatingSystem]::IsWindows()) {
        foreach ($item in $items) {
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or @($item.LinkType) -contains 'HardLink') { throw 'Bootstrap tree contains a linked entry.' }
        }
        $identity=[Security.Principal.WindowsIdentity]::GetCurrent().Name
        $output=& icacls.exe $Path /inheritance:r /grant:r "${identity}:F" /T /C 2>&1
        if($LASTEXITCODE-ne0){throw "Unable to protect bootstrap tree: $($output|Out-String)"}
        $output=& icacls.exe $Path /grant:r "${identity}:(OI)(CI)F" 2>&1
        if($LASTEXITCODE-ne0){throw "Unable to protect bootstrap root inheritance: $($output|Out-String)"}
    }
    else {
        foreach ($item in $items) {
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or @($item.LinkType) -contains 'HardLink') { throw 'Bootstrap tree contains a linked entry.' }
            [IO.File]::SetUnixFileMode($item.FullName, $(if($item.PSIsContainer){[IO.UnixFileMode]'UserRead, UserWrite, UserExecute'}else{[IO.UnixFileMode]'UserRead, UserWrite'}))
        }
    }
    foreach($item in $items){if(-not(Test-AITeamBootstrapProtectedPath -Path $item.FullName -Container ([bool]$item.PSIsContainer))){throw 'Bootstrap tree protection verification failed.'}}
}

function Test-AITeamProtectedModuleCandidate {
    param([Parameter(Mandatory)][string]$Candidate,[Parameter(Mandatory)][string]$Version)
    try {
        if ($Version -notmatch '^\d+\.\d+\.\d+$') { return $null }
        $recordPath = Join-Path $Candidate '.ai-team-provenance.json'
        if (-not (Test-AITeamBootstrapProtectedPath -Path $Candidate -Container $true) -or -not (Test-AITeamBootstrapProtectedPath -Path $recordPath -Container $false)) { return $null }
        $record = Get-Content -LiteralPath $recordPath -Raw -ErrorAction Stop | ConvertFrom-Json -Depth 32 -ErrorAction Stop
        if ($record.schema_version -ne 1 -or $record.version -ne $Version -or $record.source_ref -ne "refs/tags/v$Version") { return $null }
        $expected = @($record.files.PSObject.Properties)
        if ($expected.Count -eq 0) { return $null }
        $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($property in $expected) {
            $relative = [string]$property.Name
            if ([IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\\/])\.\.([\\/]|$)' -or -not $seen.Add($relative)) { return $null }
            $path = [IO.Path]::GetFullPath((Join-Path $Candidate $relative))
            $inside = [IO.Path]::GetRelativePath($Candidate,$path)
            if ([IO.Path]::IsPathRooted($inside) -or $inside -eq '..' -or $inside.StartsWith("..$([IO.Path]::DirectorySeparatorChar)") -or -not (Test-AITeamBootstrapProtectedPath -Path $path -Container $false) -or (Get-AITeamBootstrapCanonicalHash -Path $path) -ne [string]$property.Value) { return $null }
        }
        $actual = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $pending = [Collections.Generic.Stack[string]]::new();$pending.Push($Candidate)
        while ($pending.Count -gt 0) {
            $directory=$pending.Pop()
            foreach ($item in @(Get-ChildItem -LiteralPath $directory -Force -ErrorAction Stop)) {
                if ($item.PSIsContainer) {
                    if (-not (Test-AITeamBootstrapProtectedPath -Path $item.FullName -Container $true)) { return $null }
                    $pending.Push($item.FullName)
                }
                else {
                    if (-not (Test-AITeamBootstrapProtectedPath -Path $item.FullName -Container $false)) { return $null }
                    if ($item.Name -ne '.ai-team-provenance.json') { [void]$actual.Add([IO.Path]::GetRelativePath($Candidate,$item.FullName).Replace('\','/')) }
                }
            }
        }
        if ($actual.Count -ne $seen.Count -or @($actual | Where-Object { -not $seen.Contains($_) }).Count -gt 0) { return $null }
        $manifestPath = Join-Path $Candidate 'AITeam.psd1'
        $module = Test-ModuleManifest -Path $manifestPath -ErrorAction Stop
        if ($module.Version.ToString() -ne $Version) { return $null }
        return [PSCustomObject]@{ version=$Version; manifest_path=$manifestPath }
    }
    catch { return $null }
}

function Get-AITeamProtectedModuleCandidates {
    $found = [Collections.Generic.List[object]]::new()
    foreach ($rootText in @($env:PSModulePath -split [IO.Path]::PathSeparator | Where-Object { $_ })) {
        try {
            $moduleRoot = Join-Path ([IO.Path]::GetFullPath($rootText)) 'AITeam'
            if (-not (Test-Path -LiteralPath $moduleRoot -PathType Container)) { continue }
            foreach ($directory in @(Get-ChildItem -LiteralPath $moduleRoot -Directory -Force -ErrorAction Stop)) {
                $candidate = Test-AITeamProtectedModuleCandidate -Candidate $directory.FullName -Version $directory.Name
                if ($candidate) { $found.Add($candidate) }
            }
        }
        catch { continue }
    }
    return @($found | Sort-Object { [version]$_.version } -Descending)
}

function Get-AITeamBootstrapCanonicalHash {
    param([Parameter(Mandatory)][string]$Path)
    $text = [IO.File]::ReadAllText($Path,[Text.UTF8Encoding]::new($false,$true)) -replace "`r`n","`n" -replace "`r","`n"
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.UTF8Encoding]::new($false).GetBytes($text)))
}

function Expand-AITeamVerifiedBootstrapArchive {
    param([Parameter(Mandatory)][string]$Artifact,[Parameter(Mandatory)][string]$Destination)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($Artifact)
    try {
        $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($entry in $archive.Entries) {
            $name = $entry.FullName.Replace('\','/')
            if (-not $name -or [IO.Path]::IsPathRooted($name) -or $name -match '(^|/)\.\.(/|$)') { throw 'Release archive contains an unsafe path.' }
            if ($entry.Name -and -not $seen.Add($name)) { throw 'Release archive contains duplicate files.' }
        }
    }
    finally { $archive.Dispose() }
    Expand-Archive -LiteralPath $Artifact -DestinationPath $Destination -ErrorAction Stop
}

function Resolve-AITeamBootstrapPackageRoot {
    param([Parameter(Mandatory)][string]$ExpandedRoot)

    $candidates = [Collections.Generic.List[string]]::new()
    $candidates.Add($ExpandedRoot)
    $children = @(Get-ChildItem -LiteralPath $ExpandedRoot -Directory -Force -ErrorAction SilentlyContinue)
    if ($children.Count -eq 1) { $candidates.Add($children[0].FullName) }
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath (Join-Path $candidate '.ai-team/package-manifest.json') -PathType Leaf) {
            return $candidate
        }
    }
    throw 'Bootstrap release archive does not contain .ai-team/package-manifest.json.'
}

function Test-AITeamBootstrapPackage {
    param([Parameter(Mandatory)][string]$PackageRoot,[Parameter(Mandatory)][string]$Version)
    $manifestPath = Join-Path $PackageRoot '.ai-team/package-manifest.json'
    $manifest = Get-Content -LiteralPath $manifestPath -Raw -ErrorAction Stop | ConvertFrom-Json -Depth 64 -ErrorAction Stop
    if ($manifest.schema_version -ne 1 -or $manifest.package_version -ne $Version -or $manifest.source.repository -ne $SourceRepository -or $manifest.source.signer_workflow -ne $SignerWorkflow -or $manifest.hashes.algorithm -ne 'SHA256') { throw 'Bootstrap package manifest identity is invalid.' }
    $properties = @($manifest.hashes.files.PSObject.Properties)
    if ($properties.Count -eq 0) { throw 'Bootstrap package manifest inventory is empty.' }
    foreach ($property in $properties) {
        $relative = [string]$property.Name
        if ([IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\\/])\.\.([\\/]|$)' -or [string]$property.Value -notmatch '^[A-F0-9]{64}$') { throw 'Bootstrap package manifest contains an unsafe entry.' }
        $path = [IO.Path]::GetFullPath((Join-Path $PackageRoot $relative))
        $inside = [IO.Path]::GetRelativePath($PackageRoot,$path)
        if ([IO.Path]::IsPathRooted($inside) -or $inside -eq '..' -or $inside.StartsWith("..$([IO.Path]::DirectorySeparatorChar)") -or -not (Test-Path -LiteralPath $path -PathType Leaf) -or (Get-AITeamBootstrapCanonicalHash -Path $path) -ne [string]$property.Value) { throw "Bootstrap package hash differs: $relative" }
    }
    $modulePrefix='.ai-team/powershell/AITeam/'
    $expectedModule=@($properties | Where-Object { $_.Name.StartsWith($modulePrefix,[StringComparison]::Ordinal) } | ForEach-Object { $_.Name.Substring($modulePrefix.Length) } | Sort-Object)
    $moduleRoot=Join-Path $PackageRoot '.ai-team/powershell/AITeam'
    $actualModule=@(Get-ChildItem -LiteralPath $moduleRoot -File -Recurse -Force | ForEach-Object { [IO.Path]::GetRelativePath($moduleRoot,$_.FullName).Replace('\','/') } | Sort-Object)
    if (Compare-Object -ReferenceObject $expectedModule -DifferenceObject $actualModule) { throw 'Bootstrap module inventory differs from the verified manifest.' }
    $moduleManifest=Join-Path $moduleRoot 'AITeam.psd1'
    if ((Test-ModuleManifest -Path $moduleManifest -ErrorAction Stop).Version.ToString() -ne $Version) { throw 'Bootstrap module version differs from the verified release.' }
    return $moduleManifest
}

function Resolve-AITeamBootstrapRelease {
    param([string]$RequestedVersion)
    if ($PSVersionTable.PSVersion -lt [version]'7.4.0') { throw 'PowerShell 7.4.0 or later is required for bootstrap.' }
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw 'GitHub CLI 2.96.0 or later is required for bootstrap.' }
    $versionText = (& gh --version 2>$null | Select-Object -First 1)
    if (-not $versionText -or $versionText -notmatch '(\d+\.\d+\.\d+)' -or [version]$Matches[1] -lt [version]'2.96.0') { throw 'GitHub CLI 2.96.0 or later is required for bootstrap.' }
    $releaseArgs=[Collections.Generic.List[string]]@('release','view')
    if ($RequestedVersion) { $releaseArgs.Add("v$RequestedVersion") }
    $releaseArgs.Add('--repo');$releaseArgs.Add($SourceRepository);$releaseArgs.Add('--json');$releaseArgs.Add('tagName,isDraft,isPrerelease')
    $releaseText=(& gh @releaseArgs 2>&1 | Out-String)
    if ($LASTEXITCODE -ne 0) { throw "Unable to resolve stable release: $releaseText" }
    $release=$releaseText|ConvertFrom-Json -ErrorAction Stop
    if ($release.isDraft -or $release.isPrerelease -or $release.tagName -notmatch '^v\d+\.\d+\.\d+$') { throw 'Resolved release is not an exact stable tag.' }
    $resolved=[string]$release.tagName.TrimStart('v')
    if ($RequestedVersion -and $resolved -ne $RequestedVersion) { throw 'Resolved release differs from requested exact version.' }
    return [PSCustomObject]@{version=$resolved;tag=[string]$release.tagName}
}

function Invoke-AITeamFreshBootstrap {
    param([string]$RequestedVersion,[switch]$Preview)
    $release=Resolve-AITeamBootstrapRelease -RequestedVersion $RequestedVersion
    $cache=Join-Path ([IO.Path]::GetTempPath()) "ai-team-bootstrap-$([Guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Path $cache -ErrorAction Stop | Out-Null
    Set-AITeamBootstrapTreeProtection -Path $cache
    try {
        $artifactName="ai-team-$($release.version).zip";$bundleName="ai-team-$($release.version).intoto.jsonl"
        $download=(& gh release download $release.tag --repo $SourceRepository --pattern $artifactName --pattern $bundleName --dir $cache 2>&1 | Out-String)
        if ($LASTEXITCODE -ne 0) { throw "Unable to download bootstrap release: $download" }
        $artifact=Join-Path $cache $artifactName;$bundle=Join-Path $cache $bundleName
        if (-not (Test-Path -LiteralPath $artifact -PathType Leaf) -or -not (Test-Path -LiteralPath $bundle -PathType Leaf)) { throw 'Bootstrap release assets are incomplete.' }
        Set-AITeamBootstrapTreeProtection -Path $cache
        $verify=(& gh attestation verify $artifact --repo $SourceRepository --signer-workflow $SignerWorkflow --source-ref "refs/tags/$($release.tag)" --bundle $bundle 2>&1 | Out-String)
        if ($LASTEXITCODE -ne 0) { throw "Bootstrap release attestation verification failed: $verify" }
        $expanded=Join-Path $cache 'expanded';New-Item -ItemType Directory -Path $expanded -ErrorAction Stop|Out-Null
        Expand-AITeamVerifiedBootstrapArchive -Artifact $artifact -Destination $expanded
        $packageRoot = Resolve-AITeamBootstrapPackageRoot -ExpandedRoot $expanded
        $moduleManifest=Test-AITeamBootstrapPackage -PackageRoot $packageRoot -Version $release.version
        Set-AITeamBootstrapTreeProtection -Path $expanded
        Import-Module -Name $moduleManifest -RequiredVersion $release.version -Force -ErrorAction Stop
        if ($Preview) {
            return [PSCustomObject][ordered]@{
                operation='self-update'; success=$true; healthy=$true; exit_code=2;
                warnings=@('Verified module update preview; no files were changed.'); errors=@();
                version=$release.version; preview=$true; applied=$false
            }
        }
        return Update-AITeamModule -Version $release.version -WhatIf:$Preview
    }
    finally {
        if (Test-Path -LiteralPath $cache -PathType Container) {
            $item=Get-Item -LiteralPath $cache -Force
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -eq 0 -and $item.Name -match '^ai-team-bootstrap-[a-f0-9]{32}$') { Remove-Item -LiteralPath $cache -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }
}

try {
    $requested = if ($Version) { $Version.TrimStart('v') } else { $null }
    if ($requested -and $requested -notmatch '^\d+\.\d+\.\d+$') { throw 'Install requires an exact stable MAJOR.MINOR.PATCH version.' }
    $installed=@(Get-AITeamProtectedModuleCandidates)
    $highest=if($installed.Count){$installed[0]}else{$null}
    if (-not $requested -and $highest) {
        $latest = Resolve-AITeamBootstrapRelease
        if ([version]$latest.version -lt [version]$highest.version) { throw "Semantic downgrade from $($highest.version) to $($latest.version) is not allowed." }
        $requested = $latest.version
    }
    $exact=if($requested){@($installed|Where-Object version -EQ $requested|Select-Object -First 1)[0]}else{$null}
    if ($exact) {
        $result=[PSCustomObject][ordered]@{operation='self-update';success=$true;healthy=$true;exit_code=0;warnings=@();errors=@();version=$requested;destination=(Split-Path -Parent $exact.manifest_path);preview=$false;applied=$false}
    }
    elseif ($requested -and $WhatIf) {
        if ($highest -and [version]$requested -lt [version]$highest.version) { throw "Semantic downgrade from $($highest.version) to $requested is not allowed." }
        $result=Invoke-AITeamFreshBootstrap -RequestedVersion $requested -Preview:$true
    }
    elseif ($highest) {
        if ($requested -and [version]$requested -lt [version]$highest.version) { throw "Semantic downgrade from $($highest.version) to $requested is not allowed." }
        Import-Module -Name $highest.manifest_path -RequiredVersion $highest.version -Force -ErrorAction Stop
        $result=Update-AITeamModule -Version $requested -WhatIf:$WhatIf
    }
    else { $result=Invoke-AITeamFreshBootstrap -RequestedVersion $requested -Preview:$WhatIf }
}
catch {
    $result=[PSCustomObject][ordered]@{operation='self-update';success=$false;healthy=$false;exit_code=1;warnings=@();errors=@($_.Exception.Message);preview=$false;applied=$false}
}
$result | ConvertTo-Json -Depth 16 -Compress | Write-Output
exit ([int]$result.exit_code)
