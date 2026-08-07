Describe "AI Team lifecycle module and CLI" {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot ".." "..")).Path
        $moduleManifest = Join-Path $repoRoot "powershell" "AITeam" "AITeam.psd1"
        $launcher = Join-Path $repoRoot "ai-team.ps1"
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

    It "fails closed for new without creating a target directory or Git metadata" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-new-$(New-Guid)"
        try {
            $result = New-AITeamProject -Path $target

            $result.success | Should -BeFalse
            $result.exit_code | Should -Be 1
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

    It "fails closed for install into a real Git workspace without adding files" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-install-closed-$(New-Guid)"
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        & git -C $target init --quiet
        try {
            $result = Install-AITeamProject -Path $target
            $result.success | Should -BeFalse
            $result.exit_code | Should -Be 1
            Test-Path -LiteralPath (Join-Path $target 'ai-team') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $target 'AGENTS.md') | Should -BeFalse
        }
        finally {
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "forwards explicit stable-version options through the CLI dispatcher" {
        $update = Invoke-AITeamCli -Arguments @('update', '.', '-Version', '5.3.0-rc.1')
        $module = Invoke-AITeamCli -Arguments @('self-update', '-Version', 'not-a-version')

        $update.exit_code | Should -Be 1
        $update.errors -join ' ' | Should -Be 'Only stable MAJOR.MINOR.PATCH releases can be updated; master and prereleases are preview-only.'
        $module.exit_code | Should -Be 1
        $module.errors -join ' ' | Should -Be 'self-update requires an exact stable version.'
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
            New-Item -ItemType Directory -Path (Join-Path $target 'ai-team') -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $repoRoot 'ai-team/package-manifest.json') -Destination (Join-Path $target 'ai-team/package-manifest.json')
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
            Mock -ModuleName AITeam Resolve-AITeamStableRelease { [PSCustomObject]@{ version = '5.2.1'; package_root = $global:AITeamLifecycleTestPackageRoot; artifact_path = 'C:\safe\ai-team-5.2.1.zip'; bundle_path = 'C:\safe\ai-team-5.2.1.intoto.jsonl' } }
            Mock -ModuleName AITeam Test-AITeamReleaseAttestation { [PSCustomObject]@{ verified = $true; exit_code = 0; output = @() } }

            $result = Update-AITeamProject -Path $global:AITeamLifecycleTestTarget -Version '5.2.1' -WhatIf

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
            Mock -ModuleName AITeam Resolve-AITeamMasterPreview { [PSCustomObject]@{ version = 'master'; changed_files = @('ai-team/WORKFLOW.yaml'); errors = @() } }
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

    It "rejects a tampered staged module before an atomic move" {
        $source = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-source-$(New-Guid)"
        $staging = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-staging-$(New-Guid)"
        New-Item -ItemType Directory -Path $source, $staging -Force | Out-Null
        try {
            Set-Content -LiteralPath (Join-Path $source 'AITeam.psm1') -Value 'verified' -NoNewline
            Set-Content -LiteralPath (Join-Path $staging 'AITeam.psm1') -Value 'tampered' -NoNewline
            $global:AITeamLifecycleSource = $source
            $global:AITeamLifecycleStaging = $staging
            InModuleScope AITeam { Test-AITeamModuleStagingIntegrity -SourceModulePath $global:AITeamLifecycleSource -StagingModulePath $global:AITeamLifecycleStaging | Should -BeFalse }
        }
        finally { Remove-Variable -Name AITeamLifecycleSource,AITeamLifecycleStaging -Scope Global -ErrorAction SilentlyContinue; Remove-Item -LiteralPath $source, $staging -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
