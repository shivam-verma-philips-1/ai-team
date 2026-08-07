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

    It "creates a new Git workspace and delegates installation" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-new-$(New-Guid)"
        try {
            $global:AITeamLifecycleTestTarget = $target
            Mock -ModuleName AITeam Install-AITeamProject { [PSCustomObject]@{ success = $true; healthy = $true; exit_code = 0; operation = 'install' } }
            $result = New-AITeamProject -Path $global:AITeamLifecycleTestTarget

            $result.success | Should -BeTrue
            $result.exit_code | Should -Be 0
            Test-Path -LiteralPath (Join-Path $global:AITeamLifecycleTestTarget '.git') | Should -BeTrue
            Should -Invoke -ModuleName AITeam Install-AITeamProject -Times 1 -Exactly
        }
        finally {
            Remove-Variable -Name AITeamLifecycleTestTarget -Scope Global -ErrorAction SilentlyContinue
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

    It "requires an existing Git workspace for install" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-install-reject-$(New-Guid)"
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        try {
            $result = Install-AITeamProject -Path $target
            $result.success | Should -BeFalse
            $result.exit_code | Should -Be 1
            $result.errors -join ' ' | Should -Match 'Git'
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

    It "keeps stable updates attestation-gated and reports WhatIf as a preview" {
        $target = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-update-$(New-Guid)"
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        & git -C $target init --quiet
        try {
            $global:AITeamLifecycleTestTarget = $target
            Mock -ModuleName AITeam Test-AITeamRemoteToolFloor { [PSCustomObject]@{ healthy = $true; errors = @() } }
            Mock -ModuleName AITeam Resolve-AITeamStableRelease { [PSCustomObject]@{ version = '5.2.1'; artifact_path = 'C:\safe\ai-team-5.2.1.zip'; bundle_path = 'C:\safe\ai-team-5.2.1.intoto.jsonl' } }
            Mock -ModuleName AITeam Test-AITeamReleaseAttestation { [PSCustomObject]@{ verified = $true; exit_code = 0; output = @() } }

            $result = Update-AITeamProject -Path $global:AITeamLifecycleTestTarget -Version '5.2.1' -WhatIf

            $result.success | Should -BeTrue
            $result.preview | Should -BeTrue
            $result.exit_code | Should -Be 2
            Should -Invoke -ModuleName AITeam Test-AITeamReleaseAttestation -Times 1 -Exactly
        }
        finally {
            Remove-Variable -Name AITeamLifecycleTestTarget -Scope Global -ErrorAction SilentlyContinue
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

    It "installs an exact attested module version into a caller-provided user-module root" {
        $packageRoot = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-module-package-$(New-Guid)"
        $destinationRoot = Join-Path ([System.IO.Path]::GetTempPath()) "ai-team-module-destination-$(New-Guid)"
        New-Item -ItemType Directory -Path $packageRoot, $destinationRoot -Force | Out-Null
        try {
            foreach ($path in @('AGENTS.md', 'ai-team', '.github/agents', '.github/hooks', 'powershell/AITeam')) {
                $source = Join-Path $repoRoot $path
                $destination = Join-Path $packageRoot $path
                New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
                Copy-Item -LiteralPath $source -Destination $destination -Recurse -Force
            }
            $packageManifest = New-AITeamPackageManifest -PackageRoot $packageRoot
            $packageManifest | ConvertTo-Json -Depth 32 | Set-Content -LiteralPath (Join-Path $packageRoot 'ai-team/package-manifest.json') -Encoding utf8 -NoNewline
            $global:AITeamLifecycleTestPackageRoot = $packageRoot
            $global:AITeamLifecycleTestDestinationRoot = $destinationRoot

            Mock -ModuleName AITeam Test-AITeamRemoteToolFloor { [PSCustomObject]@{ healthy = $true; errors = @() } }
            Mock -ModuleName AITeam Resolve-AITeamStableRelease { [PSCustomObject]@{ version = '5.2.0'; package_root = $global:AITeamLifecycleTestPackageRoot; artifact_path = 'unused'; bundle_path = 'unused' } }
            Mock -ModuleName AITeam Test-AITeamReleaseAttestation { [PSCustomObject]@{ verified = $true; exit_code = 0; output = @() } }
            $result = Update-AITeamModule -Version '5.2.0' -DestinationRoot $global:AITeamLifecycleTestDestinationRoot

            $result.success | Should -BeTrue
            $result.exit_code | Should -Be 0
            (Test-Path -LiteralPath (Join-Path $global:AITeamLifecycleTestDestinationRoot 'AITeam/5.2.0/AITeam.psd1')) | Should -BeTrue
        }
        finally {
            Remove-Variable -Name AITeamLifecycleTestPackageRoot -Scope Global -ErrorAction SilentlyContinue
            Remove-Variable -Name AITeamLifecycleTestDestinationRoot -Scope Global -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $packageRoot, $destinationRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
