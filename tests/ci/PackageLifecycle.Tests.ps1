Describe "AI Team lifecycle module and CLI" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $moduleManifest = Join-Path $repoRoot ".ai-team" "powershell" "AITeam" "AITeam.psd1"
        $launcher = Join-Path $repoRoot ".ai-team" "ai-team.ps1"
        Get-Module -Name AITeam | Remove-Module -Force -ErrorAction SilentlyContinue
        Import-Module -Name $moduleManifest -Force
    }

    It "exports the lifecycle command surface and a thin launcher" {
        @(
            'New-AITeamProject',
            'Install-AITeamProject',
            'Get-AITeamStatus',
            'Update-AITeamProject',
            'Get-AITeamPreview',
            'Invoke-AITeamDoctor',
            'Update-AITeamModule',
            'Invoke-AITeamCli'
        ) | ForEach-Object { Get-Command -Name $_ -Module AITeam -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty }

        Test-Path -LiteralPath $launcher | Should -BeTrue
        $launcherContent = Get-Content -LiteralPath $launcher -Raw
        $launcherContent | Should -Match 'Invoke-AITeamCli'
    }

    It "requires hook consent for new without creating a target directory or Git metadata" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-new-$(New-Guid)"
        try {
            $result = New-AITeamProject -Path $target

            $result.success | Should -BeFalse
            $result.exit_code | Should -Be 3
            Test-Path -LiteralPath $target | Should -BeFalse
        }
        finally {
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "rejects a non-empty non-Git directory and directs the user to install" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-reject-$(New-Guid)"
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $target 'project.txt') -Value 'project-owned' -NoNewline
        try {
            $result = New-AITeamProject -Path $target

            $result.success | Should -BeFalse
            $result.exit_code | Should -Be 1
            $result.errors -join ' ' | Should -Match 'install'
        }
        finally {
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "requires hook consent for install into a real Git workspace without adding files" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-install-closed-$(New-Guid)"
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        & git -C $target init --quiet
        try {
            $global:AITeamLifecycleTestPackageRoot = $repoRoot
            Mock -ModuleName AITeam Resolve-AITeamVerifiedReleasePackage { [PSCustomObject]@{ version='6.0.0'; package_root=$global:AITeamLifecycleTestPackageRoot } }
            $result = Install-AITeamProject -Path $target
            $result.success | Should -BeFalse
            $result.exit_code | Should -Be 3
            Test-Path -LiteralPath (Join-Path $target '.ai-team') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $target 'AGENTS.md') | Should -BeFalse
        }
        finally {
            Remove-Variable -Name AITeamLifecycleTestPackageRoot -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "forwards explicit stable-version options through the CLI dispatcher" {
        $global:AITeamLifecycleCliInstallVersion = $null
        Mock -ModuleName AITeam Install-AITeamProject {
            param([string]$Path, [string]$Version, [switch]$ApproveHooks)
            $global:AITeamLifecycleCliInstallVersion = $Version
            [PSCustomObject]@{ operation='install'; success=$true; healthy=$true; exit_code=0 }
        }
        $install = Invoke-AITeamCli -Arguments @('install', '.', '-Version', '5.2.0', '-ApproveHooks')
        $update = Invoke-AITeamCli -Arguments @('update', '.', '-Version', '5.3.0-rc.1')
        $module = Invoke-AITeamCli -Arguments @('self-update', '-Version', 'not-a-version')

        $install.exit_code | Should -Be 0
        $global:AITeamLifecycleCliInstallVersion | Should -Be '5.2.0'
        $update.exit_code | Should -Be 1
        $update.errors -join ' ' | Should -Be 'Only stable MAJOR.MINOR.PATCH releases can be updated; master and prereleases are preview-only.'
        $module.exit_code | Should -Be 1
        $module.errors -join ' ' | Should -Be 'self-update requires an exact stable version.'
        Remove-Variable AITeamLifecycleCliInstallVersion -Scope Global -ErrorAction SilentlyContinue
    }

    It "preserves JSON exit codes at the process boundary" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-cli-status-$(New-Guid)"
        $output = & pwsh -NoProfile -File $launcher status $target -Json 2>&1

        $LASTEXITCODE | Should -Be 2
        ($output | ConvertFrom-Json).exit_code | Should -Be 2
    }

    It "reports local status and doctor output without requiring GitHub CLI" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-local-status-$(New-Guid)"
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        try {
            $status = Get-AITeamStatus -Path $target
            $doctor = Invoke-AITeamDoctor -Path $target

            $status.operation | Should -Be 'status'
            $status.PSObject.Properties.Name | Should -Contain 'installed_version'
            $status.PSObject.Properties.Name | Should -Contain 'available_version'
            $status.PSObject.Properties.Name | Should -Contain 'source_channel'
            $status.exit_code | Should -Be 2
            $doctor.operation | Should -Be 'doctor'
            $doctor.exit_code | Should -Be 2
            (Get-AITeamStatus -Path $target -Json | ConvertFrom-Json).operation | Should -Be 'status'
        }
        finally {
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "reports malformed managed blocks as real offline conflicts" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-conflict-$(New-Guid)"
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        try {
            New-Item -ItemType Directory -Path (Join-Path $target '.ai-team') -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $repoRoot '.ai-team/package-manifest.json') -Destination (Join-Path $target '.ai-team/package-manifest.json')
            Set-Content -LiteralPath (Join-Path $target 'AGENTS.md') -Value '<!-- BEGIN AI-TEAM MANAGED BLOCK -->' -NoNewline
            $status = Get-AITeamStatus -Path $target

            @($status.conflicts).Count | Should -BeGreaterThan 0
            $status.exit_code | Should -Be 3
        }
        finally { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It "rejects a nonexistent update target before attempting any remote operation" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-update-missing-$(New-Guid)"
        $result = Update-AITeamProject -Path $target -Version '5.2.1' -WhatIf

        $result.exit_code | Should -Be 1
        $result.errors -join ' ' | Should -Match 'Git workspace'
    }

    It "keeps stable updates attestation-gated and reports WhatIf as a preview" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-update-$(New-Guid)"
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        & git -C $target init --quiet
        try {
            $global:AITeamLifecycleTestTarget = $target
            $global:AITeamLifecycleTestPackageRoot = $repoRoot
            Mock -ModuleName AITeam Test-AITeamRemoteToolFloor { [PSCustomObject]@{ healthy = $true; errors = @() } }
            Mock -ModuleName AITeam Resolve-AITeamStableRelease { [PSCustomObject]@{ version = '6.0.0'; package_root = $global:AITeamLifecycleTestPackageRoot; artifact_path = 'C:\safe\ai-team-6.0.0.zip'; bundle_path = 'C:\safe\ai-team-6.0.0.intoto.jsonl' } }
            Mock -ModuleName AITeam Test-AITeamReleaseAttestation { [PSCustomObject]@{ verified = $true; exit_code = 0; output = @(); command=[PSCustomObject]@{SourceRef='refs/tags/v6.0.0'} } }

            $result = Update-AITeamProject -Path $global:AITeamLifecycleTestTarget -Version '6.0.0' -WhatIf -ApproveHooks

            $result.success | Should -BeTrue
            $result.preview | Should -BeTrue
            $result.exit_code | Should -Be 2
            @($result.changed_files).Count | Should -BeGreaterThan 0
            Should -Invoke -ModuleName AITeam Test-AITeamReleaseAttestation -Times 1 -Exactly
        }
        finally {
            Remove-Variable -Name AITeamLifecycleTestTarget -Scope Global -ErrorAction SilentlyContinue
            Remove-Variable -Name AITeamLifecycleTestPackageRoot -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "rejects preview releases and never applies master" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-preview-$(New-Guid)"
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        & git -C $target init --quiet
        try {
            (Update-AITeamProject -Path $target -Version '5.3.0-rc.1').exit_code | Should -Be 1
            $global:AITeamLifecycleTestTarget = $target
            Mock -ModuleName AITeam Test-AITeamRemoteToolFloor { [PSCustomObject]@{ healthy = $true; errors = @() } }
            Mock -ModuleName AITeam Resolve-AITeamMasterPreview { [PSCustomObject]@{ version = 'master'; changed_files = @('.ai-team/WORKFLOW.yaml'); errors = @() } }
            $result = Get-AITeamPreview -Path $global:AITeamLifecycleTestTarget -Channel Master
            $result.success | Should -BeTrue
            $result.preview | Should -BeTrue
            $result.applied | Should -BeFalse
            $result.exit_code | Should -Be 2
        }
        finally {
            Remove-Variable -Name AITeamLifecycleTestTarget -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "does not expose an arbitrary self-update destination" {
        (Get-Command -Name Update-AITeamModule -Module AITeam).Parameters.Keys | Should -Not -Contain 'DestinationRoot'
    }

    It "writes protected exact-version provenance after an attested self-update" {
        $moduleRoot = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-provenance-update-$(New-Guid)"
        try {
            $global:AITeamLifecycleModuleRoot = $moduleRoot
            $global:AITeamLifecyclePackageRoot = $repoRoot
            Mock -ModuleName AITeam Test-AITeamRemoteToolFloor { [PSCustomObject]@{ healthy = $true; errors = @() } }
            Mock -ModuleName AITeam Resolve-AITeamStableRelease { [PSCustomObject]@{ version='6.0.0'; package_root=$global:AITeamLifecyclePackageRoot; artifact_path='C:\safe\ai-team-6.0.0.zip'; bundle_path='C:\safe\ai-team-6.0.0.intoto.jsonl' } }
            Mock -ModuleName AITeam Test-AITeamReleaseAttestation { [PSCustomObject]@{ verified=$true; command=[PSCustomObject]@{ SourceRef='refs/tags/v6.0.0' } } }
            Mock -ModuleName AITeam Get-AITeamCurrentUserModuleRoot { $global:AITeamLifecycleModuleRoot }

            $result = Update-AITeamModule -Version '6.0.0'
            $provenancePath = Join-Path $moduleRoot 'AITeam/6.0.0/.ai-team-provenance.json'

            $result.exit_code | Should -Be 0
            Test-Path -LiteralPath $provenancePath -PathType Leaf | Should -BeTrue
            $provenance = Get-Content -LiteralPath $provenancePath -Raw | ConvertFrom-Json -Depth 32
            $provenance.version | Should -Be '6.0.0'
            $provenance.source_ref | Should -Be 'refs/tags/v6.0.0'
            @($provenance.files.PSObject.Properties).Count | Should -BeGreaterThan 0
        }
        finally {
            Remove-Variable AITeamLifecycleModuleRoot,AITeamLifecyclePackageRoot -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $moduleRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "leaves no destination after staged provenance protection fails and permits retry" {
        $moduleRoot = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-provenance-failure-$(New-Guid)"
        $destination = Join-Path $moduleRoot 'AITeam/6.0.0'
        try {
            $global:AITeamLifecycleModuleRoot = $moduleRoot
            $global:AITeamLifecyclePackageRoot = $repoRoot
            $global:AITeamLifecycleProvenanceFailOnce = $true
            $global:AITeamLifecycleOriginalProvenance = InModuleScope AITeam { (Get-Command Write-AITeamModuleProvenance).ScriptBlock }
            Mock -ModuleName AITeam Test-AITeamRemoteToolFloor { [PSCustomObject]@{ healthy = $true; errors = @() } }
            Mock -ModuleName AITeam Resolve-AITeamStableRelease { [PSCustomObject]@{ version='6.0.0'; package_root=$global:AITeamLifecyclePackageRoot; artifact_path='C:\safe\ai-team-6.0.0.zip'; bundle_path='C:\safe\ai-team-6.0.0.intoto.jsonl' } }
            Mock -ModuleName AITeam Test-AITeamReleaseAttestation { [PSCustomObject]@{ verified=$true; command=[PSCustomObject]@{ SourceRef='refs/tags/v6.0.0' } } }
            Mock -ModuleName AITeam Get-AITeamCurrentUserModuleRoot { $global:AITeamLifecycleModuleRoot }
            Mock -ModuleName AITeam Write-AITeamModuleProvenance {
                param($Destination,$Version,$TrustedPackageManifest,$SourceRef)
                if ($global:AITeamLifecycleProvenanceFailOnce) {
                    $global:AITeamLifecycleProvenanceFailOnce = $false
                    throw 'injected provenance ACL failure'
                }
                & $global:AITeamLifecycleOriginalProvenance -Destination $Destination -Version $Version -TrustedPackageManifest $TrustedPackageManifest -SourceRef $SourceRef
            }

            $failed = Update-AITeamModule -Version '6.0.0'
            $failed.success | Should -BeFalse
            $failed.errors -join ' ' | Should -Match 'injected provenance ACL failure'
            Test-Path -LiteralPath $destination | Should -BeFalse
            @(Get-ChildItem -LiteralPath (Split-Path -Parent $destination) -Directory -Force -ErrorAction SilentlyContinue | Where-Object Name -Like '*.staging').Count | Should -Be 0

            $retried = Update-AITeamModule -Version '6.0.0'
            $retried.exit_code | Should -Be 0 -Because ($retried.errors -join '; ')
            Test-Path -LiteralPath (Join-Path $destination '.ai-team-provenance.json') | Should -BeTrue
        }
        finally {
            Remove-Variable AITeamLifecycleModuleRoot,AITeamLifecyclePackageRoot,AITeamLifecycleProvenanceFailOnce,AITeamLifecycleOriginalProvenance -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $moduleRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "returns a conflict without mutating a version destination created immediately before the module move" {
        $moduleRoot = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-module-race-$(New-Guid)"
        $destination = Join-Path $moduleRoot 'AITeam/6.0.0'
        try {
            $global:AITeamLifecycleModuleRoot = $moduleRoot
            $global:AITeamLifecyclePackageRoot = $repoRoot
            $global:AITeamLifecycleManifest = Get-Content -LiteralPath (Join-Path $repoRoot '.ai-team/package-manifest.json') -Raw | ConvertFrom-Json -Depth 32
            $global:AITeamLifecycleConcurrentDestination = $destination
            $global:AITeamLifecycleStagingDestination = $null
            Mock -ModuleName AITeam Test-AITeamRemoteToolFloor { [PSCustomObject]@{ healthy = $true; errors = @() } }
            Mock -ModuleName AITeam Resolve-AITeamStableRelease { [PSCustomObject]@{ version = '6.0.0'; package_root = $global:AITeamLifecyclePackageRoot; artifact_path = 'C:\safe\ai-team-6.0.0.zip'; bundle_path = 'C:\safe\ai-team-6.0.0.intoto.jsonl' } }
            Mock -ModuleName AITeam Test-AITeamReleaseAttestation { [PSCustomObject]@{ verified = $true; exit_code = 0; output = @(); command=[PSCustomObject]@{SourceRef='refs/tags/v6.0.0'} } }
            Mock -ModuleName AITeam Test-AITeamPackageManifest { [PSCustomObject]@{ healthy = $true; errors = @(); manifest = $global:AITeamLifecycleManifest } }
            Mock -ModuleName AITeam Get-AITeamCurrentUserModuleRoot { $global:AITeamLifecycleModuleRoot }
            Mock -ModuleName AITeam Test-AITeamModuleStagingIntegrity {
                param([object]$TrustedPackageManifest, [string]$StagingModulePath)
                $global:AITeamLifecycleStagingDestination = $StagingModulePath
                New-Item -ItemType Directory -Path $global:AITeamLifecycleConcurrentDestination -Force | Out-Null
                Set-Content -LiteralPath (Join-Path $global:AITeamLifecycleConcurrentDestination 'owner.txt') -Value 'concurrent-owner' -NoNewline
                return $true
            }

            $result = Update-AITeamModule -Version '6.0.0'

            $result.success | Should -BeFalse
            $result.exit_code | Should -Be 3
            $result.errors -join ' ' | Should -Match 'destination.*appeared'
            Get-Content -LiteralPath (Join-Path $destination 'owner.txt') -Raw | Should -Be 'concurrent-owner'
            @(Get-ChildItem -LiteralPath $destination -Force).Count | Should -Be 1
            Test-Path -LiteralPath $global:AITeamLifecycleStagingDestination | Should -BeFalse
        }
        finally {
            Remove-Variable -Name AITeamLifecycleModuleRoot,AITeamLifecyclePackageRoot,AITeamLifecycleManifest,AITeamLifecycleConcurrentDestination,AITeamLifecycleStagingDestination -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $moduleRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "preflights every staging ancestor before copying module files" {
        $moduleRoot = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-module-root-$(New-Guid)"
        try {
            $global:AITeamLifecycleModuleRoot = $moduleRoot
            $global:AITeamLifecyclePackageRoot = $repoRoot
            $global:AITeamLifecycleManifest = Get-Content -LiteralPath (Join-Path $repoRoot '.ai-team/package-manifest.json') -Raw | ConvertFrom-Json -Depth 32
            Mock -ModuleName AITeam Test-AITeamRemoteToolFloor { [PSCustomObject]@{ healthy = $true; errors = @() } }
            Mock -ModuleName AITeam Resolve-AITeamStableRelease { [PSCustomObject]@{ version = '6.0.0'; package_root = $global:AITeamLifecyclePackageRoot; artifact_path = 'C:\safe\ai-team-6.0.0.zip'; bundle_path = 'C:\safe\ai-team-6.0.0.intoto.jsonl' } }
            Mock -ModuleName AITeam Test-AITeamReleaseAttestation { [PSCustomObject]@{ verified = $true; exit_code = 0; output = @(); command=[PSCustomObject]@{SourceRef='refs/tags/v6.0.0'} } }
            Mock -ModuleName AITeam Test-AITeamPackageManifest { [PSCustomObject]@{ healthy = $true; errors = @(); manifest = $global:AITeamLifecycleManifest } }
            Mock -ModuleName AITeam Get-AITeamCurrentUserModuleRoot { $global:AITeamLifecycleModuleRoot }
            Mock -ModuleName AITeam Test-AITeamSafeDestinationAncestors {
                param([string]$Path)
                return -not $Path.EndsWith('.staging', [System.StringComparison]::OrdinalIgnoreCase)
            }
            Mock -ModuleName AITeam Copy-Item {}

            $result = Update-AITeamModule -Version '6.0.0'

            $result.success | Should -BeFalse
            $result.errors -join ' ' | Should -Match 'staging ancestor'
            Should -Invoke -ModuleName AITeam Copy-Item -Times 0 -Exactly
        }
        finally {
            Remove-Variable -Name AITeamLifecycleModuleRoot,AITeamLifecyclePackageRoot,AITeamLifecycleManifest -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $moduleRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "builds staging beside the destination and rejects a non-sibling atomic move" {
        $root = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-atomic-paths-$(New-Guid)"
        $global:AITeamLifecycleDestination = Join-Path $root 'PowerShell/Modules/AITeam/5.2.0'
        $global:AITeamLifecycleOtherStaging = Join-Path $root 'other/AITeam-5.2.0.staging'
        try {
            $result = InModuleScope AITeam {
                $staging = New-AITeamModuleStagingDestination -Destination $global:AITeamLifecycleDestination
                [PSCustomObject]@{
                    staging = $staging
                    same_parent = Test-AITeamAtomicModuleMovePaths -StagingPath $staging -DestinationPath $global:AITeamLifecycleDestination
                    other_parent = Test-AITeamAtomicModuleMovePaths -StagingPath $global:AITeamLifecycleOtherStaging -DestinationPath $global:AITeamLifecycleDestination
                }
            }

            Split-Path -Parent $result.staging | Should -Be (Split-Path -Parent $global:AITeamLifecycleDestination)
            $result.same_parent | Should -BeTrue
            $result.other_parent | Should -BeFalse
        }
        finally { Remove-Variable -Name AITeamLifecycleDestination,AITeamLifecycleOtherStaging -Scope Global -ErrorAction SilentlyContinue }
    }

    It "compares staged module files to the trusted package manifest instead of the mutable source" {
        $staging = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-staging-$(New-Guid)"
        New-Item -ItemType Directory -Path $staging -Force | Out-Null
        try {
            $stagedFile = Join-Path $staging 'AITeam.psm1'
            Set-Content -LiteralPath $stagedFile -Value 'verified' -NoNewline
            $expectedHash = (Get-FileHash -LiteralPath $stagedFile -Algorithm SHA256).Hash
            Set-Content -LiteralPath $stagedFile -Value 'tampered-like-source' -NoNewline
            $global:AITeamLifecycleTrustedManifest = [PSCustomObject]@{
                hashes = [PSCustomObject]@{
                    files = [PSCustomObject]@{ '.ai-team/powershell/AITeam/AITeam.psm1' = $expectedHash }
                }
            }
            $global:AITeamLifecycleStaging = $staging

            InModuleScope AITeam { Test-AITeamModuleStagingIntegrity -TrustedPackageManifest $global:AITeamLifecycleTrustedManifest -StagingModulePath $global:AITeamLifecycleStaging | Should -BeFalse }
        }
        finally {
            Remove-Variable -Name AITeamLifecycleTrustedManifest,AITeamLifecycleStaging -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "rejects an unexpected directory in the staged module tree" {
        $staging = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-staging-extra-directory-$(New-Guid)"
        New-Item -ItemType Directory -Path (Join-Path $staging 'unexpected') -Force | Out-Null
        try {
            $stagedFile = Join-Path $staging 'AITeam.psm1'
            Set-Content -LiteralPath $stagedFile -Value 'verified' -NoNewline
            $global:AITeamLifecycleTrustedManifest = [PSCustomObject]@{
                hashes = [PSCustomObject]@{
                    files = [PSCustomObject]@{ '.ai-team/powershell/AITeam/AITeam.psm1' = (Get-FileHash -LiteralPath $stagedFile -Algorithm SHA256).Hash }
                }
            }
            $global:AITeamLifecycleStaging = $staging

            InModuleScope AITeam { Test-AITeamModuleStagingIntegrity -TrustedPackageManifest $global:AITeamLifecycleTrustedManifest -StagingModulePath $global:AITeamLifecycleStaging | Should -BeFalse }
        }
        finally {
            Remove-Variable -Name AITeamLifecycleTrustedManifest,AITeamLifecycleStaging -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "rejects a reparse point anywhere in the staged module tree when supported" {
        $root = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-staging-reparse-$(New-Guid)"
        $staging = Join-Path $root 'staging'
        $target = Join-Path $root 'target'
        New-Item -ItemType Directory -Path $staging, $target -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $target 'AITeam.psm1') -Value 'verified' -NoNewline
        try {
            try { New-Item -ItemType Junction -Path (Join-Path $staging 'lib') -Target $target -ErrorAction Stop | Out-Null }
            catch { Set-ItResult -Skipped -Because "Directory reparse points are unavailable: $($_.Exception.Message)"; return }
            $global:AITeamLifecycleTrustedManifest = [PSCustomObject]@{
                hashes = [PSCustomObject]@{
                    files = [PSCustomObject]@{ '.ai-team/powershell/AITeam/lib/AITeam.psm1' = (Get-FileHash -LiteralPath (Join-Path $target 'AITeam.psm1') -Algorithm SHA256).Hash }
                }
            }
            $global:AITeamLifecycleStaging = $staging

            InModuleScope AITeam { Test-AITeamModuleStagingIntegrity -TrustedPackageManifest $global:AITeamLifecycleTrustedManifest -StagingModulePath $global:AITeamLifecycleStaging | Should -BeFalse }
        }
        finally {
            Remove-Variable -Name AITeamLifecycleTrustedManifest,AITeamLifecycleStaging -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
